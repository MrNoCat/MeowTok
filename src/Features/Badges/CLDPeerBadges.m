// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Badges of another TikTok mod shown in MeowTok (its public badge list, read at runtime).
//
// 0.98 (owner: «добавь отображение бейджей с другого тик ток мода … чтобы он оттуда смотрел, у кого какие значки, и
// отображал их у них в профиле»). the reference keeps who has which badge on its own server:
//   GET https://margy.narez.xyz/api/badges  → {"badges": [{id, users:[uid…], image:"x.png?v=…", colour:"RRGGBB",
//                                                         title, title_ru, title_uk, text, text_ru, text_uk}, …], …}
//   GET https://margy.narez.xyz/api/icon/<image>  → the badge picture (PNG)
// The list is read at launch and every 10 minutes and cached on disk, so the badges are there offline too. Pictures
// go through MeowTok's own badge picture cache (CLDBadgeImage). A badge with a «colour» has its picture painted in
// that colour, the way the reference draws it. Nothing of the reference (code, pictures) is copied into MeowTok — everything is
// loaded from the reference's server at runtime, and the badge says it is the reference's.
#import <UIKit/UIKit.h>
#import <os/lock.h>
#import "CLDRegistry.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDLoc.h"

static NSString * const kPeerList = @"https://margy.narez.xyz/api/badges";
static NSString * const kPeerIcon = @"https://margy.narez.xyz/api/icon/";
static os_unfair_lock gPeerLock = OS_UNFAIR_LOCK_INIT;
static NSDictionary<NSString *, NSArray<NSDictionary *> *> *gByUID;   // uid → the reference badge entries
// 2.1.7 (owner: «отображение бейджей и градиентов ника по правилам, как у эталон»): the list also carries
// "gradients": {uid: ["RRGGBB", …]} — the reference's nick colours, two to five stops. They colour the nick of a person who
// has no colour of their own in MeowTok (MeowTok's own colour always wins), drawn the way MeowTok draws gradients.
static NSDictionary<NSString *, NSArray<NSNumber *> *> *gGradByUID;
static NSData *gLastData;

static NSString *CLDPeerCacheFile(void) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject
                     stringByAppendingPathComponent:@"meowtok-badges"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"peer-badges.json"];
}

// 2.1.6 (owner: «убери переключатель «значки эталон», он должен быть всегда включён»).
static BOOL CLDPeerOn(void) { return YES; }

// The list → uid index. NO when the data is not the reference's list.
static BOOL CLDPeerIndex(NSData *data) {
    id j = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSArray *list = [j isKindOfClass:NSDictionary.class] ? j[@"badges"] : nil;
    if (![list isKindOfClass:NSArray.class]) return NO;
    NSMutableDictionary<NSString *, NSMutableArray *> *by = [NSMutableDictionary dictionary];
    for (NSDictionary *b in list) {
        if (![b isKindOfClass:NSDictionary.class] || ![b[@"id"] isKindOfClass:NSString.class]) continue;
        NSArray *users = [b[@"users"] isKindOfClass:NSArray.class] ? b[@"users"] : @[];
        for (id u in users) {
            NSString *uid = [u isKindOfClass:NSString.class] ? u : [u isKindOfClass:NSNumber.class] ? [u stringValue] : nil;
            if (uid.length < 5 || uid.length > 25) continue;
            if (!by[uid]) by[uid] = [NSMutableArray array];
            [by[uid] addObject:b];
        }
    }
    NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *grads = [NSMutableDictionary dictionary];
    NSDictionary *gj = [j[@"gradients"] isKindOfClass:NSDictionary.class] ? j[@"gradients"] : nil;
    for (id k in gj) {
        NSString *uid = [k isKindOfClass:NSString.class] ? k : nil;
        NSArray *stops = [gj[k] isKindOfClass:NSArray.class] ? gj[k] : nil;
        if (uid.length < 5 || uid.length > 25 || stops.count < 1 || stops.count > 8) continue;
        NSMutableArray<NSNumber *> *hex = [NSMutableArray array];
        for (id c in stops) {
            if (![c isKindOfClass:NSString.class]) continue;
            NSString *h = [(NSString *)c stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"# "]];
            unsigned x = 0;
            if (h.length == 6 && [[NSScanner scannerWithString:h] scanHexInt:&x]) [hex addObject:@(x)];
        }
        if (hex.count) grads[uid] = hex;
    }
    NSDictionary *byCopy = [by copy], *gradsCopy = [grads copy];
    os_unfair_lock_lock(&gPeerLock);
    gByUID = byCopy;
    gGradByUID = gradsCopy;
    os_unfair_lock_unlock(&gPeerLock);
    return YES;
}

static void CLDPeerLoadCache(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSData *d = [NSData dataWithContentsOfFile:CLDPeerCacheFile()];
        if (d && CLDPeerIndex(d)) gLastData = d;
    });
}

static void CLDPeerRefresh(void) {
    if (!CLDPeerOn()) return;
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:kPeerList]
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        if (code != 200 || !d.length || d.length > 4 * 1024 * 1024) {
            static int logged;
            if (logged++ < 3) CLDLog(@"peer badges: list not loaded (%ld %@)", (long)code, e.localizedDescription ?: @"");
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([d isEqualToData:gLastData]) return;   // nothing new
            if (!CLDPeerIndex(d)) { CLDLog(@"peer badges: unexpected answer, ignored"); return; }
            gLastData = d;
            [d writeToFile:CLDPeerCacheFile() atomically:YES];
            CLDLog(@"peer badges: %lu accounts with badges", (unsigned long)gByUID.count);
            // Names on screen and badge rows look again (CLDBadgeHook sweeps on this).
            [NSNotificationCenter.defaultCenter postNotificationName:CLDRegistryNamesChangedNotification object:nil];
        });
    }] resume];
}

// A field in the phone's language: title_ru / title_uk, else the plain one.
static NSString *CLDPeerText(NSDictionary *b, NSString *field) {
    NSString *lang = [NSLocale.preferredLanguages.firstObject.lowercaseString substringToIndex:MIN((NSUInteger)2, NSLocale.preferredLanguages.firstObject.length)];
    for (NSString *k in @[[NSString stringWithFormat:@"%@_%@", field, lang ?: @""], field]) {
        id v = b[k];
        if ([v isKindOfClass:NSString.class] && [v length]) return v;
    }
    return nil;
}

static BOOL CLDPeerHex(id v, uint32_t *out) {
    if (![v isKindOfClass:NSString.class]) return NO;
    NSString *s = [(NSString *)v stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"# "]];
    if (s.length != 6) return NO;
    unsigned x = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&x]) return NO;
    *out = x;
    return YES;
}

BOOL CLDPeerHas(NSString *uid) {
    if (!uid.length || !CLDPeerOn()) return NO;
    CLDPeerLoadCache();
    os_unfair_lock_lock(&gPeerLock);
    NSDictionary *by = gByUID;
    NSDictionary *gr = gGradByUID;
    os_unfair_lock_unlock(&gPeerLock);
    return [by[uid] count] > 0 || [gr[uid] count] > 0;
}

NSArray<NSNumber *> *CLDPeerGradient(NSString *uid) {
    if (!uid.length || !CLDPeerOn()) return nil;
    CLDPeerLoadCache();
    os_unfair_lock_lock(&gPeerLock);
    NSDictionary *gr = gGradByUID;
    os_unfair_lock_unlock(&gPeerLock);
    return gr[uid];
}

NSArray<CLDBadgeDef *> *CLDPeerDefs(NSString *uid) {
    if (!uid.length || !CLDPeerOn()) return @[];
    CLDPeerLoadCache();
    os_unfair_lock_lock(&gPeerLock);
    NSArray *list = gByUID[uid];
    os_unfair_lock_unlock(&gPeerLock);
    if (!list.count) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *b in list) {
        CLDBadgeDef *d = [CLDBadgeDef new];
        d.bid = [@"mg:" stringByAppendingString:b[@"id"]];
        d.title = CLDPeerText(b, @"title") ?: CLDL(@"Значок другого мода");
        NSString *text = CLDPeerText(b, @"text");
        d.desc = text.length ? text : CLDL(@"Значок другого мода — показывается из его списка.");
        d.symbol = @"seal.fill";
        d.external = YES;
        uint32_t hex = 0;
        if (CLDPeerHex(b[@"colour"], &hex)) { d.hasTint = YES; d.tintHex = hex; d.c1 = hex; d.c2 = hex; }
        else { d.c1 = 0x8DD1B0; d.c2 = 0x5FA88A; }   // the reference's own green when a badge has no colour
        NSString *img = [b[@"image"] isKindOfClass:NSString.class] ? b[@"image"] : nil;
        // Strict filename allowlist (no path separators, traversal, or schemes): prevents path injection.
        static NSRegularExpression *safeImgRe;
        static dispatch_once_t reOnce;
        dispatch_once(&reOnce, ^{
            safeImgRe = [NSRegularExpression regularExpressionWithPattern:@"^[A-Za-z0-9._-]+(\\?v=[A-Za-z0-9._-]+)?$" options:0 error:nil];
        });
        if (img.length && img.length < 120 && ![img containsString:@".."] &&
            [safeImgRe firstMatchInString:img options:0 range:NSMakeRange(0, img.length)]) {
            d.imageURL = [kPeerIcon stringByAppendingString:img];
        }
        [out addObject:d];
    }
    return out;
}

BOOL CLDModDisabled(void);
__attribute__((constructor)) static void CLDPeerInit(void) {
    if (CLDModDisabled()) return;   // 2.1.1 version gate
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDPeerLoadCache();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDPeerRefresh(); });
        [NSTimer scheduledTimerWithTimeInterval:600 repeats:YES block:^(__unused NSTimer *t) {
            if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) CLDPeerRefresh();
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            static BOOL was = YES;
            BOOL on = CLDPeerOn();
            if (on && !was) CLDPeerRefresh();
            was = on;
        }];
    });
}
