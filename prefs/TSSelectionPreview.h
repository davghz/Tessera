#import <UIKit/UIKit.h>

@class TSSelection;

NS_ASSUME_NONNULL_BEGIN

UIImage *_Nullable TSPreviewThumbnail(NSURL *_Nullable url, NSUInteger pixels);

/// Renders a representative Home page from the pane's draft. It only reads: no preference is
/// written and no theme notification is posted until the pane's own Apply runs.
@interface TSSelectionPreviewController : UIViewController
- (instancetype)initWithSelection:(TSSelection *)selection;
/// Called by the preview's Apply button. The pane owns publication and reconciliation.
@property(nonatomic, copy, nullable) void (^applyHandler)(void);
@end

NS_ASSUME_NONNULL_END
