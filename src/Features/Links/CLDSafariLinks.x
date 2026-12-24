// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «MeowTok для Safari» (2.1.8, owner: «при установке мода в Safari добавляется расширение, и все ссылки на TikTok
// открываются в MeowTok, даже с другим bundle ID»). The extension (src/SafariExtension, PlugIns/MeowTokSafari.appex) turns
// a tiktok.com page into meowtok://open?url=<https address>. Here that URL becomes what TikTok gets for a tapped
// universal link: an NSUserActivity (browsing web) with that address, handed to TikTok's own scene delegate
// (-scene:continueUserActivity:), so TikTok opens the video / profile / sound / short link itself. A cold start keeps
// the address until TikTok's scene is up.
// iOS lets only the user switch a Safari extension on (Settings → Safari → Extensions). The mod cannot do it; it shows
// once how, when the extension is in the app, and the menu row «Ссылки из Safari» shows it again.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDLoc.h"
#import "CLDSheet.h"

static NSURL *CLDWebURLFrom(NSURL *u) {
    if (![u.scheme.lowercaseString isEqualToString:@"meowtok"]) return nil;
    NSURLComponents *c = [NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO];
    NSString *raw = nil;
    for (NSURLQueryItem *q in c.queryItems) if ([q.name isEqualToString:@"url"]) raw = q.value;
    NSURL *web = raw.length ? [NSURL URLWithString:raw] : nil;
    NSString *host = web.host.lowercaseString;
    NSString *scheme = web.scheme.lowercaseString;
    if (!([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"]) || !host.length) return nil;
    if (![host isEqualToString:@"tiktok.com"] && ![host hasSuffix:@".tiktok.com"]) return nil;
    if ([scheme isEqualToString:@"http"]) {
        NSURLComponents *up = [NSURLComponents componentsWithURL:web resolvingAgainstBaseURL:NO];
        up.scheme = @"https";
        web = up.URL;
    }
    return web;
}

// 2.1.11 (owner: «сейчас эта функция не работает»): a video / photo / hashtag link goes straight to TikTok's own screen
// through its router (aweme://aweme/detail/<id>, aweme://challenge/detail/0?hashtag=…) — the native path, not the
// universal-link one, which TikTok may check against its own signature. Anything else still goes as a universal link.
static NSString *CLDAwemeRoute(NSURL *web) {
    NSString *p = web.path ?: @"";
    NSRegularExpression *vid = [NSRegularExpression regularExpressionWithPattern:@"^/(?:@[^/]+/)?(?:video|photo|v)/(\\d{6,25})" options:0 error:nil];
    NSTextCheckingResult *m = [vid firstMatchInString:p options:0 range:NSMakeRange(0, p.length)];
    if (m && m.numberOfRanges > 1) return [@"aweme://aweme/detail/" stringByAppendingString:[p substringWithRange:[m rangeAtIndex:1]]];
    NSRegularExpression *tag = [NSRegularExpression regularExpressionWithPattern:@"^/tag/([^/?#]+)" options:0 error:nil];
    m = [tag firstMatchInString:p options:0 range:NSMakeRange(0, p.length)];
    if (m && m.numberOfRanges > 1) {
        NSString *t = [[p substringWithRange:[m rangeAtIndex:1]] stringByRemovingPercentEncoding] ?: @"";
        NSMutableCharacterSet *allowed = [NSCharacterSet.URLQueryAllowedCharacterSet mutableCopy];
        [allowed removeCharactersInString:@"&+=#?/%\\"];
        NSString *q = [t stringByAddingPercentEncodingWithAllowedCharacters:allowed];
        if (q.length) return [@"aweme://challenge/detail/0?hashtag=" stringByAppendingString:q];
    }
    return nil;
}

static BOOL CLDRouteTo(NSString *route) {
    Class r = NSClassFromString(@"AWERouter");
    SEL s = NSSelectorFromString(@"transferToURLString:");
    if (!route || ![r respondsToSelector:s]) return NO;
    @try { ((void (*)(id, SEL, id))objc_msgSend)(r, s, route); } @catch (__unused NSException *e) { return NO; }
    CLDLog(@"safari link: → %@ (TikTok's router)", route);
    return YES;
}

static void CLDOpenWeb(NSURL *web) {
    if (CLDRouteTo(CLDAwemeRoute(web))) return;
    UIApplication *app = UIApplication.sharedApplication;
    NSUserActivity *a = [[NSUserActivity alloc] initWithActivityType:NSUserActivityTypeBrowsingWeb];
    a.webpageURL = web;
    for (UIScene *s in app.connectedScenes) {
        id<UISceneDelegate> d = s.delegate;
        if ([d respondsToSelector:@selector(scene:continueUserActivity:)]) {
            CLDLog(@"safari link: %@%@ → TikTok (scene)", web.host ?: @"", web.path ?: @"");
            [d scene:s continueUserActivity:a];
            return;
        }
    }
    id<UIApplicationDelegate> ad = app.delegate;
    if ([ad respondsToSelector:@selector(application:continueUserActivity:restorationHandler:)]) {
        CLDLog(@"safari link: %@%@ → TikTok (app)", web.host ?: @"", web.path ?: @"");
        [ad application:app continueUserActivity:a restorationHandler:^(__unused NSArray *r) {}];
        return;
    }
    CLDLog(@"safari link: nobody takes %@%@", web.host ?: @"", web.path ?: @"");
}

BOOL CLDPatcherLoginURL(NSURL *url, double delay);
static NSURL *gPending;   // a cold start: the address waits for TikTok's scene
static void CLDOpenLater(NSURL *web, double delay) {
    gPending = web;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSURL *u = gPending;
        gPending = nil;
        if (u) CLDOpenWeb(u);
    });
}

%group SceneOpenURL
%hook CLDSceneDelegateOpen
- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)contexts {
    NSMutableSet *rest = [NSMutableSet set];
    for (UIOpenURLContext *c in contexts) {
        if (CLDPatcherLoginURL(c.URL, 0.3)) continue;   // 2.1.21: Meow Patcher's login (CLDPatcherAccount.m)
        NSURL *web = CLDWebURLFrom(c.URL);
        if ([c.URL.scheme.lowercaseString isEqualToString:@"meowtok"]) { if (web) CLDOpenLater(web, 0.05); continue; }
        [rest addObject:c];
    }
    if (rest.count) %orig(scene, rest);
}
%end
%end

%group SceneWillConnect
%hook CLDSceneDelegateConnect
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    %orig;
    @try {
        for (UIOpenURLContext *c in options.URLContexts) {
            if (CLDPatcherLoginURL(c.URL, 2.0)) break;   // a cold start: after TikTok's first screens
            NSURL *web = CLDWebURLFrom(c.URL);
            if (web) { CLDOpenLater(web, 1.5); break; }   // TikTok builds its first screens first
        }
    } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - the one-time guide

BOOL CLDSafariExtensionInstalled(void) {
    NSString *p = [NSBundle.mainBundle.builtInPlugInsPath stringByAppendingPathComponent:@"MeowTokSafari.appex"];
    return [NSFileManager.defaultManager fileExistsAtPath:p];
}

void CLDShowSafariGuide(UIViewController *from) {
    if (!from) return;
    NSString *text = CLDSafariExtensionInstalled()
        ? CLDL(@"Один раз включи расширение MeowTok: Настройки → Приложения → Safari → Расширения → MeowTok → включить, и для tiktok.com выбери «Разрешить». После этого ссылки TikTok, открытые в Safari, сразу переходят в MeowTok. Из Telegram и других приложений со своим браузером открывай ссылку в Safari: в их браузерах расширения Safari не работают. Включить расширение iOS позволяет только тебе самому.")
        : CLDL(@"Расширения MeowTok для Safari нет в этой установке. Обнови Meow Patcher (1.2.3 и новее кладёт его всегда) и пропатчи TikTok заново. Если сертификат выдан только под одно приложение, iOS не даст поставить расширение: тогда экспортируй IPA или возьми сертификат под любой bundle ID.");
    [CLDSheet showActionsFrom:from title:CLDL(@"Ссылки из Safari") subtitle:text actions:@[CLDL(@"Понятно")] symbols:@[@"safari"]
                  destructive:-1 onPick:^(__unused NSInteger i) {}];
}

static void CLDMaybeShowGuide(void) {
    if (!CLDSafariExtensionInstalled() || [CLDSettings.shared boolForKey:@"safari.guideShown2"]) return;
    static int tries = 0;
    if (tries >= 6) return;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        if (++tries < 6) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDMaybeShowGuide(); });
        return;
    }
    UIWindow *w = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class]) for (UIWindow *x in ((UIWindowScene *)s).windows) if (x.isKeyWindow) w = x;
    UIViewController *top = w.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!top || top.isBeingPresented || top.isBeingDismissed) {
        if (++tries < 6) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDMaybeShowGuide(); });
        return;
    }
    [CLDSettings.shared setBool:YES forKey:@"safari.guideShown2"];
    CLDShowSafariGuide(top);
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    // TikTok's scene delegate class, as its Info.plist names it.
    NSDictionary *m = NSBundle.mainBundle.infoDictionary[@"UIApplicationSceneManifest"];
    NSArray *roles = [m[@"UISceneConfigurations"] isKindOfClass:NSDictionary.class] ? m[@"UISceneConfigurations"][@"UIWindowSceneSessionRoleApplication"] : nil;
    NSString *name = [roles isKindOfClass:NSArray.class] && [roles.firstObject isKindOfClass:NSDictionary.class] ? roles.firstObject[@"UISceneDelegateClassName"] : nil;
    // A Swift class name in Info.plist may be «Module.Class»: NSClassFromString takes that form too.
    Class sd = name.length ? NSClassFromString(name) : nil;
    BOOL hookedAny = NO;
    if (sd && class_getInstanceMethod(sd, @selector(scene:openURLContexts:))) {
        %init(SceneOpenURL, CLDSceneDelegateOpen = sd);
        hookedAny = YES;
    }
    if (sd && class_getInstanceMethod(sd, @selector(scene:willConnectToSession:options:))) {
        %init(SceneWillConnect, CLDSceneDelegateConnect = sd);
        hookedAny = YES;
    }
    if (hookedAny) {
        CLDLog(@"safari link: meowtok:// on %@", name);
    } else CLDLog(@"safari link: no scene delegate to take meowtok:// (%@)", name ?: @"-");
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        static BOOL once;
        if (once) return;
        once = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDMaybeShowGuide(); });
    }];
}
