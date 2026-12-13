#import <UIKit/UIKit.h>

UIImage *TSApplyGlyph(UITraitCollection *traits);

@interface TSSelectionController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property(nonatomic, readonly) UITableView *tableView;
- (void)applySelection;
- (void)cancelSelection;
- (void)endVisit;
@end
