#import <UIKit/UIKit.h>

@interface TSSelectionController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property(nonatomic, readonly) UITableView *tableView;
- (void)applySelection;
- (void)cancelSelection;
- (void)endVisit;
@end
