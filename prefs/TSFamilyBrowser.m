// Family expansion is a second view of the same draft. The group's display order
// never determines rendering priority, including when a family's children straddle other packs.
#import "TSFamilyBrowser.h"
#import "../core/TSThemeFamily.h"
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>

static UIImage *TSFamilyThumbnail(NSURL *url, NSUInteger pixels) {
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

static NSString *TSCount(NSUInteger count, NSString *singular, NSString *plural) {
    return [NSString stringWithFormat:@"%lu %@", (unsigned long)count, count == 1 ? singular : plural];
}

@interface TSComponentDetails : UITableViewController
@property(nonatomic, strong) TSThemeComponent *component;
@property(nonatomic, copy) NSString *family;
@property(nonatomic) BOOL active;
@property(nonatomic) NSUInteger priority;
@end

@implementation TSComponentDetails {
    NSArray<NSArray<NSString *> *> *_details;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.accessibilityIdentifier = @"Tessera.ComponentDetail";
    TSTheme *theme = self.component.theme;
    self.title = theme.displayName ?: theme.name;
    UIBarButtonItem *done = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(closeDetails)];
    done.accessibilityIdentifier = @"Tessera.CloseDetail";
    self.navigationItem.rightBarButtonItem = done;
    self.tableView.allowsSelection = NO;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 156)];
    UIImageView *art = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"photo"]];
    art.contentMode = UIViewContentModeScaleAspectFit;
    art.tintColor = UIColor.tertiaryLabelColor;
    art.translatesAutoresizingMaskIntoConstraints = NO;
    art.isAccessibilityElement = YES;
    art.accessibilityLabel = @"Component preview";
    [header addSubview:art];
    [NSLayoutConstraint activateConstraints:@[[art.widthAnchor constraintEqualToConstant:124],
        [art.heightAnchor constraintEqualToConstant:124],
        [art.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [art.centerYAnchor constraintEqualToAnchor:header.centerYAnchor]]];
    self.tableView.tableHeaderView = header;
    NSURL *url = self.component.thumbnailURL;
    if (url) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *image = TSFamilyThumbnail(url, 384);
        if (image) dispatch_async(dispatch_get_main_queue(), ^{ art.image = image; });
    });
    NSMutableArray *details = [NSMutableArray arrayWithArray:@[
        @[@"Directory", [theme.URL lastPathComponent]], @[@"Family", self.family],
        @[@"Priority", [NSString stringWithFormat:@"%lu · %@", (unsigned long)self.priority,
                        self.active ? @"Enabled" : @"Off"]],
        @[@"Icons", [NSString stringWithFormat:@"%lu", (unsigned long)self.component.iconCount]],
        @[@"Categories", self.component.categories.count ? [self.component.categories componentsJoinedByString:@", "] : @"None"],
    ]];
    if (theme.author.length) [details addObject:@[@"Author", theme.author]];
    if (theme.version.length) [details addObject:@[@"Version", theme.version]];
    _details = [details copy];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _details.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    UIListContentConfiguration *content = [cell defaultContentConfiguration];
    content.text = _details[indexPath.row].firstObject;
    content.secondaryText = _details[indexPath.row].lastObject;
    content.secondaryTextProperties.numberOfLines = 0;
    cell.contentConfiguration = content;
    return cell;
}
- (void)closeDetails { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

@implementation TSFamilyBrowser {
    __weak UIViewController *_host;
    __weak UITableView *_table;
    void (^_selectionChanged)(void);
    NSArray<TSThemeFamily *> *_families;
    NSCountedSet<NSString *> *_familyLabels;
    NSDictionary<NSString *, TSThemeComponent *> *_components;
    NSDictionary<NSString *, TSThemeFamily *> *_owners;
    NSArray *_rows;
    NSMutableSet<NSString *> *_expanded;
    NSUInteger _generation;
    NSCache *_art;
    NSOperationQueue *_thumbnailQueue;
}

- (instancetype)initWithController:(UIViewController *)controller table:(UITableView *)table
                  selectionChanged:(void (^)(void))selectionChanged {
    if ((self = [super init])) {
        _host = controller;
        _table = table;
        _selectionChanged = [selectionChanged copy];
        _expanded = [NSMutableSet set];
        _art = [NSCache new];
        _art.totalCostLimit = 4 * 1024 * 1024;
        _thumbnailQueue = [NSOperationQueue new];
        _thumbnailQueue.maxConcurrentOperationCount = 2;
        _thumbnailQueue.qualityOfService = NSQualityOfServiceUserInitiated;
    }
    return self;
}

- (void)dealloc { [_thumbnailQueue cancelAllOperations]; }

- (void)loadThemes:(NSArray<TSTheme *> *)themes {
    NSUInteger generation = ++_generation;
    [_thumbnailQueue cancelAllOperations];
    [_art removeAllObjects];
    _families = nil;
    _components = nil;
    _owners = nil;
    _rows = nil;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *families = TSThemeFamilies(themes);
        NSMutableDictionary *components = [NSMutableDictionary dictionary], *owners = [NSMutableDictionary dictionary];
        NSCountedSet *labels = [NSCountedSet set];
        for (TSThemeFamily *family in families) {
            [labels addObject:family.name];
            for (TSThemeComponent *component in family.components) {
                components[component.theme.name] = component;
                owners[component.theme.name] = family;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) owner = weakSelf;
            if (!owner || owner->_generation != generation) return;
            owner->_families = families;
            owner->_familyLabels = labels;
            owner->_components = components;
            owner->_owners = owners;
            [owner rebuildRows];
            [owner->_table reloadData];
        });
    });
}

- (void)rebuildRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (TSThemeFamily *family in _families) {
        [rows addObject:family];
        if ([_expanded containsObject:family.identifier]) [rows addObjectsFromArray:family.components];
    }
    _rows = [rows copy];
}

- (NSInteger)numberOfRows { return MAX(1, (NSInteger)_rows.count); }

- (void)setThumbnail:(NSURL *)url onCell:(UITableViewCell *)cell content:(UIListContentConfiguration *)content
              family:(BOOL)family {
    static char thumbnailKey;
    NSString *key = url ? [NSString stringWithFormat:@"%lu:%@", (unsigned long)_generation, url.path] : nil;
    objc_setAssociatedObject(cell, &thumbnailKey, key, OBJC_ASSOCIATION_COPY_NONATOMIC);
    UIImage *image = key ? [_art objectForKey:key] : nil;
    content.image = image ?: [UIImage systemImageNamed:family ? @"square.stack.3d.up" : @"photo"];
    content.imageProperties.maximumSize = CGSizeMake(38, 38);
    content.imageProperties.reservedLayoutSize = CGSizeMake(38, 38);
    cell.contentConfiguration = content;
    if (!key || image) return;
    NSCache *cache = _art;
    __weak UITableViewCell *weakCell = cell;
    [_thumbnailQueue addOperationWithBlock:^{
        UIImage *thumb = TSFamilyThumbnail(url, 114);
        if (!thumb) return;
        [cache setObject:thumb forKey:key cost:114 * 114 * 4];
        dispatch_async(dispatch_get_main_queue(), ^{
            UITableViewCell *target = weakCell;
            if (![objc_getAssociatedObject(target, &thumbnailKey) isEqual:key]) return;
            UIListContentConfiguration *current = (UIListContentConfiguration *)target.contentConfiguration;
            current.image = thumb;
            target.contentConfiguration = current;
        });
    }];
}

- (void)installDetailsAction:(UITableViewCell *)cell name:(NSString *)name {
    __weak typeof(self) owner = self;
    cell.accessibilityCustomActions = @[[[UIAccessibilityCustomAction alloc] initWithName:@"Component details"
        actionHandler:^BOOL(__unused UIAccessibilityCustomAction *action) { [owner showDetailsForName:name]; return YES; }]];
}

- (void)decoratePriorityCell:(UITableViewCell *)cell name:(NSString *)name {
    TSThemeComponent *component = _components[name];
    UIListContentConfiguration *content = (UIListContentConfiguration *)cell.contentConfiguration;
    [self setThumbnail:component.thumbnailURL onCell:cell content:content family:NO];
    [self installDetailsAction:cell name:name];
}

- (UITableViewCell *)cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!_rows.count) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.textLabel.text = _families ? @"No themes installed" : @"Loading theme families…";
        cell.textLabel.textColor = UIColor.secondaryLabelColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    id row = _rows[indexPath.row];
    BOOL group = [row isKindOfClass:TSThemeFamily.class];
    NSString *reuse = group ? @"Family" : @"FamilyComponent";
    UITableViewCell *cell = [_table dequeueReusableCellWithIdentifier:reuse] ?: [[UITableViewCell alloc]
        initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    UIListContentConfiguration *content = [cell defaultContentConfiguration];
    UISwitch *toggle = [UISwitch new];
    NSURL *thumb = nil;
    NSSet *active = [NSSet setWithArray:self.selection.activeNames];
    if (group) {
        TSThemeFamily *family = row;
        NSUInteger enabled = 0, icons = 0;
        NSMutableSet *categories = [NSMutableSet set];
        for (TSThemeComponent *component in family.components) {
            enabled += [active containsObject:component.theme.name];
            icons += component.iconCount;
            [categories addObjectsFromArray:component.categories];
            if (!thumb) thumb = component.thumbnailURL;
        }
        BOOL expanded = [_expanded containsObject:family.identifier];
        content.text = family.name;
        content.secondaryText = [NSString stringWithFormat:@"%lu of %lu enabled · %@ · %@",
            (unsigned long)enabled, (unsigned long)family.components.count,
            TSCount(icons, @"icon", @"icons"), TSCount(categories.count, @"category", @"categories")];
        if ([_familyLabels countForObject:family.name] > 1) {
            content.secondaryText = [NSString stringWithFormat:@"%@ · %@", family.components.firstObject.theme.name,
                                     content.secondaryText];
        }
        cell.accessibilityIdentifier = [@"Tessera.Family." stringByAppendingString:family.identifier];
        cell.accessibilityHint = expanded ? @"Collapse components" : @"Expand components";
        toggle.on = enabled == family.components.count;
        toggle.accessibilityLabel = [@"Enable all in " stringByAppendingString:family.name];
        toggle.accessibilityIdentifier = [@"Tessera.FamilyToggle." stringByAppendingString:family.identifier];
        [toggle addTarget:self action:@selector(groupToggled:) forControlEvents:UIControlEventValueChanged];
        UIImageView *arrow = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:expanded ? @"chevron.down" : @"chevron.forward"]];
        arrow.tintColor = UIColor.tertiaryLabelColor;
        arrow.contentMode = UIViewContentModeScaleAspectFit;
        UIStackView *controls = [[UIStackView alloc] initWithArrangedSubviews:@[toggle, arrow]];
        controls.frame = CGRectMake(0, 0, 75, 32);
        controls.spacing = 8;
        controls.alignment = UIStackViewAlignmentCenter;
        cell.accessoryView = controls;
    } else {
        TSThemeComponent *component = row;
        NSString *name = component.theme.name;
        content.text = component.theme.displayName ?: name;
        content.secondaryText = [NSString stringWithFormat:@"%@ · %@", name, TSCount(component.iconCount, @"icon", @"icons")];
        thumb = component.thumbnailURL;
        cell.indentationLevel = 1;
        cell.accessibilityIdentifier = [@"Tessera.Component." stringByAppendingString:name];
        cell.accessibilityHint = @"Show component details";
        toggle.on = [active containsObject:name];
        toggle.accessibilityLabel = content.text;
        toggle.accessibilityIdentifier = name;
        [toggle addTarget:self action:@selector(componentToggled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        [self installDetailsAction:cell name:name];
    }
    [self setThumbnail:thumb onCell:cell content:content family:group];
    return cell;
}

- (void)componentToggled:(UISwitch *)toggle {
    [self.selection setActive:toggle.on forName:toggle.accessibilityIdentifier];
    _selectionChanged();
    [_table reloadData];
}

- (void)groupToggled:(UISwitch *)toggle {
    NSString *identifier = [toggle.accessibilityIdentifier substringFromIndex:[@"Tessera.FamilyToggle." length]];
    for (TSThemeFamily *family in _families) {
        if (![family.identifier isEqual:identifier]) continue;
        for (TSThemeComponent *child in family.components) [self.selection setActive:toggle.on forName:child.theme.name];
        _selectionChanged();
        [_table reloadData];
        break;
    }
}

- (void)selectRow:(NSInteger)index {
    if ((NSUInteger)index >= _rows.count) return;
    id row = _rows[index];
    if ([row isKindOfClass:TSThemeFamily.class]) {
        TSThemeFamily *family = row;
        if ([_expanded containsObject:family.identifier]) [_expanded removeObject:family.identifier];
        else [_expanded addObject:family.identifier];
        [self rebuildRows];
        [_table reloadData];
    } else {
        [self showDetailsForName:((TSThemeComponent *)row).theme.name];
    }
}

- (void)showDetailsForName:(NSString *)name {
    TSThemeComponent *component = _components[name];
    if (!component || _host.presentedViewController) return;
    TSComponentDetails *details = [[TSComponentDetails alloc] initWithStyle:UITableViewStyleInsetGrouped];
    details.component = component;
    details.active = [self.selection.activeNames containsObject:name];
    details.priority = [self.selection.order indexOfObject:name] + 1;
    details.family = _owners[name].name;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:details];
    [_host presentViewController:nav animated:YES completion:nil];
}
@end
