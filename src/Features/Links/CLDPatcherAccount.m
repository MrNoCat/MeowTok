// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// Meow Patcher accounts (2.1.21, owner 24.11: «вход в патчер через TikTok-аккаунт в MeowTok, привязка Telegram через бота,
// кнопка Telegram в TikTok-профиле, скрываемая в моде и в патчере»). The server and Meow Patcher 1.3.0 hold the other
// halves (server/vps/accounts.mjs).
//
// Login: Meow Patcher opens meowtok://patcher-login?code=<16 a-z0-9>. The mod asks «Войти в Meow Patcher как @handle?»; on
// «Войти» it sends the logged-in account (uid, @handle, nickname, a small avatar) with the code to
// POST https://github.com/MrNoCat/MeowTok/account/login/confirm and opens meowpatcher://login?code=…; on «Отмена» it tells the server
// (POST /account/login/cancel) and opens meowpatcher://login?code=…&cancel=1. Not logged in to TikTok: it says so and
// sends Meow Patcher back the same way, cancelled.
// Profile: once an account has logged in, the mod sends its current @handle, nickname and avatar at launch
// (POST /account/refresh); a 404 means it never logged in (or the account is gone): it stops until the next login.
// Telegram: GET https://github.com/MrNoCat/MeowTok/tg.json → {uid: tg username} of everyone who linked and did not hide it (kept 60 s);
// the profile of such an account gets a Telegram capsule (CLDRecPlaque.x). «Кнопка Telegram в профиле» in the mod's
// menu sends POST /account/tg/visibility {uid, hidden}.
// Trust is the one of me.json: the server believes the uid the mod sends.
#import <UIKit/UIKit.h>
#import <ImageIO/ImageIO.h>
#import <os/lock.h>
#import "CLDRegistry.h"
#import "CLDSettings.h"
#import "CLDSafeKV.h"
#import "CLDSheet.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDDownloadHUD.h"
NSString *CLDVerifyToken(NSString *uid);   // CLDVerify.x (2.1.40)

// Bounded, redirect-hardened NSURLSessionDataDelegate for account & avatar requests.
@interface CLDAccFetch : NSObject <NSURLSessionDataDelegate>
+ (void)sendRequest:(NSURLRequest *)req
           maxBytes:(NSUInteger)maxBytes
 allowSafeRedirects:(BOOL)allowSafeRedirects
         completion:(void (^)(NSData * _Nullable data, NSInteger status, NSError * _Nullable error))completion;
@end

@implementation CLDAccFetch {
    NSUInteger _maxBytes;
    BOOL _allowSafeRedirects;
    NSMutableData *_buf;
    NSInteger _status;
    BOOL _overflowed;
    void (^_completion)(NSData *, NSInteger, NSError *);
}

+ (void)sendRequest:(NSURLRequest *)req
           maxBytes:(NSUInteger)maxBytes
 allowSafeRedirects:(BOOL)allowSafeRedirects
         completion:(void (^)(NSData * _Nullable, NSInteger, NSError * _Nullable))completion {
    CLDAccFetch *f = [CLDAccFetch new];
    f->_maxBytes = maxBytes;
    f->_allowSafeRedirects = allowSafeRedirects;
    f->_buf = [NSMutableData data];
    f->_completion = [completion copy];
    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    cfg.timeoutIntervalForRequest = req.timeoutInterval > 0 ? req.timeoutInterval : 15.0;
    cfg.timeoutIntervalForResource = 30.0;
    NSURLSession *s = [NSURLSession sessionWithConfiguration:cfg delegate:f delegateQueue:nil];
    [[s dataTaskWithRequest:req] resume];
    [s finishTasksAndInvalidate];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
        willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request
        completionHandler:(void (^)(NSURLRequest * _Nullable))completionHandler {
    if (!_allowSafeRedirects || !CLDIsSafeHTTPSURL(request.URL)) {
        completionHandler(nil);
        return;
    }
    completionHandler(request);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask
        didReceiveResponse:(NSURLResponse *)response
        completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    [_buf setLength:0];
    if ([response isKindOfClass:NSHTTPURLResponse.class]) {
        _status = ((NSHTTPURLResponse *)response).statusCode;
    }
    if (response.expectedContentLength > 0 && (uint64_t)response.expectedContentLength > (uint64_t)_maxBytes) {
        _overflowed = YES;
        completionHandler(NSURLSessionResponseCancel);
        return;
    }
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    if (_overflowed) return;
    if (_buf.length + data.length > _maxBytes) {
        _overflowed = YES;
        [_buf setLength:0];
        [dataTask cancel];
        return;
    }
    [_buf appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    void (^cb)(NSData *, NSInteger, NSError *) = _completion;
    _completion = nil;
    if (!cb) return;
    if (_overflowed || error) {
        cb(nil, _status, error ?: [NSError errorWithDomain:@"meowtok.acc" code:413 userInfo:nil]);
    } else {
        cb([_buf copy], _status, nil);
    }
}
@end

static NSString * const kAccountBase = @"https://github.com/MrNoCat/MeowTok";

// Security guard: never send live Keychain verification tokens or profile data to github.com (not an API backend).
static BOOL CLDAccEndpointReady(void) {
    NSURL *u = [NSURL URLWithString:kAccountBase];
    if (!CLDIsSafeHTTPSURL(u)) return NO;
    NSString *h = u.host.lowercaseString;
    if ([h isEqualToString:@"github.com"] || [h hasSuffix:@".github.com"]) return NO;
    return YES;
}

static UIViewController *CLDAccTop(void) {
    UIWindow *w = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class]) for (UIWindow *x in ((UIWindowScene *)s).windows) if (x.isKeyWindow) w = x;
    UIViewController *top = w.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}

static void CLDAccPost(NSString *path, NSDictionary *body, void (^done)(NSInteger code, NSDictionary *json)) {
    if (!CLDAccEndpointReady()) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(0, nil); });
        return;
    }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kAccountBase stringByAppendingString:path]]];
    r.HTTPMethod = @"POST";
    r.timeoutInterval = 20;
    [r setValue:@"application/json" forHTTPHeaderField:@"content-type"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    [CLDAccFetch sendRequest:r maxBytes:(512 * 1024) allowSafeRedirects:NO completion:^(NSData *d, NSInteger code, NSError *err) {
        id json = (d && d.length <= 512 * 1024) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (err) CLDLog(@"patcher account: %@ failed (%@)", path, err.localizedDescription);
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(code, [json isKindOfClass:NSDictionary.class] ? json : nil); });
    }];
}

static void CLDOpenPatcher(NSString *code, BOOL cancel) {
    NSString *u = [NSString stringWithFormat:@"meowpatcher://login?code=%@%@", code, cancel ? @"&cancel=1" : @""];
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:u] options:@{} completionHandler:^(BOOL ok) {
        if (!ok) CLDLog(@"patcher account: Meow Patcher did not open");
    }];
}

// The logged-in account as the server wants it; the avatar is fetched (≈160 px JPEG, ≤ 120 KB, base64).
static void CLDAccProfile(void (^done)(NSDictionary *profile)) {
    CLDRegistry *reg = CLDRegistry.shared;
    NSString *uid = reg.currentUID, *handle = reg.currentUsername;
    if (!uid.length || !handle.length) { done(nil); return; }
    id user = reg.currentUserModel;
    NSString *nick = nil;
    NSArray *urls = nil;
    id n = CLDSafeKV(user, @"nickname");
    if ([n isKindOfClass:NSString.class]) nick = n;
    id thumb = CLDSafeKV(user, @"avatarThumb");
    id ulist = thumb ? CLDSafeKV(thumb, @"originURLList") : nil;
    if ([ulist isKindOfClass:NSArray.class]) urls = ulist;
    NSMutableDictionary *p = [@{ @"uid": uid, @"handle": handle, @"nick": nick ?: handle } mutableCopy];
    NSString *au = [urls isKindOfClass:NSArray.class] && [urls.firstObject isKindOfClass:NSString.class] ? urls.firstObject : nil;
    NSURL *avatarURL = au.length ? [NSURL URLWithString:au] : nil;
    if (!CLDIsSafeHTTPSURL(avatarURL)) { done(p); return; }
    NSURLRequest *avReq = [NSURLRequest requestWithURL:avatarURL cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:12];
    [CLDAccFetch sendRequest:avReq maxBytes:(4 * 1024 * 1024) allowSafeRedirects:YES completion:^(NSData *d, NSInteger code, __unused NSError *e) {
        UIImage *img = nil;
        if (code >= 200 && code < 300 && d && d.length <= 4 * 1024 * 1024) {
            CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)d, NULL);
            if (src) {
                BOOL safeDims = NO;
                CFDictionaryRef props = CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
                if (props) {
                    NSDictionary *pr = (__bridge NSDictionary *)props;
                    NSInteger pw = [pr[(__bridge id)kCGImagePropertyPixelWidth] integerValue];
                    NSInteger ph = [pr[(__bridge id)kCGImagePropertyPixelHeight] integerValue];
                    CFRelease(props);
                    safeDims = (pw > 0 && ph > 0 && pw <= 4096 && ph <= 4096);
                }
                if (safeDims) {
                    CGImageRef cg = CGImageSourceCreateImageAtIndex(src, 0, NULL);
                    if (cg) { img = [UIImage imageWithCGImage:cg]; CGImageRelease(cg); }
                }
                CFRelease(src);
            }
        }
        NSString *b64 = nil;
        if (img.size.width > 1) {
            CGFloat side = 160;
            UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
            fmt.scale = 1;
            UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
                [img drawInRect:CGRectMake(0, 0, side, side)];
            }];
            NSData *jpg = nil;
            for (CGFloat q = 0.8; q >= 0.3; q -= 0.1) { jpg = UIImageJPEGRepresentation(small, q); if (jpg.length <= 120 * 1024) break; }
            if (jpg.length <= 120 * 1024) b64 = [jpg base64EncodedStringWithOptions:0];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (b64) p[@"avatar"] = b64; done(p); });
    }];
}

static NSString *CLDLoginCode(NSURL *url) {
    NSURLComponents *c = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    for (NSURLQueryItem *q in c.queryItems) {
        if (![q.name isEqualToString:@"code"]) continue;
        NSString *v = q.value.lowercaseString ?: @"";
        NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789"].invertedSet;
        if (v.length == 16 && [v rangeOfCharacterFromSet:bad].location == NSNotFound) return v;
    }
    return nil;
}

// YES when the URL was the patcher's login (taken here, not given to TikTok).
BOOL CLDPatcherLoginURL(NSURL *url, double delay) {
    if (![url.scheme.lowercaseString isEqualToString:@"meowtok"] || ![url.host.lowercaseString isEqualToString:@"patcher-login"]) return NO;
    if (!CLDAccEndpointReady()) { CLDLog(@"patcher account: login endpoint disabled"); return YES; }
    NSString *code = CLDLoginCode(url);
    if (!code) { CLDLog(@"patcher account: login link without a valid code"); return YES; }
    NSString *shortCode = [[code substringToIndex:4] uppercaseString];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *top = CLDAccTop();
        NSString *handle = CLDRegistry.shared.currentUsername;
        if (!top) return;
        if (!CLDRegistry.shared.currentUID.length || !handle.length) {
            [CLDSheet showActionsFrom:top title:CLDL(@"Сначала войди в TikTok") subtitle:CLDL(@"В Meow Patcher входят через аккаунт TikTok, открытый в MeowTok.")
                              actions:@[CLDL(@"Понятно")] symbols:@[@"person.crop.circle.badge.exclamationmark"] destructive:-1 onPick:^(__unused NSInteger i) {
                CLDOpenPatcher(code, YES);
            }];
            return;
        }
        NSString *sub = [NSString stringWithFormat:@"%@\nКод сессии: %@",
                         CLDL(@"Патчер получит твой @юзернейм, ник и аватарку. Пароль и вход TikTok остаются в TikTok."), shortCode];
        [CLDSheet showActionsFrom:top title:[NSString stringWithFormat:CLDL(@"Войти в Meow Patcher как @%@?"), handle]
                         subtitle:sub
                          actions:@[CLDL(@"Войти"), CLDL(@"Отмена")] symbols:@[@"checkmark.circle", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
            if (i != 0) {
                CLDAccPost(@"/account/login/cancel", @{ @"code": code }, nil);
                CLDOpenPatcher(code, YES);
                return;
            }
            CLDAccProfile(^(NSDictionary *profile) {
                if (!profile) { CLDOpenPatcher(code, YES); return; }
                NSMutableDictionary *body = [profile mutableCopy];
                body[@"code"] = code;
                NSString *proof = [profile[@"uid"] isKindOfClass:NSString.class] ? CLDVerifyToken(profile[@"uid"]) : nil;
                if (proof) body[@"verify"] = proof;
                CLDAccPost(@"/account/login/confirm", body, ^(NSInteger http, NSDictionary *json) {
                    id okVal = json[@"ok"];
                    if (http == 200 && [okVal respondsToSelector:@selector(boolValue)] && [okVal boolValue]) {
                        [CLDSettings.shared setObject:profile[@"uid"] forKey:@"patcher.accountUID"];
                        CLDLog(@"patcher account: login confirmed");
                        CLDOpenPatcher(code, NO);
                        return;
                    }
                    NSString *why = http == 410 ? CLDL(@"Код входа устарел. Начни вход в Meow Patcher заново.")
                                  : http == 409 ? CLDL(@"Этот код входа уже использован. Начни вход в Meow Patcher заново.")
                                  : http == 400 ? CLDL(@"Профиль не прочитался. Открой свой профиль в TikTok и попробуй снова.")
                                                : CLDL(@"Сервер не ответил. Проверь интернет и попробуй снова.");
                    CLDLog(@"patcher account: login refused (%ld %@)", (long)http, json[@"error"] ?: @"");
                    UIViewController *t2 = CLDAccTop();
                    if (!t2) { CLDOpenPatcher(code, YES); return; }
                    [CLDSheet showActionsFrom:t2 title:CLDL(@"Не получилось войти") subtitle:why actions:@[CLDL(@"Понятно")] symbols:@[@"exclamationmark.triangle"]
                                  destructive:-1 onPick:^(__unused NSInteger k) { CLDOpenPatcher(code, YES); }];
                });
            });
        }];
    });
    return YES;
}

#pragma mark - profile refresh

static void CLDAccRefresh(void) {
    if (!CLDAccEndpointReady()) return;
    NSString *acc = [CLDSettings.shared objectForKey:@"patcher.accountUID"];
    NSString *uid = CLDRegistry.shared.currentUID;
    if (![acc isKindOfClass:NSString.class] || !acc.length || ![acc isEqualToString:uid]) return;
    CLDAccProfile(^(NSDictionary *profile) {
        if (!profile) return;
        NSMutableDictionary *body = [profile mutableCopy];
        NSString *proof = CLDVerifyToken(uid);
        if (proof.length) body[@"verify"] = proof;
        CLDAccPost(@"/account/refresh", body, ^(NSInteger http, NSDictionary *json) {
            if (http == 404 && [json isKindOfClass:NSDictionary.class]) { [CLDSettings.shared setObject:nil forKey:@"patcher.accountUID"]; CLDLog(@"patcher account: no account on the server, refresh off"); }
        });
    });
}

#pragma mark - Telegram

static os_unfair_lock gTGLock = OS_UNFAIR_LOCK_INIT;
static NSDictionary *gTG;
static CFAbsoluteTime gTGAt;
static BOOL gTGLoading;

static void CLDTGLoad(void) {
    if (!CLDAccEndpointReady()) return;
    os_unfair_lock_lock(&gTGLock);
    BOOL skip = gTGLoading || (gTG && CFAbsoluteTimeGetCurrent() - gTGAt < 60);
    if (!skip) gTGLoading = YES;
    os_unfair_lock_unlock(&gTGLock);
    if (skip) return;
    NSURLRequest *r = [NSURLRequest requestWithURL:[NSURL URLWithString:[kAccountBase stringByAppendingString:@"/tg.json"]]
                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [CLDAccFetch sendRequest:r maxBytes:(2 * 1024 * 1024) allowSafeRedirects:NO completion:^(NSData *d, NSInteger code, __unused NSError *e) {
        id json = (d && d.length <= 2 * 1024 * 1024 && code == 200) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        os_unfair_lock_lock(&gTGLock);
        gTGLoading = NO;
        gTGAt = CFAbsoluteTimeGetCurrent();
        if ([json isKindOfClass:NSDictionary.class]) gTG = [json copy];
        else if (!gTG) gTG = @{};
        os_unfair_lock_unlock(&gTGLock);
    }];
}

// The Telegram username an account shows on its profile, nil for none (the list is refreshed every 60 s).
NSString *CLDTelegramFor(NSString *uid) {
    CLDTGLoad();
    os_unfair_lock_lock(&gTGLock);
    id u = uid ? gTG[uid] : nil;
    os_unfair_lock_unlock(&gTGLock);
    if (![u isKindOfClass:NSString.class]) return nil;
    NSString *name = [(NSString *)u stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"@ "]];
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"].invertedSet;
    return name.length >= 4 && name.length <= 40 && [name rangeOfCharacterFromSet:bad].location == NSNotFound ? name : nil;
}

void CLDTelegramOpen(NSString *username) {
    if (![username isKindOfClass:NSString.class]) return;
    NSString *clean = [username stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"@ "]];
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"].invertedSet;
    if (clean.length < 4 || clean.length > 40 || [clean rangeOfCharacterFromSet:bad].location != NSNotFound) return;
    NSURL *u = [NSURL URLWithString:[@"https://t.me/" stringByAppendingString:clean]];
    if (u) [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}

// «Кнопка Telegram в профиле»: shown (NO) or hidden (YES) for everyone, kept on the server.
void CLDTelegramSetHidden(BOOL hidden, void (^done)(BOOL ok, NSString *msg)) {
    NSString *uid = CLDRegistry.shared.currentUID;
    if (!uid.length) { if (done) done(NO, CLDL(@"Сначала войди в TikTok.")); return; }
    NSMutableDictionary *body = [@{ @"uid": uid, @"hidden": @(hidden) } mutableCopy];
    NSString *proof = CLDVerifyToken(uid);
    if (proof.length) body[@"verify"] = proof;
    CLDAccPost(@"/account/tg/visibility", body, ^(NSInteger http, NSDictionary *json) {
        id okVal = json[@"ok"];
        if (http == 200 && [okVal respondsToSelector:@selector(boolValue)] && [okVal boolValue]) {
            [CLDSettings.shared setBool:hidden forKey:@"tg.hidden"];
            os_unfair_lock_lock(&gTGLock);
            gTGAt = 0;   // the list again on the next look
            os_unfair_lock_unlock(&gTGLock);
            if (done) done(YES, nil);
        } else if (done) done(NO, http == 404 ? CLDL(@"Сначала войди в Meow Patcher через этот аккаунт и привяжи Telegram в @m3owmeres.")
                                         : CLDL(@"Сервер не ответил. Проверь интернет и попробуй снова."));
    });
}

BOOL CLDModDisabled(void);
__attribute__((constructor)) static void CLDPatcherAccountInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (CLDModDisabled()) return;
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            static BOOL once;
            CLDTGLoad();
            if (once) return;
            once = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDAccRefresh(); });
        }];
    });
}
