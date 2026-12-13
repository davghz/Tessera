// Resolve WinterBoard cellular bitmaps through the active Tessera theme stack.
#import "../core/TSArtwork.h"
#import "TSTweak.h"
#import "TSOrnaments.h"
#import "../core/TSInternal.h"
#import <QuartzCore/QuartzCore.h>

static NSHashTable<UIView *> *signalViews;
static char stateKey, updatingKey;

@interface TSCellularArtworkState : NSObject
@property(nonatomic, strong) UIImageView *imageView;
@property(nonatomic, strong) NSMapTable<CALayer *, NSNumber *> *originalVisibility;
@end
@implementation TSCellularArtworkState
@end

static NSURL *TSCellularAsset(UIView *view, NSInteger bars) {
    BOOL locked = NO;
    for (UIView *parent = view; parent; parent = parent.superview) {
        NSString *name = NSStringFromClass(parent.class).lowercaseString;
        if ([name containsString:@"coversheet"] || [name containsString:@"lockscreen"]) {
            locked = YES;
            break;
        }
    }
    CGFloat scale = (view.window.screen ?: UIScreen.mainScreen).scale;
    TSThemeStore *store = TSStore();
    NSString *key = [NSString stringWithFormat:@"cellular/%d/%ld/%.2f", locked, (long)bars, scale];
    return [store ts_cachedObjectForKey:key resolver:^id {
        NSString *tail = [NSString stringWithFormat:@"%ld_Bars", (long)bars];
        NSArray *names = @[[locked ? @"LockScreen_" : @"Black_" stringByAppendingString:tail],
                           [@"ColorOnGrayShadow_" stringByAppendingString:tail]];
        for (TSTheme *theme in [store themesForArtwork:TSCellularBarsKey]) {
            for (NSString *dir in @[@"UIImages", @"Bundles/com.apple.UIKit", @"Folders/UIKit.framework"]) {
                for (NSString *name in names) {
                    NSURL *url = TSAssetURLInDirectory(theme, dir, name, scale, TSDeviceIdiomPhone);
                    if (url) return url;
                }
            }
        }
        return nil;
    }];
}

static void TSRestoreCellularLayers(UIView *view) {
    TSCellularArtworkState *state = objc_getAssociatedObject(view, &stateKey);
    for (CALayer *layer in state.originalVisibility.keyEnumerator) {
        if (layer.superlayer == view.layer)
            layer.hidden = [[state.originalVisibility objectForKey:layer] boolValue];
    }
    [state.originalVisibility removeAllObjects];
}

static void TSDisplayCellular(UIView *view) {
    [signalViews addObject:view];
    UIImage *image = nil;
    SEL active = NSSelectorFromString(@"numberOfActiveBars");
    if (TSEnabled() && TSMethodMatches(view, active, "q16@0:8")) {
        NSInteger bars = ((NSInteger (*)(id, SEL))objc_msgSend)(view, active);
        if (bars >= 0 && bars <= 4) image = TSDecorImage(TSCellularAsset(view, bars));
    }
    TSCellularArtworkState *state = objc_getAssociatedObject(view, &stateKey);
    if (!image) {
        [state.imageView removeFromSuperview];
        objc_setAssociatedObject(view, &stateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!state) {
        state = [TSCellularArtworkState new];
        state.originalVisibility = [NSMapTable weakToStrongObjectsMapTable];
        state.imageView = [[UIImageView alloc] initWithFrame:view.bounds];
        state.imageView.userInteractionEnabled = NO;
        state.imageView.isAccessibilityElement = NO;
        state.imageView.contentMode = UIViewContentModeScaleAspectFit;
        objc_setAssociatedObject(view, &stateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // UIKit may rebuild the bar subviews when its bar count or icon size changes.
    if (state.imageView.superview != view) [view addSubview:state.imageView];
    SEL activeColor = NSSelectorFromString(@"activeColor");
    id tint = TSMethodMatches(view, activeColor, "@16@0:8") ?
              ((id (*)(id, SEL))objc_msgSend)(view, activeColor) : nil;
    state.imageView.tintColor = [tint isKindOfClass:UIColor.class] ? tint : view.tintColor;
    if (state.imageView.image.CGImage != image.CGImage)
        state.imageView.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    state.imageView.frame = view.bounds;
    for (CALayer *layer in view.layer.sublayers.copy) {
        if (layer == state.imageView.layer) continue;
        [state.originalVisibility setObject:@(layer.hidden) forKey:layer];
        layer.hidden = YES;
    }
}

typedef void (*TSCellularMethod)(UIView *, SEL);
static TSCellularMethod nativeLayout, nativeBars, nativeActiveBars, nativeColors;

static void TSUpdateCellular(UIView *view, SEL command, TSCellularMethod original) {
    if (!NSThread.isMainThread || objc_getAssociatedObject(view, &updatingKey)) {
        if (original) original(view, command);
        return;
    }
    objc_setAssociatedObject(view, &updatingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
        TSRestoreCellularLayers(view);
        if (original) original(view, command);
        TSDisplayCellular(view);
    } @finally {
        objc_setAssociatedObject(view, &updatingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void TSCellLayout(UIView *v, SEL s) { TSUpdateCellular(v, s, nativeLayout); }
static void TSCellBars(UIView *v, SEL s) { TSUpdateCellular(v, s, nativeBars); }
static void TSCellActiveBars(UIView *v, SEL s) { TSUpdateCellular(v, s, nativeActiveBars); }
static void TSCellColors(UIView *v, SEL s) { TSUpdateCellular(v, s, nativeColors); }

static void (*nativeSetStrength)(UIView *, SEL, NSInteger);
static void (*nativeSetColor)(UIView *, SEL, id);
static void TSSetStrength(UIView *view, SEL cmd, NSInteger value) {
    nativeSetStrength(view, cmd, value);
    TSUpdateCellular(view, NULL, NULL);
}
static void TSSetColor(UIView *view, SEL cmd, id color) {
    nativeSetColor(view, cmd, color);
    TSUpdateCellular(view, NULL, NULL);
}

void TSCellularInstall(void) {
    Class cls = NSClassFromString(@"_UIStatusBarCellularSignalView");
    if (![cls isSubclassOfClass:UIView.class]) return;
    signalViews = [NSHashTable weakObjectsHashTable];
    TSHookChecked(cls, NSSelectorFromString(@"setNumberOfActiveBars:"), "v24@0:8q16", (IMP)TSSetStrength, (IMP *)&nativeSetStrength);
    TSHookChecked(cls, NSSelectorFromString(@"setActiveColor:"), "v24@0:8@16", (IMP)TSSetColor, (IMP *)&nativeSetColor);
    TSHookChecked(cls, @selector(layoutSubviews), "v16@0:8", (IMP)TSCellLayout, (IMP *)&nativeLayout);
    TSHookChecked(cls, NSSelectorFromString(@"_updateBars"), "v16@0:8", (IMP)TSCellBars, (IMP *)&nativeBars);
    TSHookChecked(cls, NSSelectorFromString(@"_updateActiveBars"), "v16@0:8", (IMP)TSCellActiveBars, (IMP *)&nativeActiveBars);
    TSHookChecked(cls, NSSelectorFromString(@"_colorsDidChange"), "v16@0:8", (IMP)TSCellColors, (IMP *)&nativeColors);
}

void TSCellularRefresh(void) {
    for (UIView *view in signalViews.allObjects) TSUpdateCellular(view, NULL, NULL);
}
