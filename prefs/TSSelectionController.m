// The visible order includes every installed component, even when its switch is off.
// Only the model's Apply writes the renderer's preferences and posts a generation.
#import "TSSelectionController.h"
#import "TSFamilyBrowser.h"
#import "TSSelectionPreview.h"
#import "../core/TSInterfaceApps.h"
#import "../core/TSSelection.h"
#import <notify.h>

typedef NS_ENUM(NSInteger, TSSelectionSection) { TSSectionEngine, TSSectionArtwork, TSSectionPriority, TSSectionCount };

@interface TSSelectionController () <UIGestureRecognizerDelegate>
@end

@implementation TSSelectionController {
    TSFamilyBrowser *_browser;
    UISegmentedControl *_mode;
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
    _browser = [[TSFamilyBrowser alloc] initWithController:self table:_tableView selectionChanged:^{ [weakSelf updateStatus:nil]; }];
    _mode = [[UISegmentedControl alloc] initWithItems:@[@"Priority", @"Families"]];
    _mode.accessibilityIdentifier = @"Tessera.ViewMode";
    _mode.selectedSegmentIndex = 0;
    _mode.translatesAutoresizingMaskIntoConstraints = NO;
    [_mode addTarget:self action:@selector(changeMode) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:_mode];
    UILongPressGestureRecognizer *details = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressComponent:)];
    details.delegate = self;
    [_tableView addGestureRecognizer:details];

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
        [_mode.topAnchor constraintEqualToAnchor:safe.topAnchor constant:6],
        [_mode.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [_mode.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [_tableView.topAnchor constraintEqualToAnchor:_mode.bottomAnchor constant:6],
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

- (void)changeMode {
    _tableView.editing = _mode.selectedSegmentIndex == 0;
    [_tableView reloadData];
    [_tableView setContentOffset:CGPointMake(0, -_tableView.adjustedContentInset.top) animated:NO];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    NSIndexPath *path = [_tableView indexPathForRowAtPoint:[touch locationInView:_tableView]];
    if (!path || path.section != TSSectionPriority) return NO;
    UITableViewCell *cell = [_tableView cellForRowAtIndexPath:path];
    // Leave the switch and reorder handle to UIKit.
    return [cell.accessibilityIdentifier hasPrefix:@"Tessera.Component."] &&
           [touch.view isDescendantOfView:cell.contentView];
}

- (void)longPressComponent:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *path = [_tableView indexPathForRowAtPoint:[gesture locationInView:_tableView]];
    if (!path) return;
    NSString *identifier = [_tableView cellForRowAtIndexPath:path].accessibilityIdentifier;
    NSString *prefix = @"Tessera.Component.";
    if ([identifier hasPrefix:prefix]) [_browser showDetailsForName:[identifier substringFromIndex:prefix.length]];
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
    if (section == TSSectionArtwork) return TSArtworkPreferenceKeys().count;
    return _mode.selectedSegmentIndex == 1 ? _browser.numberOfRows : MAX((NSInteger)_selection.order.count, 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == TSSectionEngine) return nil;
    if (section == TSSectionArtwork) return @"Theme Artwork";
    return _mode.selectedSegmentIndex == 1 ? @"Theme families" : @"Theme priority";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == TSSectionArtwork) return nil;
    if (section == TSSectionEngine) {
        NSArray *apps = [TSInterfaceApps().allValues sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        return [@"Themes can replace interface artwork in " stringByAppendingFormat:@"%@.\n\nEdits stay pending until you apply. Leaving this pane discards them.",
                [apps componentsJoinedByString:@", "]];
    }
    if (_mode.selectedSegmentIndex == 1) return @"Tap a family to see its components. Tap or hold a component for details.";
    return @"Drag components into priority order. The highest enabled component wins. Turning one off keeps its place.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == TSSectionArtwork) {
        NSString *key = TSArtworkPreferenceKeys()[indexPath.row];
        NSDictionary *labels = @{TSAppIconsEnabledKey: @"App Icons", TSWallpaperEnabledKey: @"Wallpaper", TSDockEnabledKey: @"Dock"};
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Artwork"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"Artwork"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            UISwitch *toggle = [UISwitch new];
            [toggle addTarget:self action:@selector(artworkToggled:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = cell.editingAccessoryView = toggle;
        }
        UISwitch *toggle = (UISwitch *)cell.accessoryView;
        toggle.accessibilityIdentifier = key;
        toggle.accessibilityLabel = labels[key];
        toggle.on = [_selection artworkEnabledForKey:key];
        cell.textLabel.text = labels[key];
        return cell;
    }
    BOOL engine = indexPath.section == TSSectionEngine;
    if (!engine && _mode.selectedSegmentIndex == 1) return [_browser cellForRowAtIndexPath:indexPath];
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
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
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
    if (!engine) [_browser decoratePriorityCell:cell name:name];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != TSSectionPriority) return;
    if (_mode.selectedSegmentIndex == 1) [_browser selectRow:indexPath.row];
}

- (void)engineToggled:(UISwitch *)toggle {
    _selection.enabled = toggle.on;
    [self updateStatus:nil];
}

- (void)artworkToggled:(UISwitch *)toggle {
    [_selection setArtworkEnabled:toggle.on forKey:toggle.accessibilityIdentifier];
    [self updateStatus:nil];
}

- (void)themeToggled:(UISwitch *)toggle {
    [_selection setActive:toggle.on forName:toggle.accessibilityIdentifier];
    [self updateStatus:nil];
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return _mode.selectedSegmentIndex == 0 && indexPath.section == TSSectionPriority && _selection.order.count > 1;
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
    if (_mode.selectedSegmentIndex != 0 || source.section != TSSectionPriority || destination.section != TSSectionPriority) return;
    [_selection moveFromIndex:source.row toIndex:destination.row];
    [self updateStatus:nil];
}
@end
