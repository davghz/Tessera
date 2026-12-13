#import <Foundation/Foundation.h>

// SpringBoard owns selection notifications for changes to installed override providers.
void TSObserveIconProviders(NSArray<NSURL *> *roots, NSDictionary *overrides);
