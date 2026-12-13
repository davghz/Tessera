#import "TSCalendarArtwork.h"
#import "TSTextStyle.h"

void TSDrawCalendarLineWithColor(NSString *text, NSDictionary *style, CGSize size, BOOL weekday,
                                 UIColor *defaultColor) {
    if (!(size.width > 0 && size.height > 0) || !isfinite(size.width) || !isfinite(size.height)) return;
    // The classic Calendar settings specify points in a 60-point tile. Miniatures scale the
    // entire typographic treatment, including offsets, with their image info.
    NSNumber *explicitSize = style[@"FontSize"];
    if ([explicitSize isKindOfClass:NSNumber.class] && explicitSize.doubleValue == 0) return;
    CGFloat side = 60;
    UIFont *base = [UIFont boldSystemFontOfSize:side * (weekday ? .125 : .54)];
    UIColor *color = defaultColor ?: (weekday ? UIColor.whiteColor : [UIColor colorWithWhite:.12 alpha:1]);
    NSMutableDictionary *attrs = [TSStyleAttributes(style, base, color) mutableCopy];
    NSNumber *weight = style[@"FontWeight"];
    if ([weight isKindOfClass:NSNumber.class]) {
        // A named system descriptor can retain its bold face even after its traits change.
        // Select the weight on the family, using the resolved point size and the author's font.
        UIFont *current = attrs[NSFontAttributeName];
        NSString *name = style[@"FontName"];
        UIFont *named = [name isKindOfClass:NSString.class] ? [UIFont fontWithName:name size:current.pointSize] : nil;
        UIFont *weighted;
        if (named) {
            UIFontDescriptor *descriptor = [UIFontDescriptor fontDescriptorWithFontAttributes:@{
                UIFontDescriptorFamilyAttribute: named.familyName,
                UIFontDescriptorTraitsAttribute: @{UIFontWeightTrait:weight}
            }];
            weighted = [UIFont fontWithDescriptor:descriptor size:current.pointSize];
        } else {
            weighted = [UIFont systemFontOfSize:current.pointSize weight:weight.doubleValue];
        }
        if (weighted) attrs[NSFontAttributeName] = weighted;
    }
    UIFont *font = attrs[NSFontAttributeName] ?: base;
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.alignment = NSTextAlignmentCenter;
    attrs[NSParagraphStyleAttributeName] = paragraph;
    if (!style.count) {
        NSShadow *shadow = [NSShadow new];
        shadow.shadowColor = [UIColor colorWithWhite:weekday ? 0 : 1 alpha:weekday ? .45 : .9];
        shadow.shadowOffset = CGSizeMake(0, weekday ? -.36 : .48);
        attrs[NSShadowAttributeName] = shadow;
    }
    CGFloat top = weekday ? side * .135 - font.lineHeight / 2 :
                            side * .635 - font.capHeight / 2 - (font.ascender - font.capHeight);
    CGRect rect = CGRectMake(TSStyleMetric(style, @"TextXoffset"), top + TSStyleMetric(style, @"TextYoffset"),
                             MAX(0, side + TSStyleMetric(style, @"WidthChange")),
                             MAX(0, font.lineHeight + TSStyleMetric(style, @"HeightChange")));
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    // A generator that draws outside a UIKit image context has no canvas to style; leave it alone
    // rather than risk a CoreGraphics call with a null context.
    if (!ctx) return;
    CGContextSaveGState(ctx);
    CGContextScaleCTM(ctx, size.width / side, size.height / side);
    [TSStyledText(style, text) drawInRect:rect withAttributes:attrs];
    CGContextRestoreGState(ctx);
}

void TSDrawCalendarLine(NSString *text, NSDictionary *style, CGSize size, BOOL weekday) {
    TSDrawCalendarLineWithColor(text, style, size, weekday, nil);
}

NSArray<NSString *> *TSCalendarStrings(NSDate *date, NSLocale *locale, NSCalendar *calendar, NSTimeZone *zone) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = locale;
    formatter.calendar = calendar;
    formatter.timeZone = zone;
    formatter.dateFormat = @"EEEE";
    // The stock Home icon upper-cases the weekday (19G82's generator reads
    // `icon_weekday_force_uppercase`). A pack's TextCase declaration still overrides this in
    // TSStyledText, and the date line stays numeric.
    NSString *weekday = [formatter stringFromDate:date].localizedUppercaseString ?: @"";
    formatter.dateFormat = @"d";
    return @[weekday, [formatter stringFromDate:date]];
}
