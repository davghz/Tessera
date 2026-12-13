#import <UIKit/UIKit.h>

/// Run a SpringBoard stock generation call without reapplying Tessera at nested client APIs.
UIImage * _Nullable TSWithNativeClientImages(UIImage * _Nullable (^ _Nonnull block)(void));
