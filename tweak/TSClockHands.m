// SpringBoard lays out and animates five CALayers. Only change the pixels and their
// authored point size. In particular, the native second hand has its own off-centre pivot.
#import "TSClockHands.h"
#import "TSClockAssets.h"
#import "../core/TSIconSelection.h"

@interface TSClockLayerState : NSObject
@property(nonatomic) uint64_t generation;
@property(nonatomic) CGFloat scale;
@property(nonatomic) CGSize dialSize;
@property(nonatomic, strong) id nativeContents;
@property(nonatomic) CGRect nativeBounds;
@property(nonatomic, strong) id themedContents;
@end
@implementation TSClockLayerState
@end

static char TSClockStateKey;
static BOOL gClockLayersAvailable;
static void (*gClockLayout)(UIView *, SEL);
static struct {
    const char *name;
    TSClockPart part;
    Ivar ivar;
} gClockParts[] = {
    {"_hours", TSClockPartHourHand, NULL},
    {"_minutes", TSClockPartMinuteHand, NULL},
    {"_seconds", TSClockPartSecondHand, NULL},
    {"_hourMinuteDot", TSClockPartBlackDot, NULL},
    {"_secondDot", TSClockPartRedDot, NULL},
};
#define TSClockPartCount (sizeof(gClockParts) / sizeof(gClockParts[0]))

// A per-app original or alternate icon outranks the stack's live parts. Without this guard the
// layer hook would keep replacing hands under a user-chosen static tile.
static BOOL TSClockPartsAllowed(void) {
    if (!TSAppIconsEnabled()) return NO;
    TSThemeStore *store = TSStore();
    return ![store usesOriginalIconForIdentifier:@"com.apple.mobiletimer"] &&
           ![store usesCustomIconForIdentifier:@"com.apple.mobiletimer"];
}

BOOL TSHasClockHands(CGFloat scale) {
    if (!gClockLayersAvailable || !TSClockPartsAllowed()) return NO;
    TSThemeStore *store = TSStore();
    for (size_t i = 0; i < TSClockPartCount; ++i)
        if (gClockParts[i].ivar && TSClockAsset(store, gClockParts[i].part, TSDeviceIdiomPhone, scale))
            return YES;
    return NO;
}

static void TSUpdateClockLayer(CALayer *layer, TSClockPart part, CGSize dial, CGFloat scale) {
    TSClockLayerState *state = objc_getAssociatedObject(layer, &TSClockStateKey);
    uint64_t generation = TSGeneration();
    if (state && state.generation == generation && CGSizeEqualToSize(state.dialSize, dial) &&
        state.scale == scale && (!state.themedContents || layer.contents == state.themedContents)) return;
    if (!state) {
        state = [TSClockLayerState new];
        objc_setAssociatedObject(layer, &TSClockStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (state.themedContents && layer.contents == state.themedContents) {
        layer.contents = state.nativeContents;
        layer.bounds = state.nativeBounds;
    }
    state.themedContents = nil;
    state.nativeContents = nil;
    state.generation = generation;
    state.dialSize = dial;
    state.scale = scale;
    if (!TSClockPartsAllowed()) return;
    TSResourceMatch *match = TSClockAsset(TSStore(), part, TSDeviceIdiomPhone, scale);
    if (!match || !(match.sourceScale > 0)) return;
    CGImageRef image = TSCreateImageAtURL(match.URL);
    if (!image) return;
    CGFloat points = MIN(dial.width, dial.height) / (60 * match.sourceScale);
    CGSize size = CGSizeMake(CGImageGetWidth(image) * points, CGImageGetHeight(image) * points);
    state.themedContents = CFBridgingRelease(image);
    state.nativeContents = layer.contents;
    state.nativeBounds = layer.bounds;
    layer.bounds = (CGRect){layer.bounds.origin, size};
    layer.contents = state.themedContents;
}

static void TSClockLayout(UIView *view, SEL cmd) {
    gClockLayout(view, cmd);
    CGSize dial = view.bounds.size;
    if (dial.width <= 0 || dial.height <= 0) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (size_t i = 0; i < TSClockPartCount; ++i) {
        Ivar ivar = gClockParts[i].ivar;
        id layer = ivar ? object_getIvar(view, ivar) : nil;
        if ([layer isKindOfClass:CALayer.class])
            TSUpdateClockLayer(layer, gClockParts[i].part, dial, view.traitCollection.displayScale);
    }
    [CATransaction commit];
}

void TSClockHandsInstall(void) {
    Class cls = NSClassFromString(@"SBHClockApplicationIconImageView");
    if (!cls) return;
    NSUInteger matched = 0;
    for (size_t i = 0; i < TSClockPartCount; ++i) {
        Ivar ivar = class_getInstanceVariable(cls, gClockParts[i].name);
        const char *type = ivar ? ivar_getTypeEncoding(ivar) : NULL;
        if (type && strcmp(type, "@\"CALayer\"") == 0) {
            gClockParts[i].ivar = ivar;
            matched++;
        }
    }
    gClockLayersAvailable = TSHookChecked(cls, @selector(layoutSubviews), "v16@0:8",
                                           (IMP)TSClockLayout, (IMP *)&gClockLayout);
    TSLog(@"Clock hand hooks: layers %lu layout %d", (unsigned long)matched, gClockLayersAvailable);
}
