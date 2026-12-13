// Per-target choices are independent of the active theme stack. Provider IDs are directory names.
#import "Tessera.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString *const TSIconOverridesKey;
NSURL *TSIconPhotoRoot(void);

/// The dictionaries are also the on-disk representation. Catalog discovery reads filenames only.
/// Run this off the UI thread. Includes non-ID glyphs and images in nested resource directories.
NSArray<NSDictionary<NSString *, NSString *> *> *TSCatalogIconChoices(NSArray<TSTheme *> *installedThemes);
NSURL *_Nullable TSIconChoiceURL(NSDictionary *choice, NSArray<TSTheme *> *installedThemes, NSURL *photoRoot);

@interface TSThemeStore (TSIconSelection)
- (instancetype)initWithRoots:(NSArray<NSURL *> *)roots
             activeThemeNames:(NSArray<NSString *> *)activeNames
                 iconOverrides:(nullable NSDictionary *)overrides
                     photoRoot:(NSURL *)photoRoot;
- (BOOL)usesCustomIconForIdentifier:(nullable NSString *)identifier;
- (BOOL)usesOriginalIconForIdentifier:(nullable NSString *)identifier;
@end

NS_ASSUME_NONNULL_END
