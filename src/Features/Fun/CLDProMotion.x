// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «ProMotion · 120 Гц» (fun.proMotion, owner 0.84: «принудительные 120 фпс в TikTok; на айфонах / айпадах
// без 120 Гц функцию нельзя включить — пишет, что устройство не поддерживает»).
//
// On iPhone, Core Animation caps every app at 60 Hz unless its Info.plist says
// CADisableMinimumFrameDurationOnPhone = YES; TikTok's does not. With the switch on, the key reads YES
// for TikTok's own bundle (CFBundle and NSBundle both answer it), so scrolling, animations and the
// feed run at the screen's full rate. Read by the system at launch — hence «после перезапуска».
// The switch is refused on screens without ProMotion (CLDDeviceHas120Hz, the menu checks it).
// Since 0.86 only NSBundle and the main bundle's info dictionary answer YES (no CFBundle hook — see
// below); whether Core Animation still sees the key that way is not checked on a device.
#import <UIKit/UIKit.h>
#import <sys/utsname.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL gPro = NO;
static CFStringRef const kKey = CFSTR("CADisableMinimumFrameDurationOnPhone");

BOOL CLDDeviceHas120Hz(void) {
    if (UIApplication.sharedApplication && UIScreen.mainScreen.maximumFramesPerSecond >= 100) return YES;
    struct utsname u;
    uname(&u);
    NSString *m = [NSString stringWithUTF8String:u.machine];
    // iPhone 13 Pro / Pro Max (14,2 14,3), 14 Pro (15,2 15,3), 15 Pro (16,1 16,2), 16 Pro (17,1 17,2),
    // the 2025 line (18,x: iPhone 17, Air, 17 Pro) — all ProMotion; their screens report 60 until the
    // app opts in, so they are known by name.
    for (NSString *p in @[@"iPhone14,2", @"iPhone14,3", @"iPhone15,2", @"iPhone15,3", @"iPhone16,1", @"iPhone16,2",
                          @"iPhone17,1", @"iPhone17,2", @"iPhone18,"])
        if ([m hasPrefix:p] && ([p hasSuffix:@","] || m.length == p.length)) return YES;
    return NO;
}

// 0.86 (owner's .ips, iOS 27, iPhone 15 Pro: crash at launch with ProMotion on — a CFNetwork thread hit
// «Failed to fault in a page with execute permissions» in CoreFoundation, its __TEXT page left rw-):
// the %hookf on CFBundleGetValueForInfoDictionaryKey patched CoreFoundation's code in place, which a
// sideloaded, non-jailbroken app may not do (the same failure as the SecItem %hookf in 0.27). Removed.
// No inline C hooks anywhere: only the NSBundle hook and the info dictionary entry below remain.

%hook NSBundle
- (id)objectForInfoDictionaryKey:(NSString *)key {
    if (gPro && self == NSBundle.mainBundle && [key isEqualToString:(__bridge NSString *)kKey]) return @YES;
    return %orig;
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    gPro = [CLDSettings.shared boolForKey:@"fun.proMotion"] && CLDDeviceHas120Hz();
    if (!gPro) return;
    // Also in the dictionary itself, for readers that look it up there.
    @try {
        NSDictionary *info = NSBundle.mainBundle.infoDictionary;
        if ([info isKindOfClass:NSMutableDictionary.class]) [(NSMutableDictionary *)info setObject:@YES forKey:(__bridge NSString *)kKey];
    } @catch (__unused NSException *e) {}
    %init;
    if (UIApplication.sharedApplication)
        CLDLog(@"ProMotion: 120 Hz asked for (screen max %ld)", (long)UIScreen.mainScreen.maximumFramesPerSecond);
    else
        CLDLog(@"ProMotion: 120 Hz asked for");
}
