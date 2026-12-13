// Value objects for request-based resolution and compositing.
#import "TSInternal.h"

@implementation TSIconRequest

- (instancetype)initWithBundleIdentifier:(nullable NSString *)bundleIdentifier
                            displayNames:(NSArray<NSString *> *)displayNames
                     bundleDirectoryName:(nullable NSString *)bundleDirectoryName
                               iconNames:(NSArray<NSString *> *)iconNames
                                    role:(TSIconRole)role
                                   idiom:(TSDeviceIdiom)idiom
                             presentation:(TSIconPresentation)presentation
                                   scale:(CGFloat)scale
                             logicalSize:(CGSize)logicalSize {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _bundleIdentifier = [bundleIdentifier copy];
    _displayNames = [displayNames copy] ?: @[];
    _bundleDirectoryName = [bundleDirectoryName copy];
    _iconNames = [iconNames copy] ?: @[];
    _role = role;
    _idiom = idiom;
    _presentation = presentation;
    _scale = scale > 0.0 ? scale : 1.0;
    _logicalSize = logicalSize;
    return self;
}

- (instancetype)init {
    return [self initWithBundleIdentifier:nil
                             displayNames:@[]
                      bundleDirectoryName:nil
                                iconNames:@[]
                                     role:TSIconRoleHome
                                    idiom:TSDeviceIdiomPhone
                             presentation:TSIconPresentationSpringBoard
                                    scale:1.0
                              logicalSize:CGSizeMake(60, 60)];
}

@end

@implementation TSIconMatch

- (instancetype)initWithTheme:(nullable TSTheme *)theme
                          URL:(NSURL *)URL
                  sourceScale:(CGFloat)sourceScale
                       family:(TSIconMatchFamily)family
                  masksIcons:(BOOL)masksIcons {
    return [self initWithTheme:theme URL:URL sourceScale:sourceScale family:family
                    masksIcons:masksIcons fuzzyBundleIdentifier:nil];
}

- (instancetype)initWithTheme:(nullable TSTheme *)theme
                          URL:(NSURL *)URL
                  sourceScale:(CGFloat)sourceScale
                       family:(TSIconMatchFamily)family
                  masksIcons:(BOOL)masksIcons
        fuzzyBundleIdentifier:(nullable NSString *)fuzzyBundleIdentifier {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _theme = theme;
    _URL = URL;
    _sourceScale = sourceScale;
    _family = family;
    _masksIcons = masksIcons;
    _fuzzyBundleIdentifier = [fuzzyBundleIdentifier copy];
    return self;
}

@end

@implementation TSResourceRequest

- (instancetype)initWithBundleIdentifier:(nullable NSString *)bundleIdentifier
                     bundleDirectoryName:(nullable NSString *)bundleDirectoryName
                                    name:(NSString *)name
                                   idiom:(TSDeviceIdiom)idiom
                                   scale:(CGFloat)scale
              allowsSharedUIKitNamespace:(BOOL)allowsSharedUIKitNamespace {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _bundleIdentifier = [bundleIdentifier copy];
    _bundleDirectoryName = [bundleDirectoryName copy];
    _name = [name copy] ?: @"";
    _idiom = idiom;
    _scale = scale > 0.0 ? scale : 1.0;
    _allowsSharedUIKitNamespace = allowsSharedUIKitNamespace;
    return self;
}

- (instancetype)init {
    return [self initWithBundleIdentifier:nil
                     bundleDirectoryName:nil
                                    name:@""
                                   idiom:TSDeviceIdiomPhone
                                   scale:1.0
              allowsSharedUIKitNamespace:NO];
}

@end

@implementation TSResourceMatch

- (instancetype)initWithTheme:(TSTheme *)theme
                          URL:(NSURL *)URL
                       family:(TSResourceFamily)family
                  sourceScale:(CGFloat)sourceScale {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _theme = theme;
    _URL = URL;
    _family = family;
    _sourceScale = sourceScale;
    return self;
}

@end

@implementation TSIconLayout

- (instancetype)initWithCanvasSize:(CGSize)canvasSize
                          iconRect:(CGRect)iconRect
                        shadowRect:(CGRect)shadowRect
                         hasShadow:(BOOL)hasShadow {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _canvasSize = canvasSize;
    _iconRect = iconRect;
    _shadowRect = shadowRect;
    _hasShadow = hasShadow;
    return self;
}

@end

@implementation TSIconEffects

- (instancetype)initWithMaskURL:(nullable NSURL *)maskURL
                     overlayURL:(nullable NSURL *)overlayURL
                    underlayURL:(nullable NSURL *)underlayURL
         springBoardUnderlayURL:(nullable NSURL *)springBoardUnderlayURL
                      shadowURL:(nullable NSURL *)shadowURL
                          scale:(CGFloat)scale {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _maskURL = maskURL;
    _overlayURL = overlayURL;
    _underlayURL = underlayURL;
    _springBoardUnderlayURL = springBoardUnderlayURL;
    _shadowURL = shadowURL;
    _scale = scale > 0.0 ? scale : 1.0;
    return self;
}

- (BOOL)hasLayers {
    return _maskURL != nil || _overlayURL != nil || _underlayURL != nil ||
           _springBoardUnderlayURL != nil || _shadowURL != nil;
}

- (nullable NSURL *)underlayURLForPresentation:(TSIconPresentation)presentation {
    // A3 falls back to the resolved general underlay when it has no SpringBoard-specific one.
    if (presentation == TSIconPresentationSpringBoard && _springBoardUnderlayURL != nil) {
        return _springBoardUnderlayURL;
    }
    return _underlayURL;
}

- (TSIconLayout *)layoutForPixelSize:(CGSize)pixelSize {
    CGFloat width = MAX(0.0, pixelSize.width);
    CGFloat height = MAX(0.0, pixelSize.height);
    CGRect iconRect = CGRectMake(0, 0, width, height);
    if (_shadowURL == nil) {
        return [[TSIconLayout alloc] initWithCanvasSize:CGSizeMake(width, height)
                                              iconRect:iconRect
                                            shadowRect:CGRectZero
                                             hasShadow:NO];
    }

    CGSize shadowPixels = TSImagePixelSizeAtURL(_shadowURL);
    if (shadowPixels.width <= 0.0 || shadowPixels.height <= 0.0) {
        return [[TSIconLayout alloc] initWithCanvasSize:CGSizeMake(width, height)
                                              iconRect:iconRect
                                            shadowRect:CGRectZero
                                             hasShadow:NO];
    }

    // Source-scale metadata is in the file name. Draw the shadow at the output scale, then keep
    // the union of the icon square and the shadow canvas so overhang is never cropped.
    CGFloat sourceScale = TSSourceScaleForFileName(_shadowURL.lastPathComponent);
    if (sourceScale <= 0.0) {
        sourceScale = 1.0;
    }
    CGFloat factor = self.scale / sourceScale;
    CGSize shadowSize = CGSizeMake(shadowPixels.width * factor, shadowPixels.height * factor);
    CGFloat canvasWidth = MAX(width, shadowSize.width);
    CGFloat canvasHeight = MAX(height, shadowSize.height);
    CGRect finalIconRect = CGRectMake((canvasWidth - width) / 2.0, (canvasHeight - height) / 2.0,
                                      width, height);
    CGRect shadowRect = CGRectMake((canvasWidth - shadowSize.width) / 2.0,
                                   (canvasHeight - shadowSize.height) / 2.0,
                                   shadowSize.width, shadowSize.height);
    return [[TSIconLayout alloc] initWithCanvasSize:CGSizeMake(canvasWidth, canvasHeight)
                                          iconRect:finalIconRect
                                        shadowRect:shadowRect
                                         hasShadow:YES];
}

@end
