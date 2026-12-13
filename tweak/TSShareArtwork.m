#import "TSShareArtwork.h"
#import "TSAppArtwork.h"
#import "../core/TSSelection.h"
#import "../core/TSIconSelection.h"
#import <ImageIO/ImageIO.h>
#import <notify.h>

static NSString *const TSSharePath = @"/var/jb/Library/Themes/.Tessera/Share.plist";
static const NSUInteger TSMaxShareFile = 1024 * 1024;
static const NSUInteger TSMaxIconPNG = 256 * 1024;
static const CGFloat TSActivitySide = 60;

static NSArray<NSString *> *TSActivityIdentities(void) {
    return @[@"com.apple.MobileSMS", @"com.apple.mobilemail", @"com.apple.iBooks"];
}

static BOOL TSValidShareScale(CGFloat scale) {
    return scale >= 1 && scale <= 3 && floor(scale) == scale;
}

static BOOL TSShareNames(id names) {
    if (![names isKindOfClass:NSArray.class]) return NO;
    for (id name in names)
        if (![name isKindOfClass:NSString.class]) return NO;
    return YES;
}

static NSDictionary *TSShareRender(NSArray *names, BOOL enabled, BOOL iconsEnabled, NSDictionary *disabled, CGFloat scale, uint64_t generation) {
    NSMutableDictionary *icons = [NSMutableDictionary dictionary];
    NSMutableArray *originals = [NSMutableArray array];
    if (enabled && iconsEnabled) {
        CGSize size = CGSizeMake(TSActivitySide, TSActivitySide);
        for (NSString *identity in TSActivityIdentities()) {
            if (TSGeneration() != generation) return nil;
            if ([TSStore() usesOriginalIconForIdentifier:identity]) {
                [originals addObject:identity];
                continue;
            }
            UIImage *image = TSAppArtwork(identity, nil, size, scale, TSArtworkHome, NO, NO, 0, nil, nil);
            if (!image.CGImage || image.scale != scale || !CGSizeEqualToSize(image.size, size)) continue;
            NSData *png = UIImagePNGRepresentation(image);
            if (png.length && png.length <= TSMaxIconPNG) icons[identity] = png;
        }
    }
    return @{@"Version":@1, @"Enabled":@(enabled), TSAppIconsEnabledKey:@(iconsEnabled), TSActiveThemesKey:names, @"Scale":@(scale),
             TSThemeArtworkKey:disabled, @"Images":icons, @"Originals":originals};
}

void TSSharePublish(NSArray<NSString *> *names, BOOL enabled, BOOL iconsEnabled, NSDictionary *disabled) {
    if (!TSShareNames(names)) return;
    uint64_t generation = TSGeneration();
    NSArray *selection = [names copy];
    static dispatch_queue_t encoder;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ encoder = dispatch_queue_create("com.davgz.tessera.share-art", DISPATCH_QUEUE_SERIAL); });
    // Startup can call this from a constructor. Obtain UIScreen geometry once UIKit is running.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (generation != TSGeneration()) return;
        CGFloat scale = UIScreen.mainScreen.scale;
        if (!TSValidShareScale(scale)) return;
        dispatch_async(encoder, ^{ @autoreleasepool {
            if (generation != TSGeneration()) return;
            NSDictionary *state = TSShareRender(selection, enabled, iconsEnabled, disabled, scale, generation);
            if (!state) return;
            NSData *data = [NSPropertyListSerialization dataWithPropertyList:state
                format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
            if (!data.length || data.length > TSMaxShareFile) return;
            // Preference transitions run on the main queue. Serialize only the final atomic
            // publication there so an older writer cannot race a newer selection or its notice.
            dispatch_async(dispatch_get_main_queue(), ^{
                if (generation != TSGeneration()) return;
                NSError *error = nil;
                if ([data writeToFile:TSSharePath options:NSDataWritingAtomic error:&error]) {
                    notify_post("com.davgz.tessera/selection-published");
                } else {
                    TSLog(@"could not publish share artwork: %@", error);
                }
            });
        }});
    });
}

static UIImage *TSDecodeShareIcon(NSData *png, CGFloat scale) {
    if (![png isKindOfClass:NSData.class] || !png.length || png.length > TSMaxIconPNG) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)png, NULL);
    if (!source) return nil;
    CGImageRef bitmap = NULL;
    size_t expected = (size_t)(TSActivitySide * scale);
    CFStringRef type = CGImageSourceGetType(source);
    if (type && CFEqual(type, CFSTR("public.png")) && CGImageSourceGetCount(source) == 1) {
        NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
        if ([properties[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedIntegerValue] == expected &&
            [properties[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedIntegerValue] == expected) {
            NSDictionary *options = @{(__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES};
            bitmap = CGImageSourceCreateImageAtIndex(source, 0, (__bridge CFDictionaryRef)options);
        }
    }
    CFRelease(source);
    if (!bitmap) return nil;
    UIImage *result = [UIImage imageWithCGImage:bitmap scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(bitmap);
    return result;
}

static NSDictionary *TSDecodeShareState(NSData *data) {
    if (!data.length || data.length > TSMaxShareFile) return nil;
    id state = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:nil];
    if (![state isKindOfClass:NSDictionary.class] || ![state[@"Version"] isEqual:@1] ||
        ![state[@"Scale"] isKindOfClass:NSNumber.class] || !TSValidShareScale([state[@"Scale"] doubleValue]) ||
        ![state[@"Enabled"] isKindOfClass:NSNumber.class] || !TSShareNames(state[TSActiveThemesKey]) ||
        ![state[@"Images"] isKindOfClass:NSDictionary.class]) return nil;
    NSMutableDictionary *images = [NSMutableDictionary dictionary];
    NSMutableArray *originals = [NSMutableArray array];
    BOOL iconsEnabled = TSPreferenceEnabled(state, TSAppIconsEnabledKey);
    if ([state[@"Enabled"] boolValue] && iconsEnabled) {
        for (NSString *identity in TSActivityIdentities()) {
            if ([state[@"Originals"] isKindOfClass:NSArray.class] && [state[@"Originals"] containsObject:identity]) {
                [originals addObject:identity];
                continue;
            }
            UIImage *image = TSDecodeShareIcon(state[@"Images"][identity], [state[@"Scale"] doubleValue]);
            if (image) images[identity] = image;
        }
    }
    return @{TSActiveThemesKey:state[TSActiveThemesKey], @"Enabled":state[@"Enabled"],
             TSThemeArtworkKey:TSDisabledArtwork(state, state[TSActiveThemesKey]), TSAppIconsEnabledKey:@(iconsEnabled), @"Scale":state[@"Scale"], @"Images":[images copy], @"Originals":[originals copy]};
}

NSDictionary *TSShareSnapshot(void) {
    NSFileHandle *file = [NSFileHandle fileHandleForReadingFromURL:[NSURL fileURLWithPath:TSSharePath] error:nil];
    if (!file) return nil;
    NSData *data = [file readDataUpToLength:TSMaxShareFile + 1 error:nil];
    [file closeAndReturnError:nil];
    return TSDecodeShareState(data);
}

UIImage *TSShareImage(NSString *identity, UIImage *native, NSDictionary *snapshot) {
    if (identity && [snapshot[@"Originals"] containsObject:identity]) return native;
    if (!identity || ![snapshot[@"Enabled"] boolValue] || !TSPreferenceEnabled(snapshot, TSAppIconsEnabledKey) || !native.CGImage ||
        !CGSizeEqualToSize(native.size, CGSizeMake(TSActivitySide, TSActivitySide)) ||
        native.scale != [snapshot[@"Scale"] doubleValue]) return nil;
    UIImage *image = snapshot[@"Images"][identity];
    return [image isKindOfClass:UIImage.class] && CGImageGetWidth(native.CGImage) == CGImageGetWidth(image.CGImage) &&
        CGImageGetHeight(native.CGImage) == CGImageGetHeight(image.CGImage) ? image : nil;
}
