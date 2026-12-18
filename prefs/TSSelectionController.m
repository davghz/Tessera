// The visible order includes every installed component, even when its switch is off.
// Only the model's Apply writes the renderer's preferences and posts a generation.
#import "TSSelectionController.h"
#import "TSThemeBrowser.h"
#import "TSSelectionPreview.h"
#import "../core/TSSelection.h"
#import <notify.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <string.h>

// The refresh artwork is a raster in UIKitCore/Artwork.bundle on 19G82.
static UIImage *TSApplyGlyph(UITraitCollection *traits) {
    SEL selector = NSSelectorFromString(@"_kitImageNamed:withTrait:");
    Method method = class_getClassMethod(UIImage.class, selector);
    const char *types = method ? method_getTypeEncoding(method) : NULL;
    if (types && !strcmp(types, "@32@0:8@16@24")) {
        UIImage *glyph = ((id (*)(id, SEL, id, id))objc_msgSend)(UIImage.class, selector, @"UIButtonBarRefresh", traits);
        if (glyph) return [glyph imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    return [UIImage systemImageNamed:@"arrow.clockwise"];
}

typedef NS_ENUM(NSInteger, TSSelectionSection) { TSSectionEngine, TSSectionPriority, TSSectionCount };

@implementation TSSelectionController {
    TSThemeBrowser *_browser;
    TSSelection *_selection;
    NSArray<NSString *> *_installedIDs;
    NSDictionary<NSString *, TSTheme *> *_themes;
    UILabel *_status;
    UIButton *_preview;
    UIButton *_apply;
    UIButton *_cancel;
    int _observation;
    BOOL _observing;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    _tableView.translatesAutoresizingMaskIntoConstraints = NO;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.editing = YES;
    _tableView.allowsSelectionDuringEditing = YES;
    [self.view addSubview:_tableView];

    __weak typeof(self) weakSelf = self;
    _browser = [[TSThemeBrowser alloc] initWithController:self table:_tableView selectionChanged:^{ [weakSelf updateStatus:nil]; }];
    _status = [UILabel new];
    _status.accessibilityIdentifier = @"Tessera.Status";
    _status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _status.adjustsFontForContentSizeCategory = YES;
    _status.textColor = UIColor.secondaryLabelColor;
    _status.numberOfLines = 0;
    [_status setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [_status setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    _preview = [UIButton buttonWithType:UIButtonTypeSystem];
    _preview.accessibilityIdentifier = @"Tessera.Preview";
    [_preview setTitle:@"Preview" forState:UIControlStateNormal];
    [_preview addTarget:self action:@selector(previewSelection) forControlEvents:UIControlEventTouchUpInside];

    _cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    _cancel.accessibilityIdentifier = @"Tessera.Cancel";
    [_cancel setTitle:@"Cancel" forState:UIControlStateNormal];
    [_cancel addTarget:self action:@selector(cancelSelection) forControlEvents:UIControlEventTouchUpInside];

    _apply = [UIButton buttonWithType:UIButtonTypeSystem];
    _apply.accessibilityIdentifier = @"Tessera.Apply";
    _apply.accessibilityLabel = @"Apply";
    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = @"Apply";
    config.image = TSApplyGlyph(self.traitCollection);
    config.imagePadding = 6;
    _apply.configuration = config;
    [_apply addTarget:self action:@selector(applySelection) forControlEvents:UIControlEventTouchUpInside];

    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_preview, spacer, _cancel, _apply]];
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.alignment = UIStackViewAlignmentCenter;
    buttons.spacing = 12;
    UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:@[_status, buttons]];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.axis = UILayoutConstraintAxisVertical;
    bar.alignment = UIStackViewAlignmentFill;
    bar.spacing = 4;
    [self.view addSubview:bar];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_tableView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_tableView.bottomAnchor constraintEqualToAnchor:bar.topAnchor constant:-6],
        [bar.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [bar.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [bar.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-6],
        [_preview.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [_cancel.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [_apply.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];

    _observing = notify_register_dispatch(TSThemesChangedNotification.UTF8String, &_observation,
        dispatch_get_main_queue(), ^(__unused int token) {
            [weakSelf reconcileSelection];
            // Other observers replace the themed UIKit raster in this same main-queue turn.
            dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf refreshApplyGlyph]; });
        }) == NOTIFY_STATUS_OK;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(becameActive:)
        name:UIApplicationDidBecomeActiveNotification object:nil];
    [self reconcileSelection];
}

- (void)dealloc {
    if (_observing) notify_cancel(_observation);
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reconcileSelection];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    UIViewController *host = self.parentViewController;
    if (host.isMovingFromParentViewController || host.isBeingDismissed) [self endVisit];
}

- (void)endVisit {
    _selection = nil;
    _installedIDs = nil;
    _browser.selection = nil;
}

- (void)becameActive:(NSNotification *)notification { [self reconcileSelection]; }

- (void)refreshApplyGlyph {
    UIButtonConfiguration *config = _apply.configuration;
    config.image = TSApplyGlyph(self.traitCollection);
    _apply.configuration = config;
}

- (void)updateStatus:(NSString *)message {
    NSUInteger count = _selection.pendingCount;
    _status.text = message ?: (count == 0 ? @"No pending changes" : count == 1 ? @"1 pending change" :
                                [NSString stringWithFormat:@"%lu pending changes", (unsigned long)count]);
    _apply.enabled = count > 0;
    _cancel.enabled = count > 0;
    if (message && self.view.window) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
}

// An override-only notification keeps this draft. A changed selection or installation
// replaces the baseline before an old pane, resumed app or second window can publish it.
- (BOOL)reconcileSelection {
    NSDictionary *disk = TSReadSelectionPreferences();
    if (!disk) {
        [self updateStatus:@"Couldn’t read the saved selection. Try again."];
        _tableView.userInteractionEnabled = _selection != nil;
        return YES;
    }
    _tableView.userInteractionEnabled = YES;
    TSThemeStore *store = [[TSThemeStore alloc] initWithRoots:TSThemeStore.defaultRoots activeThemeNames:@[]];
    NSMutableDictionary *themes = [NSMutableDictionary dictionary];
    NSMutableArray *ids = [NSMutableArray array];
    for (TSTheme *theme in store.installedThemes) {
        themes[theme.name] = theme;
        [ids addObject:theme.name];
    }
    _themes = [themes copy];
    if (_selection && [ids isEqual:_installedIDs] && [disk isEqual:_selection.baselinePreferences]) {
        return NO;
    }
    BOOL discarded = _selection.pendingCount > 0;
    BOOL changedInstallation = ![_installedIDs isEqual:ids];
    _installedIDs = [ids copy];
    _selection = [[TSSelection alloc] initWithPreferences:disk installedNames:_installedIDs];
    _browser.selection = _selection;
    if (changedInstallation) [_browser loadThemes:store.installedThemes];
    [_tableView reloadData];
    [self updateStatus:discarded ? @"Themes changed elsewhere. Draft discarded." : nil];
    return YES;
}

- (void)previewSelection {
    if (!_selection) return;
    TSSelectionPreviewController *preview =
        [[TSSelectionPreviewController alloc] initWithSelection:_selection];
    __weak typeof(self) weakSelf = self;
    preview.applyHandler = ^{
        typeof(self) owner = weakSelf;
        if (owner) [owner applySelection];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:preview];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)cancelSelection {
    _selection = nil;
    [self reconcileSelection];
    [self updateStatus:@"Changes canceled"];
}

- (void)applySelection {
    if ([self reconcileSelection]) return;
    switch ([_selection apply]) {
        case TSSelectionApplied:
            [self updateStatus:@"Changes applied"];
            break;
        case TSSelectionConflict:
            [self reconcileSelection];
            break;
        case TSSelectionWriteFailed:
            [self updateStatus:@"Couldn’t save. Your changes are still pending."];
            break;
        case TSSelectionUnchanged:
            [self updateStatus:nil];
            break;
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return TSSectionCount; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == TSSectionEngine) return 1;
    return MAX((NSInteger)_selection.order.count, 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == TSSectionEngine) return nil;
    return @"Themes";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == TSSectionEngine) return nil;
    return @"Tap a theme to choose its artwork. Drag to set priority. The first enabled theme that supplies an item wins. Tap Apply to save.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL engine = indexPath.section == TSSectionEngine;
    NSArray<NSString *> *order = _selection.order;
    if (!engine && (NSUInteger)indexPath.row >= order.count) {
        UITableViewCell *empty = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        empty.textLabel.text = @"No themes installed";
        empty.textLabel.textColor = UIColor.secondaryLabelColor;
        empty.selectionStyle = UITableViewCellSelectionStyleNone;
        return empty;
    }
    NSString *name = engine ? nil : order[indexPath.row];
    TSTheme *theme = name ? _themes[name] : nil;
    NSString *reuse = engine ? @"Engine" : @"Component";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
        cell.selectionStyle = engine ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
        UISwitch *toggle = [UISwitch new];
        [toggle addTarget:self action:engine ? @selector(engineToggled:) : @selector(themeToggled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = cell.editingAccessoryView = toggle;
    }
    cell.showsReorderControl = !engine;
    UISwitch *toggle = (UISwitch *)cell.editingAccessoryView;
    NSString *title = engine ? @"Enabled" : (theme.displayName ?: name);
    toggle.accessibilityLabel = engine ? @"Tessera enabled" : title;
    toggle.accessibilityIdentifier = engine ? @"Tessera.Enabled" : name;
    toggle.on = engine ? _selection.enabled : [_selection.activeNames containsObject:name];
    cell.accessibilityIdentifier = engine ? @"Tessera.Engine" : [@"Tessera.Component." stringByAppendingString:name];

    UIListContentConfiguration *content = [cell defaultContentConfiguration];
    content.text = title;
    if (!engine) {
        NSMutableArray *details = [NSMutableArray array];
        if (![title isEqual:name]) [details addObject:name];
        if (theme.author.length) [details addObject:theme.author];
        if (theme.version.length) [details addObject:[@"v" stringByAppendingString:theme.version]];
        content.secondaryText = [details componentsJoinedByString:@" · "];
    }
    cell.contentConfiguration = content;
    if (!engine) {
        cell.accessibilityHint = @"Opens artwork switches";
        [_browser decorateCell:cell name:name];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != TSSectionPriority) return;
    if ((NSUInteger)indexPath.row < _selection.order.count) [_browser showTheme:_themes[_selection.order[indexPath.row]]];
}

- (void)engineToggled:(UISwitch *)toggle {
    _selection.enabled = toggle.on;
    [self updateStatus:nil];
}

- (void)themeToggled:(UISwitch *)toggle {
    [_selection setActive:toggle.on forName:toggle.accessibilityIdentifier];
    [self updateStatus:nil];
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == TSSectionPriority && _selection.order.count > 1;
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewCellEditingStyleNone;
}

- (BOOL)tableView:(UITableView *)tableView shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)indexPath { return NO; }

- (NSIndexPath *)tableView:(UITableView *)tableView targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)source
       toProposedIndexPath:(NSIndexPath *)proposed {
    if (source.section != TSSectionPriority || !_selection.order.count) return source;
    if (proposed.section < TSSectionPriority) return [NSIndexPath indexPathForRow:0 inSection:TSSectionPriority];
    if (proposed.section > TSSectionPriority)
        return [NSIndexPath indexPathForRow:_selection.order.count - 1 inSection:TSSectionPriority];
    return proposed;
}

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)source toIndexPath:(NSIndexPath *)destination {
    if (source.section != TSSectionPriority || destination.section != TSSectionPriority) return;
    [_selection moveFromIndex:source.row toIndex:destination.row];
    [self updateStatus:nil];
}
@end
