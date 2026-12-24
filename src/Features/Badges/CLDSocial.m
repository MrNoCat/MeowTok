// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDSocial — what users set for themselves and what admins recommend (0.45, owner's list 0.42),
// next to badges.json on the badges server (server/badges-worker):
//   me.json   {uid: {color, grad, order, custom:{cid:{title, desc, img}}}}   — written by each user
//   rec.json  {uid: {by, byName, reason, at}}                                — written by admins
// A user's own writes are signed with a per-uid secret made on this device (the server keeps
// its hash: the first device to write a uid owns it). Admin writes use the panel's token.
#import <UIKit/UIKit.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDBadgeView.h"
#import "CLDLoc.h"
#import <Security/Security.h>
#import <os/lock.h>

static os_unfair_lock gSocialLock = OS_UNFAIR_LOCK_INIT;
static NSDictionary *gMe, *gRec;

static NSString *CLDSocialBase(void) {
    // The badges server URL straight from settings (as CLDRegistry -serverURL) — never through
    // +[CLDRegistry shared], which may be mid-initialisation when this runs.
    id o = [CLDSettings.shared objectForKey:@"meow.badges.serverURL"] ?: [CLDSettings.shared objectForKey:@"badges.serverURL"];
    NSString *feed = [o isKindOfClass:NSString.class] && [(NSString *)o length] && ![(NSString *)o containsString:@".workers.dev"]
                   ? o : CLDBadgesFeedURL;   // 0.91: old Cloudflare overrides follow the move
    if (![feed hasPrefix:@"https://"]) return nil;
    NSRange r = [feed rangeOfString:@"/" options:NSBackwardsSearch];
    return r.location != NSNotFound && r.location > 8 ? [feed substringToIndex:r.location] : nil;
}

NSString *CLDSocialServerBase(void) { return CLDSocialBase(); }   // 2.1.40: for CLDVerify.x

// 2.1.40 «Верификация аккаунта» (CLDVerify.x): every change of the user's own entry carries the token that proved the
// account; without one the mod asks to verify first (the menu shows the verification on this answer).
NSString *CLDVerifyToken(NSString *uid);
void CLDVerifyForget(NSString *uid);
BOOL CLDVerifyAvailable(void);
static BOOL gNeedsVerify;
BOOL CLDSocialNeedsVerify(void) { return gNeedsVerify; }

static void CLDFetch(NSString *path, void (^done)(NSDictionary *)) {
    NSString *base = CLDSocialBase();
    if (!base) return;
    static NSMutableDictionary<NSString *, NSString *> *etags;
    static NSMutableDictionary<NSString *, NSData *> *seen;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        etags = [NSMutableDictionary dictionary];
        seen = [NSMutableDictionary dictionary];
    });
    NSString *url = [base stringByAppendingString:path];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                                       cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                   timeoutInterval:15];
    @synchronized (etags) {
        NSString *et = etags[path];
        if (et.length) [req setValue:et forHTTPHeaderField:@"If-None-Match"];
    }
    NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSHTTPURLResponse *http = [r isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)r : nil;
        if (http.statusCode == 304) return;   // unchanged: 0 bytes transferred
        if (http.statusCode != 200 || !d.length) return;
        NSString *newETag = http.allHeaderFields[@"ETag"] ?: http.allHeaderFields[@"etag"];
        if ([newETag isKindOfClass:NSString.class] && newETag.length) {
            @synchronized (etags) { etags[path] = newETag; }
        }
        if (![path isEqualToString:@"/rec.json"]) {
            @synchronized (seen) {
                if ([seen[path] isEqualToData:d]) return;
                seen[path] = d;
            }
        }
        id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if (![j isKindOfClass:NSDictionary.class]) return;
        dispatch_async(dispatch_get_main_queue(), ^{ done(j); });
    }];
    task.priority = NSURLSessionTaskPriorityLow;
    [task resume];
}

// 2.1.1 (owner: «админ-панель: при снятии рекомендации она не снимается, а надпись «рекомендован» не меняется»):
// the panel re-read the list right after the DELETE, but the answer could still be the old one (a CDN copy, or the
// read racing the write) — it put the recommendation back, and the row kept «Убрать рекомендацию». Now an admin's own
// change shows at once and wins over any older copy of the list for 3 minutes; the list is read past any cache.
static NSMutableDictionary<NSString *, NSArray *> *gRecOverrides;   // uid → @[entry or NSNull, expiry]
static NSDictionary *CLDRecWithOverrides(NSDictionary *j) {
    if (!gRecOverrides.count) return j;
    NSMutableDictionary *m = [j mutableCopy] ?: [NSMutableDictionary dictionary];
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    for (NSString *uid in gRecOverrides.allKeys) {
        NSArray *o = gRecOverrides[uid];
        if ([o[1] doubleValue] < now) { [gRecOverrides removeObjectForKey:uid]; continue; }
        if (o[0] == NSNull.null) [m removeObjectForKey:uid]; else m[uid] = o[0];
    }
    return m;
}
static void CLDRecOverride(NSString *uid, NSDictionary *entry) {
    if (!uid.length) return;
    if (!gRecOverrides) gRecOverrides = [NSMutableDictionary dictionary];
    gRecOverrides[uid] = @[entry ?: (id)NSNull.null, @(NSDate.date.timeIntervalSince1970 + 180)];
    os_unfair_lock_lock(&gSocialLock);
    NSDictionary *cur = gRec;
    os_unfair_lock_unlock(&gSocialLock);
    NSDictionary *upd = [CLDRecWithOverrides(cur) copy];
    os_unfair_lock_lock(&gSocialLock);
    gRec = upd;
    os_unfair_lock_unlock(&gSocialLock);
    [CLDSettings.shared setObject:upd forKey:@"social.recCache"];
    [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil];
}

static NSDictionary *gLastMeServerDoc;
static NSMutableDictionary<NSString *, NSArray *> *gMeLocalOverrides; // uid -> @[NSDictionary entry, NSNumber expiryTS]

static NSDictionary *CLDMeWithOverrides(NSDictionary *serverDoc) {
    if (!gMeLocalOverrides.count) return serverDoc;
    double now = NSDate.date.timeIntervalSince1970;
    NSMutableDictionary *m = [serverDoc mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableArray *expired = [NSMutableArray array];
    [gMeLocalOverrides enumerateKeysAndObjectsUsingBlock:^(NSString *uid, NSArray *pair, __unused BOOL *stop) {
        if ([pair[1] doubleValue] < now) { [expired addObject:uid]; return; }
        if ([pair[0] isKindOfClass:NSDictionary.class]) m[uid] = pair[0];
    }];
    [gMeLocalOverrides removeObjectsForKeys:expired];
    return [m copy];
}

void CLDSocialRefresh(void) {
    // 2.1.47 (owner: «мод нагревает телефон»): the lists come every 30-90 s and are mostly the same; only a list that
    // changed is stored (quietly: no app-wide «settings changed») and makes the screens look at their names again.
    CLDFetch(@"/me.json", ^(NSDictionary *j) {
        if (gLastMeServerDoc && [gLastMeServerDoc isEqualToDictionary:j] && !gMeLocalOverrides.count) return;
        gLastMeServerDoc = [j copy];
        NSDictionary *copy = CLDMeWithOverrides(j);
        os_unfair_lock_lock(&gSocialLock);
        gMe = copy;
        os_unfair_lock_unlock(&gSocialLock);
        [CLDSettings.shared setQuietObject:copy forKey:@"social.meCache"];
        [CLDRegistry.shared indexHandlesFrom:copy];   // 0.98: handles of colour-only users (reposts show @handles)
        [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil];
    });
    CLDFetch(@"/rec.json", ^(NSDictionary *j) {
        static NSDictionary *last;
        if (last && [last isEqualToDictionary:j] && !gRecOverrides.count) return;
        last = j;
        NSDictionary *upd = [CLDRecWithOverrides(j) copy];
        os_unfair_lock_lock(&gSocialLock);
        gRec = upd;
        os_unfair_lock_unlock(&gSocialLock);
        [CLDSettings.shared setQuietObject:upd forKey:@"social.recCache"];
        [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil];
    });
}

static void CLDSocialLoadCache(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        id m = [CLDSettings.shared objectForKey:@"social.meCache"], r = [CLDSettings.shared objectForKey:@"social.recCache"];
        os_unfair_lock_lock(&gSocialLock);
        if (!gMe && [m isKindOfClass:NSDictionary.class]) gMe = [(NSDictionary *)m copy];
        if (!gRec && [r isKindOfClass:NSDictionary.class]) gRec = [(NSDictionary *)r copy];
        os_unfair_lock_unlock(&gSocialLock);
    });
}

NSDictionary *CLDSocialMe(NSString *uid) {
    CLDSocialLoadCache();
    if (!uid) return nil;
    os_unfair_lock_lock(&gSocialLock);
    NSDictionary *me = gMe;
    os_unfair_lock_unlock(&gSocialLock);
    id e = me[uid];
    return [e isKindOfClass:NSDictionary.class] ? e : nil;
}

NSDictionary *CLDSocialRec(NSString *uid) {
    CLDSocialLoadCache();
    if (!uid) return nil;
    os_unfair_lock_lock(&gSocialLock);
    NSDictionary *rec = gRec;
    os_unfair_lock_unlock(&gSocialLock);
    id e = rec[uid];
    return [e isKindOfClass:NSDictionary.class] ? e : nil;
}

NSArray<NSString *> *CLDSocialRecUIDs(void) {
    CLDSocialLoadCache();
    os_unfair_lock_lock(&gSocialLock);
    NSDictionary *rec = gRec;
    os_unfair_lock_unlock(&gSocialLock);
    return rec.allKeys ?: @[];
}

BOOL CLDSocialKnows(NSString *uid) { return CLDSocialMe(uid) != nil || CLDSocialRec(uid) != nil; }

NSString *CLDSocialImageURL(NSString *path) {
    NSString *base = CLDSocialBase();
    return base && [path hasPrefix:@"/img/"] ? [base stringByAppendingString:path] : nil;
}

// 0.84 (owner: «иногда у людей ошибка при изменении кастом бейджа «uid owned by another device»»): the
// secret lived only in the mod's settings — reinstalling MeowTok (or a reset) made a new one, and the
// server, which kept the first one, refused it. It is now ALSO kept in the Keychain (survives a
// reinstall signed the same way) and goes with «Экспорт настроек»; an admin can reset the binding.
static NSDictionary *CLDSecretQuery(NSString *uid) {
    return @{ (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService: @"meowtok.social",
              (__bridge id)kSecAttrAccount: uid };
}
static NSString *CLDKeychainSecret(NSString *uid) {
    NSMutableDictionary *q = [CLDSecretQuery(uid) mutableCopy];
    q[(__bridge id)kSecReturnData] = @YES;
    q[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef out = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &out) != errSecSuccess || !out) return nil;
    NSData *d = (__bridge_transfer NSData *)out;
    NSString *s = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    return s.length >= 16 ? s : nil;
}
static BOOL CLDKeychainStore(NSString *uid, NSString *secret) {
    SecItemDelete((__bridge CFDictionaryRef)CLDSecretQuery(uid));
    NSMutableDictionary *q = [CLDSecretQuery(uid) mutableCopy];
    q[(__bridge id)kSecValueData] = [secret dataUsingEncoding:NSUTF8StringEncoding];
    q[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    return SecItemAdd((__bridge CFDictionaryRef)q, NULL) == errSecSuccess;
}
static NSString *CLDSecretFor(NSString *uid) {
    NSString *k = [@"social.secret." stringByAppendingString:uid];
    NSString *kc = CLDKeychainSecret(uid);
    if (kc.length >= 16) {
        if ([CLDSettings.shared objectForKey:k]) [CLDSettings.shared setQuietObject:nil forKey:k];
        return kc;
    }
    NSString *s = [CLDSettings.shared objectForKey:k];
    if ([s isKindOfClass:NSString.class] && s.length >= 16) {
        if (CLDKeychainStore(uid, s)) [CLDSettings.shared setQuietObject:nil forKey:k];
        return s;
    }
    uint8_t b[24];
    arc4random_buf(b, sizeof b);
    NSMutableString *hex = [NSMutableString string];
    for (int i = 0; i < 24; i++) [hex appendFormat:@"%02x", b[i]];
    if (!CLDKeychainStore(uid, hex)) [CLDSettings.shared setQuietObject:hex forKey:k];
    return hex;
}

static NSString *CLDHumanError(NSString *msg) {
    if ([msg isEqualToString:@"uid owned by another device"])
        return CLDL(@"Этот аккаунт уже привязан к MeowTok на другом устройстве (или до переустановки). Перенеси настройки через «Экспорт настроек» или попроси админа сбросить привязку: админ-панель → человек → «Сбросить привязку устройства».");
    // 2.1.8: the server binds an account to the device that wrote first; another device takes it over with the code.
    if ([msg isEqualToString:@"other_device"])
        return CLDL(@"Этот аккаунт привязан к MeowTok на другом устройстве или в другой установке. Попроси перепривязку (её подтверждают админы MeowTok) или введи код с того устройства: там Мои бейджи → «Код для другого устройства».");
    if ([msg isEqualToString:@"no secret"]) return CLDL(@"Обнови MeowTok: эта версия не умеет подписывать изменения.");
    if ([msg isEqualToString:@"storage full"]) return CLDL(@"Сервер сейчас не принимает новые записи, попробуй позже.");
    if ([msg isEqualToString:@"too_many_requests"]) return CLDL(@"Слишком много изменений подряд, подожди минуту.");
    if ([msg isEqualToString:@"bad description"]) return CLDL(@"В описании есть невидимые символы, убери их.");
    if ([msg isEqualToString:@"reserved name"]) return CLDL(@"Такое название занято бейджем MeowTok, выбери другое.");
    if ([msg isEqualToString:@"not your custom badge"]) return CLDL(@"Этот кастомный бейдж выдан не тебе.");
    return msg;
}

// 2.1.9: the last refusal was «another device holds this account» (the menu then offers a rebind request).
static BOOL gOtherDevice;
BOOL CLDSocialLastWasOtherDevice(void) { return gOtherDevice; }

static NSURLSessionDataTask *CLDSendTask(NSString *method, NSString *path, NSDictionary *body, NSString *token, void (^done)(BOOL ok, NSString *msg)) {
    NSString *base = CLDSocialBase();
    NSURL *reqURL = base ? [NSURL URLWithString:[base stringByAppendingString:path]] : nil;
    if (!CLDIsSafeHTTPSURL(reqURL)) { if (done) done(NO, @"no server"); return nil; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:reqURL
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:12];
    req.HTTPMethod = method;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    if (token.length) [req setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    NSString *meUID = [path hasPrefix:@"/me/"] ? [CLDRegistry normalizeUID:[path substringFromIndex:4]] : nil;
    NSString *proof = meUID ? CLDVerifyToken(meUID) : nil;
    if (proof) [req setValue:proof forHTTPHeaderField:@"x-meowtok-verify"];
    if (body) req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        if (e && e.code == NSURLErrorCancelled) return;
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        NSDictionary *j = (d && d.length <= 2 * 1024 * 1024) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSString *msg = [j isKindOfClass:NSDictionary.class] ? j[@"error"] : nil;
        CLDLog(@"social: %@ %@ → %ld %@", method, path, (long)code, msg ?: @"");
        dispatch_async(dispatch_get_main_queue(), ^{
            gOtherDevice = code == 403 && [msg isEqualToString:@"other_device"];
            gNeedsVerify = code == 428 && [msg isEqualToString:@"verify"];
            if (gNeedsVerify && meUID) CLDVerifyForget(meUID);   // the server no longer knows this token (an admin reset it)
            if (code == 200) CLDSocialRefresh();
            if (done) done(code == 200, CLDHumanError(msg) ?: (code ? [NSString stringWithFormat:@"%ld", (long)code] : e.localizedDescription));
        });
    }];
    [task resume];
    return task;
}

static void CLDSend(NSString *method, NSString *path, NSDictionary *body, NSString *token, void (^done)(BOOL ok, NSString *msg)) {
    (void)CLDSendTask(method, path, body, token, done);
}

// 2.1.8: moving the account's binding to another device. The code is this device's secret for the account; the other
// device keeps it as its own, and from then on both sign the same way.
NSString *CLDSocialTransferCode(void) {
    NSString *uid = [CLDRegistry.shared currentUID];
    return uid ? CLDSecretFor(uid) : nil;
}
BOOL CLDSocialAdoptCode(NSString *code) {
    NSString *uid = [CLDRegistry.shared currentUID];
    NSString *c = [[code stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
    if (!uid || c.length < 16 || c.length > 200) return NO;
    NSCharacterSet *bad = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"] invertedSet];
    if ([c rangeOfCharacterFromSet:bad].location != NSNotFound) return NO;
    if (CLDKeychainStore(uid, c)) [CLDSettings.shared setQuietObject:nil forKey:[@"social.secret." stringByAppendingString:uid]];
    else [CLDSettings.shared setQuietObject:c forKey:[@"social.secret." stringByAppendingString:uid]];
    return YES;
}

// 2.1.9: this device asks for the account's binding; the owner or an admin moves it in the Telegram bot.
void CLDSocialRequestRebind(void (^done)(BOOL ok, NSString *msg)) {
    NSString *uid = [CLDRegistry normalizeUID:[CLDRegistry.shared currentUID]];
    if (!uid) { if (done) done(NO, CLDL(@"Сначала войди в аккаунт TikTok.")); return; }
    NSDictionary *body = @{@"secret": CLDSecretFor(uid), @"name": [CLDRegistry.shared currentUsername] ?: @""};
    CLDSend(@"POST", [@"/rebind/" stringByAppendingString:uid], body, nil, done);
}

static void CLDApplyMeLocal(NSString *uid, NSDictionary *fields) {
    if (!uid.length || !fields.count) return;
    CLDSocialLoadCache();
    os_unfair_lock_lock(&gSocialLock);
    NSDictionary *curMe = gMe;
    os_unfair_lock_unlock(&gSocialLock);
    NSMutableDictionary *all = [curMe mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary *mine = [all[uid] isKindOfClass:NSDictionary.class] ? [all[uid] mutableCopy] : [NSMutableDictionary dictionary];
    [fields enumerateKeysAndObjectsUsingBlock:^(id k, id v, __unused BOOL *stop) {
        if ([k isEqual:@"custom"]) {
            if (![v isKindOfClass:NSDictionary.class]) return;
            NSMutableDictionary *cs = [mine[@"custom"] isKindOfClass:NSDictionary.class] ? [mine[@"custom"] mutableCopy] : [NSMutableDictionary dictionary];
            [(NSDictionary *)v enumerateKeysAndObjectsUsingBlock:^(id bid, id edit, __unused BOOL *st) {
                if (![edit isKindOfClass:NSDictionary.class]) return;
                NSMutableDictionary *c = [cs[bid] isKindOfClass:NSDictionary.class] ? [cs[bid] mutableCopy] : [NSMutableDictionary dictionary];
                for (NSString *f in @[@"title", @"desc", @"grad"]) if (edit[f]) c[f] = edit[f];
                cs[bid] = c;
            }];
            mine[@"custom"] = cs;
            return;
        }
        if (v == NSNull.null) [mine removeObjectForKey:k]; else mine[k] = v;
    }];
    all[uid] = mine;
    NSDictionary *allCopy = [all copy];
    os_unfair_lock_lock(&gSocialLock);
    gMe = allCopy;
    os_unfair_lock_unlock(&gSocialLock);
    [CLDSettings.shared setQuietObject:allCopy forKey:@"social.meCache"];
    [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil];
}

// The logged-in user's own entry: any of color (NSString "#RRGGBB" or NSNull), grad (NSNumber),
// order (NSArray), custom ({cid: {title, desc, png(base64)?}}), ownerGrad (NSArray of 2 hex or NSNull).
// Cancels any previous in-flight PUT /me/<uid> and merges pending fields so rapid taps never queue
// dozens of requests or spam timeout sheets.
static NSMutableDictionary<NSString *, NSURLSessionDataTask *> *gPublishMeTaskByUID;
static NSMutableDictionary<NSString *, NSMutableDictionary *> *gPublishMePendingByUID;
static NSMutableDictionary<NSString *, NSNumber *> *gPublishMeGenByUID;
static NSMutableDictionary<NSString *, NSMutableArray<void (^)(BOOL, NSString *)> *> *gPublishMeDoneByUID;

void CLDSocialPublishMe(NSDictionary *fields, void (^done)(BOOL ok, NSString *msg)) {
    NSDictionary *fieldsCopy = [fields copy];
    void (^doneCopy)(BOOL, NSString *) = [done copy];
    dispatch_block_t work = ^{
        NSString *uid = [CLDRegistry normalizeUID:[CLDRegistry.shared currentUID]];
        if (!uid) { if (doneCopy) doneCopy(NO, @"not logged in"); return; }
        gNeedsVerify = NO;
        // Apply locally right away so preview & badges update immediately even on slow networks.
        CLDApplyMeLocal(uid, fieldsCopy);
        if (!gPublishMeTaskByUID) gPublishMeTaskByUID = [NSMutableDictionary dictionary];
        if (!gPublishMePendingByUID) gPublishMePendingByUID = [NSMutableDictionary dictionary];
        if (!gPublishMeGenByUID) gPublishMeGenByUID = [NSMutableDictionary dictionary];
        if (!gPublishMeDoneByUID) gPublishMeDoneByUID = [NSMutableDictionary dictionary];
        NSMutableDictionary *pending = gPublishMePendingByUID[uid];
        if (!pending) { pending = [NSMutableDictionary dictionary]; gPublishMePendingByUID[uid] = pending; }
        NSMutableArray *doneList = gPublishMeDoneByUID[uid];
        if (!doneList) { doneList = [NSMutableArray array]; gPublishMeDoneByUID[uid] = doneList; }
        if (doneCopy) [doneList addObject:doneCopy];
        if (fieldsCopy.count) {
            [fieldsCopy enumerateKeysAndObjectsUsingBlock:^(id k, id v, __unused BOOL *stop) {
                if ([k isEqual:@"custom"] && [v isKindOfClass:NSDictionary.class] && [pending[@"custom"] isKindOfClass:NSDictionary.class]) {
                    NSMutableDictionary *cm = [pending[@"custom"] mutableCopy];
                    [cm addEntriesFromDictionary:(NSDictionary *)v];
                    pending[@"custom"] = cm;
                } else {
                    pending[k] = v;
                }
            }];
        }
        NSURLSessionDataTask *oldTask = gPublishMeTaskByUID[uid];
        if (oldTask) {
            [oldTask cancel];
            [gPublishMeTaskByUID removeObjectForKey:uid];
        }
        NSUInteger myGen = gPublishMeGenByUID[uid].unsignedIntegerValue + 1;
        gPublishMeGenByUID[uid] = @(myGen);
        // Coalesce rapid edits (color sliders, multi-taps) over 0.6s so we never spam the worker rate limit.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gPublishMeGenByUID[uid].unsignedIntegerValue != myGen) return;
            NSMutableDictionary *curPending = gPublishMePendingByUID[uid];
            NSDictionary *sentSnapshot = [curPending copy] ?: @{};
            if (!sentSnapshot.count) return;
            NSMutableDictionary *body = [sentSnapshot mutableCopy];
            body[@"secret"] = CLDSecretFor(uid);
            // 2.1.9: an admin's token goes along: the server then moves the account's binding to this device.
            NSString *admin = [CLDRegistry.shared publishToken];
            gPublishMeTaskByUID[uid] = CLDSendTask(@"PUT", [@"/me/" stringByAppendingString:uid], body, admin, ^(BOOL ok, NSString *msg) {
                if (gPublishMeGenByUID[uid].unsignedIntegerValue != myGen) return;   // superseded by a newer edit
                [gPublishMeTaskByUID removeObjectForKey:uid];
                // Always clear sent keys (even on failure) so a rejected 400/403 field never poisons future edits.
                NSMutableDictionary *pNow = gPublishMePendingByUID[uid];
                for (id k in sentSnapshot) {
                    if ([pNow[k] isEqual:sentSnapshot[k]]) [pNow removeObjectForKey:k];
                }
                if (ok) {
                    // Hold optimistic local snapshot briefly against KV eventual consistency.
                    os_unfair_lock_lock(&gSocialLock);
                    NSDictionary *mineNow = [gMe[uid] copy];
                    os_unfair_lock_unlock(&gSocialLock);
                    if (mineNow) {
                        if (!gMeLocalOverrides) gMeLocalOverrides = [NSMutableDictionary dictionary];
                        gMeLocalOverrides[uid] = @[mineNow, @(NSDate.date.timeIntervalSince1970 + 15.0)];
                    }
                } else {
                    // Revert optimistic local state from server truth on failure.
                    [gMeLocalOverrides removeObjectForKey:uid];
                    gLastMeServerDoc = nil;
                    CLDSocialRefresh();
                }
                NSArray<void (^)(BOOL, NSString *)> *cbs = [gPublishMeDoneByUID[uid] copy];
                [gPublishMeDoneByUID[uid] removeAllObjects];
                for (void (^cb)(BOOL, NSString *) in cbs) cb(ok, msg);
            });
        });
    };
    if (NSThread.isMainThread) work(); else dispatch_async(dispatch_get_main_queue(), work);
}

// Admin: recommend `uid` (reason may be empty) or take it back.
// 2.1.17 (owner: «помимо «рекомендовано» добавь «не рекомендовано», тоже через админку, противоположность»): the same
// record with kind «bad» — an account is recommended or not recommended, never both.
void CLDSocialSetRecKind(NSString *uid, BOOL on, NSString *reason, BOOL bad, void (^done)(BOOL ok, NSString *msg));
void CLDSocialSetRec(NSString *uid, BOOL on, NSString *reason, void (^done)(BOOL ok, NSString *msg)) {
    CLDSocialSetRecKind(uid, on, reason, NO, done);
}
BOOL CLDSocialRecIsBad(NSDictionary *rec) { return [rec isKindOfClass:NSDictionary.class] && [rec[@"kind"] isEqual:@"bad"]; }
void CLDSocialSetRecKind(NSString *uid, BOOL on, NSString *reason, BOOL bad, void (^done)(BOOL ok, NSString *msg)) {
    uid = [CLDRegistry normalizeUID:uid];
    NSString *token = [CLDRegistry.shared publishToken];
    if (!uid.length || !token.length) { if (done) done(NO, @"no token"); return; }
    NSDictionary *body = on ? @{@"reason": reason ?: @"", @"byName": [CLDRegistry.shared currentUsername] ?: @"",
                                @"by": [CLDRegistry.shared currentUID] ?: @"", @"kind": bad ? @"bad" : @"good"} : nil;
    CLDSend(on ? @"PUT" : @"DELETE", [@"/rec/" stringByAppendingString:uid], body, token, ^(BOOL ok, NSString *msg) {
        if (ok) {
            NSMutableDictionary *e = [body mutableCopy];
            e[@"at"] = @((long long)NSDate.date.timeIntervalSince1970);
            CLDRecOverride(uid, on ? e : nil);
        }
        if (done) done(ok, msg);
    });
}

// Admin: rewrite someone's custom badge (title / description / picture) in their own entry — the
// server takes the admin token instead of the holder's device secret (0.84, owner: «через админ
// панель полностью менять кастом бейдж людям»).
void CLDSocialAdminEditCustom(NSString *uid, NSString *cid, NSString *title, NSString *desc, NSData *png, void (^done)(BOOL ok, NSString *msg)) {
    uid = [CLDRegistry normalizeUID:uid];
    NSString *token = [CLDRegistry.shared publishToken];
    if (!uid.length || !token.length) { if (done) done(NO, CLDL(@"Нет токена сервера")); return; }
    NSMutableDictionary *c = [NSMutableDictionary dictionary];
    c[@"title"] = title ?: @"";
    c[@"desc"] = desc ?: @"";
    if (png.length) c[@"png"] = [png base64EncodedStringWithOptions:0];
    CLDSend(@"PUT", [@"/me/" stringByAppendingString:uid], @{ @"custom": @{ cid: c } }, token, done);
}

// Admin: forget which device owns a uid (its next write binds the device it comes from).
void CLDSocialResetBinding(NSString *uid, void (^done)(BOOL ok, NSString *msg)) {
    uid = [CLDRegistry normalizeUID:uid];
    NSString *token = [CLDRegistry.shared publishToken];
    if (!uid.length || !token.length) { if (done) done(NO, CLDL(@"Нет токена сервера")); return; }
    CLDSend(@"DELETE", [@"/sec/" stringByAppendingString:uid], nil, token, done);
}

NSString *CLDRegionJokeKey(void);   // CLDRegionHook.x (2.1.4)
// The frame and handle the logged-in user shows to everyone (0.84): sent when they change.
static void CLDSocialSyncSelf(void) {
    NSString *uid = [CLDRegistry.shared currentUID];
    // 2.1.40: once the server verifies accounts, only a verified one shows its frame / handle to others
    if (!uid.length || (CLDVerifyAvailable() && !CLDVerifyToken(uid))) return;
    NSMutableDictionary *f = [NSMutableDictionary dictionary];
    // 2.1.4: the joke «country» this user posts from (or none) — other MeowTok users show it on their videos.
    NSString *jc = CLDRegionJokeKey() ?: @"";
    id sentJC = [CLDSettings.shared objectForKey:@"social.jcSent"];
    NSString *jcKey = [NSString stringWithFormat:@"%@:%@", uid, jc];
    if (![sentJC isEqual:jcKey] && (jc.length || sentJC)) f[@"jc"] = jc.length ? jc : (id)NSNull.null;
    NSInteger frame = [CLDSettings.shared integerForKey:@"avatar.frame"];
    id sentFrame = [CLDSettings.shared objectForKey:@"social.frameSent"];
    NSString *name = [CLDRegistry.shared currentUsername];
    id sentName = [CLDSettings.shared objectForKey:@"social.nameSent"];
    NSString *frameKey = [NSString stringWithFormat:@"%@:%ld", uid, (long)frame];
    if (![sentFrame isEqual:frameKey] && (frame > 0 || sentFrame)) f[@"frame"] = @(frame);
    // 2.1.42: never wipe a server-side gradient pick on reinstall/second device when local pick is unset.
    NSString *gp = [CLDRegistry.shared pickedGradient] ?: @"";
    id onServer = CLDSocialMe(uid)[@"gp"];
    NSString *serverGP = [onServer isKindOfClass:NSString.class] ? onServer : @"";
    if (!gp.length && serverGP.length) {
        // Seed local preference from server instead of erasing server gp with null.
        id sentGP = [CLDSettings.shared objectForKey:[@"social.gpCleared." stringByAppendingString:uid]];
        if (![sentGP isKindOfClass:NSNumber.class] || ![sentGP boolValue]) {
            [CLDRegistry.shared setPickedGradient:serverGP];
            gp = serverGP;
        }
    }
    if (![gp isEqualToString:serverGP]) f[@"gp"] = gp.length ? gp : (id)NSNull.null;
    NSString *nameKey = name.length ? [NSString stringWithFormat:@"%@:%@", uid, name] : nil;
    if (nameKey && ![sentName isEqual:nameKey] && (CLDSocialMe(uid) || f.count)) f[@"name"] = name;
    if (!f.count) return;
    CLDSocialPublishMe(f, ^(BOOL ok, __unused NSString *msg) {
        if (!ok) return;
        if (f[@"frame"]) [CLDSettings.shared setObject:frameKey forKey:@"social.frameSent"];
        if (f[@"jc"]) [CLDSettings.shared setObject:jcKey forKey:@"social.jcSent"];
        if (f[@"name"]) [CLDSettings.shared setObject:nameKey forKey:@"social.nameSent"];
    });
}

BOOL CLDModDisabled(void);
__attribute__((constructor)) static void CLDSocialStart(void) {
    if (CLDModDisabled()) return;   // 2.1.1 version gate
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDSocialRefresh();
        // Refresh social frames & badge metadata every 10 minutes (with ETag 304 caching) to minimize traffic.
        NSTimer *tick = [NSTimer scheduledTimerWithTimeInterval:600 repeats:YES block:^(__unused NSTimer *t) {
            if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) CLDSocialRefresh();
        }];
        tick.tolerance = 60;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDSocialSyncSelf(); });
        // 2.1.42: what waited for the account to be verified (frame, handle, picked gradient) goes out once it is
        [NSNotificationCenter.defaultCenter addObserverForName:@"CLDVerifyChanged" object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { CLDSocialSyncSelf(); }];
        static NSInteger lastFrame;
        static NSString *lastGP;
        static dispatch_once_t initOnce;
        dispatch_once(&initOnce, ^{
            lastFrame = [CLDSettings.shared integerForKey:@"avatar.frame"];
            lastGP = [CLDRegistry.shared pickedGradient] ?: @"";
        });
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            NSInteger fr = [CLDSettings.shared integerForKey:@"avatar.frame"];
            NSString *gp = [CLDRegistry.shared pickedGradient] ?: @"";   // 2.1.42: a picked gradient goes out too
            if (fr == lastFrame && [gp isEqualToString:lastGP ?: @""]) return;
            lastFrame = fr;
            lastGP = gp;
            CLDSocialSyncSelf();
        }];
    });
}

#pragma mark - badge order by dragging (0.48, owner: «перетаскиваешь в настройках»)

#import "CLDTheme.h"
#import "CLDLoc.h"

// 2.1.6 (owner: «убери эти некрасивые меню выбора, там где порядок бейджей менять, сделай всё более красиво и
// уникально»). Not a settings list any more: on top, your own @handle with the badges in their order — the line other
// people see; under it each badge is a big chip in its own gradient, and a held chip is dragged to its new place (the
// others make room). The line on top follows every move.
@interface CLDOrderChipCell : UICollectionViewCell
@property (nonatomic, strong) UIView *disc;
@property (nonatomic, strong) CAGradientLayer *grad;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) UILabel *name;
@property (nonatomic, copy) NSString *bid;
@end
@implementation CLDOrderChipCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        _disc = [[UIView alloc] initWithFrame:CGRectMake((f.size.width - 58) / 2, 4, 58, 58)];
        _disc.layer.cornerRadius = 29;
        _disc.clipsToBounds = YES;
        _grad = [CAGradientLayer layer];
        _grad.frame = _disc.bounds;
        _grad.startPoint = CGPointMake(0, 0);
        _grad.endPoint = CGPointMake(1, 1);
        [_disc.layer addSublayer:_grad];
        _icon = [[UIImageView alloc] initWithFrame:CGRectInset(_disc.bounds, 14, 14)];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        _icon.tintColor = UIColor.whiteColor;
        [_disc addSubview:_icon];
        [self.contentView addSubview:_disc];
        _name = [[UILabel alloc] initWithFrame:CGRectMake(0, 66, f.size.width, 30)];
        _name.font = [t bodyFontOfSize:11 weight:UIFontWeightSemibold];
        _name.textColor = t.textPrimary;
        _name.textAlignment = NSTextAlignmentCenter;
        _name.numberOfLines = 2;
        [self.contentView addSubview:_name];
    }
    return self;
}
@end

@interface CLDBadgeOrderVC : UIViewController <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) NSMutableArray<CLDBadgeDef *> *defs;
@property (nonatomic, copy) void (^done)(NSArray<NSString *> *order);
@end

@implementation CLDBadgeOrderVC {
    UICollectionView *_grid;
    UIStackView *_line;
    NSMutableDictionary<NSString *, UIImage *> *_pictures;
}
static UIImage *CLDOrderGlyph(CLDBadgeDef *d, CGFloat side) {
    return [CLDBadgeSymbol(d, side) imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    _pictures = [NSMutableDictionary dictionary];
    self.view.backgroundColor = t.bg;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Порядок бейджей");
    title.font = [t displayFontOfSize:24 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    UILabel *sub = [UILabel new];
    sub.text = CLDL(@"Зажми бейдж и перетащи: так их увидят все");
    sub.font = [t bodyFontOfSize:14 weight:UIFontWeightRegular];
    sub.textColor = t.textMuted;
    sub.numberOfLines = 0;
    // What the others see: the handle and the badges, in order.
    UIView *plate = [UIView new];
    plate.backgroundColor = t.surface;
    plate.layer.cornerRadius = 22;
    plate.layer.cornerCurve = kCACornerCurveContinuous;
    UILabel *handle = [UILabel new];
    NSString *me = [CLDRegistry.shared nameForUID:[CLDRegistry.shared currentUID]];
    handle.text = [@"@" stringByAppendingString:me.length ? me : @"meowtok"];
    handle.font = [t displayFontOfSize:17 weight:UIFontWeightBold];
    handle.textColor = t.textPrimary;
    [handle setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    _line = [UIStackView new];
    _line.spacing = 4;
    _line.alignment = UIStackViewAlignmentCenter;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[handle, _line]];
    row.spacing = 8;
    row.alignment = UIStackViewAlignmentCenter;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [plate addSubview:row];
    UICollectionViewFlowLayout *lay = [UICollectionViewFlowLayout new];
    lay.itemSize = CGSizeMake(80, 100);
    lay.minimumInteritemSpacing = 6;
    lay.minimumLineSpacing = 12;
    lay.sectionInset = UIEdgeInsetsMake(8, 16, 24, 16);
    _grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:lay];
    _grid.backgroundColor = UIColor.clearColor;
    _grid.dataSource = self;
    _grid.delegate = self;
    [_grid registerClass:CLDOrderChipCell.class forCellWithReuseIdentifier:@"c"];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    lp.minimumPressDuration = 0.18;
    [_grid addGestureRecognizer:lp];
    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    [done setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    [done setTitleColor:t.accentPillFg forState:UIControlStateNormal];
    done.titleLabel.font = [t bodyFontOfSize:17 weight:UIFontWeightSemibold];
    done.backgroundColor = t.accentBright;
    done.layer.cornerRadius = 26;
    [done addTarget:self action:@selector(finish) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[title, sub, plate, _grid, done]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v]; }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:g.topAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:4],
        [sub.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [sub.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [plate.topAnchor constraintEqualToAnchor:sub.bottomAnchor constant:16],
        [plate.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [plate.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [plate.heightAnchor constraintEqualToConstant:60],
        [row.centerYAnchor constraintEqualToAnchor:plate.centerYAnchor],
        [row.leadingAnchor constraintEqualToAnchor:plate.leadingAnchor constant:18],
        [row.trailingAnchor constraintLessThanOrEqualToAnchor:plate.trailingAnchor constant:-12],
        [_grid.topAnchor constraintEqualToAnchor:plate.bottomAnchor constant:10],
        [_grid.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_grid.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_grid.bottomAnchor constraintEqualToAnchor:done.topAnchor constant:-8],
        [done.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [done.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [done.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-12],
        [done.heightAnchor constraintEqualToConstant:52],
    ]];
    for (CLDBadgeDef *d in self.defs) {
        if (!d.imageURL) continue;
        NSString *bid = d.bid;
        __weak typeof(self) ws = self;
        CLDBadgeImage(d.imageURL, ^(UIImage *img) { if (img) { [ws picture:img for:bid]; } });
    }
    [self refreshLine];
}
- (void)picture:(UIImage *)img for:(NSString *)bid {
    _pictures[bid] = img;
    [_grid reloadData];
    [self refreshLine];
}
// The badges on the handle line, small, in the current order.
- (void)refreshLine {
    for (UIView *v in _line.arrangedSubviews) { [_line removeArrangedSubview:v]; [v removeFromSuperview]; }
    NSUInteger n = 0;
    for (CLDBadgeDef *d in self.defs) {
        if (n++ >= 8) break;
        UIImageView *iv = [UIImageView new];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        UIImage *pic = _pictures[d.bid];
        iv.image = pic ?: CLDOrderGlyph(d, 16);
        iv.tintColor = [CLDTheme colorFromHex:d.c1];
        if (pic) { iv.layer.cornerRadius = 5; iv.clipsToBounds = YES; }
        [iv.widthAnchor constraintEqualToConstant:20].active = YES;
        [iv.heightAnchor constraintEqualToConstant:20].active = YES;
        [_line addArrangedSubview:iv];
    }
}
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return (NSInteger)self.defs.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    CLDOrderChipCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:ip];
    CLDBadgeDef *d = self.defs[(NSUInteger)ip.item];
    c.bid = d.bid;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    c.grad.colors = @[ (id)[CLDTheme colorFromHex:d.c1].CGColor, (id)[CLDTheme colorFromHex:d.c2 ?: d.c1].CGColor ];
    [CATransaction commit];
    UIImage *pic = _pictures[d.bid];
    c.icon.image = pic ?: CLDOrderGlyph(d, 26);
    c.icon.frame = pic ? c.disc.bounds : CGRectInset(c.disc.bounds, 14, 14);
    c.name.text = d.title ?: d.bid;
    c.accessibilityLabel = d.title;
    return c;
}
- (BOOL)collectionView:(UICollectionView *)cv canMoveItemAtIndexPath:(NSIndexPath *)ip { return YES; }
- (void)collectionView:(UICollectionView *)cv moveItemAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    CLDBadgeDef *d = self.defs[(NSUInteger)from.item];
    [self.defs removeObjectAtIndex:(NSUInteger)from.item];
    [self.defs insertObject:d atIndex:(NSUInteger)to.item];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self refreshLine];
}
- (void)dragged:(UILongPressGestureRecognizer *)g {
    CGPoint p = [g locationInView:_grid];
    switch (g.state) {
        case UIGestureRecognizerStateBegan: {
            NSIndexPath *ip = [_grid indexPathForItemAtPoint:p];
            if (!ip) return;
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
            [_grid beginInteractiveMovementForItemAtIndexPath:ip];
            UICollectionViewCell *c = [_grid cellForItemAtIndexPath:ip];
            [UIView animateWithDuration:0.2 animations:^{ c.transform = CGAffineTransformMakeScale(1.15, 1.15); }];
            break;
        }
        case UIGestureRecognizerStateChanged: [_grid updateInteractiveMovementTargetPosition:p]; break;
        case UIGestureRecognizerStateEnded: [_grid endInteractiveMovement]; [self settle]; break;
        default: [_grid cancelInteractiveMovement]; [self settle]; break;
    }
}
- (void)settle {
    for (UICollectionViewCell *c in _grid.visibleCells)
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0 options:0 animations:^{ c.transform = CGAffineTransformIdentity; } completion:nil];
}
- (void)finish {
    NSMutableArray *order = [NSMutableArray array];
    for (CLDBadgeDef *d in self.defs) [order addObject:d.bid];
    void (^d)(NSArray *) = self.done;
    [self dismissViewControllerAnimated:YES completion:^{ if (d) d(order); }];
}
@end

void CLDShowBadgeOrder(UIViewController *host, NSArray<CLDBadgeDef *> *defs, void (^done)(NSArray<NSString *> *order)) {
    CLDBadgeOrderVC *vc = [CLDBadgeOrderVC new];
    vc.defs = [defs mutableCopy];
    vc.done = done;
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        vc.sheetPresentationController.prefersGrabberVisible = YES;
        vc.sheetPresentationController.preferredCornerRadius = 32;
    }
    [host presentViewController:vc animated:YES completion:nil];
}
