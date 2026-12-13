// Control Center module glyphs: map a live module's glyph image onto the classic theme names.
// SB-06 and AN-15. UIKit is used only here; the name mapping lives in core/TSControlCenterNames.m.
#import "TSTweak.h"
#import "TSControlCenter.h"
#import "../core/TSControlCenterNames.h"

static BOOL gInstalled;
static BOOL gButtonHooked;
static BOOL gButtonGlyphHooked;
static BOOL gButtonSelectedHooked;
static BOOL gRoundHooked;
static BOOL gLabeledHooked;
static id gWindowObserver;
static __thread BOOL gInsideControlCenter;
static NSCache<NSString *, id> *gGlyphCache;

static BOOL TSCCHasImage(UIImage *image) {
    return image && !image.images;
}

static UIViewController *TSCCViewController(id view) {
    if (![view isKindOfClass:UIView.class]) return nil;
    for (UIResponder *responder = ((UIView *)view).nextResponder; responder;
         responder = responder.nextResponder) {
        if ([responder isKindOfClass:UIViewController.class]) return (UIViewController *)responder;
    }
    return nil;
}

// A module's classes live in its plugin bundle. The nearest view controller can be a shared
// ControlCenterUIKit container, so walk its parent chain for a module-owned bundle.
static NSBundle *TSCCModuleBundle(UIViewController *controller) {
    NSBundle *fallback = controller ? [NSBundle bundleForClass:[controller class]] : nil;
    for (UIViewController *cursor = controller; cursor; cursor = cursor.parentViewController) {
        NSBundle *bundle = [NSBundle bundleForClass:[cursor class]];
        NSString *identifier = bundle.bundleIdentifier;
        if ([identifier hasPrefix:@"com.apple.control-center."] ||
            [identifier hasPrefix:@"com.apple.mediaremote.controlcenter."] ||
            [identifier hasPrefix:@"com.apple.donotdisturb."] ||
            [identifier hasPrefix:@"com.apple.ControlCenter."]) {
            return bundle;
        }
    }
    return fallback;
}

// CCUIButtonModuleView's glyphState is the CAPackage state, not the image that is currently
// shown. Use the setter (normal versus selected) there. CCUIRoundButton/CCUILabeledRoundButton
// have no selected-image setter, so their state string is the only signal.
static BOOL TSCCStateFromGlyphState(id receiver) {
    SEL selector = NSSelectorFromString(@"glyphState");
    if (!TSMethodMatches(receiver, selector, "@16@0:8")) return NO;
    id state = ((id (*)(id, SEL))objc_msgSend)(receiver, selector);
    if (![state isKindOfClass:NSString.class]) return NO;
    NSString *value = [(NSString *)state lowercaseString];
    // Exact matches only: "disconnected" must not count as "connected".
    return [value isEqualToString:@"on"] || [value isEqualToString:@"selected"] ||
           [value isEqualToString:@"active"] || [value isEqualToString:@"enabled"] ||
           [value isEqualToString:@"connected"] || [value isEqualToString:@"highlighted"];
}

static TSControlCenterGlyphKind TSCCKindForReceiver(id receiver, NSString **moduleIdentifier) {
    UIViewController *controller = TSCCViewController(receiver);
    NSString *module = TSCCModuleBundle(controller).bundleIdentifier;
    if (moduleIdentifier) *moduleIdentifier = module;

    // The nearest controller may be a shared menu container around the module controller. Walk
    // the parent chain and use the first controller whose class or bundle names a module.
    for (UIViewController *cursor = controller; cursor; cursor = cursor.parentViewController) {
        TSControlCenterGlyphKind kind =
            TSControlCenterGlyphKindForModule(NSStringFromClass([cursor class]));
        if (kind != TSControlCenterGlyphKindUnknown) {
            if (moduleIdentifier) *moduleIdentifier = TSCCModuleBundle(cursor).bundleIdentifier ?: module;
            return kind;
        }
    }
    TSControlCenterGlyphKind kind = TSControlCenterGlyphKindForModule(module);
    return kind;
}

static UIImage *TSCCScaledImage(UIImage *image, UIImage *native) {
    if (!image || !native) return nil;
    if (native.size.width <= 0 || native.size.height <= 0 || !(native.scale > 0)) return nil;
    if (CGSizeEqualToSize(image.size, native.size) && image.scale == native.scale) return image;
    if (native.size.width * native.scale > 4096 || native.size.height * native.scale > 4096) return nil;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = native.scale;
    format.opaque = NO;
    UIImage *source = image;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:native.size format:format]
        imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
            [source drawInRect:(CGRect){CGPointZero, native.size}];
        }];
}

// One file lookup and decode per candidate and theme generation. Control Center can ask for the
// same glyph repeatedly while a module is laid out; keeping the result avoids repeating disk I/O
// and matches the cache the named-image adapter already uses. A miss is cached as NSNull so a
// pack without the art stays cheap and native.
static UIImage *TSCCImageForCandidate(TSControlCenterGlyphCandidate *candidate) {
    if (!gGlyphCache) gGlyphCache = [NSCache new];
    NSString *key = [NSString stringWithFormat:@"%llu|%@|%@", (unsigned long long)TSGeneration(),
                                               candidate.bundleIdentifier, candidate.name];
    id cached = [gGlyphCache objectForKey:key];
    if (cached) return cached == NSNull.null ? nil : cached;

    TSResourceRequest *request = [[TSResourceRequest alloc]
        initWithBundleIdentifier:candidate.bundleIdentifier
             bundleDirectoryName:nil
                            name:candidate.name
                           idiom:TSDeviceIdiomPhone
                           scale:UIScreen.mainScreen.scale
          allowsSharedUIKitNamespace:NO];
    TSResourceMatch *match = [TSStore() resourceMatchForRequest:request];
    UIImage *image = nil;
    if (match.URL) {
        CGImageRef cg = TSCreateImageAtURL(match.URL);
        if (cg) {
            image = [UIImage imageWithCGImage:cg
                                       scale:match.sourceScale > 0 ? match.sourceScale : 1
                                 orientation:UIImageOrientationUp];
            CGImageRelease(cg);
        }
    }
    [gGlyphCache setObject:image ?: NSNull.null forKey:key
                       cost:image.CGImage ? CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage) : 0];
    return image;
}

static void TSCCApply(id receiver, SEL command, UIImage *image, BOOL selected,
                      BOOL readGlyphState, IMP original) {
    void (^callOriginal)(UIImage *) = ^(UIImage *value) {
        ((void (*)(id, SEL, id))original)(receiver, command, value);
    };
    if (gInsideControlCenter || !TSEnabled() || !TSCCHasImage(image)) {
        callOriginal(image);
        return;
    }

    NSString *module = nil;
    TSControlCenterGlyphKind kind = TSCCKindForReceiver(receiver, &module);
    BOOL state = selected || (readGlyphState && TSCCStateFromGlyphState(receiver));
#if TS_TRACE_CLIENTS
    UIViewController *controller = TSCCViewController(receiver);
    TSLog(@"cc glyph %@ owner=%@ bundle=%@ kind=%ld state=%d image=%@ %@",
          NSStringFromClass([receiver class]), controller ? NSStringFromClass([controller class]) : @"-",
          module ?: @"-", (long)kind, state,
          image.isSymbolImage ? @"symbol" : @"raster", NSStringFromCGSize(image.size));
#endif
    if (kind == TSControlCenterGlyphKindUnknown || module.length == 0) {
        callOriginal(image);
        return;
    }

    NSArray<TSControlCenterGlyphCandidate *> *candidates =
        TSControlCenterGlyphCandidates(kind, state ? TSControlCenterGlyphStateOn : TSControlCenterGlyphStateOff,
                                       module, nil);
    UIImage *themed = nil;
    for (TSControlCenterGlyphCandidate *candidate in candidates) {
        UIImage *decoded = TSCCImageForCandidate(candidate);
        themed = TSCCScaledImage(decoded, image);
        if (themed) {
            themed = [themed imageWithRenderingMode:image.renderingMode];
            break;
        }
    }
    gInsideControlCenter = YES;
    @try {
        callOriginal(themed ?: image);
    } @finally {
        gInsideControlCenter = NO;
    }
}

static IMP gButtonGlyphOriginal;
static IMP gButtonSelectedGlyphOriginal;
static IMP gRoundGlyphOriginal;
static IMP gLabeledGlyphOriginal;

static void TSCCButtonGlyph(id self, SEL command, UIImage *image) {
    TSCCApply(self, command, image, NO, NO, gButtonGlyphOriginal);
}
static void TSCCButtonSelectedGlyph(id self, SEL command, UIImage *image) {
    TSCCApply(self, command, image, YES, NO, gButtonSelectedGlyphOriginal);
}
static void TSCCRoundGlyph(id self, SEL command, UIImage *image) {
    TSCCApply(self, command, image, NO, YES, gRoundGlyphOriginal);
}
static void TSCCLabeledGlyph(id self, SEL command, UIImage *image) {
    TSCCApply(self, command, image, NO, YES, gLabeledGlyphOriginal);
}

static void TSCCRetryWhenReady(void) {
    if (gInstalled || gWindowObserver) return;
    gWindowObserver = [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            TSControlCenterInstall();
            if (gInstalled && gWindowObserver) {
                [NSNotificationCenter.defaultCenter removeObserver:gWindowObserver];
                gWindowObserver = nil;
            }
        }];
}

void TSControlCenterInstall(void) {
    if (gInstalled) return;
    if (!gGlyphCache) {
        gGlyphCache = [NSCache new];
        gGlyphCache.countLimit = 64;
        gGlyphCache.totalCostLimit = 8 * 1024 * 1024;
    }

    if (!gButtonHooked) {
        Class button = NSClassFromString(@"CCUIButtonModuleView");
        if (button) {
            if (!gButtonGlyphHooked)
                gButtonGlyphHooked =
                    TSHookChecked(button, NSSelectorFromString(@"setGlyphImage:"), "v24@0:8@16",
                                  (IMP)TSCCButtonGlyph, &gButtonGlyphOriginal);
            if (!gButtonSelectedHooked)
                gButtonSelectedHooked =
                    TSHookChecked(button, NSSelectorFromString(@"setSelectedGlyphImage:"), "v24@0:8@16",
                                  (IMP)TSCCButtonSelectedGlyph, &gButtonSelectedGlyphOriginal);
            gButtonHooked = gButtonGlyphHooked && gButtonSelectedHooked;
        }
    }
    if (!gRoundHooked) {
        Class round = NSClassFromString(@"CCUIRoundButton");
        if (round)
            gRoundHooked = TSHookChecked(round, NSSelectorFromString(@"setGlyphImage:"), "v24@0:8@16",
                                         (IMP)TSCCRoundGlyph, &gRoundGlyphOriginal);
    }
    if (!gLabeledHooked) {
        Class labeled = NSClassFromString(@"CCUILabeledRoundButton");
        if (labeled)
            gLabeledHooked = TSHookChecked(labeled, NSSelectorFromString(@"setGlyphImage:"), "v24@0:8@16",
                                           (IMP)TSCCLabeledGlyph, &gLabeledGlyphOriginal);
    }

    gInstalled = gButtonHooked && gRoundHooked && gLabeledHooked;
#if TS_TRACE_CLIENTS
    TSLog(@"Control Center module hooks installed=%d (button=%d round=%d labeled=%d)",
          gInstalled, gButtonHooked, gRoundHooked, gLabeledHooked);
#endif
    if (!gInstalled) TSCCRetryWhenReady();
}

void TSControlCenterFlush(void) {
    [gGlyphCache removeAllObjects];
    // A selection change can arrive before a late-loaded CCUI class exists.
    TSControlCenterInstall();
}
