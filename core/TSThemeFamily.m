#import "TSThemeFamily.h"
#import "TSIconSelection.h"
#import "TSInternal.h"

#include <stdio.h>
#include <string.h>

static NSString *TSMetadataString(id value) {
    if (![value isKindOfClass:NSString.class] || [value length] > 255) return nil;
    NSString *name = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!name.length || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return nil;
    return name;
}

static NSURL *TSFamilyFile(TSTheme *theme, NSString *path) {
    return TSIconChoiceURL(@{@"Kind":@"theme", @"Theme":theme.name, @"Path":path}, @[theme], TSIconPhotoRoot());
}

static NSURL *TSFamilyPreview(TSTheme *theme) {
    for (NSString *dir in @[@"", @"IconBundles"]) {
        for (NSString *file in @[@"Icon.png", @"icon.png", @"Icon@3x.png", @"icon@3x.png", @"Icon@2x.png", @"icon@2x.png"]) {
            NSURL *url = TSFamilyFile(theme, [dir stringByAppendingPathComponent:file]);
            if (!url) continue;
            NSNumber *size = nil;
            [url getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
            if (!size.unsignedLongLongValue || size.unsignedLongLongValue > 8 * 1024 * 1024) continue;
            CGSize pixels = TSImagePixelSizeAtURL(url);
            if (pixels.width > 0 && pixels.height > 0 && pixels.width <= 4096 && pixels.height <= 4096) return url;
        }
    }
    return nil;
}

// Every directory scan is shallow, and a symlink to a directory outside the theme contributes nothing.
static NSArray<NSURL *> *TSFamilyEntries(TSTheme *theme, NSString *directory) {
    NSURL *root = theme.URL.URLByResolvingSymlinksInPath;
    NSURL *dir = [[root URLByAppendingPathComponent:directory] URLByResolvingSymlinksInPath];
    if (![dir.path hasPrefix:[root.path stringByAppendingString:@"/"]]) return @[];
    return [NSFileManager.defaultManager contentsOfDirectoryAtURL:dir
        includingPropertiesForKeys:@[NSURLIsRegularFileKey, NSURLIsDirectoryKey, NSURLIsSymbolicLinkKey]
        options:NSDirectoryEnumerationSkipsHiddenFiles error:nil] ?: @[];
}

static NSString *TSIconDesign(NSString *filename) {
    NSString *stem = filename.stringByDeletingPathExtension;
    NSArray *tails = @[@"@3x", @"@2x", @"@1x", @"~iphone", @"~ipad", @"-large"];
    while (stem.length) {
        NSString *previous = stem;
        for (NSString *tail in tails) {
            if ([stem.lowercaseString hasSuffix:tail]) {
                stem = [stem substringToIndex:stem.length - tail.length];
                break;
            }
        }
        if (previous == stem) break;
    }
    return stem;
}

static NSUInteger TSCountIconDesigns(TSTheme *theme) {
    NSMutableSet *designs = [NSMutableSet set];
    for (NSString *dir in @[@"IconBundles", @"Icons"]) {
        for (NSURL *url in TSFamilyEntries(theme, dir)) {
            NSString *file = url.lastPathComponent;
            if (!TSIsImageExtension(file.pathExtension)) continue;
            NSNumber *regular = nil, *link = nil;
            [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
            [url getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil];
            if (!regular.boolValue && !(link.boolValue && TSFamilyFile(theme, [dir stringByAppendingPathComponent:file]))) continue;
            NSString *stem = TSIconDesign(file);
            if (stem.length && !([dir isEqual:@"IconBundles"] && [stem.lowercaseString isEqual:@"icon"])) {
                [designs addObject:stem];
            }
        }
    }
    return designs.count;
}

static NSArray *TSComponentCategories(TSTheme *theme, NSUInteger iconCount) {
    NSMutableSet *categories = [NSMutableSet set];
    NSString *declared = TSMetadataString(theme.info[@"ThemeType"]);
    if (declared) [categories addObject:declared];
    if (iconCount) [categories addObject:@"Icons"];
    NSDictionary *directories = @{@"AnemoneEffects":@"Effects", @"Iconomatic":@"Effects", @"ANEMPageDots":@"Page dots",
        @"ANEMFontsOverride":@"Fonts", @"UISounds":@"Sounds", @"UIImages":@"Interface", @"Folders":@"Interface"};
    for (NSString *dir in directories) {
        if (TSFamilyEntries(theme, dir).count) [categories addObject:directories[dir]];
    }
    BOOL interface = NO;
    for (NSURL *owner in TSFamilyEntries(theme, @"Bundles")) {
        NSNumber *directory = nil;
        [owner getResourceValue:&directory forKey:NSURLIsDirectoryKey error:nil];
        if (!directory.boolValue) continue;
        NSString *idName = owner.lastPathComponent.lowercaseString;
        if ([idName isEqual:@"com.apple.springboard"] || [idName isEqual:@"com.apple.mobileicons.framework"]) {
            for (NSURL *file in TSFamilyEntries(theme, [@"Bundles" stringByAppendingPathComponent:owner.lastPathComponent])) {
                if (!TSIsImageExtension(file.pathExtension)) continue;
                NSString *stem = file.lastPathComponent.lowercaseString;
                if ([stem hasPrefix:@"sbdock"] || [stem hasPrefix:@"moderndock"]) [categories addObject:@"Docks"];
                else if ([stem hasPrefix:@"sbbadgebg"]) [categories addObject:@"Badges"];
                else if ([stem hasPrefix:@"anemfolder"]) [categories addObject:@"Folders"];
                else if ([stem hasPrefix:@"clockicon"]) [categories addObject:@"Clock"];
                else if ([stem containsString:@"iconmask"]) [categories addObject:@"Masks"];
                else interface = YES;
            }
        } else {
            interface = YES;
        }
    }
    if (TSFamilyFile(theme, @"Dock.png")) [categories addObject:@"Docks"];
    if (interface) [categories addObject:@"Interface"];
    return [categories.allObjects sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
}

@implementation TSThemeComponent
- (instancetype)initWithTheme:(TSTheme *)theme {
    if ((self = [super init])) {
        _theme = theme;
        _thumbnailURL = TSFamilyPreview(theme);
        _iconCount = TSCountIconDesigns(theme);
        _categories = TSComponentCategories(theme, _iconCount);
    }
    return self;
}
@end

@implementation TSThemeFamily
- (instancetype)initWithIdentifier:(NSString *)identifier name:(NSString *)name components:(NSArray *)components {
    if ((self = [super init])) {
        _identifier = [identifier copy];
        _name = [name copy];
        _components = [components copy];
    }
    return self;
}
@end

// A .list can identify a directory or just its descendants. No assumption about the package's
// Debian Section or filename is needed; unrelated records cost only a prefix comparison.
static NSSet *TSReceiptThemes(NSURL *receipt, NSSet<NSString *> *packaged) {
    NSMutableSet *names = [NSMutableSet set];
    FILE *file = fopen(receipt.fileSystemRepresentation, "r");
    if (!file) return names;
    char line[4096];
    while (fgets(line, sizeof(line), file)) {
        const char *begin = line;
        if (begin[0] == '.') ++begin;
        if (strncmp(begin, "/var/jb/", 8) == 0) begin += 7;
        const char prefix[] = "/Library/Themes/";
        if (strncmp(begin, prefix, sizeof(prefix) - 1) != 0) continue;
        begin += sizeof(prefix) - 1;
        size_t length = strcspn(begin, "/\r\n");
        const char suffix[] = ".theme";
        if (length <= sizeof(suffix) - 1 || strncasecmp(begin + length - (sizeof(suffix) - 1), suffix, sizeof(suffix) - 1)) continue;
        NSString *name = [[NSString alloc] initWithBytes:begin length:length - (sizeof(suffix) - 1) encoding:NSUTF8StringEncoding];
        if (name && [packaged containsObject:name]) [names addObject:name];
    }
    fclose(file);
    return names;
}

static NSDictionary *TSReceiptOwners(NSArray<TSTheme *> *installed, NSURL *packageRoot, NSURL *receipts) {
    NSMutableSet *packaged = [NSMutableSet set];
    BOOL needsReceipt = NO;
    NSString *root = packageRoot.URLByResolvingSymlinksInPath.path;
    for (TSTheme *theme in installed) {
        if (![[theme.URL.URLByDeletingLastPathComponent URLByResolvingSymlinksInPath].path isEqual:root]) continue;
        [packaged addObject:theme.name];
        if (!TSMetadataString(theme.info[@"PackageName"])) needsReceipt = YES;
    }
    NSMutableDictionary *owners = [NSMutableDictionary dictionary];
    if (!needsReceipt) return owners;
    NSArray *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:receipts includingPropertiesForKeys:@[NSURLIsRegularFileKey]
        options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    for (NSURL *receipt in files) {
        if (![receipt.pathExtension isEqual:@"list"]) continue;
        NSNumber *regular = nil;
        [receipt getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
        if (!regular.boolValue) continue;
        NSString *owner = receipt.lastPathComponent.stringByDeletingPathExtension;
        @autoreleasepool {
            for (NSString *name in TSReceiptThemes(receipt, packaged)) {
                owners[name] = owners[name] ? NSNull.null : owner;
            }
        }
    }
    return owners;
}

NSArray<TSThemeFamily *> *TSThemeFamiliesAtRoots(NSArray<TSTheme *> *installed, NSURL *packageRoot, NSURL *receipts) {
    NSDictionary *owners = TSReceiptOwners(installed, packageRoot, receipts);
    NSMutableDictionary<NSString *, NSMutableSet *> *ownerLabels = [NSMutableDictionary dictionary];
    for (TSTheme *theme in installed) {
        id owner = owners[theme.name];
        NSString *label = TSMetadataString(theme.info[@"PackageName"]);
        if (label && [owner isKindOfClass:NSString.class]) {
            if (!ownerLabels[owner]) ownerLabels[owner] = [NSMutableSet set];
            [ownerLabels[owner] addObject:label];
        }
    }
    NSMutableOrderedSet *order = [NSMutableOrderedSet orderedSet];
    NSMutableDictionary *names = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSMutableArray *> *components = [NSMutableDictionary dictionary];
    for (TSTheme *theme in installed) {
        NSString *owner = owners[theme.name];
        if (![owner isKindOfClass:NSString.class]) owner = nil;
        NSSet *labels = owner ? ownerLabels[owner] : nil;
        NSString *name = TSMetadataString(theme.info[@"PackageName"]);
        if (!name && labels.count == 1) name = labels.anyObject;
        NSString *key;
        if (name) {
            key = [@"name:" stringByAppendingString:name];
        } else if (owner && !labels.count) {
            name = owner;
            key = [@"package:" stringByAppendingString:owner];
        } else {
            name = theme.displayName ?: theme.name;
            key = [@"component:" stringByAppendingString:theme.name];
        }
        [order addObject:key];
        names[key] = name;
        if (!components[key]) components[key] = [NSMutableArray array];
        [components[key] addObject:[[TSThemeComponent alloc] initWithTheme:theme]];
    }
    NSMutableArray *families = [NSMutableArray arrayWithCapacity:order.count];
    for (NSString *key in order) {
        [families addObject:[[TSThemeFamily alloc] initWithIdentifier:key name:names[key] components:components[key]]];
    }
    return families;
}

NSArray<TSThemeFamily *> *TSThemeFamilies(NSArray<TSTheme *> *installed) {
    return TSThemeFamiliesAtRoots(installed, TSThemeStore.defaultRoots.firstObject,
                                  [NSURL fileURLWithPath:@"/var/jb/Library/dpkg/info" isDirectory:YES]);
}
