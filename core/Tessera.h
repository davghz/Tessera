// Tessera core: theme discovery and resource resolution. Foundation + CoreGraphics only.
// This header is the contract between core/ (the library), tweak/ (the hooks) and tools/.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const TSPreferencesDomain;        // @"com.davgz.tessera"
extern NSString *const TSActiveThemesKey;          // @"ActiveThemes": NSArray<NSString *>, highest priority first
extern NSString *const TSThemesChangedNotification; // Darwin notification name: "com.davgz.tessera/themes"

typedef NS_ENUM(NSInteger, TSDeviceIdiom) {
    TSDeviceIdiomPhone = 0,
    TSDeviceIdiomPad = 1,
};

/// The rendering request role. Masks have one role-specific spelling per value.
typedef NS_ENUM(NSInteger, TSIconRole) {
    TSIconRoleHome = 0,
    TSIconRoleNotification = 1,
    TSIconRoleSpotlight = 2,
    TSIconRoleTable = 3,
};

/// SpringBoard draws icon shadows/underlays differently from external presenters.
typedef NS_ENUM(NSInteger, TSIconPresentation) {
    TSIconPresentationSpringBoard = 0,
    TSIconPresentationExternal = 1,
};

/// Which family supplied an icon (THEME-FORMAT.md "Corrections to the core contract" 2).
typedef NS_ENUM(NSInteger, TSIconMatchFamily) {
    TSIconMatchFamilyIconBundlesLarge = 0,
    TSIconMatchFamilyIconBundles = 1,
    TSIconMatchFamilyBundle = 2,
    TSIconMatchFamilyFolder = 3,
    TSIconMatchFamilyLegacyIcons = 4,
    TSIconMatchFamilyOverride = 5,
    /// Artwork under a bare `<bundle id>/` directory at the theme root (AN-13).
    TSIconMatchFamilyLooseBundle = 6,
};

/// Which path family supplied a named resource (THEME-FORMAT.md correction 4).
typedef NS_ENUM(NSInteger, TSResourceFamily) {
    TSResourceFamilyBundle = 0,
    TSResourceFamilyFolder = 1,
    TSResourceFamilyUIImages = 2,
    // Last-resort Fallback/<relative-file> inside the same theme (WB-06).
    TSResourceFamilyFallback = 3,
    // Historical Files/<mirrored path> family, e.g. Calculator.app (WB-07).
    TSResourceFamilyFiles = 4,
    /// A bare `<bundle id>/<name>` directory at the theme root (AN-13).
    TSResourceFamilyLooseBundle = 5,
    /// `Folders/<bundle directory without .app>/<name>` (AN-13).
    TSResourceFamilyFolderAlias = 6,
    /// `Bundles/com.apple.uikit.Artwork/` and its legacy siblings (AN-13).
    TSResourceFamilyUIKitArtwork = 7,
};

@class TSIconMatch, TSIconRequest, TSResourceMatch, TSResourceRequest, TSIconLayout;

/// One `.theme` directory on disk. Immutable after loading.
@interface TSTheme : NSObject
@property(nonatomic, readonly) NSString *name;        // directory name without ".theme"
@property(nonatomic, readonly) NSURL *URL;            // the .theme directory
@property(nonatomic, readonly) NSDictionary *info;    // Info.plist contents, or @{} when absent/unreadable
@property(nonatomic, readonly, nullable) NSString *displayName, *author, *version;
/// Loads a theme directory. Returns nil if the URL is not a readable directory named *.theme.
+ (nullable instancetype)themeWithURL:(NSURL *)URL;
/// Path of a themed icon for this bundle identifier, or nil. Looks at every spelling the legacy
/// formats use (documented in docs/THEME-FORMAT.md), preferring the best match for `scale`.
/// Kept for source compatibility; new callers should use -iconMatchForRequest:.
- (nullable NSURL *)iconURLForBundleIdentifier:(NSString *)bundleID
                                   displayName:(nullable NSString *)displayName
                                         scale:(CGFloat)scale;
/// Path of an overridden resource that an app/framework bundle would load (`Bundles/<bundle id>/<name>`),
/// or nil. `name` may carry a scale/idiom suffix or not; the best existing variant for `scale` is returned.
/// Kept for source compatibility; new callers should use -resourceMatchForRequest:.
- (nullable NSURL *)resourceURLForName:(NSString *)name
                      bundleIdentifier:(NSString *)bundleID
                                 scale:(CGFloat)scale;
/// Path of a loose themed image (`UIImages/<name>` and the other bundle-less locations), or nil.
- (nullable NSURL *)imageURLForName:(NSString *)name scale:(CGFloat)scale;
/// One-theme icon resolution with provenance and the supplying theme's IB-MaskIcons policy.
- (nullable TSIconMatch *)iconMatchForRequest:(TSIconRequest *)request;
/// One-theme bundle/folder/UIImages resolution with provenance.
- (nullable TSResourceMatch *)resourceMatchForRequest:(TSResourceRequest *)request;
@end

/// Information required to resolve a classic icon. The UIKit adapter fills this; core stays
/// UIKit-free and a CLI can provide explicit values.
@interface TSIconRequest : NSObject
/// Exact bundle identifier (case and dots preserved). nil is allowed for a display-name-only Web Clip.
@property(nonatomic, copy, nullable) NSString *bundleIdentifier;
/// Ordered display names/identifiers, including an English name when available.
@property(nonatomic, copy) NSArray<NSString *> *displayNames;
/// Bundle directory name (for example `MobileSafari.app`), used by Folders/.
@property(nonatomic, copy, nullable) NSString *bundleDirectoryName;
/// The target app's own icon file/asset names, in caller preference order.
@property(nonatomic, copy) NSArray<NSString *> *iconNames;
@property(nonatomic) TSIconRole role;
@property(nonatomic) TSDeviceIdiom idiom;
@property(nonatomic) TSIconPresentation presentation;
@property(nonatomic) CGFloat scale;
/// Requested logical size in points. Kept independently from the matched PNG's pixel dimensions.
@property(nonatomic) CGSize logicalSize;

- (instancetype)initWithBundleIdentifier:(nullable NSString *)bundleIdentifier
                            displayNames:(NSArray<NSString *> *)displayNames
                     bundleDirectoryName:(nullable NSString *)bundleDirectoryName
                               iconNames:(NSArray<NSString *> *)iconNames
                                    role:(TSIconRole)role
                                   idiom:(TSDeviceIdiom)idiom
                             presentation:(TSIconPresentation)presentation
                                   scale:(CGFloat)scale
                             logicalSize:(CGSize)logicalSize NS_DESIGNATED_INITIALIZER;
- (instancetype)init;
@end

/// A winning icon and everything needed to explain or finish it.
@interface TSIconMatch : NSObject
@property(nonatomic, readonly, nullable) TSTheme *theme; // nil for an owned photo
@property(nonatomic, readonly) NSURL *URL;
/// Scale encoded in the winning file name; 1 when the file has no scale suffix.
@property(nonatomic, readonly) CGFloat sourceScale;
@property(nonatomic, readonly) TSIconMatchFamily family;
/// Effective IB-MaskIcons of the theme that supplied this icon. Missing/false means precomposed.
@property(nonatomic, readonly) BOOL masksIcons;
/// The declared `FuzzyBundleIdentifiers` entry that supplied this match, or nil. Exact identity
/// matches always win, including over a fuzzy match in a higher theme (SB-23).
@property(nonatomic, readonly, nullable) NSString *fuzzyBundleIdentifier;
@end

/// One bundle/folder/shared-UIKit resource request.
@interface TSResourceRequest : NSObject
@property(nonatomic, copy, nullable) NSString *bundleIdentifier;
/// Bundle directory name used by Folders/<name>.app/... .
@property(nonatomic, copy, nullable) NSString *bundleDirectoryName;
/// Logical name, including namespaces/subdirectories and any explicit extension.
@property(nonatomic, copy) NSString *name;
@property(nonatomic) TSDeviceIdiom idiom;
@property(nonatomic) CGFloat scale;
/// YES only for a shared UIKit/system-glyph request. A random app's `Add` never matches `UIImages/Add.png`.
@property(nonatomic) BOOL allowsSharedUIKitNamespace;

- (instancetype)initWithBundleIdentifier:(nullable NSString *)bundleIdentifier
                     bundleDirectoryName:(nullable NSString *)bundleDirectoryName
                                    name:(NSString *)name
                                   idiom:(TSDeviceIdiom)idiom
                                   scale:(CGFloat)scale
              allowsSharedUIKitNamespace:(BOOL)allowsSharedUIKitNamespace NS_DESIGNATED_INITIALIZER;
- (instancetype)init;
@end

/// A named resource with provenance.
@interface TSResourceMatch : NSObject
@property(nonatomic, readonly) TSTheme *theme;
@property(nonatomic, readonly) NSURL *URL;
@property(nonatomic, readonly) TSResourceFamily family;
@property(nonatomic, readonly) CGFloat sourceScale;
@end

/// Independent per-layer effects for one rendering request (THEME-FORMAT.md correction 3).
@interface TSIconEffects : NSObject
@property(nonatomic, readonly, nullable) NSURL *maskURL;
@property(nonatomic, readonly, nullable) NSURL *overlayURL;
/// The general outside-SpringBoard underlay.
@property(nonatomic, readonly, nullable) NSURL *underlayURL;
/// The SpringBoard-specific underlay, or nil. Use -underlayURLForPresentation: for the fallback.
@property(nonatomic, readonly, nullable) NSURL *springBoardUnderlayURL;
@property(nonatomic, readonly, nullable) NSURL *shadowURL;
/// Requested output scale, used to turn a shadow's source-scale geometry into output pixels.
@property(nonatomic, readonly) CGFloat scale;
@property(nonatomic, readonly) BOOL hasLayers;
/// SpringBoard-specific underlay when present; otherwise the resolved general underlay.
- (nullable NSURL *)underlayURLForPresentation:(TSIconPresentation)presentation;
/// Layout needed to draw a shadow that may extend outside the icon square. Decodes only the
/// shadow's pixel dimensions; never crops the result to the icon square.
- (TSIconLayout *)layoutForPixelSize:(CGSize)pixelSize;
@end

/// Geometry for the request-based compositor. `iconRect` is the requested icon square inside a
/// possibly larger `canvasSize`; `shadowRect` is where the overhanging shadow is drawn.
@interface TSIconLayout : NSObject
@property(nonatomic, readonly) CGSize canvasSize;
@property(nonatomic, readonly) CGRect iconRect;
@property(nonatomic, readonly) CGRect shadowRect;
@property(nonatomic, readonly) BOOL hasShadow;
@end

typedef NS_ENUM(NSInteger, TSIconCompositeStatus) {
    /// The returned image is complete; use it as-is.
    TSIconCompositeStatusFinished = 0,
    /// The winning icon asks for masking, no custom mask exists: apply the platform's native mask.
    TSIconCompositeStatusNeedsNativeMask = 1,
    /// No theme match or unreadable art: keep the caller's native output.
    TSIconCompositeStatusUnavailable = 2,
};

/// A parsed CSS colour. Absent colours stay nil on TSLabelStyle rather than becoming black.
@interface TSColor : NSObject
@property(nonatomic, readonly) CGFloat red, green, blue, alpha;
@property(nonatomic, readonly) NSString *cssString;
+ (nullable instancetype)colorWithCSSString:(NSString *)string;
- (instancetype)initWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@end

/// The recognised label/badge style subset (Anemone keys plus WinterBoard label CSS). Every
/// numeric is nullable so absent is distinct from an explicit zero/false.
@interface TSLabelStyle : NSObject
@property(nonatomic, readonly, nullable) NSString *fontName;
@property(nonatomic, readonly, nullable) NSNumber *fontSize;
@property(nonatomic, readonly, nullable) NSNumber *fontWeight;
@property(nonatomic, readonly, nullable) TSColor *textColor;
@property(nonatomic, readonly, nullable) NSString *textCase;
@property(nonatomic, readonly, nullable) NSNumber *textXOffset;
@property(nonatomic, readonly, nullable) NSNumber *textYOffset;
@property(nonatomic, readonly, nullable) NSNumber *widthChange;
@property(nonatomic, readonly, nullable) NSNumber *heightChange;
@property(nonatomic, readonly, nullable) TSColor *shadowColor;
@property(nonatomic, readonly, nullable) NSNumber *shadowXOffset;
@property(nonatomic, readonly, nullable) NSNumber *shadowYOffset;
@property(nonatomic, readonly) BOOL hasShadow;
@property(nonatomic, readonly, nullable) NSNumber *shadowBlurRadius;
/// WinterBoard CSS `opacity` and `letter-spacing`; both absent unless declared.
@property(nonatomic, readonly, nullable) NSNumber *opacity;
@property(nonatomic, readonly, nullable) NSNumber *letterSpacing;
@property(nonatomic, readonly) BOOL hasAnyValue;
/// Parses a recognised WinterBoard CSS declaration string. Unknown declarations are ignored.
+ (instancetype)styleWithCSSString:(nullable NSString *)css;
/// Parses the Anemone/ThemeLib dictionary spelling.
+ (instancetype)styleWithDictionary:(nullable NSDictionary *)dictionary;
@end

/// Dock options and artwork, each key resolved independently (THEME-FORMAT.md correction 5).
@interface TSDockOptions : NSObject
@property(nonatomic, readonly, nullable) NSURL *backgroundURL;
@property(nonatomic, readonly, nullable) NSURL *maskURL;
@property(nonatomic, readonly, nullable) NSURL *overlayURL;
@property(nonatomic, readonly, nullable) NSNumber *dockMode;
@property(nonatomic, readonly, nullable) NSNumber *hideDockLabels;
@property(nonatomic, readonly, nullable) NSNumber *dockReflectIcons;
@property(nonatomic, readonly, nullable) NSNumber *dockReflections;
@property(nonatomic, readonly, nullable) NSNumber *dockBlurReflections;
@property(nonatomic, readonly, nullable) NSNumber *dockReflectionOffset;
@property(nonatomic, readonly, nullable) NSNumber *dockBlurReflectionsFactor;
@property(nonatomic, readonly, nullable) NSNumber *floatyDockBackgroundRadius;
/// SBDockReflectionHeight artwork; its pixel height sets the reflected strip in points.
@property(nonatomic, readonly, nullable) NSURL *reflectionHeightURL;
@property(nonatomic, readonly, nullable) NSNumber *reflectionHeight;
@property(nonatomic, readonly, nullable) NSNumber *reflectionAlpha;
/// Plate placement independent of icon geometry (AN-19).
@property(nonatomic, readonly, nullable) NSNumber *dockOffsetX;
@property(nonatomic, readonly, nullable) NSNumber *dockOffsetY;
@property(nonatomic, readonly, nullable) NSNumber *dockScale;
@end

/// Folder tile, expanded sheet, drop highlight and thumbnail opacity resolve independently.
@interface TSFolderOptions : NSObject
@property(nonatomic, readonly, nullable) NSURL *closedURL;
@property(nonatomic, readonly, nullable) NSURL *openURL;
@property(nonatomic, readonly, nullable) NSURL *dropURL;
@property(nonatomic, readonly, nullable) NSNumber *gridAlpha; // nil preserves SpringBoard's opacity
@property(nonatomic, readonly, nullable) NSNumber *maskRadius; // points; nil preserves the native corner radius
@end

/// Badge artwork and typography. The dictionary is taken as a whole, never member-merged.
@interface TSBadgeOptions : NSObject
@property(nonatomic, readonly, nullable) NSURL *backgroundURL;
@property(nonatomic, readonly, nullable) TSLabelStyle *style;
/// Raw whole dictionary that supplied the style, when one did.
@property(nonatomic, readonly, nullable) NSDictionary *settings;
@end

/// Dock and undocked label styles plus the two legacy switches.
@interface TSLabelOptions : NSObject
@property(nonatomic, readonly, nullable) TSLabelStyle *dockedStyle;
@property(nonatomic, readonly, nullable) TSLabelStyle *undockedStyle;
@property(nonatomic, readonly, nullable) NSNumber *undockedIconLabels;
@property(nonatomic, readonly, nullable) NSNumber *iconAlpha;
@end

/// Page-dot artwork. The document marks the interactive feature "later"; the typed lookup is
/// provided so artwork can still be inspected and resolved with the same first-theme-wins rules.
@interface TSPageDotOptions : NSObject
@property(nonatomic, readonly, nullable) NSURL *currentURL;
@property(nonatomic, readonly, nullable) NSURL *pagesURL;
@property(nonatomic, readonly, nullable) NSURL *spotlightCurrentURL;
@property(nonatomic, readonly, nullable) NSURL *spotlightPagesURL;
@end

/// How icons should be finished, merged from the active themes' Info.plist options and assets.
/// This remains the legacy process-wide view. Two icon packs with different IB-MaskIcons values
/// need TSIconMatch, whose maskIcons field belongs to the theme that supplied the icon.
@interface TSIconStyle : NSObject
@property(nonatomic, readonly, nullable) NSURL *maskURL, *overlayURL, *underlayURL, *shadowURL;
@property(nonatomic, readonly) BOOL masksThemedIcons;     // legacy: first explicit global IB-MaskIcons
@property(nonatomic, readonly) BOOL stylesUnthemedIcons;  // apply underlay/overlay/mask to icons no theme provides
@end

/// The set of installed themes plus the user's active selection. Thread-safe.
@interface TSThemeStore : NSObject
/// Default roots, in search order (see docs/ARCHITECTURE.md).
+ (NSArray<NSURL *> *)defaultRoots;
/// Process-wide store over the default roots and the preferences domain; reloads itself when
/// TSThemesChangedNotification is posted.
+ (instancetype)sharedStore;
/// Explicit store for tests and tools: scans `roots`, uses `activeNames` as the active list.
- (instancetype)initWithRoots:(NSArray<NSURL *> *)roots activeThemeNames:(NSArray<NSString *> *)activeNames;
@property(nonatomic, readonly) NSArray<TSTheme *> *installedThemes;  // sorted by name
@property(nonatomic, readonly) NSArray<TSTheme *> *activeThemes;     // priority order, missing names dropped
@property(nonatomic, readonly) TSIconStyle *iconStyle;
/// Monotonically increasing, bumped by every -reload. Cache keys include it.
@property(nonatomic, readonly) NSUInteger generation;
- (void)reload;
/// First active theme's icon for this app, or nil. Results (including misses) are cached until -reload.
- (nullable NSURL *)iconURLForBundleIdentifier:(NSString *)bundleID
                                   displayName:(nullable NSString *)displayName
                                         scale:(CGFloat)scale;
- (nullable NSURL *)resourceURLForName:(NSString *)name
                      bundleIdentifier:(NSString *)bundleID
                                 scale:(CGFloat)scale;
- (nullable NSURL *)imageURLForName:(NSString *)name scale:(CGFloat)scale;

/// New request-based lookups. Results (including misses) are generation-keyed and reload-cleared.
- (nullable TSIconMatch *)iconMatchForRequest:(TSIconRequest *)request;
- (nullable TSResourceMatch *)resourceMatchForRequest:(TSResourceRequest *)request;
- (TSIconEffects *)effectsForRequest:(TSIconRequest *)request;

/// Typed SpringBoard options. Each top-level key/artwork is resolved independently, first theme wins.
- (TSDockOptions *)dockOptionsForIdiom:(TSDeviceIdiom)idiom scale:(CGFloat)scale;
- (TSDockOptions *)dockOptionsForIdiom:(TSDeviceIdiom)idiom
                                 scale:(CGFloat)scale
                          screenSuffix:(nullable NSString *)screenSuffix;
- (TSFolderOptions *)folderOptionsForName:(nullable NSString *)name idiom:(TSDeviceIdiom)idiom scale:(CGFloat)scale;
- (TSBadgeOptions *)badgeOptionsForIdiom:(TSDeviceIdiom)idiom scale:(CGFloat)scale;
- (TSLabelOptions *)labelOptions;
- (TSPageDotOptions *)pageDotOptionsForIdiom:(TSDeviceIdiom)idiom scale:(CGFloat)scale;
@end

/// Decodes and composites icons. Returns +1 retained CGImages (caller releases), or NULL.
/// `pixelSize` is the final bitmap size in pixels (e.g. 180x180 for 60pt @3x).
CGImageRef _Nullable TSCreateImageAtURL(NSURL *URL) CF_RETURNS_RETAINED;
CGImageRef _Nullable TSCreateThemedIcon(CGImageRef icon, TSIconStyle *style, CGSize pixelSize, BOOL fromTheme) CF_RETURNS_RETAINED;

/// Request-based compositor (THEME-FORMAT.md correction 3). Resolves the request in `store` and
/// either returns a finished image or reports that the platform should apply its native mask.
/// `nativeIcon` is used only when no theme matches and the Tessera unthemed-styling policy applies;
/// pass NULL when the caller has no stock bitmap. On unreadable theme art the result is NULL and
/// `status` is Unavailable, so the caller keeps its native output. Release the returned image.
CGImageRef _Nullable TSCreateThemedIconForRequest(TSThemeStore *store,
                                                  TSIconRequest *request,
                                                  CGImageRef _Nullable nativeIcon,
                                                  CGSize pixelSize,
                                                  TSIconCompositeStatus * _Nullable status,
                                                  TSIconLayout * _Nullable * _Nullable layoutOut) CF_RETURNS_RETAINED;

NS_ASSUME_NONNULL_END
