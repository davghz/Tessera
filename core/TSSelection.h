// The pane edits a private copy of the user's selected components. Only Apply writes preferences.
#import "Tessera.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString *const TSThemeOrderKey;
/// Only the three selection keys. Their absence is preserved for optimistic conflict detection.
NSDictionary *_Nullable TSReadSelectionPreferences(void);

typedef NS_ENUM(NSInteger, TSSelectionApplyResult) {
    TSSelectionUnchanged,
    TSSelectionApplied,
    TSSelectionConflict,
    TSSelectionWriteFailed,
};

@interface TSSelection : NSObject
- (instancetype)initWithPreferences:(NSDictionary *)preferences installedNames:(NSArray<NSString *> *)installedNames;
@property(nonatomic, readonly, copy) NSArray<NSString *> *order;
@property(nonatomic, readonly, copy) NSArray<NSString *> *activeNames;
@property(nonatomic) BOOL enabled;
@property(nonatomic, readonly) NSUInteger pendingCount;
@property(nonatomic, readonly, copy) NSDictionary *baselinePreferences;
@property(nonatomic, readonly, copy) NSDictionary *preferences;
- (void)setActive:(BOOL)active forName:(NSString *)name;
- (void)moveFromIndex:(NSUInteger)from toIndex:(NSUInteger)to;
/// Checks the current preferences against the baseline, then publishes the three keys together.
- (TSSelectionApplyResult)apply;
@end

NS_ASSUME_NONNULL_END
