// SpringBoard prepares a read-only snapshot of interface artwork for sandboxed apps.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
extern const char TSInterfacePublished[];
void TSInterfacePublish(NSArray *names, BOOL enabled, NSDictionary *disabled);
// "root" is an NSURL, "names" is the matching ordered selection. A missing publication means native.
NSDictionary * _Nullable TSInterfaceSelection(void);
NS_ASSUME_NONNULL_END
