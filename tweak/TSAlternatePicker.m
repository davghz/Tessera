// A target keeps a theme directory and relative filename, or an owned square PNG.
// Files from the system photo picker are temporary and never enter preferences.
#import "TSAlternatePicker.h"
#import "TSTweak.h"
#import "../core/TSIconSelection.h"
#import <ImageIO/ImageIO.h>
#import <PhotosUI/PhotosUI.h>
#import <notify.h>

static id TSPickerObject(id receiver, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (!TSMethodMatches(receiver, selector, "@16@0:8")) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(receiver, selector);
}

static NSString *TSPickerString(id receiver, NSString *name) {
    id value = TSPickerObject(receiver, name);
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static BOOL TSPickerFlag(id receiver, NSString *name, BOOL fallback) {
    SEL selector = NSSelectorFromString(name);
    if (!TSMethodMatches(receiver, selector, "B16@0:8")) return fallback;
    return ((BOOL (*)(id, SEL))objc_msgSend)(receiver, selector);
}

NSString *TSAlternateTarget(id icon) {
    if (TSPickerFlag(icon, @"isPlaceholder", YES) || TSPickerFlag(icon, @"hasApplicationPlaceholder", YES)) return nil;
    if (TSPickerFlag(icon, @"isBookmarkIcon", NO)) {
        NSString *leaf = TSPickerString(icon, @"leafIdentifier");
        return leaf ? [@"webclip:" stringByAppendingString:leaf] : nil;
    }
    if (!TSPickerFlag(icon, @"isApplicationIcon", NO)) return nil;
    return TSPickerString(icon, @"applicationBundleID") ?: TSPickerString(icon, @"leafIdentifier");
}

// Decode only a bounded, oriented preview, including when a user selects a large camera image.
static UIImage *TSPickerPreview(NSURL *url, NSUInteger pixels) {
    if (!url) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) return nil;
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                              (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                              (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(pixels),
                              (__bridge NSString *)kCGImageSourceShouldCacheImmediately: @YES};
    CGImageRef thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!thumbnail) return nil;
    UIImage *image = [UIImage imageWithCGImage:thumbnail];
    CGImageRelease(thumbnail);
    return image;
}

@interface TSSquareCropController : UIViewController <UIScrollViewDelegate>
@property(nonatomic, strong) UIImage *image;
@property(nonatomic, copy) void (^completion)(UIImage *);
@end

@implementation TSSquareCropController {
    UIScrollView *_viewport;
    UIImageView *_art;
    CGFloat _side;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Crop Photo";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.prompt = @"Pinch to zoom and drag to position";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Use Crop"
        style:UIBarButtonItemStyleDone target:self action:@selector(useCrop)];
    _viewport = [UIScrollView new];
    _viewport.delegate = self;
    _viewport.showsHorizontalScrollIndicator = NO;
    _viewport.showsVerticalScrollIndicator = NO;
    _viewport.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _viewport.backgroundColor = UIColor.secondarySystemFillColor;
    _art = [[UIImageView alloc] initWithImage:self.image];
    [_viewport addSubview:_art];
    [self.view addSubview:_viewport];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect safe = self.view.safeAreaLayoutGuide.layoutFrame;
    CGFloat side = floor(MIN(safe.size.width, safe.size.height));
    _viewport.frame = CGRectMake(CGRectGetMidX(safe) - side / 2, CGRectGetMidY(safe) - side / 2, side, side);
    if (_side == side || side <= 0) return;
    _side = side;
    CGSize size = self.image.size;
    _viewport.maximumZoomScale = MAX(_viewport.maximumZoomScale, 1);
    _viewport.minimumZoomScale = MIN(_viewport.minimumZoomScale, 1);
    _viewport.zoomScale = 1;
    _art.frame = (CGRect){CGPointZero, size};
    _viewport.contentSize = size;
    CGFloat fit = MAX(side / size.width, side / size.height);
    _viewport.maximumZoomScale = MAX(1, fit * 8);
    _viewport.minimumZoomScale = fit;
    _viewport.zoomScale = fit;
    _viewport.contentOffset = CGPointMake((_viewport.contentSize.width - side) / 2,
                                          (_viewport.contentSize.height - side) / 2);
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView { return _art; }

- (void)useCrop {
    if (_side <= 0 || !_art.image) return;
    // Draw the source alone. Rasterizing the scroll view would flatten transparent pixels.
    CGRect source = [_art convertRect:_viewport.bounds fromView:_viewport];
    CGFloat scale = 360 / source.size.width;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 1;
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(360, 360) format:format];
    UIImage *square = [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        [self.image drawInRect:CGRectMake(-source.origin.x * scale, -source.origin.y * scale,
                                          self.image.size.width * scale, self.image.size.height * scale)];
    }];
    self.completion(square);
    [self.navigationController popViewControllerAnimated:YES];
}
@end

static NSDictionary *TSReadAlternates(void) {
    CFStringRef domain = (__bridge CFStringRef)TSPreferencesDomain;
    CFPreferencesAppSynchronize(domain);
    id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)TSIconOverridesKey, domain));
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

typedef NS_ENUM(NSInteger, TSPickerSection) {
    TSPickerActions, TSPickerClear, TSPickerSuggested, TSPickerAll, TSPickerSectionCount
};

@interface TSAlternatePickerController : UITableViewController <UISearchBarDelegate, PHPickerViewControllerDelegate>
@property(nonatomic, copy) NSString *targetIdentifier;
@property(nonatomic, copy) NSString *targetName;
@end

@implementation TSAlternatePickerController {
    NSArray<TSTheme *> *_themes;
    NSArray<NSDictionary *> *_catalog;
    NSArray<NSDictionary *> *_suggested;
    NSArray<NSDictionary *> *_visible;
    NSDictionary *_initial;
    NSDictionary *_selected;
    UIImage *_cropped;
    UISearchBar *_search;
    NSCache *_previews;
    NSOperationQueue *_previewQueue;
    BOOL _clearAll;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.targetName;
    self.navigationItem.prompt = @"Alternate Icon";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
        target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Apply"
        style:UIBarButtonItemStyleDone target:self action:@selector(apply)];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _search = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 52)];
    _search.placeholder = @"Search icon names and themes";
    _search.delegate = self;
    self.tableView.tableHeaderView = _search;
    _previews = [NSCache new];
    _previews.totalCostLimit = 4 * 1024 * 1024;
    _previewQueue = [NSOperationQueue new];
    _previewQueue.maxConcurrentOperationCount = 2;
    _previewQueue.qualityOfService = NSQualityOfServiceUserInitiated;
    _initial = TSReadAlternates();
    _selected = [_initial[self.targetIdentifier] isKindOfClass:NSDictionary.class] ? _initial[self.targetIdentifier] : nil;
    [self refreshSelection];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *themes = TSStore().installedThemes;
        NSArray *catalog = TSCatalogIconChoices(themes);
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf setCatalog:catalog themes:themes]; });
    });
}

- (void)dealloc { [_previewQueue cancelAllOperations]; }

- (void)setCatalog:(NSArray *)catalog themes:(NSArray *)themes {
    _themes = themes;
    _catalog = catalog;
    NSMutableArray *suggested = [NSMutableArray array];
    for (NSDictionary *entry in catalog) {
        NSString *name = [entry[@"Path"] lastPathComponent];
        if ([name localizedCaseInsensitiveContainsString:self.targetIdentifier] ||
            (self.targetName.length && [name localizedCaseInsensitiveContainsString:self.targetName]))
            [suggested addObject:entry];
    }
    _suggested = suggested;
    [self searchBar:_search textDidChange:_search.text];
}

- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)query {
    if (query.length) {
        _visible = [_catalog filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *entry, __unused NSDictionary *bindings) {
            return [entry[@"Path"] localizedCaseInsensitiveContainsString:query] ||
                   [entry[@"Theme"] localizedCaseInsensitiveContainsString:query];
        }]];
    } else {
        _visible = _catalog;
    }
    [self.tableView reloadData];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)bar { [bar resignFirstResponder]; }

- (void)refreshSelection {
    id previous = _initial[self.targetIdentifier];
    self.navigationItem.rightBarButtonItem.enabled = _clearAll || _cropped || !((_selected == previous) || [_selected isEqual:previous]);
    [self.tableView reloadData];
}

- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Alternate Icon" message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)apply {
    NSDictionary *current = TSReadAlternates();
    id now = current[self.targetIdentifier], before = _initial[self.targetIdentifier];
    if ((_clearAll && ![current isEqual:_initial]) || (now != before && ![now isEqual:before])) {
        _initial = current;
        _selected = [now isKindOfClass:NSDictionary.class] ? now : nil;
        _cropped = nil;
        _clearAll = NO;
        [self refreshSelection];
        [self message:@"The saved icons changed while the picker was open. Review the current selection."];
        return;
    }
    NSDictionary *choice = _selected;
    NSURL *newFile = nil;
    if (_cropped) {
        NSURL *root = TSIconPhotoRoot();
        NSString *file = [NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"png"];
        newFile = [root URLByAppendingPathComponent:file];
        NSData *png = UIImagePNGRepresentation(_cropped);
        if (!png || ![NSFileManager.defaultManager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:nil] ||
            ![png writeToURL:newFile options:NSDataWritingAtomic error:nil]) {
            [self message:@"The cropped photo could not be saved."];
            return;
        }
        choice = @{@"Kind": @"photo", @"File": file};
    } else if ([choice[@"Kind"] isEqual:@"theme"] && !TSIconChoiceURL(choice, _themes, TSIconPhotoRoot())) {
        [self message:@"This icon is no longer installed. Choose another icon."];
        return;
    }
    NSMutableDictionary *updated = _clearAll ? [NSMutableDictionary dictionary] : current.mutableCopy;
    if (choice && !_clearAll) updated[self.targetIdentifier] = choice;
    else [updated removeObjectForKey:self.targetIdentifier];
    CFStringRef domain = (__bridge CFStringRef)TSPreferencesDomain;
    CFPreferencesSetAppValue((__bridge CFStringRef)TSIconOverridesKey, updated.count ? (__bridge CFDictionaryRef)updated : NULL, domain);
    if (!CFPreferencesAppSynchronize(domain)) {
        // Discard the pending CFPreferences value as well as the unreferenced photo.
        CFPreferencesSetAppValue((__bridge CFStringRef)TSIconOverridesKey, current.count ? (__bridge CFDictionaryRef)current : NULL, domain);
        CFPreferencesAppSynchronize(domain);
        if (newFile) [NSFileManager.defaultManager removeItemAtURL:newFile error:nil];
        [self message:@"The alternate icon selection could not be saved."];
        return;
    }
    notify_post(TSThemesChangedNotification.UTF8String);
    NSMutableSet *remainingFiles = [NSMutableSet set];
    for (id entry in updated.allValues) {
        if ([entry isKindOfClass:NSDictionary.class] && [entry[@"Kind"] isEqual:@"photo"] &&
            [entry[@"File"] isKindOfClass:NSString.class]) [remainingFiles addObject:entry[@"File"]];
    }
    for (id entry in current.allValues) {
        if (![entry isKindOfClass:NSDictionary.class] || ![entry[@"Kind"] isEqual:@"photo"]) continue;
        NSURL *file = TSIconChoiceURL(entry, @[], TSIconPhotoRoot());
        if (file && ![remainingFiles containsObject:entry[@"File"]])
            [NSFileManager.defaultManager removeItemAtURL:[TSIconPhotoRoot() URLByAppendingPathComponent:entry[@"File"]] error:nil];
    }
    [self cancel];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return TSPickerSectionCount; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case TSPickerActions: return _search.text.length ? 0 : 3;
        case TSPickerSuggested: return _search.text.length ? 0 : _suggested.count;
        case TSPickerAll: return MAX(1, (NSInteger)_visible.count);
        default: return !_search.text.length && _initial.count ? 1 : 0;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == TSPickerSuggested && !_search.text.length && _suggested.count) return @"For this app";
    if (section == TSPickerAll) return @"Installed icons";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static char choiceKey;
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Icon"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"Icon"];
    UIListContentConfiguration *content = [cell defaultContentConfiguration];
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    objc_setAssociatedObject(cell, &choiceKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL checked = NO;
    if (indexPath.section == TSPickerActions) {
        content.text = @[@"Follow Theme Order", @"Use Original Icon", @"Choose Photo…"][indexPath.row];
        content.image = [UIImage systemImageNamed:@[@"square.3.layers.3d", @"app", @"photo"][indexPath.row]];
        if (indexPath.row == 2 && (_cropped || [_selected[@"Kind"] isEqual:@"photo"])) {
            content.image = _cropped ?: TSPickerPreview(TSIconChoiceURL(_selected, @[], TSIconPhotoRoot()), 84) ?: content.image;
            checked = YES;
        } else if (indexPath.row == 1) {
            checked = [_selected[@"Kind"] isEqual:@"original"];
        } else if (indexPath.row == 0) {
            checked = !_clearAll && !_selected && !_cropped;
        }
    } else if (indexPath.section == TSPickerClear) {
        content.text = @"Clear All App Overrides";
        content.textProperties.color = UIColor.systemRedColor;
        checked = _clearAll;
    } else if (indexPath.section == TSPickerAll && !_visible.count) {
        content.text = _catalog ? @"No matching icons" : @"Loading icons…";
        content.textProperties.color = UIColor.secondaryLabelColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        NSDictionary *entry = (indexPath.section == TSPickerSuggested ? _suggested : _visible)[indexPath.row];
        content.text = [entry[@"Path"] lastPathComponent];
        content.secondaryText = entry[@"Theme"];
        checked = [entry isEqual:_selected];
        NSString *key = [entry[@"Theme"] stringByAppendingPathComponent:entry[@"Path"]];
        objc_setAssociatedObject(cell, &choiceKey, key, OBJC_ASSOCIATION_COPY_NONATOMIC);
        UIImage *cached = [_previews objectForKey:key];
        content.image = cached ?: [UIImage systemImageNamed:@"photo"];
        if (!cached) {
            NSArray *themes = _themes;
            NSCache *cache = _previews;
            __weak UITableViewCell *weakCell = cell;
            [_previewQueue addOperationWithBlock:^{
                UIImage *art = TSPickerPreview(TSIconChoiceURL(entry, themes, TSIconPhotoRoot()), 96);
                if (!art) return;
                [cache setObject:art forKey:key cost:96 * 96 * 4];
                dispatch_async(dispatch_get_main_queue(), ^{
                    UITableViewCell *target = weakCell;
                    if (![objc_getAssociatedObject(target, &choiceKey) isEqual:key]) return;
                    UIListContentConfiguration *current = (UIListContentConfiguration *)target.contentConfiguration;
                    current.image = art;
                    target.contentConfiguration = current;
                });
            }];
        }
    }
    content.imageProperties.maximumSize = CGSizeMake(36, 36);
    content.imageProperties.reservedLayoutSize = CGSizeMake(36, 36);
    cell.contentConfiguration = content;
    if (checked) cell.accessoryType = UITableViewCellAccessoryCheckmark;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [_search resignFirstResponder];
    if (indexPath.section == TSPickerClear) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Clear all app overrides?"
            message:@"Applying this change will return every app to the theme order." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Clear All" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
            self->_clearAll = YES;
            self->_cropped = nil;
            self->_selected = nil;
            [self refreshSelection];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    if (indexPath.section == TSPickerActions && indexPath.row == 2) {
        PHPickerConfiguration *config = [PHPickerConfiguration new];
        config.filter = PHPickerFilter.imagesFilter;
        config.preferredAssetRepresentationMode = PHPickerConfigurationAssetRepresentationModeCurrent;
        PHPickerViewController *photos = [[PHPickerViewController alloc] initWithConfiguration:config];
        photos.delegate = self;
        [self presentViewController:photos animated:YES completion:nil];
        return;
    }
    if (indexPath.section == TSPickerAll && !_visible.count) return;
    _clearAll = NO;
    _cropped = nil;
    if (indexPath.section == TSPickerActions)
        _selected = indexPath.row == 1 ? @{@"Kind": @"original"} : nil;
    else _selected = (indexPath.section == TSPickerSuggested ? _suggested : _visible)[indexPath.row];
    [self refreshSelection];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    NSItemProvider *provider = results.firstObject.itemProvider;
    [picker dismissViewControllerAnimated:YES completion:^{
        if (!provider) return;
        self.view.userInteractionEnabled = NO;
        [provider loadFileRepresentationForTypeIdentifier:@"public.image" completionHandler:^(NSURL *url, __unused NSError *error) {
            UIImage *image = TSPickerPreview(url, 2048);
            dispatch_async(dispatch_get_main_queue(), ^{
                self.view.userInteractionEnabled = YES;
                if (!self.view.window || self.navigationController.topViewController != self) return;
                if (!image) { [self message:@"The selected photo could not be opened."]; return; }
                TSSquareCropController *crop = [TSSquareCropController new];
                crop.image = image;
                __weak typeof(self) weakSelf = self;
                crop.completion = ^(UIImage *square) {
                    typeof(self) owner = weakSelf;
                    if (!owner) return;
                    owner->_clearAll = NO;
                    owner->_cropped = square;
                    owner->_selected = nil;
                    [owner refreshSelection];
                };
                [self.navigationController pushViewController:crop animated:YES];
            });
        }];
    }];
}
@end

@interface TSAlternateGestureHandler : NSObject <UIGestureRecognizerDelegate>
@end

@implementation TSAlternateGestureHandler
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    if (!TSAppIconsEnabled() || !TSPickerFlag(gesture.view, @"isEditing", NO)) return NO;
    for (UIView *view = touch.view; view && view != gesture.view; view = view.superview)
        if ([view isKindOfClass:UIControl.class]) return NO;
    return TSAlternateTarget(TSPickerObject(gesture.view, @"icon")) != nil;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return other.view == gesture.view && [other isKindOfClass:UITapGestureRecognizer.class] &&
           ((UITapGestureRecognizer *)other).numberOfTapsRequired == 1 && TSPickerFlag(gesture.view, @"isEditing", NO);
}

- (void)doubleTap:(UITapGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded || !TSAppIconsEnabled() || !TSPickerFlag(gesture.view, @"isEditing", NO)) return;
    id icon = TSPickerObject(gesture.view, @"icon");
    NSString *target = TSAlternateTarget(icon);
    UIViewController *presenter = gesture.view.window.rootViewController;
    while (presenter.presentedViewController) presenter = presenter.presentedViewController;
    if (!target || !presenter || presenter.isBeingDismissed) return;
    TSAlternatePickerController *picker = [[TSAlternatePickerController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    picker.targetIdentifier = target;
    picker.targetName = TSPickerString(icon, @"displayName") ?: target;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [presenter presentViewController:nav animated:YES completion:nil];
}
@end

static TSAlternateGestureHandler *gAlternateHandler;
static char gAlternateGestureKey;
static void (*gIconDidMove)(UIView *, SEL);
static void TSAlternateDidMove(UIView *view, SEL selector) {
    gIconDidMove(view, selector);
    if (!view.window || objc_getAssociatedObject(view, &gAlternateGestureKey)) return;
    UITapGestureRecognizer *gesture = [[UITapGestureRecognizer alloc] initWithTarget:gAlternateHandler action:@selector(doubleTap:)];
    gesture.delegate = gAlternateHandler;
    gesture.numberOfTapsRequired = 2;
    gesture.delaysTouchesBegan = NO;
    gesture.delaysTouchesEnded = NO;
    [view addGestureRecognizer:gesture];
    objc_setAssociatedObject(view, &gAlternateGestureKey, gesture, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void TSAlternatePickerInstall(void) {
    gAlternateHandler = [TSAlternateGestureHandler new];
    TSHookChecked(NSClassFromString(@"SBIconView"), @selector(didMoveToWindow), "v16@0:8",
                  (IMP)TSAlternateDidMove, (IMP *)&gIconDidMove);
}
