#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Classic WinterBoard names that are not identity-derived. `SMS` stands in for Messages'
/// historical bundle identity in `Icons/<name>.png` lookups (WB-08). The input order is kept;
/// duplicates are removed and an identity already present is not repeated.
FOUNDATION_EXPORT NSArray<NSString *> *TSLegacyDisplayNames(NSString *_Nullable bundleIdentifier,
                                                            NSArray<NSString *> *names);

/// Icon file names supplied by an app bundle. A catalog-only app can leave its classic
/// `icon.png` as the only usable spelling, so it is appended once at the end.
FOUNDATION_EXPORT NSArray<NSString *> *TSLegacyIconFileNames(NSArray<NSString *> *names);

NS_ASSUME_NONNULL_END
