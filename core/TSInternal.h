// Private interfaces shared by the core implementation files. Not installed for tweak/prefs use.
#import "Tessera.h"

NS_ASSUME_NONNULL_BEGIN

/// One table of path patterns and key names. Each entry is annotated with the section of
/// docs/THEME-FORMAT.md that establishes it.
typedef NS_ENUM(NSUInteger, TSFormatKey) {
    TSFormatIconPath,                   // IconBundles/<bundle[ -large ]><suffix>.png
    TSFormatIconBundlesDirectoryPath,   // IconBundles
    TSFormatLegacyIconPath,             // Icons/<Display Name>.png
    TSFormatBundleResourcePath,         // Bundles/<bundle id>/<name>
    TSFormatBundleDirectoryPath,        // Bundles/<bundle id>
    TSFormatFolderResourcePath,         // Folders/<bundle directory>/<name>
    TSFormatFoldersDirectoryPath,       // Folders
    TSFormatLooseImagePath,             // UIImages/<name>
    TSFormatLooseImagesDirectoryPath,   // UIImages
    TSFormatStyleAssetDirectoryPath,    // Bundles/<mobileicons id>
    TSFormatAnemoneEffectsDirectoryPath,// AnemoneEffects
    TSFormatPageDotsDirectoryPath,      // ANEMPageDots
    TSFormatSBPageDotsDirectoryPath,    // SBPageDots
    TSFormatPageDotsAliasDirectoryPath, // PageDots
    TSFormatMagicDotsDirectoryPath,     // Bundles/com.magicdots.images
    TSFormatInfoPlistName,
    TSFormatThemeExtension,
    TSFormatMobileIconsBundleIdentifier,
    TSFormatSpringBoardBundleIdentifier,
    TSFormatLargeSuffix,
    TSFormatMaskBaseName,
    TSFormatNotificationMaskBaseName,
    TSFormatSpotlightMaskBaseName,
    TSFormatTableMaskBaseName,
    TSFormatOverlayBaseName,
    TSFormatUnderlayBaseName,
    TSFormatSpringBoardUnderlayBaseName,
    TSFormatShadowBaseName,
    TSFormatDockBackgroundBaseName,
    TSFormatDockBackgroundOldBaseName,
    TSFormatDockAliasBaseName,
    TSFormatDockMaskAliasBaseName,
    TSFormatDockReflectionHeightBaseName,
    TSFormatModernDockMaskBaseName,
    TSFormatModernDockOverlayBaseName,
    TSFormatSummerBoardDockName,
    TSFormatBadgeBackgroundBaseName,
    TSFormatPageDotCurrentSB,
    TSFormatPageDotCurrent,
    TSFormatPageDotPagesSB,
    TSFormatPageDotPages,
    TSFormatPageDotSpotlightCurrent,
    TSFormatPageDotSpotlightPages,
    TSFormatMaskIconsKey,
    TSFormatStyleUnthemedIconsKey,
    TSFormatDockModeKey,
    TSFormatHideDockLabelsKey,
    TSFormatDockReflectIconsKey,
    TSFormatDockReflectionsKey,
    TSFormatDockBlurReflectionsKey,
    TSFormatDockReflectionOffsetKey,
    TSFormatDockBlurReflectionsFactorKey,
    TSFormatDockReflectionAlphaKey,
    TSFormatDockReflectionHeightKey,
    TSFormatDockOffsetXKey,
    TSFormatDockOffsetYKey,
    TSFormatDockScaleKey,
    TSFormatFloatyDockBackgroundRadiusKey,
    TSFormatBadgeSettingsKey,
    TSFormatThemeLibBadgeSettingsKey,
    TSFormatBadgeStyleKey,
    TSFormatIconLabelSettingsKey,
    TSFormatDockedIconLabelStyleKey,
    TSFormatUndockedIconLabelStyleKey,
    TSFormatUndockedIconLabelsKey,
    TSFormatIconAlphaKey,
    TSFormatFolderGridImageAlphaKey,
    TSFormatFolderClosedBaseName,
    TSFormatFolderOpenBaseName,
    TSFormatFolderClassicClosedBaseName,
    TSFormatFolderClassicOpenBaseName,
    TSFormatFolderDropBaseName,
    TSFormatFolderIconMaskRadiusKey,
    TSFormatFolderIconMaskRadiusPadKey,
    TSFormatFolderIconMaskRadiusPadProKey,
    TSFormatFontNameKey,
    TSFormatFontSizeKey,
    TSFormatFontWeightKey,
    TSFormatTextColorKey,
    TSFormatTextCaseKey,
    TSFormatTextXoffsetKey,
    TSFormatTextYoffsetKey,
    TSFormatWidthChangeKey,
    TSFormatHeightChangeKey,
    TSFormatShadowColorKey,
    TSFormatShadowXoffsetKey,
    TSFormatShadowYoffsetKey,
    TSFormatShadowBlurRadiusKey,
    TSFormatDisplayNameKey,
    TSFormatNameKey,
    TSFormatAuthorKey,
    TSFormatCFBundleAuthorKey,
    TSFormatVersionKey,
    TSFormatCFBundleVersionKey,
    TSFormatCFBundleShortVersionKey,
    TSFormatCount
};

NSString *TSFormatValue(TSFormatKey key);

/// Directory listings are cached inside TSTheme for the lifetime of the object (one reload).
@interface TSTheme (TSPrivate)
/// Resolves a path relative to the theme root, case-sensitively first and case-insensitively
/// as a fallback for every component. Returns nil when the file does not exist or escapes the theme.
- (nullable NSURL *)ts_URLForRelativePath:(NSString *)relativePath;
/// File names in a theme-relative directory, unsorted as the file system returned them.
- (NSArray<NSString *> *)ts_fileNamesInDirectory:(NSString *)relativePath;
/// Builds candidate names lazily so the common first hit does not allocate a full list.
- (nullable NSURL *)ts_firstURLInDirectory:(NSString *)relativePath
                                  baseName:(NSString *)baseName
                                  suffixes:(NSArray<NSString *> *)suffixes
                                extensions:(NSArray<NSString *> *)extensions;
@end

@interface TSThemeStore (TSResolutionCache)
/// Runs the resolver under the store lock, caching hits and misses until the next reload.
- (nullable id)ts_cachedObjectForKey:(NSString *)key resolver:(id _Nullable (^)(void))resolver;
@end

// Resolution helpers live in TSThemeFormat.m, next to the format table.
NSURL *_Nullable TSIconURL(TSTheme *theme,
                           NSString *bundleID,
                           NSString *_Nullable displayName,
                           CGFloat scale,
                           TSDeviceIdiom idiom);
NSURL *_Nullable TSResourceURL(TSTheme *theme,
                               NSString *name,
                               NSString *bundleID,
                               CGFloat scale,
                               TSDeviceIdiom idiom);
NSURL *_Nullable TSLooseImageURL(TSTheme *theme, NSString *name, CGFloat scale, TSDeviceIdiom idiom);

/// New request-based, one-theme resolvers (THEME-FORMAT.md corrections 2 and 4).
TSIconMatch *_Nullable TSIconMatchInTheme(TSTheme *theme, TSIconRequest *request);
/// A fuzzy second-pass resolver (SB-23); the store calls it only after every theme missed
/// exactly, so a lower-priority exact icon cannot lose to a higher-priority fuzzy one.
TSIconMatch *_Nullable TSIconMatchInThemeWithFuzzy(TSTheme *theme, TSIconRequest *request, BOOL allowFuzzy);
TSResourceMatch *_Nullable TSResourceMatchInTheme(TSTheme *theme, TSResourceRequest *request);

/// Effects for one request, every layer resolved independently across the active themes.
TSIconEffects *TSResolveEffects(NSArray<TSTheme *> *activeThemes, TSIconRequest *request);

typedef NS_ENUM(NSInteger, TSStyleAssetKind) {
    TSStyleAssetMask = 0,
    TSStyleAssetOverlay,
    TSStyleAssetUnderlay,
    TSStyleAssetShadow,
    TSStyleAssetSpringBoardUnderlay,
};

NSString *TSInfoPlistFileName(void);
NSString *TSThemeDirectoryExtension(void);
NSString *TSStyleAssetBaseName(TSStyleAssetKind kind);
NSURL *_Nullable TSStyleAssetURL(TSTheme *theme, NSString *baseName, TSDeviceIdiom idiom);
NSURL *_Nullable TSStyleAssetURLForKind(TSTheme *theme, TSStyleAssetKind kind, TSDeviceIdiom idiom);
TSIconStyle *TSBuildIconStyle(NSArray<TSTheme *> *activeThemes);

/// Exact PNG stem with scale and idiom variations.
NSURL *_Nullable TSAssetURLInDirectory(TSTheme *theme, NSString *directory, NSString *baseName,
                                       CGFloat scale, TSDeviceIdiom idiom);
TSFolderOptions *TSResolveFolderOptions(NSArray<TSTheme *> *activeThemes, NSString *_Nullable name,
                                        TSDeviceIdiom idiom, CGFloat scale);

/// Typed SpringBoard option resolvers (THEME-FORMAT.md correction 5).
TSDockOptions *TSResolveDockOptions(NSArray<TSTheme *> *activeThemes,
                                    TSDeviceIdiom idiom,
                                    CGFloat scale,
                                    NSString *_Nullable screenSuffix);
TSBadgeOptions *TSResolveBadgeOptions(NSArray<TSTheme *> *activeThemes, TSDeviceIdiom idiom, CGFloat scale);
TSLabelOptions *TSResolveLabelOptions(NSArray<TSTheme *> *activeThemes);
TSPageDotOptions *TSResolvePageDotOptions(NSArray<TSTheme *> *activeThemes, TSDeviceIdiom idiom, CGFloat scale);

NSString *_Nullable TSInfoDisplayName(NSDictionary *info);
NSString *_Nullable TSInfoAuthor(NSDictionary *info);
NSString *_Nullable TSInfoVersion(NSDictionary *info);
BOOL TSInfoBool(NSDictionary *info, NSString *key, BOOL defaultValue);

/// First theme that carries `key`, taking the whole value (dictionary/scalar) as a unit.
id _Nullable TSFirstInfoValue(NSArray<TSTheme *> *themes, NSString *key);
/// First theme that carries a usable Boolean spelling of `key`; missing never overrides a lower value.
BOOL TSFirstBool(NSArray<TSTheme *> *themes, NSString *key, BOOL defaultValue, BOOL *found);

/// Exact-case first; falls back to the en_US_POSIX folded directory listing.
NSArray<NSNumber *> *TSSortedScales(CGFloat requested);
NSArray<NSNumber *> *TSSortedScalesDescending(CGFloat requested);
NSArray<NSString *> *TSSuffixesForScale(NSInteger scale, TSDeviceIdiom idiom);
CGFloat TSSourceScaleForFileName(NSString *fileName);
BOOL TSIsImageExtension(NSString *extension);
NSURL *_Nullable TSAssetURLInDirectory(TSTheme *theme, NSString *directory, NSString *baseName,
                                       CGFloat scale, TSDeviceIdiom idiom);

CGSize TSImagePixelSizeAtURL(NSURL *URL);

NSDictionary *TSCopyIconOverrides(id _Nullable preferences);
TSIconMatch *_Nullable TSResolveIconChoice(NSDictionary *choice, NSArray<TSTheme *> *installed, NSURL *photoRoot);

@interface TSIconMatch (TSPrivate)
- (instancetype)initWithTheme:(nullable TSTheme *)theme
                          URL:(NSURL *)URL
                  sourceScale:(CGFloat)sourceScale
                       family:(TSIconMatchFamily)family
                  masksIcons:(BOOL)masksIcons;
- (instancetype)initWithTheme:(nullable TSTheme *)theme
                          URL:(NSURL *)URL
                  sourceScale:(CGFloat)sourceScale
                       family:(TSIconMatchFamily)family
                  masksIcons:(BOOL)masksIcons
        fuzzyBundleIdentifier:(nullable NSString *)fuzzyBundleIdentifier;
@end

@interface TSResourceMatch (TSPrivate)
- (instancetype)initWithTheme:(TSTheme *)theme
                          URL:(NSURL *)URL
                       family:(TSResourceFamily)family
                  sourceScale:(CGFloat)sourceScale;
@end

@interface TSIconEffects (TSPrivate)
- (instancetype)initWithMaskURL:(nullable NSURL *)maskURL
                     overlayURL:(nullable NSURL *)overlayURL
                    underlayURL:(nullable NSURL *)underlayURL
         springBoardUnderlayURL:(nullable NSURL *)springBoardUnderlayURL
                      shadowURL:(nullable NSURL *)shadowURL
                          scale:(CGFloat)scale;
@end

@interface TSIconLayout (TSPrivate)
- (instancetype)initWithCanvasSize:(CGSize)canvasSize
                          iconRect:(CGRect)iconRect
                        shadowRect:(CGRect)shadowRect
                         hasShadow:(BOOL)hasShadow;
@end

@interface TSLabelStyle (TSPrivate)
- (instancetype)initWithFontName:(nullable NSString *)fontName
                        fontSize:(nullable NSNumber *)fontSize
                      fontWeight:(nullable NSNumber *)fontWeight
                       textColor:(nullable TSColor *)textColor
                        textCase:(nullable NSString *)textCase
                     textXOffset:(nullable NSNumber *)textXOffset
                     textYOffset:(nullable NSNumber *)textYOffset
                      widthChange:(nullable NSNumber *)widthChange
                     heightChange:(nullable NSNumber *)heightChange
                     shadowColor:(nullable TSColor *)shadowColor
                  shadowXOffset:(nullable NSNumber *)shadowXOffset
                  shadowYOffset:(nullable NSNumber *)shadowYOffset
               shadowBlurRadius:(nullable NSNumber *)shadowBlurRadius
                        opacity:(nullable NSNumber *)opacity
                  letterSpacing:(nullable NSNumber *)letterSpacing;
@end

@interface TSDockOptions (TSPrivate)
- (instancetype)initWithBackgroundURL:(nullable NSURL *)backgroundURL
                             maskURL:(nullable NSURL *)maskURL
                          overlayURL:(nullable NSURL *)overlayURL
                            dockMode:(nullable NSNumber *)dockMode
                     hideDockLabels:(nullable NSNumber *)hideDockLabels
                   dockReflectIcons:(nullable NSNumber *)dockReflectIcons
                    dockReflections:(nullable NSNumber *)dockReflections
                dockBlurReflections:(nullable NSNumber *)dockBlurReflections
               dockReflectionOffset:(nullable NSNumber *)dockReflectionOffset
          dockBlurReflectionsFactor:(nullable NSNumber *)dockBlurReflectionsFactor
          floatyDockBackgroundRadius:(nullable NSNumber *)floatyDockBackgroundRadius
                 reflectionHeightURL:(nullable NSURL *)reflectionHeightURL
                    reflectionHeight:(nullable NSNumber *)reflectionHeight
                     reflectionAlpha:(nullable NSNumber *)reflectionAlpha
                         dockOffsetX:(nullable NSNumber *)dockOffsetX
                         dockOffsetY:(nullable NSNumber *)dockOffsetY
                           dockScale:(nullable NSNumber *)dockScale;
@end

@interface TSBadgeOptions (TSPrivate)
- (instancetype)initWithBackgroundURL:(nullable NSURL *)backgroundURL
                               style:(nullable TSLabelStyle *)style
                            settings:(nullable NSDictionary *)settings;
@end

@interface TSLabelOptions (TSPrivate)
- (instancetype)initWithDockedStyle:(nullable TSLabelStyle *)dockedStyle
                     undockedStyle:(nullable TSLabelStyle *)undockedStyle
               undockedIconLabels:(nullable NSNumber *)undockedIconLabels
                          iconAlpha:(nullable NSNumber *)iconAlpha;
@end

@interface TSPageDotOptions (TSPrivate)
- (instancetype)initWithCurrentURL:(nullable NSURL *)currentURL
                          pagesURL:(nullable NSURL *)pagesURL
               spotlightCurrentURL:(nullable NSURL *)spotlightCurrentURL
                 spotlightPagesURL:(nullable NSURL *)spotlightPagesURL;
@end

@interface TSIconStyle (TSPrivate)
- (instancetype)initWithMaskURL:(nullable NSURL *)maskURL
                        overlayURL:(nullable NSURL *)overlayURL
                       underlayURL:(nullable NSURL *)underlayURL
                         shadowURL:(nullable NSURL *)shadowURL
                  masksThemedIcons:(BOOL)masksThemedIcons
                stylesUnthemedIcons:(BOOL)stylesUnthemedIcons;
@end

NS_ASSUME_NONNULL_END
