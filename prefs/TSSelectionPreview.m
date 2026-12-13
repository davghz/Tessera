// A read-only picture of what the staged stack would look like. It never calls Apply.
#import "TSSelectionPreview.h"
#import "../core/TSIconSelection.h"
#import "../core/TSSelection.h"
#import "../core/TSWallpaper.h"
#import <ImageIO/ImageIO.h>

static NSString *const TSPreviewHomeIdentifier = @"Tessera.PreviewHome";

static NSDictionary<NSString *, NSString *> *TSPreviewApps(void) {
    // Ordered as they are drawn. The hero row starts with a folder.
    return @{
        @"com.apple.Preferences":@"Settings",
        @"com.apple.Music":@"Music",
        @"com.apple.mobileslideshow":@"Photos",
        @"com.apple.mobilecal":@"Calendar",
        @"com.apple.mobilemail":@"Mail",
        @"com.apple.MobileSMS":@"Messages",
        @"com.apple.mobilesafari":@"Safari",
        @"com.apple.mobiletimer":@"Clock",
    };
}

static NSDictionary *TSPreviewIconOverrides(void) {
    CFStringRef domain = (__bridge CFStringRef)TSPreferencesDomain;
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)TSIconOverridesKey, domain));
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

UIImage *TSPreviewThumbnail(NSURL *url, NSUInteger pixels) {
    if (!url) return nil;
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!src) return nil;
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(pixels),
        (__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES};
    CGImageRef bitmap = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)options);
    CFRelease(src);
    if (!bitmap) return nil;
    UIImage *image = [UIImage imageWithCGImage:bitmap];
    CGImageRelease(bitmap);
    return image;
}

static UIImage *TSPreviewImageAtURL(NSURL *url) {
    if (!url) return nil;
    CGImageRef image = TSCreateImageAtURL(url);
    if (!image) return nil;
    UIImage *result = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
    return result;
}

// UIKit draws the backdrop; the preview bundle does not need QuartzCore's gradient class.
static UIImage *TSPreviewBackdrop(void) {
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(64, 64)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGFloat components[] = {0.98, 0.58, 0.32, 1, 0.57, 0.20, 0.55, 1};
        CGFloat stops[] = {0, 1};
        CGGradientRef gradient = CGGradientCreateWithColorComponents(space, components, stops, 2);
        CGContextDrawLinearGradient(context.CGContext, gradient, CGPointZero, CGPointMake(64, 64), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
    }];
}

@interface TSPreviewAppView : UIView
@property(nonatomic, readonly) UIImageView *artwork;
@property(nonatomic, readonly) UILabel *caption;
- (instancetype)initWithSide:(CGFloat)side;
- (void)showImage:(nullable UIImage *)image symbol:(NSString *)symbol;
@end

@implementation TSPreviewAppView
- (instancetype)initWithSide:(CGFloat)side {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _artwork = [UIImageView new];
    _artwork.translatesAutoresizingMaskIntoConstraints = NO;
    _artwork.contentMode = UIViewContentModeScaleAspectFit;
    _artwork.clipsToBounds = YES;
    _artwork.layer.cornerRadius = side * 0.22;
    _artwork.backgroundColor = UIColor.secondarySystemFillColor;
    _caption = [UILabel new];
    _caption.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium];
    _caption.textColor = UIColor.whiteColor;
    _caption.textAlignment = NSTextAlignmentCenter;
    _caption.adjustsFontSizeToFitWidth = YES;
    _caption.minimumScaleFactor = 0.7;
    _caption.numberOfLines = 1;
    _caption.layer.shadowColor = UIColor.blackColor.CGColor;
    _caption.layer.shadowOpacity = 0.45;
    _caption.layer.shadowRadius = 2;
    _caption.layer.shadowOffset = CGSizeMake(0, 1);
    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:@[_artwork, _caption]];
    column.translatesAutoresizingMaskIntoConstraints = NO;
    column.axis = UILayoutConstraintAxisVertical;
    column.alignment = UIStackViewAlignmentCenter;
    column.spacing = 4;
    [self addSubview:column];
    [NSLayoutConstraint activateConstraints:@[
        [_artwork.widthAnchor constraintEqualToConstant:side],
        [_artwork.heightAnchor constraintEqualToConstant:side],
        [column.topAnchor constraintEqualToAnchor:self.topAnchor],
        [column.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [column.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [column.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
    ]];
    return self;
}

- (void)showImage:(UIImage *)image symbol:(NSString *)symbol {
    if (image) {
        self.artwork.image = image;
        self.artwork.tintColor = nil;
        self.artwork.contentMode = UIViewContentModeScaleAspectFit;
        self.artwork.backgroundColor = UIColor.clearColor;
        self.artwork.layer.borderWidth = 0;
        return;
    }
    self.artwork.image = [UIImage systemImageNamed:symbol];
    self.artwork.tintColor = UIColor.secondaryLabelColor;
    self.artwork.contentMode = UIViewContentModeCenter;
    self.artwork.backgroundColor = UIColor.systemBackgroundColor;
    self.artwork.layer.borderWidth = 1;
    self.artwork.layer.borderColor = UIColor.separatorColor.CGColor;
}
@end

@implementation TSSelectionPreviewController {
    NSArray<NSString *> *_activeNames;
    NSArray<NSString *> *_order;
    BOOL _enabled, _iconsEnabled, _wallpaperEnabled, _dockEnabled;
    TSThemeStore *_store;
    UIView *_card;
}

- (instancetype)initWithSelection:(TSSelection *)selection {
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    _enabled = selection.enabled;
    _activeNames = selection.activeNames;
    _order = selection.order;
    NSArray *names = _enabled ? _activeNames : @[];
    NSDictionary *prefs = selection.preferences;
    NSDictionary *overrides = _enabled ? TSPreviewIconOverrides() : @{};
    _iconsEnabled = _enabled && TSAppArtworkRequested(prefs, names, overrides);
    _wallpaperEnabled = _enabled && TSAnyThemeAllowsArtwork(prefs, names, TSWallpaperEnabledKey);
    _dockEnabled = _enabled && TSAnyThemeAllowsArtwork(prefs, names, TSDockEnabledKey);
    _store = [[TSThemeStore alloc] initWithRoots:TSThemeStore.defaultRoots activeThemeNames:names
                                   iconOverrides:overrides photoRoot:TSIconPhotoRoot() artworkPreferences:prefs];
    return self;
}

- (NSString *)draftSummary {
    if (!_enabled) return @"Tessera is off in this draft. Apps and the dock use their original artwork.";
    if (!_order.count) return @"No components are installed in this draft.";
    NSSet *active = [NSSet setWithArray:_activeNames];
    NSMutableArray *rows = [NSMutableArray arrayWithCapacity:_order.count];
    for (NSString *name in _order)
        [rows addObject:[active containsObject:name] ? name : [name stringByAppendingString:@" (off)"]];
    return [NSString stringWithFormat:@"Draft priority: %@", [rows componentsJoinedByString:@" → "]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.accessibilityIdentifier = @"Tessera.Preview";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.title = @"Home Preview";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
        target:self action:@selector(cancel)];
    self.navigationItem.leftBarButtonItem.accessibilityIdentifier = @"Tessera.PreviewCancel";
    UIBarButtonItem *apply = [[UIBarButtonItem alloc] initWithTitle:@"Apply" style:UIBarButtonItemStyleDone
        target:self action:@selector(apply)];
    apply.accessibilityIdentifier = @"Tessera.PreviewApply";
    self.navigationItem.rightBarButtonItem = apply;

    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [self.view addSubview:scroll];

    UIStackView *content = [UIStackView new];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.axis = UILayoutConstraintAxisVertical;
    content.alignment = UIStackViewAlignmentFill;
    content.spacing = 12;
    [scroll addSubview:content];

    UILabel *title = [UILabel new];
    title.text = @"Draft selection";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    title.adjustsFontForContentSizeCategory = YES;
    UILabel *subtitle = [UILabel new];
    subtitle.text = @"Apps without preview artwork appear as placeholders.";
    subtitle.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textColor = UIColor.secondaryLabelColor;
    subtitle.numberOfLines = 0;

    _card = [UIView new];
    _card.translatesAutoresizingMaskIntoConstraints = NO;
    _card.accessibilityIdentifier = TSPreviewHomeIdentifier;
    _card.layer.cornerRadius = 28;
    _card.clipsToBounds = YES;
    UIImageView *backdrop = [[UIImageView alloc] initWithImage:TSPreviewBackdrop()];
    backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    backdrop.contentMode = UIViewContentModeScaleToFill;
    [_card addSubview:backdrop];
    [NSLayoutConstraint activateConstraints:@[
        [backdrop.topAnchor constraintEqualToAnchor:_card.topAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor],
        [backdrop.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
    ]];

    if (_wallpaperEnabled) {
        NSArray<TSTheme *> *themes = [_store themesForArtwork:TSWallpaperEnabledKey];
        [self addWallpaper:TSHomeWallpaperURL(themes, TSDeviceIdiomPhone, 3)
                     alpha:TSHomeWallpaperAlpha(themes) toBackdrop:backdrop];
        [self addWallpaper:TSPageWallpaperURL(themes, 0, TSDeviceIdiomPhone, 3) alpha:1 toBackdrop:backdrop];
    }

    NSDictionary<NSString *, NSString *> *apps = TSPreviewApps();
    NSArray<NSString *> *top = @[@"com.apple.Preferences", @"com.apple.Music", @"com.apple.mobileslideshow"];
    NSArray<NSString *> *bottom = @[@"com.apple.mobilecal", @"com.apple.mobilemail",
                                    @"com.apple.MobileSMS", @"com.apple.mobilesafari"];
    NSArray<NSString *> *dock = @[@"com.apple.Music", @"com.apple.mobilemail",
                                  @"com.apple.MobileSMS", @"com.apple.mobiletimer"];

    TSPreviewAppView *folder = [self viewForBundle:nil name:@"Extras" side:58];
    [folder showImage:[self folderImage] symbol:@"folder"];
    folder.accessibilityLabel = @"Folder Extras";
    NSMutableArray *topViews = [NSMutableArray arrayWithObject:folder];
    for (NSString *identity in top) [topViews addObject:[self viewForBundle:identity name:apps[identity] side:58]];
    NSMutableArray *bottomViews = [NSMutableArray array];
    for (NSString *identity in bottom) [bottomViews addObject:[self viewForBundle:identity name:apps[identity] side:58]];

    UIStackView *grid = [UIStackView new];
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    grid.axis = UILayoutConstraintAxisVertical;
    grid.alignment = UIStackViewAlignmentFill;
    grid.spacing = 12;
    for (NSArray *rowViews in @[topViews, bottomViews]) {
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:rowViews];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentTop;
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 8;
        [grid addArrangedSubview:row];
    }

    UIView *dockBar = [UIView new];
    dockBar.translatesAutoresizingMaskIntoConstraints = NO;
    dockBar.accessibilityIdentifier = @"Tessera.PreviewDock";
    dockBar.layer.cornerRadius = 22;
    dockBar.clipsToBounds = YES;
    dockBar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.24];
    UIImage *dockArt = _dockEnabled ? TSPreviewImageAtURL([_store dockOptionsForIdiom:TSDeviceIdiomPhone scale:3].backgroundURL) : nil;
    if (dockArt) {
        UIImageView *dockBackground = [[UIImageView alloc] initWithImage:dockArt];
        dockBackground.translatesAutoresizingMaskIntoConstraints = NO;
        dockBackground.contentMode = UIViewContentModeScaleToFill;
        [dockBar addSubview:dockBackground];
        [NSLayoutConstraint activateConstraints:@[
            [dockBackground.topAnchor constraintEqualToAnchor:dockBar.topAnchor],
            [dockBackground.bottomAnchor constraintEqualToAnchor:dockBar.bottomAnchor],
            [dockBackground.leadingAnchor constraintEqualToAnchor:dockBar.leadingAnchor],
            [dockBackground.trailingAnchor constraintEqualToAnchor:dockBar.trailingAnchor],
        ]];
    }
    NSMutableArray *dockViews = [NSMutableArray array];
    for (NSString *identity in dock) [dockViews addObject:[self viewForBundle:identity name:apps[identity] side:46]];
    UIStackView *dockRow = [[UIStackView alloc] initWithArrangedSubviews:dockViews];
    dockRow.translatesAutoresizingMaskIntoConstraints = NO;
    dockRow.axis = UILayoutConstraintAxisHorizontal;
    dockRow.alignment = UIStackViewAlignmentCenter;
    dockRow.distribution = UIStackViewDistributionFillEqually;
    dockRow.spacing = 8;
    [dockBar addSubview:dockRow];
    // Both must be in the card before they are constrained to it: activating a constraint between
    // views with no common ancestor throws, which crashed Settings when Preview was opened.
    [_card addSubview:grid];
    [_card addSubview:dockBar];

    [NSLayoutConstraint activateConstraints:@[
        [grid.topAnchor constraintEqualToAnchor:_card.topAnchor constant:18],
        [grid.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:14],
        [grid.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-14],
        [dockBar.topAnchor constraintGreaterThanOrEqualToAnchor:grid.bottomAnchor constant:10],
        [dockBar.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:14],
        [dockBar.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-14],
        [dockBar.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor constant:-14],
        [dockBar.heightAnchor constraintEqualToConstant:78],
        [dockRow.leadingAnchor constraintEqualToAnchor:dockBar.leadingAnchor constant:10],
        [dockRow.trailingAnchor constraintEqualToAnchor:dockBar.trailingAnchor constant:-10],
        [dockRow.topAnchor constraintEqualToAnchor:dockBar.topAnchor constant:6],
        [dockRow.bottomAnchor constraintEqualToAnchor:dockBar.bottomAnchor constant:-6],
    ]];

    UILabel *order = [UILabel new];
    order.accessibilityIdentifier = @"Tessera.PreviewOrder";
    order.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    order.adjustsFontForContentSizeCategory = YES;
    order.textColor = UIColor.secondaryLabelColor;
    order.numberOfLines = 0;
    order.text = [self draftSummary];

    for (UIView *view in @[title, subtitle, _card, order]) [content addArrangedSubview:view];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [content.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:12],
        [content.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-16],
        [content.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:16],
        [content.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-16],
        [content.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-32],
        [_card.heightAnchor constraintEqualToConstant:330],
    ]];
}

- (void)addWallpaper:(NSURL *)url alpha:(CGFloat)alpha toBackdrop:(UIView *)backdrop {
    if (!url || alpha <= 0) return;
    UIImage *image = TSPreviewThumbnail(url, 800);
    if (!image) return;
    UIImageView *wallpaper = [[UIImageView alloc] initWithFrame:backdrop.bounds];
    wallpaper.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    wallpaper.contentMode = UIViewContentModeScaleAspectFill;
    wallpaper.clipsToBounds = YES;
    wallpaper.image = image;
    wallpaper.alpha = alpha;
    [backdrop addSubview:wallpaper];
}

- (TSPreviewAppView *)viewForBundle:(NSString *)bundle name:(NSString *)name side:(CGFloat)side {
    TSPreviewAppView *view = [[TSPreviewAppView alloc] initWithSide:side];
    view.caption.text = name;
    UIImage *image = bundle ? [self iconForBundle:bundle name:name] : nil;
    [view showImage:image symbol:@"app"];
    [view setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return view;
}

- (UIImage *)iconForBundle:(NSString *)bundle name:(NSString *)name {
    if (!_iconsEnabled) return nil;
    TSIconRequest *request = [[TSIconRequest alloc] initWithBundleIdentifier:bundle
                                                                displayNames:@[name]
                                                         bundleDirectoryName:nil
                                                                   iconNames:@[]
                                                                        role:TSIconRoleHome
                                                                       idiom:TSDeviceIdiomPhone
                                                                presentation:TSIconPresentationSpringBoard
                                                                       scale:3
                                                                 logicalSize:CGSizeMake(60, 60)];
    TSIconMatch *match = [_store iconMatchForRequest:request];
    if (!match) return nil;
    CGImageRef image = TSCreateThemedIconForRequest(_store, request, NULL, CGSizeMake(180, 180), NULL, NULL);
    if (!image) image = TSCreateImageAtURL(match.URL);
    if (!image) return nil;
    UIImage *result = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
    return result;
}

- (UIImage *)folderImage {
    TSFolderOptions *generic = [_store folderOptionsForName:nil idiom:TSDeviceIdiomPhone scale:3];
    NSURL *url = generic.closedURL;
    if (!url) url = [_store folderOptionsForName:@"Extras" idiom:TSDeviceIdiomPhone scale:3].closedURL;
    return TSPreviewImageAtURL(url);
}

- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)apply {
    void (^handler)(void) = self.applyHandler;
    [self dismissViewControllerAnimated:YES completion:^{
        if (handler) handler();
    }];
}
@end
