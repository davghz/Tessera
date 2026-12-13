#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// For CalendarIconDaySettings and CalendarIconDateSettings. A supplied zero FontSize hides
/// that line. FontWeight is either a native trait in [-1, 1] or a CSS class (100 .. 900).
FOUNDATION_EXPORT NSDictionary *_Nullable TSNormalizeCalendarStyle(NSDictionary *_Nullable style);

NS_ASSUME_NONNULL_END
