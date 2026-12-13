// iOS 15 SpringBoard's ornament views. The consulted selectors and ivars are in docs/RECON.md.
#import "TSTweak.h"
#import "TSTextStyle.h"
#import "TSOrnaments.h"
#import <QuartzCore/QuartzCore.h>
#import <CoreImage/CoreImage.h>
#import <math.h>

static NSHashTable<UIView *> *docks, *badges, *iconViews;
static NSMutableDictionary *resolved;
static Ivar badgeBackground, badgeText, badgeIncoming;
static char dockKey, imageKey, shadowKey, highlightKey, refreshBadgeKey, badgeInkKey;
static void (*originalImageAlpha)(UIView *, SEL, double);
static void (*originalLabelAlpha)(UIView *, SEL, double);
static CGSize (*originalBadgeSize)(UIView *, SEL, UIImage *);
static void (*originalDockLayout)(UIView *, SEL);
static void (*originalBadgeLayout)(UIView *, SEL);
static void (*originalConfigureLabel)(UIView *, SEL, id);
static void (*originalUpdateLabel)(UIView *, SEL);
static void (*originalConfigureBadge)(UIView *, SEL, id, BOOL, id);
static id (*originalBadgeCheckout)(id, SEL, id, id, BOOL);

static id TSRead(id object, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (!TSMethodMatches(object, selector, "@16@0:8")) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(object, selector);
}

static void TSWrite(id object, NSString *name, id value) {
    SEL selector = NSSelectorFromString(name);
    if (TSMethodMatches(object, selector, "v24@0:8@16"))
        ((void (*)(id, SEL, id))objc_msgSend)(object, selector, value);
}

static id TSCached(id<NSCopying> key, id (^resolve)(void)) {
    id result = resolved[key];
    if (!result) {
        result = resolve() ?: NSNull.null;
        resolved[key] = result;
    }
    return result == NSNull.null ? nil : result;
}

static NSNumber *TSOption(NSString *key) {
    return TSCached(key, ^id{
        TSThemeStore *store = TSStore();
        if ([key isEqual:@"IconAlpha"]) return store.labelOptions.iconAlpha;
        if ([key isEqual:@"UndockedIconLabels"]) return store.labelOptions.undockedIconLabels;
        if ([key isEqual:@"HideDockLabels"])
            return [store dockOptionsForIdiom:TSDeviceIdiomPhone scale:UIScreen.mainScreen.scale].hideDockLabels;
        return nil;
    });
}

// Optional user alignment/reflection keys live in the Tessera domain so the pane can grow into
// them later without another resolver. A theme may carry the same keys for fixtures.
static NSNumber *TSUserNumber(NSString *key) {
    id value = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                              (__bridge CFStringRef)TSPreferencesDomain);
    return [value isKindOfClass:NSNumber.class] ? value : nil;
}

static NSNumber *TSFirstNumber(NSNumber *user, NSNumber *theme, CGFloat fallback) {
    if (user != nil) return user;
    if (theme != nil) return theme;
    return @(fallback);
}

static NSDictionary *TSDecorStyle(BOOL badge, BOOL docked) {
    if (!TSEnabled() || !NSThread.isMainThread) return nil;
    if (!badge && (!TSAppIconsEnabled() || (docked && !TSDockEnabled()))) return nil;
    NSString *key = badge ? @"badgeStyle" : docked ? @"dockedStyle" : @"undockedStyle";
    return TSCached(key, ^id{
        if (badge) return TSResolveTextStyle(TSStore(), @"BadgeSettings", @"BadgeStyle");
        NSNumber *distinct = TSOption(@"UndockedIconLabels");
        BOOL dockStyle = docked || (distinct && !distinct.boolValue);
        return TSResolveTextStyle(TSStore(), @"IconLabelSettings", dockStyle ? @"DockedIconLabelStyle" : @"UndockedIconLabelStyle");
    });
}

static UIImage *TSReadArt(NSURL *url) {
    if (!url) return nil;
    CGImageRef pixels = TSCreateImageAtURL(url);
    if (!pixels) return nil;
    NSString *stem = url.lastPathComponent.stringByDeletingPathExtension;
    NSRange suffix = [stem rangeOfString:@"@[123]x(~iphone|~ipad)?$" options:NSRegularExpressionSearch];
    CGFloat imageScale = suffix.location == NSNotFound ? 1 : [[stem substringWithRange:NSMakeRange(suffix.location + 1, 1)] doubleValue];
    UIImage *image = [UIImage imageWithCGImage:pixels scale:imageScale orientation:UIImageOrientationUp];
    CGImageRelease(pixels);
    return image;
}

UIImage *TSDecorImage(NSURL *url) {
    return url ? TSCached(url, ^id{ return TSReadArt(url); }) : nil;
}

static UIImage *TSClassicPlate(TSThemeStore *store, TSDockOptions *options, NSString *suffix, CGFloat scale) {
    return TSCached(@[@"classic", suffix, @(scale)], ^id{
        // A higher theme's root Dock.png must beat a lower theme's bundle variant.
        NSURL *winner = options.backgroundURL;
        for (TSTheme *theme in store.activeThemes) {
            if ([winner.path hasPrefix:[theme.URL.path stringByAppendingString:@"/"]]) break;
            NSURL *rootDock = [theme.URL URLByAppendingPathComponent:@"Dock.png"];
            if ([NSFileManager.defaultManager fileExistsAtPath:rootDock.path]) return TSDecorImage(rootDock);
        }
        return TSDecorImage(winner);
    });
}

@interface TSDockLayers : NSObject
@property(nonatomic, weak) UIView *background;
@property(nonatomic, strong) CALayer *nativeMask;
@property(nonatomic, strong) CALayer *appliedMask;
@property(nonatomic, strong) UIImageView *plate;
@property(nonatomic, strong) UIImageView *overlay;
@property(nonatomic, strong) UIView *reflections;
@end
@implementation TSDockLayers
@end

static void TSRestoreDock(TSDockLayers *state) {
    if (state.appliedMask && state.background.layer.mask == state.appliedMask)
        state.background.layer.mask = state.nativeMask;
    [state.plate removeFromSuperview];
    [state.overlay removeFromSuperview];
    [state.reflections removeFromSuperview];
}

// The dock's icon art is rasterised already, so the reflection is the bottom strip of that
// bitmap, flipped. Cropping before flipping keeps the mirrored edge at the dock icon's base.
static UIImage *TSReflectionImage(UIImage *image, CGFloat points) {
    if (!image.CGImage || points <= 0) return nil;
    CGFloat scale = image.scale > 0 ? image.scale : 1;
    size_t width = CGImageGetWidth(image.CGImage);
    size_t height = CGImageGetHeight(image.CGImage);
    size_t crop = (size_t)llround(MIN(image.size.height, MAX(1, points)) * scale);
    crop = MIN(crop, height);
    if (!width || !crop) return nil;
    CGImageRef strip = CGImageCreateWithImageInRect(image.CGImage,
                                                     CGRectMake(0, height - crop, width, crop));
    if (!strip) return nil;
    UIImage *cropped = [UIImage imageWithCGImage:strip scale:scale orientation:image.imageOrientation];
    CGImageRelease(strip);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:cropped.size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextTranslateCTM(context.CGContext, 0, cropped.size.height);
        CGContextScaleCTM(context.CGContext, 1, -1);
        [cropped drawInRect:CGRectMake(0, 0, cropped.size.width, cropped.size.height)];
    }];
}

static UIImage *TSBlurredReflection(UIImage *image, CGFloat radius) {
    if (!image || radius <= 0.1) return image;
    CIImage *input = [CIImage imageWithCGImage:image.CGImage];
    CIFilter *filter = [CIFilter filterWithName:@"CIGaussianBlur"];
    if (!input || !filter) return image;
    [filter setValue:input forKey:kCIInputImageKey];
    [filter setValue:@(MIN(64, radius)) forKey:kCIInputRadiusKey];
    CIImage *output = filter.outputImage;
    if (!output) return image;
    static CIContext *context;
    if (!context) context = [CIContext contextWithOptions:nil];
    CGImageRef blurred = [context createCGImage:output fromRect:input.extent];
    if (!blurred) return image;
    UIImage *result = [UIImage imageWithCGImage:blurred scale:image.scale orientation:image.imageOrientation];
    CGImageRelease(blurred);
    return result;
}

static void TSCollectIconViews(UIView *view, Class iconClass, NSMutableArray<UIView *> *out) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:iconClass]) [out addObject:subview];
        TSCollectIconViews(subview, iconClass, out);
    }
}

static UIImage *TSCurrentIconArt(UIView *icon) {
    UIImage *snapshot = TSRead(icon, @"iconImageSnapshot");
    if ([snapshot isKindOfClass:UIImage.class] && snapshot.CGImage) return snapshot;
    UIView *imageView = TSRead(icon, @"currentImageView");
    for (NSString *getter in @[ @"displayedImage", @"contentsImage", @"image" ]) {
        id value = TSRead(imageView, getter);
        if ([value isKindOfClass:UIImage.class] && ((UIImage *)value).CGImage) return value;
    }
    return nil;
}

static void TSUpdateDockReflections(TSDockLayers *state, UIView *dock, UIView *background,
                                    TSDockOptions *options) {
    NSNumber *reflectOverride = TSUserNumber(@"DockReflectIcons");
    BOOL enabled = reflectOverride ? reflectOverride.boolValue :
        (options.dockReflectIcons.boolValue || options.dockReflections.boolValue);
    Class iconClass = NSClassFromString(@"SBIconView");
    UIView *list = TSRead(dock, @"dockListView") ?: dock;
    NSMutableArray<UIView *> *icons = [NSMutableArray array];
    if (enabled && iconClass && list) TSCollectIconViews(list, iconClass, icons);
    if (!enabled || !icons.count) {
        [state.reflections removeFromSuperview];
        state.reflections = nil;
        return;
    }
    if (!state.reflections) {
        state.reflections = [UIView new];
        state.reflections.userInteractionEnabled = NO;
        state.reflections.clipsToBounds = YES;
        state.reflections.backgroundColor = UIColor.clearColor;
    }
    UIView *container = state.reflections;
    container.frame = background.frame;
    container.hidden = background.hidden;
    container.alpha = background.alpha;
    // Sit above the plate/overlay but below SpringBoard's dock icon list so taps still reach it.
    UIView *above = state.overlay.superview ? state.overlay : (state.plate.superview ? state.plate : background);
    NSArray *siblings = above.superview.subviews;
    NSUInteger aboveIndex = [siblings indexOfObject:above];
    NSUInteger containerIndex = [siblings indexOfObject:container];
    NSUInteger listIndex = list.superview == above.superview ? [siblings indexOfObject:list] : NSNotFound;
    if (listIndex != NSNotFound && listIndex > aboveIndex) {
        if (container.superview != above.superview ||
            containerIndex < aboveIndex || containerIndex > listIndex)
            [above.superview insertSubview:container belowSubview:list];
    } else if (container.superview != above.superview ||
               containerIndex < aboveIndex) {
        [above.superview insertSubview:container aboveSubview:above];
    }
    for (UIView *view in container.subviews) [view removeFromSuperview];

    NSNumber *alphaNumber = TSUserNumber(@"DockReflectionAlpha");
    CGFloat alpha = MAX(0, MIN(1, (alphaNumber ?: options.reflectionAlpha ?: @0.35).doubleValue));
    CGFloat offset = (TSUserNumber(@"DockReflectionOffset") ?: options.dockReflectionOffset).doubleValue;
    UIImage *heightArt = TSDecorImage(options.reflectionHeightURL);
    CGFloat height = (TSUserNumber(@"DockReflectionHeight") ?: options.reflectionHeight).doubleValue;
    if (height <= 0) height = heightArt.size.height;
    if (height <= 0) height = 30;
    CGFloat blurFactor = options.dockBlurReflectionsFactor.doubleValue;
    if (blurFactor <= 0) blurFactor = 2.5;
    NSNumber *blurOverride = TSUserNumber(@"DockBlurReflections");
    BOOL blurOn = blurOverride ? blurOverride.boolValue : options.dockBlurReflections.boolValue;
    CGFloat blur = blurOn ? blurFactor * 1.5 : 0;

    for (UIView *icon in icons) {
        UIImage *art = TSCurrentIconArt(icon);
        if (!art) continue;
        CGRect imageFrame = icon.bounds;
        SEL frameSelector = NSSelectorFromString(@"iconImageFrame");
        if (TSMethodMatches(icon, frameSelector, "{CGRect={CGPoint=dd}{CGSize=dd}}16@0:8"))
            imageFrame = ((CGRect (*)(id, SEL))objc_msgSend)(icon, frameSelector);
        CGRect rect = [icon convertRect:imageFrame toView:container];
        if (rect.size.width <= 0 || rect.size.height <= 0) continue;
        CGFloat strip = MIN(height, rect.size.height);
        // Not in `resolved`: that dictionary is unbounded and only emptied on Apply, while the
        // key here holds a live UIImage. A snapshot getter can hand back a fresh image on each dock
        // layout, so every pass would add (and retain) another blurred strip per dock icon for the
        // life of the selection. A bounded NSCache keeps the reuse without the growth.
        static NSCache *reflections;
        if (!reflections) {
            reflections = [NSCache new];
            reflections.countLimit = 48;
        }
        NSArray *reflectionKey = @[ @(TSGeneration()), art, @(strip), @(blur) ];
        id reflection = [reflections objectForKey:reflectionKey];
        if (!reflection) {
            reflection = TSBlurredReflection(TSReflectionImage(art, strip), blur) ?: NSNull.null;
            [reflections setObject:reflection forKey:reflectionKey];
        }
        if (reflection == NSNull.null) reflection = nil;
        if (!reflection) continue;
        UIImageView *view = [[UIImageView alloc] initWithImage:reflection];
        view.contentMode = UIViewContentModeScaleToFill;
        view.frame = CGRectMake(rect.origin.x, CGRectGetMaxY(rect) + offset, rect.size.width, strip);
        view.alpha = alpha;
        view.userInteractionEnabled = NO;
        // Fade each strip over the part of it that is actually visible inside the dock. A single
        // top-to-bottom fade on the container left the strips (which sit at its bottom edge)
        // almost fully transparent, so no reflection could be seen on the device.
        CGFloat visible = MIN(strip, CGRectGetHeight(container.bounds) - CGRectGetMinY(view.frame));
        if (visible <= 1) continue;
        CAGradientLayer *fade = [CAGradientLayer layer];
        fade.frame = CGRectMake(0, 0, rect.size.width, visible);
        fade.colors = @[ (id)UIColor.whiteColor.CGColor,
                         (id)[UIColor.whiteColor colorWithAlphaComponent:0].CGColor ];
        view.layer.mask = fade;
        [container addSubview:view];
    }
}

static void TSUpdateDock(UIView *dock) {
    UIView *background = TSRead(dock, @"backgroundView");
    TSDockLayers *state = objc_getAssociatedObject(dock, &dockKey);
    if (state && (background != state.background || !TSDockEnabled())) {
        TSRestoreDock(state);
        objc_setAssociatedObject(dock, &dockKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        state = nil;
    }
    if (!TSDockEnabled() || ![background isKindOfClass:UIView.class] || !background.superview) return;

    UIScreen *screen = dock.window.screen ?: UIScreen.mainScreen;
    CGSize size = screen.bounds.size;
    NSString *suffix = size.width > size.height ? @"-Landscape" : [NSString stringWithFormat:@"-%.0fh", size.height];
    TSThemeStore *store = TSStore();
    TSDockOptions *options = [store dockOptionsForIdiom:TSDeviceIdiomPhone scale:screen.scale screenSuffix:suffix];
    UIImage *plate = TSClassicPlate(store, options, suffix, screen.scale);
    BOOL classic = plate && options.dockMode && options.dockMode.integerValue == 0;
    UIImage *mask = classic ? nil : TSDecorImage(options.maskURL);
    UIImage *overlay = classic ? nil : TSDecorImage(options.overlayURL);
    NSNumber *radius = options.floatyDockBackgroundRadius;
    NSNumber *reflectUser = TSUserNumber(@"DockReflectIcons");
    BOOL reflect = reflectUser ? reflectUser.boolValue :
        (options.dockReflectIcons.boolValue || options.dockReflections.boolValue);
    if (!plate && !mask && !overlay && !radius && !reflect) {
        if (state) TSRestoreDock(state);
        objc_setAssociatedObject(dock, &dockKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!state) {
        state = [TSDockLayers new];
        state.background = background;
        state.plate = [UIImageView new];
        state.overlay = [UIImageView new];
        objc_setAssociatedObject(dock, &dockKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    CGFloat corner = radius ? MAX(0, radius.doubleValue) : background.layer.cornerRadius;
    // Mask out the native material behind a classic PNG, including its transparent areas.
    // A modern mask alone shapes the material. An overlay remains outside that mask.
    if (plate || mask || radius) {
        if (!state.appliedMask || background.layer.mask != state.appliedMask) {
            state.nativeMask = background.layer.mask;
            state.appliedMask = [CALayer layer];
            background.layer.mask = state.appliedMask;
        }
        state.appliedMask.frame = background.bounds;
        state.appliedMask.contents = plate ? nil : (__bridge id)mask.CGImage;
        state.appliedMask.backgroundColor = (!plate && !mask) ? UIColor.blackColor.CGColor : nil;
        state.appliedMask.cornerRadius = corner;
        state.appliedMask.masksToBounds = YES;
    } else if (state.appliedMask) {
        if (background.layer.mask == state.appliedMask) background.layer.mask = state.nativeMask;
        state.appliedMask = nil;
    }
    CGFloat plateScale = MAX(0.5, MIN(2.0,
        TSFirstNumber(TSUserNumber(@"DockScale"), options.dockScale, 1).doubleValue));
    CGFloat offsetX = MAX(-200, MIN(200,
        TSFirstNumber(TSUserNumber(@"DockOffsetX"), options.dockOffsetX, 0).doubleValue));
    CGFloat offsetY = MAX(-200, MIN(200,
        TSFirstNumber(TSUserNumber(@"DockOffsetY"), options.dockOffsetY, 0).doubleValue));
    NSArray *images = @[plate ?: (id)NSNull.null, overlay ?: (id)NSNull.null];
    UIView *below = background;
    for (UIImageView *view in @[state.plate, state.overlay]) {
        id image = images[view == state.plate ? 0 : 1];
        if (image == NSNull.null) { [view removeFromSuperview]; continue; }
        if (view.superview != background.superview ||
            [background.superview.subviews indexOfObject:view] < [background.superview.subviews indexOfObject:below])
            [background.superview insertSubview:view aboveSubview:below];
        below = view;
        view.frame = background.frame;
        view.transform = CGAffineTransformMakeScale(plateScale, plateScale);
        view.center = CGPointMake(CGRectGetMidX(background.frame) + offsetX,
                                  CGRectGetMidY(background.frame) + offsetY);
        view.alpha = background.alpha;
        view.hidden = background.hidden;
        view.image = image;
        view.layer.cornerRadius = corner;
        view.layer.cornerCurve = background.layer.cornerCurve;
        view.clipsToBounds = YES;
        view.isAccessibilityElement = NO;
        if (view == state.plate && mask) {
            CALayer *cutout = view.layer.mask ?: [CALayer layer];
            cutout.contents = (__bridge id)mask.CGImage;
            cutout.frame = view.bounds;
            view.layer.mask = cutout;
        } else view.layer.mask = nil;
    }
    TSUpdateDockReflections(state, dock, background, options);
}

// Read the dock's artwork once on the apply path instead of inside the first layout pass.
static void TSDockPrewarm(void) {
    if (!NSThread.isMainThread || !TSDockEnabled()) return;
    UIScreen *screen = UIScreen.mainScreen;
    CGSize size = screen.bounds.size;
    NSString *suffix = size.width > size.height ? @"-Landscape" :
        [NSString stringWithFormat:@"-%.0fh", size.height];
    TSThemeStore *store = TSStore();
    TSDockOptions *options = [store dockOptionsForIdiom:TSDeviceIdiomPhone
                                                   scale:screen.scale
                                            screenSuffix:suffix];
    TSClassicPlate(store, options, suffix, screen.scale);
    TSDecorImage(options.maskURL);
    TSDecorImage(options.overlayURL);
    TSDecorImage(options.reflectionHeightURL);
}

static void TSDockLayout(UIView *self, SEL cmd) {
    originalDockLayout(self, cmd);
    [docks addObject:self];
    TSUpdateDock(self);
}

// Preserve Apple's pooled images. Record the image that the native view actually had before
// substituting, so a third-party update or a new badge count can supersede the old baseline.
static void TSSetImage(UIImageView *view, UIImage *image) {
    if (!view) return;
    NSArray *state = objc_getAssociatedObject(view, &imageKey);
    UIImage *current = view.image;
    UIImage *stock = state && current == state.lastObject ? state.firstObject : current;
    if (image && stock) {
        if (current == image && state) return;
        objc_setAssociatedObject(view, &imageKey, @[stock, image], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.image = image;
    } else if (state) {
        objc_setAssociatedObject(view, &imageKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (current == state.lastObject) view.image = stock;
    }
}

static UIImageView *TSBadgeImage(UIView *badge, Ivar ivar) {
    id object = ivar ? object_getIvar(badge, ivar) : nil;
    return [object isKindOfClass:UIImageView.class] ? object : nil;
}

static UIImage *TSStretchBadge(UIImage *image) {
    if (!image) return nil;
    return TSCached(@[@"badgeStretch", image], ^id{
        size_t w = CGImageGetWidth(image.CGImage), h = CGImageGetHeight(image.CGImage);
        if (!w || !h) return nil;
        CGFloat s = image.scale;
        CGFloat left = floor((w - 1) * 0.5), top = floor((h - 1) * 0.5);
        UIEdgeInsets cap = UIEdgeInsetsMake(top / s, left / s, (h - 1 - top) / s, (w - 1 - left) / s);
        return [image resizableImageWithCapInsets:cap resizingMode:UIImageResizingModeStretch];
    });
}

@interface TSLayerShadow : NSObject
@property(nonatomic, strong) UIColor *color;
@property(nonatomic) CGSize offset;
@property(nonatomic) CGFloat radius;
@property(nonatomic) float opacity;
@end
@implementation TSLayerShadow
@end

static void TSApplyShadow(UIView *view, NSShadow *shadow) {
    if (!view) return;
    CALayer *layer = view.layer;
    TSLayerShadow *saved = objc_getAssociatedObject(view, &shadowKey);
    if (!shadow && !saved) return;
    if (shadow) {
        if (!saved) {
            saved = [TSLayerShadow new];
            if (layer.shadowColor) saved.color = [UIColor colorWithCGColor:layer.shadowColor];
            saved.offset = layer.shadowOffset;
            saved.opacity = layer.shadowOpacity;
            saved.radius = layer.shadowRadius;
            objc_setAssociatedObject(view, &shadowKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        layer.shadowColor = ((UIColor *)shadow.shadowColor).CGColor;
        layer.shadowOffset = shadow.shadowOffset;
        layer.shadowRadius = shadow.shadowBlurRadius;
        layer.shadowOpacity = 1;
    } else {
        layer.shadowColor = saved.color.CGColor;
        layer.shadowOffset = saved.offset;
        layer.shadowOpacity = saved.opacity;
        layer.shadowRadius = saved.radius;
        objc_setAssociatedObject(view, &shadowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void TSBadgeLayout(UIView *self, SEL cmd) {
    originalBadgeLayout(self, cmd);
    [badges addObject:self];
    CGFloat scale = (self.window.screen ?: UIScreen.mainScreen).scale;
    UIImageView *back = TSBadgeImage(self, badgeBackground);
    TSBadgeOptions *options = TSEnabled() ? [TSStore() badgeOptionsForIdiom:TSDeviceIdiomPhone scale:scale] : nil;
    UIImage *plate = TSStretchBadge(TSDecorImage(options.backgroundURL));
    NSArray *backState = objc_getAssociatedObject(back, &imageKey);
    UIImage *native = backState && back.image == backState.lastObject ? backState.firstObject : back.image;
    if (plate && native) {
        UIImage *art = plate;
        NSValue *insets = [NSValue valueWithUIEdgeInsets:native.alignmentRectInsets];
        plate = TSCached(@[art, insets], ^id{ return [art imageWithAlignmentRectInsets:insets.UIEdgeInsetsValue]; });
    }
    TSSetImage(back, plate);
    NSDictionary *style = TSDecorStyle(YES, NO);
    if (style) objc_setAssociatedObject(self, &refreshBadgeKey, style, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSDictionary *attrs = TSStyleAttributes(style, nil, nil);
    UIColor *ink = attrs[NSForegroundColorAttributeName];
    if (!ink && [style[@"Opacity"] isKindOfClass:NSNumber.class])
        ink = [UIColor.whiteColor colorWithAlphaComponent:MAX(0, MIN(1, TSStyleMetric(style, @"Opacity")))];
    Ivar textIvars[] = {badgeText, badgeIncoming};
    for (NSUInteger i = 0; i < 2; i++) {
        UIImageView *view = TSBadgeImage(self, textIvars[i]);
        if (!view) continue;
        NSArray *state = objc_getAssociatedObject(view, &imageKey);
        UIImage *original = state && state.lastObject == view.image ? state.firstObject : view.image;
        UIImage *colored = nil;
        if (original && ink) {
            // Keep the baseline/alignment and the native image's alpha, including selected-state dimming.
            if (state && view.image == state.lastObject && [objc_getAssociatedObject(view, &badgeInkKey) isEqual:ink]) {
                colored = state.lastObject;
            } else {
                colored = [[original imageWithTintColor:ink renderingMode:UIImageRenderingModeAlwaysOriginal] imageWithAlignmentRectInsets:original.alignmentRectInsets];
            }
        }
        TSSetImage(view, colored);
        objc_setAssociatedObject(view, &badgeInkKey, ink, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        TSApplyShadow(view, attrs[NSShadowAttributeName]);
        // Native layout positions the current and incoming views on each pass.
        view.center = CGPointMake(view.center.x + TSStyleMetric(style, @"TextXoffset"), view.center.y + TSStyleMetric(style, @"TextYoffset"));
    }
}

static CGSize TSBadgeSize(UIView *self, SEL cmd, UIImage *image) {
    CGSize sz = originalBadgeSize(self, cmd, image);
    NSDictionary *style = TSDecorStyle(YES, NO);
    if (!style) return sz;
    sz.width = MAX(1, sz.width + TSStyleMetric(style, @"WidthChange"));
    sz.height = MAX(1, sz.height + TSStyleMetric(style, @"HeightChange"));
    return sz;
}

static void TSConfigureBadge(UIView *self, SEL cmd, NSString *text, BOOL highlighted, id animator) {
    objc_setAssociatedObject(self, &highlightKey, @(highlighted), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    originalConfigureBadge(self, cmd, text, highlighted, animator);
}

static id TSCheckoutBadge(id self, SEL cmd, NSString *text, UIFont *font, BOOL highlighted) {
    NSDictionary *style = TSDecorStyle(YES, NO);
    if (![text isKindOfClass:NSString.class] || ![font isKindOfClass:UIFont.class] || !style)
        return originalBadgeCheckout(self, cmd, text, font, highlighted);
    return originalBadgeCheckout(self, cmd, TSStyledText(style, text), TSStyleFont(style, font), highlighted);
}

static BOOL TSIsDockLocation(id location) {
    return [location isEqual:@"SBIconLocationDock"] || [location isEqual:@"SBIconLocationFloatingDock"];
}

static void TSUpdateLabel(UIView *self, SEL cmd) {
    originalUpdateLabel(self, cmd);
    if (!NSThread.isMainThread) return;
    UIView *label = TSRead(self, @"labelView");
    if (![label isKindOfClass:UIView.class]) return;
    NSDictionary *style = TSDecorStyle(NO, TSIsDockLocation(TSRead(self, @"location")));
    TSApplyShadow(label, TSStyleAttributes(style, nil, nil)[NSShadowAttributeName]);
}

static void TSConfigureLabel(UIView *self, SEL cmd, id builder) {
    originalConfigureLabel(self, cmd, builder);
    if (!NSThread.isMainThread) return;
    [iconViews addObject:self];
    NSString *location = TSRead(builder, @"iconLocation");
    if (![location isKindOfClass:NSString.class]) return;
    BOOL docked = TSIsDockLocation(location);
    NSDictionary *style = TSDecorStyle(NO, docked);
    if (!style) return;
    UIFont *font = TSRead(builder, @"font");
    if ([font isKindOfClass:UIFont.class]) {
        UIFont *styled = TSStyleFont(style, font);
        if (styled != font) TSWrite(builder, @"setFont:", styled);
    }
    UIColor *color = TSStyleColor(style[@"TextColor"]);
    if (color) TSWrite(builder, @"setTextColor:", color);
    NSString *text = TSRead(builder, @"overrideText") ?: TSRead(builder, @"text");
    if ([text isKindOfClass:NSString.class]) {
        NSString *styled = TSStyledText(style, text);
        if (![text isEqual:styled]) TSWrite(builder, @"setOverrideText:", styled);
    }

    CGFloat x = TSStyleMetric(style, @"TextXoffset"), y = TSStyleMetric(style, @"TextYoffset");
    CGFloat width = TSStyleMetric(style, @"WidthChange"), height = TSStyleMetric(style, @"HeightChange");
    if (x || y || width || height) {
        SEL get = NSSelectorFromString(@"textInsets"), set = NSSelectorFromString(@"setTextInsets:");
        if (TSMethodMatches(builder, get, "{UIEdgeInsets=dddd}16@0:8")
            && TSMethodMatches(builder, set, "v48@0:8{UIEdgeInsets=dddd}16")) {
            UIEdgeInsets insets = ((UIEdgeInsets (*)(id, SEL))objc_msgSend)(builder, get);
            insets.left += x + width * 0.5;
            insets.right += width * 0.5 - x;
            insets.top += y + height * 0.5;
            insets.bottom += height * 0.5 - y;
            ((void (*)(id, SEL, UIEdgeInsets))objc_msgSend)(builder, set, insets);
        }
    }
}

static CGFloat TSScaledAlpha(UIView *view, CGFloat alpha) {
    if (!NSThread.isMainThread) return alpha;
    [iconViews addObject:view];
    NSNumber *value = TSAppIconsEnabled() ? TSOption(@"IconAlpha") : nil;
    return value ? alpha * MAX(0, MIN(1, value.doubleValue)) : alpha;
}

static void TSImageAlpha(UIView *self, SEL cmd, double alpha) {
    originalImageAlpha(self, cmd, TSScaledAlpha(self, alpha));
}

static void TSLabelAlpha(UIView *self, SEL cmd, double alpha) {
    CGFloat value = TSScaledAlpha(self, alpha);
    if (TSEnabled() && NSThread.isMainThread) {
        BOOL docked = TSIsDockLocation(TSRead(self, @"location"));
        NSDictionary *style = TSDecorStyle(NO, docked);
        if ([style[@"Opacity"] isKindOfClass:NSNumber.class])
            value *= MAX(0, MIN(1, TSStyleMetric(style, @"Opacity")));
        if (docked && TSDockEnabled() && TSOption(@"HideDockLabels").boolValue) value = 0;
    }
    originalLabelAlpha(self, cmd, value);
}

static void TSRefreshAlpha(UIView *icon, NSString *getter, NSString *setter) {
    SEL get = NSSelectorFromString(getter), set = NSSelectorFromString(setter);
    if (TSMethodMatches(icon, get, "d16@0:8") && TSMethodMatches(icon, set, "v24@0:8d16")) {
        CGFloat native = ((CGFloat (*)(id, SEL))objc_msgSend)(icon, get);
        ((void (*)(id, SEL, CGFloat))objc_msgSend)(icon, set, native);
    }
}

static Ivar TSImageIvar(Class cls, const char *name, const char *type) {
    Ivar ivar = cls ? class_getInstanceVariable(cls, name) : NULL;
    const char *actual = ivar ? ivar_getTypeEncoding(ivar) : NULL;
    return actual && strcmp(actual, type) == 0 ? ivar : NULL;
}

void TSDecorInstall(void) {
    docks = [NSHashTable weakObjectsHashTable];
    badges = [NSHashTable weakObjectsHashTable];
    iconViews = [NSHashTable weakObjectsHashTable];
    resolved = [NSMutableDictionary dictionary];
    TSPageDotsInstall();
    Class badge = NSClassFromString(@"SBIconBadgeView");
    badgeBackground = TSImageIvar(badge, "_backgroundView", "@\"SBDarkeningImageView\"");
    badgeText = TSImageIvar(badge, "_textView", "@\"UIImageView\"");
    badgeIncoming = TSImageIvar(badge, "_incomingTextView", "@\"UIImageView\"");
    TSHookChecked(NSClassFromString(@"SBDockView"), @selector(layoutSubviews), "v16@0:8", (IMP)TSDockLayout, (IMP *)&originalDockLayout);
    TSHookChecked(badge, @selector(layoutSubviews), "v16@0:8", (IMP)TSBadgeLayout, (IMP *)&originalBadgeLayout);
    TSHookChecked(badge, NSSelectorFromString(@"_configureAnimatedForText:highlighted:animator:"), "v36@0:8@16B24@28", (IMP)TSConfigureBadge, (IMP *)&originalConfigureBadge);
    TSHookChecked(object_getClass(badge), NSSelectorFromString(@"_checkoutImageForText:font:highlighted:"), "@36@0:8@16@24B32", (IMP)TSCheckoutBadge, (IMP *)&originalBadgeCheckout);
    TSHookChecked(badge, NSSelectorFromString(@"intrinsicContentSizeForTextImage:"), "{CGSize=dd}24@0:8@16", (IMP)TSBadgeSize, (IMP *)&originalBadgeSize);
    Class icon = NSClassFromString(@"SBIconView");
    TSHookChecked(icon, NSSelectorFromString(@"_applyIconImageAlpha:"), "v24@0:8d16", (IMP)TSImageAlpha, (IMP *)&originalImageAlpha);
    TSHookChecked(icon, NSSelectorFromString(@"_applyIconLabelAlpha:"), "v24@0:8d16", (IMP)TSLabelAlpha, (IMP *)&originalLabelAlpha);
    TSHookChecked(icon, NSSelectorFromString(@"_updateLabel"), "v16@0:8", (IMP)TSUpdateLabel, (IMP *)&originalUpdateLabel);
    TSHookChecked(icon, NSSelectorFromString(@"configureLabelImageParametersBuilder:"),
                  "v24@0:8@16", (IMP)TSConfigureLabel, (IMP *)&originalConfigureLabel);
    // Never touch UIScreen (or any UIKit class whose +initialize talks to FrontBoard) from the
    // constructor: in SpringBoard that deadlocks process start-up inside +[UIScreen initialize].
    // 0.3.1~wave2 hung SpringBoard this way. Prewarm once the run loop is up.
    dispatch_async(dispatch_get_main_queue(), ^{ TSDockPrewarm(); });
}

void TSDecorRefresh(void) {
    [resolved removeAllObjects];
    TSDockPrewarm();
    TSPageDotsPrewarm();
    TSPageDotsRefresh();
    for (UIView *dock in docks.allObjects) [dock setNeedsLayout];
    NSDictionary *style = TSDecorStyle(YES, NO);
    for (UIView *badge in badges.allObjects) {
        SEL configure = NSSelectorFromString(@"_configureAnimatedForText:highlighted:animator:");
        // SpringBoard shortcuts identical strings before checking out a new font.
        // Reconfigure through the same native nil -> text sequence as a returning badge.
        if (originalConfigureBadge && (style || objc_getAssociatedObject(badge, &refreshBadgeKey)) &&
            TSMethodMatches(badge, configure, "v36@0:8@16B24@28")) {
            NSString *text = TSRead(badge, @"text");
            if ([text isKindOfClass:NSString.class] && text.length) {
                BOOL highlight = [objc_getAssociatedObject(badge, &highlightKey) boolValue];
                originalConfigureBadge(badge, configure, nil, highlight, nil);
                originalConfigureBadge(badge, configure, text, highlight, nil);
            }
        }
        objc_setAssociatedObject(badge, &refreshBadgeKey, style, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [badge setNeedsLayout];
    }
    SEL update = NSSelectorFromString(@"_updateLabel");
    for (UIView *icon in iconViews.allObjects) {
        TSRefreshAlpha(icon, @"effectiveIconImageAlpha", @"_applyIconImageAlpha:");
        TSRefreshAlpha(icon, @"effectiveIconLabelAlpha", @"_applyIconLabelAlpha:");
        if (TSMethodMatches(icon, update, "v16@0:8")) ((void (*)(id, SEL))objc_msgSend)(icon, update);
    }
}
