#import "../core/TSArtwork.h"
#import "TSInterfacePublication.h"
#import "../core/Tessera.h"
#import <ImageIO/ImageIO.h>
#import <notify.h>
#include <errno.h>
#include <fcntl.h>
#include <stdatomic.h>
#include <sys/stat.h>
#include <unistd.h>

const char TSInterfacePublished[] = "com.davgz.tessera/interface-published";
static NSString *const TSDirectory = @"/var/jb/Library/Themes/.Tessera";
static NSString *const TSManifestName = @"Interface.plist";
static const NSUInteger TSManifestLimit = 64 * 1024;
static const NSUInteger TSFileLimit = 8 * 1024 * 1024;
static const NSUInteger TSTotalLimit = 128 * 1024 * 1024;
static _Atomic(uint64_t) gRevision;

typedef struct {
    NSUInteger entries, files, bytes;
    uint64_t revision;
} TSStageBudget;

static BOOL TSValidNames(id names) {
    if (![names isKindOfClass:NSArray.class] || [names count] > 256) return NO;
    for (id name in names) {
        if (![name isKindOfClass:NSString.class] || ![name length] || [name length] > 255 ||
            [name isAbsolutePath] || [name containsString:@"/"] || [name isEqual:@"."] || [name isEqual:@".."] ||
            [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return NO;
    }
    return YES;
}

static NSURL *TSGenerationRoot(NSString *directory, id uuid) {
    if (![uuid isKindOfClass:NSString.class] || [uuid length] != 36) return nil;
    NSUUID *parsed = [[NSUUID alloc] initWithUUIDString:uuid];
    if (![parsed.UUIDString isEqualToString:uuid]) return nil;
    return [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:
                                  [@"Interface-" stringByAppendingString:uuid]] isDirectory:YES];
}

static NSDictionary *TSReadManifest(NSString *directory) {
    NSURL *url = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:TSManifestName]];
    // The app may be reading on its launch thread. Reject links and special files before
    // attempting a potentially blocking read; validate the very descriptor being consumed.
    int fd = open(url.fileSystemRepresentation, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return nil;
    struct stat st;
    if (fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_size <= 0 || (uint64_t)st.st_size > TSManifestLimit) {
        close(fd);
        return nil;
    }
    NSFileHandle *file = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
    NSData *data = [file readDataUpToLength:TSManifestLimit + 1 error:nil];
    [file closeAndReturnError:nil];
    if (!data.length || data.length > TSManifestLimit) return nil;
    id manifest = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:nil];
    return [manifest isKindOfClass:NSDictionary.class] && [manifest[@"version"] isEqual:@1] ? manifest : nil;
}

static NSDictionary *TSSelectionInDirectory(NSString *directory) {
    NSDictionary *manifest = TSReadManifest(directory);
    NSURL *root = TSGenerationRoot(directory, manifest[@"generation"]);
    NSArray *names = manifest[@"names"];
    if (!root || !TSValidNames(names) || !names.count) return nil;
    // The UUID limits reads to a snapshot in our own directory.
    struct stat st;
    if (lstat(root.fileSystemRepresentation, &st) || !S_ISDIR(st.st_mode)) return nil;
    return @{@"root":root, @"names":names};
}

NSDictionary *TSInterfaceSelection(void) {
    return TSSelectionInDirectory(TSDirectory);
}

static BOOL TSReverseDNS(NSString *name) {
    // A bare `<bundle id>/` directory is an AN-13 artwork family. Requiring at least two
    // dot-separated non-empty components keeps ordinary top-level names (Icons, Sounds) out.
    NSArray<NSString *> *parts = [name componentsSeparatedByString:@"."];
    if (parts.count < 2) return NO;
    for (NSString *part in parts)
        if (!part.length) return NO;
    return YES;
}

static BOOL TSInterfacePath(NSString *relative) {
    NSArray<NSString *> *parts = relative.lowercaseString.pathComponents;
    NSString *family = parts.firstObject;
    if ([family isEqual:@"bundles"] || [family isEqual:@"folders"] ||
        [family isEqual:@"uiimages"] || [family isEqual:@"fallback"]) return YES;
    // AN-13 loose bundle artwork. The directory itself must be admitted so the enumerator
    // descends into it; a stray top-level file with dots is dropped by the raster-extension
    // filter below (and is never reachable through the resolver anyway).
    if (TSReverseDNS(family)) return YES;
    if (![family isEqual:@"files"]) return NO;
    return (parts.count < 2 || [parts[1] isEqual:@"applications"]) &&
           (parts.count < 3 || [parts[2] isEqual:@"calculator.app"]);
}

static BOOL TSSupportedRaster(NSData *data, NSString *ext) {
    if (!data.length) return NO;
    BOOL isPNG = [ext isEqual:@"png"];
    static const uint8_t png[] = {137,80,78,71,13,10,26,10}, jpeg[] = {255,216,255};
    size_t length = isPNG ? sizeof(png) : sizeof(jpeg);
    if (data.length < length || memcmp(data.bytes, isPNG ? png : jpeg, length)) return NO;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source) return NO;
    NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    NSUInteger width = [properties[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedIntegerValue];
    NSUInteger height = [properties[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedIntegerValue];
    CFStringRef type = CGImageSourceGetType(source);
    BOOL valid = type && CFEqual(type, isPNG ? CFSTR("public.png") : CFSTR("public.jpeg")) &&
                 CGImageSourceGetCount(source) == 1 && width && width <= 4096 && height && height <= 4096;
    CFRelease(source);
    return valid;
}

static BOOL TSStageRaster(NSURL *source, NSString *prefix, NSURL *destination, TSStageBudget *budget) {
    // Verify the opened descriptor, including internal file symlinks. A link outside this
    // theme, a directory, a FIFO or another non-regular object supplies no image.
    int fd = open(source.fileSystemRepresentation, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return YES;
    NSFileHandle *file = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
    NSData *data = nil;
    @try {
        struct stat st;
        char path[PATH_MAX];
        if (fstat(fd, &st) || !S_ISREG(st.st_mode) || fcntl(fd, F_GETPATH, path) < 0) return YES;
        NSString *actual = [NSFileManager.defaultManager stringWithFileSystemRepresentation:path length:strlen(path)];
        if (![actual hasPrefix:prefix]) return YES;
        if (++budget->files > 16384) return NO;
        if (st.st_size > 0 && (uint64_t)st.st_size <= TSFileLimit) {
            data = [file readDataUpToLength:(NSUInteger)st.st_size error:nil];
            if (!data || data.length != (NSUInteger)st.st_size) return NO;
        }
    } @finally {
        [file closeAndReturnError:nil];
    }
    // Preserve a selected corrupt/wrong-type file as a miss at decode time. This also keeps it
    // from revealing unrelated bytes or allowing a lower theme to win after publication.
    if (!TSSupportedRaster(data, source.pathExtension.lowercaseString)) data = NSData.data;
    if (budget->bytes + data.length > TSTotalLimit) return NO;
    budget->bytes += data.length;
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm createDirectoryAtURL:destination.URLByDeletingLastPathComponent withIntermediateDirectories:YES
                       attributes:nil error:nil]) return NO;
    return [data writeToURL:destination options:0 error:nil];
}

static BOOL TSStageTheme(TSTheme *theme, NSURL *destination, NSDictionary *disabled, TSStageBudget *budget) {
    NSURL *source = theme.URL;
    char root[PATH_MAX], parent[PATH_MAX];
    if (!realpath(source.fileSystemRepresentation, root) ||
        !realpath(source.URLByDeletingLastPathComponent.fileSystemRepresentation, parent)) return NO;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *actualRoot = [fm stringWithFileSystemRepresentation:root length:strlen(root)];
    NSString *actualParent = [fm stringWithFileSystemRepresentation:parent length:strlen(parent)];
    if (![actualRoot.stringByDeletingLastPathComponent isEqual:actualParent]) return YES;
    NSString *prefix = [actualRoot stringByAppendingString:@"/"];
    NSURL *base = [NSURL fileURLWithPath:actualRoot isDirectory:YES];
    __block BOOL complete = YES;
    NSDirectoryEnumerator *enumerator = [fm enumeratorAtURL:base includingPropertiesForKeys:@[NSURLIsDirectoryKey, NSURLIsSymbolicLinkKey]
        options:0 errorHandler:^BOOL(NSURL *url, NSError *error) { complete = NO; return NO; }];
    for (NSURL *url in enumerator) @autoreleasepool {
        if (++budget->entries > 65536 || budget->revision != atomic_load(&gRevision)) return NO;
        if (![url.path hasPrefix:prefix]) return NO;
        NSString *relative = [url.path substringFromIndex:prefix.length];
        if (!TSInterfacePath(relative)) {
            // On iOS 15, skipping descendants while positioned on Info.plist can skip
            // the next sibling directory's children, including the entire Bundles tree.
            NSNumber *isDirectory = nil;
            if ([url getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil] && isDirectory.boolValue)
                [enumerator skipDescendants];
            continue;
        }
        // NSDirectoryEnumerator does not descend into directory symlinks or traverse cycles.
        NSString *ext = url.pathExtension.lowercaseString;
        if (![ext isEqual:@"png"] && ![ext isEqual:@"jpg"] && ![ext isEqual:@"jpeg"]) continue;
        if (disabled.count && !TSAllowsArtwork(disabled, theme.name, TSArtworkKeyForPath(relative) ?: TSInterfaceKey)) continue;
        NSURL *out = [destination URLByAppendingPathComponent:relative];
        if (!TSStageRaster(url, prefix, out, budget)) return NO;
    }
    return enumerator && complete;
}

static void TSPrune(NSString *directory, NSURL *current, NSURL *previous) {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *entry in [fm contentsOfDirectoryAtPath:directory error:nil]) {
        if (![entry hasPrefix:@"Interface-"]) continue;
        NSURL *root = TSGenerationRoot(directory, [entry substringFromIndex:[@"Interface-" length]]);
        if (root && ![root isEqual:current] && ![root isEqual:previous]) [fm removeItemAtURL:root error:nil];
    }
}

static void TSPublish(NSString *directory, NSArray<NSURL *> *roots, NSArray *names, BOOL enabled, NSDictionary *disabled) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("com.davgz.tessera.interface-publication", DISPATCH_QUEUE_SERIAL); });
    uint64_t revision;
    @synchronized (TSTheme.class) { revision = atomic_fetch_add(&gRevision, 1) + 1; }
    NSArray *selection = enabled && TSValidNames(names) ? [names copy] : @[];
    dispatch_async(queue, ^{ @autoreleasepool {
        if (revision != atomic_load(&gRevision)) return;
        NSString *uuid = NSUUID.UUID.UUIDString;
        NSURL *root = TSGenerationRoot(directory, uuid);
        NSFileManager *fm = NSFileManager.defaultManager;
        BOOL complete = YES;
        NSMutableArray *published = [NSMutableArray array];
        TSStageBudget budget = { .revision = revision };
        if (selection.count) {
            complete = [fm createDirectoryAtURL:root withIntermediateDirectories:NO attributes:nil error:nil];
            TSThemeStore *store = [[TSThemeStore alloc] initWithRoots:roots activeThemeNames:selection];
            for (TSTheme *theme in store.activeThemes) {
                if (!complete) break;
                NSUInteger before = budget.files;
                NSString *leaf = [theme.name stringByAppendingPathExtension:@"theme"];
                NSURL *stagedTheme = [root URLByAppendingPathComponent:leaf isDirectory:YES];
                complete = TSStageTheme(theme, stagedTheme, disabled, &budget);
                if (complete && budget.files > before) [published addObject:theme.name];
            }
        }
        // Publish an empty selection on budget or I/O failure. Never expose a partial stack.
        NSDictionary *manifest = complete && published.count
            ? @{@"version":@1, @"names":published, @"generation":uuid} : @{@"version":@1};
        NSURL *current = TSGenerationRoot(directory, manifest[@"generation"]);
        NSURL *previous = TSGenerationRoot(directory, TSReadManifest(directory)[@"generation"]);
        NSString *path = [directory stringByAppendingPathComponent:TSManifestName];
        BOOL notify = NO;
        @synchronized (TSTheme.class) {
            if (revision == atomic_load(&gRevision)) {
                NSData *data = [NSPropertyListSerialization dataWithPropertyList:manifest
                     format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
                if (data.length && data.length <= TSManifestLimit && [data writeToFile:path options:NSDataWritingAtomic error:nil]) {
                    notify = YES;
                } else {
                    [fm removeItemAtPath:path error:nil];
                    current = nil;
                    notify = YES;
                }
            }
        }
        if (notify) {
            notify_post(TSInterfacePublished);
            TSPrune(directory, current, previous);
            if (!complete) NSLog(@"Tessera: interface artwork publication failed, using native images");
        } else if (selection.count) {
            [fm removeItemAtURL:root error:nil];
        }
    }});
}

void TSInterfacePublish(NSArray *names, BOOL enabled, NSDictionary *disabled) {
    TSPublish(TSDirectory, TSThemeStore.defaultRoots, names, enabled, disabled);
}
