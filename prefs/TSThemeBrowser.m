#import "TSThemeBrowser.h"
#import "TSSelectionPreview.h"
#import "../core/TSThemeFamily.h"
#import <objc/runtime.h>

@interface TSThemeDetails : UITableViewController
@property(nonatomic, strong) TSTheme *theme;
@property(nonatomic, strong) TSSelection *selection;
@property(nonatomic, copy) NSArray<NSString *> *keys;
@property(nonatomic, copy) NSArray<NSArray<NSString *> *> *metadata;
@property(nonatomic, copy) void (^selectionChanged)(void);
@end

@implementation TSThemeDetails
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.theme.displayName ?: self.theme.name;
    self.view.accessibilityIdentifier = @"Tessera.ThemeArtwork";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(done)];
    self.tableView.allowsSelection = NO;
}
- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.metadata.count ? 2 : 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section ? self.metadata.count : self.keys.count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section ? @"Theme Details" : @"Artwork";
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section) return nil;
    if (!self.keys) return @"Reading theme artwork…";
    if (!self.keys.count) return @"No supported artwork found.";
    return @"Tap Done to return to Themes, then Apply to save.";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.textLabel.text = self.metadata[path.row][0];
        cell.detailTextLabel.text = self.metadata[path.row][1];
        return cell;
    }
    NSString *key = self.keys[path.row];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Artwork"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"Artwork"];
        UISwitch *toggle = [UISwitch new];
        [toggle addTarget:self action:@selector(toggleArtwork:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
    }
    UISwitch *toggle = (UISwitch *)cell.accessoryView;
    toggle.accessibilityIdentifier = key;
    toggle.accessibilityLabel = TSArtworkTitle(key);
    toggle.on = [self.selection artworkEnabledForKey:key theme:self.theme.name];
    toggle.enabled = !TSIconSubcategory(key) || [self.selection artworkEnabledForKey:TSAppIconsEnabledKey theme:self.theme.name];
    cell.indentationLevel = TSIconSubcategory(key) ? 1 : 0;
    cell.textLabel.text = toggle.accessibilityLabel;
    cell.textLabel.enabled = toggle.enabled;
    return cell;
}
- (void)toggleArtwork:(UISwitch *)toggle {
    [self.selection setArtworkEnabled:toggle.on forKey:toggle.accessibilityIdentifier theme:self.theme.name];
    self.selectionChanged();
    if ([toggle.accessibilityIdentifier isEqual:TSAppIconsEnabledKey]) [self.tableView reloadData];
}
@end

@implementation TSThemeBrowser {
    __weak UIViewController *_host;
    __weak UITableView *_table;
    __weak TSThemeDetails *_details;
    void (^_selectionChanged)(void);
    NSDictionary<NSString *, TSThemeComponent *> *_components;
    NSDictionary<NSString *, TSThemeFamily *> *_owners;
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
        _art = [NSCache new];
        _art.totalCostLimit = 4 * 1024 * 1024;
        _thumbnailQueue = [NSOperationQueue new];
        _thumbnailQueue.maxConcurrentOperationCount = 2;
        _thumbnailQueue.qualityOfService = NSQualityOfServiceUserInitiated;
    }
    return self;
}

- (void)dealloc { [_thumbnailQueue cancelAllOperations]; }

- (void)setSelection:(TSSelection *)selection {
    _selection = selection;
    TSThemeDetails *details = _details;
    if (!details) return;
    if (![selection.order containsObject:details.theme.name]) { [details done]; return; }
    details.selection = selection;
    [details.tableView reloadData];
}

- (void)loadThemes:(NSArray<TSTheme *> *)themes {
    NSUInteger generation = ++_generation;
    [_thumbnailQueue cancelAllOperations];
    [_art removeAllObjects];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableDictionary *components = [NSMutableDictionary dictionary], *owners = [NSMutableDictionary dictionary];
        for (TSThemeFamily *family in TSThemeFamilies(themes)) {
            for (TSThemeComponent *component in family.components) {
                components[component.theme.name] = component;
                owners[component.theme.name] = family;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != self->_generation) return;
            self->_components = components;
            self->_owners = owners;
            [self updateMetadata:self->_details];
            [self->_table reloadData];
        });
    });
}

- (void)setThumbnail:(NSURL *)url onCell:(UITableViewCell *)cell content:(UIListContentConfiguration *)content {
    static char thumbnailKey;
    NSString *key = url ? [NSString stringWithFormat:@"%lu:%@", (unsigned long)_generation, url.path] : nil;
    objc_setAssociatedObject(cell, &thumbnailKey, key, OBJC_ASSOCIATION_COPY_NONATOMIC);
    UIImage *image = key ? [_art objectForKey:key] : nil;
    content.image = image ?: [UIImage systemImageNamed:@"photo"];
    content.imageProperties.maximumSize = CGSizeMake(38, 38);
    content.imageProperties.reservedLayoutSize = CGSizeMake(38, 38);
    cell.contentConfiguration = content;
    if (!key || image) return;
    NSCache *cache = _art;
    __weak UITableViewCell *weakCell = cell;
    [_thumbnailQueue addOperationWithBlock:^{
        UIImage *thumb = TSPreviewThumbnail(url, 114);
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

- (void)decorateCell:(UITableViewCell *)cell name:(NSString *)name {
    [self setThumbnail:_components[name].thumbnailURL onCell:cell content:(UIListContentConfiguration *)cell.contentConfiguration];
}

- (void)updateMetadata:(TSThemeDetails *)details {
    if (!details) return;
    TSTheme *theme = details.theme;
    TSThemeComponent *component = _components[theme.name];
    NSMutableArray *rows = [NSMutableArray arrayWithObject:@[@"Directory", theme.URL.lastPathComponent]];
    TSThemeFamily *family = _owners[theme.name];
    if (family.components.count > 1) [rows addObject:@[@"Family", family.name]];
    if (component.iconCount) [rows addObject:@[@"Icons", @(component.iconCount).stringValue]];
    if (theme.author.length) [rows addObject:@[@"Author", theme.author]];
    if (theme.version.length) [rows addObject:@[@"Version", theme.version]];
    details.metadata = rows;
    if (details.isViewLoaded) [details.tableView reloadData];
}

- (void)showTheme:(TSTheme *)theme {
    if (!theme || _host.presentedViewController) return;
    TSThemeDetails *details = [[TSThemeDetails alloc] initWithStyle:UITableViewStyleInsetGrouped];
    details.theme = theme;
    details.selection = _selection;
    details.selectionChanged = _selectionChanged;
    _details = details;
    [self updateMetadata:details];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *keys = TSDetectedArtwork(theme);
        dispatch_async(dispatch_get_main_queue(), ^{
            details.keys = keys;
            [details.tableView reloadData];
        });
    });
    [_host presentViewController:[[UINavigationController alloc] initWithRootViewController:details] animated:YES completion:nil];
}
@end
