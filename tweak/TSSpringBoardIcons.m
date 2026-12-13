// The leaf generator retains the identity and exact geometry for Home, folder miniatures,
// Library and switcher headers. The receiving cache determines when to request another image.
#import "TSAppArtwork.h"
#import "TSClockHands.h"
#import "TSCalendarLive.h"
#import "TSClients.h"
#import "TSAlternatePicker.h"
#import "../core/TSIconSelection.h"

static const char *const TSLeafABI = "@48@0:8{SBIconImageInfo={CGSize=dd}dd}16";
static NSHashTable *gCalendarIcons;
static NSHashTable *gHeaderIcons;
static NSHashTable<UIView *> *gLiveImageViews;
static __thread const void *gNativeReceiver;

static id TSGetObject(id receiver, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    return TSMethodMatches(receiver, sel, "@16@0:8") ? ((id (*)(id, SEL))objc_msgSend)(receiver, sel) : nil;
}

static NSString *TSString(id receiver, NSString *name) {
    id value = TSGetObject(receiver, name);
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static BOOL TSReadBool(id receiver, NSString *name, BOOL fallback) {
    SEL sel = NSSelectorFromString(name);
    return TSMethodMatches(receiver, sel, "B16@0:8") ? ((BOOL (*)(id, SEL))objc_msgSend)(receiver, sel) : fallback;
}

static BOOL TSAppOrBookmark(id icon) {
    // Widget and folder leaves can expose their containing application's ID. Placeholder leaves
    // may also lack a usable data source. Ask about identity only after establishing the role.
    if (TSReadBool(icon, @"isPlaceholder", YES) || TSReadBool(icon, @"hasApplicationPlaceholder", YES))
        return NO;
    return TSReadBool(icon, @"isApplicationIcon", NO) || TSReadBool(icon, @"isBookmarkIcon", NO);
}

static NSString *TSBundleID(id icon) {
    NSString *target = TSAlternateTarget(icon);
    if (![target hasPrefix:@"webclip:"]) return target;
    TSThemeStore *store = TSStore();
    if ([store usesOriginalIconForIdentifier:target] || [store usesCustomIconForIdentifier:target]) return target;
    // Keep the legacy clip identifier available to ordinary IconBundles matching. A clip
    // can expose its browser's application ID; never inherit the browser's manual selection.
    NSString *leaf = TSString(icon, @"leafIdentifier");
    return [leaf isEqual:TSString(icon, @"applicationBundleID")] ? target : leaf;
}

static UIImage *TSSystemMask(UIImage *source, TSIconImageInfo info) {
    Class cls = NSClassFromString(@"SBIcon");
    SEL shape = NSSelectorFromString(@"iconImageFromUnmaskedImage:info:");
    if (!TSMethodMatches(cls, shape, "@56@0:8@16{SBIconImageInfo={CGSize=dd}dd}24")) return nil;
    return ((UIImage *(*)(id, SEL, UIImage *, TSIconImageInfo))objc_msgSend)(cls, shape, source, info);
}

typedef UIImage *(*TSLeafIMP)(id, SEL, TSIconImageInfo);

static UIImage *TSCallNative(id icon, SEL selector, TSIconImageInfo info, TSLeafIMP imp) {
    const void *previous = gNativeReceiver;
    gNativeReceiver = (__bridge const void *)icon;
    @try {
        return TSWithNativeClientImages(^UIImage *{ return imp(icon, selector, info); });
    } @finally {
        gNativeReceiver = previous;
    }
}

static UIImage *TSGenerateOnce(id icon, SEL selector, TSIconImageInfo info, IMP original, BOOL raw) {
    TSLeafIMP call = (TSLeafIMP)original;
    if (!TSAppIconsEnabled() || !TSAppOrBookmark(icon))
        return TSCallNative(icon, selector, info, call);
    NSString *bundleID = TSBundleID(icon);
    NSString *name = TSString(icon, @"displayName");
    __block UIImage *stock;
    __block BOOL requestedStock = NO;
    UIImage *result = TSAppArtwork(bundleID, name, info.size, info.scale, TSArtworkHome, YES, raw,
        info.continuousCornerRadius, ^UIImage *(UIImage *source) { return TSSystemMask(source, info); },
        ^UIImage *(BOOL unmasked) {
            if (!unmasked) {
                requestedStock = YES;
                stock = TSCallNative(icon, selector, info, call);
                return stock;
            }
            SEL getRaw = NSSelectorFromString(@"unmaskedIconImageWithInfo:");
            if (!TSMethodMatches(icon, getRaw, TSLeafABI)) return nil;
            return TSCallNative(icon, getRaw, info, (TSLeafIMP)(void *)objc_msgSend);
        });
    if (result && [bundleID isEqualToString:@"com.apple.mobilecal"]) {
        @synchronized (gCalendarIcons) { [gCalendarIcons addObject:icon]; }
    }
    return result ?: (requestedStock ? stock : TSCallNative(icon, selector, info, call));
}

static UIImage *TSGenerate(id icon, SEL selector, TSIconImageInfo info, IMP original, BOOL raw) {
    if (gNativeReceiver == (__bridge const void *)icon) return ((TSLeafIMP)original)(icon, selector, info);
    uint64_t generation = TSGeneration();
    UIImage *result = TSGenerateOnce(icon, selector, info, original, raw);
    if (generation == TSGeneration()) return result;
    // The receiving SpringBoard cache can retain any image we return, even if Tessera's own
    // cache rejected it. Retry once against the newest store; queue a reload if a third Apply wins.
    generation = TSGeneration();
    result = TSGenerateOnce(icon, selector, info, original, raw);
    if (generation != TSGeneration()) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SEL reload = NSSelectorFromString(@"reloadIconImage");
            if (TSMethodMatches(icon, reload, "v16@0:8"))
                ((void (*)(id, SEL))objc_msgSend)(icon, reload);
        });
    }
    return result;
}

static BOOL gClockHooked;
static Class TSImageViewClass(id icon, SEL selector, id location, IMP original) {
    Class native = ((Class (*)(id, SEL, id))original)(icon, selector, location);
    if (!native || !TSAppIconsEnabled() || !TSAppOrBookmark(icon)) return native;
    NSString *bundleID = TSBundleID(icon);
    BOOL clock = [bundleID isEqualToString:@"com.apple.mobiletimer"];
    if (!clock && ![bundleID isEqualToString:@"com.apple.mobilecal"]) return native;
    CGFloat scale = UIScreen.mainScreen.scale;
    if (clock && gClockHooked && (TSHasClockFace(scale) || TSHasClockHands(scale))) return native;
    // Preserve native animation when the active pack has no raster image (including a
    // corrupt Calendar page). The native location decision is used for explicit live faces.
    TSIconImageInfo info = { CGSizeMake(60, 60), scale, 0 };
    UIImage *art = TSAppArtwork(bundleID, TSString(icon, @"displayName"), info.size, scale, TSArtworkHome,
                                YES, YES, info.continuousCornerRadius, nil, nil);
    return art ? (NSClassFromString(@"SBIconImageView") ?: native) : native;
}

static UIImage *(*gClockContents)(id, SEL);
static UIImage *(*gSquareClockContents)(id, SEL);

static UIImage *TSClockContents(id view, SEL cmd) {
    if (NSThread.isMainThread) [gLiveImageViews addObject:view];
    SEL info = NSSelectorFromString(@"iconImageInfo");
    BOOL masked = cmd == NSSelectorFromString(@"contentsImage");
    if (TSAppIconsEnabled() && TSMethodMatches(view, info, "{SBIconImageInfo={CGSize=dd}dd}16@0:8")) {
        TSIconImageInfo geometry = ((TSIconImageInfo (*)(id, SEL))objc_msgSend)(view, info);
        UIImage *art = TSClockFace(geometry, masked);
        if (art) return art;
    }
    // The original instance method owns its cache. The fixture face must never get stored in
    // _mappedContentsImage or _squareMappedContentsImage, even while hooks are enabled.
    return masked ? gClockContents(view, cmd) : gSquareClockContents(view, cmd);
}

static BOOL TSOwnMethod(Class cls, SEL selector) {
    Method method = class_getInstanceMethod(cls, selector);
    return method && method != class_getInstanceMethod(class_getSuperclass(cls), selector);
}

static NSUInteger TSHookChain(NSString *selectorName, BOOL viewClass, BOOL raw) {
    NSUInteger count = 0;
    SEL selector = NSSelectorFromString(selectorName);
    const char *encoding = viewClass ? "#24@0:8@16" : TSLeafABI;
    for (NSString *name in @[@"SBLeafIcon", @"SBHApplicationIcon", @"SBApplicationIcon", @"SBHCalendarApplicationIcon",
                             @"SBHClockApplicationIcon", @"SBBookmarkIcon", @"SBHBookmarkIcon"]) {
        Class cls = NSClassFromString(name);
        if (!cls || !TSOwnMethod(cls, selector)) continue;
        // Each overriding class has its own original IMP, including overrides which call super.
        IMP *original = calloc(1, sizeof(IMP));
        if (!original) continue;
        IMP replacement = viewClass
            ? imp_implementationWithBlock(^Class(id icon, id location) {
                return TSImageViewClass(icon, selector, location, *original);
            })
            : imp_implementationWithBlock(^UIImage *(id icon, TSIconImageInfo info) {
                return TSGenerate(icon, selector, info, *original, raw);
            });
        if (TSHookChecked(cls, selector, encoding, replacement, original)) {
            count++;
        } else {
            imp_removeBlock(replacement);
            free(original);
        }
    }
    return count;
}

static void TSReloadCalendar(void) {
    TSAppArtworkFlush();
    NSArray *icons;
    @synchronized (gCalendarIcons) { icons = gCalendarIcons.allObjects; }
    SEL reload = NSSelectorFromString(@"reloadIconImage");
    for (id icon in icons)
        if (TSMethodMatches(icon, reload, "v16@0:8")) ((void (*)(id, SEL))objc_msgSend)(icon, reload);
}

// Keep the overhang attached to the originating view so transforms, alpha, scrolling and reuse
// follow UIKit. Model caches continue to receive just the requested pixel dimensions.
static char TSShadowLayerKey, TSShadowRequestKey;
static void TSUpdateShadow(UIView *view) {
    CALayer *layer = objc_getAssociatedObject(view, &TSShadowLayerKey);
    id icon = TSGetObject(view, @"icon");
    CGRect bounds = view.bounds;
    CGFloat scale = view.traitCollection.displayScale;
    NSArray *key = @[@(TSGeneration()), [NSValue valueWithNonretainedObject:icon], [NSValue valueWithCGRect:bounds], @(scale)];
    if ([objc_getAssociatedObject(view, &TSShadowRequestKey) isEqual:key]) {
        // Same request, but SpringBoard may have dropped the sublayer while recycling the view.
        if (layer && layer.superlayer != view.layer) [view.layer addSublayer:layer];
        return;
    }
    objc_setAssociatedObject(view, &TSShadowRequestKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIImage *shadow = TSAppIconsEnabled() && TSAppOrBookmark(icon) ? TSAppShadow(TSBundleID(icon),
        TSString(icon, @"displayName"), bounds.size, scale) : nil;
    if (!shadow) {
        [layer removeFromSuperlayer];
        objc_setAssociatedObject(view, &TSShadowLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!layer) {
        layer = [CALayer layer];
        [view.layer addSublayer:layer];
        objc_setAssociatedObject(view, &TSShadowLayerKey, layer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    layer.contents = (__bridge id)shadow.CGImage;
    layer.contentsScale = scale;
    layer.bounds = (CGRect){CGPointZero, shadow.size};
    layer.position = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    [CATransaction commit];
}

// Paging recycles icon image views: a view is handed a different icon (or its image is refreshed)
// without a layout pass, so the layout hook alone left recycled views without their shadow.
static void (*gSetIconImage)(UIView *, SEL, id, id, BOOL);
static void TSSetIconImage(UIView *view, SEL cmd, id icon, id location, BOOL animated) {
    gSetIconImage(view, cmd, icon, location, animated);
    TSUpdateShadow(view);
}
static void (*gUpdateImage)(UIView *, SEL, BOOL);
static void TSUpdateImage(UIView *view, SEL cmd, BOOL animated) {
    gUpdateImage(view, cmd, animated);
    TSUpdateShadow(view);
}

static void (*gLayoutImage)(UIView *, SEL);
static void TSLayoutImage(UIView *view, SEL cmd) {
    gLayoutImage(view, cmd);
    [gLiveImageViews addObject:view];
    TSUpdateShadow(view);
}

static void TSRefreshLiveView(UIView *imageView) {
    if (!imageView.window) return;
    BOOL nativeClock = [imageView isKindOfClass:NSClassFromString(@"SBHClockApplicationIconImageView")];
    if (nativeClock) {
        SEL redraw = NSSelectorFromString(@"updateImageAnimated:");
        if (TSMethodMatches(imageView, redraw, "v20@0:8B16"))
            ((void (*)(id, SEL, BOOL))objc_msgSend)(imageView, redraw, NO);
    }
    id icon = TSGetObject(imageView, @"icon");
    if (!TSAppOrBookmark(icon)) return;
    NSString *bundleID = TSBundleID(icon);
    BOOL clock = [bundleID isEqualToString:@"com.apple.mobiletimer"];
    if (!clock && ![bundleID isEqualToString:@"com.apple.mobilecal"]) return;
    id owner = TSGetObject(imageView, @"iconView");
    if (TSGetObject(owner, @"_iconImageView") != imageView) return;
    SEL expected = NSSelectorFromString(@"expectedIconImageViewClass");
    SEL destroy = NSSelectorFromString(@"_destroyIconImageView");
    SEL update = NSSelectorFromString(@"_updateIconImageViewAnimated:");
    if (!TSMethodMatches(owner, expected, "#16@0:8") || !TSMethodMatches(owner, destroy, "v16@0:8") ||
        !TSMethodMatches(owner, update, "v20@0:8B16")) return;
    Class cls = ((Class (*)(id, SEL))objc_msgSend)(owner, expected);
    if (!cls) return;
    if (object_getClass(imageView) == cls) return;
    // Rebuild through the owner only when switching between static and live presentation.
    ((void (*)(id, SEL))objc_msgSend)(owner, destroy);
    ((void (*)(id, SEL, BOOL))objc_msgSend)(owner, update, NO);
}

static id (*gHeaderIcon)(id, SEL, id);
static id TSHeaderIcon(id controller, SEL cmd, id displayItem) {
    id icon = gHeaderIcon(controller, cmd, displayItem);
    if (icon && TSAppOrBookmark(icon)) {
        @synchronized (gHeaderIcons) { [gHeaderIcons addObject:icon]; }
    }
    return icon;
}

static void TSInvalidateSwitcherHeaderIcons(void) {
    NSArray *represented;
    @synchronized (gHeaderIcons) { represented = gHeaderIcons.allObjects; }
    if (!represented.count) return;
    id controller = TSGetObject(NSClassFromString(@"SBIconController"), @"sharedInstance");
    id cache = TSGetObject(controller, @"appSwitcherHeaderIconImageCache");
    SEL purge = NSSelectorFromString(@"purgeCachedImagesForIcons:");
    if (TSMethodMatches(cache, purge, "v24@0:8@16")) {
        // The title and cache independently observe the leaf. The title can run first and copy
        // the previous cache hit, missing the later refill. Give its ordinary loader a cold
        // entry before reloadIconImage fans out, preserving the native completion and geometry.
        ((void (*)(id, SEL, id))objc_msgSend)(cache, purge, represented);
    }
}

void TSSpringBoardIconsFlush(void) {
    TSInvalidateSwitcherHeaderIcons();
    for (UIView *view in gLiveImageViews.allObjects) {
        TSRefreshLiveView(view);
        [view setNeedsLayout];
    }
}

void TSSpringBoardIconsInstall(void) {
    gCalendarIcons = [NSHashTable weakObjectsHashTable];
    gHeaderIcons = [NSHashTable weakObjectsHashTable];
    TSHookChecked(NSClassFromString(@"SBFluidSwitcherSpaceTitleItemController"), NSSelectorFromString(@"_iconForDisplayItem:"),
                  "@24@0:8@16", (IMP)TSHeaderIcon, (IMP *)&gHeaderIcon);
    gLiveImageViews = [NSHashTable weakObjectsHashTable];
    NSUInteger masked = TSHookChain(@"generateIconImageWithInfo:", NO, NO);
    NSUInteger raw = TSHookChain(@"unmaskedIconImageWithInfo:", NO, YES);
    NSUInteger views = TSHookChain(@"iconImageViewClassForLocation:", YES, NO);
    Class clockClass = NSClassFromString(@"SBHClockApplicationIconImageView");
    BOOL maskedClock = TSHookChecked(clockClass, NSSelectorFromString(@"contentsImage"), "@16@0:8",
        (IMP)TSClockContents, (IMP *)&gClockContents);
    BOOL squareClock = TSHookChecked(clockClass, NSSelectorFromString(@"squareContentsImage"), "@16@0:8",
        (IMP)TSClockContents, (IMP *)&gSquareClockContents);
    gClockHooked = maskedClock && squareClock;
    TSClockHandsInstall();
    TSHookChecked(NSClassFromString(@"SBIconImageView"), @selector(layoutSubviews),
                  "v16@0:8", (IMP)TSLayoutImage, (IMP *)&gLayoutImage);
    TSHookChecked(NSClassFromString(@"SBIconImageView"), NSSelectorFromString(@"setIcon:location:animated:"),
                  "v36@0:8@16@24B32", (IMP)TSSetIconImage, (IMP *)&gSetIconImage);
    TSHookChecked(NSClassFromString(@"SBIconImageView"), NSSelectorFromString(@"updateImageAnimated:"),
                  "v20@0:8B16", (IMP)TSUpdateImage, (IMP *)&gUpdateImage);
    for (NSString *name in @[UIApplicationSignificantTimeChangeNotification, NSCalendarDayChangedNotification,
                             NSCurrentLocaleDidChangeNotification, NSSystemTimeZoneDidChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(__unused NSNotification *note) { TSReloadCalendar(); }];
    }
    TSLog(@"Home icon hooks: %lu finished, %lu raw, %lu view choices, live clock %d",
          (unsigned long)masked, (unsigned long)raw, (unsigned long)views, gClockHooked);
}
