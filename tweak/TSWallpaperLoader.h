// Wallpaper art decoding shared by the Home/Lock hosts and the page overlay.
// All calls are main-thread only; pixels are decoded on a serial background queue.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Returns already-decoded art for the current selection. Never touches the filesystem.
UIImage *_Nullable TSWallpaperCachedImage(NSURL *_Nullable url);

/// Queues one decode. Returns NO when the URL is nil, cached, failed, or already in flight.
/// The completion runs on the main queue only for the selection that requested it.
BOOL TSWallpaperLoadImage(NSURL *_Nullable url, UIScreen *_Nullable screen, dispatch_block_t completion);

/// Releases art that belongs to a selection which is no longer current.
void TSWallpaperTrimCache(void);

NS_ASSUME_NONNULL_END
