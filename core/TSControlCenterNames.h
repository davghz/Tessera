// Control Center module glyph names for classic themes (SB-06 / AN-15).
// Foundation only: the tweak maps a live module/state onto these names, core only maps names.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The Control Center module a glyph belongs to. Classification is a platform concern; this
/// enum keeps the name mapping (and its tests) free of UIKit.
typedef NS_ENUM(NSInteger, TSControlCenterGlyphKind) {
    TSControlCenterGlyphKindUnknown = 0,
    TSControlCenterGlyphKindAirplane,
    TSControlCenterGlyphKindWiFi,
    TSControlCenterGlyphKindBluetooth,
    TSControlCenterGlyphKindAirDrop,
    TSControlCenterGlyphKindCellularData,
    TSControlCenterGlyphKindHotspot,
    TSControlCenterGlyphKindFlashlight,
    TSControlCenterGlyphKindNightShift,
    TSControlCenterGlyphKindTrueTone,
    TSControlCenterGlyphKindCamera,
    TSControlCenterGlyphKindCalculator,
    TSControlCenterGlyphKindClock,
    TSControlCenterGlyphKindOrientationLock,
    TSControlCenterGlyphKindDoNotDisturb,
};

/// A toggle is either off/normal or on/selected. A flashlight's lit state and an unlocked
/// orientation use the same signal, so the mapping can keep them distinct.
typedef NS_ENUM(NSInteger, TSControlCenterGlyphState) {
    TSControlCenterGlyphStateOff = 0,
    TSControlCenterGlyphStateOn = 1,
};

/// One file to ask a theme for: a bundle identifier (Bundles/<id>/<name>) and a logical name.
@interface TSControlCenterGlyphCandidate : NSObject
@property(nonatomic, readonly, copy) NSString *bundleIdentifier;
@property(nonatomic, readonly, copy) NSString *name;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                    name:(NSString *)name NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@end

/// Ordered, de-duplicated candidates for a present module glyph, most specific first:
/// the module's own bundle with its current spelling and aliases, then the legacy
/// com.apple.ControlCenter and SpringBoard owners with the classic Anemone/WinterBoard names.
/// `moduleIdentifier` may be nil; `nativeName` is the name the module itself requested, if known.
NSArray<TSControlCenterGlyphCandidate *> *TSControlCenterGlyphCandidates(
    TSControlCenterGlyphKind kind,
    TSControlCenterGlyphState state,
    NSString * _Nullable moduleIdentifier,
    NSString * _Nullable nativeName);

/// Classic and current stems for one kind/state. Exposed for tools and tests.
NSArray<NSString *> *TSControlCenterGlyphNames(TSControlCenterGlyphKind kind,
                                               TSControlCenterGlyphState state);

/// Classifies a present module's class name or bundle identifier, for adapters that only have
/// one of them. Returns Unknown when the string is not a recognised module.
TSControlCenterGlyphKind TSControlCenterGlyphKindForModule(NSString * _Nullable moduleClassOrIdentifier);

NS_ASSUME_NONNULL_END
