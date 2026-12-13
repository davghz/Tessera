#import "TSSelectionController.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <string.h>

// The 15.6 SDK has no Preferences headers and the 16.5 stubs are link-only.
@interface PSViewController : UIViewController
@end

// The refresh artwork is a raster in UIKitCore/Artwork.bundle on 19G82.
UIImage *TSApplyGlyph(UITraitCollection *traits) {
    SEL selector = NSSelectorFromString(@"_kitImageNamed:withTrait:");
    Method method = class_getClassMethod(UIImage.class, selector);
    const char *types = method ? method_getTypeEncoding(method) : NULL;
    if (types && !strcmp(types, "@32@0:8@16@24")) {
        UIImage *glyph = ((id (*)(id, SEL, id, id))objc_msgSend)(UIImage.class, selector, @"UIButtonBarRefresh", traits);
        if (glyph) return [glyph imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    return [UIImage systemImageNamed:@"arrow.clockwise"];
}

// PreferenceLoader supplies this host. The child owns the selection for this pane visit.
@interface TSPreferencesController : PSViewController
@end

@implementation TSPreferencesController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Tessera";
    TSSelectionController *selection = [TSSelectionController new];
    [self addChildViewController:selection];
    selection.view.frame = self.view.bounds;
    selection.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:selection.view];
    [selection didMoveToParentViewController:self];
}

- (void)didMoveToParentViewController:(UIViewController *)parent {
    [super didMoveToParentViewController:parent];
    if (parent || !self.isViewLoaded) return;
    // Settings can cache this host after Back. End the visit even when the child stays alive.
    for (TSSelectionController *child in self.childViewControllers)
        if ([child isKindOfClass:TSSelectionController.class]) [child endVisit];
}
@end
