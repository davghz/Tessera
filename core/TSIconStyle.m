#import "TSInternal.h"

@implementation TSIconStyle

- (instancetype)initWithMaskURL:(nullable NSURL *)maskURL
                        overlayURL:(nullable NSURL *)overlayURL
                       underlayURL:(nullable NSURL *)underlayURL
                         shadowURL:(nullable NSURL *)shadowURL
                  masksThemedIcons:(BOOL)masksThemedIcons
                stylesUnthemedIcons:(BOOL)stylesUnthemedIcons {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _maskURL = maskURL;
    _overlayURL = overlayURL;
    _underlayURL = underlayURL;
    _shadowURL = shadowURL;
    _masksThemedIcons = masksThemedIcons;
    _stylesUnthemedIcons = stylesUnthemedIcons;
    return self;
}

@end
