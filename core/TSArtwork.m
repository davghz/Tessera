#import "TSArtwork.h"
#import "TSInternal.h"
#import "TSSelection.h"

NSString *const TSThemeArtworkKey = @"DisabledThemeArtwork";
NSString *const TSAppIconsEnabledKey = @"AppIconsEnabled";
NSString *const TSWallpaperEnabledKey = @"WallpaperEnabled";
NSString *const TSDockEnabledKey = @"DockEnabled";
NSString *const TSIconEffectsKey = @"IconEffects";
NSString *const TSClockArtworkKey = @"ClockArtwork";
NSString *const TSPageIndicatorsKey = @"PageIndicators";
NSString *const TSCellularBarsKey = @"CellularBars";
NSString *const TSFoldersKey = @"Folders";
NSString *const TSBadgesKey = @"Badges";
NSString *const TSInterfaceKey = @"Interface";

NSArray<NSString *> *TSArtworkKeys(void) {
    static NSArray *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = @[TSAppIconsEnabledKey, TSIconEffectsKey, TSClockArtworkKey, TSWallpaperEnabledKey, TSDockEnabledKey,
                 TSPageIndicatorsKey, TSCellularBarsKey, TSFoldersKey, TSBadgesKey, TSInterfaceKey];
    });
    return keys;
}

NSString *TSArtworkTitle(NSString *key) {
    return @{TSAppIconsEnabledKey:@"App Icons", TSIconEffectsKey:@"Icon Masks and Effects", TSClockArtworkKey:@"Live Clock",
             TSWallpaperEnabledKey:@"Wallpaper", TSDockEnabledKey:@"Dock", TSPageIndicatorsKey:@"Page Indicators",
             TSCellularBarsKey:@"Cellular Bars", TSFoldersKey:@"Folders", TSBadgesKey:@"Badges",
             TSInterfaceKey:@"Interface Artwork"}[key];
}

BOOL TSIconSubcategory(NSString *key) {
    return [key isEqual:TSIconEffectsKey] || [key isEqual:TSClockArtworkKey];
}

NSDictionary *TSDisabledArtwork(NSDictionary *prefs, NSArray<NSString *> *installedNames) {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSDictionary *saved = prefs[TSThemeArtworkKey];
    if ([saved isKindOfClass:NSDictionary.class]) {
        for (id name in saved) {
            if (![name isKindOfClass:NSString.class] || ![saved[name] isKindOfClass:NSArray.class]) continue;
            NSMutableOrderedSet *keys = [NSMutableOrderedSet orderedSet];
            for (id key in saved[name]) if ([key isKindOfClass:NSString.class]) [keys addObject:key];
            if (keys.count) result[name] = keys.array;
        }
    } else {
        NSMutableArray *off = [NSMutableArray array];
        for (NSString *key in TSArtworkPreferenceKeys()) if (!TSPreferenceEnabled(prefs, key)) [off addObject:key];
        if (off.count) {
            NSArray *legacy = [off copy];
            for (id name in installedNames) if ([name isKindOfClass:NSString.class]) result[name] = legacy;
        }
    }
    return [result copy];
}

BOOL TSAllowsArtwork(NSDictionary *disabled, NSString *themeName, NSString *key) {
    NSArray *off = disabled[themeName];
    return ![off containsObject:key] && !(TSIconSubcategory(key) && [off containsObject:TSAppIconsEnabledKey]);
}

BOOL TSAnyThemeAllowsArtwork(NSDictionary *prefs, NSArray<NSString *> *activeNames, NSString *key) {
    if (![prefs[TSThemeArtworkKey] isKindOfClass:NSDictionary.class] || !activeNames.count)
        return TSPreferenceEnabled(prefs, key);
    NSDictionary *disabled = TSDisabledArtwork(prefs, activeNames);
    for (NSString *name in activeNames) {
        if ([name isKindOfClass:NSString.class] && TSAllowsArtwork(disabled, name, key)) return YES;
    }
    return NO;
}

BOOL TSAppArtworkRequested(NSDictionary *prefs, NSArray<NSString *> *activeNames, NSDictionary *overrides) {
    if (TSAnyThemeAllowsArtwork(prefs, activeNames, TSAppIconsEnabledKey)) return YES;
    if (![prefs[TSThemeArtworkKey] isKindOfClass:NSDictionary.class] || !TSPreferenceEnabled(prefs, TSAppIconsEnabledKey)) return NO;
    // A manual photo or alternate from a different provider survives switching off this theme's icons.
    NSDictionary *disabled = TSDisabledArtwork(prefs, activeNames);
    for (id choice in overrides.allValues) {
        if (![choice isKindOfClass:NSDictionary.class]) continue;
        if ([choice[@"Kind"] isEqual:@"photo"]) return YES;
        if ([choice[@"Kind"] isEqual:@"theme"] && [choice[@"Theme"] isKindOfClass:NSString.class] &&
            TSAllowsArtwork(disabled, choice[@"Theme"], TSAppIconsEnabledKey)) return YES;
    }
    return NO;
}

static NSString *TSArtworkStem(NSString *file) {
    NSString *stem = file.lastPathComponent.lowercaseString;
    if (TSIsImageExtension(stem.pathExtension)) stem = stem.stringByDeletingPathExtension;
    for (NSUInteger i = 0; i < 2; i++) {
        for (NSString *suffix in @[@"@3x", @"@2x", @"@1x", @"~iphone", @"~ipad"]) {
            if ([stem hasSuffix:suffix]) { stem = [stem substringToIndex:stem.length - suffix.length]; break; }
        }
    }
    return stem;
}

static BOOL TSMatchesCellularStem(NSString *stem) {
    for (NSString *prefix in @[@"black_", @"lockscreen_", @"colorongrayshadow_"]) {
        if (![stem hasPrefix:prefix]) continue;
        NSString *tail = [stem substringFromIndex:prefix.length];
        return [@[@"0_bars", @"1_bars", @"2_bars", @"3_bars", @"4_bars"] containsObject:tail];
    }
    return NO;
}

static BOOL TSDockStem(NSString *stem) {
    if ([@[@"sbdockbg-old", @"sbdockreflectionheight"] containsObject:stem]) return YES;
    NSRange dash = [stem rangeOfString:@"-"];
    NSString *base = dash.location == NSNotFound ? stem : [stem substringToIndex:dash.location];
    if (![@[@"sbdock", @"sbdockbg", @"sbdockmask", @"moderndockmask", @"moderndockoverlay"] containsObject:base]) return NO;
    if (dash.location == NSNotFound) return YES;
    NSString *suffix = [stem substringFromIndex:NSMaxRange(dash)];
    if ([suffix isEqual:@"landscape"]) return YES;
    return suffix.length > 1 && [suffix hasSuffix:@"h"] &&
        [[suffix substringToIndex:suffix.length - 1] rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
}

NSString *TSResourceArtworkKey(NSString *owner, NSString *name) {
    NSString *stem = TSArtworkStem(name);
    NSString *bundle = owner.lowercaseString;
    BOOL fallback = !bundle.length || [bundle isEqual:@"fallback"];
    BOOL sb = fallback || [@[@"com.apple.springboard", @"springboard.app", @"springboard"] containsObject:bundle];
    BOOL mobileIcons = fallback || [@[@"com.apple.mobileicons.framework", @"mobileicons.framework", @"mobileicons"] containsObject:bundle];
    BOOL uiKit = fallback || [bundle containsString:@"uikit"] || [bundle isEqual:@"uiimages"];
    if (uiKit && TSMatchesCellularStem(stem)) return TSCellularBarsKey;
    if ((uiKit && [@[@"uipageindicator", @"uipageindicatorcurrent"] containsObject:stem]) ||
        (sb && [@[@"sbsearchpageindicator", @"sbsearchpageindicatorcurrent"] containsObject:stem])) return TSPageIndicatorsKey;
    if (sb && TSDockStem(stem)) return TSDockEnabledKey;
    if (sb) {
        NSString *clock = [stem hasPrefix:@"modern"] ? [stem substringFromIndex:6] : stem;
        if ([@[@"clockiconbackgroundsquare", @"clockiconbackgroundsquare-large", @"clockiconhourhand",
               @"clockiconminutehand", @"clockiconsecondhand", @"clockiconblackdot", @"clockiconreddot"] containsObject:clock])
            return TSClockArtworkKey;
        if ([stem hasPrefix:@"anemfoldericonbg-"] || [@[@"anemfoldericonbg", @"anemfolderbackground", @"foldericonbg",
            @"folderswitcherbg", @"folderdropbg"] containsObject:stem]) return TSFoldersKey;
        if ([stem isEqual:@"sbbadgebg"]) return TSBadgesKey;
    }
    if ((mobileIcons || sb) && [@[@"appiconmask", @"spotlightappiconmask", @"notificationappiconmask", @"tableiconmask",
        @"appiconshadow", @"appiconoverlay", @"appiconunderlay", @"appiconunderlayspringboard"] containsObject:stem]) return TSIconEffectsKey;
    if (![bundle containsString:@"controlcenter"] &&
        ([stem isEqual:@"icon"] || [stem hasPrefix:@"icon-"] || [stem hasPrefix:@"appicon"])) return TSAppIconsEnabledKey;
    return TSInterfaceKey;
}

NSString *TSArtworkKeyForPath(NSString *relative) {
    NSArray *parts = relative.lowercaseString.pathComponents;
    NSString *stem = TSArtworkStem(parts.lastObject);
    NSString *dir = parts.firstObject;
    if (parts.count == 1) {
        if (![dir.pathExtension isEqual:@"png"] && ![dir.pathExtension isEqual:@"jpg"]) return nil;
        if ([stem isEqual:@"dock"] && [dir isEqual:@"dock.png"]) return TSDockEnabledKey;
        if ([stem isEqual:@"wallpaper"] || [stem isEqual:@"lockbackground"]) return TSWallpaperEnabledKey;
        if ([stem hasPrefix:@"page"] && stem.length > 4 &&
            [[stem substringFromIndex:4] rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound)
            return TSWallpaperEnabledKey;
        return nil;
    }
    if ([dir isEqual:@"alternates"] || (parts.count == 2 && ([dir isEqual:@"icons"] ||
        ([dir isEqual:@"iconbundles"] && ![stem isEqual:@"icon"])))) return TSAppIconsEnabledKey;
    if (parts.count == 2 && [dir isEqual:@"anemoneeffects"] && [@[@"iphoneoverlay",@"iphoneunderlay",@"iphoneshadow",@"iphoneunderlayspringboard",
        @"ipadoverlay",@"ipadunderlay",@"ipadshadow",@"ipadunderlayspringboard"] containsObject:stem]) return TSIconEffectsKey;
    BOOL dots = [@[@"anempagedots",@"sbpagedots",@"pagedots"] containsObject:dir] ||
                (parts.count > 2 && [parts[1] isEqual:@"com.magicdots.images"]);
    if (dots) return [@[@"dot_currentsb",@"dot_pagessb",@"dot_current",@"dot_pages",@"spotlight_current",@"spotlight_pages"] containsObject:stem] ? TSPageIndicatorsKey : nil;
    if ([dir isEqual:@"iconbundles"]) return nil;
    if (([dir isEqual:@"bundles"] || [dir isEqual:@"folders"]) && parts.count >= 3)
        return TSResourceArtworkKey(parts[1], parts.lastObject);
    if ([dir isEqual:@"uiimages"] || [dir isEqual:@"fallback"] || [dir containsString:@"."] ||
        ([dir isEqual:@"files"] && parts.count > 3 && [parts[2] isEqual:@"calculator.app"]))
        return TSResourceArtworkKey(dir, parts.lastObject);
    return nil;
}

NSArray<NSString *> *TSDetectedArtwork(TSTheme *theme) {
    NSMutableSet *found = [NSMutableSet set];
    NSURL *root = theme.URL.URLByResolvingSymlinksInPath;
    NSString *prefix = [root.path stringByAppendingString:@"/"];
    NSDirectoryEnumerator *files = [NSFileManager.defaultManager enumeratorAtURL:root
        includingPropertiesForKeys:@[NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey]
        options:NSDirectoryEnumerationSkipsHiddenFiles | NSDirectoryEnumerationProducesRelativePathURLs errorHandler:nil];
    for (NSURL *url in files) @autoreleasepool {
        if (!TSIsImageExtension(url.pathExtension)) continue;
        // Foundation may enumerate /var/mobile as /private/var/mobile. Preserve the logical
        // artwork name and check the resolved file against the resolved root independently.
        NSString *key = TSArtworkKeyForPath(url.relativePath);
        if (!key || [found containsObject:key]) continue;
        NSURL *resolved = url.URLByResolvingSymlinksInPath;
        NSNumber *regular = nil;
        if (![resolved.path hasPrefix:prefix] || ![resolved getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil] || !regular.boolValue) continue;
        CGSize pixels = TSImagePixelSizeAtURL(resolved);
        if (pixels.width > 0 && pixels.height > 0) [found addObject:key];
    }
    // Style-only components can also supply an appearance without shipping a bitmap.
    for (NSString *key in theme.info) {
        if ([@[@"CalendarIconDaySettings",@"CalendarIconDateSettings",@"CalendarIconDayStyle",@"CalendarIconDateStyle",
               @"IconLabelSettings",@"DockedIconLabelStyle",@"UndockedIconLabelStyle",@"UndockedIconLabels",@"IconAlpha"] containsObject:key]) [found addObject:TSAppIconsEnabledKey];
        if ([@[@"BadgeSettings",@"BadgeStyle",@"ThemeLib-BadgeSettings"] containsObject:key]) [found addObject:TSBadgesKey];
        if ([key hasPrefix:@"Folder"] && ([key containsString:@"MaskRadius"] || [key containsString:@"Alpha"])) [found addObject:TSFoldersKey];
        if ([@[@"FloatyDockBackgroundRadius",@"HideDockLabels",@"DockReflectIcons",@"DockReflections",@"DockReflectionAlpha",
               @"DockReflectionOffset",@"DockBlurReflections",@"DockBlurReflectionsFactor",@"DockReflectionHeight",@"DockOffsetX",
               @"DockOffsetY",@"DockScale",@"DockMode"] containsObject:key]) [found addObject:TSDockEnabledKey];
    }
    if ([found containsObject:TSClockArtworkKey] || [found containsObject:TSIconEffectsKey]) [found addObject:TSAppIconsEnabledKey];
    NSMutableArray *ordered = [NSMutableArray array];
    for (NSString *key in TSArtworkKeys()) if ([found containsObject:key]) [ordered addObject:key];
    return [ordered copy];
}
