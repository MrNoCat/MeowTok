// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDLoc.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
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
static NSString *CLDTikTokLang(void) {
    static NSString *cached;
    static CFAbsoluteTime at;
    static BOOL appUp;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (cached && (now - at < 20 || !NSThread.isMainThread)) return cached;
    NSString *code = nil;
    if (NSThread.isMainThread) {
        if (!appUp) appUp = UIApplication.sharedApplication.applicationState != UIApplicationStateBackground && UIApplication.sharedApplication.keyWindow != nil;
        if (appUp) {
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
    cached = CLDMapLang(code);
    if (appUp) at = now;
    return cached;
}

NSString *CLDLang(void) {
    NSString *l = [CLDSettings.shared objectForKey:@"app.language"];
    if ([l isKindOfClass:NSString.class] && ([l isEqualToString:@"ru"] || [l isEqualToString:@"uk"] || [l isEqualToString:@"be"] || [l isEqualToString:@"en"])) return l;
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
