// Supply bitmaps to SpringBoard's own interactive indicator.
#import "TSTweak.h"
#import "TSOrnaments.h"

static NSHashTable<UIPageControl *> *controls;
static char imagesKey, originalArtKey, updatingKey;
static void (*originalIndicatorImage)(UIImageView *, SEL, UIImage *);
static void (*originalLayout)(UIPageControl *, SEL);
static void (*originalPageChange)(UIPageControl *, SEL, NSInteger, BOOL);

static void TSUpdatePageImages(UIPageControl *control) {
    if (!NSThread.isMainThread) return;
    SEL indicator = @selector(indicatorImageForPage:);
    SEL setter = @selector(setIndicatorImage:forPage:);
    if (!TSMethodMatches(control, indicator, "@24@0:8q16") ||
        !TSMethodMatches(control, setter, "v32@0:8@16q24")) return;
    [controls addObject:control];
    // A second layout can be requested while an indicator is being replaced. The guard
    // keeps a re-entrant layout from rewriting the same page half-way through a pass.
    if ([objc_getAssociatedObject(control, &updatingKey) boolValue]) return;
    objc_setAssociatedObject(control, &updatingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
        CGFloat scale = (control.window.screen ?: UIScreen.mainScreen).scale;
        TSPageDotOptions *options = TSEnabled() ? [TSStore() pageDotOptionsForIdiom:TSDeviceIdiomPhone scale:scale] : nil;
        // TSDecorRefresh pre-decodes both states so this layout-time lookup is cache-only.
        UIImage *active = TSDecorImage(options.currentURL);
        UIImage *inactive = TSDecorImage(options.pagesURL);
        NSMutableDictionary *saved = objc_getAssociatedObject(control, &imagesKey);
        if (!active && !inactive && !saved) return;
        if (!saved) {
            saved = [NSMutableDictionary dictionary];
            objc_setAssociatedObject(control, &imagesKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        NSInteger count = control.numberOfPages;
        // UIKit can retain per-page images across a count reduction. Keep their baselines
        // until the page returns or SpringBoard discards this control.
        for (NSInteger page = 0; page < count; ++page) {
            NSNumber *key = @(page);
            NSArray *entry = saved[key];
            UIImage *image = page == control.currentPage ? active : inactive;
            if (!entry && !image) continue;
            UIImage *current = [control indicatorImageForPage:page];
            id previous = entry && current == entry.lastObject ? entry.firstObject : current ?: NSNull.null;
            if (image) {
                if (entry && current == entry.lastObject && image == entry[1]) continue;
                UIImage *original = [image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
                objc_setAssociatedObject(original, &originalArtKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [control setIndicatorImage:original forPage:page];
                saved[key] = @[previous, image, original];
            } else if (entry) {
                [saved removeObjectForKey:key];
                if (current == entry.lastObject)
                    [control setIndicatorImage:previous == NSNull.null ? nil : previous forPage:page];
            }
        }
        if (!saved.count) objc_setAssociatedObject(control, &imagesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @finally {
        objc_setAssociatedObject(control, &updatingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void TSPageLayout(UIPageControl *self, SEL cmd) {
    originalLayout(self, cmd);
    TSUpdatePageImages(self);
}

static void TSPageChange(UIPageControl *self, SEL cmd, NSInteger page, BOOL immediately) {
    originalPageChange(self, cmd, page, immediately);
    TSUpdatePageImages(self);
}

// The leaf computes its native metrics, then forcibly templates every raster. Keep those
// metrics and give UIImageView the original pixels only for our own per-page images.
static void TSIndicatorImage(UIImageView *self, SEL cmd, UIImage *image) {
    originalIndicatorImage(self, cmd, image);
    if (image && objc_getAssociatedObject(image, &originalArtKey)) {
        IMP setImage = class_getMethodImplementation(UIImageView.class, cmd);
        UIImage *original = [self.image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        ((void (*)(id, SEL, UIImage *))setImage)(self, cmd, original);
    }
}

void TSPageDotsInstall(void) {
    controls = [NSHashTable weakObjectsHashTable];
    Class cls = NSClassFromString(@"SBIconListPageControl");
    if (![cls isSubclassOfClass:UIPageControl.class]) return;
    Class leaf = NSClassFromString(@"_UIPageIndicatorView");
    if ([leaf superclass] == UIImageView.class)
        TSHookChecked(leaf, @selector(setImage:), "v24@0:8@16", (IMP)TSIndicatorImage, (IMP *)&originalIndicatorImage);
    TSHookChecked(cls, @selector(layoutSubviews), "v16@0:8", (IMP)TSPageLayout, (IMP *)&originalLayout);
    TSHookChecked(cls, NSSelectorFromString(@"_updateCurrentPage:updateDisplayImmediately:"),
                  "v28@0:8q16B24", (IMP)TSPageChange, (IMP *)&originalPageChange);
    // Deferred for the same reason as TSDockPrewarm: no UIScreen in the constructor.
    dispatch_async(dispatch_get_main_queue(), ^{ TSPageDotsPrewarm(); });
}

void TSPageDotsPrewarm(void) {
    if (!NSThread.isMainThread || !TSEnabled()) return;
    CGFloat scale = UIScreen.mainScreen.scale;
    TSPageDotOptions *options = [TSStore() pageDotOptionsForIdiom:TSDeviceIdiomPhone scale:scale];
    // Decode on the apply path, never inside the page control's layout pass. iOS 15's Home
    // layout has no separate Search indicator, so the historical Spotlight rasters stay lazy.
    TSDecorImage(options.currentURL);
    TSDecorImage(options.pagesURL);
}

void TSPageDotsRefresh(void) {
    for (UIPageControl *control in controls.allObjects) {
        TSUpdatePageImages(control);
        [control setNeedsLayout];
    }
}
