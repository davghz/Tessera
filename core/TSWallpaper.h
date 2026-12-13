#import "Tessera.h"

NS_ASSUME_NONNULL_BEGIN

/// Resolve each surface independently in active-theme priority order.
NSURL *_Nullable TSHomeWallpaperURL(NSArray<TSTheme *> *themes, TSDeviceIdiom idiom, CGFloat scale);
NSURL *_Nullable TSLockWallpaperURL(NSArray<TSTheme *> *themes, TSDeviceIdiom idiom, CGFloat scale);
/// A zero-based Home icon page. Missing art and invalid indices yield nil.
NSURL *_Nullable TSPageWallpaperURL(NSArray<TSTheme *> *themes, NSInteger page, TSDeviceIdiom idiom, CGFloat scale);
/// Opacity of the theme's Home still. A missing or malformed value uses full opacity.
CGFloat TSHomeWallpaperAlpha(NSArray<TSTheme *> *themes);

NS_ASSUME_NONNULL_END
