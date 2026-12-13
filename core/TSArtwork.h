// Artwork supplied by one .theme directory. Stable preference keys are independent of display titles.
#import "Tessera.h"

NS_ASSUME_NONNULL_BEGIN
extern NSString *const TSThemeArtworkKey;
extern NSString *const TSAppIconsEnabledKey;
extern NSString *const TSWallpaperEnabledKey;
extern NSString *const TSDockEnabledKey;
extern NSString *const TSIconEffectsKey;
extern NSString *const TSClockArtworkKey;
extern NSString *const TSPageIndicatorsKey;
extern NSString *const TSCellularBarsKey;
extern NSString *const TSFoldersKey;
extern NSString *const TSBadgesKey;
extern NSString *const TSInterfaceKey;
NSArray<NSString *> *TSArtworkKeys(void);
NSString *TSArtworkTitle(NSString *key);
BOOL TSIconSubcategory(NSString *key);
/// Normalize saved exclusions, or project the three legacy switches onto the installed themes.
NSDictionary *TSDisabledArtwork(NSDictionary *_Nullable prefs, NSArray<NSString *> *installedNames);
BOOL TSAllowsArtwork(NSDictionary *disabled, NSString *themeName, NSString *key);
BOOL TSAnyThemeAllowsArtwork(NSDictionary *prefs, NSArray<NSString *> *activeNames, NSString *key);
BOOL TSAppArtworkRequested(NSDictionary *prefs, NSArray<NSString *> *activeNames, NSDictionary *_Nullable overrides);
NSString *_Nullable TSArtworkKeyForPath(NSString *relative);
NSString *TSResourceArtworkKey(NSString *_Nullable owner, NSString *name);
/// Inspect the installed files off the main thread. Titles are ordered for the settings pane.
NSArray<NSString *> *TSDetectedArtwork(TSTheme *theme);

@interface TSThemeStore (TSArtwork)
- (instancetype)initWithRoots:(NSArray<NSURL *> *)roots activeThemeNames:(NSArray<NSString *> *)names
                 iconOverrides:(nullable NSDictionary *)overrides photoRoot:(NSURL *)photoRoot
            artworkPreferences:(nullable NSDictionary *)preferences;
- (NSArray<TSTheme *> *)themesForArtwork:(NSString *)key;
@end
NS_ASSUME_NONNULL_END
