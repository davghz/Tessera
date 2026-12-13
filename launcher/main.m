#import <UIKit/UIKit.h>

// Settings registers prefs: on iOS 15. Use the same LaunchServices entry point as uiopen.
@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options;
@end

@interface TSLauncherDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
@property(nonatomic, strong) UIButton *retryButton;
@property(nonatomic) BOOL openOnActivation;
@end

@implementation TSLauncherDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    UIViewController *controller = [UIViewController new];
    controller.view.backgroundColor = UIColor.systemBackgroundColor;
    self.retryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.retryButton setTitle:@"Open Tessera Settings" forState:UIControlStateNormal];
    [self.retryButton addTarget:self action:@selector(openSettings) forControlEvents:UIControlEventTouchUpInside];
    self.retryButton.hidden = YES;
    self.retryButton.translatesAutoresizingMaskIntoConstraints = NO;
    [controller.view addSubview:self.retryButton];
    [NSLayoutConstraint activateConstraints:@[
        [self.retryButton.centerXAnchor constraintEqualToAnchor:controller.view.centerXAnchor],
        [self.retryButton.centerYAnchor constraintEqualToAnchor:controller.view.centerYAnchor],
        [self.retryButton.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    self.openOnActivation = YES;
    return YES;
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    self.openOnActivation = YES;
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    if (!self.openOnActivation) return;
    self.openOnActivation = NO;
    [self openSettings];
}

- (void)openSettings {
    NSURL *url = [NSURL URLWithString:@"prefs:root=Tessera"];
    self.retryButton.hidden = [[LSApplicationWorkspace defaultWorkspace] openSensitiveURL:url withOptions:@{}];
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(TSLauncherDelegate.class));
    }
}
