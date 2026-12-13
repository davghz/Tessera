#import "TSTweak.h"
#import "TSFolders.h"
#import "TSOrnaments.h"
#import "TSShareArtwork.h"
#import "TSAppInterface.h"
#import "TSInterfacePublication.h"
#import "TSWallpaperViews.h"
#import "TSAlternatePicker.h"
#import "TSOverrideWatch.h"
#import "TSControlCenter.h"
#import "TSLockShortcuts.h"
#import "../core/TSIconSelection.h"
#import "../core/TSSelection.h"
#import <notify.h>
#import <os/log.h>
#import <stdatomic.h>
#import <string.h>

static _Atomic(bool) gEnabled;
static _Atomic(bool) gAppIconsEnabled, gWallpaperEnabled, gDockEnabled;
static _Atomic(uint64_t) gGeneration;
static NSArray *gActiveNames;
static NSDictionary *gIconOverrides, *gArtworkPreferences;
static TSThemeStore *gStore;
static NSDictionary *gShareSnapshot;

NSDictionary *TSCurrentShareSnapshot(void) {
    @synchronized (TSThemeStore.class) { return gShareSnapshot; }
}

void TSSetAppInterfaceEnabled(BOOL enabled) {
    atomic_store(&gEnabled, enabled);
    atomic_fetch_add(&gGeneration, 1);
}

BOOL TSEnabled(void) { return atomic_load(&gEnabled); }
BOOL TSAppIconsEnabled(void) { return TSEnabled() && atomic_load(&gAppIconsEnabled); }
BOOL TSWallpaperEnabled(void) { return TSEnabled() && atomic_load(&gWallpaperEnabled); }
BOOL TSDockEnabled(void) { return TSEnabled() && atomic_load(&gDockEnabled); }
uint64_t TSGeneration(void) { return atomic_load(&gGeneration); }

TSThemeStore *TSStore(void) {
    // Explicit stores never reload from an independent notification handler. A retained store
    // remains a consistent snapshot even when a drawing thread overlaps a second Apply.
    @synchronized (TSThemeStore.class) {
        if (!gStore) {
            gStore = [[TSThemeStore alloc] initWithRoots:TSThemeStore.defaultRoots activeThemeNames:gActiveNames ?: @[]
                                          iconOverrides:gIconOverrides ?: @{} photoRoot:TSIconPhotoRoot() artworkPreferences:gArtworkPreferences];
#if TS_TRACE_CLIENTS
            TSLog(@"store generation %llu selected %@ readable %@", (unsigned long long)TSGeneration(),
                  gActiveNames, [gStore.activeThemes valueForKey:@"name"]);
            for (NSURL *root in TSThemeStore.defaultRoots) {
                NSError *error = nil;
                NSArray *installed = [NSFileManager.defaultManager contentsOfDirectoryAtURL:root
                                          includingPropertiesForKeys:nil options:0 error:&error];
                TSLog(@"theme root %@ entries %lu error %@", root.path, (unsigned long)installed.count, error);
            }
#endif
        }
        return gStore;
    }
}

static BOOL TSMatches(Class cls, SEL selector, const char *encoding) {
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    const char *actual = method ? method_getTypeEncoding(method) : NULL;
    return actual && strcmp(actual, encoding) == 0;
}

BOOL TSMethodMatches(id receiver, SEL selector, const char *encoding) {
    return receiver && TSMatches(object_getClass(receiver), selector, encoding);
}

BOOL TSHookChecked(Class target, SEL selector, const char *encoding, IMP replacement, IMP *original) {
    if (!TSMatches(target, selector, encoding)) return NO;
    MSHookMessageEx(target, selector, replacement, original);
    return *original != NULL;
}

void TSLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    os_log(OS_LOG_DEFAULT, "Tessera: %{public}@", line);
#if TS_TRACE_CLIENTS
    // Per-process trace for the on-device acceptance build. Keep I/O out of release builds.
    @synchronized (TSThemeStore.class) {
        static NSFileHandle *trace;
        if (!trace) {
            NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"Tessera-%@.log", NSProcessInfo.processInfo.processName]];
            [NSFileManager.defaultManager createFileAtPath:path contents:nil attributes:nil];
            trace = [NSFileHandle fileHandleForWritingAtPath:path];
        }
        [trace writeData:[[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
    }
#endif
}

static const char *const TSSelectionPublished = "com.davgz.tessera/selection-published";

static void TSLoadPreferences(BOOL springBoard, BOOL readPublished) {
    CFStringRef domain = (__bridge CFStringRef)TSPreferencesDomain;
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    NSArray *keys = [@[@"Enabled", TSActiveThemesKey, TSIconOverridesKey, TSThemeArtworkKey] arrayByAddingObjectsFromArray:TSArtworkPreferenceKeys()];
    NSDictionary *prefs = CFBridgingRelease(CFPreferencesCopyMultiple((__bridge CFArrayRef)keys, domain,
                                            kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    NSDictionary *selection = prefs;
    id names = prefs[TSActiveThemesKey], overrides = prefs[TSIconOverridesKey];
    NSDictionary *snapshot = readPublished ? TSShareSnapshot() : nil;
    if ([snapshot[TSActiveThemesKey] isKindOfClass:NSArray.class]) {
        names = snapshot[TSActiveThemesKey];
        selection = snapshot;
    }
    @synchronized (TSThemeStore.class) {
        gShareSnapshot = snapshot;
        gArtworkPreferences = selection;
        gActiveNames = [names isKindOfClass:NSArray.class] ? [names copy] : @[];
        gIconOverrides = [overrides isKindOfClass:NSDictionary.class] ? [overrides copy] : @{};
        gStore = nil;
        atomic_store(&gAppIconsEnabled, snapshot ? TSPreferenceEnabled(snapshot, TSAppIconsEnabledKey) :
                     TSAppArtworkRequested(selection, gActiveNames, gIconOverrides));
        atomic_store(&gWallpaperEnabled, TSAnyThemeAllowsArtwork(selection, gActiveNames, TSWallpaperEnabledKey));
        atomic_store(&gDockEnabled, TSAnyThemeAllowsArtwork(selection, gActiveNames, TSDockEnabledKey));
        atomic_store(&gEnabled, TSPreferenceEnabled(selection, @"Enabled"));
        atomic_fetch_add(&gGeneration, 1);
    }
    if (springBoard) {
        TSObserveIconProviders(TSThemeStore.defaultRoots, TSAppIconsEnabled() ? gIconOverrides : @{});
        NSDictionary *disabled = TSDisabledArtwork(selection, gActiveNames);
        TSSharePublish(gActiveNames, TSEnabled(), TSAppIconsEnabled(), disabled);
        TSInterfacePublish(gActiveNames, TSEnabled(), disabled);
    }
}

static id TSObject(id receiver, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (!TSMethodMatches(receiver, selector, "@16@0:8")) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(receiver, selector);
}

static void TSReloadBatch(NSArray *icons, NSUInteger start, uint64_t generation) {
    if (generation != TSGeneration()) {
#if TS_TRACE_CLIENTS
        TSLog(@"Apply %llu superseded after %lu of %lu", (unsigned long long)generation,
              (unsigned long)start, (unsigned long)icons.count);
#endif
        return;
    }
    SEL reload = NSSelectorFromString(@"reloadIconImage");
    NSUInteger end = MIN(start + 12, icons.count);
    for (NSUInteger i = start; i < end; i++) {
        id icon = icons[i];
        if (TSMethodMatches(icon, reload, "v16@0:8"))
            ((void (*)(id, SEL))objc_msgSend)(icon, reload);
    }
    if (end < icons.count) {
        dispatch_async(dispatch_get_main_queue(), ^{ TSReloadBatch(icons, end, generation); });
    }
}

static void TSReloadSpringBoard(void) {
    TSSpringBoardIconsFlush();
    TSDecorRefresh();
    TSCellularRefresh();
    TSFoldersRefresh();
    TSWallpaperRefresh();
    TSControlCenterFlush();
    TSLockShortcutsFlush();
    id controller = TSObject(NSClassFromString(@"SBIconController"), @"sharedInstance");
    id leaves = TSObject(TSObject(controller, @"model"), @"leafIcons");
    if (![leaves conformsToProtocol:@protocol(NSFastEnumeration)]) return;
    NSMutableArray *icons = [NSMutableArray array];
    for (id icon in leaves) [icons addObject:icon];
#if TS_TRACE_CLIENTS
    TSLog(@"Apply %llu starting with %lu leaves", (unsigned long long)TSGeneration(), (unsigned long)icons.count);
#endif
    TSReloadBatch([icons copy], 0, TSGeneration());
}

__attribute__((constructor)) static void TesseraInit(void) {
    @autoreleasepool {
        NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
        if (bundle && TSAppInterfaceStart(bundle)) return;
        BOOL springBoard = [bundle isEqualToString:@"com.apple.springboard"];
        if (!springBoard && ![bundle isEqualToString:@"com.apple.Preferences"] &&
            ![bundle isEqualToString:@"com.apple.Spotlight"] &&
            ![bundle isEqualToString:@"com.apple.ios.StoreKitUIService"]) return;
        BOOL readPublished = [bundle isEqualToString:@"com.apple.ios.StoreKitUIService"];
        int token;
        notify_register_dispatch(readPublished ? TSSelectionPublished : TSThemesChangedNotification.UTF8String, &token, dispatch_get_main_queue(), ^(__unused int t) {
            TSLoadPreferences(springBoard, readPublished);
            TSClientsFlush();
            if (springBoard) TSReloadSpringBoard();
        });
        TSLoadPreferences(springBoard, readPublished);
        TSClientsInstall();
        if (springBoard) {
            TSSpringBoardIconsInstall();
            TSAlternatePickerInstall();
            TSDecorInstall();
            TSCellularInstall();
            TSFoldersInstall();
            TSWallpaperInstall();
            TSControlCenterInstall();
            TSLockShortcutsInstall();
        }
    }
}
