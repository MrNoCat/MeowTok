// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Верификация аккаунта» (2.1.40, owner). An account's id is public: every profile a phone loads carries it, so «I am
// <id>, let me change its badges» proves nothing. The badges server (server/badges-worker/verify.js) gives this phone a
// code nobody else has, together with a secret («holder») that never leaves the phone. The account writes the code in a
// comment under one of the author's videos; the server reads that video's public comments, sees the code written by this
// very account and answers with a token. Only the account itself can comment as itself.
//
// 2.1.45 (owner: «сделай, что сообщение для верификации само отправляется модом от твоего аккаунта и после быстрой
// верификации само удаляется; окно верификации красивее, с процессом в реальном времени; защиту от бана»):
//   • on «Подтвердить» the mod posts the comment itself, through TikTok's own comment service (the same request the app's
//     comment field sends), under one of the author's videos picked at random;
//   • the window shows each step as it happens: the code, the comment, the server finding it, the comment deleted;
//   • against TikTok's spam filters: only on the person's own tap, one wording of several, a random video of the list, at
//     most one comment a minute and five a day, the comment deleted as soon as the server has seen it.
// A code written by hand (the «Вручную» way) is noticed as it is posted and checked the same way.
#import <UIKit/UIKit.h>
#import <Security/Security.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <malloc/malloc.h>
#import <os/lock.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDLoc.h"
#import "CLDTheme.h"
#import "CLDDownloadHUD.h"

NSString *CLDSocialServerBase(void);   // CLDSocial.m
NSString * const CLDVerifyChangedNotification = @"CLDVerifyChanged";

// the author's videos a code may go under (the owner's list, 27.11); the server knows them too and takes any other of his
static NSArray<NSString *> *CLDVerifyVideos(void) {
    id v = [CLDSettings.shared objectForKey:@"verify.videos"];
    if ([v isKindOfClass:NSArray.class] && [(NSArray *)v count]) return v;
    return @[@"7712247526111317270", @"7711112281345543446", @"7710678832746974486", @"7709641738192751894",
             @"7708852990991453462", @"7708323326476782870", @"7707294608442526998", @"7706118036377341206",
             @"7704749705783168278", @"7704718717166325014", @"7704361408892472598", @"7703566683591462166"];
}

#pragma mark - the token (Keychain only: it never goes into a settings export)

static os_unfair_lock gTokensLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary<NSString *, NSString *> *gTokens;
static NSDictionary *CLDVQuery(NSString *uid) {
    return @{ (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService: @"meowtok.verify",
              (__bridge id)kSecAttrAccount: uid };
}
NSString *CLDVerifyToken(NSString *uid) {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid.length) return nil;
    os_unfair_lock_lock(&gTokensLock);
    if (!gTokens) gTokens = [NSMutableDictionary dictionary];
    NSString *t = gTokens[uid];
    os_unfair_lock_unlock(&gTokensLock);
    if (t) return t.length ? t : nil;
    NSMutableDictionary *q = [CLDVQuery(uid) mutableCopy];
    q[(__bridge id)kSecReturnData] = @YES;
    q[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef out = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &out) == errSecSuccess && out) {
        NSData *d = (__bridge_transfer NSData *)out;
        t = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    }
    NSString *valid = t.length == 64 ? t : nil;
    os_unfair_lock_lock(&gTokensLock);
    if (!gTokens) gTokens = [NSMutableDictionary dictionary];
    gTokens[uid] = valid ?: @"";
    os_unfair_lock_unlock(&gTokensLock);
    return valid;
}
static void CLDVerifyStore(NSString *uid, NSString *token) {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid.length) return;
    SecItemDelete((__bridge CFDictionaryRef)CLDVQuery(uid));
    if (token.length) {
        NSMutableDictionary *q = [CLDVQuery(uid) mutableCopy];
        q[(__bridge id)kSecValueData] = [token dataUsingEncoding:NSUTF8StringEncoding];
        q[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
        SecItemAdd((__bridge CFDictionaryRef)q, NULL);
    }
    os_unfair_lock_lock(&gTokensLock);
    if (!gTokens) gTokens = [NSMutableDictionary dictionary];
    gTokens[uid] = token ?: @"";
    os_unfair_lock_unlock(&gTokensLock);
}
void CLDVerifyForget(NSString *uid) {
    CLDVerifyStore(uid, nil);
    [NSNotificationCenter.defaultCenter postNotificationName:CLDVerifyChangedNotification object:nil];
}
BOOL CLDVerifyIsVerified(void) { return CLDVerifyToken([CLDRegistry.shared currentUID]) != nil; }

// Whether the badges server verifies accounts at all (GET /verify.json).
static int gAvail = -1;
BOOL CLDVerifyAvailable(void) { return gAvail == 1; }
static void CLDVerifyTakeConfig(NSDictionary *j) {
    NSString *aw = [CLDRegistry normalizeUID:j[@"aweme"]];
    if (aw.length) [CLDSettings.shared setQuietObject:aw forKey:@"verify.aweme"];
    if ([j[@"author"] isKindOfClass:NSString.class] && [(NSString *)j[@"author"] length] < 64) {
        [CLDSettings.shared setQuietObject:j[@"author"] forKey:@"verify.author"];
    }
    NSArray *vids = j[@"videos"];
    if ([vids isKindOfClass:NSArray.class] && vids.count) {
        NSMutableArray *ok = [NSMutableArray array];
        for (id v in vids) {
            NSString *nv = [CLDRegistry normalizeUID:v];
            if (nv.length && nv.length < 30) [ok addObject:nv];
        }
        if (ok.count) [CLDSettings.shared setQuietObject:ok forKey:@"verify.videos"];
    }
}
void CLDVerifyProbe(void (^done)(BOOL available)) {
    NSString *base = CLDSocialServerBase();
    NSURL *reqURL = base ? [NSURL URLWithString:[base stringByAppendingString:@"/verify.json"]] : nil;
    if (!CLDIsSafeHTTPSURL(reqURL)) { if (done) done(NO); return; }
    NSURLRequest *req = [NSURLRequest requestWithURL:reqURL
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:10];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        id j = (d && d.length <= 256 * 1024) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (code == 200 && [j isKindOfClass:NSDictionary.class] && [CLDRegistry normalizeUID:j[@"aweme"]].length) {
                gAvail = 1;
                CLDVerifyTakeConfig(j);
            } else if (code) gAvail = 0;
            if (done) done(gAvail == 1);
        });
    }] resume];
}

#pragma mark - the code this phone holds

static NSString *CLDVKey(NSString *what, NSString *uid) { return [NSString stringWithFormat:@"verify.%@.%@", what, uid]; }
static NSString *CLDVGet(NSString *what, NSString *uid) {
    if (!uid.length) return nil;
    if ([what isEqualToString:@"holder"]) {
        NSString *acct = CLDVKey(what, uid);
        NSString *kc = CLDSecretGet(acct);
        if (kc.length) {
            if ([CLDSettings.shared objectForKey:acct]) [CLDSettings.shared setQuietObject:nil forKey:acct];
            return kc;
        }
        id legacy = [CLDSettings.shared objectForKey:acct];
        if ([legacy isKindOfClass:NSString.class] && ((NSString *)legacy).length) {
            if (CLDSecretSet(acct, legacy)) [CLDSettings.shared setQuietObject:nil forKey:acct];
            return legacy;
        }
        return nil;
    }
    id v = [CLDSettings.shared objectForKey:CLDVKey(what, uid)];
    return [v isKindOfClass:NSString.class] ? v : nil;
}
static void CLDVSet(NSString *what, NSString *uid, NSString *v) {
    if (!uid.length) return;
    NSString *k = CLDVKey(what, uid);
    if ([what isEqualToString:@"holder"]) {
        if (v.length) {
            if (CLDSecretSet(k, v)) [CLDSettings.shared setQuietObject:nil forKey:k];
            else [CLDSettings.shared setQuietObject:v forKey:k];
        } else {
            CLDSecretDelete(k);
            [CLDSettings.shared setQuietObject:nil forKey:k];
        }
        return;
    }
    [CLDSettings.shared setObject:v forKey:k];
}
static NSString *CLDVLiveCode(NSString *uid) {
    NSString *c = CLDVGet(@"code", uid);
    return c.length && [CLDVGet(@"until", uid) doubleValue] > NSDate.date.timeIntervalSince1970 + 60 ? c : nil;
}

static void CLDVPost(NSString *path, NSDictionary *body, void (^done)(NSInteger status, NSDictionary *j)) {
    NSString *base = CLDSocialServerBase();
    if (!base) { done(0, nil); return; }
    NSURL *reqURL = [NSURL URLWithString:[base stringByAppendingString:path]];
    if (!CLDIsSafeHTTPSURL(reqURL)) { done(0, nil); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:reqURL];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 60;   // a check reads TikTok first
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body ?: @{} options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        id j = (d && d.length <= 256 * 1024) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        CLDLog(@"verify: POST %@ → %ld %@", path, (long)code, [j isKindOfClass:NSDictionary.class] ? (j[@"error"] ?: @"") : @"");
        dispatch_async(dispatch_get_main_queue(), ^{ done(code, [j isKindOfClass:NSDictionary.class] ? j : nil); });
    }] resume];
}

static void CLDVerifyAsk(BOOL fresh, void (^done)(NSString *code, NSString *err)) {
    NSString *uid = [CLDRegistry.shared currentUID];
    if (!uid.length) { done(nil, CLDL(@"Сначала войди в аккаунт TikTok.")); return; }
    NSString *live = fresh ? nil : CLDVLiveCode(uid);
    if (live && CLDVGet(@"holder", uid).length) { done(live, nil); return; }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    NSString *holder = CLDVGet(@"holder", uid);
    if (holder.length) body[@"holder"] = holder;
    if (fresh) body[@"fresh"] = @YES;
    CLDVPost([@"/verify/" stringByAppendingString:uid], body, ^(NSInteger status, NSDictionary *j) {
        NSString *code = j[@"code"];
        if (status != 200 || ![code isKindOfClass:NSString.class] || ![j[@"holder"] isKindOfClass:NSString.class]) {
            done(nil, CLDL(@"Не получилось получить код, проверь интернет и попробуй ещё раз."));
            return;
        }
        CLDVSet(@"holder", uid, j[@"holder"]);
        CLDVSet(@"code", uid, code);
        id untilVal = j[@"until"];
        double untilSec = [untilVal respondsToSelector:@selector(doubleValue)] ? [untilVal doubleValue] : 0;
        CLDVSet(@"until", uid, [NSString stringWithFormat:@"%.0f", untilSec]);
        CLDVerifyTakeConfig(j);
        done(code, nil);
    });
}

#pragma mark - the comment

static NSString *gCodeCid, *gCodeAweme;   // the comment with the code, once it is known

// A pointer TikTok handed a block: reject tagged/negative/unaligned/raw-malloc pointers BEFORE ARC retains.
// Neither NSError nor AWECommentModel is ever a tagged pointer.
static id CLDObjectOrNil(void *p) {
    if (!p || (intptr_t)p <= 0 || (uintptr_t)p < 0x100000 || ((uintptr_t)p & 7) != 0) return nil;
    if (malloc_zone_from_ptr(p) == NULL || malloc_size(p) < sizeof(Class)) return nil;
    __unsafe_unretained id uo = (__bridge id)p;
    return [uo isKindOfClass:NSObject.class] ? uo : nil;
}
static NSString *CLDCommentIDIn(id o) {
    Class cm = objc_getClass("AWECommentModel");
    if (cm && [o isKindOfClass:cm]) { id c = CLDSafeKV(o, @"commentID"); return [c isKindOfClass:NSString.class] ? c : nil; }
    for (NSString *k in @[@"comment", @"commentModel", @"data"]) {
        id in = CLDSafeKV(o, k);
        if (cm && [in isKindOfClass:cm]) { id c = CLDSafeKV(in, @"commentID"); return [c isKindOfClass:NSString.class] ? c : nil; }
    }
    return nil;
}

// against TikTok's spam filters: a few wordings, at most one a minute and five a day, only on the person's own tap
static NSString *CLDVerifyWording(NSString *code) {
    NSArray *forms = @[@"Подтверждаю аккаунт в MeowTok: %@", @"MeowTok, это я: %@", @"Мой код для MeowTok: %@",
                       @"Верификация MeowTok %@", @"Код MeowTok %@", @"%@ для MeowTok"];
    return [NSString stringWithFormat:forms[arc4random_uniform((uint32_t)forms.count)], code];
}
static NSString *CLDVerifyPostAllowed(void) {
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSArray *was = [CLDSettings.shared objectForKey:@"verify.posts"];
    NSMutableArray *recent = [NSMutableArray array];
    for (id t in [was isKindOfClass:NSArray.class] ? was : @[]) if ([t respondsToSelector:@selector(doubleValue)] && now - [t doubleValue] < 86400) [recent addObject:t];
    if (recent.count >= 5) return CLDL(@"Сегодня мод уже отправил пять комментариев с кодом. Чтобы TikTok не принял это за спам, попробуй завтра или напиши код вручную.");
    if (recent.count && now - [recent.lastObject doubleValue] < 60) return CLDL(@"Комментарий с кодом уже отправлялся меньше минуты назад. Подожди немного.");
    return nil;
}
static void CLDVerifyNotePost(void) {
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSArray *was = [CLDSettings.shared objectForKey:@"verify.posts"];
    NSMutableArray *recent = [NSMutableArray array];
    for (id t in [was isKindOfClass:NSArray.class] ? was : @[]) if ([t respondsToSelector:@selector(doubleValue)] && now - [t doubleValue] < 86400) [recent addObject:t];
    [recent addObject:@(now)];
    [CLDSettings.shared setQuietObject:recent forKey:@"verify.posts"];
}

// Posts `text` under `aweme` from the logged-in account with TikTok's own comment service. done: the comment's id when
// TikTok's answer carries it (nil otherwise, the server finds it anyway), or an error for the person.
static void CLDVerifyPostComment(NSString *aweme, NSString *text, void (^done)(BOOL sent, NSString *cid, NSString *err)) {
    Class M = objc_getClass("AWESendCommentRequestModel"), S = objc_getClass("TTKCommentNetworkService");
    SEL post = NSSelectorFromString(@"commentItemWithModel:completion:");
    Method m = S ? class_getClassMethod(S, post) : NULL;
    if (!M || !m || method_getNumberOfArguments(m) != 4 || ![M instancesRespondToSelector:@selector(setContent:)]
        || ![M instancesRespondToSelector:NSSelectorFromString(@"setAwemeID:")]) {
        done(NO, nil, CLDL(@"В этой версии TikTok мод не умеет отправлять комментарии сам. Напиши код вручную."));
        return;
    }
    id req = [M new];
    @try {
        ((void (*)(id, SEL, id))objc_msgSend)(req, NSSelectorFromString(@"setAwemeID:"), aweme);
        ((void (*)(id, SEL, id))objc_msgSend)(req, @selector(setContent:), text);
    } @catch (__unused NSException *e) { done(NO, nil, CLDL(@"TikTok не принял комментарий.")); return; }
    __block BOOL answered = NO;
    void (^back)(void *, void *) = ^(void *a, void *b) {
        id oa = CLDObjectOrNil(a), ob = CLDObjectOrNil(b);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (answered) return;
            answered = YES;
            NSError *err = [oa isKindOfClass:NSError.class] ? oa : [ob isKindOfClass:NSError.class] ? ob : nil;
            NSString *cid = CLDCommentIDIn(oa) ?: CLDCommentIDIn(ob);
            CLDLog(@"verify: comment posted under %@ (%@%@)", aweme, cid ? @"id " : @"no id", err ? [@", error " stringByAppendingString:err.localizedDescription ?: @""] : cid ?: @"");
            if (err && !cid) { done(NO, nil, CLDL(@"TikTok не дал отправить комментарий. Попробуй позже или напиши код вручную.")); return; }
            done(YES, cid, nil);
        });
    };
    CLDVerifyNotePost();
    @try { ((void (*)(id, SEL, id, id))objc_msgSend)(S, post, req, back); }
    @catch (__unused NSException *e) { answered = YES; done(NO, nil, CLDL(@"TikTok не принял комментарий.")); return; }
    // no answer at all in 15 s: the server is asked anyway
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (answered) return;
        answered = YES;
        done(YES, nil, nil);
    });
}

static void CLDVerifyDeleteComment(NSString *cid, NSString *aweme) {
    if (!cid.length || !aweme.length) return;
    Class svc = objc_getClass("TTKCommentNetworkService");
    SEL del = NSSelectorFromString(@"deleteCommentsWithCids:itemID:completion:");
    Method m = svc ? class_getClassMethod(svc, del) : NULL;
    if (!m || method_getNumberOfArguments(m) != 5) { CLDLog(@"verify: no way to delete the comment here"); return; }
    void (^after)(void) = ^{ CLDLog(@"verify: the comment with the code was deleted"); };
    // 2.1.45: only the request; the list on screen is TikTok's own business (taking the comment out of it while TikTok was
    // still putting it in was the crash after a code written by hand)
    @try { ((void (*)(id, SEL, id, id, id))objc_msgSend)(svc, del, @[cid], aweme, after); } @catch (__unused NSException *e) {}
}

// Ask the server to look. done: 1 verified, 0 not there (yet), -1 failed (message for the person).
static BOOL gChecking;
static void CLDVerifyCheck(void (^done)(NSInteger result, NSString *msg)) {
    NSString *uid = [CLDRegistry.shared currentUID], *holder = CLDVGet(@"holder", uid);
    if (!uid.length || !holder.length) { done(-1, CLDL(@"Сначала возьми код.")); return; }
    if (gChecking) { done(0, nil); return; }
    gChecking = YES;
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObject:holder forKey:@"holder"];
    if (gCodeAweme.length) body[@"aweme"] = gCodeAweme;
    CLDVPost([NSString stringWithFormat:@"/verify/%@/check", uid], body, ^(NSInteger status, NSDictionary *j) {
        gChecking = NO;
        NSString *token = j[@"token"];
        if (status == 200 && [token isKindOfClass:NSString.class] && token.length == 64) {
            CLDVerifyStore(uid, token);
            CLDVSet(@"code", uid, nil);
            CLDVSet(@"until", uid, nil);
            NSString *cid = [j[@"cid"] isKindOfClass:NSString.class] ? j[@"cid"] : gCodeCid;
            NSString *aweme = [j[@"aweme"] isKindOfClass:NSString.class] ? j[@"aweme"] : gCodeAweme;
            CLDVerifyDeleteComment(cid, aweme);
            gCodeCid = gCodeAweme = nil;
            CLDLog(@"verify: account verified");
            [NSNotificationCenter.defaultCenter postNotificationName:CLDVerifyChangedNotification object:nil];
            done(1, nil);
            return;
        }
        NSString *err = j[@"error"];
        if (status == 404) { done(0, nil); return; }
        if (status == 410) { CLDVSet(@"code", uid, nil); done(-1, CLDL(@"Код устарел, возьми новый.")); return; }
        if (status == 429 && [err isEqual:@"too often"]) { done(0, nil); return; }
        if (status == 429) { done(-1, CLDL(@"Слишком много проверок этого кода, возьми новый.")); return; }
        if (status == 503) { done(0, nil); return; }   // the server reads TikTok for everyone: a moment later
        done(-1, CLDL(@"TikTok не ответил серверу, попробуй ещё раз."));
    });
}

#pragma mark - the window: each step as it happens

typedef NS_ENUM(NSInteger, CLDStepState) { CLDStepWaiting, CLDStepRunning, CLDStepDone, CLDStepFailed };

@interface CLDVerifyStep : UIView
@property (nonatomic, strong) UILabel *title, *detail;
@property (nonatomic, strong) UIImageView *mark;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic) CLDStepState state;
@end
@implementation CLDVerifyStep
- (instancetype)initWithTitle:(NSString *)title {
    if ((self = [super initWithFrame:CGRectZero])) {
        CLDTheme *t = CLDTheme.shared;
        _mark = [UIImageView new];
        _mark.contentMode = UIViewContentModeScaleAspectFit;
        _spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spin.color = t.accentBright;
        _spin.hidesWhenStopped = YES;
        _title = [UILabel new];
        _title.text = title;
        _title.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
        _title.textColor = t.textPrimary;
        _detail = [UILabel new];
        _detail.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
        _detail.textColor = t.textMuted;
        _detail.numberOfLines = 2;
        for (UIView *v in @[_mark, _spin, _title, _detail]) [self addSubview:v];
        self.state = CLDStepWaiting;
    }
    return self;
}
- (void)setState:(CLDStepState)state {
    _state = state;
    CLDTheme *t = CLDTheme.shared;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold];
    NSString *sym = state == CLDStepDone ? @"checkmark.circle.fill" : state == CLDStepFailed ? @"xmark.circle.fill" : @"circle";
    _mark.image = [UIImage systemImageNamed:sym withConfiguration:cfg];
    _mark.tintColor = state == CLDStepDone ? t.accentBright : state == CLDStepFailed ? UIColor.systemRedColor : [t.textMuted colorWithAlphaComponent:0.5];
    _mark.hidden = state == CLDStepRunning;
    if (state == CLDStepRunning) [_spin startAnimating]; else [_spin stopAnimating];
    _title.alpha = state == CLDStepWaiting ? 0.5 : 1;
    if (state == CLDStepDone) {   // a small swell, as a step lands
        _mark.transform = CGAffineTransformMakeScale(0.6, 0.6);
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:0
                         animations:^{ self->_mark.transform = CGAffineTransformIdentity; } completion:nil];
    }
}
- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat w = size.width - 40;
    CGFloat dh = _detail.text.length ? [_detail sizeThatFits:CGSizeMake(w, 60)].height : 0;
    return CGSizeMake(size.width, MAX(44, 22 + dh + 12));
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    _mark.frame = CGRectMake(0, 6, 24, 24);
    _spin.center = _mark.center;
    _title.frame = CGRectMake(36, 4, W - 36, 22);
    CGFloat dh = _detail.text.length ? [_detail sizeThatFits:CGSizeMake(W - 36, 60)].height : 0;
    _detail.frame = CGRectMake(36, 26, W - 36, dh);
}
@end

@interface CLDVerifyWindow : UIView
@property (nonatomic, copy) void (^done)(BOOL verified);
+ (instancetype)shown;
- (void)present;
@end
@implementation CLDVerifyWindow {
    UIView *_dim, *_card, *_grip, *_bar;
    UILabel *_titleL, *_subL, *_codeL;
    CLDVerifyStep *_sCode, *_sPost, *_sSeen, *_sGone;
    UIButton *_primary, *_manual, *_close;
    BOOL _running, _verified, _dismissed;
    int _tries;
    CGFloat _progress;
}
static __weak CLDVerifyWindow *gShown;
+ (instancetype)shown { return gShown; }
static UIButton *CLDVButton(NSString *title, BOOL filled) {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    b.layer.cornerRadius = 20;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    if (filled) {
        b.backgroundColor = t.accentBright;
        [b setTitleColor:t.controlOnFg ?: UIColor.whiteColor forState:UIControlStateNormal];
    } else [b setTitleColor:t.accentBright forState:UIControlStateNormal];
    return b;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        BOOL dark = UITraitCollection.currentTraitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
        _dim = [UIView new];
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
        [self addSubview:_dim];
        _card = [UIView new];
        _card.backgroundColor = dark ? [UIColor colorWithRed:0.17 green:0.16 blue:0.19 alpha:1] : [UIColor colorWithRed:0.97 green:0.96 blue:0.98 alpha:1];
        _card.layer.cornerRadius = 28;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        _card.clipsToBounds = YES;
        [self addSubview:_card];
        _grip = [UIView new];
        _grip.backgroundColor = [t.textMuted colorWithAlphaComponent:0.4];
        _grip.layer.cornerRadius = 2;
        _bar = [UIView new];   // the progress along the top of the card
        _bar.backgroundColor = t.accentBright;
        _titleL = [UILabel new];
        _titleL.font = [t displayFontOfSize:24 weight:UIFontWeightRegular];
        _titleL.textColor = t.textPrimary;
        _titleL.text = CLDL(@"Подтверждение аккаунта");
        _subL = [UILabel new];
        _subL.font = [t bodyFontOfSize:14 weight:UIFontWeightRegular];
        _subL.textColor = t.textMuted;
        _subL.numberOfLines = 0;
        _subL.text = CLDL(@"ID аккаунта видят все, а написать комментарий от твоего имени можешь только ты. Мод оставит под видео автора MeowTok короткий комментарий с кодом, сервер его увидит, и мод сразу его удалит.");
        _codeL = [UILabel new];
        _codeL.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightSemibold];
        _codeL.textColor = t.accentBright;
        _codeL.textAlignment = NSTextAlignmentCenter;
        _codeL.backgroundColor = [t.accentBright colorWithAlphaComponent:0.12];
        _codeL.layer.cornerRadius = 12;
        _codeL.clipsToBounds = YES;
        _codeL.hidden = YES;
        _sCode = [[CLDVerifyStep alloc] initWithTitle:CLDL(@"Код от сервера")];
        _sPost = [[CLDVerifyStep alloc] initWithTitle:CLDL(@"Комментарий от твоего аккаунта")];
        _sSeen = [[CLDVerifyStep alloc] initWithTitle:CLDL(@"Сервер видит комментарий")];
        _sGone = [[CLDVerifyStep alloc] initWithTitle:CLDL(@"Комментарий удалён")];
        _primary = CLDVButton(CLDL(@"Подтвердить"), YES);
        [_primary addTarget:self action:@selector(primaryTap) forControlEvents:UIControlEventTouchUpInside];
        _manual = CLDVButton(CLDL(@"Вручную"), NO);
        [_manual addTarget:self action:@selector(manualTap) forControlEvents:UIControlEventTouchUpInside];
        _close = CLDVButton(CLDL(@"Закрыть"), NO);
        [_close addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        for (UIView *v in @[_grip, _bar, _titleL, _subL, _codeL, _sCode, _sPost, _sSeen, _sGone, _primary, _manual, _close]) [_card addSubview:v];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _dim.frame = b;
    CGFloat side = 8, W = b.size.width - side * 2, in = 20, w = W - in * 2;
    CGFloat y = 12;
    _grip.frame = CGRectMake((W - 32) / 2, y, 32, 4); y += 22;
    _titleL.frame = CGRectMake(in, y, w, 30); y += 36;
    CGFloat sh = [_subL sizeThatFits:CGSizeMake(w, 200)].height;
    _subL.frame = CGRectMake(in, y, w, sh); y += sh + 14;
    if (!_codeL.hidden) { _codeL.frame = CGRectMake(in, y, w, 36); y += 48; }
    for (CLDVerifyStep *s in @[_sCode, _sPost, _sSeen, _sGone]) {
        CGFloat h = [s sizeThatFits:CGSizeMake(w, 100)].height;
        s.frame = CGRectMake(in, y, w, h); y += h + 6;
    }
    y += 10;
    _primary.frame = CGRectMake(in, y, w, 48); y += 56;
    CGFloat half = (w - 8) / 2;
    _manual.frame = CGRectMake(in, y, half, 44);
    _close.frame = CGRectMake(in + half + 8, y, half, 44); y += 44;
    CGFloat bottom = MAX(self.safeAreaInsets.bottom, 8);
    CGFloat H = y + 16;
    _card.bounds = CGRectMake(0, 0, W, H);
    _card.center = CGPointMake(side + W / 2.0, b.size.height - H / 2.0 - bottom);
    [self setProgress:-1];
}
- (void)setProgress:(CGFloat)p {
    if (p >= 0) _progress = p;
    CGFloat W = _card.bounds.size.width;
    CGFloat prog = _progress;
    [UIView animateWithDuration:p >= 0 ? 0.4 : 0 animations:^{ self->_bar.frame = CGRectMake(0, 0, W * prog, 3); }];
}
- (void)present {
    UIWindow *win = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) return;
    gShown = self;
    self.frame = win.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [win addSubview:self];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    _dim.alpha = 0;
    _card.transform = CGAffineTransformMakeTranslation(0, _card.bounds.size.height + 40);
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.4 options:0
                     animations:^{ self->_dim.alpha = 1; self->_card.transform = CGAffineTransformIdentity; } completion:nil];
    if (CLDVerifyIsVerified()) [self showVerified];
}
- (void)dismiss {
    _dismissed = YES;
    if (gShown == self) gShown = nil;
    [UIView animateWithDuration:0.3 animations:^{
        self->_dim.alpha = 0;
        self->_card.transform = CGAffineTransformMakeTranslation(0, self->_card.bounds.size.height + 40);
    } completion:^(__unused BOOL f) { [self removeFromSuperview]; }];
    if (self.done) { void (^d)(BOOL) = self.done; self.done = nil; d(_verified); }
}
- (void)relayout { [UIView animateWithDuration:0.25 animations:^{ [self setNeedsLayout]; [self layoutIfNeeded]; }]; }
- (void)showVerified {
    _verified = YES;
    _running = NO;
    for (CLDVerifyStep *s in @[_sCode, _sPost, _sSeen, _sGone]) if (s.state != CLDStepDone) s.state = CLDStepDone;
    _titleL.text = CLDL(@"Аккаунт подтверждён");
    _subL.text = CLDL(@"Теперь можно менять цвет ника, бейджи и градиенты.");
    [_primary setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    _manual.hidden = YES;
    [self setProgress:1];
    [self relayout];
}
- (void)fail:(CLDVerifyStep *)step message:(NSString *)msg {
    _running = NO;
    step.state = CLDStepFailed;
    if (msg) step.detail.text = msg;
    [_primary setTitle:CLDL(@"Повторить") forState:UIControlStateNormal];
    _primary.enabled = YES; _primary.alpha = 1;
    _manual.enabled = YES; _manual.alpha = 1;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    [self relayout];
}
- (void)primaryTap {
    if (_verified) { [self dismiss]; return; }
    if (_running) return;
    [self run];
}
- (void)run {
    _running = YES;
    _tries = 0;
    _primary.enabled = NO; _primary.alpha = 0.5;
    _manual.enabled = NO; _manual.alpha = 0.5;
    for (CLDVerifyStep *s in @[_sCode, _sPost, _sSeen, _sGone]) { s.state = CLDStepWaiting; s.detail.text = nil; }
    _sCode.state = CLDStepRunning;
    [self setProgress:0.1];
    [self relayout];
    __weak typeof(self) ws = self;
    CLDVerifyAsk(NO, ^(NSString *code, NSString *err) {
        CLDVerifyWindow *s = ws;
        if (!s || s->_dismissed) return;
        if (!code) { [s fail:s->_sCode message:err]; return; }
        s->_sCode.state = CLDStepDone;
        s->_sCode.detail.text = code;
        s->_codeL.text = code;
        s->_codeL.hidden = NO;
        [s setProgress:0.3];
        [s post:code];
    });
}
- (void)post:(NSString *)code {
    NSString *why = CLDVerifyPostAllowed();
    if (why) { [self fail:_sPost message:why]; return; }
    NSArray *vids = CLDVerifyVideos();
    NSString *aweme = vids[arc4random_uniform((uint32_t)vids.count)];
    _sPost.state = CLDStepRunning;
    _sPost.detail.text = CLDL(@"под одним из видео автора MeowTok");
    [self relayout];
    __weak typeof(self) ws = self;
    CLDVerifyPostComment(aweme, CLDVerifyWording(code), ^(BOOL sent, NSString *cid, NSString *err) {
        CLDVerifyWindow *s = ws;
        if (!sent) { if (s && !s->_dismissed) [s fail:s->_sPost message:err]; return; }
        if (!s || s->_dismissed) {
            if (cid.length && aweme.length) CLDVerifyDeleteComment(cid, aweme);
            return;
        }
        gCodeAweme = aweme;
        gCodeCid = cid;
        s->_sPost.state = CLDStepDone;
        [s setProgress:0.55];
        s->_sSeen.state = CLDStepRunning;
        s->_sSeen.detail.text = CLDL(@"ждём, пока комментарий появится у TikTok");
        [s relayout];
        [s checkSoon:2.0];
    });
}
- (void)checkSoon:(double)after {
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDVerifyWindow *s = ws;
        if (!s || s->_verified || s->_dismissed) return;
        s->_tries++;
        s->_sSeen.detail.text = [NSString stringWithFormat:CLDL(@"проверка %d из 10"), s->_tries];
        [s relayout];
        CLDVerifyCheck(^(NSInteger result, NSString *msg) {
            CLDVerifyWindow *t = ws;
            if (!t || t->_dismissed) return;
            if (result == 1) {
                t->_sSeen.state = CLDStepDone;
                t->_sSeen.detail.text = nil;
                [t setProgress:0.85];
                t->_sGone.state = CLDStepRunning;
                [t relayout];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    CLDVerifyWindow *u = ws;
                    if (!u || u->_dismissed) return;
                    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                    [u showVerified];
                });
                return;
            }
            if (result == 0 && t->_tries < 10) { [t checkSoon:2.5]; return; }
            [t fail:t->_sSeen message:msg ?: CLDL(@"Сервер пока не видит комментарий. Если TikTok скрыл его, напиши код вручную.")];
        });
    });
}
- (void)manualTap {
    if (_running) return;
    __weak typeof(self) ws = self;
    CLDVerifyAsk(NO, ^(NSString *code, NSString *err) {
        CLDVerifyWindow *s = ws;
        if (!code) { if (s) [s fail:s->_sCode message:err]; return; }
        UIPasteboard.generalPasteboard.string = code;
        NSString *aweme = [CLDRegistry normalizeUID:[CLDSettings.shared objectForKey:@"verify.aweme"]];
        if (!aweme.length) aweme = [CLDRegistry normalizeUID:CLDVerifyVideos().firstObject];
        if (!aweme.length) { if (s) [s fail:s->_sCode message:CLDL(@"Не удалось определить видео для проверки.")]; return; }
        gCodeAweme = aweme;
        NSURL *url = [NSURL URLWithString:[@"snssdk1233://aweme/detail/" stringByAppendingString:aweme]];
        [s dismiss];
        UIViewController *root = nil;
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) root = w.rootViewController;
        }
        void (^open)(void) = ^{ [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil]; };
        if (root.presentedViewController) [root dismissViewControllerAnimated:YES completion:open]; else open();
        [[CLDDownloadHUD showInKeyWindow] finishWithTitle:CLDL(@"Код скопирован") subtitle:CLDL(@"вставь его в комментарий, мод сам всё проверит")];
    });
}
@end

void CLDVerifyPresent(__unused UIViewController *from, void (^done)(BOOL verified)) {
    if (CLDVerifyIsVerified()) { if (done) done(YES); return; }
    if ([CLDVerifyWindow shown]) return;
    CLDVerifyWindow *w = [CLDVerifyWindow new];
    w.done = done;
    [w present];
}

#pragma mark - a code written by hand

// Posted: looked for a few times while the comment reaches TikTok's public list.
static void CLDVerifyAutoCheck(int attempt) {
    static const double waits[] = { 2, 4, 6, 10, 15 };
    if (attempt >= (int)(sizeof waits / sizeof waits[0]) || CLDVerifyIsVerified()) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(waits[attempt] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (CLDVerifyIsVerified()) return;
        CLDVerifyCheck(^(NSInteger result, NSString *msg) {
            if (result == 1) {
                [[CLDDownloadHUD showInKeyWindow] finishWithTitle:CLDL(@"Аккаунт подтверждён") subtitle:CLDL(@"комментарий с кодом удалён")];
                return;
            }
            if (result == 0 || !msg) { CLDVerifyAutoCheck(attempt + 1); return; }
            [[CLDDownloadHUD showInKeyWindow] failWithTitle:msg];
        });
    });
}

%group HandWritten
%hook TTKCommentDataSyncService
- (void)notifyInsertComment:(id)comment toReplaceFakeComment:(id)fake error:(id)error trigger:(NSInteger)trigger {
    %orig;
    @try {
        if (error || !comment) return;
        NSString *uid = [CLDRegistry.shared currentUID], *code = CLDVLiveCode(uid);
        if (!code || CLDVerifyToken(uid) || [CLDVerifyWindow shown]) return;   // the window posts and checks by itself
        id text = CLDSafeKV(comment, @"content");
        if (![text isKindOfClass:NSString.class] || [(NSString *)text rangeOfString:code options:NSCaseInsensitiveSearch].location == NSNotFound) return;
        id cid = CLDSafeKV(comment, @"commentID"), aweme = CLDSafeKV(comment, @"awemeID") ?: CLDSafeKV(self, @"awemeId");
        gCodeCid = [cid isKindOfClass:NSString.class] ? [cid copy] : nil;
        gCodeAweme = [aweme isKindOfClass:NSString.class] ? [aweme copy] : nil;
        CLDLog(@"verify: the code was posted by hand (comment %@ under %@), checking", gCodeCid ?: @"?", gCodeAweme ?: @"?");
        CLDVerifyAutoCheck(0);
    } @catch (__unused NSException *e) {}
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    // only where the hooked method takes what it is written for (its last argument a whole number or an object)
    Class sync = objc_getClass("TTKCommentDataSyncService");
    Method m = sync ? class_getInstanceMethod(sync, NSSelectorFromString(@"notifyInsertComment:toReplaceFakeComment:error:trigger:")) : NULL;
    char *last = m && method_getNumberOfArguments(m) == 6 ? method_copyArgumentType(m, 5) : NULL;
    BOOL fits = last && strchr("qQiIlLsScCB@", last[0]) != NULL;
    if (last) free(last);
    if (fits) %init(HandWritten);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDVerifyProbe(nil); });
}
