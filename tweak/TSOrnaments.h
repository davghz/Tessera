#import <UIKit/UIKit.h>

// Shared by SpringBoard's decoration adapters, on the main thread.
UIImage *TSDecorImage(NSURL *url);
void TSPageDotsInstall(void);
void TSPageDotsPrewarm(void);
void TSPageDotsRefresh(void);
void TSCellularInstall(void);
void TSCellularRefresh(void);
