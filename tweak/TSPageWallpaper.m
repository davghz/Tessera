// Page positions come from the icon lists. The images themselves stay in the Home wallpaper.
#import "../core/TSArtwork.h"
#import "TSTweak.h"
#import "TSPageWallpaper.h"
#import "TSWallpaperLoader.h"
#import "../core/TSWallpaper.h"

@interface TSPageWallpaperImageView : UIImageView
@property(nonatomic, weak) UIView *list;
@property(nonatomic, copy) NSURL *url;
@end
@implementation TSPageWallpaperImageView
@end

static __weak UIView *rootView, *homeHost;
static NSArray<TSPageWallpaperImageView *> *pages;
static NSMutableDictionary<NSNumber *, id> *pageURLs;
static Class rootFolder, homeWindow;
static void (*originalMove)(UIView *, SEL);
static void (*originalLayout)(UIView *, SEL);
static void (*originalLists)(UIView *, SEL);
static void (*originalScroll)(UIView *, SEL, UIScrollView *);

static id TSPageObject(id object, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (!TSMethodMatches(object, selector, "@16@0:8")) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(object, selector);
}

static NSURL *TSPageURL(NSUInteger index) {
    NSNumber *key = @(index);
    id url = pageURLs[key];
    if (!url) {
        UIScreen *screen = UIScreen.mainScreen;
        CGFloat scale = screen ? screen.scale : 3;
        TSDeviceIdiom idiom = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad
            ? TSDeviceIdiomPad : TSDeviceIdiomPhone;
        url = TSPageWallpaperURL([TSStore() themesForArtwork:TSWallpaperEnabledKey], (NSInteger)index, idiom, scale) ?: NSNull.null;
        pageURLs[key] = url;
    }
    return url == NSNull.null ? nil : url;
}

static void TSPositionPages(void) {
    if (!pages.count) return;
    UIView *host = homeHost;
    UIWindow *window = rootView.window;
    CGRect bounds = host.bounds;
    CGFloat width = CGRectGetWidth(window.bounds);
    SEL managing = NSSelectorFromString(@"isPageManagementUIVisible");
    BOOL ordinaryPages = TSMethodMatches(rootView, managing, "B16@0:8") &&
        !((BOOL (*)(id, SEL))objc_msgSend)(rootView, managing);
    for (TSPageWallpaperImageView *page in pages) {
        UIView *list = page.list;
        if (!ordinaryPages || !host || !window || !list || list.window != window || width <= 0 ||
            CGRectIsEmpty(bounds) || list.hidden || rootView.hidden || window.hidden) {
            [page removeFromSuperview];
            page.image = nil;
            continue;
        }
        // Native list origins include Today, page spacing, RTL, and interactive drags.
        CGRect rect = [list convertRect:list.bounds toView:window];
        CGFloat center = (CGRectGetMidX(rect) - CGRectGetMinX(window.bounds)) / width;
        CGRect frame = CGRectOffset(bounds, (center - 0.5) * bounds.size.width, 0);
        // Decode the adjacent page before it enters the viewport. Release distant images;
        // the loader keeps the pixels so coming back does not touch the filesystem again.
        if (CGRectIntersectsRect(CGRectInset(bounds, -bounds.size.width * 0.8, 0), frame)) {
            if (!page.image) {
                page.image = TSWallpaperCachedImage(page.url);
                if (!page.image) TSWallpaperLoadImage(page.url, window.screen, ^{ TSPositionPages(); });
            }
            if (!CGRectEqualToRect(page.frame, frame)) page.frame = frame;
            if (page.superview != host && page.image) [host addSubview:page];
        } else {
            [page removeFromSuperview];
            page.image = nil;
        }
    }
}

static void TSBindPages(UIView *root) {
    if (![root.window isKindOfClass:homeWindow]) {
        if (root == rootView) {
            for (UIView *page in pages) [page removeFromSuperview];
            pages = nil;
            rootView = nil;
        }
        return;
    }
    rootView = root;
    NSMutableArray *current = [NSMutableArray array];
    id lists = TSWallpaperEnabled() ? TSPageObject(root, @"iconListViews") : nil;
    if ([lists isKindOfClass:NSArray.class]) {
        for (UIView *list in lists) {
            if (![list isKindOfClass:UIView.class]) continue;
            id model = TSPageObject(list, @"model");
            id folder = TSPageObject(model, @"folder");
            if (![folder isKindOfClass:rootFolder]) continue;
            NSArray *visible = TSPageObject(folder, @"visibleLists");
            if (![visible isKindOfClass:NSArray.class]) continue;
            NSUInteger index = [visible indexOfObjectIdenticalTo:model];
            if (index == NSNotFound) continue;
            NSURL *url = TSPageURL(index);
            if (!url) continue;
            TSPageWallpaperImageView *page = nil;
            for (TSPageWallpaperImageView *old in pages) {
                if (old.list == list && [old.url isEqual:url]) { page = old; break; }
            }
            if (!page) {
                page = [[TSPageWallpaperImageView alloc] initWithFrame:CGRectZero];
                page.userInteractionEnabled = NO;
                page.accessibilityElementsHidden = YES;
                page.contentMode = UIViewContentModeScaleAspectFill;
                page.clipsToBounds = YES;
                page.list = list;
                page.url = url;
            }
            [current addObject:page];
        }
    }
    for (TSPageWallpaperImageView *old in pages)
        if (![current containsObject:old]) [old removeFromSuperview];
    pages = current;
    TSPositionPages();
}

void TSPageWallpaperUpdateHost(UIView *host, BOOL home) {
    if (homeHost == host && home) {
        TSPositionPages();
        return;
    }
    if (!home && homeHost != host) return;
    for (UIView *page in pages) [page removeFromSuperview];
    homeHost = home ? host : nil;
    TSPositionPages();
}

void TSPageWallpaperRestack(UIView *host) {
    // Keep page art above a still that was attached after the page children.
    if (!host || host != homeHost) return;
    for (TSPageWallpaperImageView *page in pages)
        if (page.superview == host) [host bringSubviewToFront:page];
}

static void TSRootMoved(UIView *root, SEL cmd) {
    originalMove(root, cmd);
    TSBindPages(root);
}

static void TSRootLayout(UIView *root, SEL cmd) {
    originalLayout(root, cmd);
    TSBindPages(root);
}

static void TSRootLists(UIView *root, SEL cmd) {
    originalLists(root, cmd);
    TSBindPages(root);
}

static void TSRootScrolled(UIView *root, SEL cmd, UIScrollView *scroll) {
    originalScroll(root, cmd, scroll);
    if (root == rootView) TSPositionPages();
}

void TSPageWallpaperRefresh(void) {
    for (UIView *page in pages) [page removeFromSuperview];
    pages = nil;
    [pageURLs removeAllObjects];
    if (rootView) TSBindPages(rootView);
}

void TSPageWallpaperInstall(void) {
    rootFolder = NSClassFromString(@"SBRootFolder");
    homeWindow = NSClassFromString(@"SBHomeScreenWindow");
    Class root = NSClassFromString(@"SBRootFolderView");
    if (!root || !rootFolder || !homeWindow) return;
    pageURLs = [NSMutableDictionary dictionary];
    // Each selector is independent: losing one (an OS revision) must not disable the others.
    TSHookChecked(root, @selector(scrollViewDidScroll:), "v24@0:8@16",
                  (IMP)TSRootScrolled, (IMP *)&originalScroll);
    TSHookChecked(root, NSSelectorFromString(@"updateIconListViews"), "v16@0:8",
                  (IMP)TSRootLists, (IMP *)&originalLists);
    TSHookChecked(root, @selector(didMoveToWindow), "v16@0:8", (IMP)TSRootMoved, (IMP *)&originalMove);
    TSHookChecked(root, @selector(layoutSubviews), "v16@0:8", (IMP)TSRootLayout, (IMP *)&originalLayout);
}
