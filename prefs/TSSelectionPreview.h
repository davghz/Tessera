#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Renders a representative Home page from the pane's draft. It only reads: no preference is
/// written and no theme notification is posted until the pane's own Apply runs.
@interface TSSelectionPreviewController : UIViewController
/// `order` includes disabled rows; `enabled` is the draft's engine switch.
- (instancetype)initWithActiveNames:(NSArray<NSString *> *)activeNames
                              order:(NSArray<NSString *> *)order
                            enabled:(BOOL)enabled;
/// Called by the preview's Apply button. The pane owns publication and reconciliation.
@property(nonatomic, copy, nullable) void (^applyHandler)(void);
@end

NS_ASSUME_NONNULL_END
