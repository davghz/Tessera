#import "Tessera.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, TSClockPart) {
    TSClockPartFace,
    TSClockPartHourHand,
    TSClockPartMinuteHand,
    TSClockPartSecondHand,
    TSClockPartRedDot,
    TSClockPartBlackDot,
};

/// Each component can come from a different active theme. sourceScale describes its filename.
FOUNDATION_EXPORT TSResourceMatch *_Nullable TSClockAsset(TSThemeStore *store, TSClockPart part,
                                                           TSDeviceIdiom idiom, CGFloat scale);

NS_ASSUME_NONNULL_END
