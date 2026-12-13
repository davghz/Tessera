// SpringBoard publishes final activity icons for the sandboxed StoreKit share presenter.
#import "TSTweak.h"

NS_ASSUME_NONNULL_BEGIN
void TSSharePublish(NSArray<NSString *> *names, BOOL enabled, BOOL iconsEnabled, NSDictionary *disabled);
NSDictionary * _Nullable TSShareSnapshot(void);
UIImage * _Nullable TSShareImage(NSString *identity, UIImage *native, NSDictionary * _Nullable snapshot);
NS_ASSUME_NONNULL_END
