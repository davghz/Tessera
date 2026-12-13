#import "TSSelection.h"
#import <notify.h>

NSString *const TSThemeOrderKey = @"ThemeOrder";

NSArray<NSString *> *TSArtworkPreferenceKeys(void) {
    return @[TSAppIconsEnabledKey, TSWallpaperEnabledKey, TSDockEnabledKey];
}

BOOL TSPreferenceEnabled(NSDictionary *preferences, NSString *key) {
    id value = preferences[key];
    return ![value isKindOfClass:NSNumber.class] || [value boolValue];
}

static NSArray<NSString *> *TSSelectionKeys(void) {
    return [@[@"Enabled", TSActiveThemesKey, TSThemeOrderKey, TSThemeArtworkKey] arrayByAddingObjectsFromArray:TSArtworkPreferenceKeys()];
}

static NSDictionary *TSReadSelection(NSString *domainName) {
    CFStringRef domain = (__bridge CFStringRef)domainName;
    if (!CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) return nil;
    return CFBridgingRelease(CFPreferencesCopyMultiple((__bridge CFArrayRef)TSSelectionKeys(), domain,
                                                       kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
}

NSDictionary *TSReadSelectionPreferences(void) {
    return TSReadSelection(TSPreferencesDomain);
}

// Match the store's installed directory spelling and ignore repeats and vanished components.
static NSArray<NSString *> *TSInstalledOrder(id proposed, NSArray<NSString *> *installed) {
    if (![proposed isKindOfClass:NSArray.class]) return @[];
    NSMutableOrderedSet *result = [NSMutableOrderedSet orderedSet];
    for (id value in proposed) {
        if (![value isKindOfClass:NSString.class] || ![value length]) continue;
        for (NSString *name in installed) {
            if ([value caseInsensitiveCompare:name] == NSOrderedSame) {
                [result addObject:name];
                break;
            }
        }
    }
    return result.array;
}

@implementation TSSelection {
    NSMutableArray<NSString *> *_order;
    NSMutableSet<NSString *> *_active;
    NSArray<NSString *> *_savedOrder;
    NSSet<NSString *> *_savedActive;
    BOOL _savedEnabled;
    NSMutableDictionary<NSString *, NSArray *> *_disabled;
    NSDictionary *_savedDisabled;
}

- (instancetype)initWithPreferences:(NSDictionary *)preferences installedNames:(NSArray<NSString *> *)installedNames {
    self = [super init];
    if (!self) return nil;
    NSMutableDictionary *raw = [NSMutableDictionary dictionary];
    for (NSString *key in TSSelectionKeys()) {
        if (preferences[key]) raw[key] = preferences[key];
    }
    // Keep a snapshot even if a programmatic caller later mutates its input arrays.
    _baselinePreferences = CFBridgingRelease(CFPropertyListCreateDeepCopy(kCFAllocatorDefault,
        (__bridge CFDictionaryRef)raw, kCFPropertyListImmutable));
    _enabled = TSPreferenceEnabled(_baselinePreferences, @"Enabled");
    _disabled = [TSDisabledArtwork(_baselinePreferences, installedNames) mutableCopy];
    NSArray *active = TSInstalledOrder(_baselinePreferences[TSActiveThemesKey], installedNames);
    _active = [NSMutableSet setWithArray:active];

    // An older writer can change ActiveThemes alone. Retain the slots for every inactive row
    // and fill the remaining slots in the authoritative active sequence.
    NSArray *oldOrder = _baselinePreferences[TSThemeOrderKey];
    NSArray *known = [oldOrder isKindOfClass:NSArray.class] ? TSInstalledOrder(oldOrder, installedNames) : active;
    NSMutableOrderedSet *newNames = [NSMutableOrderedSet orderedSetWithArray:installedNames];
    [newNames minusOrderedSet:[NSOrderedSet orderedSetWithArray:known]];
    [newNames addObjectsFromArray:known];
    _order = [NSMutableArray arrayWithCapacity:newNames.count];
    NSUInteger index = 0;
    for (NSString *name in newNames) {
        [_order addObject:[_active containsObject:name] ? active[index++] : name];
    }
    [self rememberDraft];
    return self;
}

- (NSArray<NSString *> *)order { return [_order copy]; }

- (NSArray<NSString *> *)activeNames {
    NSMutableArray *names = [NSMutableArray arrayWithCapacity:_active.count];
    for (NSString *name in _order) {
        if ([_active containsObject:name]) [names addObject:name];
    }
    return [names copy];
}

- (NSDictionary *)preferences {
    NSMutableDictionary *values = [_baselinePreferences mutableCopy];
    values[TSThemeArtworkKey] = [_disabled copy];
    values[@"Enabled"] = @(_enabled);
    values[TSActiveThemesKey] = self.activeNames;
    values[TSThemeOrderKey] = self.order;
    return [values copy];
}

- (void)rememberDraft {
    _savedDisabled = [_disabled copy];
    _savedEnabled = _enabled;
    _savedActive = [_active copy];
    _savedOrder = self.order;
}

- (NSUInteger)pendingCount {
    NSUInteger count = _enabled != _savedEnabled;
    for (NSString *name in _order) {
        for (NSString *key in TSArtworkKeys()) {
            if ([_savedDisabled[name] containsObject:key] != [_disabled[name] containsObject:key]) ++count;
        }
    }
    if (![_order isEqual:_savedOrder]) ++count;
    for (NSString *name in _order) {
        if ([_active containsObject:name] != [_savedActive containsObject:name]) ++count;
    }
    return count;
}

- (BOOL)artworkEnabledForKey:(NSString *)key theme:(NSString *)name {
    return ![_disabled[name] containsObject:key];
}

- (void)setArtworkEnabled:(BOOL)enabled forKey:(NSString *)key theme:(NSString *)name {
    if (![_order containsObject:name] || ![TSArtworkKeys() containsObject:key]) return;
    NSMutableOrderedSet *keys = [NSMutableOrderedSet orderedSetWithArray:_disabled[name] ?: @[]];
    if (enabled) [keys removeObject:key]; else [keys addObject:key];
    if (keys.count) _disabled[name] = keys.array; else [_disabled removeObjectForKey:name];
}

- (void)setActive:(BOOL)active forName:(NSString *)name {
    if (![_order containsObject:name]) return;
    if (active) [_active addObject:name];
    else [_active removeObject:name];
}

- (void)moveFromIndex:(NSUInteger)from toIndex:(NSUInteger)to {
    if (from >= _order.count || to >= _order.count || from == to) return;
    NSString *name = _order[from];
    [_order removeObjectAtIndex:from];
    [_order insertObject:name atIndex:to];
}

// The alternate domain and notification let the test runner exercise the real transaction and
// observe its actual publications while isolated from Tessera's installed preferences.
- (TSSelectionApplyResult)applyInDomain:(NSString *)domainName notification:(NSString *)notification {
    @synchronized (TSSelection.class) {
        if (!self.pendingCount) return TSSelectionUnchanged;
        NSDictionary *current = TSReadSelection(domainName);
        if (!current) return TSSelectionWriteFailed;
        if (![current isEqual:_baselinePreferences]) return TSSelectionConflict;
        NSDictionary *values = self.preferences;
        CFStringRef domain = (__bridge CFStringRef)domainName;
        CFPreferencesSetMultiple((__bridge CFDictionaryRef)values, NULL, domain, kCFPreferencesCurrentUser,
                                 kCFPreferencesAnyHost);
        if (!CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) {
            // CFPreferences retains unsynchronized values in process. Restore the original pending
            // map as well, including the absence of ThemeOrder on old installations.
            NSMutableArray *absent = [TSSelectionKeys() mutableCopy];
            [absent removeObjectsInArray:current.allKeys];
            CFPreferencesSetMultiple((__bridge CFDictionaryRef)current, (__bridge CFArrayRef)absent, domain,
                                     kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
            CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
            return TSSelectionWriteFailed;
        }
        _baselinePreferences = values;
        [self rememberDraft];
        notify_post(notification.UTF8String);
        return TSSelectionApplied;
    }
}

- (TSSelectionApplyResult)apply {
    return [self applyInDomain:TSPreferencesDomain notification:TSThemesChangedNotification];
}
@end
