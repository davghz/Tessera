#import "TSInternal.h"
#import "TSIconSelection.h"
#import <ImageIO/ImageIO.h>
#include <stdlib.h>

static void TSFreeMaskBuffer(void *info, const void *data, size_t size) {
    (void)info;
    (void)size;
    free((void *)data);
}

CGImageRef _Nullable TSCreateImageAtURL(NSURL *URL) {
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)URL, NULL);
    if (source == NULL) {
        return NULL;
    }
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    CFRelease(source);
    return image;
}

CGSize TSImagePixelSizeAtURL(NSURL *URL) {
    if (URL == nil) {
        return CGSizeZero;
    }
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)URL, NULL);
    if (source == NULL) {
        return CGSizeZero;
    }
    NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    CFRelease(source);
    NSNumber *width = properties[(NSString *)kCGImagePropertyPixelWidth];
    NSNumber *height = properties[(NSString *)kCGImagePropertyPixelHeight];
    if (![width isKindOfClass:[NSNumber class]] || ![height isKindOfClass:[NSNumber class]]) {
        return CGSizeZero;
    }
    return CGSizeMake(width.doubleValue, height.doubleValue);
}

static void TSDrawStretched(CGContextRef context, CGImageRef image, CGRect rect) {
    if (image != NULL) {
        CGContextDrawImage(context, rect, image);
    }
}

static void TSDrawAspectFill(CGContextRef context, CGImageRef image, CGRect rect) {
    CGFloat imageWidth = (CGFloat)CGImageGetWidth(image);
    CGFloat imageHeight = (CGFloat)CGImageGetHeight(image);
    if (imageWidth <= 0 || imageHeight <= 0) {
        return;
    }
    CGFloat scale = MAX(rect.size.width / imageWidth, rect.size.height / imageHeight);
    CGRect destination = CGRectMake(rect.origin.x + (rect.size.width - imageWidth * scale) / 2.0,
                                    rect.origin.y + (rect.size.height - imageHeight * scale) / 2.0,
                                    imageWidth * scale,
                                    imageHeight * scale);
    CGContextDrawImage(context, destination, image);
}

// ClipToMask wants a grayscale image; theme masks are RGBA PNGs, so turn their alpha channel into
// an explicit 8-bit luminance mask. Flooring alpha to 0/255 would ruin antialiased edges.
static CGImageRef _Nullable TSCreateAlphaMask(CGImageRef image) CF_RETURNS_RETAINED {
    size_t width = CGImageGetWidth(image);
    size_t height = CGImageGetHeight(image);
    if (width == 0 || height == 0) {
        return NULL;
    }

    size_t rgbaBytesPerRow = width * 4;
    void *rgba = calloc(height, rgbaBytesPerRow);
    if (rgba == NULL) {
        return NULL;
    }

    CGColorSpaceRef rgbSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef rgbaContext = CGBitmapContextCreate(rgba,
                                                     width,
                                                     height,
                                                     8,
                                                     rgbaBytesPerRow,
                                                     rgbSpace,
                                                     kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgbSpace);
    if (rgbaContext == NULL) {
        free(rgba);
        return NULL;
    }
    CGContextSetBlendMode(rgbaContext, kCGBlendModeCopy);
    CGContextDrawImage(rgbaContext, CGRectMake(0, 0, (CGFloat)width, (CGFloat)height), image);
    CGContextRelease(rgbaContext);

    unsigned char *gray = malloc(width * height);
    if (gray == NULL) {
        free(rgba);
        return NULL;
    }
    const unsigned char *source = rgba;
    for (size_t y = 0; y < height; y++) {
        const unsigned char *row = source + y * rgbaBytesPerRow;
        for (size_t x = 0; x < width; x++) {
            gray[y * width + x] = row[x * 4 + 3];
        }
    }
    free(rgba);

    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, gray, width * height, TSFreeMaskBuffer);
    if (provider == NULL) {
        free(gray);
        return NULL;
    }
    CGColorSpaceRef graySpace = CGColorSpaceCreateDeviceGray();
    CGImageRef mask = CGImageCreate(width,
                                    height,
                                    8,
                                    8,
                                    width,
                                    graySpace,
                                    (CGBitmapInfo)kCGImageAlphaNone,
                                    provider,
                                    NULL,
                                    false,
                                    kCGRenderingIntentDefault);
    CGColorSpaceRelease(graySpace);
    CGDataProviderRelease(provider);
    return mask;
}

CGImageRef _Nullable TSCreateThemedIcon(CGImageRef icon,
                                        TSIconStyle *style,
                                        CGSize pixelSize,
                                        BOOL fromTheme) {
    if (icon == NULL || style == nil || pixelSize.width <= 0.0 || pixelSize.height <= 0.0) {
        return NULL;
    }
    size_t width = (size_t)llround((double)pixelSize.width);
    size_t height = (size_t)llround((double)pixelSize.height);
    if (width == 0 || height == 0) {
        return NULL;
    }

    CGColorSpaceRef colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef context = CGBitmapContextCreate(NULL,
                                                 width,
                                                 height,
                                                 8,
                                                 0,
                                                 colorSpace,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL) {
        return NULL;
    }

    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextSetBlendMode(context, kCGBlendModeNormal);
    CGContextClearRect(context, CGRectMake(0, 0, (CGFloat)width, (CGFloat)height));

    CGRect canvas = CGRectMake(0, 0, (CGFloat)width, (CGFloat)height);
    BOOL finishing = fromTheme || style.stylesUnthemedIcons;
    BOOL maskApplies = fromTheme ? style.masksThemedIcons : style.stylesUnthemedIcons;

    // The shadow is the only layer that deliberately extends beyond the icon shape.
    CGImageRef shadow = (finishing && style.shadowURL != nil)
                            ? TSCreateImageAtURL(style.shadowURL)
                            : NULL;
    if (shadow != NULL) {
        TSDrawStretched(context, shadow, canvas);
        CGImageRelease(shadow);
    }

    CGImageRef alphaMask = NULL;
    if (maskApplies && style.maskURL != nil) {
        CGImageRef maskImage = TSCreateImageAtURL(style.maskURL);
        if (maskImage != NULL) {
            alphaMask = TSCreateAlphaMask(maskImage);
            CGImageRelease(maskImage);
        }
    }

    CGContextSaveGState(context);
    if (alphaMask != NULL) {
        CGContextClipToMask(context, canvas, alphaMask);
    }

    if (finishing && style.underlayURL != nil) {
        CGImageRef underlay = TSCreateImageAtURL(style.underlayURL);
        if (underlay != NULL) {
            TSDrawStretched(context, underlay, canvas);
            CGImageRelease(underlay);
        }
    }

    TSDrawAspectFill(context, icon, canvas);

    if (finishing && style.overlayURL != nil) {
        CGImageRef overlay = TSCreateImageAtURL(style.overlayURL);
        if (overlay != NULL) {
            TSDrawStretched(context, overlay, canvas);
            CGImageRelease(overlay);
        }
    }

    CGContextRestoreGState(context);
    if (alphaMask != NULL) {
        CGImageRelease(alphaMask);
    }

    CGImageRef result = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return result;
}

CGImageRef _Nullable TSCreateThemedIconForRequest(TSThemeStore *store,
                                                  TSIconRequest *request,
                                                  CGImageRef _Nullable nativeIcon,
                                                  CGSize pixelSize,
                                                  TSIconCompositeStatus * _Nullable status,
                                                  TSIconLayout * _Nullable * _Nullable layoutOut) {
    if (status != NULL) {
        *status = TSIconCompositeStatusUnavailable;
    }
    if (layoutOut != NULL) {
        *layoutOut = nil;
    }
    if (store == nil || request == nil || pixelSize.width <= 0.0 || pixelSize.height <= 0.0) {
        return NULL;
    }

    if ([store usesOriginalIconForIdentifier:request.bundleIdentifier]) return NULL;
    TSIconMatch *match = [store iconMatchForRequest:request];
    TSIconEffects *effects = [store effectsForRequest:request];
    BOOL fromTheme = match != nil;
    BOOL maskWanted = NO;
    NSURL *maskURL = nil;

    CGImageRef source = NULL;
    if (fromTheme) {
        source = TSCreateImageAtURL(match.URL);
        if (source == NULL) {
            // The match exists but the art cannot be read: keep the caller's native output.
            return NULL;
        }
        maskWanted = match.masksIcons;
        maskURL = effects.maskURL;
    } else {
        TSIconStyle *style = store.iconStyle;
        if (nativeIcon == NULL || !style.stylesUnthemedIcons) {
            return NULL;
        }
        source = CGImageRetain(nativeIcon);
        maskWanted = effects.maskURL != nil;
        maskURL = effects.maskURL;
    }

    TSIconLayout *layout = [effects layoutForPixelSize:pixelSize];
    CGSize canvasSize = layout.canvasSize;
    size_t width = (size_t)llround((double)canvasSize.width);
    size_t height = (size_t)llround((double)canvasSize.height);
    if (width == 0 || height == 0) {
        CGImageRelease(source);
        return NULL;
    }

    CGColorSpaceRef colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef context = CGBitmapContextCreate(NULL,
                                                 width,
                                                 height,
                                                 8,
                                                 0,
                                                 colorSpace,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL) {
        CGImageRelease(source);
        return NULL;
    }
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextSetBlendMode(context, kCGBlendModeNormal);
    CGContextClearRect(context, CGRectMake(0, 0, (CGFloat)width, (CGFloat)height));

    CGRect iconRect = layout.iconRect;

    // The shadow is drawn on its own, possibly larger canvas; it is never clipped to iconRect.
    if (effects.shadowURL != nil) {
        CGImageRef shadow = TSCreateImageAtURL(effects.shadowURL);
        if (shadow != NULL) {
            TSDrawStretched(context, shadow, layout.shadowRect);
            CGImageRelease(shadow);
            // An oversized shadow is presented by its own backing layer (TSAppShadow) and callers
            // crop this canvas to iconRect. Shadow left inside iconRect would sit in the square
            // corners outside a custom mask, stack under that layer and end in a hard square edge.
            if (layout.canvasSize.width > iconRect.size.width ||
                layout.canvasSize.height > iconRect.size.height) {
                CGContextClearRect(context, iconRect);
            }
        }
    }

    CGImageRef alphaMask = NULL;
    BOOL maskDecoded = NO;
    if (maskWanted && maskURL != nil) {
        CGImageRef maskImage = TSCreateImageAtURL(maskURL);
        if (maskImage != NULL) {
            alphaMask = TSCreateAlphaMask(maskImage);
            CGImageRelease(maskImage);
            maskDecoded = alphaMask != NULL;
        }
    }

    CGContextSaveGState(context);
    if (alphaMask != NULL) {
        CGContextClipToMask(context, iconRect, alphaMask);
    }

    NSURL *underlayURL = [effects underlayURLForPresentation:request.presentation];
    if (underlayURL != nil) {
        CGImageRef underlay = TSCreateImageAtURL(underlayURL);
        if (underlay != NULL) {
            TSDrawStretched(context, underlay, iconRect);
            CGImageRelease(underlay);
        }
    }

    TSDrawAspectFill(context, source, iconRect);

    if (effects.overlayURL != nil) {
        CGImageRef overlay = TSCreateImageAtURL(effects.overlayURL);
        if (overlay != NULL) {
            TSDrawStretched(context, overlay, iconRect);
            CGImageRelease(overlay);
        }
    }

    CGContextRestoreGState(context);
    if (alphaMask != NULL) {
        CGImageRelease(alphaMask);
    }
    CGImageRelease(source);

    CGImageRef result = CGBitmapContextCreateImage(context);
    CGContextRelease(context);

    if (status != NULL) {
        if (fromTheme && maskWanted && !maskDecoded) {
            // No usable custom mask: the platform should apply its native shape.
            *status = TSIconCompositeStatusNeedsNativeMask;
        } else {
            *status = TSIconCompositeStatusFinished;
        }
    }
    if (layoutOut != NULL) {
        *layoutOut = layout;
    }
    return result;
}
