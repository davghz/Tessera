#import "TSOverrideWatch.h"
#import "../core/Tessera.h"
#import <fcntl.h>
#import <notify.h>
#import <sys/stat.h>
#import <unistd.h>

// All vnode handler and selection state belongs to this queue. A preference reload establishes
// a new baseline before its icon refresh begins, without publishing another generation.
static dispatch_queue_t gQueue;
static NSMutableDictionary<NSString *, dispatch_source_t> *gNodes;
static NSDictionary<NSString *, NSSet<NSString *> *> *gPathsByProvider;
static NSArray<NSURL *> *gRoots;
static NSDictionary *gFingerprint;
static NSUInteger gEpoch;
static BOOL gRescanScheduled;
static void TSInspect(BOOL baseline);

static void TSScheduleInspection(void) {
    if (gRescanScheduled || !gPathsByProvider.count) return;
    gRescanScheduled = YES;
    NSUInteger epoch = gEpoch;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), gQueue, ^{
        if (epoch != gEpoch) return;
        gRescanScheduled = NO;
        TSInspect(NO);
    });
}

static void TSObserveNode(NSString *path, const struct stat *current, NSMutableSet *wanted) {
    [wanted addObject:path];
    dispatch_source_t existing = gNodes[path];
    if (existing) {
        struct stat prior;
        int fd = (int)dispatch_source_get_handle(existing);
        if (!fstat(fd, &prior) && current->st_dev == prior.st_dev && current->st_ino == prior.st_ino) return;
        dispatch_source_cancel(existing);
        [gNodes removeObjectForKey:path];
    }
    int fd = open(path.fileSystemRepresentation, O_EVTONLY | O_CLOEXEC);
    if (fd < 0) return;
    unsigned long events = DISPATCH_VNODE_WRITE | DISPATCH_VNODE_RENAME | DISPATCH_VNODE_DELETE | DISPATCH_VNODE_REVOKE;
    dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE, fd, events, gQueue);
    if (!source) { close(fd); return; }
    dispatch_source_set_cancel_handler(source, ^{ close(fd); });
    dispatch_source_set_event_handler(source, ^{ TSScheduleInspection(); });
    gNodes[path] = source;
    dispatch_resume(source);
}

// This also catches a fresh mobile root or nested artwork folder created after the selection.
static void TSObserveDirectoryOrParent(NSString *path, NSMutableSet *wanted) {
    while (path.length) {
        struct stat status;
        if (!stat(path.fileSystemRepresentation, &status) && S_ISDIR(status.st_mode)) {
            TSObserveNode(path, &status, wanted);
            return;
        }
        NSString *parent = path.stringByDeletingLastPathComponent;
        if ([path isEqual:parent]) return;
        path = parent;
    }
}

static BOOL TSSafeRelativePath(id path) {
    if (![path isKindOfClass:NSString.class]) return NO;
    for (NSString *component in [path componentsSeparatedByString:@"/"]) {
        if (!component.length || [component hasPrefix:@"."]) return NO;
    }
    return YES;
}

static NSDictionary *TSSelectedPaths(NSDictionary *overrides) {
    NSMutableDictionary<NSString *, NSMutableSet *> *grouped = [NSMutableDictionary dictionary];
    for (id choice in overrides.allValues) {
        if (![choice isKindOfClass:NSDictionary.class] || ![choice[@"Kind"] isEqual:@"theme"]) continue;
        NSString *name = choice[@"Theme"], *path = choice[@"Path"];
        if (![name isKindOfClass:NSString.class] || !name.length || !TSSafeRelativePath(path)) continue;
        if (!grouped[name]) grouped[name] = [NSMutableSet set];
        [grouped[name] addObject:path];
    }
    return grouped;
}

static void TSInspect(BOOL baseline) {
    NSMutableSet *wanted = [NSMutableSet set];
    NSMutableDictionary *fingerprint = [NSMutableDictionary dictionary];
    // Like TSThemeStore, the first installed directory (case-insensitive collision) wins;
    // a manual override refers to that directory's exact spelling.
    NSMutableSet *remaining = [NSMutableSet set];
    for (NSString *name in gPathsByProvider) [remaining addObject:name.lowercaseString];
    for (NSURL *root in gRoots) {
        if (!remaining.count) break;
        TSObserveDirectoryOrParent(root.path, wanted);
        NSArray *entries = [NSFileManager.defaultManager contentsOfDirectoryAtPath:root.path error:nil];
        for (NSString *entry in [entries sortedArrayUsingSelector:@selector(compare:)]) {
            if (![entry.pathExtension.lowercaseString isEqual:@"theme"]) continue;
            NSString *name = entry.stringByDeletingPathExtension;
            if (![remaining containsObject:name.lowercaseString]) continue;
            NSString *provider = [root.path stringByAppendingPathComponent:entry].stringByResolvingSymlinksInPath;
            struct stat directory;
            if (stat(provider.fileSystemRepresentation, &directory) || !S_ISDIR(directory.st_mode)) continue;
            [remaining removeObject:name.lowercaseString];
            if (!gPathsByProvider[name]) continue;
            TSObserveNode(provider, &directory, wanted);
            NSMutableDictionary *assets = [NSMutableDictionary dictionary];
            for (NSString *relative in gPathsByProvider[name]) {
                NSString *file = [provider stringByAppendingPathComponent:relative].stringByResolvingSymlinksInPath;
                if (![file hasPrefix:[provider stringByAppendingString:@"/"]]) continue;
                TSObserveDirectoryOrParent(file.stringByDeletingLastPathComponent, wanted);
                struct stat item;
                if (stat(file.fileSystemRepresentation, &item) || !S_ISREG(item.st_mode)) continue;
                TSObserveNode(file, &item, wanted);
                assets[relative] = @[file, @(item.st_dev), @(item.st_ino), @(item.st_size),
                                     @(item.st_mtimespec.tv_sec), @(item.st_mtimespec.tv_nsec)];
            }
            fingerprint[name] = @[provider, @(directory.st_dev), @(directory.st_ino), assets];
        }
    }
    for (NSString *path in gNodes.allKeys) {
        if ([wanted containsObject:path]) continue;
        dispatch_source_cancel(gNodes[path]);
        [gNodes removeObjectForKey:path];
    }
    BOOL changed = ![gFingerprint isEqual:fingerprint];
    gFingerprint = fingerprint;
    if (!baseline && changed) notify_post(TSThemesChangedNotification.UTF8String);
}

void TSObserveIconProviders(NSArray<NSURL *> *roots, NSDictionary *overrides) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gQueue = dispatch_queue_create("com.davgz.tessera.override-providers", DISPATCH_QUEUE_SERIAL);
        gNodes = [NSMutableDictionary dictionary];
    });
    dispatch_sync(gQueue, ^{
        gEpoch++;
        gRescanScheduled = NO;
        gPathsByProvider = TSSelectedPaths(overrides);
        gRoots = roots;
        TSInspect(YES);
    });
}
