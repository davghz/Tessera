// Static Clock presentations (folder miniatures, switcher headers, external thumbnails) do
// not host the live CALayer stack. Compose the same dial/hand assets once at the requested
// geometry so a face-and-hands pack is complete outside the Home Screen.
#import "TSClockStatic.h"
#import "TSClockAssets.h"
#import <math.h>

static UIImage *TSLogoImage(NSURL *URL, CGFloat scale) {
    if (!URL) return nil;
    CGImageRef image = TSCreateImageAtURL(URL);
    if (!image) return nil;
    UIImage *result = [UIImage imageWithCGImage:image scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(image);
    return result;
}

static void TSDrawFitted(UIImage *image, CGSize size) {
    CGFloat ratio = MAX(size.width / image.size.width, size.height / image.size.height);
    CGSize drawn = CGSizeMake(image.size.width * ratio, image.size.height * ratio);
    [image drawInRect:CGRectMake((size.width - drawn.width) * .5, (size.height - drawn.height) * .5,
                                 drawn.width, drawn.height)];
}

// The live hand layers keep their authored pivots; swapping bounds never moves them. A themed
// pack is authored against the 60 pt Home dial (the 19G82 measurements are 0.790445/0.856078/
// 0.874477 there), so the static miniature scales that art and reuses the same fractions at every
// requested size. The native 30 pt layers use different fractions because they use a different
// native image set, not because the pack's art does.
static CGFloat TSClockAnchor(TSClockPart part) {
    switch (part) {
        case TSClockPartHourHand: return 0.7904451682953312;
        case TSClockPartMinuteHand: return 0.8560775540641312;
        case TSClockPartSecondHand: return 0.8744769874476988;
        default: return 0.5;
    }
}

static CGFloat TSClockAngle(TSClockPart part, NSDateComponents *components) {
    double hour = components.hour % 12;
    double minute = components.minute;
    double second = components.second;
    double turns;
    switch (part) {
        case TSClockPartHourHand: turns = hour / 12.0 + minute / 720.0 + second / 43200.0; break;
        case TSClockPartMinuteHand: turns = minute / 60.0 + second / 3600.0; break;
        case TSClockPartSecondHand: turns = second / 60.0; break;
        default: return 0;
    }
    return turns * 2 * M_PI;
}

static UIImage *TSNativeClockFace(CGSize size, CGFloat scale) {
    Class cls = NSClassFromString(@"SBHClockApplicationIconImageView");
    SEL factory = NSSelectorFromString(@"iconImageWithImageInfo:includingMask:");
    if (!TSMethodMatches(cls, factory, "@52@0:8{SBIconImageInfo={CGSize=dd}dd}16B48")) return nil;
    TSIconImageInfo info = { size, scale, 0 };
    return ((UIImage *(*)(id, SEL, TSIconImageInfo, BOOL))objc_msgSend)(cls, factory, info, NO);
}

static void TSDrawHand(CGContextRef context, UIImage *image, CGSize dial,
                       TSClockPart part, CGFloat angle) {
    if (!image) return;
    CGSize pixels = image.size;
    CGFloat factor = dial.width / 60.0;
    CGSize points = CGSizeMake(pixels.width * factor, pixels.height * factor);
    if (!(points.width > 0 && points.height > 0)) return;
    CGFloat anchor = TSClockAnchor(part);
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, dial.width * .5, dial.height * .5);
    if (angle != 0) CGContextRotateCTM(context, angle);
    [image drawInRect:CGRectMake(-points.width * .5, -points.height * anchor,
                                 points.width, points.height)];
    CGContextRestoreGState(context);
}

static void TSDrawPin(CGContextRef context, UIImage *image, CGSize dial) {
    if (!image) return;
    CGFloat factor = dial.width / 60.0;
    CGSize points = CGSizeMake(image.size.width * factor, image.size.height * factor);
    [image drawInRect:CGRectMake((dial.width - points.width) * .5,
                                 (dial.height - points.height) * .5,
                                 points.width, points.height)];
}

static struct { TSClockPart part; BOOL pin; } const gClockLayers[] = {
    { TSClockPartHourHand, NO },
    { TSClockPartMinuteHand, NO },
    { TSClockPartSecondHand, NO },
    { TSClockPartBlackDot, YES },
    { TSClockPartRedDot, YES },
};

UIImage *TSClockStaticTile(CGSize size, CGFloat scale, TSThemeStore *store) {
    if (!(size.width > 0 && size.height > 0 && scale > 0)) return nil;
    TSResourceMatch *faceMatch = TSClockAsset(store, TSClockPartFace, TSDeviceIdiomPhone, scale);
    NSMutableArray<NSArray *> *layers = [NSMutableArray array];
    BOOL hasHand = NO;
    for (size_t i = 0; i < sizeof(gClockLayers) / sizeof(gClockLayers[0]); ++i) {
        TSResourceMatch *match = TSClockAsset(store, gClockLayers[i].part, TSDeviceIdiomPhone, scale);
        if (!match || match.sourceScale <= 0) continue;
        UIImage *image = TSLogoImage(match.URL, match.sourceScale);
        if (!image) continue;
        [layers addObject:@[ @(gClockLayers[i].part), @(gClockLayers[i].pin), image ]];
        if (!gClockLayers[i].pin) hasHand = YES;
    }
    if (!faceMatch && !hasHand) return nil;
    UIImage *face = faceMatch && faceMatch.sourceScale > 0
        ? TSLogoImage(faceMatch.URL, faceMatch.sourceScale) : nil;
    if (!face) face = TSNativeClockFace(size, scale);
    if (!face) return nil;
    NSDateComponents *components = [NSCalendar.currentCalendar components:
        (NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond) fromDate:NSDate.date];
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = scale;
    format.opaque = NO;
    format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format]
        imageWithActions:^(UIGraphicsImageRendererContext *context) {
            CGContextRef cg = context.CGContext;
            TSDrawFitted(face, size);
            for (NSArray *layer in layers) {
                TSClockPart part = [layer[0] integerValue];
                UIImage *image = layer[2];
                if ([layer[1] boolValue]) TSDrawPin(cg, image, size);
                else TSDrawHand(cg, image, size, part, TSClockAngle(part, components));
            }
        }];
}
