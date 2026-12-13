#import "TSTweak.h"

NS_ASSUME_NONNULL_BEGIN

/// Hooks CalendarUIKit's two independent text passes in SpringBoard. A style-only Calendar
/// component changes the live stock icon's weekday/date without replacing its background
/// (WB-19, AN-06). The flag is set only around a native Calendar leaf generation.
void TSCalendarLiveInstall(void);
void TSCalendarLiveSetDrawing(BOOL drawing);
/// True only in the SpringBoard main thread that hosts the Home/folder Calendar leaf generation.
BOOL TSCalendarLiveSupported(void);

NS_ASSUME_NONNULL_END
