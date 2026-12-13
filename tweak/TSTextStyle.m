#import "../core/TSArtwork.h"
#import "TSTextStyle.h"
#import "TSCalendarStyle.h"
#import "TSTweak.h"

static NSString *TSTrim(NSString *value) {
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

CGFloat TSStyleMetric(NSDictionary *style, NSString *key) {
    id n = style[key];
    return [n isKindOfClass:NSNumber.class] && isfinite([n doubleValue]) ? [n doubleValue] : 0;
}

UIColor *TSStyleColor(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *s = TSTrim([value lowercaseString]);
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @{@"black":@"#000", @"white":@"#fff", @"red":@"#f00", @"green":@"#008000",
                  @"lime":@"#0f0", @"blue":@"#00f", @"yellow":@"#ff0", @"orange":@"#ffa500",
                  @"cyan":@"#0ff", @"aqua":@"#0ff", @"magenta":@"#f0f", @"fuchsia":@"#f0f",
                  @"purple":@"#800080", @"silver":@"#c0c0c0", @"gray":@"#808080", @"grey":@"#808080",
                  @"maroon":@"#800000", @"navy":@"#000080", @"teal":@"#008080", @"olive":@"#808000",
                  @"pink":@"#ffc0cb", @"brown":@"#a52a2a", @"transparent":@"#0000", @"clear":@"#0000"};
    });
    s = names[s] ?: s;
    TSColor *color = [TSColor colorWithCSSString:s];
    if (!color || !isfinite(color.red) || !isfinite(color.green) || !isfinite(color.blue) || !isfinite(color.alpha)) return nil;
    return [UIColor colorWithRed:MAX(0, MIN(1, color.red)) green:MAX(0, MIN(1, color.green))
                            blue:MAX(0, MIN(1, color.blue)) alpha:MAX(0, MIN(1, color.alpha))];
}

UIFont *TSStyleFont(NSDictionary *style, UIFont *base) {
    if (!base) return nil;
    CGFloat points = TSStyleMetric(style, @"FontSize");
    if (points <= 0 || points > 256) points = base.pointSize;
    NSString *name = style[@"FontName"];
    UIFont *font = [name isKindOfClass:NSString.class] && name.length ? [UIFont fontWithName:name size:points] : nil;
    if (!font) font = points != base.pointSize ? [base fontWithSize:points] : base;
    id weight = style[@"FontWeight"];
    if ([weight isKindOfClass:NSNumber.class]) {
        UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorByAddingAttributes:@{
            UIFontDescriptorTraitsAttribute:@{ UIFontWeightTrait:weight }
        }];
        font = [UIFont fontWithDescriptor:descriptor size:points] ?: font;
    }
    return font;
}

// SBIconLabelImageParametersBuilder rasterises a plain string and has no kern input, so positive
// letter-spacing is approximated with Unicode spaces. That is visible but deliberately not a
// WebKit metric clone; negative tracking is left to the native renderer.
static NSString *TSLetterSpaced(NSString *text, CGFloat spacing) {
    if (spacing <= 0 || text.length < 2) return text;
    NSString *unit = @"\u200A"; // hair space, about 1/8 em
    CGFloat perUnit = 1.4;
    if (spacing > 2.0) {
        unit = @"\u2009"; // thin space, about 1/5 em
        perUnit = 2.2;
    }
    NSInteger count = MAX(1, (NSInteger)llround(spacing / perUnit));
    NSString *gap = [@"" stringByPaddingToLength:count withString:unit startingAtIndex:0];
    NSMutableString *out = [NSMutableString stringWithCapacity:text.length * (count + 1)];
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                             options:NSStringEnumerationByComposedCharacterSequences
                          usingBlock:^(NSString *substring, NSRange substringRange, NSRange enclosingRange, BOOL *stop) {
        if (out.length) [out appendString:gap];
        [out appendString:substring];
    }];
    return out;
}

NSString *TSStyledText(NSDictionary *style, NSString *text) {
    if ([style[@"TextCase"] isEqual:@"uppercase"]) text = text.localizedUppercaseString;
    else if ([style[@"TextCase"] isEqual:@"lowercase"]) text = text.localizedLowercaseString;
    return TSLetterSpaced(text, TSStyleMetric(style, @"LetterSpacing"));
}

NSDictionary *TSStyleAttributes(NSDictionary *style, UIFont *base, UIColor *color) {
    NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
    attributes[NSFontAttributeName] = TSStyleFont(style, base);
    UIColor *ink = TSStyleColor(style[@"TextColor"]) ?: color;
    if (ink && [style[@"Opacity"] isKindOfClass:NSNumber.class]) {
        ink = [ink colorWithAlphaComponent:CGColorGetAlpha(ink.CGColor) * MAX(0, MIN(1, TSStyleMetric(style, @"Opacity")))];
    }
    attributes[NSForegroundColorAttributeName] = ink;
    UIColor *shadowColor = TSStyleColor(style[@"ShadowColor"]);
    if (shadowColor) {
        NSShadow *shadow = [NSShadow new];
        shadow.shadowColor = shadowColor;
        shadow.shadowOffset = CGSizeMake(TSStyleMetric(style, @"ShadowXoffset"), TSStyleMetric(style, @"ShadowYoffset"));
        shadow.shadowBlurRadius = MAX(0, MIN(128, TSStyleMetric(style, @"ShadowBlurRadius")));
        attributes[NSShadowAttributeName] = shadow;
    }
    return attributes;
}

static NSNumber *TSUIKitWeight(NSNumber *value) {
    NSInteger w = value.integerValue;
    if (w < 100 || w > 900) return nil;
    NSArray *weights = @[@(UIFontWeightUltraLight), @(UIFontWeightThin), @(UIFontWeightLight), @(UIFontWeightRegular),
                             @(UIFontWeightMedium), @(UIFontWeightSemibold), @(UIFontWeightBold), @(UIFontWeightHeavy), @(UIFontWeightBlack)];
    return weights[w / 100 - 1];
}

NSDictionary *TSParseTextCSS(id source) {
    if (![source isKindOfClass:NSString.class]) return nil;
    NSMutableDictionary *style = [NSMutableDictionary dictionary];
    TSLabelStyle *parsed = [TSLabelStyle styleWithCSSString:source];
    style[@"FontName"] = parsed.fontName;
    style[@"FontSize"] = parsed.fontSize;
    if (parsed.fontWeight) {
        style[@"FontWeight"] = TSUIKitWeight(parsed.fontWeight);
    }
    style[@"TextColor"] = parsed.textColor.cssString;
    style[@"TextCase"] = parsed.textCase;
    style[@"TextXoffset"] = parsed.textXOffset;
    style[@"TextYoffset"] = parsed.textYOffset;
    style[@"WidthChange"] = parsed.widthChange;
    style[@"HeightChange"] = parsed.heightChange;
    if (parsed.hasShadow) style[@"ShadowColor"] = parsed.shadowColor.cssString ?: parsed.textColor.cssString ?: @"black";
    style[@"ShadowXoffset"] = parsed.shadowXOffset;
    style[@"ShadowYoffset"] = parsed.shadowYOffset;
    style[@"ShadowBlurRadius"] = parsed.shadowBlurRadius;
    // Core now owns comment stripping and these two declarations so labels and badges agree.
    style[@"Opacity"] = parsed.opacity;
    style[@"LetterSpacing"] = parsed.letterSpacing;
    return style.count ? style : nil;
}

NSDictionary *TSResolveTextStyle(TSThemeStore *store, NSString *modernKey, NSString *cssKey) {
    for (TSTheme *theme in [store themesForArtwork:[modernKey isEqual:@"BadgeSettings"] ? TSBadgesKey : TSAppIconsEnabledKey]) {
        id value = theme.info[modernKey];
        if ([modernKey isEqual:@"CalendarIconDaySettings"] || [modernKey isEqual:@"CalendarIconDateSettings"]) {
            NSMutableDictionary *normalized = [TSNormalizeCalendarStyle(value) mutableCopy];
            NSNumber *weight = normalized[@"FontWeight"];
            if (weight.doubleValue >= 100) normalized[@"FontWeight"] = TSUIKitWeight(weight);
            value = normalized;
        }
        if (![value isKindOfClass:NSDictionary.class] && [modernKey isEqual:@"BadgeSettings"])
            value = theme.info[@"ThemeLib-BadgeSettings"];
        if ([value isKindOfClass:NSDictionary.class] &&
            ([TSLabelStyle styleWithDictionary:value].hasAnyValue || TSStyleColor(value[@"TextColor"]) ||
             TSStyleColor(value[@"ShadowColor"]))) return value;
        NSDictionary *css = TSParseTextCSS(theme.info[cssKey]);
        if (css) return css;
    }
    return nil;
}
