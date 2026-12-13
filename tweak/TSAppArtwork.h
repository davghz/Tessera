// Shared app-identity rendering. Raw requests have no mask, underlay, overlay or shadow.
#import "TSTweak.h"

typedef NS_ENUM(NSInteger, TSArtworkRole) {
    TSArtworkHome, TSArtworkTable, TSArtworkNotification, TSArtworkSpotlight
};

UIImage * _Nullable TSAppArtwork(NSString * _Nullable bundleID, NSString * _Nullable displayName,
    CGSize size, CGFloat scale, TSArtworkRole role, BOOL springBoardPresentation, BOOL raw,
    CGFloat cornerRadius, UIImage * _Nullable (^ _Nullable nativeMask)(UIImage * _Nonnull),
    UIImage * _Nullable (^ _Nullable stock)(BOOL unmasked));

UIImage * _Nullable TSClockFace(TSIconImageInfo info, BOOL masked);
BOOL TSHasClockFace(CGFloat scale);
/// Only the exterior pixels. The model bitmap already includes the part inside its requested bounds.
UIImage * _Nullable TSAppShadow(NSString * _Nullable identity, NSString * _Nullable name, CGSize size, CGFloat scale);
void TSAppArtworkFlush(void);
