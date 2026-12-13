// Control Center module glyph name mapping. See docs/RECON.md and docs/gaps/{snowboard,anemone}.md.
#import "TSControlCenterNames.h"
#include <stdarg.h>

@implementation TSControlCenterGlyphCandidate

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier name:(NSString *)name {
    self = [super init];
    if (self) {
        _bundleIdentifier = [bundleIdentifier copy];
        _name = [name copy];
    }
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@/%@>", self.bundleIdentifier, self.name];
}

@end

static NSString *const TSControlCenterLegacyBundle = @"com.apple.ControlCenter";
static NSString *const TSControlCenterSpringBoardBundle = @"com.apple.springboard";
static NSString *const TSControlCenterSharingBundle = @"com.apple.Sharing";

static NSArray<NSString *> *TSCCList(NSString * _Nullable first, ...) NS_REQUIRES_NIL_TERMINATION;
static NSArray<NSString *> *TSCCList(NSString * _Nullable first, ...) {
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    va_list arguments;
    va_start(arguments, first);
    for (NSString *value = first; value != nil; value = va_arg(arguments, NSString *)) {
        if (value.length > 0 && ![values containsObject:value]) {
            [values addObject:value];
        }
    }
    va_end(arguments);
    return values;
}

// The adapter passes the image name the module requested (normally without a scale or extension).
// Accept a file-like spelling too so tools and tests can reuse it verbatim.
static NSString *TSCCStem(NSString *name) {
    if (![name isKindOfClass:NSString.class] || name.length == 0 || name.absolutePath) {
        return nil;
    }
    NSString *stem = [name lastPathComponent];
    NSString *extension = stem.pathExtension.lowercaseString;
    if ([@[ @"png", @"jpg", @"jpeg" ] containsObject:extension]) {
        stem = stem.stringByDeletingPathExtension;
    }
    NSRange at = [stem rangeOfString:@"@" options:NSBackwardsSearch];
    if (at.location != NSNotFound && at.location > 0) {
        NSString *tail = [stem substringFromIndex:at.location + 1];
        if ([tail hasSuffix:@"x"] && tail.length <= 3) {
            stem = [stem substringToIndex:at.location];
        }
    }
    for (NSString *idiom in @[ @"~iphone", @"~ipad" ]) {
        if ([stem hasSuffix:idiom]) {
            stem = [stem substringToIndex:stem.length - idiom.length];
        }
    }
    return stem.length > 0 ? stem : nil;
}

NSArray<NSString *> *TSControlCenterGlyphNames(TSControlCenterGlyphKind kind,
                                               TSControlCenterGlyphState state) {
    switch (kind) {
        case TSControlCenterGlyphKindAirplane:
            return TSCCList(@"AirplaneGlyph", @"ControlCenterGlyphAirplane", nil);
        case TSControlCenterGlyphKindWiFi:
            return TSCCList(@"WiFiGlyph", @"ControlCenterGlyphWifi", nil);
        case TSControlCenterGlyphKindBluetooth:
            return TSCCList(@"BluetoothGlyph", @"ControlCenterGlyphBluetooth", nil);
        case TSControlCenterGlyphKindAirDrop:
            return TSCCList(@"AirDropGlyph", @"AirDrop-ControlCenter", @"ControlCenterGlyphAirDrop", nil);
        case TSControlCenterGlyphKindCellularData:
            return TSCCList(@"CellularDataGlyph", @"ControlCenterGlyphCellularData",
                            @"ControlCenterGlyphCellular", nil);
        case TSControlCenterGlyphKindHotspot:
            return TSCCList(@"HotspotGlyph", @"ControlCenterGlyphHotspot",
                            @"ControlCenterGlyphPersonalHotspot", nil);
        case TSControlCenterGlyphKindFlashlight:
            return state == TSControlCenterGlyphStateOn
                       ? TSCCList(@"FlashlightOn", @"ControlCenterGlyphFlashlightOn",
                                  @"ControlCenterGlyphFlashlight", nil)
                       : TSCCList(@"FlashlightOff", @"ControlCenterGlyphFlashlight",
                                  @"ControlCenterGlyphFlashlightOff", nil);
        case TSControlCenterGlyphKindNightShift:
            return TSCCList(@"NightShift", @"ControlCenterGlyphNightShift",
                            @"ControlCenterGlyphNightShiftOn", nil);
        case TSControlCenterGlyphKindTrueTone:
            return TSCCList(@"TrueTone", @"ControlCenterGlyphTrueTone",
                            @"ControlCenterGlyphTrueToneOn", nil);
        case TSControlCenterGlyphKindCamera:
            return TSCCList(@"AppIcon", @"CameraGlyph", @"ControlCenterGlyphCamera", nil);
        case TSControlCenterGlyphKindCalculator:
            return TSCCList(@"AppIcon", @"CalculatorGlyph", @"ControlCenterGlyphCalculator", nil);
        case TSControlCenterGlyphKindClock:
            return TSCCList(@"ClockGlyph", @"ControlCenterGlyphClock", nil);
        case TSControlCenterGlyphKindOrientationLock:
            return state == TSControlCenterGlyphStateOn
                       ? TSCCList(@"OrientationLockGlyph", @"ControlCenterGlyphOrientationLocked", nil)
                       : TSCCList(@"OrientationLockGlyph", @"ControlCenterGlyphOrientationUnlocked", nil);
        case TSControlCenterGlyphKindDoNotDisturb:
            return TSCCList(@"MoonGlyph", @"ControlCenterGlyphMoon",
                            @"ControlCenterGlyphDoNotDisturb", nil);
        case TSControlCenterGlyphKindUnknown:
        default:
            return @[];
    }
}

TSControlCenterGlyphKind TSControlCenterGlyphKindForModule(NSString * _Nullable moduleClassOrIdentifier) {
    if (![moduleClassOrIdentifier isKindOfClass:NSString.class] || moduleClassOrIdentifier.length == 0) {
        return TSControlCenterGlyphKindUnknown;
    }
    NSString *value = [moduleClassOrIdentifier lowercaseString];
    // Order matters: a connectivity submodule's class contains "Connectivity", not "WiFi Module".
    if ([value containsString:@"airplane"]) return TSControlCenterGlyphKindAirplane;
    if ([value containsString:@"wifi"] || [value containsString:@"wi-fi"]) return TSControlCenterGlyphKindWiFi;
    if ([value containsString:@"bluetooth"]) return TSControlCenterGlyphKindBluetooth;
    if ([value containsString:@"airdrop"]) return TSControlCenterGlyphKindAirDrop;
    if ([value containsString:@"cellulardata"] || [value containsString:@"cellular-data"]) {
        return TSControlCenterGlyphKindCellularData;
    }
    if ([value containsString:@"hotspot"]) return TSControlCenterGlyphKindHotspot;
    if ([value containsString:@"flashlight"]) return TSControlCenterGlyphKindFlashlight;
    if ([value containsString:@"nightshift"] || [value containsString:@"night shift"]) {
        return TSControlCenterGlyphKindNightShift;
    }
    if ([value containsString:@"truetone"] || [value containsString:@"true tone"]) {
        return TSControlCenterGlyphKindTrueTone;
    }
    if ([value containsString:@"camera"]) return TSControlCenterGlyphKindCamera;
    if ([value containsString:@"calculator"]) return TSControlCenterGlyphKindCalculator;
    if ([value containsString:@"orientationlock"]) return TSControlCenterGlyphKindOrientationLock;
    if ([value containsString:@"donotdisturb"] || [value containsString:@"focus"] ||
        [value containsString:@"moon"]) {
        return TSControlCenterGlyphKindDoNotDisturb;
    }
    if ([value containsString:@"timer"] || [value containsString:@"clock"]) {
        return TSControlCenterGlyphKindClock;
    }
    return TSControlCenterGlyphKindUnknown;
}

NSArray<TSControlCenterGlyphCandidate *> *TSControlCenterGlyphCandidates(
    TSControlCenterGlyphKind kind,
    TSControlCenterGlyphState state,
    NSString * _Nullable moduleIdentifier,
    NSString * _Nullable nativeName) {
    NSString *module = [moduleIdentifier isKindOfClass:NSString.class] ? moduleIdentifier : nil;
    NSString *native = TSCCStem(nativeName);
    NSArray<NSString *> *aliases = TSControlCenterGlyphNames(kind, state);

    NSMutableArray<TSControlCenterGlyphCandidate *> *candidates = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    void (^add)(NSString *, NSString *) = ^(NSString *bundle, NSString *name) {
        if (bundle.length == 0 || name.length == 0) return;
        NSString *key = [bundle stringByAppendingFormat:@"\037%@", name];
        if ([seen containsObject:key]) return;
        [seen addObject:key];
        [candidates addObject:[[TSControlCenterGlyphCandidate alloc] initWithBundleIdentifier:bundle
                                                                                         name:name]];
    };

    // The name the module itself asks for comes first. A pack using present-day spellings then
    // behaves exactly like a pack using the classic ones.
    add(module, native);
    for (NSString *name in aliases) {
        add(module, name);
        // Only the classic ControlCenterGlyph* spellings belong to the old iOS 10 owner and the
        // SpringBoard bundle. Current names are module-local and must not be re-homed.
        if ([name hasPrefix:@"ControlCenterGlyph"]) {
            add(TSControlCenterLegacyBundle, name);
            add(TSControlCenterSpringBoardBundle, name);
        }
    }
    if (kind == TSControlCenterGlyphKindAirDrop) {
        add(TSControlCenterSharingBundle, @"AirDrop-ControlCenter");
    }
    return candidates;
}
