#import <UIKit/UIKit.h>
#import "../core/TSSelection.h"

@interface TSFamilyBrowser : NSObject
- (instancetype)initWithController:(UIViewController *)controller table:(UITableView *)table
                  selectionChanged:(void (^)(void))selectionChanged;
@property(nonatomic, strong) TSSelection *selection;
- (void)loadThemes:(NSArray<TSTheme *> *)themes;
- (NSInteger)numberOfRows;
- (UITableViewCell *)cellForRowAtIndexPath:(NSIndexPath *)indexPath;
- (void)selectRow:(NSInteger)row;
- (void)showDetailsForName:(NSString *)name;
- (void)decoratePriorityCell:(UITableViewCell *)cell name:(NSString *)name;
@end
