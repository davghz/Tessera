// SpringBoard, iOS 15.6.1. Keep each theme still in Apple's wallpaper variant view.
#import "../core/TSArtwork.h"
#import "TSTweak.h"
#import "TSWallpaperViews.h"
#import "TSPageWallpaper.h"
#import "TSWallpaperLoader.h"
#import "../core/TSWallpaper.h"

@interface TSThemeWallpaperImageView : UIImageView
@end
@implementation TSThemeWallpaperImageView
@end

static Class wallpaperWindow;
static NSHashTable<UIView *> *hosts;
static char imageKey;
static UIImage *homeImage, *lockImage;
static NSURL *homeURL, *lockURL;
static CGFloat homeAlpha;
static uint64_t imageGeneration = UINT64_MAX;
static void (*originalLayout)(UIView *, SEL);
static void (*originalMove)(UIView *, SEL);
static void (*originalVariant)(UIView *, SEL, NSInteger, id);

static void TSUpdateWallpaper(UIView *host);

static void TSRefreshHosts(void) {
    for (UIView *host in hosts.allObjects) TSUpdateWallpaper(host);
}

static void TSLoadStills(void) {
    uint64_t generation = TSGeneration();
    UIScreen *screen = UIScreen.mainScreen;
    CGFloat scale = screen ? screen.scale : 3;
    if (imageGeneration != generation) {
        imageGeneration = generation;
        homeImage = nil;
        lockImage = nil;
        TSDeviceIdiom idiom = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad
            ? TSDeviceIdiomPad : TSDeviceIdiomPhone;
        NSArray *themes = TSWallpaperEnabled() ? [TSStore() themesForArtwork:TSWallpaperEnabledKey] : @[];
        homeURL = TSHomeWallpaperURL(themes, idiom, scale);
        lockURL = TSLockWallpaperURL(themes, idiom, scale);
        homeAlpha = TSHomeWallpaperAlpha(themes);
    }
    // Never decode here: layoutSubviews and scroll callbacks are hot. A completion repaints
    // the hosts once the serial background decoder has the pixels. A zero-alpha Home still is
    // never decoded because it would be invisible.
    if (!homeImage && homeURL && homeAlpha > 0) {
        homeImage = TSWallpaperCachedImage(homeURL);
        if (!homeImage) TSWallpaperLoadImage(homeURL, screen, ^{ TSRefreshHosts(); });
    }
    if (!lockImage && lockURL) {
        lockImage = TSWallpaperCachedImage(lockURL);
        if (!lockImage) TSWallpaperLoadImage(lockURL, screen, ^{ TSRefreshHosts(); });
    }
}

static void TSUpdateWallpaper(UIView *host) {
    TSThemeWallpaperImageView *view = objc_getAssociatedObject(host, &imageKey);
    UIImage *image = nil;
    CGFloat alpha = 1;
    BOOL home = NO;
    SEL variant = NSSelectorFromString(@"variant");
    if ([host.window isKindOfClass:wallpaperWindow] && TSMethodMatches(host, variant, "q16@0:8")) {
        [hosts addObject:host];
        TSLoadStills();
        NSInteger role = ((NSInteger (*)(id, SEL))objc_msgSend)(host, variant);
        if (role == 0) image = lockImage;
        if (role == 1) {
            home = YES;
            image = homeImage;
            alpha = homeAlpha;
        }
    } else {
        [hosts removeObject:host];
    }

    if (!image || alpha == 0) {
        if (view) {
            [view removeFromSuperview];
            objc_setAssociatedObject(host, &imageKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        TSPageWallpaperUpdateHost(host, home);
        return;
    }
    if (!view) {
        view = [[TSThemeWallpaperImageView alloc] initWithFrame:host.bounds];
        view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        view.contentMode = UIViewContentModeScaleAspectFill;
        view.clipsToBounds = YES;
        view.userInteractionEnabled = NO;
        view.accessibilityElementsHidden = YES;
        [host addSubview:view];
        objc_setAssociatedObject(host, &imageKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // A newly installed still is the last subview; page art must stay above it.
        TSPageWallpaperRestack(host);
    }
    if (view.image != image) view.image = image;
    if (view.alpha != alpha) view.alpha = alpha;
    TSPageWallpaperUpdateHost(host, home);
}

static void TSHostLayout(UIView *host, SEL cmd) {
    originalLayout(host, cmd);
    TSUpdateWallpaper(host);
}

static void TSHostMoved(UIView *host, SEL cmd) {
    originalMove(host, cmd);
    TSUpdateWallpaper(host);
}

static void TSVariantChanged(UIView *host, SEL cmd, NSInteger variant, id factory) {
    originalVariant(host, cmd, variant, factory);
    TSUpdateWallpaper(host);
}

void TSWallpaperRefresh(void) {
    // Drop the old selection's decoded pixels and let the new generation repaint from cache or
    // the background decoder. Hosts may already be retired when Apply runs.
    homeImage = nil;
    lockImage = nil;
    homeURL = nil;
    lockURL = nil;
    imageGeneration = UINT64_MAX;
    for (UIView *host in hosts.allObjects) TSUpdateWallpaper(host);
    TSWallpaperTrimCache();
    TSPageWallpaperRefresh();
}

void TSWallpaperInstall(void) {
    TSPageWallpaperInstall();
    Class cls = NSClassFromString(@"SBFWallpaperView");
    wallpaperWindow = NSClassFromString(@"_SBWallpaperWindow");
    if (!cls || !wallpaperWindow) return;
    hosts = [NSHashTable weakObjectsHashTable];
    // Each selector is independent: losing one (an OS revision) must not disable the others.
    TSHookChecked(cls, NSSelectorFromString(@"setVariant:withAnimationFactory:"),
                  "v32@0:8q16@24", (IMP)TSVariantChanged, (IMP *)&originalVariant);
    TSHookChecked(cls, @selector(layoutSubviews), "v16@0:8", (IMP)TSHostLayout, (IMP *)&originalLayout);
    TSHookChecked(cls, @selector(didMoveToWindow), "v16@0:8", (IMP)TSHostMoved, (IMP *)&originalMove);
}
