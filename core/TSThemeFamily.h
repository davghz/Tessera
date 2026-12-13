// Picker metadata. Family membership never substitutes a family name for a component directory ID.
#import "Tessera.h"

NS_ASSUME_NONNULL_BEGIN

@interface TSThemeComponent : NSObject
@property(nonatomic, readonly) TSTheme *theme;
@property(nonatomic, readonly, nullable) NSURL *thumbnailURL;
/// Distinct designs in IconBundles and Icons, excluding family thumbnails and scale variants.
@property(nonatomic, readonly) NSUInteger iconCount;
@property(nonatomic, readonly) NSArray<NSString *> *categories;
@end

@interface TSThemeFamily : NSObject
@property(nonatomic, readonly) NSString *identifier;
@property(nonatomic, readonly) NSString *name;
@property(nonatomic, readonly) NSArray<TSThemeComponent *> *components;
@end

/// Build on a background queue. The input order is retained within each family.
NSArray<TSThemeFamily *> *TSThemeFamilies(NSArray<TSTheme *> *installed);
/// Explicit roots for offline package inspection and host fixtures.
NSArray<TSThemeFamily *> *TSThemeFamiliesAtRoots(NSArray<TSTheme *> *installed,
                                                 NSURL *packageThemeRoot, NSURL *receiptDirectory);

NS_ASSUME_NONNULL_END
