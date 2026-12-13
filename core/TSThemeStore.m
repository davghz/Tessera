#import "TSInternal.h"
#import "TSIconSelection.h"
#import "TSSelection.h"
#import <notify.h>

static const NSUInteger TSStoreCacheLimit = 8192;

static NSDictionary *TSReadIconPreferences(void);

@interface TSSharedThemeStore : TSThemeStore
@end

@interface TSThemeStore ()
- (void)ts_reloadWithPreferences:(NSDictionary *)preferences;
@end

@implementation TSThemeStore {
    NSArray<NSURL *> *_roots;
    NSArray<NSString *> *_activeNames;
    NSDictionary *_iconOverrides;
    NSDictionary *_artworkPreferences, *_disabledArtwork;
    NSURL *_photoRoot;
    NSArray<TSTheme *> *_installedThemes;
    NSArray<TSTheme *> *_activeThemes;
    TSIconStyle *_iconStyle;
    NSRecursiveLock *_lock;
    NSUInteger _generation;

    NSMutableDictionary<NSString *, id> *_cache;
    NSMutableArray<NSString *> *_cacheOrder;
}

+ (NSArray<NSURL *> *)defaultRoots {
    return @[
        [NSURL fileURLWithPath:@"/var/jb/Library/Themes" isDirectory:YES],
        [NSURL fileURLWithPath:@"/var/mobile/Library/Tessera/Themes" isDirectory:YES],
    ];
}

+ (instancetype)sharedStore {
    static TSThemeStore *store = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSDictionary *prefs = TSReadIconPreferences();
        store = [[TSSharedThemeStore alloc] initWithRoots:[self defaultRoots] activeThemeNames:prefs[TSActiveThemesKey]
                                           iconOverrides:prefs[TSIconOverridesKey] photoRoot:TSIconPhotoRoot() artworkPreferences:prefs];
        static int notifyToken = 0;
        notify_register_dispatch(TSThemesChangedNotification.UTF8String,
                                 &notifyToken,
                                 dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0),
                                 ^(int token) {
                                     (void)token;
                                     [store reload];
                                 });
    });
    return store;
}

- (instancetype)initWithRoots:(NSArray<NSURL *> *)roots
             activeThemeNames:(NSArray<NSString *> *)activeNames {
    return [self initWithRoots:roots activeThemeNames:activeNames iconOverrides:nil photoRoot:TSIconPhotoRoot()];
}

- (instancetype)initWithRoots:(NSArray<NSURL *> *)roots activeThemeNames:(NSArray<NSString *> *)activeNames
                 iconOverrides:(nullable NSDictionary *)overrides photoRoot:(NSURL *)photoRoot {
    return [self initWithRoots:roots activeThemeNames:activeNames iconOverrides:overrides photoRoot:photoRoot artworkPreferences:nil];
}

- (instancetype)initWithRoots:(NSArray<NSURL *> *)roots activeThemeNames:(NSArray<NSString *> *)activeNames
                 iconOverrides:(NSDictionary *)overrides photoRoot:(NSURL *)photoRoot artworkPreferences:(NSDictionary *)preferences {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _roots = [roots copy];
    _artworkPreferences = [preferences copy];
    _iconOverrides = TSCopyIconOverrides(overrides);
    _photoRoot = [photoRoot copy];
    _activeNames = [activeNames copy];
    _installedThemes = @[];
    _activeThemes = @[];
    _iconStyle = [[TSIconStyle alloc] initWithMaskURL:nil
                                             overlayURL:nil
                                            underlayURL:nil
                                              shadowURL:nil
                                       masksThemedIcons:NO
                                     stylesUnthemedIcons:NO];
    _lock = [[NSRecursiveLock alloc] init];
    _generation = 0;
    _cache = [NSMutableDictionary dictionary];
    _cacheOrder = [NSMutableArray array];

    [_lock lock];
    [self ts_scanLocked];
    [_lock unlock];
    return self;
}

- (NSArray<TSTheme *> *)installedThemes {
    [_lock lock];
    NSArray *themes = [_installedThemes copy];
    [_lock unlock];
    return themes;
}

- (NSArray<TSTheme *> *)activeThemes {
    [_lock lock];
    NSArray *themes = [_activeThemes copy];
    [_lock unlock];
    return themes;
}

- (TSIconStyle *)iconStyle {
    [_lock lock];
    TSIconStyle *style = _iconStyle;
    [_lock unlock];
    return style;
}

- (NSUInteger)generation {
    [_lock lock];
    NSUInteger generation = _generation;
    [_lock unlock];
    return generation;
}

- (void)reload {
    [_lock lock];
    [self ts_scanLocked];
    [_lock unlock];
}

- (void)ts_reloadWithPreferences:(NSDictionary *)preferences {
    [_lock lock];
    _artworkPreferences = [preferences copy];
    _activeNames = preferences[TSActiveThemesKey];
    _iconOverrides = TSCopyIconOverrides(preferences[TSIconOverridesKey]);
    [self ts_scanLocked];
    [_lock unlock];
}

- (void)ts_scanLocked {
    _generation++;
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSMutableArray<TSTheme *> *themes = [NSMutableArray array];
    NSMutableSet<NSString *> *seenNames = [NSMutableSet set];

    for (NSURL *root in _roots) {
        NSArray<NSString *> *entries = [fileManager contentsOfDirectoryAtPath:root.path error:NULL];
        if (entries == nil) {
            continue;
        }
        for (NSString *entry in [entries sortedArrayUsingSelector:@selector(compare:)]) {
            if (![[entry pathExtension].lowercaseString isEqualToString:TSThemeDirectoryExtension()]) {
                continue;
            }
            NSString *folded = entry.lowercaseString;
            if ([seenNames containsObject:folded]) {
                continue;
            }
            NSURL *themeURL = [root URLByAppendingPathComponent:entry isDirectory:YES];
            TSTheme *theme = [TSTheme themeWithURL:themeURL];
            if (theme == nil) {
                continue;
            }
            [seenNames addObject:folded];
            [themes addObject:theme];
        }
    }

    [themes sortUsingComparator:^NSComparisonResult(TSTheme *a, TSTheme *b) {
        NSComparisonResult result = [a.name caseInsensitiveCompare:b.name];
        return result != NSOrderedSame ? result : [a.name compare:b.name];
    }];

    NSMutableDictionary<NSString *, TSTheme *> *byName = [NSMutableDictionary dictionary];
    for (TSTheme *theme in themes) {
        if (byName[theme.name] == nil) {
            byName[theme.name] = theme;
        }
    }

    NSMutableArray<TSTheme *> *active = [NSMutableArray array];
    NSMutableSet<NSString *> *activeNames = [NSMutableSet set];
    for (id candidate in _activeNames) {
        if (![candidate isKindOfClass:[NSString class]]) {
            continue;
        }
        NSString *requested = (NSString *)candidate;
        TSTheme *theme = byName[requested];
        if (theme == nil) {
            for (TSTheme *installed in themes) {
                if ([installed.name caseInsensitiveCompare:requested] == NSOrderedSame) {
                    theme = installed;
                    break;
                }
            }
        }
        if (theme == nil) {
            continue;
        }
        NSString *folded = theme.name.lowercaseString;
        if ([activeNames containsObject:folded]) {
            continue;
        }
        [activeNames addObject:folded];
        [active addObject:theme];
    }

    _installedThemes = themes;
    _activeThemes = active;
    _disabledArtwork = TSDisabledArtwork(_artworkPreferences, [themes valueForKey:@"name"]);
    [_cache removeAllObjects];
    [_cacheOrder removeAllObjects];
    _iconStyle = TSBuildIconStyle([self themesForArtwork:TSIconEffectsKey]);
}

// The generation is part of every key even though a reload also clears the table: this makes the
// invariant explicit and keeps a result from a previous generation from ever being reused.
- (nullable id)ts_cachedObjectForKey:(NSString *)key resolver:(id _Nullable (^)(void))resolver {
    [_lock lock];
    @try {
        id cached = _cache[key];
        if (cached != nil) {
            return cached == [NSNull null] ? nil : cached;
        }

        id result = resolver();

        if (_cache.count >= TSStoreCacheLimit) {
            NSUInteger removeCount = _cacheOrder.count / 4 + 1;
            for (NSUInteger i = 0; i < removeCount && _cacheOrder.count > 0; i++) {
                NSString *oldest = _cacheOrder.firstObject;
                [_cacheOrder removeObjectAtIndex:0];
                [_cache removeObjectForKey:oldest];
            }
        }

        _cache[key] = result != nil ? result : (id)[NSNull null];
        [_cacheOrder addObject:key];
        return result;
    } @finally {
        [_lock unlock];
    }
}

- (NSArray<TSTheme *> *)themesForArtwork:(NSString *)key {
    return [self ts_cachedObjectForKey:[@"artwork:" stringByAppendingString:key] resolver:^id {
        if (!self->_disabledArtwork.count) return self->_activeThemes;
        NSMutableArray *themes = [NSMutableArray array];
        for (TSTheme *theme in self->_activeThemes) {
            if (TSAllowsArtwork(self->_disabledArtwork, theme.name, key)) [themes addObject:theme];
        }
        return [themes copy];
    }];
}

- (nullable NSURL *)ts_lookupKind:(NSString *)kind
                           bundle:(NSString *)bundle
                             name:(NSString *)name
                            scale:(CGFloat)scale
                         resolver:(NSURL *_Nullable (^)(TSTheme *theme))resolver {
    NSString *key = [NSString stringWithFormat:@"%lu\037%@\037%@\037%@\037%.4f",
                                               (unsigned long)self.generation, kind, bundle ?: @"",
                                               name ?: @"", scale];
    return [self ts_cachedObjectForKey:key resolver:^id {
        NSString *group = [kind isEqual:@"icon"] ? TSAppIconsEnabledKey : TSResourceArtworkKey(bundle, name);
        for (TSTheme *theme in [self themesForArtwork:group]) {
            NSURL *result = resolver(theme);
            if (result != nil) {
                return result;
            }
        }
        return nil;
    }];
}

- (nullable NSURL *)iconURLForBundleIdentifier:(NSString *)bundleID
                                     displayName:(nullable NSString *)displayName
                                           scale:(CGFloat)scale {
    if ([self usesOriginalIconForIdentifier:bundleID]) return nil;
    TSIconMatch *custom = [self ts_customIconForIdentifier:bundleID];
    if (custom) return custom.URL;
    return [self ts_lookupKind:@"icon"
                       bundle:bundleID
                         name:displayName ?: @""
                        scale:scale
                     resolver:^NSURL *_Nullable(TSTheme *theme) {
                         return [theme iconURLForBundleIdentifier:bundleID displayName:displayName scale:scale];
                     }];
}

- (nullable NSURL *)resourceURLForName:(NSString *)name
                      bundleIdentifier:(NSString *)bundleID
                                 scale:(CGFloat)scale {
    return [self ts_lookupKind:@"resource"
                       bundle:bundleID
                         name:name
                        scale:scale
                     resolver:^NSURL *_Nullable(TSTheme *theme) {
                         return [theme resourceURLForName:name bundleIdentifier:bundleID scale:scale];
                     }];
}

- (nullable NSURL *)imageURLForName:(NSString *)name scale:(CGFloat)scale {
    return [self ts_lookupKind:@"image"
                       bundle:@""
                         name:name
                        scale:scale
                     resolver:^NSURL *_Nullable(TSTheme *theme) {
                         return [theme imageURLForName:name scale:scale];
                     }];
}

static NSString *TSIconRequestCacheKey(NSUInteger generation, NSString *kind, TSIconRequest *request) {
    return [NSString stringWithFormat:
                @"%lu\037%@\037%@\037%@\037%@\037%@\037%ld\037%ld\037%ld\037%.4f\037%.2fx%.2f",
                (unsigned long)generation, kind, request.bundleIdentifier ?: @"",
                [request.displayNames componentsJoinedByString:@"\036"],
                request.bundleDirectoryName ?: @"",
                [request.iconNames componentsJoinedByString:@"\036"],
                (long)request.role, (long)request.idiom, (long)request.presentation,
                request.scale, request.logicalSize.width, request.logicalSize.height];
}

- (BOOL)usesOriginalIconForIdentifier:(nullable NSString *)identifier {
    if (!identifier.length) return NO;
    [_lock lock];
    BOOL original = [_iconOverrides[identifier][@"Kind"] isEqual:@"original"];
    [_lock unlock];
    return original;
}

- (nullable TSIconMatch *)ts_customIconForIdentifier:(nullable NSString *)identifier {
    if (!identifier.length) return nil;
    [_lock lock];
    @try {
        NSDictionary *choice = _iconOverrides[identifier];
        if (!choice) return nil;
        return [self ts_cachedObjectForKey:[@"override:" stringByAppendingString:identifier] resolver:^id {
            if (choice[@"Theme"] && !TSAllowsArtwork(self->_disabledArtwork, choice[@"Theme"], TSAppIconsEnabledKey)) return nil;
            return TSResolveIconChoice(choice, self->_installedThemes, self->_photoRoot);
        }];
    } @finally {
        [_lock unlock];
    }
}

- (BOOL)usesCustomIconForIdentifier:(nullable NSString *)identifier {
    return [self ts_customIconForIdentifier:identifier] != nil;
}

- (nullable TSIconMatch *)iconMatchForRequest:(TSIconRequest *)request {
    NSString *key = TSIconRequestCacheKey(self.generation, @"iconMatch", request);
    return [self ts_cachedObjectForKey:key resolver:^id {
        if ([self usesOriginalIconForIdentifier:request.bundleIdentifier]) return nil;
        TSIconMatch *custom = [self ts_customIconForIdentifier:request.bundleIdentifier];
        if (custom) return custom;
        // Exact identity matches across the whole stack win before any declared fuzzy alias.
        for (TSTheme *theme in [self themesForArtwork:TSAppIconsEnabledKey]) {
            TSIconMatch *match = TSIconMatchInThemeWithFuzzy(theme, request, NO);
            if (match != nil) {
                return match;
            }
        }
        for (TSTheme *theme in [self themesForArtwork:TSAppIconsEnabledKey]) {
            TSIconMatch *match = TSIconMatchInThemeWithFuzzy(theme, request, YES);
            if (match != nil) {
                return match;
            }
        }
        return nil;
    }];
}

- (nullable TSResourceMatch *)resourceMatchForRequest:(TSResourceRequest *)request {
    NSString *key = [NSString stringWithFormat:@"%lu\037resourceMatch\037%@\037%@\037%@\037%ld\037%.4f\037%d",
                                               (unsigned long)self.generation,
                                               request.bundleIdentifier ?: @"",
                                               request.bundleDirectoryName ?: @"",
                                               request.name, (long)request.idiom, request.scale,
                                               request.allowsSharedUIKitNamespace ? 1 : 0];
    return [self ts_cachedObjectForKey:key resolver:^id {
        for (TSTheme *theme in [self themesForArtwork:TSResourceArtworkKey(request.bundleIdentifier ?: request.bundleDirectoryName, request.name)]) {
            TSResourceMatch *match = TSResourceMatchInTheme(theme, request);
            if (match != nil) {
                return match;
            }
        }
        return nil;
    }];
}

- (TSIconEffects *)effectsForRequest:(TSIconRequest *)request {
    NSString *key = [NSString stringWithFormat:@"%lu\037effects\037%ld\037%ld\037%ld\037%.4f",
                                               (unsigned long)self.generation, (long)request.role,
                                               (long)request.idiom, (long)request.presentation,
                                               request.scale];
    return [self ts_cachedObjectForKey:key resolver:^id {
        return TSResolveEffects([self themesForArtwork:TSIconEffectsKey], request);
    }];
}

- (TSDockOptions *)dockOptionsForIdiom:(TSDeviceIdiom)idiom scale:(CGFloat)scale {
    return [self dockOptionsForIdiom:idiom scale:scale screenSuffix:nil];
}

- (TSDockOptions *)dockOptionsForIdiom:(TSDeviceIdiom)idiom
                                 scale:(CGFloat)scale
                          screenSuffix:(nullable NSString *)screenSuffix {
    NSString *key = [NSString stringWithFormat:@"%lu\037dock\037%ld\037%.4f\037%@",
                                               (unsigned long)self.generation, (long)idiom, scale,
                                               screenSuffix ?: @""];
    return [self ts_cachedObjectForKey:key resolver:^id {
        return TSResolveDockOptions([self themesForArtwork:TSDockEnabledKey], idiom, scale, screenSuffix);
    }];
}

- (TSFolderOptions *)folderOptionsForName:(nullable NSString *)name idiom:(TSDeviceIdiom)idiom scale:(CGFloat)scale {
    NSString *key = [NSString stringWithFormat:@"%lu\037folders\037%ld\037%.4f\037%@",
                     (unsigned long)self.generation, (long)idiom, scale, name ?: @""];
    return [self ts_cachedObjectForKey:key resolver:^id {
        return TSResolveFolderOptions([self themesForArtwork:TSFoldersKey], name, idiom, scale);
    }];
}

- (TSBadgeOptions *)badgeOptionsForIdiom:(TSDeviceIdiom)idiom scale:(CGFloat)scale {
    NSString *key = [NSString stringWithFormat:@"%lu\037badge\037%ld\037%.4f",
                                               (unsigned long)self.generation, (long)idiom, scale];
    return [self ts_cachedObjectForKey:key resolver:^id {
        return TSResolveBadgeOptions([self themesForArtwork:TSBadgesKey], idiom, scale);
    }];
}

- (TSLabelOptions *)labelOptions {
    NSString *key = [NSString stringWithFormat:@"%lu\037labels", (unsigned long)self.generation];
    return [self ts_cachedObjectForKey:key resolver:^id {
        return TSResolveLabelOptions([self themesForArtwork:TSAppIconsEnabledKey]);
    }];
}

- (TSPageDotOptions *)pageDotOptionsForIdiom:(TSDeviceIdiom)idiom scale:(CGFloat)scale {
    NSString *key = [NSString stringWithFormat:@"%lu\037pagedots\037%ld\037%.4f",
                                               (unsigned long)self.generation, (long)idiom, scale];
    return [self ts_cachedObjectForKey:key resolver:^id {
        return TSResolvePageDotOptions([self themesForArtwork:TSPageIndicatorsKey], idiom, scale);
    }];
}

@end

static NSDictionary *TSReadIconPreferences(void) {
    CFStringRef domain = (__bridge CFStringRef)TSPreferencesDomain;
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    NSArray *keys = [@[TSActiveThemesKey, TSIconOverridesKey, TSThemeArtworkKey] arrayByAddingObjectsFromArray:TSArtworkPreferenceKeys()];
    NSDictionary *prefs = CFBridgingRelease(CFPreferencesCopyMultiple((__bridge CFArrayRef)keys, domain,
                                             kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    id names = prefs[TSActiveThemesKey], overrides = prefs[TSIconOverridesKey];
    NSMutableDictionary *safe = [prefs mutableCopy] ?: [NSMutableDictionary dictionary];
    safe[TSActiveThemesKey] = [names isKindOfClass:NSArray.class] ? names : @[];
    safe[TSIconOverridesKey] = [overrides isKindOfClass:NSDictionary.class] ? overrides : @{};
    return safe;
}

@implementation TSSharedThemeStore

- (void)reload {
    [self ts_reloadWithPreferences:TSReadIconPreferences()];
}

@end
