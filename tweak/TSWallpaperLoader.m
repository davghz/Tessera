// A hook must never read or decode a full-screen wallpaper on the main thread. Decode once per
// selection on a serial queue, then hand the finished UIImage back to UIKit on the main queue.
#import "TSWallpaperLoader.h"
#import "TSTweak.h"
#import <ImageIO/ImageIO.h>
#include <math.h>

static dispatch_queue_t decodeQueue;
static NSCache<NSString *, UIImage *> *images;
static NSMutableSet<NSString *> *pending;
static NSMutableSet<NSString *> *failed;
static uint64_t cacheGeneration;

static void TSWallpaperEnsureState(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        decodeQueue = dispatch_queue_create("com.davgz.tessera.wallpaper-art", DISPATCH_QUEUE_SERIAL);
        images = [NSCache new];
        // Home and Lock stills are small next to this; the limit covers the two stills plus a
        // page or two and lets a long swipe through a many-page theme evict instead of growing
        // without bound.
        images.totalCostLimit = 64 * 1024 * 1024;
        pending = [NSMutableSet set];
        failed = [NSMutableSet set];
        cacheGeneration = UINT64_MAX;
    });
}

static NSString *TSWallpaperKey(NSURL *url, uint64_t generation) {
    return [NSString stringWithFormat:@"%llu|%@", (unsigned long long)generation, url.path];
}

static void TSWallpaperEnsureGeneration(void) {
    TSWallpaperEnsureState();
    uint64_t generation = TSGeneration();
    if (cacheGeneration == generation) return;
    cacheGeneration = generation;
    [images removeAllObjects];
    [pending removeAllObjects];
    [failed removeAllObjects];
}

// Keep enough pixels for aspect fill. Very wide panoramas get a two-screen pixel budget so an
// unfamiliar theme cannot exhaust SpringBoard while the native photo is still showing.
static CGFloat TSWallpaperDecodeExtent(CGSize viewport, CGImageSourceRef source) {
    CGFloat longSide = MAX(viewport.width, viewport.height);
    NSDictionary *metadata = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    CGFloat w = [metadata[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue];
    CGFloat h = [metadata[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue];
    if (w <= 0 || h <= 0) return longSide;
    NSInteger orientation = [metadata[(__bridge NSString *)kCGImagePropertyOrientation] integerValue];
    if (orientation >= 5 && orientation <= 8) {
        CGFloat temp = w;
        w = h;
        h = temp;
    }
    CGFloat cover = MAX(viewport.width / w, viewport.height / h);
    CGFloat budget = sqrt(2 * viewport.width * viewport.height / (w * h));
    return MAX(1, ceil(MAX(w, h) * MIN(1, MIN(cover, budget))));
}

static UIImage *TSWallpaperDecodeStill(NSURL *url, CGSize viewport, CGFloat scale) {
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) return nil;
    NSDictionary *options = @{ (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                               (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                               (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(TSWallpaperDecodeExtent(viewport, source)),
                               (__bridge NSString *)kCGImageSourceShouldCacheImmediately: @YES };
    CGImageRef pixels = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!pixels) return nil;
    UIImage *image = [UIImage imageWithCGImage:pixels scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(pixels);
    return image;
}

UIImage *TSWallpaperCachedImage(NSURL *url) {
    if (!url || !TSWallpaperEnabled()) return nil;
    TSWallpaperEnsureGeneration();
    return [images objectForKey:TSWallpaperKey(url, cacheGeneration)];
}

BOOL TSWallpaperLoadImage(NSURL *url, UIScreen *screen, dispatch_block_t completion) {
    if (!url || !TSWallpaperEnabled()) return NO;
    TSWallpaperEnsureGeneration();
    uint64_t generation = cacheGeneration;
    NSString *key = TSWallpaperKey(url, generation);
    if ([images objectForKey:key] || [failed containsObject:key] || [pending containsObject:key]) return NO;
    CGSize viewport = screen ? screen.nativeBounds.size : CGSizeMake(1125, 2436);
    CGFloat scale = screen ? screen.scale : 3;
    if (viewport.width <= 0 || viewport.height <= 0 || scale <= 0) return NO;
    [pending addObject:key];
    dispatch_async(decodeQueue, ^{ @autoreleasepool {
        UIImage *image = TSWallpaperDecodeStill(url, viewport, scale);
        dispatch_async(dispatch_get_main_queue(), ^{
            [pending removeObject:key];
            // A selection change invalidates the result even if the file still exists.
            if (generation != TSGeneration()) return;
            if (image) {
                CGImageRef bitmap = image.CGImage;
                NSUInteger cost = bitmap ? (NSUInteger)CGImageGetBytesPerRow(bitmap) * (NSUInteger)CGImageGetHeight(bitmap) : 0;
                [images setObject:image forKey:key cost:cost];
            } else {
                [failed addObject:key];
            }
            if (completion) completion();
        });
    }});
    return YES;
}

void TSWallpaperTrimCache(void) {
    // The generation check releases art for a retired selection, including when no native
    // wallpaper host remained to request the new one.
    TSWallpaperEnsureGeneration();
}
