// Application identities and bundle-owned artwork are separate request namespaces.
#import "TSTweak.h"
#import "TSAppArtwork.h"
#import "TSClients.h"
#import "TSAppInterface.h"
#import "TSShareArtwork.h"
#import <math.h>

static __thread BOOL gInsideClient;
UIImage *TSWithNativeClientImages(UIImage *(^block)(void)) {
    BOOL previous = gInsideClient;
    gInsideClient = YES;
    @try { return block(); }
    @finally { gInsideClient = previous; }
}

static NSCache *gResources;
static BOOL gInterfaceOnly;
static NSCache *gPrepared;
static IMP gAppOriginal, gNamedOriginal, gKitOriginal, gFileOriginal, gAssetManagerOriginal;
static IMP gPrepareOriginal, gDrawOriginal;
static IMP gSettingsCacheOriginal, gScaledSettingsCacheOriginal, gSettingsImageOriginal;
static char gSettingsCacheKey;
static BOOL gPreferences, gNeedsTableRefresh, gShareHost, gSpotlight;
static NSHashTable *gSearchIcons;
static IMP gSearchImageOriginal, gSearchRawOriginal;
static id gWindowObserver;
static IMP gShareOriginal;

#if TS_TRACE_CLIENTS
static NSString *TSNamedTrace(NSString *name, UIImage *image) {
    NSString *kind = !image ? @"missing" : image.isSymbolImage ? @"symbol" : image.images ? @"animated" : @"raster";
    return [NSString stringWithFormat:@"%@ [%@ %.0fx%.0f]", name, kind, image.size.width, image.size.height];
}

static void TSTrace(NSString *kind, NSString *owner, NSString *name) {
    static NSMutableSet *seen;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ seen = [NSMutableSet set]; });
    NSString *key = [NSString stringWithFormat:@"%@ %@ %@", kind, owner ?: @"-", name];
    @synchronized (seen) {
        if (seen.count >= 1200 || [seen containsObject:key]) return;
        [seen addObject:key];
    }
    TSLog(@"client %@ %@", NSBundle.mainBundle.bundleIdentifier, key);
}
#else
#define TSTrace(kind, owner, name) ((void)0)
#endif

static BOOL TSPlainName(NSString *name) {
    if (![name isKindOfClass:NSString.class] || !name.length || name.absolutePath) return NO;
    for (NSString *part in name.pathComponents)
        if ([part isEqual:@"."] || [part isEqual:@".."] || [part isEqual:@"/"]) return NO;
    return YES;
}

static NSBundle *TSKitOwner(void);

static BOOL TSUIKitOwner(NSBundle *owner) {
    NSString *identity = owner.bundleIdentifier;
    return [identity isEqual:@"com.apple.UIKit"] || [identity isEqual:@"com.apple.UIKitCore"] ||
           [identity isEqual:@"com.apple.uikit.Artwork"] || [identity isEqual:@"com.apple.uikit.LegacyArtwork"] ||
           [owner.bundleURL isEqual:TSKitOwner().bundleURL];
}

// UIKit can request the same SpringBoard artwork directly, outside the icon and dock views.
static BOOL TSNativeArtworkRequested(NSString *owner, NSString *name) {
    if (gInterfaceOnly) return NO;
    BOOL springBoard = [owner isEqual:@"com.apple.springboard"];
    BOOL mobileIcons = [owner isEqual:@"com.apple.mobileicons.framework"];
    if (!springBoard && !mobileIcons) return NO;
    NSString *file = name.lastPathComponent;
    if (springBoard && !TSDockEnabled() &&
        ([file hasPrefix:@"SBDock"] || [file hasPrefix:@"ModernDockMask"] || [file hasPrefix:@"ModernDockOverlay"]))
        return YES;
    if (TSAppIconsEnabled()) return NO;
    if (springBoard && ([file hasPrefix:@"ClockIcon"] || [file hasPrefix:@"ModernClockIcon"])) return YES;
    return [file hasPrefix:@"AppIconMask"] || [file hasPrefix:@"AppIconOverlay"] ||
           [file hasPrefix:@"AppIconUnderlay"] || [file hasPrefix:@"AppIconShadow"] ||
           [file hasPrefix:@"NotificationAppIconMask"] || [file hasPrefix:@"SpotlightAppIconMask"] ||
           [file hasPrefix:@"TableIconMask"];
}

static UIImage *TSResourceBitmap(NSString *name, NSBundle *bundle, UITraitCollection *traits, BOOL shared) {
    if (!TSPlainName(name)) return nil;
    CGFloat scale = traits.displayScale;
    if (!(scale > 0)) scale = UIScreen.mainScreen.scale;
    UIUserInterfaceIdiom idiom = traits ? traits.userInterfaceIdiom : UIUserInterfaceIdiomUnspecified;
    if (idiom == UIUserInterfaceIdiomUnspecified) idiom = UIDevice.currentDevice.userInterfaceIdiom;
    NSString *owner = bundle.bundleIdentifier;
    if (TSNativeArtworkRequested(owner, name)) return nil;
    NSString *directory = bundle.bundleURL.lastPathComponent;
    NSArray *key = @[@(TSGeneration()), owner ?: @"", directory ?: @"", name, @(scale), @(idiom), @(shared)];
    id cached = [gResources objectForKey:key];
    if (cached) return cached == NSNull.null ? nil : cached;

    TSResourceRequest *request = [[TSResourceRequest alloc]
        initWithBundleIdentifier:owner bundleDirectoryName:directory name:name
        idiom:idiom == UIUserInterfaceIdiomPad ? TSDeviceIdiomPad : TSDeviceIdiomPhone
        scale:scale allowsSharedUIKitNamespace:shared];
    TSResourceMatch *match = gInterfaceOnly ? TSAppInterfaceMatch(request) : [TSStore() resourceMatchForRequest:request];
    NSURL *URL = match.URL;
    CGFloat sourceScale = match.sourceScale;
    CGImageRef cg = URL ? TSCreateImageAtURL(URL) : NULL;
    UIImage *image = nil;
    if (cg) {
        TSTrace(@"raster hit", owner, match.URL.lastPathComponent);
        image = [UIImage imageWithCGImage:cg scale:sourceScale > 0 ? sourceScale : 1 orientation:UIImageOrientationUp];
        CGImageRelease(cg);
    }
    [gResources setObject:image ?: NSNull.null forKey:key cost:image ? CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage) : 0];
    return image;
}

static BOOL TSOrdinaryRaster(UIImage *native) {
    return !native || (!native.isSymbolImage && !native.images && native.CGImage && native.imageOrientation == UIImageOrientationUp);
}

static UIImage *TSNamedArt(UIImage *native, NSString *name, NSBundle *owner, UITraitCollection *traits, BOOL shared) {
    if (native.isSymbolImage || native.images || native.imageOrientation != UIImageOrientationUp) return native;
    uint64_t generation = TSGeneration();
    UIImage *image = TSResourceBitmap(name, owner, traits, shared);
    if (!image || generation != TSGeneration()) return native;
    if (!native) return image;
    if (!native.CGImage) return native;

    // UIKit can stretch or flip the returned bitmap later. Preserve the original point geometry
    // so alignment and cap insets remain valid even with a differently sized replacement.
    if (!CGSizeEqualToSize(image.size, native.size) || image.scale != native.scale) {
        if (native.size.width <= 0 || native.size.height <= 0 ||
            native.size.width * native.scale > 4096 || native.size.height * native.scale > 4096) return native;
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
        format.scale = native.scale;
        format.opaque = NO;
        UIImage *source = image;
        image = [[[UIGraphicsImageRenderer alloc] initWithSize:native.size format:format] imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
            [source drawInRect:(CGRect){CGPointZero, native.size}];
        }];
    }
    if (!UIEdgeInsetsEqualToEdgeInsets(native.capInsets, UIEdgeInsetsZero) || native.resizingMode == UIImageResizingModeTile)
        image = [image resizableImageWithCapInsets:native.capInsets resizingMode:native.resizingMode];
    if (!UIEdgeInsetsEqualToEdgeInsets(native.alignmentRectInsets, UIEdgeInsetsZero))
        image = [image imageWithAlignmentRectInsets:native.alignmentRectInsets];
    if (native.flipsForRightToLeftLayoutDirection) image = image.imageFlippedForRightToLeftLayoutDirection;
    if (native.hasBaseline) image = [image imageWithBaselineOffsetFromBottom:native.baselineOffsetFromBottom];
    return generation == TSGeneration() ? [image imageWithRenderingMode:native.renderingMode] : native;
}

static UIImage *TSNamed(id cls, SEL cmd, NSString *name, NSBundle *bundle, UIImageConfiguration *configuration) {
    UIImage *(*original)(id, SEL, id, id, id) = (void *)gNamedOriginal;
    if (gInsideClient || !TSEnabled()) return original(cls, cmd, name, bundle, configuration);
    gInsideClient = YES;
    @try {
        UIImage *native = original(cls, cmd, name, bundle, configuration);
        NSBundle *owner = bundle ?: NSBundle.mainBundle;
        TSTrace(@"named", owner.bundleIdentifier, TSNamedTrace(name, native));
        if ([configuration isKindOfClass:UIImageSymbolConfiguration.class] && (!native || native.isSymbolImage)) return native;
        return TSNamedArt(native, name, owner, configuration.traitCollection, TSUIKitOwner(owner));
    } @finally { gInsideClient = NO; }
}

static NSBundle *TSKitOwner(void) {
    static NSBundle *owner;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSBundle *framework = [NSBundle bundleForClass:UIImage.class];
        NSURL *artwork = [framework URLForResource:@"Artwork" withExtension:@"bundle"];
        owner = (artwork ? [NSBundle bundleWithURL:artwork] : nil) ?: framework;
    });
    return owner;
}

// Some catalog consumers call the asset manager directly and never enter UIKit's named-image
// convenience methods. The manager owns the actual bundle, so its request is still scoped.
static UIImage *TSAssetManagerImage(id manager, SEL cmd, NSString *name, UIImageConfiguration *configuration) {
    UIImage *(*original)(id, SEL, id, id) = (void *)gAssetManagerOriginal;
    if (gInsideClient || !TSEnabled()) return original(manager, cmd, name, configuration);
    gInsideClient = YES;
    @try {
        UIImage *native = original(manager, cmd, name, configuration);
        NSBundle *owner = nil;
        if (TSMethodMatches(manager, @selector(bundle), "@16@0:8"))
            owner = ((id (*)(id, SEL))objc_msgSend)(manager, @selector(bundle));
        if (![owner isKindOfClass:NSBundle.class]) owner = NSBundle.mainBundle;
        TSTrace(@"asset manager", owner.bundleIdentifier, TSNamedTrace(name, native));
        if (configuration && ![configuration isKindOfClass:UIImageConfiguration.class]) return native;
        return TSNamedArt(native, name, owner, configuration.traitCollection, TSUIKitOwner(owner));
    } @finally { gInsideClient = NO; }
}

static UIImage *TSKit(id cls, SEL cmd, NSString *name, UITraitCollection *traits) {
    UIImage *(*original)(id, SEL, id, id) = (void *)gKitOriginal;
    if (gInsideClient || !TSEnabled()) return original(cls, cmd, name, traits);
    gInsideClient = YES;
    @try {
        UIImage *native = original(cls, cmd, name, traits);
        NSBundle *owner = TSKitOwner();
        TSTrace(@"kit", owner.bundleIdentifier, TSNamedTrace(name, native));
        if (traits && ![traits isKindOfClass:UITraitCollection.class]) return native;
        return TSNamedArt(native, name, owner, traits, YES);
    } @finally { gInsideClient = NO; }
}

// Preferences packs its own table glyphs into an image cache in Preferences.framework.
// Mark only caches returned by these two factories; arbitrary PKIconImageCache instances may
// have been initialized from an unrelated bundle's data.
static id TSMarkSettingsCache(id cache) {
    if (cache) objc_setAssociatedObject(cache, &gSettingsCacheKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return cache;
}

static id TSSettingsCache(id cls, SEL cmd) {
    return TSMarkSettingsCache(((id (*)(id, SEL))gSettingsCacheOriginal)(cls, cmd));
}

static id TSScaledSettingsCache(id cls, SEL cmd, double scale) {
    return TSMarkSettingsCache(((id (*)(id, SEL, double))gScaledSettingsCacheOriginal)(cls, cmd, scale));
}

static UIImage *TSSettingsImage(id cache, SEL cmd, NSString *name) {
    UIImage *native = ((UIImage *(*)(id, SEL, id))gSettingsImageOriginal)(cache, cmd, name);
    if (gInsideClient || !TSEnabled() || ![native isKindOfClass:UIImage.class] ||
        !objc_getAssociatedObject(cache, &gSettingsCacheKey)) return native;
    gInsideClient = YES;
    @try {
        Class cls = NSClassFromString(@"PKIconImageCache");
        NSBundle *owner = [NSBundle bundleForClass:cls];
        TSTrace(@"settings", owner.bundleIdentifier, name);
        UITraitCollection *traits = [UITraitCollection traitCollectionWithDisplayScale:native.scale];
        return TSNamedArt(native, name, owner, traits, NO);
    } @finally { gInsideClient = NO; }
}

// Limit direct-file adaptation to PNGs from installed app, system, or preference bundles.
// Checking the nearest actual bundle prevents two nested bundles' identically named files aliasing.
static NSBundle *TSFileOwner(NSString *path, NSString **name) {
    if (!path.absolutePath || [path.pathExtension caseInsensitiveCompare:@"png"] != NSOrderedSame) return nil;
    NSString *resolved = path.stringByResolvingSymlinksInPath;
    static NSArray *roots;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *list = [NSMutableArray array];
        for (NSString *root in @[@"/System/Library", @"/Applications", @"/var/containers/Bundle/Application",
                                 @"/var/jb/Library/PreferenceBundles", NSBundle.mainBundle.bundlePath]) {
            [list addObject:[root.stringByResolvingSymlinksInPath stringByAppendingString:@"/"]];
        }
        roots = [list copy];
    });
    BOOL allowed = NO;
    for (NSString *prefix in roots) if ([resolved hasPrefix:prefix]) { allowed = YES; break; }
    if (!allowed) return nil;
    NSString *dir = resolved.stringByDeletingLastPathComponent;
    while (dir.length > 1) {
        NSString *ext = dir.pathExtension.lowercaseString;
        if ([@[@"app", @"bundle", @"framework", @"appex"] containsObject:ext]) {
            NSBundle *owner = [NSBundle bundleWithPath:dir];
            if (!owner.bundleIdentifier.length) return nil;
            *name = [resolved substringFromIndex:dir.length + 1];
            return owner;
        }
        dir = dir.stringByDeletingLastPathComponent;
    }
    return nil;
}

// The original initializer consumes its receiver and produces a retained image.
typedef UIImage *(*TSFileInitIMP)(__attribute__((ns_consumed)) id, SEL, NSString *, BOOL) __attribute__((ns_returns_retained));
static UIImage *TSFile(__attribute__((ns_consumed)) id receiver, SEL cmd, NSString *path, BOOL cache) __attribute__((ns_returns_retained));
static UIImage *TSFile(__attribute__((ns_consumed)) id receiver, SEL cmd, NSString *path, BOOL cache) {
    TSFileInitIMP original = (TSFileInitIMP)gFileOriginal;
    if (gInsideClient || !TSEnabled()) return original(receiver, cmd, path, cache);
    gInsideClient = YES;
    @try {
        UIImage *native = original(receiver, cmd, path, cache);
        NSString *name = nil;
        NSBundle *owner = TSFileOwner(path, &name);
        if (!owner) return native;
        TSTrace(@"file", owner.bundleIdentifier, name);
        return TSNamedArt(native, name, owner, nil, TSUIKitOwner(owner));
    } @finally { gInsideClient = NO; }
}

// Role sizes verified in MobileIcons on 19G82. A non-square or unknown presentation may be a
// badge, generic action or differently shaped descriptor, so leave it to its owner.
static BOOL TSRole(CGSize size, TSArtworkRole *role) {
    if (size.width != size.height) return NO;
    if (size.width == 29) *role = TSArtworkTable;
    else if (size.width == 20) *role = TSArtworkNotification;
    else if (size.width == 40) *role = TSArtworkSpotlight;
    else if (size.width == 60) *role = TSArtworkHome;
    else return NO;
    return YES;
}

static UIImage *TSApplication(id cls, SEL cmd, NSString *identity, int format, CGFloat scale) {
    UIImage *(*original)(id, SEL, id, int, CGFloat) = (void *)gAppOriginal;
    if (gInsideClient || !TSAppIconsEnabled()) return original(cls, cmd, identity, format, scale);
    gInsideClient = YES;
    @try {
        UIImage *native = original(cls, cmd, identity, format, scale);
        TSTrace(@"application", identity, ([NSString stringWithFormat:@"format=%d %@", format, NSStringFromCGSize(native.size)]));
        TSArtworkRole role;
        if (!identity.length || !native.CGImage || !TSOrdinaryRaster(native) ||
            native.renderingMode == UIImageRenderingModeAlwaysTemplate || !TSRole(native.size, &role)) return native;
        // The format API supplies no raw bitmap. Never finish already-masked stock pixels.
        return TSAppArtwork(identity, nil, native.size, native.scale, role, NO, NO, 0, nil, nil) ?: native;
    } @finally { gInsideClient = NO; }
}

// The suggestion strip uses SearchUI's local SBHIconModel and image cache. This data
// source carries an installed app's identity even when the request never enters UIImage's
// bundle-ID convenience method.
typedef UIImage *(*TSSearchImageIMP)(id, SEL, id, TSIconImageInfo);
static UIImage *TSSearchImage(id app, SEL cmd, id icon, TSIconImageInfo info) {
    SEL rawSelector = NSSelectorFromString(@"icon:unmaskedImageWithInfo:");
    BOOL raw = cmd == rawSelector;
    TSSearchImageIMP original = (TSSearchImageIMP)(raw ? gSearchRawOriginal : gSearchImageOriginal);
    if (gInsideClient) return original(app, cmd, icon, info);
    return TSWithNativeClientImages(^UIImage *{
        UIImage *native = original(app, cmd, icon, info);
        SEL placeholder = NSSelectorFromString(@"isPlaceholder");
        if (!native.CGImage || !TSMethodMatches(app, placeholder, "B16@0:8") ||
            ((BOOL (*)(id, SEL))objc_msgSend)(app, placeholder) ||
            !TSMethodMatches(app, @selector(bundleIdentifier), "@16@0:8")) return native;
        NSString *identity = ((id (*)(id, SEL))objc_msgSend)(app, @selector(bundleIdentifier));
        if (![identity isKindOfClass:NSString.class] || !identity.length) return native;
        if (icon) @synchronized (gSearchIcons) { [gSearchIcons addObject:icon]; }
        if (!TSAppIconsEnabled()) return native;
        TSTrace(@"search model", identity, NSStringFromCGSize(info.size));
        return TSAppArtwork(identity, nil, info.size, info.scale, TSArtworkSpotlight, NO, raw,
            info.continuousCornerRadius, nil, ^UIImage *(BOOL unmasked) {
                if (raw || !unmasked) return native;
                return gSearchRawOriginal ? ((TSSearchImageIMP)gSearchRawOriginal)(app, rawSelector, icon, info) : nil;
            }) ?: native;
    });
}

static void TSInstallSearchApps(void) {
    Class app = NSClassFromString(@"SBHSimpleApplication");
    const char *encoding = "@56@0:8@16{SBIconImageInfo={CGSize=dd}dd}24";
    if (!gSearchImageOriginal)
        TSHookChecked(app, NSSelectorFromString(@"icon:imageWithInfo:"), encoding, (IMP)TSSearchImage, &gSearchImageOriginal);
    if (!gSearchRawOriginal)
        TSHookChecked(app, NSSelectorFromString(@"icon:unmaskedImageWithInfo:"), encoding, (IMP)TSSearchImage, &gSearchRawOriginal);
}

// StoreKitUIService hosts the Home "Share App" product activity. This selector specifically
// asks for an app identity image. Appearance-only actions, people and templated symbols bypass it.
static UIImage *TSShareAppImage(id cls, SEL cmd, NSString *identity) {
    UIImage *(^nativeImage)(void) = ^{
        return ((UIImage *(*)(id, SEL, id))gShareOriginal)(cls, cmd, identity);
    };
    if (gInsideClient || !TSAppIconsEnabled()) return nativeImage();
    return TSWithNativeClientImages(^UIImage *{
        UIImage *native = nativeImage();
        if (![identity isKindOfClass:NSString.class] || !identity.length || !native.CGImage ||
            !TSOrdinaryRaster(native) || native.renderingMode == UIImageRenderingModeAlwaysTemplate ||
            native.size.width != native.size.height) return native;
        uint64_t generation = TSGeneration();
        TSTrace(@"share", identity, NSStringFromCGSize(native.size));
        UIImage *published = TSShareImage(identity, native, TSCurrentShareSnapshot());
        if (published) return generation == TSGeneration() ? published : native;
        // Core's generic app mask is appropriate here. The descriptor belongs to a share
        // destination, and its actual size (independent of the 60pt Home default) is retained.
        return TSAppArtwork(identity, nil, native.size, native.scale, TSArtworkHome, NO, NO, 0, nil, nil) ?: native;
    });
}

static void TSInstallShareApps(void) {
    TSHookChecked(object_getClass(NSClassFromString(@"UIActivity")),
                  NSSelectorFromString(@"_activityImageForApplicationBundleIdentifier:"),
                  "@24@0:8@16", (IMP)TSShareAppImage, &gShareOriginal);
}

@protocol TSDescriptor <NSObject, NSCopying>
- (CGSize)size;
- (double)scale;
- (BOOL)shouldApplyMask;
- (BOOL)templateVariant;
- (BOOL)drawBadge;
- (BOOL)drawBorder;
- (BOOL)selectedVariant;
- (NSUInteger)shape;
- (NSUInteger)badgeOptions;
- (NSUInteger)backgroundStyle;
- (id)tintColor;
- (id)preferedResourceName;
- (void)setShouldApplyMask:(BOOL)value;
@end

@protocol TSFoundationImage <NSObject>
- (instancetype)initWithCGImage:(CGImageRef)image scale:(double)scale;
- (CGImageRef)cgImage;
- (BOOL)placeholder;
- (id)validationToken;
@end

static SEL TSPrepareSEL(void) { return NSSelectorFromString(@"prepareImageForDescriptor:"); }
static id TSNativePrepared(id icon, id descriptor) {
    return ((id (*)(id, SEL, id))gPrepareOriginal)(icon, TSPrepareSEL(), descriptor);
}

static BOOL TSVerifiedInstance(Class cls, SEL selector, const char *encoding) {
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    const char *actual = method ? method_getTypeEncoding(method) : NULL;
    return actual && !strcmp(actual, encoding);
}

static Class gIdentityClass, gDescriptorClass, gIFClass;
static NSMutableSet *gPending;
static dispatch_queue_t gPreparationQueue;

// Install only after validating the exact descriptor class. Reject symbol descriptors and
// custom decorations; copying the ordinary descriptor preserves the native size and scale.
static NSArray *TSDescriptorKey(id icon, id<TSDescriptor> descriptor, id<TSFoundationImage> native, TSArtworkRole *role) {
    if (object_getClass(icon) != gIdentityClass || object_getClass(descriptor) != gDescriptorClass ||
        !TSMethodMatches(icon, @selector(bundleIdentifier), "@16@0:8") ||
        !TSMethodMatches(native, @selector(placeholder), "B16@0:8") || native.placeholder ||
        !TSMethodMatches(native, @selector(validationToken), "@16@0:8")) return nil;
    CGSize size = descriptor.size;
    double scale = descriptor.scale;
    if (!TSRole(size, role) || !isfinite(scale) || scale <= 0 || scale > 4 ||
        descriptor.templateVariant || descriptor.drawBorder || descriptor.drawBadge || descriptor.selectedVariant ||
        descriptor.badgeOptions || descriptor.shape || descriptor.tintColor || descriptor.preferedResourceName ||
        descriptor.backgroundStyle) return nil;
    NSString *identity = ((id (*)(id, SEL))objc_msgSend)(icon, @selector(bundleIdentifier));
    if (![identity isKindOfClass:NSString.class] || !identity.length) return nil;
    return @[@(TSGeneration()), identity, @(size.width), @(scale), @(descriptor.shouldApplyMask), native.validationToken ?: NSNull.null];
}

static CGImageRef TSNativePixels(id<TSFoundationImage> image, CGSize size, CGFloat scale) {
    if (!TSMethodMatches(image, @selector(placeholder), "B16@0:8") ||
        !TSMethodMatches(image, @selector(cgImage), "^{CGImage=}16@0:8") || image.placeholder) return NULL;
    CGImageRef cg = image.cgImage;
    return cg && CGImageGetWidth(cg) == (size_t)llround(size.width * scale) &&
                 CGImageGetHeight(cg) == (size_t)llround(size.height * scale) ? cg : NULL;
}

static id TSCreatePrepared(id icon, id<TSDescriptor> descriptor, NSArray *key, TSArtworkRole role, id native) {
    CGFloat scale = descriptor.scale;
    CGSize size = descriptor.size;
    if (!TSNativePixels(native, size, scale)) return nil;
    NSString *identity = key[1];
    TSTrace(@"prepared", identity, NSStringFromCGSize(size));
    UIImage *result = TSAppArtwork(identity, nil, size, scale, role, NO, !descriptor.shouldApplyMask, 0, nil,
        ^UIImage *(BOOL unmasked) {
            id source = native;
            if (unmasked && descriptor.shouldApplyMask) {
                id<TSDescriptor> raw = [descriptor copyWithZone:NULL];
                if (raw == descriptor || object_getClass(raw) != gDescriptorClass) return nil;
                [raw setShouldApplyMask:NO];
                source = TSNativePrepared(icon, raw);
            }
            CGImageRef cg = TSNativePixels(source, size, scale);
            return cg ? [UIImage imageWithCGImage:cg scale:scale orientation:UIImageOrientationUp] : nil;
        });
    if (!result || !CGSizeEqualToSize(result.size, size)) return nil;
    id<TSFoundationImage> allocation = [gIFClass alloc];
    if (!TSMethodMatches(allocation, @selector(initWithCGImage:scale:), "@32@0:8^{CGImage=}16d24")) return nil;
    id prepared = [allocation initWithCGImage:result.CGImage scale:scale];
    return TSNativePixels(prepared, size, scale) ? prepared : nil;
}

static id TSPrepare(id icon, SEL cmd, id<TSDescriptor> descriptor) {
    if (gInsideClient || !TSAppIconsEnabled()) return TSNativePrepared(icon, descriptor);
    gInsideClient = YES;
    @try {
        id native = TSNativePrepared(icon, descriptor);
        TSArtworkRole role;
        NSArray *key = TSDescriptorKey(icon, descriptor, native, &role);
        if (!key || !TSNativePixels(native, descriptor.size, descriptor.scale)) return native;
        id result = [gPrepared objectForKey:key];
        if (!result) {
            result = TSCreatePrepared(icon, descriptor, key, role, native) ?: NSNull.null;
            [gPrepared setObject:result forKey:key];
        }
        return result == NSNull.null || [key[0] unsignedLongLongValue] != TSGeneration() ? native : result;
    } @finally { gInsideClient = NO; }
}

static id TSDraw(id icon, SEL cmd, id<TSDescriptor> descriptor) {
    id native = ((id (*)(id, SEL, id))gDrawOriginal)(icon, cmd, descriptor);
    if (gInsideClient || !TSAppIconsEnabled()) return native;
    TSArtworkRole role;
    NSArray *key = TSDescriptorKey(icon, descriptor, native, &role);
    // Read only the placeholder flag and validation token on this path. Accessing cgImage
    // here could decode the Apple cache entry on a drawing thread.
    if (!key) return native;
    id result = [gPrepared objectForKey:key];
    if (result) return result == NSNull.null || [key[0] unsignedLongLongValue] != TSGeneration() ? native : result;

    // No disk reads or synchronous preparation in the drawing method. A fresh presentation
    // can consume the ready IFImage; never put it in Apple's on-disk icon cache.
    @synchronized (gPending) {
        if (gPending.count >= 32 || [gPending containsObject:key]) return native;
        [gPending addObject:key];
    }
    id<TSDescriptor> copy = [descriptor copyWithZone:NULL];
    dispatch_async(gPreparationQueue, ^{
        @autoreleasepool {
            @try {
                if (object_getClass(copy) == gDescriptorClass && [key[0] unsignedLongLongValue] == TSGeneration())
                    TSPrepare(icon, TSPrepareSEL(), copy);
            } @finally { @synchronized (gPending) { [gPending removeObject:key]; } }
        }
    });
    return native;
}

static BOOL TSInstallIconServices(void) {
    gIdentityClass = NSClassFromString(@"ISBundleIdentifierIcon");
    gDescriptorClass = NSClassFromString(@"ISImageDescriptor");
    gIFClass = NSClassFromString(@"IFImage");
    if (!gIdentityClass || !gDescriptorClass || !gIFClass) return NO;
    for (NSString *name in @[@"shouldApplyMask", @"templateVariant", @"drawBadge", @"drawBorder", @"selectedVariant"])
        if (!TSVerifiedInstance(gDescriptorClass, NSSelectorFromString(name), "B16@0:8")) return NO;
    for (NSString *name in @[@"shape", @"badgeOptions", @"backgroundStyle"])
        if (!TSVerifiedInstance(gDescriptorClass, NSSelectorFromString(name), "Q16@0:8")) return NO;
    for (NSString *name in @[@"tintColor", @"preferedResourceName"])
        if (!TSVerifiedInstance(gDescriptorClass, NSSelectorFromString(name), "@16@0:8")) return NO;
    if (!TSVerifiedInstance(gDescriptorClass, @selector(size), "{CGSize=dd}16@0:8") ||
        !TSVerifiedInstance(gDescriptorClass, @selector(scale), "d16@0:8") ||
        !TSVerifiedInstance(gDescriptorClass, @selector(setShouldApplyMask:), "v20@0:8B16")) return NO;

    // Install on the specific bundle-ID receiver, including inherited implementations. No other
    // member of the ISIcon class cluster (document icons, file icons, providers) enters our code.
    SEL draw = NSSelectorFromString(@"imageForDescriptor:");
    if (!TSHookChecked(gIdentityClass, TSPrepareSEL(), "@24@0:8@16", (IMP)TSPrepare, &gPrepareOriginal)) return NO;
    TSHookChecked(gIdentityClass, draw, "@24@0:8@16", (IMP)TSDraw, &gDrawOriginal);
    return YES;
}

// Settings keeps completed images on specifiers. Ask the visible specifier owner to rebuild
// after Apply, preserving UIKit ownership of table cells and their normal configuration path.
static BOOL TSRefreshSettingsController(UIViewController *controller, Class list) {
    if (!controller.viewIfLoaded.window || controller.viewIfLoaded.hidden) return NO;
    if (controller.presentedViewController)
        return TSRefreshSettingsController(controller.presentedViewController, list);
    if ([controller isKindOfClass:UINavigationController.class])
        return TSRefreshSettingsController(((UINavigationController *)controller).visibleViewController, list);
    if ([controller isKindOfClass:UITabBarController.class])
        return TSRefreshSettingsController(((UITabBarController *)controller).selectedViewController, list);
    if ([controller isKindOfClass:list]) {
        SEL reload = NSSelectorFromString(@"reloadSpecifiers");
        if (!TSMethodMatches(controller, reload, "v16@0:8")) return NO;
        ((void (*)(id, SEL))objc_msgSend)(controller, reload);
        return YES;
    }
    for (UIViewController *child in controller.childViewControllers)
        if (TSRefreshSettingsController(child, list)) return YES;
    return NO;
}

static void TSRefreshSettings(void) {
    if (!gPreferences || !gNeedsTableRefresh) return;
    Class list = NSClassFromString(@"PSListController");
    if (!list) return;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (scene.activationState != UISceneActivationStateForegroundActive || ![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows)
            if (window.keyWindow && TSRefreshSettingsController(window.rootViewController, list)) {
                gNeedsTableRefresh = NO;
                return;
            }
    }
}

// Preferences links its cache class at launch. ShareSheet and IconServices can arrive later in
// a UI service. Retry at a real window presentation, then unregister once the hooks are live.
static void TSInstallHostHooks(void) {
    if (gPreferences) {
        Class cache = NSClassFromString(@"PKIconImageCache");
        if (!gSettingsCacheOriginal)
            TSHookChecked(object_getClass(cache), NSSelectorFromString(@"settingsIconCache"), "@16@0:8",
                          (IMP)TSSettingsCache, &gSettingsCacheOriginal);
        if (!gScaledSettingsCacheOriginal)
            TSHookChecked(object_getClass(cache), NSSelectorFromString(@"settingsIconCacheWithScale:"), "@24@0:8d16",
                          (IMP)TSScaledSettingsCache, &gScaledSettingsCacheOriginal);
        if (!gSettingsImageOriginal)
            TSHookChecked(cache, NSSelectorFromString(@"imageForKey:"), "@24@0:8@16",
                          (IMP)TSSettingsImage, &gSettingsImageOriginal);
    } else {
        if (gShareHost && !gShareOriginal) TSInstallShareApps();
        if (gSpotlight && (!gSearchImageOriginal || !gSearchRawOriginal)) TSInstallSearchApps();
        if (!gPrepareOriginal && TSInstallIconServices()) {
            for (NSNotificationName notification in @[UIApplicationSignificantTimeChangeNotification,
                    NSCurrentLocaleDidChangeNotification, NSCalendarDayChangedNotification, NSSystemTimeZoneDidChangeNotification])
                [NSNotificationCenter.defaultCenter addObserverForName:notification object:nil queue:nil
                            usingBlock:^(__unused NSNotification *note) { [gPrepared removeAllObjects]; }];
        }
    }
    BOOL ready = gPreferences ? gSettingsImageOriginal && gSettingsCacheOriginal && gScaledSettingsCacheOriginal :
                                 gPrepareOriginal && (!gShareHost || gShareOriginal) &&
                                 (!gSpotlight || (gSearchImageOriginal && gSearchRawOriginal));
    TSTrace(@"install", NSBundle.mainBundle.bundleIdentifier,
            ([NSString stringWithFormat:@"app=%d named=%d kit=%d file=%d settings=%d prepare=%d draw=%d share=%d search=%d",
              !!gAppOriginal, !!gNamedOriginal, !!gKitOriginal, !!gFileOriginal, !!gSettingsImageOriginal,
              !!gPrepareOriginal, !!gDrawOriginal, !!gShareOriginal, !!gSearchImageOriginal]));
    if (ready && gWindowObserver) {
        [NSNotificationCenter.defaultCenter removeObserver:gWindowObserver];
        gWindowObserver = nil;
    } else if (!ready && !gWindowObserver) {
        gWindowObserver = [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification
                object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) { TSInstallHostHooks(); }];
    }
}

void TSFlushNamedClients(void) {
    [gResources removeAllObjects];
}

void TSInstallNamedClients(BOOL interfaceOnly) {
    gInterfaceOnly = interfaceOnly;
    gResources = [NSCache new];
    gResources.countLimit = interfaceOnly ? 256 : 600;
    gResources.totalCostLimit = (interfaceOnly ? 4 : 12) * 1024 * 1024;
    Class meta = object_getClass(UIImage.class);
    TSHookChecked(meta, @selector(imageNamed:inBundle:withConfiguration:), "@40@0:8@16@24@32", (IMP)TSNamed, &gNamedOriginal);
    TSHookChecked(meta, NSSelectorFromString(@"_kitImageNamed:withTrait:"), "@32@0:8@16@24", (IMP)TSKit, &gKitOriginal);
    TSHookChecked(UIImage.class, NSSelectorFromString(@"initWithContentsOfFile:cache:"), "@28@0:8@16B24", (IMP)TSFile, &gFileOriginal);
    TSHookChecked(NSClassFromString(@"_UIAssetManager"), NSSelectorFromString(@"imageNamed:configuration:"),
                  "@32@0:8@16@24", (IMP)TSAssetManagerImage, &gAssetManagerOriginal);
}

void TSClientsInstall(void) {
    TSInstallNamedClients(NO);
    gPrepared = [NSCache new];
    gPrepared.countLimit = 150;
    gPending = [NSMutableSet set];
    gPreparationQueue = dispatch_queue_create("com.davgz.tessera.icon-preparation", DISPATCH_QUEUE_SERIAL);
    Class meta = object_getClass(UIImage.class);
    TSHookChecked(meta, NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:"), "@36@0:8@16i24d28", (IMP)TSApplication, &gAppOriginal);
    gPreferences = [NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.Preferences"];
    gSpotlight = [NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.Spotlight"];
    if (gSpotlight) gSearchIcons = [NSHashTable weakObjectsHashTable];
    gShareHost = [NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.ios.StoreKitUIService"];
    if (gPreferences)
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) { TSRefreshSettings(); }];
    TSInstallHostHooks();
}

void TSClientsFlush(void) {
    TSAppArtworkFlush();
    [gResources removeAllObjects];
    [gPrepared removeAllObjects];
    if (gSpotlight) {
        NSArray *icons;
        @synchronized (gSearchIcons) { icons = gSearchIcons.allObjects; }
        SEL reload = NSSelectorFromString(@"reloadIconImage");
        for (id icon in icons)
            if (TSMethodMatches(icon, reload, "v16@0:8")) ((void (*)(id, SEL))objc_msgSend)(icon, reload);
    }
    if (gPreferences) {
        gNeedsTableRefresh = YES;
        TSRefreshSettings();
    }
}
