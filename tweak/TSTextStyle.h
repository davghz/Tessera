#import <UIKit/UIKit.h>

UIColor *TSStyleColor(id value);
UIFont *TSStyleFont(NSDictionary *style, UIFont *base);
NSDictionary *TSStyleAttributes(NSDictionary *style, UIFont *base, UIColor *color);
NSString *TSStyledText(NSDictionary *style, NSString *text);
CGFloat TSStyleMetric(NSDictionary *style, NSString *key);
NSDictionary *TSParseTextCSS(id source);
@class TSThemeStore;
NSDictionary *TSResolveTextStyle(TSThemeStore *store, NSString *modernKey, NSString *cssKey);
