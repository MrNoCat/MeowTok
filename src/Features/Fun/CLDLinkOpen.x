// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Links to TikTok videos → MeowTok.
//
// 0.54 (owner): the clipboard reminder «Открыть ссылку из буфера?» is removed. MeowTok no longer
// looks at the clipboard on launch and never shows that sheet.
//
// 0.55 (owner: «ссылка на видео сразу ведёт в MeowTok, без предупреждений и копирования»).
// A tapped https://…tiktok.com link is routed by iOS through Apple's associated-domains file of
// tiktok.com, which names ByteDance's team: a re-signed app can never be chosen for it — iOS opens
// Safari / the App Store page, and no tweak can change that. What MeowTok can do is take the link
// through TikTok's own URL scheme, which a re-signed app keeps:
//     tiktok://cld/<the link>      or      tiktok://cld?u=<the link, URL-encoded>
// One share-sheet shortcut («Открыть в MeowTok»: Open URL tiktok://cld/ + Shortcut Input) then
// opens any TikTok link straight in MeowTok, no copying, no prompt. The link goes to TikTok's own
// universal-link handling (CLDOpenTikTokURL), exactly as if iOS had delivered it.
#import <UIKit/UIKit.h>
#import "CLDLogger.h"

void CLDOpenTikTokURL(NSURL *url) {
    NSUserActivity *ua = [[NSUserActivity alloc] initWithActivityType:NSUserActivityTypeBrowsingWeb];
    ua.webpageURL = url;
    UIApplication *app = UIApplication.sharedApplication;
    for (UIScene *sc in app.connectedScenes) {
        id d = sc.delegate;
        if ([d respondsToSelector:@selector(scene:continueUserActivity:)]) {
            [d scene:sc continueUserActivity:ua];
            CLDLog(@"links: opened %@ via scene", url.host);
            return;
        }
    }
    id ad = app.delegate;
    if ([ad respondsToSelector:@selector(application:continueUserActivity:restorationHandler:)]) {
        [ad application:app continueUserActivity:ua restorationHandler:^(__unused NSArray *r) {}];
        CLDLog(@"links: opened %@ via app delegate", url.host);
    }
}

// tiktok://cld/<link> or tiktok://cld?u=<link> → the TikTok web link inside, else nil.
static NSURL *CLDLinkInside(NSURL *u) {
    if (![u.scheme.lowercaseString isEqualToString:@"tiktok"] || ![u.host.lowercaseString isEqualToString:@"cld"]) return nil;
    NSString *raw = nil;
    // Only read u=/url= query items for the path-less form `tiktok://cld?u=...` so inner TikTok URLs with `u=` aren't hijacked.
    if (u.path.length <= 1) {
        NSURLComponents *c = [NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO];
        for (NSURLQueryItem *q in c.queryItems) if ([q.name isEqualToString:@"u"] || [q.name isEqualToString:@"url"]) raw = q.value;
    }
    if (!raw.length) {
        NSString *s = u.absoluteString;
        NSRange r = [s rangeOfString:@"cld/" options:NSCaseInsensitiveSearch];
        if (r.location != NSNotFound) raw = [s substringFromIndex:NSMaxRange(r)];
        NSString *lo = raw.lowercaseString;
        if (raw.length && ![lo hasPrefix:@"http://"] && ![lo hasPrefix:@"https://"]) {
            NSString *decoded = raw.stringByRemovingPercentEncoding;
            if (decoded.length) raw = decoded;
        }
    }
    if (!raw.length) return nil;
    if (![raw.lowercaseString hasPrefix:@"http://"] && ![raw.lowercaseString hasPrefix:@"https://"]) raw = [@"https://" stringByAppendingString:raw];
    NSURL *link = [NSURL URLWithString:raw] ?: [NSURL URLWithString:[raw stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLFragmentAllowedCharacterSet]];
    NSString *host = link.host.lowercaseString;
    if (!link || !([host isEqualToString:@"tiktok.com"] || [host hasSuffix:@".tiktok.com"])) return nil;   // TikTok links only
    if (![link.scheme.lowercaseString isEqualToString:@"https"]) {
        NSURLComponents *lc = [NSURLComponents componentsWithURL:link resolvingAgainstBaseURL:NO];
        lc.scheme = @"https";
        link = lc.URL;
        if (!link) return nil;
    }
    return link;
}

static NSSet<UIOpenURLContext *> *CLDHandleLinks(NSSet<UIOpenURLContext *> *contexts, NSTimeInterval delay) {
    NSMutableSet<UIOpenURLContext *> *remaining = [NSMutableSet set];
    for (UIOpenURLContext *ctx in contexts) {
        NSURL *link = CLDLinkInside(ctx.URL);
        if (!link) {
            [remaining addObject:ctx];
            continue;
        }
        CLDLog(@"links: %@ from the tiktok://cld route", link.host);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            CLDOpenTikTokURL(link);
        });
    }
    return remaining;
}

%group LinkRoute
%hook SceneDelegate
- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)contexts {
    NSSet<UIOpenURLContext *> *remaining = contexts;
    @try { remaining = CLDHandleLinks(contexts, 0.15); } @catch (__unused NSException *e) {}
    if (remaining.count) %orig(scene, remaining);
}
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    %orig;
    // Cold start from the route: TikTok's home is built first, then the link opens over it.
    @try { CLDHandleLinks(options.URLContexts, 2.0); } @catch (__unused NSException *e) {}
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    Class cls = NSClassFromString(@"SceneDelegate");
    if (cls && [cls instancesRespondToSelector:@selector(scene:openURLContexts:)] &&
        [cls instancesRespondToSelector:@selector(scene:willConnectToSession:options:)]) {
        %init(LinkRoute);
    } else {
        CLDLog(@"links: SceneDelegate route not installed (class %@)", cls);
    }
}
