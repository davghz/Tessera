// Typed SpringBoard options and the small recognised WinterBoard CSS subset.
// THEME-FORMAT.md corrections 4-5: each top-level option is resolved independently, first theme
// wins, whole dictionaries stay whole, and absent is distinct from an explicit zero/false.
#import "TSInternal.h"

#include <ctype.h>
#include <stdlib.h>

#pragma mark - Colours

@implementation TSColor

- (instancetype)initWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _red = red;
    _green = green;
    _blue = blue;
    _alpha = alpha;
    _cssString = [NSString stringWithFormat:@"rgba(%ld,%ld,%ld,%.3f)",
                                            (long)llround(red * 255.0),
                                            (long)llround(green * 255.0),
                                            (long)llround(blue * 255.0),
                                            (double)alpha];
    return self;
}

static BOOL TSHexDigit(unichar c, unsigned *value) {
    if (c >= '0' && c <= '9') {
        *value = (unsigned)(c - '0');
        return YES;
    }
    if (c >= 'a' && c <= 'f') {
        *value = (unsigned)(c - 'a' + 10);
        return YES;
    }
    if (c >= 'A' && c <= 'F') {
        *value = (unsigned)(c - 'A' + 10);
        return YES;
    }
    return NO;
}

static BOOL TSHexComponent(NSString *string, NSUInteger location, NSUInteger length, CGFloat *out) {
    unsigned total = 0;
    for (NSUInteger i = 0; i < length; i++) {
        unsigned value = 0;
        if (!TSHexDigit([string characterAtIndex:location + i], &value)) {
            return NO;
        }
        total = total * 16u + value;
    }
    NSUInteger maximum = (length == 1) ? 15u : ((1u << (4u * length)) - 1u);
    *out = maximum > 0 ? (CGFloat)total / (CGFloat)maximum : 0.0;
    return YES;
}

+ (nullable instancetype)colorWithCSSString:(NSString *)string {
    if (![string isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *value = [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *lower = value.lowercaseString;
    if (lower.length == 0) {
        return nil;
    }

    NSDictionary<NSString *, NSArray<NSNumber *> *> *named = @{
        @"black": @[ @0, @0, @0, @1 ],
        @"white": @[ @1, @1, @1, @1 ],
        @"red": @[ @1, @0, @0, @1 ],
        @"green": @[ @0, @0.5, @0, @1 ],
        @"blue": @[ @0, @0, @1, @1 ],
        @"yellow": @[ @1, @1, @0, @1 ],
        @"orange": @[ @1, @0.5, @0, @1 ],
        @"purple": @[ @0.5, @0, @0.5, @1 ],
        @"gray": @[ @0.5, @0.5, @0.5, @1 ],
        @"grey": @[ @0.5, @0.5, @0.5, @1 ],
        @"lightgray": @[ @0.75, @0.75, @0.75, @1 ],
        @"darkgray": @[ @0.25, @0.25, @0.25, @1 ],
        @"silver": @[ @0.752941, @0.752941, @0.752941, @1 ],
        @"maroon": @[ @0.501961, @0, @0, @1 ],
        @"navy": @[ @0, @0, @0.501961, @1 ],
        @"teal": @[ @0, @0.501961, @0.501961, @1 ],
        @"olive": @[ @0.501961, @0.501961, @0, @1 ],
        @"lime": @[ @0, @1, @0, @1 ],
        @"aqua": @[ @0, @1, @1, @1 ],
        @"cyan": @[ @0, @1, @1, @1 ],
        @"magenta": @[ @1, @0, @1, @1 ],
        @"fuchsia": @[ @1, @0, @1, @1 ],
        @"pink": @[ @1, @0.752941, @0.796078, @1 ],
        @"brown": @[ @0.647059, @0.164706, @0.164706, @1 ],
        @"gold": @[ @1, @0.843137, @0, @1 ],
        @"khaki": @[ @0.941176, @0.901961, @0.549020, @1 ],
        @"beige": @[ @0.960784, @0.960784, @0.862745, @1 ],
        @"ivory": @[ @1, @1, @0.941176, @1 ],
        @"tan": @[ @0.823529, @0.705882, @0.549020, @1 ],
        @"wheat": @[ @0.960784, @0.870588, @0.701961, @1 ],
        @"burlywood": @[ @0.870588, @0.721569, @0.529412, @1 ],
        @"chocolate": @[ @0.823529, @0.411765, @0.117647, @1 ],
        @"coral": @[ @1, @0.498039, @0.313725, @1 ],
        @"salmon": @[ @0.980392, @0.501961, @0.447059, @1 ],
        @"crimson": @[ @0.862745, @0.078431, @0.235294, @1 ],
        @"indigo": @[ @0.294118, @0, @0.509804, @1 ],
        @"violet": @[ @0.933333, @0.509804, @0.933333, @1 ],
        @"orchid": @[ @0.854902, @0.439216, @0.839216, @1 ],
        @"plum": @[ @0.866667, @0.627451, @0.866667, @1 ],
        @"turquoise": @[ @0.250980, @0.878431, @0.815686, @1 ],
        @"skyblue": @[ @0.529412, @0.807843, @0.921569, @1 ],
        @"steelblue": @[ @0.274510, @0.509804, @0.705882, @1 ],
        @"royalblue": @[ @0.254902, @0.411765, @0.882353, @1 ],
        @"forestgreen": @[ @0.133333, @0.545098, @0.133333, @1 ],
        @"seagreen": @[ @0.180392, @0.545098, @0.341176, @1 ],
        @"limegreen": @[ @0.196078, @0.803922, @0.196078, @1 ],
        @"darkorange": @[ @1, @0.549020, @0, @1 ],
        @"orangered": @[ @1, @0.270588, @0, @1 ],
        @"goldenrod": @[ @0.854902, @0.647059, @0.125490, @1 ],
        @"clear": @[ @0, @0, @0, @0 ],
        @"transparent": @[ @0, @0, @0, @0 ],
    };
    NSArray<NSNumber *> *entry = named[lower];
    if (entry != nil) {
        TSColor *color = [[TSColor alloc] initWithRed:entry[0].doubleValue
                                                green:entry[1].doubleValue
                                                 blue:entry[2].doubleValue
                                                alpha:entry[3].doubleValue];
        return color;
    }

    if ([value hasPrefix:@"#"]) {
        NSString *hex = [value substringFromIndex:1];
        if (hex.length == 3 || hex.length == 4) {
            CGFloat r = 0, g = 0, b = 0, a = 1;
            if (TSHexComponent(hex, 0, 1, &r) && TSHexComponent(hex, 1, 1, &g) &&
                TSHexComponent(hex, 2, 1, &b) &&
                (hex.length == 3 || TSHexComponent(hex, 3, 1, &a))) {
                return [[TSColor alloc] initWithRed:r green:g blue:b alpha:a];
            }
            return nil;
        }
        if (hex.length == 6 || hex.length == 8) {
            CGFloat r = 0, g = 0, b = 0, a = 1;
            if (TSHexComponent(hex, 0, 2, &r) && TSHexComponent(hex, 2, 2, &g) &&
                TSHexComponent(hex, 4, 2, &b) &&
                (hex.length == 6 || TSHexComponent(hex, 6, 2, &a))) {
                return [[TSColor alloc] initWithRed:r green:g blue:b alpha:a];
            }
            return nil;
        }
        return nil;
    }

    NSString *function = nil;
    NSString *arguments = nil;
    if ([lower hasPrefix:@"rgba("] && [lower hasSuffix:@")"]) {
        function = @"rgba";
        arguments = [value substringWithRange:NSMakeRange(5, value.length - 6)];
    } else if ([lower hasPrefix:@"rgb("] && [lower hasSuffix:@")"]) {
        function = @"rgb";
        arguments = [value substringWithRange:NSMakeRange(4, value.length - 5)];
    }
    if (function != nil) {
        NSArray<NSString *> *parts = [arguments componentsSeparatedByString:@","];
        if (parts.count != 3 && parts.count != 4) {
            return nil;
        }
        CGFloat components[4] = { 0, 0, 0, 1 };
        for (NSUInteger i = 0; i < parts.count; i++) {
            NSString *piece = [parts[i] stringByTrimmingCharactersInSet:
                                             [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            BOOL percent = [piece hasSuffix:@"%"];
            if (percent) {
                piece = [piece substringToIndex:piece.length - 1];
            }
            char *end = NULL;
            double number = strtod(piece.UTF8String, &end);
            if (end == NULL || *end != '\0') {
                return nil;
            }
            if (i < 3) {
                components[i] = percent ? number / 100.0 : number / 255.0;
            } else {
                components[i] = percent ? number / 100.0 : number;
            }
        }
        return [[TSColor alloc] initWithRed:components[0]
                                      green:components[1]
                                       blue:components[2]
                                      alpha:components[3]];
    }
    return nil;
}

@end

#pragma mark - Label styles

static NSNumber *_Nullable TSNumberFromValue(id value) {
    if ([value isKindOfClass:[NSNumber class]]) {
        return (NSNumber *)value;
    }
    if (![value isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *string = [(NSString *)value stringByTrimmingCharactersInSet:
                                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while (string.length > 0 &&
           ([[string lowercaseString] hasSuffix:@"px"] || [[string lowercaseString] hasSuffix:@"pt"])) {
        string = [string substringToIndex:string.length - 2];
    }
    if (string.length == 0) {
        return nil;
    }
    char *end = NULL;
    double number = strtod(string.UTF8String, &end);
    if (end == NULL || *end != '\0') {
        return nil;
    }
    return @(number);
}

static NSNumber *_Nullable TSFontWeightFromValue(id value) {
    if ([value isKindOfClass:[NSNumber class]]) {
        return (NSNumber *)value;
    }
    if (![value isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *lower = [(NSString *)value lowercaseString];
    if ([lower isEqualToString:@"normal"]) {
        return @400;
    }
    if ([lower isEqualToString:@"bold"]) {
        return @700;
    }
    if ([lower isEqualToString:@"lighter"]) {
        return @300;
    }
    if ([lower isEqualToString:@"bolder"]) {
        return @800;
    }
    return TSNumberFromValue(value);
}

static NSString *_Nullable TSLabelCaseFromValue(id value) {
    if (![value isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *lower = [(NSString *)value lowercaseString];
    if ([lower isEqualToString:@"uppercase"] || [lower isEqualToString:@"lowercase"]) {
        return lower;
    }
    return nil;
}

@interface TSLabelStyle ()
@property(nonatomic, readwrite, nullable) NSString *fontName;
@property(nonatomic, readwrite, nullable) NSNumber *fontSize;
@property(nonatomic, readwrite, nullable) NSNumber *fontWeight;
@property(nonatomic, readwrite, nullable) TSColor *textColor;
@property(nonatomic, readwrite, nullable) NSString *textCase;
@property(nonatomic, readwrite, nullable) NSNumber *textXOffset;
@property(nonatomic, readwrite, nullable) NSNumber *textYOffset;
@property(nonatomic, readwrite, nullable) NSNumber *widthChange;
@property(nonatomic, readwrite, nullable) NSNumber *heightChange;
@property(nonatomic, readwrite, nullable) TSColor *shadowColor;
@property(nonatomic, readwrite, nullable) NSNumber *shadowXOffset;
@property(nonatomic, readwrite, nullable) NSNumber *shadowYOffset;
@property(nonatomic, readwrite, nullable) NSNumber *shadowBlurRadius;
@property(nonatomic, readwrite, nullable) NSNumber *opacity;
@property(nonatomic, readwrite, nullable) NSNumber *letterSpacing;
@end

@implementation TSLabelStyle

- (instancetype)initWithFontName:(nullable NSString *)fontName
                        fontSize:(nullable NSNumber *)fontSize
                      fontWeight:(nullable NSNumber *)fontWeight
                       textColor:(nullable TSColor *)textColor
                        textCase:(nullable NSString *)textCase
                     textXOffset:(nullable NSNumber *)textXOffset
                     textYOffset:(nullable NSNumber *)textYOffset
                     widthChange:(nullable NSNumber *)widthChange
                    heightChange:(nullable NSNumber *)heightChange
                     shadowColor:(nullable TSColor *)shadowColor
                  shadowXOffset:(nullable NSNumber *)shadowXOffset
                  shadowYOffset:(nullable NSNumber *)shadowYOffset
               shadowBlurRadius:(nullable NSNumber *)shadowBlurRadius
                        opacity:(nullable NSNumber *)opacity
                  letterSpacing:(nullable NSNumber *)letterSpacing {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _fontName = [fontName copy];
    _fontSize = fontSize;
    _fontWeight = fontWeight;
    _textColor = textColor;
    _textCase = [textCase copy];
    _textXOffset = textXOffset;
    _textYOffset = textYOffset;
    _widthChange = widthChange;
    _heightChange = heightChange;
    _shadowColor = shadowColor;
    _shadowXOffset = shadowXOffset;
    _shadowYOffset = shadowYOffset;
    _shadowBlurRadius = shadowBlurRadius;
    _opacity = opacity;
    _letterSpacing = letterSpacing;
    return self;
}

- (BOOL)hasShadow {
    return _shadowColor != nil || _shadowXOffset != nil || _shadowYOffset != nil ||
           _shadowBlurRadius != nil;
}

- (BOOL)hasAnyValue {
    return _fontName != nil || _fontSize != nil || _fontWeight != nil || _textColor != nil ||
           _textCase != nil || _textXOffset != nil || _textYOffset != nil ||
           _widthChange != nil || _heightChange != nil || _opacity != nil ||
           _letterSpacing != nil || self.hasShadow;
}

+ (instancetype)styleWithDictionary:(nullable NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:[NSDictionary class]]) {
        return [[self alloc] initWithFontName:nil fontSize:nil fontWeight:nil textColor:nil
                                      textCase:nil textXOffset:nil textYOffset:nil
                                   widthChange:nil heightChange:nil shadowColor:nil
                                 shadowXOffset:nil shadowYOffset:nil shadowBlurRadius:nil
                                      opacity:nil letterSpacing:nil];
    }
    NSString *fontName = nil;
    id rawFontName = dictionary[TSFormatValue(TSFormatFontNameKey)];
    if ([rawFontName isKindOfClass:[NSString class]]) {
        fontName = rawFontName;
    }
    NSNumber *fontSize = TSNumberFromValue(dictionary[TSFormatValue(TSFormatFontSizeKey)]);
    NSNumber *fontWeight = TSFontWeightFromValue(dictionary[TSFormatValue(TSFormatFontWeightKey)]);
    TSColor *textColor = nil;
    id rawTextColor = dictionary[TSFormatValue(TSFormatTextColorKey)];
    if ([rawTextColor isKindOfClass:[NSString class]]) {
        textColor = [TSColor colorWithCSSString:rawTextColor];
    }
    NSString *textCase = TSLabelCaseFromValue(dictionary[TSFormatValue(TSFormatTextCaseKey)]);
    NSNumber *textX = TSNumberFromValue(dictionary[TSFormatValue(TSFormatTextXoffsetKey)]);
    NSNumber *textY = TSNumberFromValue(dictionary[TSFormatValue(TSFormatTextYoffsetKey)]);
    NSNumber *widthChange = TSNumberFromValue(dictionary[TSFormatValue(TSFormatWidthChangeKey)]);
    NSNumber *heightChange = TSNumberFromValue(dictionary[TSFormatValue(TSFormatHeightChangeKey)]);
    TSColor *shadowColor = nil;
    id rawShadowColor = dictionary[TSFormatValue(TSFormatShadowColorKey)];
    if ([rawShadowColor isKindOfClass:[NSString class]]) {
        shadowColor = [TSColor colorWithCSSString:rawShadowColor];
    }
    NSNumber *shadowX = TSNumberFromValue(dictionary[TSFormatValue(TSFormatShadowXoffsetKey)]);
    NSNumber *shadowY = TSNumberFromValue(dictionary[TSFormatValue(TSFormatShadowYoffsetKey)]);
    NSNumber *shadowBlur = TSNumberFromValue(dictionary[TSFormatValue(TSFormatShadowBlurRadiusKey)]);
    return [[self alloc] initWithFontName:fontName fontSize:fontSize fontWeight:fontWeight
                                textColor:textColor textCase:textCase textXOffset:textX
                              textYOffset:textY widthChange:widthChange heightChange:heightChange
                              shadowColor:shadowColor shadowXOffset:shadowX shadowYOffset:shadowY
                         shadowBlurRadius:shadowBlur opacity:nil letterSpacing:nil];
}

static NSArray<NSString *> *TSCSSTokens(NSString *string) {
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    NSMutableString *current = [NSMutableString string];
    NSInteger depth = 0;
    for (NSUInteger i = 0; i < string.length; i++) {
        unichar c = [string characterAtIndex:i];
        if (c == '(') {
            depth++;
        } else if (c == ')' && depth > 0) {
            depth--;
        }
        if (depth == 0 && [[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:c]) {
            if (current.length > 0) {
                [tokens addObject:[current copy]];
                [current setString:@""];
            }
            continue;
        }
        [current appendFormat:@"%C", c];
    }
    if (current.length > 0) {
        [tokens addObject:[current copy]];
    }
    return tokens;
}

static NSString *TSUnquote(NSString *string) {
    NSString *value = [string stringByTrimmingCharactersInSet:
                                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (value.length >= 2 &&
        (( [value hasPrefix:@"\""] && [value hasSuffix:@"\""]) ||
         ( [value hasPrefix:@"'"] && [value hasSuffix:@"'"]))) {
        return [value substringWithRange:NSMakeRange(1, value.length - 2)];
    }
    return value;
}

// WinterBoard hands us WebKit-style declaration strings. A commented-out declaration must not
// leak into the next one when the comment itself contains a semicolon (the Saurik demo does).
static NSString *TSCSSWithoutComments(NSString *css) {
    if (![css isKindOfClass:[NSString class]] || [css rangeOfString:@"/*"].location == NSNotFound) {
        return css;
    }
    NSMutableString *output = [NSMutableString stringWithCapacity:css.length];
    NSUInteger cursor = 0;
    while (cursor < css.length) {
        NSRange open = [css rangeOfString:@"/*" options:0 range:NSMakeRange(cursor, css.length - cursor)];
        if (open.location == NSNotFound) {
            [output appendString:[css substringFromIndex:cursor]];
            break;
        }
        [output appendString:[css substringWithRange:NSMakeRange(cursor, open.location - cursor)]];
        NSUInteger after = NSMaxRange(open);
        NSRange close = [css rangeOfString:@"*/" options:0 range:NSMakeRange(after, css.length - after)];
        if (close.location == NSNotFound) {
            break;
        }
        cursor = NSMaxRange(close);
    }
    return output;
}

+ (instancetype)styleWithCSSString:(nullable NSString *)css {
    css = TSCSSWithoutComments(css);
    NSString *fontName = nil;
    NSNumber *fontSize = nil;
    NSNumber *fontWeight = nil;
    TSColor *textColor = nil;
    NSString *textCase = nil;
    NSNumber *textX = nil;
    NSNumber *textY = nil;
    NSNumber *widthChange = nil;
    NSNumber *heightChange = nil;
    TSColor *shadowColor = nil;
    NSNumber *shadowX = nil;
    NSNumber *shadowY = nil;
    NSNumber *shadowBlur = nil;
    NSNumber *opacity = nil;
    NSNumber *letterSpacing = nil;

    if ([css isKindOfClass:[NSString class]]) {
        for (NSString *declaration in [css componentsSeparatedByString:@";"]) {
            NSRange colon = [declaration rangeOfString:@":"];
            if (colon.location == NSNotFound) {
                continue;
            }
            NSString *property = [[declaration substringToIndex:colon.location]
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
            NSString *rawValue = [[declaration substringFromIndex:colon.location + 1]
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (rawValue.length == 0) {
                continue;
            }
            if ([property isEqualToString:@"color"] || [property isEqualToString:@"text-color"] ||
                [property isEqualToString:@"foreground-color"]) {
                textColor = [TSColor colorWithCSSString:rawValue];
            } else if ([property isEqualToString:@"font-family"]) {
                NSMutableArray<NSString *> *families = [NSMutableArray array];
                for (NSString *token in TSCSSTokens(rawValue)) {
                    NSString *family = TSUnquote(token);
                    if (family.length > 0) {
                        [families addObject:family];
                    }
                }
                fontName = [families componentsJoinedByString:@" "];
            } else if ([property isEqualToString:@"font-size"]) {
                fontSize = TSNumberFromValue(rawValue);
            } else if ([property isEqualToString:@"font-weight"]) {
                fontWeight = TSFontWeightFromValue(rawValue);
            } else if ([property isEqualToString:@"text-transform"]) {
                textCase = TSLabelCaseFromValue(rawValue);
            } else if ([property isEqualToString:@"text-x-offset"] ||
                       [property isEqualToString:@"text-xoffset"] || [property isEqualToString:@"left"]) {
                textX = TSNumberFromValue(rawValue);
            } else if ([property isEqualToString:@"text-y-offset"] ||
                       [property isEqualToString:@"text-yoffset"] || [property isEqualToString:@"top"]) {
                textY = TSNumberFromValue(rawValue);
            } else if ([property isEqualToString:@"width-change"] || [property isEqualToString:@"width"]) {
                widthChange = TSNumberFromValue(rawValue);
            } else if ([property isEqualToString:@"height-change"] || [property isEqualToString:@"height"]) {
                heightChange = TSNumberFromValue(rawValue);
            } else if ([property isEqualToString:@"opacity"]) {
                opacity = TSNumberFromValue(rawValue);
            } else if ([property isEqualToString:@"letter-spacing"]) {
                letterSpacing = TSNumberFromValue(rawValue);
            } else if ([property isEqualToString:@"text-shadow"]) {
                NSArray<NSString *> *tokens = TSCSSTokens(rawValue);
                NSMutableArray<NSNumber *> *numbers = [NSMutableArray array];
                for (NSString *token in tokens) {
                    NSNumber *number = TSNumberFromValue(token);
                    if (number != nil) {
                        [numbers addObject:number];
                    } else {
                        TSColor *color = [TSColor colorWithCSSString:token];
                        if (color != nil) {
                            shadowColor = color;
                        }
                    }
                }
                if (numbers.count > 0) {
                    shadowX = numbers[0];
                }
                if (numbers.count > 1) {
                    shadowY = numbers[1];
                }
                if (numbers.count > 2) {
                    shadowBlur = numbers[2];
                }
            } else if ([property isEqualToString:@"font"]) {
                NSArray<NSString *> *tokens = TSCSSTokens(rawValue);
                NSMutableArray<NSString *> *families = [NSMutableArray array];
                for (NSString *token in tokens) {
                    NSNumber *number = TSNumberFromValue(token);
                    if (number != nil && (([token.lowercaseString hasSuffix:@"px"] ||
                                            [token.lowercaseString hasSuffix:@"pt"]))) {
                        fontSize = number;
                        continue;
                    }
                    NSNumber *weight = TSFontWeightFromValue(token);
                    if (weight != nil && [token.lowercaseString isEqualToString:@"bold"]) {
                        fontWeight = weight;
                        continue;
                    }
                    if ([token.lowercaseString isEqualToString:@"normal"] ||
                        [token.lowercaseString isEqualToString:@"italic"] ||
                        [token.lowercaseString isEqualToString:@"oblique"]) {
                        continue;
                    }
                    [families addObject:TSUnquote(token)];
                }
                if (families.count > 0) {
                    fontName = [families componentsJoinedByString:@" "];
                }
            }
        }
    }

    return [[self alloc] initWithFontName:fontName fontSize:fontSize fontWeight:fontWeight
                                textColor:textColor textCase:textCase textXOffset:textX
                              textYOffset:textY widthChange:widthChange heightChange:heightChange
                              shadowColor:shadowColor shadowXOffset:shadowX shadowYOffset:shadowY
                         shadowBlurRadius:shadowBlur opacity:opacity letterSpacing:letterSpacing];
}

@end

#pragma mark - Option helpers

static NSNumber *_Nullable TSOptionalBool(NSArray<TSTheme *> *themes, NSString *key) {
    BOOL found = NO;
    BOOL value = TSFirstBool(themes, key, NO, &found);
    return found ? @(value) : nil;
}

static NSNumber *_Nullable TSOptionalNumber(NSArray<TSTheme *> *themes, NSString *key) {
    for (TSTheme *theme in themes) {
        id value = theme.info[key];
        if (value == nil) {
            continue;
        }
        return TSNumberFromValue(value);
    }
    return nil;
}

static NSURL *_Nullable TSBundleAsset(TSTheme *theme,
                                      NSString *bundleID,
                                      NSString *baseName,
                                      CGFloat scale,
                                      TSDeviceIdiom idiom) {
    NSString *directory = [NSString stringWithFormat:TSFormatValue(TSFormatBundleDirectoryPath), bundleID];
    for (NSNumber *scaleNumber in TSSortedScalesDescending(scale)) {
        NSURL *URL = [theme ts_firstURLInDirectory:directory
                                          baseName:baseName
                                          suffixes:TSSuffixesForScale(scaleNumber.integerValue, idiom)
                                        extensions:@[ @"png" ]];
        if (URL != nil) {
            return URL;
        }
    }
    return nil;
}

static NSURL *_Nullable TSFirstDockAsset(NSArray<TSTheme *> *themes,
                                         NSArray<NSString *> *baseNames,
                                         CGFloat scale,
                                         TSDeviceIdiom idiom) {
    NSString *springBoard = TSFormatValue(TSFormatSpringBoardBundleIdentifier);
    for (TSTheme *theme in themes) {
        for (NSString *baseName in baseNames) {
            NSURL *URL = TSBundleAsset(theme, springBoard, baseName, scale, idiom);
            if (URL != nil) {
                return URL;
            }
        }
    }
    return nil;
}

static NSURL *_Nullable TSFirstBadgeAsset(NSArray<TSTheme *> *themes,
                                          CGFloat scale,
                                          TSDeviceIdiom idiom) {
    return TSFirstDockAsset(themes,
                            @[ TSFormatValue(TSFormatBadgeBackgroundBaseName) ],
                            scale, idiom);
}

static NSURL *_Nullable TSFirstRootDock(NSArray<TSTheme *> *themes) {
    NSString *name = TSFormatValue(TSFormatSummerBoardDockName);
    for (TSTheme *theme in themes) {
        NSURL *URL = [theme ts_URLForRelativePath:[name stringByAppendingPathExtension:@"png"]];
        if (URL != nil) {
            return URL;
        }
    }
    return nil;
}

TSDockOptions *TSResolveDockOptions(NSArray<TSTheme *> *activeThemes,
                                    TSDeviceIdiom idiom,
                                    CGFloat scale,
                                    NSString *_Nullable screenSuffix) {
    NSString *normalized = screenSuffix;
    if (normalized.length > 0 && ![normalized hasPrefix:@"-"]) {
        normalized = [@"-" stringByAppendingString:normalized];
    }
    NSMutableArray<NSString *> *maskNames = [NSMutableArray array];
    NSMutableArray<NSString *> *overlayNames = [NSMutableArray array];
    NSMutableArray<NSString *> *backgroundNames = [NSMutableArray array];
    if (normalized.length > 0) {
        [maskNames addObject:[TSFormatValue(TSFormatModernDockMaskBaseName)
                              stringByAppendingString:normalized]];
        [maskNames addObject:[TSFormatValue(TSFormatDockMaskAliasBaseName)
                              stringByAppendingString:normalized]];
        [overlayNames addObject:[TSFormatValue(TSFormatModernDockOverlayBaseName)
                                 stringByAppendingString:normalized]];
        [backgroundNames addObject:[TSFormatValue(TSFormatDockBackgroundBaseName)
                                    stringByAppendingString:normalized]];
        [backgroundNames addObject:[TSFormatValue(TSFormatDockAliasBaseName)
                                    stringByAppendingString:normalized]];
    }
    [maskNames addObject:TSFormatValue(TSFormatModernDockMaskBaseName)];
    [maskNames addObject:TSFormatValue(TSFormatDockMaskAliasBaseName)];
    [overlayNames addObject:TSFormatValue(TSFormatModernDockOverlayBaseName)];
    [backgroundNames addObject:TSFormatValue(TSFormatDockBackgroundBaseName)];
    [backgroundNames addObject:TSFormatValue(TSFormatDockAliasBaseName)];
    // Historical WinterBoard remapped old packs onto SBDockBG-old. A theme that only carried
    // that name must still beat a lower theme's modern plate (WB-15).
    [backgroundNames addObject:TSFormatValue(TSFormatDockBackgroundOldBaseName)];

    NSURL *background = TSFirstDockAsset(activeThemes, backgroundNames, scale, idiom);
    if (background == nil) {
        background = TSFirstRootDock(activeThemes);
    }
    NSURL *mask = TSFirstDockAsset(activeThemes, maskNames, scale, idiom);
    NSURL *overlay = TSFirstDockAsset(activeThemes, overlayNames, scale, idiom);
    NSURL *reflectionHeight = TSFirstDockAsset(activeThemes,
                                               @[ TSFormatValue(TSFormatDockReflectionHeightBaseName) ],
                                               scale, idiom);

    return [[TSDockOptions alloc]
        initWithBackgroundURL:background
                      maskURL:mask
                   overlayURL:overlay
                     dockMode:TSOptionalNumber(activeThemes, TSFormatValue(TSFormatDockModeKey))
              hideDockLabels:TSOptionalBool(activeThemes, TSFormatValue(TSFormatHideDockLabelsKey))
            dockReflectIcons:TSOptionalBool(activeThemes, TSFormatValue(TSFormatDockReflectIconsKey))
             dockReflections:TSOptionalBool(activeThemes, TSFormatValue(TSFormatDockReflectionsKey))
         dockBlurReflections:TSOptionalBool(activeThemes, TSFormatValue(TSFormatDockBlurReflectionsKey))
        dockReflectionOffset:TSOptionalNumber(activeThemes, TSFormatValue(TSFormatDockReflectionOffsetKey))
   dockBlurReflectionsFactor:TSOptionalNumber(activeThemes, TSFormatValue(TSFormatDockBlurReflectionsFactorKey))
   floatyDockBackgroundRadius:TSOptionalNumber(activeThemes, TSFormatValue(TSFormatFloatyDockBackgroundRadiusKey))
          reflectionHeightURL:reflectionHeight
             reflectionHeight:TSOptionalNumber(activeThemes, TSFormatValue(TSFormatDockReflectionHeightKey))
              reflectionAlpha:TSOptionalNumber(activeThemes, TSFormatValue(TSFormatDockReflectionAlphaKey))
                  dockOffsetX:TSOptionalNumber(activeThemes, TSFormatValue(TSFormatDockOffsetXKey))
                  dockOffsetY:TSOptionalNumber(activeThemes, TSFormatValue(TSFormatDockOffsetYKey))
                    dockScale:TSOptionalNumber(activeThemes, TSFormatValue(TSFormatDockScaleKey))];
}

static TSLabelStyle *_Nullable TSResolveLabelStyle(NSArray<TSTheme *> *themes,
                                                   NSString *modernKey,
                                                   NSString *cssKey,
                                                   NSDictionary *_Nullable *_Nullable settingsOut) {
    if (settingsOut != NULL) {
        *settingsOut = nil;
    }
    for (TSTheme *theme in themes) {
        id modern = theme.info[modernKey];
        if ([modern isKindOfClass:[NSDictionary class]]) {
            if (settingsOut != NULL) {
                *settingsOut = (NSDictionary *)modern;
            }
            return [TSLabelStyle styleWithDictionary:(NSDictionary *)modern];
        }
        id css = theme.info[cssKey];
        if ([css isKindOfClass:[NSString class]]) {
            return [TSLabelStyle styleWithCSSString:(NSString *)css];
        }
    }
    return nil;
}

TSBadgeOptions *TSResolveBadgeOptions(NSArray<TSTheme *> *activeThemes, TSDeviceIdiom idiom, CGFloat scale) {
    NSDictionary *settings = nil;
    TSLabelStyle *style = TSResolveLabelStyle(activeThemes,
                                              TSFormatValue(TSFormatBadgeSettingsKey),
                                              TSFormatValue(TSFormatBadgeStyleKey),
                                              &settings);
    if (style == nil) {
        // ThemeLib-BadgeSettings is Anemone's alias; keep it a separate top-level option.
        style = TSResolveLabelStyle(activeThemes,
                                    TSFormatValue(TSFormatThemeLibBadgeSettingsKey),
                                    TSFormatValue(TSFormatBadgeStyleKey),
                                    &settings);
    }
    NSURL *background = TSFirstBadgeAsset(activeThemes, scale, idiom);
    return [[TSBadgeOptions alloc] initWithBackgroundURL:background style:style settings:settings];
}

TSLabelOptions *TSResolveLabelOptions(NSArray<TSTheme *> *activeThemes) {
    NSDictionary *dockedSettings = nil;
    NSDictionary *undockedSettings = nil;
    TSLabelStyle *docked = TSResolveLabelStyle(activeThemes,
                                               TSFormatValue(TSFormatIconLabelSettingsKey),
                                               TSFormatValue(TSFormatDockedIconLabelStyleKey),
                                               &dockedSettings);
    TSLabelStyle *undocked = TSResolveLabelStyle(activeThemes,
                                                 TSFormatValue(TSFormatIconLabelSettingsKey),
                                                 TSFormatValue(TSFormatUndockedIconLabelStyleKey),
                                                 &undockedSettings);
    (void)dockedSettings;
    (void)undockedSettings;
    NSNumber *undockedLabels = TSOptionalBool(activeThemes,
                                              TSFormatValue(TSFormatUndockedIconLabelsKey));
    NSNumber *iconAlpha = TSOptionalNumber(activeThemes, TSFormatValue(TSFormatIconAlphaKey));
    if (iconAlpha.doubleValue < 0.0 || iconAlpha.doubleValue > 1.0) {
        iconAlpha = nil;
    }
    return [[TSLabelOptions alloc] initWithDockedStyle:docked undockedStyle:undocked
                                    undockedIconLabels:undockedLabels iconAlpha:iconAlpha];
}

#pragma mark - Option objects

@implementation TSDockOptions
- (instancetype)initWithBackgroundURL:(nullable NSURL *)backgroundURL
                             maskURL:(nullable NSURL *)maskURL
                          overlayURL:(nullable NSURL *)overlayURL
                            dockMode:(nullable NSNumber *)dockMode
                     hideDockLabels:(nullable NSNumber *)hideDockLabels
                   dockReflectIcons:(nullable NSNumber *)dockReflectIcons
                    dockReflections:(nullable NSNumber *)dockReflections
                dockBlurReflections:(nullable NSNumber *)dockBlurReflections
               dockReflectionOffset:(nullable NSNumber *)dockReflectionOffset
          dockBlurReflectionsFactor:(nullable NSNumber *)dockBlurReflectionsFactor
          floatyDockBackgroundRadius:(nullable NSNumber *)floatyDockBackgroundRadius
                 reflectionHeightURL:(nullable NSURL *)reflectionHeightURL
                    reflectionHeight:(nullable NSNumber *)reflectionHeight
                     reflectionAlpha:(nullable NSNumber *)reflectionAlpha
                         dockOffsetX:(nullable NSNumber *)dockOffsetX
                         dockOffsetY:(nullable NSNumber *)dockOffsetY
                           dockScale:(nullable NSNumber *)dockScale {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _backgroundURL = backgroundURL;
    _maskURL = maskURL;
    _overlayURL = overlayURL;
    _dockMode = dockMode;
    _hideDockLabels = hideDockLabels;
    _dockReflectIcons = dockReflectIcons;
    _dockReflections = dockReflections;
    _dockBlurReflections = dockBlurReflections;
    _dockReflectionOffset = dockReflectionOffset;
    _dockBlurReflectionsFactor = dockBlurReflectionsFactor;
    _floatyDockBackgroundRadius = floatyDockBackgroundRadius;
    _reflectionHeightURL = reflectionHeightURL;
    _reflectionHeight = reflectionHeight;
    _reflectionAlpha = reflectionAlpha;
    _dockOffsetX = dockOffsetX;
    _dockOffsetY = dockOffsetY;
    _dockScale = dockScale;
    return self;
}
@end

@implementation TSBadgeOptions
- (instancetype)initWithBackgroundURL:(nullable NSURL *)backgroundURL
                               style:(nullable TSLabelStyle *)style
                            settings:(nullable NSDictionary *)settings {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _backgroundURL = backgroundURL;
    _style = style;
    _settings = [settings copy];
    return self;
}
@end

@implementation TSLabelOptions
- (instancetype)initWithDockedStyle:(nullable TSLabelStyle *)dockedStyle
                     undockedStyle:(nullable TSLabelStyle *)undockedStyle
               undockedIconLabels:(nullable NSNumber *)undockedIconLabels
                          iconAlpha:(nullable NSNumber *)iconAlpha {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _dockedStyle = dockedStyle;
    _undockedStyle = undockedStyle;
    _undockedIconLabels = undockedIconLabels;
    _iconAlpha = iconAlpha;
    return self;
}
@end

@implementation TSPageDotOptions
- (instancetype)initWithCurrentURL:(nullable NSURL *)currentURL
                          pagesURL:(nullable NSURL *)pagesURL
               spotlightCurrentURL:(nullable NSURL *)spotlightCurrentURL
                 spotlightPagesURL:(nullable NSURL *)spotlightPagesURL {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _currentURL = currentURL;
    _pagesURL = pagesURL;
    _spotlightCurrentURL = spotlightCurrentURL;
    _spotlightPagesURL = spotlightPagesURL;
    return self;
}
@end
