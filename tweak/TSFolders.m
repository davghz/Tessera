// iOS 15.6.1 Home folder surfaces. See docs/RECON.md for the runtime contracts.
#import "TSTweak.h"
#import "TSFolders.h"
#import <QuartzCore/QuartzCore.h>

static NSHashTable<UIView *> *tiles, *sheets;
static void (*showDrop)(UIView *, SEL, BOOL, id);
static NSCache<NSURL *, id> *images;
static Class tileClass, clipClass;
static Ivar gridIvar, solidIvar, blurIvar, tintIvar;
static char plateKey, maskKey, gridKey, backRadiusKey, dropKey;
static void (*tileLayout)(UIView *, SEL), (*sheetLayout)(UIView *, SEL);
static void (*crossfade)(UIView *, SEL, CGFloat), (*backgroundAlpha)(UIView *, SEL, CGFloat);
static void (*backgroundScale)(UIView *, SEL, CGFloat);
static void (*folderName)(id, SEL, id);
static void (*replaceBack)(UIView *, SEL, UIView *), (*reuseTile)(UIView *, SEL);

static id TSFolderRead(id receiver, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (!TSMethodMatches(receiver, selector, "@16@0:8")) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(receiver, selector);
}

static Ivar TSViewIvar(Class cls, const char *name, const char *encoding) {
    Ivar ivar = cls ? class_getInstanceVariable(cls, name) : NULL;
    return ivar && !strcmp(ivar_getTypeEncoding(ivar), encoding) ? ivar : NULL;
}

static UIView *TSViewAt(UIView *owner, Ivar ivar) {
    id view = ivar ? object_getIvar(owner, ivar) : nil;
    return [view isKindOfClass:UIView.class] ? view : nil;
}

static TSFolderOptions *TSOptionsForFolder(UIView *view, NSString *name) {
    if (!TSEnabled()) return nil;
    TSDeviceIdiom idiom = view.traitCollection.userInterfaceIdiom == UIUserInterfaceIdiomPad
                        ? TSDeviceIdiomPad : TSDeviceIdiomPhone;
    return [TSStore() folderOptionsForName:name idiom:idiom scale:(view.window.screen ?: UIScreen.mainScreen).scale];
}

static UIImage *TSFolderImage(NSURL *url) {
    if (!url) return nil;
    id result = [images objectForKey:url];
    if (!result) {
        CGImageRef pixels = TSCreateImageAtURL(url);
        result = pixels ? [UIImage imageWithCGImage:pixels] : NSNull.null;
        NSUInteger cost = pixels ? CGImageGetBytesPerRow(pixels) * CGImageGetHeight(pixels) : 0;
        if (pixels) CGImageRelease(pixels);
        [images setObject:result forKey:url cost:cost];
    }
    return result == NSNull.null ? nil : result;
}

// Leave native hidden/alpha, transforms, and GlassFour's material filters alive during a fade.
// The empty mask suppresses only the backing pixels, including the rim under a transparent PNG.
static void TSSetMaterialCovered(UIView *view, BOOL covered) {
    if (!view) return;
    NSArray *state = objc_getAssociatedObject(view, &maskKey);
    if (covered) {
        if (state && view.layer.mask == state.lastObject) return;
        CALayer *empty = [CALayer layer];
        state = @[view.layer.mask ?: NSNull.null, empty];
        view.layer.mask = empty;
    } else {
        if (!state) return;
        if (view.layer.mask == state.lastObject)
            view.layer.mask = state.firstObject == NSNull.null ? nil : state.firstObject;
        state = nil;
    }
    objc_setAssociatedObject(view, &maskKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@interface TSFolderPlate : UIImageView
@property(nonatomic, weak) UIView *back;
@property(nonatomic, weak) UIView *secondBack;
@property(nonatomic, strong) NSNumber *maskRadius; // nil keeps the native corner radius
@end
@implementation TSFolderPlate
@end

// FolderIconMaskRadius shapes the native material as well as a custom face. The original is
// captured once per backing view so disabling the theme restores SpringBoard's own radius.
static void TSSetBackRadius(UIView *view, NSNumber *radius) {
    if (!view) return;
    NSNumber *native = objc_getAssociatedObject(view, &backRadiusKey);
    if (radius) {
        if (!native) {
            native = @(view.layer.cornerRadius);
            objc_setAssociatedObject(view, &backRadiusKey, native, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        view.layer.cornerRadius = radius.doubleValue;
    } else if (native) {
        view.layer.cornerRadius = native.doubleValue;
        objc_setAssociatedObject(view, &backRadiusKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static TSFolderPlate *TSSetPlate(UIView *owner, UIImage *image, UIView *back, UIView *second) {
    TSFolderPlate *plate = objc_getAssociatedObject(owner, &plateKey);
    if (plate.back != back || !image) {
        TSSetMaterialCovered(plate.back, NO);
        TSSetBackRadius(plate.back, nil);
    }
    if (plate.secondBack != second || !image) {
        TSSetMaterialCovered(plate.secondBack, NO);
        TSSetBackRadius(plate.secondBack, nil);
    }
    if (!image) {
        if (plate) {
            [plate removeFromSuperview];
            objc_setAssociatedObject(owner, &plateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return nil;
    }
    if (!plate) {
        plate = [TSFolderPlate new];
        plate.userInteractionEnabled = NO;
        plate.isAccessibilityElement = NO;
        objc_setAssociatedObject(owner, &plateKey, plate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    plate.back = back;
    plate.secondBack = second;
    TSSetMaterialCovered(back, YES);
    TSSetMaterialCovered(second, YES);
    if (plate.image != image) plate.image = image;
    return plate;
}

static void TSPlaceTile(UIView *tile) {
    TSFolderPlate *plate = objc_getAssociatedObject(tile, &plateKey);
    if (!plate) return;
    UIView *back = plate.back;
    if (!back || back.hidden) back = plate.secondBack ?: back;
    if (back.superview == tile) {
        NSArray *siblings = tile.subviews;
        if ([siblings indexOfObject:plate] != [siblings indexOfObject:back] + 1)
            [tile insertSubview:plate aboveSubview:back];
    }
    plate.bounds = back ? back.bounds : tile.bounds;
    plate.center = back ? back.center : CGPointMake(CGRectGetMidX(tile.bounds), CGRectGetMidY(tile.bounds));
    plate.transform = back ? back.transform : CGAffineTransformIdentity;
    plate.alpha = back ? back.alpha : 1;
    plate.hidden = back && back.hidden;
    CGFloat radius = plate.maskRadius ? plate.maskRadius.doubleValue : (back ? back.layer.cornerRadius : 0);
    plate.layer.cornerRadius = radius;
    plate.layer.cornerCurve = back.layer.cornerCurve ?: kCACornerCurveContinuous;
    plate.clipsToBounds = radius > 0;
}

// SpringBoard owns the drag glow view and its lifecycle. Marking the folder's own image view is
// enough: its layout pass swaps the closed face for the drop artwork, so no private view is
// replaced and an app target keeps its native glow.
static void TSShowDrop(UIView *owner, SEL cmd, BOOL show, id animator) {
    showDrop(owner, cmd, show, animator);
    UIView *tile = TSFolderRead(owner, @"_folderIconImageView");
    if (![tile isMemberOfClass:tileClass]) return;
    id receiving = (show && TSEnabled()) ? @YES : nil;
    objc_setAssociatedObject(tile, &dropKey, receiving, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [tile setNeedsLayout];
}

static void TSUpdateTile(UIView *view) {
    // Library's additional-items indicator subclasses this class and draws a different grid.
    if (![view isMemberOfClass:tileClass]) return;
    [tiles addObject:view];
    id model = TSFolderRead(TSFolderRead(view, @"_folderIcon"), @"folder");
    id title = TSFolderRead(model, @"displayName");
    TSFolderOptions *options = model ? TSOptionsForFolder(view, [title isKindOfClass:NSString.class] ? title : nil) : nil;
    UIView *grid = TSViewAt(view, gridIvar);
    if (grid && (options.gridAlpha || objc_getAssociatedObject(grid, &gridKey))) {
        NSNumber *native = objc_getAssociatedObject(grid, &gridKey) ?: @(grid.alpha);
        grid.alpha = native.doubleValue * (options.gridAlpha ? options.gridAlpha.doubleValue : 1);
        objc_setAssociatedObject(grid, &gridKey, options.gridAlpha ? native : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    UIView *back = TSFolderRead(view, @"backgroundView");
    if (![back isKindOfClass:UIView.class] || back.superview != view) back = nil;
    UIView *solid = TSViewAt(view, solidIvar);
    BOOL receiving = [objc_getAssociatedObject(view, &dropKey) boolValue];
    UIImage *dropArt = receiving ? TSFolderImage(options.dropURL) : nil;
    UIImage *image = grid.superview == view ? (dropArt ?: TSFolderImage(options.closedURL)) : nil;
    TSFolderPlate *plate = TSSetPlate(view, image, back, solid);
    // Apply after TSSetPlate, which may restore the previous backing view's native radius.
    TSSetBackRadius(back, options.maskRadius);
    TSSetBackRadius(solid, options.maskRadius);
    if (plate) {
        plate.maskRadius = options.maskRadius;
        if (plate.superview != view || [view.subviews indexOfObject:plate] > [view.subviews indexOfObject:grid])
            [view insertSubview:plate belowSubview:grid];
        TSPlaceTile(view);
    }
}

static void TSReplaceBackground(UIView *view, SEL cmd, UIView *next) {
    // A pooled material can leave the folder hierarchy before the next layout.
    TSSetPlate(view, nil, nil, nil);
    replaceBack(view, cmd, next);
    [view setNeedsLayout];
}

static void TSReuseTile(UIView *view, SEL cmd) {
    objc_setAssociatedObject(view, &dropKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    TSSetPlate(view, nil, nil, nil);
    // A themed radius may have been applied without any closed artwork, in which case
    // TSSetPlate had no backing views to remember. Restore the current pair explicitly.
    TSSetBackRadius(TSFolderRead(view, @"backgroundView"), nil);
    TSSetBackRadius(TSViewAt(view, solidIvar), nil);
    UIView *grid = TSViewAt(view, gridIvar);
    NSNumber *native = objc_getAssociatedObject(grid, &gridKey);
    if (native) {
        grid.alpha = native.doubleValue;
        objc_setAssociatedObject(grid, &gridKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    reuseTile(view, cmd);
}

static void TSLayoutTile(UIView *view, SEL cmd) {
    tileLayout(view, cmd);
    TSUpdateTile(view);
}

static void TSLayoutSheet(UIView *view, SEL cmd) {
    sheetLayout(view, cmd);
    [sheets addObject:view];
    BOOL hasMaterial = blurIvar && tintIvar;
    UIImage *image = hasMaterial && [view.superview isKindOfClass:clipClass]
                   ? TSFolderImage(TSOptionsForFolder(view, nil).openURL) : nil;
    UIView *blur = TSViewAt(view, blurIvar), *tint = TSViewAt(view, tintIvar);
    TSFolderPlate *plate = TSSetPlate(view, image, blur, tint);
    if (plate) {
        if (plate.superview != view) [view addSubview:plate];
        plate.frame = view.bounds;
        plate.layer.cornerRadius = MAX(blur.layer.cornerRadius, tint.layer.cornerRadius);
        plate.layer.cornerCurve = kCACornerCurveContinuous;
        plate.clipsToBounds = YES;
    }
}

static void TSCrossfade(UIView *view, SEL cmd, CGFloat fraction) {
    crossfade(view, cmd, fraction);
    TSPlaceTile(view);
}

static void TSBackgroundAlpha(UIView *view, SEL cmd, CGFloat alpha) {
    backgroundAlpha(view, cmd, alpha);
    TSPlaceTile(view);
}

static void TSBackgroundScale(UIView *view, SEL cmd, CGFloat scale) {
    backgroundScale(view, cmd, scale);
    TSPlaceTile(view);
}

static void TSFolderRenamed(id model, SEL cmd, id name) {
    folderName(model, cmd, name);
    dispatch_async(dispatch_get_main_queue(), ^{
        for (UIView *tile in tiles.allObjects)
            if (TSFolderRead(TSFolderRead(tile, @"_folderIcon"), @"folder") == model) [tile setNeedsLayout];
    });
}

void TSFoldersInstall(void) {
    tiles = [NSHashTable weakObjectsHashTable];
    sheets = [NSHashTable weakObjectsHashTable];
    images = [NSCache new];
    images.countLimit = 64;
    images.totalCostLimit = 32 * 1024 * 1024;
    tileClass = NSClassFromString(@"SBFolderIconImageView");
    Class sheet = NSClassFromString(@"SBFolderBackgroundView");
    clipClass = NSClassFromString(@"SBFloatyFolderBackgroundClipView");
    gridIvar = TSViewIvar(tileClass, "_pageGridContainer", "@\"UIView\"");
    solidIvar = TSViewIvar(tileClass, "_solidColorBackgroundView", "@\"UIView\"");
    blurIvar = TSViewIvar(sheet, "_blurView", "@\"MTMaterialView\"");
    tintIvar = TSViewIvar(sheet, "_tintView", "@\"UIView\"");
    Class icon = NSClassFromString(@"SBIconView");
    TSHookChecked(icon, NSSelectorFromString(@"setShowsDropGlow:animator:"), "v28@0:8B16@20", (IMP)TSShowDrop, (IMP *)&showDrop);
    TSHookChecked(tileClass, @selector(layoutSubviews), "v16@0:8", (IMP)TSLayoutTile, (IMP *)&tileLayout);
    TSHookChecked(tileClass, NSSelectorFromString(@"setBackgroundView:"), "v24@0:8@16", (IMP)TSReplaceBackground, (IMP *)&replaceBack);
    TSHookChecked(tileClass, NSSelectorFromString(@"prepareForReuse"), "v16@0:8", (IMP)TSReuseTile, (IMP *)&reuseTile);
    TSHookChecked(sheet, @selector(layoutSubviews), "v16@0:8", (IMP)TSLayoutSheet, (IMP *)&sheetLayout);
    TSHookChecked(tileClass, NSSelectorFromString(@"setFloatyFolderCrossfadeFraction:"), "v24@0:8d16", (IMP)TSCrossfade, (IMP *)&crossfade);
    TSHookChecked(tileClass, NSSelectorFromString(@"setBackgroundAndIconGridImageAlpha:"), "v24@0:8d16", (IMP)TSBackgroundAlpha, (IMP *)&backgroundAlpha);
    TSHookChecked(tileClass, NSSelectorFromString(@"setBackgroundScale:"), "v24@0:8d16", (IMP)TSBackgroundScale, (IMP *)&backgroundScale);
    TSHookChecked(NSClassFromString(@"SBFolder"), NSSelectorFromString(@"setDisplayName:"), "v24@0:8@16", (IMP)TSFolderRenamed, (IMP *)&folderName);
}

void TSFoldersRefresh(void) {
    [images removeAllObjects];
    for (UIView *tile in tiles.allObjects) {
        // A drag may have ended without the glow teardown reaching this tile.
        objc_setAssociatedObject(tile, &dropKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [tile setNeedsLayout];
    }
    for (UIView *sheet in sheets.allObjects) [sheet setNeedsLayout];
}
