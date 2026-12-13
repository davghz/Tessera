// Shared by the presentation adapters. Core remains independent of UIKit and private APIs.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "../core/Tessera.h"

NS_ASSUME_NONNULL_BEGIN
extern void MSHookMessageEx(Class cls, SEL selector, IMP replacement, IMP _Nullable *_Nonnull original);

// -[SBLeafIcon generateIconImageWithInfo:] on iOS 15.6.1 (19G82).
typedef struct { CGSize size; double scale; double continuousCornerRadius; } TSIconImageInfo;

BOOL TSEnabled(void);
BOOL TSAppIconsEnabled(void);
BOOL TSWallpaperEnabled(void);
BOOL TSDockEnabled(void);
uint64_t TSGeneration(void);
TSThemeStore *TSStore(void);
NSDictionary * _Nullable TSCurrentShareSnapshot(void);
BOOL TSMethodMatches(id _Nullable receiver, SEL selector, const char *encoding);
BOOL TSHookChecked(Class _Nullable target, SEL selector, const char *encoding, IMP replacement, IMP _Nullable *_Nonnull original);
void TSLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

void TSSpringBoardIconsInstall(void);
void TSSpringBoardIconsFlush(void);
void TSDecorInstall(void);
void TSDecorRefresh(void);
void TSClientsInstall(void);
void TSClientsFlush(void);
NS_ASSUME_NONNULL_END
