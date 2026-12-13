#import <UIKit/UIKit.h>
#import "../core/TSSelection.h"

@interface TSThemeBrowser : NSObject
- (instancetype)initWithController:(UIViewController *)controller table:(UITableView *)table
                  selectionChanged:(void (^)(void))selectionChanged;
@property(nonatomic, strong) TSSelection *selection;
- (void)loadThemes:(NSArray<TSTheme *> *)themes;
- (void)showTheme:(TSTheme *)theme;
- (void)decorateCell:(UITableViewCell *)cell name:(NSString *)name;
@end
