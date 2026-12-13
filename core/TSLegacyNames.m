#import "TSLegacyNames.h"

static void TSAppendUnique(NSMutableOrderedSet<NSString *> *set, id value) {
    if ([value isKindOfClass:NSString.class] && [value length]) [set addObject:value];
}

NSArray<NSString *> *TSLegacyDisplayNames(NSString *bundleIdentifier, NSArray<NSString *> *names) {
    NSMutableOrderedSet<NSString *> *result = [NSMutableOrderedSet orderedSet];
    for (id name in names) TSAppendUnique(result, name);
    // WinterBoard's historical name table used `SMS` for Messages. Identity stays last so an
    // equal-named app cannot displace explicit display-name art.
    if ([bundleIdentifier isEqualToString:@"com.apple.MobileSMS"]) TSAppendUnique(result, @"SMS");
    TSAppendUnique(result, bundleIdentifier);
    return result.array;
}

NSArray<NSString *> *TSLegacyIconFileNames(NSArray<NSString *> *names) {
    NSMutableOrderedSet<NSString *> *result = [NSMutableOrderedSet orderedSet];
    for (id name in names) TSAppendUnique(result, name);
    // The classic app icon file. It is only reachable when an author places it in the app's
    // bundle/folder namespace, so appending it cannot collide with another identity.
    TSAppendUnique(result, @"icon");
    return result.array;
}
