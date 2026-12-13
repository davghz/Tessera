#import "TSWallpaper.h"
#import "TSInternal.h"
#include <math.h>

static NSURL *TSRootStillURL(NSArray<TSTheme *> *themes, NSString *stem,
                             NSArray<NSString *> *extensions, TSDeviceIdiom idiom, CGFloat scale) {
    NSArray<NSNumber *> *scales = TSSortedScalesDescending(scale);
    for (TSTheme *theme in themes) {
        for (NSNumber *candidate in scales) {
            NSURL *URL = [theme ts_firstURLInDirectory:@""
                                              baseName:stem
                                              suffixes:TSSuffixesForScale(candidate.integerValue, idiom)
                                            extensions:extensions];
            if (URL) return URL;
        }
    }
    return nil;
}

NSURL *TSHomeWallpaperURL(NSArray<TSTheme *> *themes, TSDeviceIdiom idiom, CGFloat scale) {
    return TSRootStillURL(themes, @"Wallpaper", @[ @"png", @"jpg" ], idiom, scale);
}

NSURL *TSLockWallpaperURL(NSArray<TSTheme *> *themes, TSDeviceIdiom idiom, CGFloat scale) {
    return TSRootStillURL(themes, @"LockBackground", @[ @"png", @"jpg" ], idiom, scale);
}

NSURL *TSPageWallpaperURL(NSArray<TSTheme *> *themes, NSInteger page, TSDeviceIdiom idiom, CGFloat scale) {
    if (page < 0 || page == NSNotFound) return nil;
    NSString *stem = [NSString stringWithFormat:@"Page%ld", (long)page];
    return TSRootStillURL(themes, stem, @[ @"png" ], idiom, scale);
}

CGFloat TSHomeWallpaperAlpha(NSArray<TSTheme *> *themes) {
    id value = TSFirstInfoValue(themes, @"WallpaperAlpha");
    double alpha;
    if ([value isKindOfClass:NSNumber.class]) {
        alpha = [value doubleValue];
    } else if ([value isKindOfClass:NSString.class]) {
        NSString *trimmed = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSScanner *scanner = [NSScanner scannerWithString:trimmed];
        if (![scanner scanDouble:&alpha] || !scanner.isAtEnd) return 1;
    } else {
        return 1;
    }
    return isfinite(alpha) && alpha >= 0 && alpha <= 1 ? alpha : 1;
}
