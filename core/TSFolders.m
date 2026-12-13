#import "TSInternal.h"

@interface TSFolderOptions ()
@property(nonatomic, readwrite, nullable) NSURL *closedURL;
@property(nonatomic, readwrite, nullable) NSURL *openURL;
@property(nonatomic, readwrite, nullable) NSURL *dropURL;
@property(nonatomic, readwrite, nullable) NSNumber *gridAlpha;
@property(nonatomic, readwrite, nullable) NSNumber *maskRadius;
@end

@implementation TSFolderOptions
@end

// A number is explicit only when it has the expected type and a usable range. A malformed
// higher theme must not hide a lower theme's valid value (same policy as the booleans).
static NSNumber *TSFolderNumber(NSArray<TSTheme *> *themes, NSArray<NSString *> *keys,
                                double maximum) {
    for (TSTheme *theme in themes) {
        for (NSString *key in keys) {
            id value = theme.info[key];
            if (![value isKindOfClass:NSNumber.class]) continue;
            double number = [value doubleValue];
            if (number >= 0 && number <= maximum) return @(number);
        }
    }
    return nil;
}

static NSArray<NSString *> *TSFolderRadiusKeys(TSDeviceIdiom idiom) {
    NSString *base = TSFormatValue(TSFormatFolderIconMaskRadiusKey);
    if (idiom == TSDeviceIdiomPad) {
        // The 1366-pt iPad Pro override is preferred only when it is the only iPad variant.
        // The target iPhone X has no idiom-specific key, so base is the whole contract here.
        return @[ TSFormatValue(TSFormatFolderIconMaskRadiusPadKey),
                  TSFormatValue(TSFormatFolderIconMaskRadiusPadProKey), base ];
    }
    return @[ base ];
}

// Keep the title literal. In particular, a period in a folder name is not a file extension.
static NSURL *TSFolderArtwork(NSArray<TSTheme *> *themes, NSArray<NSString *> *stems,
                              TSDeviceIdiom idiom, CGFloat scale) {
    NSString *bundle = [NSString stringWithFormat:TSFormatValue(TSFormatBundleDirectoryPath),
                        TSFormatValue(TSFormatSpringBoardBundleIdentifier)];
    NSString *folder = [TSFormatValue(TSFormatFoldersDirectoryPath)
                        stringByAppendingPathComponent:@"SpringBoard.app"];
    for (TSTheme *theme in themes) {
        for (NSString *stem in stems) {
            NSURL *URL = TSAssetURLInDirectory(theme, bundle, stem, scale, idiom)
                      ?: TSAssetURLInDirectory(theme, folder, stem, scale, idiom);
            if (URL) return URL;
        }
    }
    return nil;
}

TSFolderOptions *TSResolveFolderOptions(NSArray<TSTheme *> *activeThemes, NSString *name,
                                        TSDeviceIdiom idiom, CGFloat scale) {
    NSString *closed = TSFormatValue(TSFormatFolderClosedBaseName);
    NSMutableArray *closedStems = [NSMutableArray array];
    if (name.length && ![name containsString:@"/"]) {
        [closedStems addObject:[NSString stringWithFormat:@"%@-%@", closed, name]];
    }
    [closedStems addObject:closed];
    [closedStems addObject:TSFormatValue(TSFormatFolderClassicClosedBaseName)];
    TSFolderOptions *options = [[TSFolderOptions alloc] init];
    options.closedURL = TSFolderArtwork(activeThemes, closedStems, idiom, scale);
    options.openURL = TSFolderArtwork(activeThemes, @[ TSFormatValue(TSFormatFolderOpenBaseName),
                                      TSFormatValue(TSFormatFolderClassicOpenBaseName) ], idiom, scale);
    options.dropURL = TSFolderArtwork(activeThemes, @[ TSFormatValue(TSFormatFolderDropBaseName) ], idiom, scale);
    options.gridAlpha = TSFolderNumber(activeThemes,
                                       @[ TSFormatValue(TSFormatFolderGridImageAlphaKey) ], 1);
    options.maskRadius = TSFolderNumber(activeThemes, TSFolderRadiusKeys(idiom), 1000);
    return options;
}
