// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDLoc.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <os/lock.h>
#import <stdatomic.h>
#import "CLDSettings.h"
#include "CLDLocTable.h"   // static const char *kCLDLocRows[][4] = {{ru, en, uk, be}, …}

// 2.1.19 (owner: «кнопки в профиле, и в принципе другие интерфейсы мода должны совпадать с языком в настройках тик ток»):
// «auto» (the default now) follows TikTok's own app language (-[AWELanguageManager currentLanguage], read on the main
// thread once the app is up, again at most every 20 s), before that the app's localization iOS picked.
static NSString *CLDMapLang(NSString *code) {
    NSString *c = [code isKindOfClass:NSString.class] ? code.lowercaseString : @"";
    for (NSString *k in @[@"ru", @"uk", @"be"]) if ([c hasPrefix:k]) return k;
    return @"en";
}
static BOOL CLDHasActiveWindow(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (s.activationState == UISceneActivationStateForegroundActive && [s isKindOfClass:UIWindowScene.class]) {
            if (((UIWindowScene *)s).windows.count > 0) return YES;
        }
    }
    return NO;
}
static os_unfair_lock gLangLock = OS_UNFAIR_LOCK_INIT;
static NSString *CLDTikTokLang(void) {
    static NSString *cached;
    static CFAbsoluteTime at;
    static BOOL appUp;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    os_unfair_lock_lock(&gLangLock);
    NSString *hit = cached;
    BOOL ready = appUp;
    CFAbsoluteTime age = now - at;
    os_unfair_lock_unlock(&gLangLock);
    if (hit && ((ready && age < 20) || (!ready && age < 2) || !NSThread.isMainThread)) return hit;
    NSString *code = nil;
    BOOL nowUp = ready;
    if (NSThread.isMainThread) {
        if (!nowUp) nowUp = UIApplication.sharedApplication.applicationState != UIApplicationStateBackground && CLDHasActiveWindow();
        if (nowUp) {
            @try {
                Class c = NSClassFromString(@"AWELanguageManager");
                SEL sh = NSSelectorFromString(@"sharedInstance"), cur = NSSelectorFromString(@"currentLanguage");
                id m = [c respondsToSelector:sh] ? ((id (*)(id, SEL))objc_msgSend)(c, sh) : nil;
                id v = [m respondsToSelector:cur] ? ((id (*)(id, SEL))objc_msgSend)(m, cur) : nil;
                if ([v isKindOfClass:NSString.class] && [(NSString *)v length]) code = v;
            } @catch (__unused NSException *e) {}
        }
    }
    if (!code.length) code = NSBundle.mainBundle.preferredLocalizations.firstObject ?: NSLocale.preferredLanguages.firstObject;
    NSString *mapped = CLDMapLang(code);
    os_unfair_lock_lock(&gLangLock);
    cached = mapped;
    appUp = nowUp;
    at = now;
    os_unfair_lock_unlock(&gLangLock);
    return mapped;
}

static _Atomic int gOverrideLang = -1; // -1 = unread, 0 = auto, 1 = ru, 2 = en, 3 = uk, 4 = be
static NSString * const kLangCodes[5] = { nil, @"ru", @"en", @"uk", @"be" };

NSString *CLDLang(void) {
    static dispatch_once_t obsOnce;
    dispatch_once(&obsOnce, ^{
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:nil
                                                    usingBlock:^(__unused NSNotification *n) {
            atomic_store_explicit(&gOverrideLang, -1, memory_order_relaxed);
        }];
    });
    int ov = atomic_load_explicit(&gOverrideLang, memory_order_relaxed);
    if (ov < 0) {
        NSString *l = [CLDSettings.shared objectForKey:@"app.language"];
        ov = 0;
        if ([l isKindOfClass:NSString.class]) {
            if ([l isEqualToString:@"ru"]) ov = 1;
            else if ([l isEqualToString:@"en"]) ov = 2;
            else if ([l isEqualToString:@"uk"]) ov = 3;
            else if ([l isEqualToString:@"be"]) ov = 4;
        }
        atomic_store_explicit(&gOverrideLang, ov, memory_order_relaxed);
    }
    if (ov >= 1 && ov <= 4) return kLangCodes[ov];
    return CLDTikTokLang();
}

NSString *CLDL(NSString *ru) {
    if (![ru isKindOfClass:NSString.class] || !ru.length) return ru;
    NSString *lang = CLDLang();
    if ([lang isEqualToString:@"ru"]) return ru;
    static NSDictionary<NSString *, NSArray<NSString *> *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        size_t n = sizeof kCLDLocRows / sizeof kCLDLocRows[0];
        NSMutableDictionary *t = [NSMutableDictionary dictionaryWithCapacity:n];
        for (size_t i = 0; i < n; i++)
            t[@(kCLDLocRows[i][0])] = @[ @(kCLDLocRows[i][1]), @(kCLDLocRows[i][2]), @(kCLDLocRows[i][3]) ];
        table = t;
    });
    NSArray<NSString *> *row = table[ru];
    if (!row) return ru;
    NSString *out = [lang isEqualToString:@"uk"] ? row[1] : [lang isEqualToString:@"be"] ? row[2] : row[0];
    return out.length ? out : ru;
}
