#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

NSArray<NSString *> *TSCalendarStrings(NSDate *date, NSLocale *locale, NSCalendar *calendar, NSTimeZone *zone);
void TSDrawCalendarLine(NSString *text, NSDictionary *style, CGSize size, BOOL weekday);
/// Same drawing, but uses `defaultColor` when the style supplies no TextColor. The live stock
/// icon passes the generator's own red/black colour; a themed backdrop keeps the older defaults.
void TSDrawCalendarLineWithColor(NSString *text, NSDictionary *style, CGSize size, BOOL weekday,
                                 UIColor *_Nullable defaultColor);

NS_ASSUME_NONNULL_END
