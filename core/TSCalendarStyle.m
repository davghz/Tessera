#import "TSCalendarStyle.h"
#import "Tessera.h"
#import <math.h>

static NSNumber *TSCalendarNumber(NSNumber *number) {
    if (!number || CFGetTypeID((__bridge CFTypeRef)number) == CFBooleanGetTypeID()) return nil;
    return isfinite(number.doubleValue) ? number : nil;
}

static NSNumber *TSCalendarWeight(id value, NSNumber *parsed) {
    if ([value isKindOfClass:NSString.class]) {
        static NSDictionary *names;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            names = @{@"ultralight":@100, @"thin":@200, @"light":@300, @"lighter":@300,
                      @"regular":@400, @"normal":@400, @"medium":@500, @"semibold":@600,
                      @"bold":@700, @"heavy":@800, @"bolder":@800, @"black":@900};
        });
        NSString *name = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSNumber *weight = names[name.lowercaseString];
        if (weight) return weight;
    }
    NSNumber *number = TSCalendarNumber(parsed);
    if (!number) return nil;
    double weight = number.doubleValue;
    if (weight >= -1 && weight <= 1) return number;
    if (weight >= 100 && weight <= 900 && fmod(weight, 100) == 0) return number;
    return nil;
}

NSDictionary *TSNormalizeCalendarStyle(NSDictionary *style) {
    if (![style isKindOfClass:NSDictionary.class]) return nil;
    TSLabelStyle *parsed = [TSLabelStyle styleWithDictionary:style];
    NSMutableDictionary *result = [style mutableCopy];
    NSNumber *size = TSCalendarNumber(parsed.fontSize);
    result[@"FontSize"] = size.doubleValue >= 0 && size.doubleValue <= 256 ? size : nil;
    result[@"FontWeight"] = TSCalendarWeight(style[@"FontWeight"], parsed.fontWeight);
    result[@"TextXoffset"] = TSCalendarNumber(parsed.textXOffset);
    result[@"TextYoffset"] = TSCalendarNumber(parsed.textYOffset);
    result[@"WidthChange"] = TSCalendarNumber(parsed.widthChange);
    result[@"HeightChange"] = TSCalendarNumber(parsed.heightChange);
    result[@"ShadowXoffset"] = TSCalendarNumber(parsed.shadowXOffset);
    result[@"ShadowYoffset"] = TSCalendarNumber(parsed.shadowYOffset);
    result[@"ShadowBlurRadius"] = TSCalendarNumber(parsed.shadowBlurRadius);
    return [result copy];
}
