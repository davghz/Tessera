#import "TSInternal.h"

@interface TSDirectoryIndex : NSObject
@property(nonatomic, readonly) NSString *relativePath;
@property(nonatomic, readonly) NSSet<NSString *> *names;
@property(nonatomic, readonly) NSDictionary<NSString *, NSString *> *foldedNames;
- (instancetype)initWithURL:(NSURL *)URL relativePath:(NSString *)relativePath;
- (nullable NSString *)actualNameForName:(NSString *)name;
@end

static BOOL TSRelativePathIsSafe(NSString *relativePath) {
    if (relativePath.length == 0 || [relativePath hasPrefix:@"/"]) {
        return NO;
    }
    for (NSString *component in [relativePath pathComponents]) {
        if ([component isEqualToString:@".."] || [component isEqualToString:@"."]) {
            return NO;
        }
    }
    return YES;
}

@implementation TSDirectoryIndex {
    NSMutableSet<NSString *> *_mutableNames;
    NSMutableDictionary<NSString *, NSString *> *_mutableFolded;
}

- (instancetype)initWithURL:(NSURL *)URL relativePath:(NSString *)relativePath {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _relativePath = [relativePath copy];
    _mutableNames = [NSMutableSet set];
    _mutableFolded = [NSMutableDictionary dictionary];

    NSArray<NSString *> *entries = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:URL.path
                                                                                      error:NULL];
    // Sorting keeps the case-insensitive fallback deterministic if a theme contains both
    // "Foo.png" and "foo.png".
    for (NSString *entry in [entries sortedArrayUsingSelector:@selector(compare:)]) {
        [_mutableNames addObject:entry];
        NSString *folded = [entry lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];
        if (_mutableFolded[folded] == nil) {
            _mutableFolded[folded] = entry;
        }
    }
    return self;
}

- (NSSet<NSString *> *)names {
    return _mutableNames;
}

- (NSDictionary<NSString *, NSString *> *)foldedNames {
    return _mutableFolded;
}

- (NSString *)actualNameForName:(NSString *)name {
    if ([_mutableNames containsObject:name]) {
        return name;
    }
    NSString *folded = [name lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];
    return _mutableFolded[folded];
}

@end

@implementation TSTheme {
    NSMutableDictionary<NSString *, TSDirectoryIndex *> *_directories;
    NSMutableDictionary<NSString *, id> *_checkedURLs;
    NSRecursiveLock *_lock;
    NSString *_resolvedRootPrefix;
}

+ (nullable instancetype)themeWithURL:(NSURL *)URL {
    return [[self alloc] initWithThemeURL:URL];
}

- (nullable instancetype)initWithThemeURL:(NSURL *)URL {
    if (!URL.isFileURL) {
        return nil;
    }
    BOOL isDirectory = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:URL.path isDirectory:&isDirectory] || !isDirectory) {
        return nil;
    }
    NSString *extension = URL.pathExtension;
    if (![[extension lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]]
            isEqualToString:TSThemeDirectoryExtension()]) {
        return nil;
    }

    self = [super init];
    if (self == nil) {
        return nil;
    }
    _URL = [URL URLByStandardizingPath];
    _name = [[_URL.lastPathComponent stringByDeletingPathExtension] copy];
    _resolvedRootPrefix = [[_URL URLByResolvingSymlinksInPath].path stringByAppendingString:@"/"];
    _directories = [NSMutableDictionary dictionary];
    _checkedURLs = [NSMutableDictionary dictionary];
    _lock = [[NSRecursiveLock alloc] init];

    NSDictionary *info = @{};
    NSURL *infoURL = [self ts_URLForRelativePath:TSInfoPlistFileName()];
    if (infoURL != nil) {
        NSData *data = [NSData dataWithContentsOfURL:infoURL options:0 error:NULL];
        if (data != nil) {
            id plist = [NSPropertyListSerialization propertyListWithData:data
                                                                 options:NSPropertyListImmutable
                                                                  format:NULL
                                                                   error:NULL];
            if ([plist isKindOfClass:[NSDictionary class]]) {
                info = (NSDictionary *)plist;
            }
        }
    }
    _info = [info copy];
    return self;
}

- (nullable NSString *)displayName {
    return TSInfoDisplayName(_info);
}

- (nullable NSString *)author {
    return TSInfoAuthor(_info);
}

- (nullable NSString *)version {
    return TSInfoVersion(_info);
}

- (TSDirectoryIndex *)ts_directoryIndexForRelativePath:(NSString *)requestedPath {
    NSString *key = requestedPath.length > 0 ? requestedPath : @"";
    // Never touch the file system for a path that tries to leave the theme. Return an empty index.
    if (key.length > 0 && !TSRelativePathIsSafe(key)) {
        NSURL *nowhere = [NSURL fileURLWithPath:@"/nonexistent-tessera-unsafe-path" isDirectory:YES];
        return [[TSDirectoryIndex alloc] initWithURL:nowhere relativePath:@"__tessera_unsafe__"];
    }
    [_lock lock];
    @try {
        TSDirectoryIndex *cached = _directories[key];
        if (cached != nil) {
            return cached;
        }

        TSDirectoryIndex *index = nil;
        if (key.length == 0) {
            index = [[TSDirectoryIndex alloc] initWithURL:_URL relativePath:@""];
        } else {
            NSString *parentPath = [key stringByDeletingLastPathComponent];
            if ([parentPath isEqualToString:@"."]) {
                parentPath = @"";
            }
            NSString *lastComponent = [key lastPathComponent];
            TSDirectoryIndex *parent = [self ts_directoryIndexForRelativePath:parentPath];
            NSString *actualName = [parent actualNameForName:lastComponent];
            if (actualName == nil) {
                // Not present. Keep an empty index so the miss is cheap next time.
                actualName = lastComponent;
            }
            NSString *actualPath = parent.relativePath.length > 0
                                       ? [parent.relativePath stringByAppendingPathComponent:actualName]
                                       : actualName;
            NSURL *directoryURL = [NSURL fileURLWithPath:[_URL.path stringByAppendingPathComponent:actualPath]
                                             isDirectory:YES];
            index = [[TSDirectoryIndex alloc] initWithURL:directoryURL relativePath:actualPath];
        }
        _directories[key] = index;
        return index;
    } @finally {
        [_lock unlock];
    }
}

- (nullable NSURL *)ts_checkedURLForRelativePath:(NSString *)relativePath {
    if (!TSRelativePathIsSafe(relativePath)) {
        return nil;
    }
    id cached = _checkedURLs[relativePath];
    if (cached != nil) {
        return cached == [NSNull null] ? nil : (NSURL *)cached;
    }
    NSURL *URL = [[NSURL fileURLWithPath:[_URL.path stringByAppendingPathComponent:relativePath]]
        URLByStandardizingPath];
    // Lexical checks stop ".."; this also stops a symlink inside the theme from pointing outside.
    NSString *resolved = [URL URLByResolvingSymlinksInPath].path;
    if (![resolved hasPrefix:_resolvedRootPrefix]) {
        _checkedURLs[relativePath] = [NSNull null];
        return nil;
    }
    _checkedURLs[relativePath] = URL;
    return URL;
}

- (nullable NSURL *)ts_URLForRelativePath:(NSString *)relativePath {
    if (relativePath.length == 0 || [relativePath hasPrefix:@"/"]) {
        return nil;
    }
    for (NSString *component in [relativePath pathComponents]) {
        if ([component isEqualToString:@".."] || [component isEqualToString:@"."]) {
            return nil;
        }
    }

    NSString *directoryPath = [relativePath stringByDeletingLastPathComponent];
    if ([directoryPath isEqualToString:@"."]) {
        directoryPath = @"";
    }
    NSString *fileName = [relativePath lastPathComponent];

    [_lock lock];
    @try {
        TSDirectoryIndex *directory = [self ts_directoryIndexForRelativePath:directoryPath];
        NSString *actualName = [directory actualNameForName:fileName];
        if (actualName == nil) {
            return nil;
        }
        NSString *actualRelative = directory.relativePath.length > 0
                                       ? [directory.relativePath stringByAppendingPathComponent:actualName]
                                       : actualName;
        return [self ts_checkedURLForRelativePath:actualRelative];
    } @finally {
        [_lock unlock];
    }
}

- (NSArray<NSString *> *)ts_fileNamesInDirectory:(NSString *)relativePath {
    TSDirectoryIndex *index = [self ts_directoryIndexForRelativePath:relativePath];
    return index.names.allObjects;
}

- (nullable NSURL *)ts_firstURLInDirectory:(NSString *)relativePath
                                  baseName:(NSString *)baseName
                                  suffixes:(NSArray<NSString *> *)suffixes
                                extensions:(NSArray<NSString *> *)extensions {
    [_lock lock];
    @try {
        TSDirectoryIndex *directory = [self ts_directoryIndexForRelativePath:relativePath];
        for (NSString *suffix in suffixes) {
            NSString *stemmed = [baseName stringByAppendingString:suffix];
            for (NSString *extension in extensions) {
                NSString *fileName = extension.length > 0
                                         ? [stemmed stringByAppendingPathExtension:extension]
                                         : stemmed;
                NSString *actualName = [directory actualNameForName:fileName];
                if (actualName == nil) {
                    continue;
                }
                NSString *actualRelative = directory.relativePath.length > 0
                                               ? [directory.relativePath stringByAppendingPathComponent:actualName]
                                               : actualName;
                return [self ts_checkedURLForRelativePath:actualRelative];
            }
        }
        return nil;
    } @finally {
        [_lock unlock];
    }
}

- (nullable NSURL *)iconURLForBundleIdentifier:(NSString *)bundleID
                                    displayName:(nullable NSString *)displayName
                                          scale:(CGFloat)scale {
    return TSIconURL(self, bundleID, displayName, scale, TSDeviceIdiomPhone);
}

- (nullable NSURL *)resourceURLForName:(NSString *)name
                      bundleIdentifier:(NSString *)bundleID
                                 scale:(CGFloat)scale {
    return TSResourceURL(self, name, bundleID, scale, TSDeviceIdiomPhone);
}

- (nullable NSURL *)imageURLForName:(NSString *)name scale:(CGFloat)scale {
    return TSLooseImageURL(self, name, scale, TSDeviceIdiomPhone);
}

- (nullable TSIconMatch *)iconMatchForRequest:(TSIconRequest *)request {
    return TSIconMatchInTheme(self, request);
}

- (nullable TSResourceMatch *)resourceMatchForRequest:(TSResourceRequest *)request {
    return TSResourceMatchInTheme(self, request);
}

@end
