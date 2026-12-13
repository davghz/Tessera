// CalendarUIKit renders the weekday and the day number as two separate passes on the stock
// base icon. Replacing those passes keeps the native backdrop, shape, size and cache behavior,
// so a component that supplies only typography never needs to bake a background or a date.
//
// The hooks are installed lazily: only a request that actually resolved a Calendar style pays
// for loading CalendarUIKit early, and every pass is further gated by a per-thread flag set
// around one native Calendar leaf generation.
#import "TSCalendarLive.h"
#import "TSCalendarArtwork.h"
#import "TSTextStyle.h"
#import <dlfcn.h>

static __thread NSInteger gCalendarDrawingDepth;
static BOOL gGeneratorChecked;
static BOOL gObjectChecked;
static BOOL gDidDlopen;
static NSLock *gCalendarInstallLock;
static void (*gGeneratorDay)(id, SEL);
static void (*gGeneratorDate)(id, SEL);
static void (*gObjectDay)(id, SEL);
static void (*gObjectDate)(id, SEL);

static NSDictionary *TSCalendarStyle(BOOL weekday) {
    return TSResolveTextStyle(TSStore(),
        weekday ? @"CalendarIconDaySettings" : @"CalendarIconDateSettings",
        weekday ? @"CalendarIconDayStyle" : @"CalendarIconDateStyle");
}

static BOOL TSCalendarLiveProcess(void) {
    // Only SpringBoard draws the Home/folder Calendar icon through these generators. Loading the
    // private framework or swizzling its text passes in Spotlight, Preferences or an app would be
    // unnecessary risk for a surface that uses a different icon provider anyway.
    static BOOL springBoard;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        springBoard = [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"];
    });
    // Hook installation and the native text passes are main-thread work in SpringBoard. A
    // background preparation queue keeps native typography instead of racing the swizzle.
    return springBoard && NSThread.isMainThread;
}

BOOL TSCalendarLiveSupported(void) { return TSCalendarLiveProcess(); }

// The stock icon chooses red or black for the weekday from the locale. Reusing the generator's
// own colour keeps a size/offset-only style from painting white text on a white stock base.
static UIColor *TSCalendarNativeColor(id generator, BOOL weekday) {
    if (weekday) {
        SEL selector = NSSelectorFromString(@"_colorForDayOfWeek");
        if (TSMethodMatches(generator, selector, "@16@0:8")) {
            id color = ((id (*)(id, SEL))objc_msgSend)(generator, selector);
            if ([color isKindOfClass:UIColor.class]) return color;
        }
        Class object = NSClassFromString(@"CUIKIconDrawingObject");
        SEL classSelector = NSSelectorFromString(@"colorForDayOfWeek");
        if (TSMethodMatches(object, classSelector, "@16@0:8")) {
            id color = ((id (*)(id, SEL))objc_msgSend)(object, classSelector);
            if ([color isKindOfClass:UIColor.class]) return color;
        }
        // The stock base is white; black is legible if both private colour getters miss.
        return UIColor.blackColor;
    }
    SEL selector = NSSelectorFromString(@"_iconBlackColor");
    if (TSMethodMatches(generator, selector, "@16@0:8")) {
        id color = ((id (*)(id, SEL))objc_msgSend)(generator, selector);
        if ([color isKindOfClass:UIColor.class]) return color;
    }
    return UIColor.blackColor;
}

static NSString *TSCalendarLineText(id generator, BOOL weekday) {
    NSDate *date = NSDate.date;
    NSCalendar *calendar = NSCalendar.currentCalendar;
    SEL componentsSelector = NSSelectorFromString(@"dateComponents");
    SEL calendarSelector = NSSelectorFromString(@"calendar");
    if (TSMethodMatches(generator, componentsSelector, "@16@0:8") &&
        TSMethodMatches(generator, calendarSelector, "@16@0:8")) {
        id components = ((id (*)(id, SEL))objc_msgSend)(generator, componentsSelector);
        id candidate = ((id (*)(id, SEL))objc_msgSend)(generator, calendarSelector);
        if ([candidate isKindOfClass:NSCalendar.class]) calendar = candidate;
        if ([components isKindOfClass:NSDateComponents.class]) {
            NSDate *resolved = [calendar dateFromComponents:components];
            if (resolved) date = resolved;
        }
    }
    NSArray<NSString *> *strings = TSCalendarStrings(date, NSLocale.currentLocale, calendar,
                                                     calendar.timeZone ?: NSTimeZone.localTimeZone);
    return weekday ? strings[0] : strings[1];
}

static void TSCalendarDraw(id generator, SEL command, BOOL weekday, IMP original) {
    if (gCalendarDrawingDepth <= 0 || !TSAppIconsEnabled()) {
        ((void (*)(id, SEL))original)(generator, command);
        return;
    }
    NSDictionary *style = TSCalendarStyle(weekday);
    if (!style) {
        ((void (*)(id, SEL))original)(generator, command);
        return;
    }
    NSNumber *size = style[@"FontSize"];
    if ([size isKindOfClass:NSNumber.class] && size.doubleValue == 0) return;
    // Without a current UIKit context there is no canvas to style. Let the native pass run so
    // a generator used outside an image context still produces its ordinary text.
    if (!UIGraphicsGetCurrentContext()) {
        ((void (*)(id, SEL))original)(generator, command);
        return;
    }
    SEL canvasSelector = NSSelectorFromString(@"canvasSize");
    CGSize canvas = CGSizeZero;
    if (TSMethodMatches(generator, canvasSelector, "{CGSize=dd}16@0:8"))
        canvas = ((CGSize (*)(id, SEL))objc_msgSend)(generator, canvasSelector);
    if (!(canvas.width > 0 && canvas.height > 0) || !isfinite(canvas.width) || !isfinite(canvas.height)) {
        ((void (*)(id, SEL))original)(generator, command);
        return;
    }
    TSDrawCalendarLineWithColor(TSCalendarLineText(generator, weekday), style, canvas, weekday,
                                TSCalendarNativeColor(generator, weekday));
}

static void TSGeneratorDay(id generator, SEL command) {
    TSCalendarDraw(generator, command, YES, (IMP)gGeneratorDay);
}

static void TSGeneratorDate(id generator, SEL command) {
    TSCalendarDraw(generator, command, NO, (IMP)gGeneratorDate);
}

static void TSObjectDay(id generator, SEL command) {
    TSCalendarDraw(generator, command, YES, (IMP)gObjectDay);
}

static void TSObjectDate(id generator, SEL command) {
    TSCalendarDraw(generator, command, NO, (IMP)gObjectDate);
}

void TSCalendarLiveSetDrawing(BOOL drawing) {
    if (!TSCalendarLiveProcess()) return;
    if (drawing) {
        // Make the two passes exist before the native generation that needs them starts.
        TSCalendarLiveInstall();
        gCalendarDrawingDepth++;
    } else if (gCalendarDrawingDepth > 0) {
        gCalendarDrawingDepth--;
    }
}

void TSCalendarLiveInstall(void) {
    if (!TSCalendarLiveProcess()) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ gCalendarInstallLock = [NSLock new]; });
    [gCalendarInstallLock lock];
    Class generator = NSClassFromString(@"CUIKDefaultIconGenerator");
    Class object = NSClassFromString(@"CUIKIconDrawingObject");
    if ((!generator || !object) && !gDidDlopen) {
        // CalendarUIKit is loaded lazily by SpringBoard. Only a request that reached a styled
        // Calendar generation calls this, so an unthemed or disabled stack never loads it.
        gDidDlopen = YES;
        dlopen("/System/Library/PrivateFrameworks/CalendarUIKit.framework/CalendarUIKit",
               RTLD_LAZY | RTLD_LOCAL);
        generator = NSClassFromString(@"CUIKDefaultIconGenerator");
        object = NSClassFromString(@"CUIKIconDrawingObject");
    }
    SEL day = NSSelectorFromString(@"_drawDayNumber");
    SEL date = NSSelectorFromString(@"_drawDateName");
    if (generator && !gGeneratorChecked) {
        BOOL dayHooked = TSHookChecked(generator, day, "v16@0:8", (IMP)TSGeneratorDay, (IMP *)&gGeneratorDay);
        BOOL dateHooked = TSHookChecked(generator, date, "v16@0:8", (IMP)TSGeneratorDate, (IMP *)&gGeneratorDate);
        gGeneratorChecked = YES;
        TSLog(@"Calendar live generator hooks: day %d date %d", dayHooked, dateHooked);
    }
    if (object && !gObjectChecked) {
        BOOL dayHooked = TSHookChecked(object, day, "v16@0:8", (IMP)TSObjectDay, (IMP *)&gObjectDay);
        BOOL dateHooked = TSHookChecked(object, date, "v16@0:8", (IMP)TSObjectDate, (IMP *)&gObjectDate);
        gObjectChecked = YES;
        TSLog(@"Calendar live drawing hooks: day %d date %d", dayHooked, dateHooked);
    }
    [gCalendarInstallLock unlock];
}
