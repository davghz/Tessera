// Ordinary app processes use only the published raster families and named UIImage producers.
#import "TSAppInterface.h"
#import "TSInterfacePublication.h"
#import "../core/TSInterfaceApps.h"
#import <notify.h>
#if TS_INTERFACE_PROBE
extern void TSInterfaceProbeInstall(void);
extern void TSPhoneKeypadProbeInstall(void);
#endif

static NSDictionary *gSelection;
static NSArray<TSTheme *> *gInterfaceThemes;

TSResourceMatch *TSAppInterfaceMatch(TSResourceRequest *request) {
    NSArray *themes;
    @synchronized (TSTheme.class) {
        if (!gInterfaceThemes && gSelection) {
            NSMutableArray *active = [NSMutableArray array];
            NSURL *root = gSelection[@"root"];
            for (NSString *name in gSelection[@"names"]) {
                NSURL *url = [root URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"theme"]];
                TSTheme *theme = [TSTheme themeWithURL:url];
                if (theme) [active addObject:theme];
            }
            gInterfaceThemes = [active copy];
        }
        themes = gInterfaceThemes;
    }
    for (TSTheme *theme in themes) {
        TSResourceMatch *match = [theme resourceMatchForRequest:request];
        if (match) return match;
    }
    return nil;
}

static void TSReadInterfaceSelection(void) {
    @synchronized (TSTheme.class) {
        NSDictionary *selection = TSInterfaceSelection();
        if (selection == gSelection || [selection isEqual:gSelection]) return;
        if (selection) {
            static dispatch_once_t once;
            dispatch_once(&once, ^{ TSInstallNamedClients(YES); });
        }
        gSelection = selection;
        gInterfaceThemes = nil;
        TSSetAppInterfaceEnabled([selection[@"names"] count] > 0);
    }
    TSFlushNamedClients();
#if TS_TRACE_CLIENTS
    TSLog(@"interface publication %@ generation %llu", gSelection[@"names"], (unsigned long long)TSGeneration());
#endif
}

BOOL TSAppInterfaceStart(NSString *bundleIdentifier) {
    if (!TSInterfaceApps()[bundleIdentifier]) return NO;
#if TS_TRACE_CLIENTS
    CFTimeInterval start = CACurrentMediaTime();
#endif
    int token;
    notify_register_dispatch(TSInterfacePublished, &token, dispatch_get_main_queue(),
        ^(__unused int t) { TSReadInterfaceSelection(); });
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            TSReadInterfaceSelection();
        }];
    TSReadInterfaceSelection();
#if TS_INTERFACE_PROBE
    TSInterfaceProbeInstall();
    TSPhoneKeypadProbeInstall();
#endif
#if TS_TRACE_CLIENTS
    TSLog(@"interface startup %.3f ms", (CACurrentMediaTime() - start) * 1000);
    for (NSURL *url in TSThemeStore.defaultRoots) {
        NSError *error = nil;
        NSArray *entries = [NSFileManager.defaultManager contentsOfDirectoryAtURL:url includingPropertiesForKeys:nil options:0 error:&error];
        TSLog(@"interface root %@ listing=%d error=%@ %ld", url.path, entries != nil, error.domain, (long)error.code);
    }
#endif
    return YES;
}
