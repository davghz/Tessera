// Lock-screen camera / flashlight shortcut artwork (AN-21). SpringBoard's CoverSheet requests
// OrbCamera, OrbFlashlightOn and OrbFlashlightOff by name; the native control still owns state.
#import "TSTweak.h"
#import "TSLockShortcuts.h"

static IMP gQuickActionImageOriginal;
static BOOL gHooked;
static id gWindowObserver;
static __thread BOOL gInsideLockShortcut;
static NSCache<NSString *, id> *gShortcutCache;

static UIImage *TSLSThemed(UIImage *native, NSString *name) {
    if (!native || native.images || ![name isKindOfClass:NSString.class]) return native;

    // Accept the three names CoverSheet asks for, with or without a scale/idiom tail. Keeping the
    // contract exact avoids touching unrelated CoverSheet images that merely start with "Orb".
    NSString *stem = name.lastPathComponent.stringByDeletingPathExtension;
    NSRange at = [stem rangeOfString:@"@" options:NSBackwardsSearch];
    if (at.location != NSNotFound && at.location > 0) stem = [stem substringToIndex:at.location];
    for (NSString *idiom in @[ @"~iphone", @"~ipad" ])
        if ([stem hasSuffix:idiom]) stem = [stem substringToIndex:stem.length - idiom.length];
    if (![stem isEqualToString:@"OrbCamera"] &&
        ![stem isEqualToString:@"OrbFlashlightOn"] &&
        ![stem isEqualToString:@"OrbFlashlightOff"]) {
        return native;
    }

    NSString *key = [NSString stringWithFormat:@"%llu|%@", (unsigned long long)TSGeneration(), stem];
    id cached = [gShortcutCache objectForKey:key];
    UIImage *decoded = nil;
    if (cached) {
        if (cached == NSNull.null) return native;
        decoded = cached;
    } else {
        TSResourceRequest *request = [[TSResourceRequest alloc]
            initWithBundleIdentifier:@"com.apple.springboard"
                 bundleDirectoryName:@"SpringBoard.app"
                                name:stem
                               idiom:TSDeviceIdiomPhone
                               scale:UIScreen.mainScreen.scale
              allowsSharedUIKitNamespace:NO];
        TSResourceMatch *match = [TSStore() resourceMatchForRequest:request];
        if (match.URL) {
            CGImageRef cg = TSCreateImageAtURL(match.URL);
            if (cg) {
                decoded = [UIImage imageWithCGImage:cg
                                              scale:match.sourceScale > 0 ? match.sourceScale : 1
                                        orientation:UIImageOrientationUp];
                CGImageRelease(cg);
            }
        }
        [gShortcutCache setObject:decoded ?: NSNull.null forKey:key
                             cost:decoded.CGImage ? CGImageGetBytesPerRow(decoded.CGImage) * CGImageGetHeight(decoded.CGImage) : 0];
    }

    UIImage *image = decoded;
    if (decoded && (!CGSizeEqualToSize(decoded.size, native.size) || decoded.scale != native.scale)) {
        if (native.size.width <= 0 || native.size.height <= 0 || !(native.scale > 0) ||
            native.size.width * native.scale > 4096 || native.size.height * native.scale > 4096) {
            image = nil;
        } else {
            UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
            format.scale = native.scale;
            format.opaque = NO;
            image = [[[UIGraphicsImageRenderer alloc] initWithSize:native.size format:format]
                imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
                    [decoded drawInRect:(CGRect){CGPointZero, native.size}];
                }];
        }
    }
    if (image) image = [image imageWithRenderingMode:native.renderingMode];
#if TS_TRACE_CLIENTS
    if (image) TSLog(@"lock shortcut %@ -> themed %@", name, NSStringFromCGSize(image.size));
#endif
    return image ?: native;
}

static UIImage *TSLSImage(id self, SEL command, NSString *name) {
    if (gInsideLockShortcut || !TSEnabled())
        return ((UIImage *(*)(id, SEL, id))gQuickActionImageOriginal)(self, command, name);
    gInsideLockShortcut = YES;
    @try {
        UIImage *native = ((UIImage *(*)(id, SEL, id))gQuickActionImageOriginal)(self, command, name);
        return TSLSThemed(native, name);
    } @finally {
        gInsideLockShortcut = NO;
    }
}

static void TSLSRetryWhenReady(void) {
    if (gHooked || gWindowObserver) return;
    // CoverSheet is normally linked into SpringBoard, but a late image load must not lose the hook.
    gWindowObserver = [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            TSLockShortcutsInstall();
            if (gHooked && gWindowObserver) {
                [NSNotificationCenter.defaultCenter removeObserver:gWindowObserver];
                gWindowObserver = nil;
            }
        }];
}

void TSLockShortcutsInstall(void) {
    if (gHooked) return;
    if (!gShortcutCache) {
        gShortcutCache = [NSCache new];
        gShortcutCache.countLimit = 16;
        gShortcutCache.totalCostLimit = 4 * 1024 * 1024;
    }
    Class button = NSClassFromString(@"CSQuickActionsButton");
    if (button)
        gHooked = TSHookChecked(button, NSSelectorFromString(@"_imageWithName:"), "@24@0:8@16",
                                (IMP)TSLSImage, &gQuickActionImageOriginal);
#if TS_TRACE_CLIENTS
    TSLog(@"lock-screen shortcut hook installed=%d", gHooked);
#endif
    if (!gHooked) TSLSRetryWhenReady();
}

void TSLockShortcutsFlush(void) {
    [gShortcutCache removeAllObjects];
    TSLockShortcutsInstall();
}
