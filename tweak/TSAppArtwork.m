// App icons always render at the consumer's geometry. A cached stock image can represent a
// placeholder, an alternate icon or a temporary download state, so only cache themed products.
#import "TSAppArtwork.h"
#import "TSCalendarArtwork.h"
#import "TSClockAssets.h"
#import "TSClockHands.h"
#import "TSTextStyle.h"
#import "TSClockStatic.h"
#import "TSCalendarLive.h"
#import "../core/TSIconSelection.h"
#import "../core/TSLegacyNames.h"

static NSCache *TSArtCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.totalCostLimit = 24 * 1024 * 1024;
        cache.countLimit = 650;
    });
    return cache;
}

void TSAppArtworkFlush(void) { [TSArtCache() removeAllObjects]; }

static BOOL TSValidGeometry(CGSize size, CGFloat scale) {
    return isfinite(size.width) && isfinite(size.height) && isfinite(scale) &&
           size.width > 0 && size.height > 0 && scale > 0 &&
           size.width * scale >= 1 && size.height * scale >= 1 &&
           size.width * scale <= 4096 && size.height * scale <= 4096;
}

static UIImage *TSReadArtwork(NSURL *url, CGFloat scale) {
    if (!url) return nil;
    CGImageRef cg = TSCreateImageAtURL(url);
    if (!cg) return nil;
    UIImage *image = [UIImage imageWithCGImage:cg scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(cg);
    return image;
}

static UIGraphicsImageRenderer *TSRenderer(CGSize size, CGFloat scale) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = scale;
    format.opaque = NO;
    format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    return [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
}

static void TSDrawFitted(UIImage *image, CGSize size) {
    CGFloat ratio = MAX(size.width / image.size.width, size.height / image.size.height);
    CGSize drawn = CGSizeMake(image.size.width * ratio, image.size.height * ratio);
    [image drawInRect:CGRectMake((size.width - drawn.width) * .5, (size.height - drawn.height) * .5,
                                 drawn.width, drawn.height)];
}

static UIImage *TSTile(UIImage *image, CGSize size, CGFloat scale, NSArray *date, TSThemeStore *store) {
    if (!date && CGSizeEqualToSize(image.size, size) && image.scale == scale) return image;
    return [TSRenderer(size, scale) imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        TSDrawFitted(image, size);
        if (date) {
            TSDrawCalendarLine(date[0], TSResolveTextStyle(store, @"CalendarIconDaySettings", @"CalendarIconDayStyle"), size, YES);
            TSDrawCalendarLine(date[1], TSResolveTextStyle(store, @"CalendarIconDateSettings", @"CalendarIconDateStyle"), size, NO);
        }
    }];
}

static UIImage *TSExternalNativeMask(UIImage *icon, TSArtworkRole role) {
    NSString *stem;
    switch (role) {
        case TSArtworkHome: stem = @"AppIconMask"; break;
        case TSArtworkTable: stem = @"TableIconMask"; break;
        case TSArtworkNotification: stem = @"NotificationAppIconMask"; break;
        case TSArtworkSpotlight: stem = @"SpotlightAppIconMask"; break;
        default: return nil;
    }
    NSBundle *bundle = [NSBundle bundleWithIdentifier:@"com.apple.mobileicons.framework"] ?:
        [NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/MobileIcons.framework"];
    NSString *file = [NSString stringWithFormat:@"%@@%ldx%@", stem, (long)lround(icon.scale),
                                               role == TSArtworkHome ? @"~iphone" : @""];
    UIImage *mask = TSReadArtwork([bundle URLForResource:file withExtension:@"png"], icon.scale);
    if (!mask) return nil;
    return [TSRenderer(icon.size, icon.scale) imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        CGRect rect = (CGRect){CGPointZero, icon.size};
        [icon drawInRect:rect];
        [mask drawInRect:rect blendMode:kCGBlendModeDestinationIn alpha:1];
    }];
}

static void TSAddNames(NSMutableOrderedSet *names, id value) {
    if ([value isKindOfClass:NSString.class] && [value length]) [names addObject:value];
    else if ([value isKindOfClass:NSArray.class])
        for (id item in value)
            if ([item isKindOfClass:NSString.class] && [item length]) [names addObject:item];
}

static NSDictionary *TSAppMetadata(NSString *identity, NSString *name, TSThemeStore *store) {
    Class cls = NSClassFromString(@"LSApplicationProxy");
    SEL lookup = NSSelectorFromString(@"applicationProxyForIdentifier:");
    id proxy = nil;
    if (identity.length && TSMethodMatches(cls, lookup, "@24@0:8@16"))
        proxy = ((id (*)(id, SEL, id))objc_msgSend)(cls, lookup, identity);
    SEL urlSelector = NSSelectorFromString(@"bundleURL");
    id url = TSMethodMatches(proxy, urlSelector, "@16@0:8") ? ((id (*)(id, SEL))objc_msgSend)(proxy, urlSelector) : nil;
    SEL alternateName = NSSelectorFromString(@"alternateIconName");
    id alternate = TSMethodMatches(proxy, alternateName, "@16@0:8") ? ((id (*)(id, SEL))objc_msgSend)(proxy, alternateName) : nil;
    if (![alternate isKindOfClass:NSString.class]) alternate = nil;
    if (![url isKindOfClass:NSURL.class]) url = nil;
    NSArray *key = @[@"metadata", store, identity ?: @"", name ?: @"", url ?: NSNull.null, alternate ?: @""];
    NSDictionary *cached = [TSArtCache() objectForKey:key];
    if (cached) return cached;
    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSet];
    NSMutableOrderedSet *icons = [NSMutableOrderedSet orderedSet];
    TSAddNames(names, name);
    NSBundle *bundle = url ? [NSBundle bundleWithURL:url] : nil;
    if ([bundle.bundleIdentifier isEqual:identity]) {
        TSAddNames(names, [bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"]);
        NSURL *enURL = [bundle URLForResource:@"InfoPlist" withExtension:@"strings" subdirectory:nil localization:@"en"] ?:
                       [bundle URLForResource:@"InfoPlist" withExtension:@"strings"];
        NSDictionary *english = enURL ? [NSDictionary dictionaryWithContentsOfURL:enURL] : nil;
        // Classic name order: the visible name, then Messages' historical `SMS`, then the
        // English localization. The identity follows later in TSLegacyDisplayNames.
        if ([identity isEqualToString:@"com.apple.MobileSMS"]) TSAddNames(names, @"SMS");
        TSAddNames(names, english[@"CFBundleDisplayName"]);
        TSAddNames(names, english[@"CFBundleName"]);
        // WB-08: split-role apps historically used English role labels as icon names.
        NSURL *rolesURL = [bundle URLForResource:@"UIRoleDisplayNames" withExtension:@"strings"
                                   subdirectory:nil localization:@"en"] ?:
                          [bundle URLForResource:@"UIRoleDisplayNames" withExtension:@"strings"];
        NSDictionary *roles = rolesURL ? [NSDictionary dictionaryWithContentsOfURL:rolesURL] : nil;
        for (id role in roles.allValues) TSAddNames(names, role);
        NSDictionary *info = bundle.infoDictionary;
        TSAddNames(names, info[@"CFBundleDisplayName"]);
        TSAddNames(names, info[@"CFBundleName"]);
        for (NSString *keyName in @[@"CFBundleIcons~iphone", @"CFBundleIcons"]) {
            NSDictionary *family = info[keyName];
            if (![family isKindOfClass:NSDictionary.class]) continue;
            NSDictionary *alternates = family[@"CFBundleAlternateIcons"];
            NSDictionary *selected = alternate && [alternates isKindOfClass:NSDictionary.class] ? alternates[alternate] : nil;
            if ([selected isKindOfClass:NSDictionary.class]) {
                TSAddNames(icons, selected[@"CFBundleIconFiles"]);
                TSAddNames(icons, selected[@"CFBundleIconName"]);
                TSAddNames(icons, alternate);
            }
            NSDictionary *primary = family[@"CFBundlePrimaryIcon"];
            if (![primary isKindOfClass:NSDictionary.class]) continue;
            TSAddNames(icons, primary[@"CFBundleIconFiles"]);
            TSAddNames(icons, primary[@"CFBundleIconName"]);
        }
        TSAddNames(icons, info[@"CFBundleIconFiles"]);
        TSAddNames(icons, info[@"CFBundleIconFile"]);
    } else {
        bundle = nil;
    }
    // WB-08: Messages' historical `SMS` label and a catalog-only app's classic `icon.png`.
    NSArray *legacyNames = TSLegacyDisplayNames(identity, names.array);
    NSArray *legacyIcons = TSLegacyIconFileNames(icons.array);
    NSDictionary *result = @{@"names":legacyNames, @"icons":legacyIcons,
                             @"directory":bundle.bundleURL.lastPathComponent ?: @""};
    [TSArtCache() setObject:result forKey:key];
    return result;
}

static TSIconRequest *TSRequest(TSThemeStore *store, NSString *identity, NSString *name, CGSize size,
                                CGFloat scale, TSArtworkRole role, BOOL home) {
    NSDictionary *metadata = TSAppMetadata(identity, name, store);
    TSIconRole coreRole;
    switch (role) {
        case TSArtworkNotification: coreRole = TSIconRoleNotification; break;
        case TSArtworkTable: coreRole = TSIconRoleTable; break;
        case TSArtworkSpotlight: coreRole = TSIconRoleSpotlight; break;
        default: coreRole = TSIconRoleHome; break;
    }
    return [[TSIconRequest alloc] initWithBundleIdentifier:identity displayNames:metadata[@"names"]
        bundleDirectoryName:metadata[@"directory"] iconNames:metadata[@"icons"] role:coreRole idiom:TSDeviceIdiomPhone
        presentation:home ? TSIconPresentationSpringBoard : TSIconPresentationExternal scale:scale logicalSize:size];
}

// The request compositor opens the matched file itself. Calendar text and live Clock faces are
// already rendered, so feed the prepared tile to core's bitmap compositor with the resolved layers.
@interface TSPreparedStyle : TSIconStyle
@property(nonatomic, strong) TSIconEffects *effects;
@property(nonatomic) TSIconPresentation presentation;
@property(nonatomic) BOOL mask;
@end
@implementation TSPreparedStyle
- (NSURL *)maskURL { return self.effects.maskURL; }
- (NSURL *)underlayURL { return [self.effects underlayURLForPresentation:self.presentation]; }
- (NSURL *)overlayURL { return self.effects.overlayURL; }
- (NSURL *)shadowURL { return nil; }
- (BOOL)masksThemedIcons { return self.mask; }
@end

static UIImage *TSCropProduct(CGImageRef cg, CGRect rect, CGFloat scale) {
    if (!cg) return nil;
    // Keep the caller's exact image descriptor. An oversized shadow has its own backing layer.
    // Core centers the icon in the expanded canvas, including half-pixel origins.
    CGRect crop = CGRectMake(floor(rect.origin.x), floor(rect.origin.y),
                             round(rect.size.width), round(rect.size.height));
    CGImageRef tight = CGImageCreateWithImageInRect(cg, crop);
    CGImageRelease(cg);
    if (!tight) return nil;
    UIImage *result = [UIImage imageWithCGImage:tight scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(tight);
    return result;
}

static UIImage *TSFinishPrepared(UIImage *source, TSPreparedStyle *style, CGSize size, CGFloat scale) {
    CGSize pixels = CGSizeMake(round(size.width * scale), round(size.height * scale));
    CGImageRef composed = TSCreateThemedIcon(source.CGImage, style, pixels, YES);
    if (!composed) return nil;
    UIImage *result = [UIImage imageWithCGImage:composed scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(composed);
    if (!style.effects.shadowURL) return result;
    TSIconLayout *layout = [style.effects layoutForPixelSize:pixels];
    UIImage *shadow = TSReadArtwork(style.effects.shadowURL, scale);
    if (!layout.hasShadow || !shadow) return result;
    // An oversized shadow is presented by its own backing layer (TSAppShadow). Drawing it into
    // this icon-sized tile would clip it to a hard square around the masked artwork (Calendar,
    // Clock and other prepared tiles showed a squared shadow).
    if (layout.canvasSize.width > pixels.width || layout.canvasSize.height > pixels.height) return result;
    CGRect rect = CGRectOffset(layout.shadowRect, -layout.iconRect.origin.x, -layout.iconRect.origin.y);
    rect = CGRectApplyAffineTransform(rect, CGAffineTransformMakeScale(1.0 / scale, 1.0 / scale));
    return [TSRenderer(size, scale) imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        [shadow drawInRect:rect];
        [result drawInRect:(CGRect){CGPointZero, size}];
    }];
}

UIImage *TSAppArtwork(NSString *bundleID, NSString *displayName, CGSize size, CGFloat scale,
                      TSArtworkRole role, BOOL springBoardPresentation, BOOL raw, CGFloat cornerRadius,
                      UIImage *(^nativeMask)(UIImage *), UIImage *(^stock)(BOOL)) {
    if (!TSAppIconsEnabled() || !TSValidGeometry(size, scale) || (!bundleID.length && !displayName.length)) return nil;
    uint64_t generation = TSGeneration();
    TSThemeStore *store = TSStore();
    if ([store usesOriginalIconForIdentifier:bundleID]) return nil;
    TSIconRequest *request = TSRequest(store, bundleID, displayName, size, scale, role, springBoardPresentation);
    TSIconMatch *match = [store iconMatchForRequest:request];
    NSURL *url = match.URL;
    TSIconEffects *layers = [store effectsForRequest:request];
    BOOL calendar = [bundleID isEqualToString:@"com.apple.mobilecal"] && match.family != TSIconMatchFamilyOverride;
    // A style can be baked into a themed backdrop anywhere, but replacing the native text passes
    // is only possible in the SpringBoard main-thread host.
    BOOL calendarStyle = calendar &&
        (TSResolveTextStyle(store, @"CalendarIconDaySettings", @"CalendarIconDayStyle") != nil ||
         TSResolveTextStyle(store, @"CalendarIconDateSettings", @"CalendarIconDateStyle") != nil);
    BOOL calendarLive = calendarStyle && TSCalendarLiveSupported();
    BOOL clock = [bundleID isEqualToString:@"com.apple.mobiletimer"];
    // Only take over a Clock when the stack actually supplies a Clock part or an ordinary static
    // icon. Otherwise a mask/effects-only pack must still reach the generic path below, and a
    // class-selection probe (stock == nil) must leave the live native view alone.
    BOOL clockThemed = clock && (url != nil || TSHasClockFace(scale) || TSHasClockHands(scale));
    BOOL effects = layers.hasLayers;
    if (!url && !calendarLive && !clockThemed &&
        (raw || !stock || !store.iconStyle.stylesUnthemedIcons || !effects)) return nil;
    // A style-only Calendar can only be rendered by letting the native generator draw the base.
    // Callers that pass no stock block (class selection, Spotlight, share rows) keep native art;
    // the leaf generation that produced the image already carries the styled text.
    if (calendarLive && !url && !stock) return nil;
    NSArray *date = calendar && (url || calendarStyle)
        ? TSCalendarStrings(NSDate.date, NSLocale.currentLocale, NSCalendar.currentCalendar,
                            NSTimeZone.localTimeZone) : nil;
    // A static Clock tile is composed once per minute so returning to a folder does not keep
    // showing the hands from the hour it was first cached.
    NSNumber *clockMinute = clockThemed && !url
        ? @((NSInteger)(NSDate.date.timeIntervalSince1970 / 60.0)) : @0;
    NSArray *key = @[@(generation), bundleID ?: @"", url.path ?: @"", @(size.width), @(size.height), @(scale),
                     @(cornerRadius), @(role), @(springBoardPresentation), @(raw), date ?: @[],
                     @(calendarLive), clockMinute];
    UIImage *cached = [TSArtCache() objectForKey:key];
    if (cached) return TSGeneration() == generation ? cached : nil;
    if (!raw && !(url && calendar) && !calendarLive && !clockThemed) {
        UIImage *native = url ? nil : stock(layers.maskURL != nil);
        if (!url && (!native.CGImage || !CGSizeEqualToSize(native.size, size) || native.scale != scale)) return nil;
        TSIconLayout *layout;
        TSIconCompositeStatus status;
        CGImageRef cg = TSCreateThemedIconForRequest(store, request, native.CGImage,
            CGSizeMake(round(size.width * scale), round(size.height * scale)), &status, &layout);
        UIImage *product = TSCropProduct(cg, layout.iconRect, scale);
        // Engine policy (same as the prepared path below): theme artwork is always clipped to the
        // icon shape. The core reports NeedsNativeMask only when the theme itself sets IB-MaskIcons,
        // so also mask here when the theme ships no mask of its own.
        if (product && (status == TSIconCompositeStatusNeedsNativeMask || (url && !layers.maskURL)))
            product = nativeMask ? nativeMask(product) : TSExternalNativeMask(product, role);
        if (product && url && TSGeneration() == generation) [TSArtCache() setObject:product forKey:key
            cost:CGImageGetBytesPerRow(product.CGImage) * CGImageGetHeight(product.CGImage)];
        return TSGeneration() == generation ? product : nil;
    }
    TSPreparedStyle *style = [TSPreparedStyle new];
    style.effects = layers;
    style.presentation = request.presentation;
    // Engine policy: a themed icon is always clipped to the icon shape for where it is shown (the
    // theme's mask if it ships one, the system's otherwise), whether or not its theme sets
    // IB-MaskIcons. Artwork is never presented as a bare square.
    (void)match.masksIcons;
    style.mask = YES;
    UIImage *result = nil;
    BOOL nativeStyled = NO;
    if (url && calendar) {
        UIImage *source = TSReadArtwork(url, scale);
        if (!source) return nil;
        result = TSTile(source, size, scale, date, store);
    } else if (url) {
        UIImage *source = TSReadArtwork(url, scale);
        if (!source) return nil;
        result = TSTile(source, size, scale, nil, store);
    } else if (calendarLive) {
        // A style-only component keeps Apple's finished base and lets the CalendarUIKit text
        // passes above replace just the weekday/date. Masking it again would soften the shape.
        if (!stock) return nil;
        @try {
            TSCalendarLiveSetDrawing(YES);
            result = stock(raw);
            nativeStyled = result != nil;
        } @finally {
            TSCalendarLiveSetDrawing(NO);
        }
    } else if (clockThemed) {
        result = TSClockStaticTile(size, scale, store);
    }
    if (!result) return nil;
    if (!raw && !nativeStyled) {
        if (style.masksThemedIcons && !style.maskURL) {
            result = nativeMask ? nativeMask(result) : TSExternalNativeMask(result, role);
            if (!result) return nil;
        }
        if (effects) result = TSFinishPrepared(result, style, size, scale);
    }
    if (result && TSGeneration() == generation) {
        NSUInteger cost = (NSUInteger)(size.width * scale) * (NSUInteger)(size.height * scale) * 4;
        [TSArtCache() setObject:result forKey:key cost:cost];
    }
    return TSGeneration() == generation ? result : nil;
}

static NSURL *TSClockFaceURL(TSThemeStore *store, CGFloat scale) {
    if ([store usesOriginalIconForIdentifier:@"com.apple.mobiletimer"] ||
        [store usesCustomIconForIdentifier:@"com.apple.mobiletimer"]) return nil;
    return TSClockAsset(store, TSClockPartFace, TSDeviceIdiomPhone, scale).URL;
}

BOOL TSHasClockFace(CGFloat scale) {
    return TSAppIconsEnabled() && TSClockFaceURL(TSStore(), scale) != nil;
}

UIImage *TSClockFace(TSIconImageInfo info, BOOL masked) {
    if (!TSAppIconsEnabled() || !TSValidGeometry(info.size, info.scale)) return nil;
    uint64_t generation = TSGeneration();
    TSThemeStore *store = TSStore();
    NSURL *url = TSClockFaceURL(store, info.scale);
    if (!url) return nil;
    NSArray *key = @[@"ClockFace", @(generation), url.path, @(info.size.width), @(info.size.height),
                     @(info.scale), @(info.continuousCornerRadius), @(masked)];
    UIImage *image = [TSArtCache() objectForKey:key];
    if (image) return TSGeneration() == generation ? image : nil;
    image = TSReadArtwork(url, info.scale);
    if (!image) return nil;
    image = TSTile(image, info.size, info.scale, nil, store);
    if (masked) {
        TSIconRequest *request = TSRequest(store, @"com.apple.mobiletimer", nil, info.size, info.scale, TSArtworkHome, YES);
        TSPreparedStyle *style = [TSPreparedStyle new];
        style.effects = [store effectsForRequest:request];
        style.presentation = TSIconPresentationSpringBoard;
        style.mask = YES;
        if (!style.maskURL) {
            Class cls = NSClassFromString(@"SBIcon");
            SEL shape = NSSelectorFromString(@"iconImageFromUnmaskedImage:info:");
            if (!TSMethodMatches(cls, shape, "@56@0:8@16{SBIconImageInfo={CGSize=dd}dd}24")) return nil;
            image = ((UIImage *(*)(id, SEL, UIImage *, TSIconImageInfo))objc_msgSend)(cls, shape, image, info);
        }
        if (image && style.effects.hasLayers) {
            image = TSFinishPrepared(image, style, info.size, info.scale);
        }
    }
    if (image && TSGeneration() == generation) [TSArtCache() setObject:image forKey:key];
    return TSGeneration() == generation ? image : nil;
}

UIImage *TSAppShadow(NSString *identity, NSString *name, CGSize size, CGFloat scale) {
    if (!TSAppIconsEnabled() || !TSValidGeometry(size, scale)) return nil;
    TSThemeStore *store = TSStore();
    if ([store usesOriginalIconForIdentifier:identity]) return nil;
    TSIconRequest *request = TSRequest(store, identity, name, size, scale, TSArtworkHome, YES);
    TSIconEffects *effects = [store effectsForRequest:request];
    if (!effects.shadowURL || (!store.iconStyle.stylesUnthemedIcons && ![store iconMatchForRequest:request])) return nil;
    NSArray *key = @[@"shadow", store, effects.shadowURL, effects.maskURL ?: NSNull.null,
                     @(size.width), @(size.height), @(scale)];
    id cached = [TSArtCache() objectForKey:key];
    if (cached) return cached == NSNull.null ? nil : cached;
    TSIconLayout *layout = [effects layoutForPixelSize:CGSizeMake(round(size.width * scale), round(size.height * scale))];
    CGSize canvas = CGSizeMake(layout.canvasSize.width / scale, layout.canvasSize.height / scale);
    if (!layout.hasShadow || !TSValidGeometry(canvas, scale) || (canvas.width <= size.width && canvas.height <= size.height)) {
        [TSArtCache() setObject:NSNull.null forKey:key];
        return nil;
    }
    UIImage *shadow = TSReadArtwork(effects.shadowURL, scale);
    if (!shadow) return nil;
    CGAffineTransform toPoints = CGAffineTransformMakeScale(1.0 / scale, 1.0 / scale);
    UIImage *border = [TSRenderer(canvas, scale) imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [shadow drawInRect:CGRectApplyAffineTransform(layout.shadowRect, toPoints)];
        // The shadow layer sits above the icon's own pixels, so remove the part the icon covers.
        // Clear the icon's rounded shape, not its bounding square: a square cut-out left the
        // four corners without any shadow behind the rounded artwork.
        // Use the theme's own mask when it ships one, so classic rounded-rect or other custom
        // silhouettes line up exactly; fall back to the system-like 22.5% squircle otherwise.
        CGRect iconRect = CGRectApplyAffineTransform(layout.iconRect, toPoints);
        UIImage *maskArt = effects.maskURL ? TSReadArtwork(effects.maskURL, scale) : nil;
        if (maskArt) {
            [maskArt drawInRect:iconRect blendMode:kCGBlendModeDestinationOut alpha:1.0];
        } else {
            CGContextSetBlendMode(ctx.CGContext, kCGBlendModeClear);
            [[UIBezierPath bezierPathWithRoundedRect:iconRect
                                        cornerRadius:iconRect.size.width * 0.225] fill];
        }
    }];
    [TSArtCache() setObject:border forKey:key cost:CGImageGetBytesPerRow(border.CGImage) * CGImageGetHeight(border.CGImage)];
    return border;
}
