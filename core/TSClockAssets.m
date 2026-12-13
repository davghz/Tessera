#import "TSArtwork.h"
#import "TSClockAssets.h"
#import "TSInternal.h"

static NSArray<NSString *> *TSClockStems(TSClockPart part) {
    NSString *classic;
    switch (part) {
        case TSClockPartFace: return @[@"ClockIconBackgroundSquare", @"ClockIconBackgroundSquare-large"];
        case TSClockPartHourHand: classic = @"ClockIconHourHand"; break;
        case TSClockPartMinuteHand: classic = @"ClockIconMinuteHand"; break;
        case TSClockPartSecondHand: classic = @"ClockIconSecondHand"; break;
        case TSClockPartRedDot: classic = @"ClockIconRedDot"; break;
        case TSClockPartBlackDot: classic = @"ClockIconBlackDot"; break;
        default: return @[];
    }
    return @[[@"Modern" stringByAppendingString:classic], classic];
}

TSResourceMatch *TSClockAsset(TSThemeStore *store, TSClockPart part, TSDeviceIdiom idiom, CGFloat scale) {
    NSString *key = [NSString stringWithFormat:@"%lu\037clock\037%ld\037%ld\037%.4f",
                     (unsigned long)store.generation, (long)part, (long)idiom, scale];
    return [store ts_cachedObjectForKey:key resolver:^id {
        TSResourceRequest *request = [[TSResourceRequest alloc]
            initWithBundleIdentifier:TSFormatValue(TSFormatSpringBoardBundleIdentifier)
            bundleDirectoryName:@"SpringBoard.app" name:@"" idiom:idiom scale:scale
            allowsSharedUIKitNamespace:NO];
        NSArray *stems = TSClockStems(part);
        for (TSTheme *theme in [store themesForArtwork:TSClockArtworkKey]) {
            for (NSString *stem in stems) {
                request.name = stem;
                TSResourceMatch *match = TSResourceMatchInTheme(theme, request);
                if (match) return match;
            }
        }
        return nil;
    }];
}
