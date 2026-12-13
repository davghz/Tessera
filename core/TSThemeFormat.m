// Theme format knowledge lives here, in one table, on purpose.
//
// Every path pattern and Info.plist key below is annotated with the section of
// docs/THEME-FORMAT.md that establishes it. Corrections 2-6 change the ordering and the request
// objects; the older URL-returning entry points keep their established behaviour.
#import "TSInternal.h"
#import <float.h>

static NSString *const kTSFormatTable[TSFormatCount] = {
    // App icon inputs (THEME-FORMAT.md "App icon inputs").
    [TSFormatIconPath] = @"IconBundles/%@%@",
    [TSFormatIconBundlesDirectoryPath] = @"IconBundles",
    [TSFormatLegacyIconPath] = @"Icons/%@",
    // Bundle images, Settings and compiled catalogs (THEME-FORMAT.md "Bundle images...").
    [TSFormatBundleResourcePath] = @"Bundles/%@/%@",
    [TSFormatBundleDirectoryPath] = @"Bundles/%@",
    [TSFormatFolderResourcePath] = @"Folders/%@/%@",
    [TSFormatFoldersDirectoryPath] = @"Folders",
    [TSFormatLooseImagePath] = @"UIImages/%@",
    [TSFormatLooseImagesDirectoryPath] = @"UIImages",
    // Masks, overlays, shadows and underlays (THEME-FORMAT.md "Masks, overlays...").
    [TSFormatStyleAssetDirectoryPath] = @"Bundles/%@",
    [TSFormatAnemoneEffectsDirectoryPath] = @"AnemoneEffects",
    [TSFormatPageDotsDirectoryPath] = @"ANEMPageDots",
    [TSFormatSBPageDotsDirectoryPath] = @"SBPageDots",
    [TSFormatPageDotsAliasDirectoryPath] = @"PageDots",
    [TSFormatMagicDotsDirectoryPath] = @"Bundles/com.magicdots.images",
    [TSFormatInfoPlistName] = @"Info.plist",
    [TSFormatThemeExtension] = @"theme",
    [TSFormatMobileIconsBundleIdentifier] = @"com.apple.mobileicons.framework",
    [TSFormatSpringBoardBundleIdentifier] = @"com.apple.springboard",
    [TSFormatLargeSuffix] = @"-large",
    [TSFormatMaskBaseName] = @"AppIconMask",
    [TSFormatNotificationMaskBaseName] = @"NotificationAppIconMask",
    [TSFormatSpotlightMaskBaseName] = @"SpotlightAppIconMask",
    [TSFormatTableMaskBaseName] = @"TableIconMask",
    [TSFormatOverlayBaseName] = @"AppIconOverlay",
    [TSFormatUnderlayBaseName] = @"AppIconUnderlay",
    [TSFormatSpringBoardUnderlayBaseName] = @"AppIconUnderlaySpringBoard",
    [TSFormatShadowBaseName] = @"AppIconShadow",
    // SpringBoard artwork and label styles (THEME-FORMAT.md "SpringBoard artwork...").
    [TSFormatDockBackgroundBaseName] = @"SBDockBG",
    [TSFormatDockBackgroundOldBaseName] = @"SBDockBG-old",
    [TSFormatDockAliasBaseName] = @"SBDock",
    [TSFormatDockMaskAliasBaseName] = @"SBDockMask",
    [TSFormatDockReflectionHeightBaseName] = @"SBDockReflectionHeight",
    [TSFormatModernDockMaskBaseName] = @"ModernDockMask",
    [TSFormatModernDockOverlayBaseName] = @"ModernDockOverlay",
    [TSFormatSummerBoardDockName] = @"Dock",
    [TSFormatBadgeBackgroundBaseName] = @"SBBadgeBG",
    [TSFormatPageDotCurrentSB] = @"Dot_CurrentSB",
    [TSFormatPageDotCurrent] = @"Dot_Current",
    [TSFormatPageDotPagesSB] = @"Dot_PagesSB",
    [TSFormatPageDotPages] = @"Dot_Pages",
    [TSFormatPageDotSpotlightCurrent] = @"Spotlight_Current",
    [TSFormatPageDotSpotlightPages] = @"Spotlight_Pages",
    // Plist options and typed dictionaries (THEME-FORMAT.md correction 5).
    [TSFormatMaskIconsKey] = @"IB-MaskIcons",
    [TSFormatStyleUnthemedIconsKey] = @"IB-StyleUnthemedIcons",
    [TSFormatDockModeKey] = @"DockMode",
    [TSFormatHideDockLabelsKey] = @"HideDockLabels",
    [TSFormatDockReflectIconsKey] = @"DockReflectIcons",
    [TSFormatDockReflectionsKey] = @"DockReflections",
    [TSFormatDockBlurReflectionsKey] = @"DockBlurReflections",
    [TSFormatDockReflectionOffsetKey] = @"DockReflectionOffset",
    [TSFormatDockBlurReflectionsFactorKey] = @"DockBlurReflectionsFactor",
    [TSFormatDockReflectionAlphaKey] = @"DockReflectionAlpha",
    [TSFormatDockReflectionHeightKey] = @"DockReflectionHeight",
    [TSFormatDockOffsetXKey] = @"DockOffsetX",
    [TSFormatDockOffsetYKey] = @"DockOffsetY",
    [TSFormatDockScaleKey] = @"DockScale",
    [TSFormatFloatyDockBackgroundRadiusKey] = @"FloatyDockBackgroundRadius",
    [TSFormatBadgeSettingsKey] = @"BadgeSettings",
    [TSFormatThemeLibBadgeSettingsKey] = @"ThemeLib-BadgeSettings",
    [TSFormatBadgeStyleKey] = @"BadgeStyle",
    [TSFormatIconLabelSettingsKey] = @"IconLabelSettings",
    [TSFormatDockedIconLabelStyleKey] = @"DockedIconLabelStyle",
    [TSFormatUndockedIconLabelStyleKey] = @"UndockedIconLabelStyle",
    [TSFormatUndockedIconLabelsKey] = @"UndockedIconLabels",
    [TSFormatIconAlphaKey] = @"IconAlpha",
    [TSFormatFolderGridImageAlphaKey] = @"FolderGridImageAlpha",
    [TSFormatFolderClosedBaseName] = @"ANEMFolderIconBG",
    [TSFormatFolderOpenBaseName] = @"ANEMFolderBackground",
    [TSFormatFolderClassicClosedBaseName] = @"FolderIconBG",
    [TSFormatFolderClassicOpenBaseName] = @"FolderSwitcherBG",
    [TSFormatFolderDropBaseName] = @"FolderDropBG",
    [TSFormatFolderIconMaskRadiusKey] = @"FolderIconMaskRadius",
    [TSFormatFolderIconMaskRadiusPadKey] = @"FolderIconMaskRadius~ipad",
    [TSFormatFolderIconMaskRadiusPadProKey] = @"FolderIconMaskRadius~ipadpro",
    // Label dictionary member spellings (THEME-FORMAT.md "Label dictionary types and defaults").
    [TSFormatFontNameKey] = @"FontName",
    [TSFormatFontSizeKey] = @"FontSize",
    [TSFormatFontWeightKey] = @"FontWeight",
    [TSFormatTextColorKey] = @"TextColor",
    [TSFormatTextCaseKey] = @"TextCase",
    [TSFormatTextXoffsetKey] = @"TextXoffset",
    [TSFormatTextYoffsetKey] = @"TextYoffset",
    [TSFormatWidthChangeKey] = @"WidthChange",
    [TSFormatHeightChangeKey] = @"HeightChange",
    [TSFormatShadowColorKey] = @"ShadowColor",
    [TSFormatShadowXoffsetKey] = @"ShadowXoffset",
    [TSFormatShadowYoffsetKey] = @"ShadowYoffset",
    [TSFormatShadowBlurRadiusKey] = @"ShadowBlurRadius",
    // Theme metadata (THEME-FORMAT.md "Discovery, metadata and conflicts").
    [TSFormatDisplayNameKey] = @"CFBundleDisplayName",
    [TSFormatNameKey] = @"Name",
    [TSFormatAuthorKey] = @"Author",
    [TSFormatCFBundleAuthorKey] = @"CFBundleAuthor",
    [TSFormatVersionKey] = @"Version",
    [TSFormatCFBundleVersionKey] = @"CFBundleVersion",
    [TSFormatCFBundleShortVersionKey] = @"CFBundleShortVersionString",
};

NSString *TSFormatValue(TSFormatKey key) {
    return kTSFormatTable[key];
}

static NSString *TSFormat(TSFormatKey key) {
    return TSFormatValue(key);
}

NSString *TSInfoPlistFileName(void) {
    return TSFormat(TSFormatInfoPlistName);
}

NSString *TSThemeDirectoryExtension(void) {
    return TSFormat(TSFormatThemeExtension);
}

static NSString *TSLowercase(NSString *string) {
    return [string lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];
}

BOOL TSIsImageExtension(NSString *extension) {
    NSString *lower = TSLowercase(extension);
    return [lower isEqualToString:@"png"] || [lower isEqualToString:@"jpg"] || [lower isEqualToString:@"jpeg"];
}

// The old URL-returning declarations keep their exact scale ordering: an exact match, then the
// next higher scale, then lower scales. New request objects use the descending order required by
// THEME-FORMAT.md correction 2 ("requested scale first ... then other scales descending").
static double TSLegacyScaleRank(NSInteger candidate, CGFloat requested) {
    if (fabs((double)candidate - (double)requested) < 0.001) {
        return 0.0;
    }
    if ((CGFloat)candidate > requested) {
        return 1.0 + ((CGFloat)candidate - requested) * 0.01;
    }
    return 2.0 + (requested - (CGFloat)candidate) * 0.01;
}

static double TSDescendingScaleRank(NSInteger candidate, CGFloat requested) {
    if (fabs((double)candidate - (double)requested) < 0.001) {
        return 0.0;
    }
    return 100.0 - (double)candidate;
}

NSArray<NSNumber *> *TSSortedScales(CGFloat requested) {
    if (requested == 2.0) {
        return @[ @2, @3, @1 ];
    }
    if (requested == 3.0) {
        return @[ @3, @2, @1 ];
    }
    if (requested == 1.0) {
        return @[ @1, @2, @3 ];
    }
    NSArray<NSNumber *> *scales = @[ @1, @2, @3 ];
    return [scales sortedArrayUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        double ra = TSLegacyScaleRank(a.integerValue, requested);
        double rb = TSLegacyScaleRank(b.integerValue, requested);
        if (ra < rb) {
            return NSOrderedAscending;
        }
        if (ra > rb) {
            return NSOrderedDescending;
        }
        return [a compare:b];
    }];
}

NSArray<NSNumber *> *TSSortedScalesDescending(CGFloat requested) {
    if (requested == 3.0) {
        return @[ @3, @2, @1 ];
    }
    if (requested == 2.0) {
        return @[ @2, @3, @1 ];
    }
    if (requested == 1.0) {
        return @[ @1, @3, @2 ];
    }
    NSArray<NSNumber *> *scales = @[ @1, @2, @3 ];
    return [scales sortedArrayUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        double ra = TSDescendingScaleRank(a.integerValue, requested);
        double rb = TSDescendingScaleRank(b.integerValue, requested);
        if (ra < rb) {
            return NSOrderedAscending;
        }
        if (ra > rb) {
            return NSOrderedDescending;
        }
        return [a compare:b];
    }];
}

// Static suffix lists avoid formatting several short strings for every SpringBoard icon.
// Order from THEME-FORMAT.md "App icon inputs": native idiom before no idiom; at 1x the tails are
// "~iphone" and empty; at 2x/3x they are "@Nx~iphone", "~iphone@Nx" and "@Nx". "@1x" is retained
// as a compatibility spelling only at the end of the 1x list.
NSArray<NSString *> *TSSuffixesForScale(NSInteger scale, TSDeviceIdiom idiom) {
    if (idiom == TSDeviceIdiomPad) {
        switch (scale) {
            case 1:
                return @[ @"~ipad", @"", @"@1x~ipad", @"~ipad@1x", @"@1x" ];
            case 2:
                return @[ @"@2x~ipad", @"~ipad@2x", @"@2x" ];
            default:
                return @[ @"@3x~ipad", @"~ipad@3x", @"@3x" ];
        }
    }
    switch (scale) {
        case 1:
            return @[ @"~iphone", @"", @"@1x~iphone", @"~iphone@1x", @"@1x" ];
        case 2:
            return @[ @"@2x~iphone", @"~iphone@2x", @"@2x" ];
        default:
            return @[ @"@3x~iphone", @"~iphone@3x", @"@3x" ];
    }
}

// Removes one trailing "~iphone"/"~ipad" from `stem`, if present.
static NSString *TSStripIdiomSuffix(NSString *stem, BOOL *hasIdiom, TSDeviceIdiom *idiom) {
    NSString *lower = TSLowercase(stem);
    if ([lower hasSuffix:@"~iphone"]) {
        *hasIdiom = YES;
        *idiom = TSDeviceIdiomPhone;
        return [stem substringToIndex:stem.length - 7];
    }
    if ([lower hasSuffix:@"~ipad"]) {
        *hasIdiom = YES;
        *idiom = TSDeviceIdiomPad;
        return [stem substringToIndex:stem.length - 5];
    }
    return stem;
}

// Removes one trailing "@1x"/"@2x"/"@3x" from `stem`, if present.
static NSString *TSStripScaleSuffix(NSString *stem, NSInteger *scale, BOOL *hasScale) {
    if (stem.length < 3) {
        return stem;
    }
    NSString *lower = TSLowercase(stem);
    unichar x = [lower characterAtIndex:lower.length - 1];
    unichar digit = [lower characterAtIndex:lower.length - 2];
    unichar at = [lower characterAtIndex:lower.length - 3];
    if (at == '@' && (digit >= '1' && digit <= '3') && x == 'x') {
        *scale = (NSInteger)(digit - '0');
        *hasScale = YES;
        return [stem substringToIndex:stem.length - 3];
    }
    return stem;
}

CGFloat TSSourceScaleForFileName(NSString *fileName) {
    NSString *stem = [fileName stringByDeletingPathExtension];
    BOOL hasIdiom = NO;
    BOOL hasScale = NO;
    NSInteger scale = 1;
    TSDeviceIdiom idiom = TSDeviceIdiomPhone;
    for (NSInteger pass = 0; pass < 3; pass++) {
        NSString *before = stem;
        stem = TSStripIdiomSuffix(stem, &hasIdiom, &idiom);
        stem = TSStripScaleSuffix(stem, &scale, &hasScale);
        if ([stem isEqualToString:before]) {
            break;
        }
    }
    (void)hasIdiom;
    (void)idiom;
    return hasScale ? (CGFloat)scale : 1.0;
}

// Splits a request into the part of the file name that never varies, and its extension (if the
// request carried an image extension). Scale and idiom suffixes in the request are only hints:
// the caller's `scale` and device idiom decide what is returned.
static NSString *TSRequestStem(NSString *fileName, NSString *_Nullable *_Nullable extensionOut) {
    NSString *extension = [fileName pathExtension];
    NSString *stem = fileName;
    if (extension.length > 0 && TSIsImageExtension(extension)) {
        stem = [fileName stringByDeletingPathExtension];
    } else {
        extension = nil;
    }

    // Accept both "Foo@2x~iphone" and a sloppy "Foo~iphone@2x".
    BOOL hasIdiom = NO;
    BOOL hasScale = NO;
    NSInteger scale = 1;
    TSDeviceIdiom idiom = TSDeviceIdiomPhone;
    for (NSInteger pass = 0; pass < 3; pass++) {
        NSString *before = stem;
        stem = TSStripIdiomSuffix(stem, &hasIdiom, &idiom);
        stem = TSStripScaleSuffix(stem, &scale, &hasScale);
        if ([stem isEqualToString:before]) {
            break;
        }
    }
    (void)hasIdiom;
    (void)hasScale;
    (void)scale;
    (void)idiom;

    if (extensionOut != NULL) {
        *extensionOut = extension;
    }
    return stem;
}

static NSURL *TSResolveInDirectoryOrdered(TSTheme *theme,
                                          NSString *directory,
                                          NSString *requestName,
                                          CGFloat scale,
                                          TSDeviceIdiom idiom,
                                          BOOL descending) {
    NSString *lastComponent = [requestName lastPathComponent];
    NSString *subdirectory = [requestName stringByDeletingLastPathComponent];
    if ([subdirectory isEqualToString:@"."] || subdirectory.length == 0) {
        subdirectory = nil;
    }

    NSString *extension = nil;
    NSString *stem = TSRequestStem(lastComponent, &extension);
    NSArray<NSString *> *extensions = extension != nil ? @[ extension ] : @[ @"png", @"jpg", @"jpeg" ];
    NSString *actualDirectory = subdirectory != nil
                                    ? [directory stringByAppendingPathComponent:subdirectory]
                                    : directory;

    NSArray<NSNumber *> *scales = descending ? TSSortedScalesDescending(scale)
                                             : TSSortedScales(scale);
    for (NSNumber *scaleNumber in scales) {
        NSURL *URL = [theme ts_firstURLInDirectory:actualDirectory
                                          baseName:stem
                                          suffixes:TSSuffixesForScale(scaleNumber.integerValue, idiom)
                                        extensions:extensions];
        if (URL != nil) {
            return URL;
        }
    }

    // A request without an extension may name a file that exists exactly as given, and a request
    // with an explicit scale suffix may be the only spelling on disk.
    return [theme ts_firstURLInDirectory:actualDirectory
                                baseName:lastComponent
                                suffixes:@[ @"" ]
                              extensions:@[ @"" ]];
}

static NSURL *TSResolveInDirectory(TSTheme *theme,
                                   NSString *directory,
                                   NSString *requestName,
                                   CGFloat scale,
                                   TSDeviceIdiom idiom) {
    return TSResolveInDirectoryOrdered(theme, directory, requestName, scale, idiom, NO);
}

// New request semantics: an explicit spelling such as Artwork/Controls/add@3x~iphone.png is the
// first candidate inside its path family (THEME-FORMAT.md correction 4 / "Bundle images...").
static NSURL *TSResolveRequestedNameInDirectory(TSTheme *theme,
                                                NSString *directory,
                                                NSString *requestName,
                                                CGFloat scale,
                                                TSDeviceIdiom idiom) {
    if (requestName.length == 0) {
        return nil;
    }
    NSString *relative = [directory stringByAppendingPathComponent:requestName];
    NSURL *exact = [theme ts_URLForRelativePath:relative];
    if (exact != nil) {
        return exact;
    }
    NSURL *nested = TSResolveInDirectoryOrdered(theme, directory, requestName, scale, idiom, YES);
    if (nested != nil) {
        return nested;
    }
    // SnowBoard UI accepts a nested request as a flattened Foldername_imagename file.
    // Try it only after the exact nested spelling so a real subdirectory stays authoritative.
    if ([requestName rangeOfString:@"/"].location != NSNotFound) {
        NSString *flattened = [requestName stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
        return TSResolveInDirectoryOrdered(theme, directory, flattened, scale, idiom, YES);
    }
    return nil;
}

static NSURL *TSResolveIconBundlesStem(TSTheme *theme,
                                       NSString *baseName,
                                       CGFloat scale,
                                       TSDeviceIdiom idiom,
                                       BOOL skipPlain) {
    NSString *directory = TSFormat(TSFormatIconBundlesDirectoryPath);
    for (NSNumber *scaleNumber in TSSortedScalesDescending(scale)) {
        for (NSString *suffix in TSSuffixesForScale(scaleNumber.integerValue, idiom)) {
            if (skipPlain && suffix.length == 0) {
                continue;
            }
            NSURL *URL = [theme ts_firstURLInDirectory:directory
                                              baseName:baseName
                                              suffixes:@[ suffix ]
                                            extensions:@[ @"png" ]];
            if (URL != nil) {
                return URL;
            }
        }
    }
    return nil;
}

NSURL *_Nullable TSIconURL(TSTheme *theme,
                           NSString *bundleID,
                           NSString *_Nullable displayName,
                           CGFloat scale,
                           TSDeviceIdiom idiom) {
    if (bundleID.length == 0) {
        return nil;
    }

    // Kept in the established order for source compatibility with the original core contract.
    NSArray<NSString *> *bases = @[
        [bundleID stringByAppendingString:TSFormat(TSFormatLargeSuffix)],
        bundleID
    ];
    NSString *iconDirectory = TSFormat(TSFormatIconBundlesDirectoryPath);
    for (NSNumber *scaleNumber in TSSortedScales(scale)) {
        NSArray<NSString *> *suffixes = TSSuffixesForScale(scaleNumber.integerValue, idiom);
        for (NSString *base in bases) {
            NSURL *URL = [theme ts_firstURLInDirectory:iconDirectory
                                              baseName:base
                                              suffixes:suffixes
                                            extensions:@[ @"png" ]];
            if (URL != nil) {
                return URL;
            }
        }
    }

    // The oldest spelling has no scale or idiom variants; only use it when IconBundles came up empty.
    if (displayName.length > 0) {
        NSString *fileName = TSIsImageExtension([displayName pathExtension])
                                 ? displayName
                                 : [displayName stringByAppendingString:@".png"];
        NSString *relative = [NSString stringWithFormat:TSFormat(TSFormatLegacyIconPath), fileName];
        return [theme ts_URLForRelativePath:relative];
    }
    return nil;
}

NSURL *_Nullable TSResourceURL(TSTheme *theme,
                               NSString *name,
                               NSString *bundleID,
                               CGFloat scale,
                               TSDeviceIdiom idiom) {
    if (name.length == 0 || bundleID.length == 0) {
        return nil;
    }
    NSString *directory = [NSString stringWithFormat:TSFormat(TSFormatBundleDirectoryPath), bundleID];
    return TSResolveInDirectory(theme, directory, name, scale, idiom);
}

NSURL *_Nullable TSLooseImageURL(TSTheme *theme, NSString *name, CGFloat scale, TSDeviceIdiom idiom) {
    if (name.length == 0) {
        return nil;
    }
    return TSResolveInDirectory(theme, TSFormat(TSFormatLooseImagesDirectoryPath), name, scale, idiom);
}

static TSIconMatch *TSIconMatchMake(TSTheme *theme, NSURL *URL, TSIconMatchFamily family,
                                    BOOL masks, NSString *fuzzy) {
    return [[TSIconMatch alloc] initWithTheme:theme
                                          URL:URL
                                  sourceScale:TSSourceScaleForFileName(URL.lastPathComponent)
                                       family:family
                                   masksIcons:masks
                        fuzzyBundleIdentifier:fuzzy];
}

static TSIconMatch *TSIconMatchForIdentity(TSTheme *theme, TSIconRequest *request,
                                           NSString *identity, NSString *fuzzy) {
    BOOL masks = TSInfoBool(theme.info, TSFormat(TSFormatMaskIconsKey), NO);
    if (identity.length > 0) {
        NSString *largeBase = [identity stringByAppendingString:TSFormat(TSFormatLargeSuffix)];

        // The documented master is the unsuffixed "-large" file. It stays first even when the
        // caller asks for a larger scale: it is conventionally 180px or larger.
        NSURL *master = [theme ts_firstURLInDirectory:TSFormat(TSFormatIconBundlesDirectoryPath)
                                             baseName:largeBase
                                             suffixes:@[ @"" ]
                                           extensions:@[ @"png" ]];
        if (master != nil) return TSIconMatchMake(theme, master, TSIconMatchFamilyIconBundlesLarge, masks, fuzzy);
        NSURL *largeVariant = TSResolveIconBundlesStem(theme, largeBase, request.scale, request.idiom, YES);
        if (largeVariant != nil) return TSIconMatchMake(theme, largeVariant, TSIconMatchFamilyIconBundlesLarge, masks, fuzzy);
        NSURL *plain = TSResolveIconBundlesStem(theme, identity, request.scale, request.idiom, NO);
        if (plain != nil) return TSIconMatchMake(theme, plain, TSIconMatchFamilyIconBundles, masks, fuzzy);
    }

    // The target bundle's own icon file/asset names (Bundles first, then Folders).
    NSMutableArray<NSString *> *iconNames = [request.iconNames mutableCopy];
    BOOL maps = [request.bundleIdentifier isEqual:@"com.apple.Maps"] ||
                [request.bundleDirectoryName isEqual:@"Maps.app"];
    if (maps && ![iconNames containsObject:@"icon.png"]) [iconNames addObject:@"icon.png"];
    for (NSString *iconName in iconNames) {
        if (iconName.length == 0) continue;
        if (identity.length > 0) {
            NSString *directory = [NSString stringWithFormat:TSFormat(TSFormatBundleDirectoryPath), identity];
            NSURL *URL = TSResolveRequestedNameInDirectory(theme, directory, iconName,
                                                            request.scale, request.idiom);
            if (URL != nil) return TSIconMatchMake(theme, URL, TSIconMatchFamilyBundle, masks, fuzzy);
        }
        if (fuzzy != nil) continue;
        if (request.bundleDirectoryName.length > 0) {
            NSString *directory = [TSFormat(TSFormatFoldersDirectoryPath)
                stringByAppendingPathComponent:request.bundleDirectoryName];
            NSURL *URL = TSResolveRequestedNameInDirectory(theme, directory, iconName,
                                                            request.scale, request.idiom);
            if (URL != nil) return TSIconMatchMake(theme, URL, TSIconMatchFamilyFolder, masks, fuzzy);
        }
    }
    // A declared fuzzy alias may supply icon-bundle art and the app's own named artwork under
    // Bundles/<alias>, but it never inherits the target's display-name legacy lookup.
    if (fuzzy != nil) return nil;

    // AN-13: a bare `<bundle id>/` directory and a Folders alias without the `.app` tail.
    for (NSString *iconName in request.iconNames) {
        if (iconName.length == 0) continue;
        NSURL *URL = TSResolveRequestedNameInDirectory(theme, identity, iconName,
                                                        request.scale, request.idiom);
        if (URL != nil) return TSIconMatchMake(theme, URL, TSIconMatchFamilyLooseBundle, masks, fuzzy);
    }
    NSString *directoryName = request.bundleDirectoryName;
    if (directoryName.length > 0) {
        NSString *alias = [directoryName stringByDeletingPathExtension];
        if (alias.length > 0 && ![alias isEqualToString:directoryName]) {
            NSString *directory = [TSFormat(TSFormatFoldersDirectoryPath) stringByAppendingPathComponent:alias];
            for (NSString *iconName in request.iconNames) {
                if (iconName.length == 0) continue;
                NSURL *URL = TSResolveRequestedNameInDirectory(theme, directory, iconName,
                                                                request.scale, request.idiom);
                if (URL != nil) return TSIconMatchMake(theme, URL, TSIconMatchFamilyFolder, masks, fuzzy);
            }
        }
    }
    // AN-13 also accepts Folders/<bundle id>/ for a bundle directory that is not the id.
    if (identity.length > 0 && ![identity isEqualToString:directoryName]) {
        NSString *directory = [TSFormat(TSFormatFoldersDirectoryPath) stringByAppendingPathComponent:identity];
        for (NSString *iconName in request.iconNames) {
            if (iconName.length == 0) continue;
            NSURL *URL = TSResolveRequestedNameInDirectory(theme, directory, iconName,
                                                            request.scale, request.idiom);
            if (URL != nil) return TSIconMatchMake(theme, URL, TSIconMatchFamilyFolder, masks, fuzzy);
        }
    }

    // Legacy Icons/<Display Name>.png, including the explicit Tessera retina/idiom extension.
    for (NSString *displayName in request.displayNames) {
        if (displayName.length == 0) continue;
        NSString *fileName = TSIsImageExtension([displayName pathExtension])
                                 ? displayName
                                 : [displayName stringByAppendingString:@".png"];
        NSURL *exact = [theme ts_URLForRelativePath:
                                   [NSString stringWithFormat:TSFormat(TSFormatLegacyIconPath), fileName]];
        if (exact != nil) return TSIconMatchMake(theme, exact, TSIconMatchFamilyLegacyIcons, masks, fuzzy);
        NSURL *expanded = TSResolveInDirectory(theme, @"Icons", displayName,
                                               request.scale, request.idiom);
        if (expanded != nil) return TSIconMatchMake(theme, expanded, TSIconMatchFamilyLegacyIcons, masks, fuzzy);
    }
    return nil;
}

// Fuzzy IDs are declared by the author. Only a dot-component prefix/suffix relationship counts,
// so `com.example.app.AltStore` can use `com.example.app` art while `com.example.application`
// and `com.other.com.example.app` remain unrelated. Ambiguous equal-length candidates are
// rejected rather than guessed.
static NSString *TSFuzzyAlias(TSTheme *theme, NSString *requested) {
    id list = theme.info[@"FuzzyBundleIdentifiers"];
    if (![list isKindOfClass:NSArray.class] || requested.length == 0) return nil;
    NSString *best = nil;
    BOOL ambiguous = NO;
    for (id entry in list) {
        if (![entry isKindOfClass:NSString.class]) continue;
        NSString *candidate = entry;
        if (candidate.length == 0 || [candidate isEqualToString:requested]) continue;
        // Only an added dot-separated suffix is accepted. A suffix or substring on the left
        // could claim `com.other.com.example.app` for `com.example.app`; that is exactly the
        // collision this opt-in is meant to avoid.
        BOOL related = [requested hasPrefix:[candidate stringByAppendingString:@"."]];
        if (!related) continue;
        if (candidate.length > best.length) {
            best = candidate;
            ambiguous = NO;
        } else if (candidate.length == best.length && ![candidate isEqualToString:best]) {
            ambiguous = YES;
        }
    }
    return ambiguous ? nil : best;
}

TSIconMatch *_Nullable TSIconMatchInThemeWithFuzzy(TSTheme *theme, TSIconRequest *request, BOOL allowFuzzy) {
    if (theme == nil || request == nil) return nil;
    if (!allowFuzzy) return TSIconMatchForIdentity(theme, request, request.bundleIdentifier, nil);
    // The store calls this only after every theme missed exactly, so re-running the identity
    // pass here would just repeat file probes. Go straight to the declared alias.
    NSString *alias = TSFuzzyAlias(theme, request.bundleIdentifier);
    if (alias == nil) return nil;
    return TSIconMatchForIdentity(theme, request, alias, alias);
}

TSIconMatch *_Nullable TSIconMatchInTheme(TSTheme *theme, TSIconRequest *request) {
    // The per-theme entry point keeps its historical strict-identity contract. Only
    // TSThemeStore's two-pass matcher opts into a declared fuzzy alias after every exact miss.
    return TSIconMatchInThemeWithFuzzy(theme, request, NO);
}

static BOOL TSResourceOwnerIsUIKit(id owner) {
    return [owner isEqual:@"com.apple.uikit.Artwork"] ||
           [owner isEqual:@"com.apple.uikit.LegacyArtwork"];
}

static BOOL TSResourceOwnerIsPreferences(id owner) {
    return [owner isEqual:@"com.apple.preferences-framework"] ||
           [owner isEqual:@"com.apple.preferences-ui-framework"] ||
           [owner isEqual:@"com.apple.Preferences"];
}

static NSArray<NSArray *> *TSResourceLocations(TSResourceRequest *request) {
    NSMutableArray<NSArray *> *locations = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    void (^add)(NSString *, TSResourceFamily) = ^(NSString *directory, TSResourceFamily family) {
        if (!directory.length) return;
        NSString *key = [NSString stringWithFormat:@"%ld\037%@", (long)family, directory];
        if ([seen containsObject:key]) return;
        [seen addObject:key];
        [locations addObject:@[ directory, @(family) ]];
    };

    NSString *owner = request.bundleIdentifier;
    NSString *folder = request.bundleDirectoryName;
    if (owner.length)
        add([NSString stringWithFormat:TSFormat(TSFormatBundleDirectoryPath), owner], TSResourceFamilyBundle);
    if (folder.length)
        add([NSString stringWithFormat:@"%@/%@", TSFormat(TSFormatFoldersDirectoryPath), folder],
            TSResourceFamilyFolder);

    // AN-13 aliases follow the exact owner families. A bare `<id>/` hit must never outrank the
    // real `Bundles/<id>/` or `Folders/<directory>/` file that the same request names.
    if (owner.length) add(owner, TSResourceFamilyLooseBundle);
    if (folder.length) {
        NSString *alias = [folder stringByDeletingPathExtension];
        if (alias.length > 0 && ![alias isEqualToString:folder])
            add([TSFormat(TSFormatFoldersDirectoryPath) stringByAppendingPathComponent:alias],
                TSResourceFamilyFolderAlias);
    }
    if (owner.length)
        add([TSFormat(TSFormatFoldersDirectoryPath) stringByAppendingPathComponent:owner],
            TSResourceFamilyFolderAlias);

    // Packs also used Foo~iphone.bundle / Foo~ipad.bundle for the same folder.
    if ([folder containsString:@"~iphone"] || [folder containsString:@"~ipad"]) {
        NSString *plain = [folder stringByReplacingOccurrencesOfString:@"~iphone" withString:@""];
        plain = [plain stringByReplacingOccurrencesOfString:@"~ipad" withString:@""];
        add([NSString stringWithFormat:@"%@/%@", TSFormat(TSFormatFoldersDirectoryPath), plain],
            TSResourceFamilyFolder);
    }

    // Historical shared UIKit owners recurse before the loose UIImages alias.
    if (TSResourceOwnerIsUIKit(owner)) {
        add([NSString stringWithFormat:TSFormat(TSFormatBundleDirectoryPath), @"com.apple.UIKit"],
            TSResourceFamilyBundle);
        add([NSString stringWithFormat:@"%@/UIKit.framework", TSFormat(TSFormatFoldersDirectoryPath)],
            TSResourceFamilyFolder);
    }
    // ChatKit artwork moved into the Messages application.
    if ([owner isEqual:@"com.apple.chatkit"]) {
        add([NSString stringWithFormat:TSFormat(TSFormatBundleDirectoryPath), @"com.apple.MobileSMS"],
            TSResourceFamilyBundle);
        add([NSString stringWithFormat:@"%@/MobileSMS.app", TSFormat(TSFormatFoldersDirectoryPath)],
            TSResourceFamilyFolder);
    }
    // The old Calculator exception supplied a Files/ path rather than a bundle directory.
    if ([owner isEqual:@"com.apple.calculator"] || [folder isEqual:@"Calculator.app"]) {
        add(@"Files/Applications/Calculator.app", TSResourceFamilyFiles);
    }
    // The Settings row cache may report the current framework while packs name an older owner.
    // The documented era order is the current owner, then com.apple.Preferences, then the two
    // Preferences framework names that shipped before/with the current one.
    if (TSResourceOwnerIsPreferences(owner)) {
        for (NSString *alias in @[ @"com.apple.Preferences", @"com.apple.preferences-framework",
                                   @"com.apple.preferences-ui-framework" ]) {
            if ([alias isEqual:owner]) continue;
            add([NSString stringWithFormat:TSFormat(TSFormatBundleDirectoryPath), alias],
                TSResourceFamilyBundle);
        }
        add([NSString stringWithFormat:@"%@/Preferences.framework", TSFormat(TSFormatFoldersDirectoryPath)],
            TSResourceFamilyFolder);
    }

    // Only an explicitly shared UIKit/system-glyph request may enter UIImages.
    if (request.allowsSharedUIKitNamespace || TSResourceOwnerIsUIKit(owner)) {
        // AN-13: the UIKit artwork pseudo-bundles precede the shared loose namespace.
        for (NSString *pseudo in @[ @"com.apple.uikit.Artwork", @"com.apple.uikit.LegacyArtwork",
                                    @"com.apple.UIKit" ])
            add([NSString stringWithFormat:TSFormat(TSFormatBundleDirectoryPath), pseudo],
                TSResourceFamilyUIKitArtwork);
        add([NSString stringWithFormat:@"%@/UIKit.framework", TSFormat(TSFormatFoldersDirectoryPath)],
            TSResourceFamilyUIKitArtwork);
        add(TSFormat(TSFormatLooseImagesDirectoryPath), TSResourceFamilyUIImages);
    }
    // Shared last resort: same relative name, within this theme only (WB-06).
    add(@"Fallback", TSResourceFamilyFallback);
    return locations;
}

TSResourceMatch *_Nullable TSResourceMatchInTheme(TSTheme *theme, TSResourceRequest *request) {
    if (theme == nil || request == nil || request.name.length == 0) {
        return nil;
    }

    for (NSArray *location in TSResourceLocations(request)) {
        NSString *directory = location[0];
        TSResourceFamily family = (TSResourceFamily)[location[1] integerValue];
        NSURL *URL = TSResolveRequestedNameInDirectory(theme, directory, request.name,
                                                        request.scale, request.idiom);
        if (URL != nil) {
            return [[TSResourceMatch alloc] initWithTheme:theme
                                                      URL:URL
                                                   family:family
                                              sourceScale:TSSourceScaleForFileName(URL.lastPathComponent)];
        }
    }
    return nil;
}

// Effects/masks: exact base stem with a scale/idiom tail.
NSURL *TSAssetURLInDirectory(TSTheme *theme,
                                    NSString *directory,
                                    NSString *baseName,
                                    CGFloat scale,
                                    TSDeviceIdiom idiom) {
    for (NSNumber *scaleNumber in TSSortedScalesDescending(scale)) {
        NSURL *URL = [theme ts_firstURLInDirectory:directory
                                          baseName:baseName
                                          suffixes:TSSuffixesForScale(scaleNumber.integerValue, idiom)
                                        extensions:@[ @"png" ]];
        if (URL != nil) {
            return URL;
        }
    }
    return nil;
}

static NSArray<NSString *> *TSEffectBaseNames(NSString *stem, TSDeviceIdiom idiom) {
    // THEME-FORMAT.md "Decorative artwork": concatenate iPhone, iPad or iPadPro with the stem.
    if (idiom == TSDeviceIdiomPad) {
        return @[ [@"iPadPro" stringByAppendingString:stem], [@"iPad" stringByAppendingString:stem] ];
    }
    return @[ [@"iPhone" stringByAppendingString:stem] ];
}

static NSString *TSMaskBaseNameForRole(TSIconRole role) {
    switch (role) {
        case TSIconRoleNotification:
            return TSFormat(TSFormatNotificationMaskBaseName);
        case TSIconRoleSpotlight:
            return TSFormat(TSFormatSpotlightMaskBaseName);
        case TSIconRoleTable:
            return TSFormat(TSFormatTableMaskBaseName);
        case TSIconRoleHome:
        default:
            return TSFormat(TSFormatMaskBaseName);
    }
}

static NSURL *_Nullable TSResolveMask(NSArray<TSTheme *> *themes, TSIconRequest *request) {
    NSString *mobileIcons = TSFormat(TSFormatMobileIconsBundleIdentifier);
    NSString *directory = [NSString stringWithFormat:TSFormat(TSFormatStyleAssetDirectoryPath), mobileIcons];
    NSString *roleBase = TSMaskBaseNameForRole(request.role);
    NSString *genericBase = TSFormat(TSFormatMaskBaseName);
    NSMutableArray<NSString *> *bases = [NSMutableArray arrayWithObject:roleBase];
    if (![roleBase isEqualToString:genericBase]) {
        [bases addObject:genericBase];
    }
    // AN-13: the exact MobileIcons owner stays first; a bare bundle directory and the Folders
    // aliases may supply the same role/generic masks in a theme that predates the Bundles layout.
    NSString *folders = TSFormat(TSFormatFoldersDirectoryPath);
    NSMutableOrderedSet<NSString *> *directories = [NSMutableOrderedSet orderedSetWithObject:directory];
    [directories addObject:mobileIcons];
    [directories addObject:[folders stringByAppendingPathComponent:@"MobileIcons.framework"]];
    [directories addObject:[folders stringByAppendingPathComponent:@"MobileIcons"]];
    [directories addObject:[folders stringByAppendingPathComponent:mobileIcons]];

    for (TSTheme *theme in themes) {
        // The exact MobileIcons owner is tried first; within each directory a role-specific mask
        // precedes the generic one.
        for (NSString *candidate in directories) {
            for (NSString *base in bases) {
                NSURL *URL = TSAssetURLInDirectory(theme, candidate, base, request.scale, request.idiom);
                if (URL != nil) {
                    return URL;
                }
            }
        }
    }
    return nil;
}

static NSURL *_Nullable TSResolveEffectLayer(NSArray<TSTheme *> *themes,
                                             TSIconRequest *request,
                                             NSString *anemoneStem,
                                             NSString *aliasBaseName) {
    NSString *anemone = TSFormat(TSFormatAnemoneEffectsDirectoryPath);
    NSString *mobileIcons = TSFormat(TSFormatMobileIconsBundleIdentifier);
    NSString *mobileIconsDirectory = [NSString stringWithFormat:TSFormat(TSFormatStyleAssetDirectoryPath),
                                                                mobileIcons];
    for (TSTheme *theme in themes) {
        // AnemoneEffects comes before the historical MobileIcons alias inside each theme.
        for (NSString *base in TSEffectBaseNames(anemoneStem, request.idiom)) {
            NSURL *URL = TSAssetURLInDirectory(theme, anemone, base, request.scale, request.idiom);
            if (URL != nil) {
                return URL;
            }
        }
        NSURL *alias = TSAssetURLInDirectory(theme, mobileIconsDirectory, aliasBaseName,
                                             request.scale, request.idiom);
        if (alias != nil) {
            return alias;
        }
    }
    return nil;
}

TSIconEffects *TSResolveEffects(NSArray<TSTheme *> *activeThemes, TSIconRequest *request) {
    NSURL *mask = TSResolveMask(activeThemes, request);
    NSURL *overlay = TSResolveEffectLayer(activeThemes, request, @"Overlay",
                                          TSFormat(TSFormatOverlayBaseName));
    NSURL *underlay = TSResolveEffectLayer(activeThemes, request, @"Underlay",
                                           TSFormat(TSFormatUnderlayBaseName));
    NSURL *springBoardUnderlay = TSResolveEffectLayer(activeThemes, request, @"UnderlaySpringBoard",
                                                       TSFormat(TSFormatSpringBoardUnderlayBaseName));
    NSURL *shadow = TSResolveEffectLayer(activeThemes, request, @"Shadow",
                                         TSFormat(TSFormatShadowBaseName));
    return [[TSIconEffects alloc] initWithMaskURL:mask
                                       overlayURL:overlay
                                      underlayURL:underlay
                           springBoardUnderlayURL:springBoardUnderlay
                                        shadowURL:shadow
                                            scale:request.scale];
}

NSString *TSStyleAssetBaseName(TSStyleAssetKind kind) {
    switch (kind) {
        case TSStyleAssetMask:
            return TSFormat(TSFormatMaskBaseName);
        case TSStyleAssetOverlay:
            return TSFormat(TSFormatOverlayBaseName);
        case TSStyleAssetUnderlay:
            return TSFormat(TSFormatUnderlayBaseName);
        case TSStyleAssetShadow:
            return TSFormat(TSFormatShadowBaseName);
        case TSStyleAssetSpringBoardUnderlay:
            return TSFormat(TSFormatSpringBoardUnderlayBaseName);
    }
    return TSFormat(TSFormatMaskBaseName);
}

NSURL *_Nullable TSStyleAssetURLForKind(TSTheme *theme, TSStyleAssetKind kind, TSDeviceIdiom idiom) {
    return TSStyleAssetURL(theme, TSStyleAssetBaseName(kind), idiom);
}

NSURL *_Nullable TSStyleAssetURL(TSTheme *theme, NSString *baseName, TSDeviceIdiom idiom) {
    NSString *mobileIcons = TSFormat(TSFormatMobileIconsBundleIdentifier);
    NSString *directory = [NSString stringWithFormat:TSFormat(TSFormatStyleAssetDirectoryPath), mobileIcons];
    // The legacy TSIconStyle has no request object, so it preserves the old 3x preference.
    return TSAssetURLInDirectory(theme, directory, baseName, 3.0, idiom);
}

static NSString *_Nullable TSInfoString(NSDictionary *info, NSString *key) {
    id value = info[key];
    return [value isKindOfClass:[NSString class]] ? (NSString *)value : nil;
}

NSString *_Nullable TSInfoDisplayName(NSDictionary *info) {
    NSString *value = TSInfoString(info, TSFormat(TSFormatDisplayNameKey));
    return value != nil ? value : TSInfoString(info, TSFormat(TSFormatNameKey));
}

NSString *_Nullable TSInfoAuthor(NSDictionary *info) {
    NSString *value = TSInfoString(info, TSFormat(TSFormatAuthorKey));
    return value != nil ? value : TSInfoString(info, TSFormat(TSFormatCFBundleAuthorKey));
}

NSString *_Nullable TSInfoVersion(NSDictionary *info) {
    NSString *value = TSInfoString(info, TSFormat(TSFormatVersionKey));
    if (value == nil) {
        value = TSInfoString(info, TSFormat(TSFormatCFBundleShortVersionKey));
    }
    return value != nil ? value : TSInfoString(info, TSFormat(TSFormatCFBundleVersionKey));
}

static BOOL TSBoolFromValue(id value, BOOL *ok) {
    *ok = NO;
    if ([value isKindOfClass:[NSNumber class]]) {
        *ok = YES;
        return [(NSNumber *)value boolValue];
    }
    if ([value isKindOfClass:[NSString class]]) {
        NSString *lower = [TSLowercase((NSString *)value)
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([lower isEqualToString:@"yes"] || [lower isEqualToString:@"true"] ||
            [lower isEqualToString:@"1"]) {
            *ok = YES;
            return YES;
        }
        if ([lower isEqualToString:@"no"] || [lower isEqualToString:@"false"] ||
            [lower isEqualToString:@"0"]) {
            *ok = YES;
            return NO;
        }
    }
    return NO;
}

BOOL TSInfoBool(NSDictionary *info, NSString *key, BOOL defaultValue) {
    BOOL ok = NO;
    BOOL value = TSBoolFromValue(info[key], &ok);
    return ok ? value : defaultValue;
}

id _Nullable TSFirstInfoValue(NSArray<TSTheme *> *themes, NSString *key) {
    for (TSTheme *theme in themes) {
        id value = theme.info[key];
        if (value != nil) {
            return value;
        }
    }
    return nil;
}

BOOL TSFirstBool(NSArray<TSTheme *> *themes, NSString *key, BOOL defaultValue, BOOL *found) {
    if (found != NULL) {
        *found = NO;
    }
    for (TSTheme *theme in themes) {
        id value = theme.info[key];
        if (value == nil) {
            continue;
        }
        BOOL ok = NO;
        BOOL parsed = TSBoolFromValue(value, &ok);
        if (ok) {
            if (found != NULL) {
                *found = YES;
            }
            return parsed;
        }
        // A wrong type is not an explicit Boolean, so it cannot hide a lower theme's choice.
    }
    return defaultValue;
}

TSIconStyle *TSBuildIconStyle(NSArray<TSTheme *> *activeThemes) {
    // The legacy style is the phone/Home/3x view used by the existing tweak declarations.
    TSIconRequest *request = [[TSIconRequest alloc] initWithBundleIdentifier:nil
                                                               displayNames:@[]
                                                        bundleDirectoryName:nil
                                                                  iconNames:@[]
                                                                       role:TSIconRoleHome
                                                                      idiom:TSDeviceIdiomPhone
                                                               presentation:TSIconPresentationSpringBoard
                                                                      scale:3.0
                                                                logicalSize:CGSizeMake(60, 60)];
    TSIconEffects *effects = TSResolveEffects(activeThemes, request);

    BOOL foundMasks = NO;
    BOOL masks = TSFirstBool(activeThemes, TSFormat(TSFormatMaskIconsKey), NO, &foundMasks);
    (void)foundMasks;

    BOOL foundStyles = NO;
    BOOL styles = TSFirstBool(activeThemes, TSFormat(TSFormatStyleUnthemedIconsKey), NO, &foundStyles);
    if (!foundStyles) {
        // THEME-FORMAT.md "IB-StyleUnthemedIcons": Tessera policy. Apply a supplied applicable
        // mask/effect to stock icons; an explicit false suppresses it. This keeps the key documented
        // instead of inventing a cross-engine default.
        styles = effects.hasLayers;
    }

    return [[TSIconStyle alloc] initWithMaskURL:effects.maskURL
                                     overlayURL:effects.overlayURL
                                    underlayURL:effects.underlayURL
                                      shadowURL:effects.shadowURL
                               masksThemedIcons:masks
                             stylesUnthemedIcons:styles];
}
