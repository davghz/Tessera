// Home page indicators use dedicated dot packs and older owner-qualified system art.
#import "TSInternal.h"

static NSURL *TSPageDotAsset(NSArray<TSTheme *> *themes, NSArray<NSString *> *dotNames,
                             NSArray<NSString *> *classicDirectories, NSString *classicName,
                             CGFloat scale, TSDeviceIdiom idiom) {
    // SnowBoard's Page Dots extension also reads bare PageDots and SBPageDots
    // directories. Keep the SpringBoard-specific spelling ahead of the generic one.
    NSArray *dotDirectories = @[ TSFormatValue(TSFormatPageDotsDirectoryPath),
                                 TSFormatValue(TSFormatSBPageDotsDirectoryPath),
                                 TSFormatValue(TSFormatPageDotsAliasDirectoryPath),
                                 TSFormatValue(TSFormatMagicDotsDirectoryPath) ];
    for (TSTheme *theme in themes) {
        for (NSString *directory in dotDirectories) {
            for (NSString *name in dotNames) {
                NSURL *URL = TSAssetURLInDirectory(theme, directory, name, scale, idiom);
                if (URL) return URL;
            }
        }
        for (NSString *directory in classicDirectories) {
            NSURL *URL = TSAssetURLInDirectory(theme, directory, classicName, scale, idiom);
            if (URL) return URL;
        }
    }
    return nil;
}

TSPageDotOptions *TSResolvePageDotOptions(NSArray<TSTheme *> *themes, TSDeviceIdiom idiom, CGFloat scale) {
    NSArray *uiKit = @[ @"Bundles/com.apple.UIKit", @"Folders/UIKit.framework",
                        TSFormatValue(TSFormatLooseImagesDirectoryPath) ];
    NSArray *springBoard = @[ @"Bundles/com.apple.springboard", @"Folders/SpringBoard.app" ];
    NSURL *current = TSPageDotAsset(themes, @[ TSFormatValue(TSFormatPageDotCurrentSB),
                                              TSFormatValue(TSFormatPageDotCurrent) ],
                                    uiKit, @"UIPageIndicatorCurrent", scale, idiom);
    NSURL *pages = TSPageDotAsset(themes, @[ TSFormatValue(TSFormatPageDotPagesSB),
                                            TSFormatValue(TSFormatPageDotPages) ],
                                  uiKit, @"UIPageIndicator", scale, idiom);
    NSURL *searchCurrent = TSPageDotAsset(themes, @[ TSFormatValue(TSFormatPageDotSpotlightCurrent) ],
                                          springBoard, @"SBSearchPageIndicatorCurrent", scale, idiom);
    NSURL *searchPages = TSPageDotAsset(themes, @[ TSFormatValue(TSFormatPageDotSpotlightPages) ],
                                        springBoard, @"SBSearchPageIndicator", scale, idiom);
    return [[TSPageDotOptions alloc] initWithCurrentURL:current pagesURL:pages
                                   spotlightCurrentURL:searchCurrent spotlightPagesURL:searchPages];
}
