// Keep these bundle IDs in sync with the explicit Helix filter in Tessera.plist.
#import <Foundation/Foundation.h>

static inline NSDictionary<NSString *, NSString *> *TSInterfaceApps(void) {
    return @{@"com.apple.mobilephone": @"Phone", @"com.apple.mobilenotes": @"Notes",
             @"org.coolstar.SileoStore": @"Sileo", @"com.apple.mobilemail": @"Mail",
             @"com.apple.MobileSMS": @"Messages", @"com.apple.mobilesafari": @"Safari",
             @"com.apple.weather": @"Weather"};
}
