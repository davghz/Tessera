#import "TSTweak.h"

NS_ASSUME_NONNULL_BEGIN

/// A complete non-live Clock tile: the themed (or native) dial plus the available themed hands
/// and pins at the current time. Used by folder miniatures, the switcher header and other
/// static consumers. Returns nil when the active stack supplies no Clock component, so the
/// caller keeps the native result.
UIImage *_Nullable TSClockStaticTile(CGSize size, CGFloat scale, TSThemeStore *store);

NS_ASSUME_NONNULL_END
