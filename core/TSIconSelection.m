#import "TSIconSelection.h"
#import "TSInternal.h"

NSString *const TSIconOverridesKey = @"IconOverrides";

NSURL *TSIconPhotoRoot(void) {
    return [NSURL fileURLWithPath:@"/var/mobile/Library/Tessera/IconPhotos" isDirectory:YES];
}

// Freeze only the fields used by the resolver; an explicit store is a selection snapshot.
NSDictionary *TSCopyIconOverrides(id preferences) {
    if (![preferences isKindOfClass:NSDictionary.class]) return @{};
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (id identifier in preferences) {
        NSDictionary *choice = preferences[identifier];
        if (![identifier isKindOfClass:NSString.class] || ![identifier length] ||
            ![choice isKindOfClass:NSDictionary.class]) continue;
        id kind = choice[@"Kind"], theme = choice[@"Theme"], path = choice[@"Path"], file = choice[@"File"];
        if ([kind isEqual:@"original"]) {
            result[identifier] = @{@"Kind":@"original"};
        } else if ([kind isEqual:@"photo"] && [file isKindOfClass:NSString.class]) {
            result[identifier] = @{@"Kind":@"photo", @"File":[file copy]};
        } else if ([kind isEqual:@"theme"] && [theme isKindOfClass:NSString.class] &&
                   [path isKindOfClass:NSString.class]) {
            result[identifier] = @{@"Kind":@"theme", @"Theme":[theme copy], @"Path":[path copy]};
        }
    }
    return [result copy];
}

static TSTheme *TSIconProvider(NSDictionary *choice, NSArray<TSTheme *> *installed) {
    if (![choice[@"Kind"] isEqual:@"theme"]) return nil;
    for (TSTheme *theme in installed) {
        if ([theme.name isEqual:choice[@"Theme"]]) return theme;
    }
    return nil;
}

static NSURL *TSFileInRoot(NSURL *root, NSString *relativePath) {
    if (!root.isFileURL || ![relativePath isKindOfClass:NSString.class] ||
        !TSIsImageExtension(relativePath.pathExtension)) return nil;
    for (NSString *part in [relativePath componentsSeparatedByString:@"/"]) {
        if (part.length == 0 || [part hasPrefix:@"."]) return nil;
    }
    // Return the resolved regular file, so a second consumer doesn't follow a different symlink.
    NSURL *url = [[root URLByAppendingPathComponent:relativePath] URLByResolvingSymlinksInPath];
    NSString *prefix = [root.URLByResolvingSymlinksInPath.path stringByAppendingString:@"/"];
    if (![url.path hasPrefix:prefix]) return nil;
    NSNumber *regular = nil;
    [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
    return regular.boolValue ? url : nil;
}

static NSURL *TSChoiceURL(NSDictionary *choice, TSTheme *theme, NSURL *photoRoot) {
    if ([choice[@"Kind"] isEqual:@"theme"]) return TSFileInRoot(theme.URL, choice[@"Path"]);
    if (![choice[@"Kind"] isEqual:@"photo"]) return nil;
    NSString *name = choice[@"File"];
    if (![name isKindOfClass:NSString.class] || ![name.pathExtension isEqual:@"png"] ||
        name.length != 40 || ![[NSUUID alloc] initWithUUIDString:name.stringByDeletingPathExtension]) return nil;
    return TSFileInRoot(photoRoot, name);
}

NSURL *TSIconChoiceURL(NSDictionary *choice, NSArray<TSTheme *> *installed, NSURL *photoRoot) {
    if (![choice isKindOfClass:NSDictionary.class]) return nil;
    return TSChoiceURL(choice, TSIconProvider(choice, installed), photoRoot);
}

TSIconMatch *TSResolveIconChoice(NSDictionary *choice, NSArray<TSTheme *> *installed, NSURL *photoRoot) {
    if (![choice isKindOfClass:NSDictionary.class]) return nil;
    TSTheme *provider = TSIconProvider(choice, installed);
    NSURL *url = TSChoiceURL(choice, provider, photoRoot);
    if (!url) return nil;
    CGSize pixels = TSImagePixelSizeAtURL(url);
    if (pixels.width <= 0 || pixels.height <= 0) return nil;
    BOOL masks = !provider || TSInfoBool(provider.info, TSFormatValue(TSFormatMaskIconsKey), NO);
    return [[TSIconMatch alloc] initWithTheme:provider URL:url sourceScale:TSSourceScaleForFileName(url.lastPathComponent)
                                      family:TSIconMatchFamilyOverride masksIcons:masks];
}

NSArray<NSDictionary<NSString *, NSString *> *> *TSCatalogIconChoices(NSArray<TSTheme *> *installed) {
    NSMutableArray *choices = [NSMutableArray array];
    for (TSTheme *theme in installed) {
        NSURL *root = theme.URL.URLByResolvingSymlinksInPath;
        NSDirectoryEnumerator *files = [NSFileManager.defaultManager enumeratorAtURL:root
            includingPropertiesForKeys:@[NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey]
            options:NSDirectoryEnumerationSkipsHiddenFiles | NSDirectoryEnumerationProducesRelativePathURLs errorHandler:nil];
        NSMutableArray<NSString *> *paths = [NSMutableArray array];
        for (NSURL *url in files) {
            if (!TSIsImageExtension(url.pathExtension)) continue;
            NSNumber *regular = nil, *link = nil;
            [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
            [url getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil];
            NSString *path = url.relativePath;
            if (regular.boolValue || (link.boolValue && TSFileInRoot(root, path))) [paths addObject:path];
        }
        for (NSString *path in [paths sortedArrayUsingSelector:@selector(compare:)]) {
            [choices addObject:@{@"Kind":@"theme", @"Theme":theme.name, @"Path":path}];
        }
    }
    return choices;
}
