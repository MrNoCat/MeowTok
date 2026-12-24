// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Region override — every request except auth/security/device (CLDSpoofRequest) carries
// the chosen country in its common parameters: the *_region fields, mcc_mnc,
// content_language, tz_name and tz_offset. The account-level keys
// (account_region/user_region/home_region/device_region) are deliberately NOT rewritten —
// the reference's source warns that overwriting those breaks profile loading/auth. Beyond the
// request params, the region also goes into the two channels TikTok uses outside
// pickCommonParams: PNS ttNet headers (rpc-persist-pns-region-*) and TikTok's own
// BDRegion cache/getters. Nothing system-wide (SIM carrier, app time zone, locale) is
// overridden, and request dicts are patched on a copy, never in TikTok's cache.
//
// Ported independently from the GPL-3.0 the reference source (its mechanism, not its code).
//
// Geo-display gates (0.31): content served outside the ACCOUNT region arrives flagged —
// the video status model isProhibited, the user model isGeoBlockedProfile and
// +[AWEUserDetailHelper isGeoBlocked:] — and TikTok's own UI then refuses to show it
// («Это видео недоступно», пустые вкладки профиля). Пока подмена включена, эти
// display-гейты читаются как NO, чтобы выбранная страна реально была видна; с выключенной
// подменой хуки возвращают оригинал. the reference решает ту же проблему тем же способом. Это
// гейты показа контента, не проверки целостности/безопасности.
//
// HONEST LIMITS / RISK:
//  - The ACCOUNT region is server-side and tied to the account; the request-level keys
//    are patched, but the server still knows where the account lives and where the IP
//    is. Cross-checks may throttle a session regardless of internal consistency — this
//    is a region signal spoof, not a guarantee. If profile/IM degrade even with the
//    consistent patch, the honest answer is that this feature cannot work for that
//    account client-side; keep the toggle off.
//  - isProhibited gates genuinely removed videos too: while the spoof is on such a
//    video may attempt playback and fail at the CDN instead of showing «недоступно».
//  - OFF by default (feature.regionSpoof). Nothing below runs unless both the toggle
//    is on and a country is selected. Untested on device.
#import <UIKit/UIKit.h>
#import <CoreTelephony/CTTelephonyNetworkInfo.h>
#import <CoreTelephony/CTCarrier.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDRegionHook.h"
#import "CLDSafeKV.h"

// code, mcc_mnc (first 3 = MCC, rest = MNC), carrier name, IANA time zone.
// Ported from the reference's 58-country table. No "ru" entry (the source has none).
typedef struct { const char *iso; const char *mccMnc; const char *carrier; const char *tz; } CLDCountry;
static const CLDCountry kCountries[] = {
    {"us","310410","AT&T","America/New_York"},
    {"gb","23430","O2","Europe/London"},
    {"nl","20408","KPN","Europe/Amsterdam"},
    {"de","26201","Telekom","Europe/Berlin"},
    {"fr","20801","Orange","Europe/Paris"},
    {"es","21401","Movistar","Europe/Madrid"},
    {"it","22201","TIM","Europe/Rome"},
    {"se","24001","Telia","Europe/Stockholm"},
    {"no","24201","Telenor","Europe/Oslo"},
    {"dk","23801","TDC","Europe/Copenhagen"},
    {"fi","24491","Elisa","Europe/Helsinki"},
    {"pl","26003","Orange","Europe/Warsaw"},
    {"cz","23001","O2","Europe/Prague"},
    {"sk","23101","Telekom","Europe/Bratislava"},
    {"hu","21630","Telekom","Europe/Budapest"},
    {"ro","22601","Orange","Europe/Bucharest"},
    {"bg","28401","Vivacom","Europe/Sofia"},
    {"gr","20201","Cosmote","Europe/Athens"},
    {"ua","25503","Kyivstar","Europe/Kyiv"},
    {"md","25901","Orange","Europe/Chisinau"},
    {"lt","24601","Bite","Europe/Vilnius"},
    {"lv","24701","LMT","Europe/Riga"},
    {"ee","24801","Telia","Europe/Tallinn"},
    {"by","25701","MTS","Europe/Minsk"},
    {"tr","28601","Turkcell","Europe/Istanbul"},
    {"kz","40101","Beeline","Asia/Almaty"},
    {"ge","28201","Geocell","Asia/Tbilisi"},
    {"am","28301","Viva-MTS","Asia/Yerevan"},
    {"az","40001","Azercell","Asia/Baku"},
    {"tj","43601","Babilon","Asia/Dushanbe"},
    {"kg","43701","Beeline","Asia/Bishkek"},
    {"ca","302220","Telus","America/Toronto"},
    {"mx","33403","Telcel","America/Mexico_City"},
    {"br","72406","Vivo","America/Sao_Paulo"},
    {"ar","72234","Personal","America/Argentina/Buenos_Aires"},
    {"cl","73001","Entel","America/Santiago"},
    {"co","73201","Claro","America/Bogota"},
    {"pe","71606","Claro","America/Lima"},
    {"au","50501","Telstra","Australia/Sydney"},
    {"nz","53001","One NZ","Pacific/Auckland"},
    {"jp","44010","NTT Docomo","Asia/Tokyo"},
    {"kr","45005","SK Telecom","Asia/Seoul"},
    {"cn","46000","China Mobile","Asia/Shanghai"},
    {"in","40410","Airtel","Asia/Kolkata"},
    {"id","51010","Telkomsel","Asia/Jakarta"},
    {"vn","45201","Viettel","Asia/Ho_Chi_Minh"},
    {"th","52001","AIS","Asia/Bangkok"},
    {"ph","51502","Globe","Asia/Manila"},
    {"my","50212","Maxis","Asia/Kuala_Lumpur"},
    {"sg","52501","Singtel","Asia/Singapore"},
    {"pk","41001","Mobilink","Asia/Karachi"},
    {"bd","47001","Grameenphone","Asia/Dhaka"},
    {"ae","42402","Etisalat","Asia/Dubai"},
    {"sa","42001","STC","Asia/Riyadh"},
    {"il","42501","Partner","Asia/Jerusalem"},
    {"eg","60201","Orange","Africa/Cairo"},
    {"za","65510","Vodacom","Africa/Johannesburg"},
    {"ng","62130","MTN","Africa/Lagos"},
};
static const int kCountryCount = (int)(sizeof(kCountries) / sizeof(kCountries[0]));

// 2.1.4 (owner ТЗ 6.13: «шуточные страны — Антарктика, Атлантида и т.д.; реально меняют регион на настоящую рабочую
// страну, но отображаются под шуточным названием; видео из такой «страны» другие пользователи мода видят с шуточным
// названием»). They follow the real list in the picker (index kCountryCount + j); each is a real country underneath.
typedef struct { const char *key, *name, *emoji, *iso; } CLDJokeCountry;
static const CLDJokeCountry kJokes[] = {
    {"antarctica", "Антарктида", "🐧", "us"},
    {"atlantis",   "Атлантида",  "🔱", "gb"},
    {"moon",       "Луна",       "🌕", "de"},
    {"mars",       "Марс",       "🪐", "jp"},
    {"eldorado",   "Эльдорадо",  "🪙", "br"},
    {"shambhala",  "Шамбала",    "🏔", "in"},
    {"cloudland",  "Облакия",    "☁️", "kz"},
};
static const int kJokeCount = (int)(sizeof(kJokes) / sizeof(kJokes[0]));
static int CLDRealIndexForISO(const char *iso) {
    for (int i = 0; i < kCountryCount; i++) if (!strcmp(kCountries[i].iso, iso)) return i;
    return 0;
}
// The joke the user picked, or nil (for the me.json «jc» field and the video meta).
NSString *CLDRegionJokeKey(void) {
    NSInteger i = [CLDSettings.shared integerForKey:@"region.index"];
    return i >= kCountryCount && i < kCountryCount + kJokeCount && [CLDSettings.shared boolForKey:@"feature.regionSpoof"]
        ? [NSString stringWithUTF8String:kJokes[i - kCountryCount].key] : nil;
}
// «🐧 Антарктида» for a joke key, if the real region of a video matches it.
NSString *CLDRegionJokeLabel(NSString *key, NSString *realISO) {
    for (int j = 0; j < kJokeCount; j++) {
        if (![key isEqualToString:[NSString stringWithUTF8String:kJokes[j].key]]) continue;
        if (realISO.length && ![realISO.lowercaseString isEqualToString:[NSString stringWithUTF8String:kJokes[j].iso]]) return nil;
        NSString *em = [NSString stringWithUTF8String:kJokes[j].emoji] ?: @"";
        NSString *nm = [NSString stringWithUTF8String:kJokes[j].name] ?: @"";
        return [NSString stringWithFormat:@"%@ %@", em, nm];
    }
    return nil;
}

int CLDRegionCount(void) { return kCountryCount + kJokeCount; }

// Flag emoji from a 2-letter ISO code via Regional Indicator surrogate pairs.
static NSString *CLDFlag(NSString *iso) {
    if (iso.length != 2) return @"\U0001F3F3";
    NSString *u = iso.uppercaseString;
    unichar a = [u characterAtIndex:0], b = [u characterAtIndex:1];
    if (a < 'A' || a > 'Z' || b < 'A' || b > 'Z') return @"\U0001F3F3";
    unichar pair[4] = { 0xD83C, (unichar)(0xDDE6 + (a - 'A')), 0xD83C, (unichar)(0xDDE6 + (b - 'A')) };
    return [NSString stringWithCharacters:pair length:4];
}

static NSString *CLDRegionDisplayLocaleID(void) {
    id raw = [CLDSettings.shared objectForKey:@"app.language"];
    NSString *lang = [raw isKindOfClass:NSString.class] ? [(NSString *)raw lowercaseString] : @"auto";
    if (!lang.length || [lang isEqualToString:@"auto"]) {
        NSString *pref = NSLocale.preferredLanguages.firstObject.lowercaseString ?: @"ru";
        if ([pref hasPrefix:@"uk"]) lang = @"uk";
        else if ([pref hasPrefix:@"be"]) lang = @"be";
        else if ([pref hasPrefix:@"en"]) lang = @"en";
        else lang = @"ru";
    }
    NSDictionary *loc = @{@"ru": @"ru_RU", @"uk": @"uk_UA", @"be": @"be_BY", @"en": @"en_US"};
    return loc[lang] ?: @"ru_RU";
}

// "🇺🇸 США" — flag + localized country name (strict UTF-8 for emoji & Cyrillic).
NSString *CLDRegionNameAt(int i) {
    NSLocale *dispLoc = [NSLocale localeWithLocaleIdentifier:CLDRegionDisplayLocaleID()];
    if (i >= kCountryCount && i < kCountryCount + kJokeCount) {
        const CLDJokeCountry *j = &kJokes[i - kCountryCount];
        NSString *em = [NSString stringWithUTF8String:j->emoji] ?: @"";
        NSString *nm = [NSString stringWithUTF8String:j->name] ?: @"";
        NSString *isoU = [NSString stringWithUTF8String:j->iso].uppercaseString;
        NSString *real = [dispLoc localizedStringForCountryCode:isoU] ?: isoU;
        return [NSString stringWithFormat:@"%@ %@ · %@", em, nm, real];
    }
    if (i < 0 || i >= kCountryCount) return @"—";
    NSString *iso = [NSString stringWithUTF8String:kCountries[i].iso];
    NSString *name = [dispLoc localizedStringForCountryCode:iso.uppercaseString] ?: iso.uppercaseString;
    return [NSString stringWithFormat:@"%@ %@", CLDFlag(iso), name];
}

@interface CLDRegionState : NSObject
@property (nonatomic, assign, readonly) BOOL enabled;
@property (nonatomic, assign, readonly) int index;
@property (nonatomic, copy, readonly) NSString *iso;
@property (nonatomic, copy, readonly) NSString *cc;
@property (nonatomic, copy, readonly) NSString *mccMnc;
@property (nonatomic, copy, readonly) NSString *mcc;
@property (nonatomic, copy, readonly) NSString *mnc;
@property (nonatomic, copy, readonly) NSString *carrier;
@property (nonatomic, copy, readonly) NSString *tz;
@property (nonatomic, assign, readonly) CFAbsoluteTime tzUntil;
@end
@implementation CLDRegionState
- (instancetype)initWithEnabled:(BOOL)enabled index:(int)idx {
    if ((self = [super init])) {
        _enabled = enabled;
        _index = (idx >= 0 && idx < kCountryCount) ? idx : 0;
        const CLDCountry *c = &kCountries[_index];
        _iso = [NSString stringWithUTF8String:c->iso] ?: @"us";
        _cc = _iso.uppercaseString;
        _mccMnc = [NSString stringWithUTF8String:c->mccMnc] ?: @"310410";
        _mcc = _mccMnc.length >= 3 ? [_mccMnc substringToIndex:3] : _mccMnc;
        _mnc = _mccMnc.length >= 3 ? [_mccMnc substringFromIndex:3] : @"";
        _carrier = [NSString stringWithUTF8String:c->carrier] ?: @"AT&T";
        _tz = [NSString stringWithUTF8String:c->tz] ?: @"America/New_York";
        _tzUntil = CFAbsoluteTimeGetCurrent() + 15.0;
    }
    return self;
}
@end

static os_unfair_lock gStateLock = OS_UNFAIR_LOCK_INIT;
static CLDRegionState *gState = nil;

static inline CLDRegionState *CLDRegionSnap(void) {
    os_unfair_lock_lock(&gStateLock);
    CLDRegionState *st = gState;
    os_unfair_lock_unlock(&gStateLock);
    return st;
}
static inline BOOL CLDRegionActive(void) {
    CLDRegionState *st = CLDRegionSnap();
    return st && st.enabled && st.cc.length > 0;
}

void CLDRegionRefresh(void) {
    BOOL en = [CLDSettings.shared boolForKey:@"feature.regionSpoof"];
    NSInteger i = [CLDSettings.shared integerForKey:@"region.index"];
    if (i >= kCountryCount && i < kCountryCount + kJokeCount) i = CLDRealIndexForISO(kJokes[i - kCountryCount].iso);
    int idx = (i >= 0 && i < kCountryCount) ? (int)i : 0;
    os_unfair_lock_lock(&gStateLock);
    BOOL same = (gState != nil && gState.enabled == en && gState.index == idx);
    if (!same) {
        gState = [[CLDRegionState alloc] initWithEnabled:en index:idx];
    }
    os_unfair_lock_unlock(&gStateLock);
}

// The language most people in that country post in, sent as content_language so the
// feed ranks local content; the app's UI language is left alone.
static NSString *CLDContentLanguage(NSString *iso) {
    static NSDictionary<NSString *, NSString *> *lang;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        lang = @{ @"us":@"en", @"gb":@"en", @"nl":@"nl", @"de":@"de", @"fr":@"fr", @"es":@"es", @"it":@"it",
                  @"se":@"sv", @"no":@"nb", @"dk":@"da", @"fi":@"fi", @"pl":@"pl", @"cz":@"cs", @"sk":@"sk",
                  @"hu":@"hu", @"ro":@"ro", @"bg":@"bg", @"gr":@"el", @"ua":@"uk", @"md":@"ro", @"lt":@"lt",
                  @"lv":@"lv", @"ee":@"et", @"by":@"ru", @"tr":@"tr", @"kz":@"ru", @"ge":@"ka", @"am":@"hy",
                  @"az":@"az", @"tj":@"ru", @"kg":@"ru", @"ca":@"en", @"mx":@"es", @"br":@"pt", @"ar":@"es",
                  @"cl":@"es", @"co":@"es", @"pe":@"es", @"au":@"en", @"nz":@"en", @"jp":@"ja", @"kr":@"ko",
                  @"cn":@"zh", @"in":@"hi", @"id":@"id", @"vn":@"vi", @"th":@"th", @"ph":@"en", @"my":@"ms",
                  @"sg":@"en", @"pk":@"ur", @"bd":@"bn", @"ae":@"ar", @"sa":@"ar", @"il":@"he", @"eg":@"ar",
                  @"za":@"en", @"ng":@"en" };
    });
    return lang[iso];
}

// MARK: - Common request-parameter rewriting

// Build a region-patched COPY. Never mutate TikTok's shared common-params dict in
// place — it is cached and reused by feed/media, and leaking patched values into
// that cache makes later logins/requests run on stale state.
static void CLDRewriteParams(NSMutableDictionary *params) {
    CLDRegionState *st = CLDRegionSnap();
    if (!st || !st.enabled || !st.cc.length || !params) return;
    NSString *cc = st.cc;  // e.g. "US"

    // Carrier/network region fields — injected even when absent. The account-level keys
    // (account_region/user_region/home_region/device_region) are NEVER rewritten:
    // the reference's source excludes them with an explicit warning that overwriting those
    // breaks profile loading / authentication (mgtRewriteParams, "NEVER overwrite").
    // 0.32 tried rewriting them for session consistency — profile tabs stayed broken,
    // matching the reference's note. Auth/security/device endpoints never get here anyway
    // (CLDSpoofRequest never-list).
    static NSArray *mandatory;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        mandatory = @[ @"carrier_region", @"carrier_region1", @"sys_region",
                       @"sim_region", @"region", @"residence", @"op_region",
                       @"current_region", @"network_sim_region", @"system_region",
                       @"app_region", @"priority_region" ];
    });
    for (NSString *k in mandatory) params[k] = cc;

    // TikTok 48.0.0 uses carrier_region_v2 (3-digit MCC, e.g. "310" for US, "401" for KZ) as its
    // primary SIM region check; leaking the real SIM MCC overrides region/carrier_region.
    if (st.mcc.length)    params[@"carrier_region_v2"] = st.mcc;
    if (st.mccMnc.length) params[@"mcc_mnc"] = st.mccMnc;
    if (st.carrier.length && params[@"carrier"]) params[@"carrier"] = st.carrier;
    // Only the CONTENT language (the reference does not send one; ours is a soft ranking
    // signal). `language` / `locale` also pick the server-side UI string pack:
    // overriding them switched TikTok's UI language and left untranslated keys on
    // screen ("accessibilityLabels_tux_icon_…" under comments).
    NSString *lang = CLDContentLanguage(st.iso);
    if (lang) params[@"content_language"] = lang;
    if (st.tz.length) {
        params[@"tz_name"]   = st.tz;
        params[@"tz_offset"] = @([[NSTimeZone timeZoneWithName:st.tz] secondsFromGMT]);
    }

    // Any other *_region key already present gets the same cc, except the 4 account
    // keys above (all of which also end in "_region", hence the guard).
    for (NSString *key in params.allKeys) {
        if ([key isEqualToString:@"account_region"] ||
            [key isEqualToString:@"user_region"] ||
            [key isEqualToString:@"home_region"] ||
            [key isEqualToString:@"device_region"]) continue;
        if ([key hasSuffix:@"_region"]) params[key] = cc;
    }
}

static NSMutableDictionary *CLDPatchedParams(NSDictionary *params) {
    if (!params) return nil;
    NSMutableDictionary *m = [params mutableCopy];
    CLDRewriteParams(m);
    return m;
}

// Which requests carry the chosen region: EVERYTHING except the auth/security/device
// never-list. Two failure modes shaped this:
//  - 0.18 patched every request but had no geo-gate: the session was consistent (server
//    tolerated it) yet content from the account's real region came back flagged and the
//    client hid it («Это видео недоступно», пустые вкладки профиля) — that is what
//    CLDInstallGeoGates clears now.
//  - 0.19–0.31 patched DISCOVERY ONLY (feed/search): one session then sent US-flavoured
//    feed requests and RU-flavoured profile/IM requests — TikTok's risk engine degrades
//    such a session, and profile videos/reposts/favourites plus IM streaks came back
//    empty (owner, 0.31). Those endpoints never carried the patch — the contradiction
//    itself was the problem.
// So: patch consistently everywhere, never on auth/security/device. (the reference ships the
// same shape: patch everything, clear the display flags.)
static BOOL CLDSpoofRequest(id urlish) {
    NSString *u = [urlish isKindOfClass:NSURL.class] ? [(NSURL *)urlish absoluteString]
                : [urlish isKindOfClass:NSString.class] ? urlish : nil;
    if (!u.length) return NO;
    NSRange q = [u rangeOfString:@"?"];
    NSString *path = (q.location == NSNotFound ? u : [u substringToIndex:q.location]).lowercaseString;
    static NSArray<NSString *> *never;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        never = @[ @"/passport/", @"/account/", @"login", @"/captcha", @"verify", @"/sec_",
                   @"risk", @"device_register", @"/service/2/" ];
    });
    for (NSString *k in never) if ([path containsString:k]) return NO;
    return YES;
}

// What gets the region, a few times per launch (paths only, no query), to check the list.
static void CLDRegionNote(id urlish, BOOL spoof) {
    static int n = 0;
    static BOOL announced = NO;
    CLDRegionState *st = CLDRegionSnap();
    if (!spoof || !st || !st.enabled || !st.cc.length) return;
    if (!announced) {
        announced = YES;
        CLDLog(@"region: подмена включена — %@, язык %@, tz %@", st.cc,
               CLDContentLanguage(st.iso) ?: @"-", st.tz);
    }
    if (n >= 10) return;
    NSURL *url = [urlish isKindOfClass:NSURL.class] ? urlish : [urlish isKindOfClass:NSString.class] ? [NSURL URLWithString:urlish] : nil;
    if (!url.path.length) return;
    n++;
    CLDLog(@"region: → подмена %@", url.path);
}

// MARK: - Per-(Class, SEL) block swizzler (superclass/subclass safe, unbounded)

static os_unfair_lock gSwizzleLock = OS_UNFAIR_LOCK_INIT;
static NSMutableSet<NSString *> *gSwizzledKeys = nil;

static void CLDSwizzleBlock(Class cls, SEL sel, id (^makeBlock)(IMP orig)) {
    if (!cls || !sel || !makeBlock) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    NSString *key = [NSString stringWithFormat:@"%p:%s", cls, sel_getName(sel)];
    os_unfair_lock_lock(&gSwizzleLock);
    if (!gSwizzledKeys) gSwizzledKeys = [NSMutableSet set];
    if ([gSwizzledKeys containsObject:key]) {
        os_unfair_lock_unlock(&gSwizzleLock);
        return;
    }
    IMP orig = method_getImplementation(m);
    const char *types = method_getTypeEncoding(m);
    id blk = makeBlock(orig);
    IMP newImp = blk ? imp_implementationWithBlock(blk) : NULL;
    if (newImp) {
        if (!class_addMethod(cls, sel, newImp, types)) {
            method_setImplementation(m, newImp);
        }
        [gSwizzledKeys addObject:key];
    }
    os_unfair_lock_unlock(&gSwizzleLock);
}

static void CLDSwizzle(Class cls, SEL sel, IMP newImp, IMP *origOut) {
    if (!cls || !sel || !newImp) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    NSString *key = [NSString stringWithFormat:@"%p:%s", cls, sel_getName(sel)];
    os_unfair_lock_lock(&gSwizzleLock);
    if (!gSwizzledKeys) gSwizzledKeys = [NSMutableSet set];
    if ([gSwizzledKeys containsObject:key]) {
        os_unfair_lock_unlock(&gSwizzleLock);
        return;
    }
    IMP orig = method_getImplementation(m);
    if (orig == newImp) {
        os_unfair_lock_unlock(&gSwizzleLock);
        return;
    }
    if (origOut && !*origOut) *origOut = orig;
    const char *types = method_getTypeEncoding(m);
    if (!class_addMethod(cls, sel, newImp, types)) {
        method_setImplementation(m, newImp);
    }
    [gSwizzledKeys addObject:key];
    os_unfair_lock_unlock(&gSwizzleLock);
}

// Swizzle a CLASS method: the lookup goes through the metaclass.
static void CLDSwizzleClassMethod(Class cls, SEL sel, IMP newImp, IMP *origOut) {
    if (!cls || !sel) return;
    CLDSwizzle(object_getClass(cls), sel, newImp, origOut);
}

// MARK: - Geo display gates
static void CLDInstallGeoGates(void) {
    struct { const char *cls; const char *sel; BOOL takesArg; BOOL classMethod; const char *what; } gates[] = {
        { "AWEAwemeStatusModel", "isProhibited",        NO,  NO,  "isProhibited (видео)" },
        { "AWEAwemeStatusModel", "isGeoBlocked",        NO,  NO,  "isGeoBlocked (статус)" },
        { "AWEAwemeModel",       "isProhibited",        NO,  NO,  "isProhibited (модель)" },
        { "AWEAwemeModel",       "isGeoBlocked",        NO,  NO,  "isGeoBlocked (модель)" },
        { "AWEUserModel",        "isGeoBlockedProfile", NO,  NO,  "isGeoBlockedProfile (профиль)" },
        { "AWEUserDetailHelper", "isGeoBlocked:",       YES, YES, "+isGeoBlocked: (профиль)" },
    };
    for (NSUInteger i = 0; i < sizeof(gates) / sizeof(gates[0]); i++) {
        Class cls = NSClassFromString(@(gates[i].cls));
        if (!cls) continue;
        SEL sel = NSSelectorFromString(@(gates[i].sel));
        Class target = gates[i].classMethod ? object_getClass(cls) : cls;
        if (!class_getInstanceMethod(target, sel)) continue;
        if (gates[i].takesArg) {
            CLDSwizzleBlock(target, sel, ^id(IMP orig) {
                return ^BOOL(id selfObj, id arg) {
                    if (CLDRegionActive()) return NO;
                    return orig ? ((BOOL (*)(id, SEL, id))orig)(selfObj, sel, arg) : NO;
                };
            });
        } else {
            CLDSwizzleBlock(target, sel, ^id(IMP orig) {
                return ^BOOL(id selfObj) {
                    if (CLDRegionActive()) return NO;
                    return orig ? ((BOOL (*)(id, SEL))orig)(selfObj, sel) : NO;
                };
            });
        }
        CLDLog(@"region: гео-гейт установлен — %@", @(gates[i].what));
    }
}

// MARK: - PNS region headers + BDRegion (the reference parity, 0.33)
static IMP gOrigPNSHeaders = NULL, gOrigPNSHeaderForKey = NULL, gOrigPNSHeadersForKeys = NULL;

static NSDictionary *cld_pnsHeaders(id self, SEL _cmd) {
    NSDictionary *res = gOrigPNSHeaders ? ((NSDictionary *(*)(id, SEL))gOrigPNSHeaders)(self, _cmd) : nil;
    CLDRegionState *st = CLDRegionSnap();
    if (!st || !st.enabled || !st.cc.length) return res;
    NSMutableDictionary *m = [res mutableCopy] ?: [NSMutableDictionary dictionary];
    m[@"rpc-persist-pns-region-1"] = st.cc;
    m[@"rpc-persist-pns-region-2"] = st.cc;
    m[@"rpc-persist-pns-region-3"] = st.cc;
    m[@"rpc-persist-pyxis-policy-1"] = @"0";
    m[@"rpc-persist-pyxis-policy-v-tnc"] = @"0";
    return [m copy];
}
static id cld_pnsHeaderForKey(id self, SEL _cmd, NSString *key) {
    CLDRegionState *st = CLDRegionSnap();
    if (st && st.enabled && st.cc.length && [key isKindOfClass:NSString.class]) {
        if ([key hasPrefix:@"rpc-persist-pns-region"]) return st.cc;
        if ([key hasPrefix:@"rpc-persist-pyxis-policy"]) return @"0";
    }
    return gOrigPNSHeaderForKey ? ((id (*)(id, SEL, id))gOrigPNSHeaderForKey)(self, _cmd, key) : nil;
}
static NSDictionary *cld_pnsHeadersForKeys(id self, SEL _cmd, NSArray *keys) {
    NSDictionary *res = gOrigPNSHeadersForKeys ? ((NSDictionary *(*)(id, SEL, id))gOrigPNSHeadersForKeys)(self, _cmd, keys) : nil;
    CLDRegionState *st = CLDRegionSnap();
    if (!st || !st.enabled || !st.cc.length) return res;
    NSMutableDictionary *m = [res mutableCopy] ?: [NSMutableDictionary dictionary];
    for (NSString *k in keys) {
        if (![k isKindOfClass:NSString.class]) continue;
        if ([(NSString *)k hasPrefix:@"rpc-persist-pns-region"]) m[k] = st.cc;
        else if ([(NSString *)k hasPrefix:@"rpc-persist-pyxis-policy"]) m[k] = @"0";
    }
    return [m copy];
}

static void CLDInstallChannelHooks(void) {
    Class pnsService = NSClassFromString(@"_TtC12PNSRegionSDK20PNSRegionServiceImpl");
    if ([pnsService instancesRespondToSelector:NSSelectorFromString(@"getTTNetHeaders")])
        CLDSwizzle(pnsService, NSSelectorFromString(@"getTTNetHeaders"), (IMP)cld_pnsHeaders, &gOrigPNSHeaders);
    Class pnsPrivacy = NSClassFromString(@"_TtC12PNSRegionSDK25PNSPrivacyDataServiceImpl");
    SEL sOne = NSSelectorFromString(@"getHeaderWithKey:");
    if ([pnsPrivacy instancesRespondToSelector:sOne])
        CLDSwizzle(pnsPrivacy, sOne, (IMP)cld_pnsHeaderForKey, &gOrigPNSHeaderForKey);
    SEL sMulti = NSSelectorFromString(@"getHeadersWithKeys:");
    if ([pnsPrivacy instancesRespondToSelector:sMulti])
        CLDSwizzle(pnsPrivacy, sMulti, (IMP)cld_pnsHeadersForKeys, &gOrigPNSHeadersForKeys);

    for (NSString *n in @[ @"BDRegionDataCollector", @"BDRegionManager", @"TTKRegionManager", @"AWERegionManager" ]) {
        Class cls = NSClassFromString(n);
        if (!cls) continue;
        SEL sDict = NSSelectorFromString(@"_deviceRegionParamsDict");
        if ([cls instancesRespondToSelector:sDict]) {
            CLDSwizzleBlock(cls, sDict, ^id(IMP orig) {
                return ^NSDictionary *(id selfObj) {
                    NSDictionary *res = orig ? ((NSDictionary *(*)(id, SEL))orig)(selfObj, sDict) : nil;
                    CLDRegionState *st = CLDRegionSnap();
                    if (!st || !st.enabled || !st.cc.length) return res;
                    NSMutableDictionary *m = [res mutableCopy] ?: [NSMutableDictionary dictionary];
                    for (NSString *k in @[ @"carrier_region", @"sys_region", @"sim_region", @"network_sim_region",
                                           @"current_region", @"region", @"priority_region" ])
                        m[k] = st.cc;
                    if (st.mcc.length) m[@"carrier_region_v2"] = st.mcc;
                    return [m copy];
                };
            });
        }
        for (NSString *selName in @[ @"countryCode", @"regionCode", @"country", @"region", @"currentRegion", @"simRegion", @"sysRegion", @"carrierRegion" ]) {
            SEL s = NSSelectorFromString(selName);
            if ([cls instancesRespondToSelector:s]) {
                CLDSwizzleBlock(cls, s, ^id(IMP orig) {
                    return ^NSString *(id selfObj) {
                        CLDRegionState *st = CLDRegionSnap();
                        if (st && st.enabled && st.cc.length) return st.cc;
                        return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, s) : nil;
                    };
                });
            }
            if ([cls respondsToSelector:s]) {
                CLDSwizzleBlock(object_getClass(cls), s, ^id(IMP orig) {
                    return ^NSString *(id selfObj) {
                        CLDRegionState *st = CLDRegionSnap();
                        if (st && st.enabled && st.cc.length) return st.cc;
                        return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, s) : nil;
                    };
                });
            }
        }
    }
    CLDLog(@"region: PNS/BDRegion каналы установлены");
}

// MARK: - CTCarrier & CTTelephonyNetworkInfo (4G / Dual-SIM / eSIM safe)
static void CLDSwizzleCarrierClass(Class cls) {
    if (!cls) return;
    SEL sMCC = NSSelectorFromString(@"mobileCountryCode");
    SEL sMNC = NSSelectorFromString(@"mobileNetworkCode");
    SEL sISO = NSSelectorFromString(@"isoCountryCode");
    SEL sCar = NSSelectorFromString(@"carrierName");
    CLDSwizzleBlock(cls, sMCC, ^id(IMP orig) {
        return ^NSString *(id selfObj) {
            CLDRegionState *st = CLDRegionSnap();
            if (st && st.enabled && st.mcc.length) return st.mcc;
            return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, sMCC) : nil;
        };
    });
    CLDSwizzleBlock(cls, sMNC, ^id(IMP orig) {
        return ^NSString *(id selfObj) {
            CLDRegionState *st = CLDRegionSnap();
            if (st && st.enabled && st.mnc.length) return st.mnc;
            return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, sMNC) : nil;
        };
    });
    CLDSwizzleBlock(cls, sISO, ^id(IMP orig) {
        return ^NSString *(id selfObj) {
            CLDRegionState *st = CLDRegionSnap();
            if (st && st.enabled && st.iso.length) return st.iso;
            return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, sISO) : nil;
        };
    });
    CLDSwizzleBlock(cls, sCar, ^id(IMP orig) {
        return ^NSString *(id selfObj) {
            CLDRegionState *st = CLDRegionSnap();
            if (st && st.enabled && st.carrier.length) return st.carrier;
            return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, sCar) : nil;
        };
    });
}

static void CLDInstallCarrierHook(void) {
    Class cls = NSClassFromString(@"CTCarrier");
    if (cls) CLDSwizzleCarrierClass(cls);
    Class netInfo = NSClassFromString(@"CTTelephonyNetworkInfo");
    if (netInfo) {
        SEL sSub = NSSelectorFromString(@"subscriberCellularProvider");
        CLDSwizzleBlock(netInfo, sSub, ^id(IMP orig) {
            return ^id(id selfObj) {
                id c = orig ? ((id (*)(id, SEL))orig)(selfObj, sSub) : nil;
                if (c) CLDSwizzleCarrierClass(object_getClass(c));
                else if (CLDRegionActive()) {
                    Class cc = NSClassFromString(@"CTCarrier");
                    if (cc) { c = [cc new]; CLDSwizzleCarrierClass(cc); }
                }
                return c;
            };
        });
        SEL sAll = NSSelectorFromString(@"serviceSubscriberCellularProviders");
        CLDSwizzleBlock(netInfo, sAll, ^id(IMP orig) {
            return ^NSDictionary *(id selfObj) {
                NSDictionary *d = orig ? ((NSDictionary *(*)(id, SEL))orig)(selfObj, sAll) : nil;
                if ([d isKindOfClass:NSDictionary.class] && d.count) {
                    for (id c in d.allValues) if (c) CLDSwizzleCarrierClass(object_getClass(c));
                    return d;
                }
                if (CLDRegionActive()) {
                    Class cc = NSClassFromString(@"CTCarrier");
                    if (cc) {
                        CLDSwizzleCarrierClass(cc);
                        id fake = [cc new];
                        if (fake) return @{ @"0000000100000001": fake };
                    }
                }
                return d;
            };
        });
    }
    CLDLog(@"region: CTCarrier + CTTelephonyNetworkInfo установлены (4G/eSIM)");
}

// MARK: - NSTimeZone + NSLocale (preserves +systemLocale and explicit NSLocale instances)
static NSTimeZone *cld_regionTZ(CLDRegionState *st) {
    static NSTimeZone *cachedTZ = nil;
    static NSString *cachedName = nil;
    NSString *want = st.tz.length ? st.tz : @"Asia/Almaty";
    @synchronized(NSTimeZone.class) {
        if (!cachedTZ || ![cachedName isEqualToString:want]) {
            cachedName = [want copy];
            cachedTZ = [NSTimeZone timeZoneWithName:want] ?: [NSTimeZone timeZoneWithName:@"Asia/Almaty"];
        }
        return cachedTZ;
    }
}
static inline BOOL CLDTZSpoofNow(CLDRegionState *st) {
    return st && st.enabled && st.cc.length > 0 && CFAbsoluteTimeGetCurrent() < st.tzUntil;
}

static NSString *cld_baseLangCode(void) {
    static NSString *lang = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *first = NSLocale.preferredLanguages.firstObject;
        NSArray *parts = [first componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]];
        lang = ([parts.firstObject length] >= 2) ? [parts.firstObject lowercaseString] : @"ru";
    });
    return lang ?: @"ru";
}

static NSLocale *gRealCurLocale = nil;
static NSLocale *gRealAutoLocale = nil;
static NSLocale *gCachedSpoofLocale = nil;

static NSLocale *cld_regionLocale(CLDRegionState *st) {
    static NSString *cachedID = nil;
    NSString *wantID = [NSString stringWithFormat:@"%@_%@", cld_baseLangCode(), st.cc.length ? st.cc : @"KZ"];
    @synchronized(NSLocale.class) {
        if (!gCachedSpoofLocale || ![cachedID isEqualToString:wantID]) {
            cachedID = [wantID copy];
            gCachedSpoofLocale = [[NSLocale alloc] initWithLocaleIdentifier:wantID];
        }
        return gCachedSpoofLocale;
    }
}

static BOOL CLDShouldSpoofLocaleInstance(id selfObj) {
    if (!selfObj) return NO;
    @synchronized(NSLocale.class) {
        if (selfObj == gCachedSpoofLocale || selfObj == gRealCurLocale || selfObj == gRealAutoLocale) return YES;
    }
    NSString *cn = NSStringFromClass(object_getClass(selfObj));
    return [cn containsString:@"AutoUpdating"];
}

static void CLDInstallTZLocaleHooks(void) {
    // Grab real runtime instances BEFORE swizzling class getters (never touch +systemLocale).
    gRealCurLocale = NSLocale.currentLocale;
    gRealAutoLocale = NSLocale.autoupdatingCurrentLocale;
    (void)cld_baseLangCode();

    Class tz = NSTimeZone.class;
    SEL sSysTZ = NSSelectorFromString(@"systemTimeZone");
    CLDSwizzleBlock(object_getClass(tz), sSysTZ, ^id(IMP orig) {
        return ^NSTimeZone *(id selfObj) {
            CLDRegionState *st = CLDRegionSnap();
            if (CLDTZSpoofNow(st)) return cld_regionTZ(st);
            return orig ? ((NSTimeZone *(*)(id, SEL))orig)(selfObj, sSysTZ) : nil;
        };
    });
    SEL sLocTZ = NSSelectorFromString(@"localTimeZone");
    CLDSwizzleBlock(object_getClass(tz), sLocTZ, ^id(IMP orig) {
        return ^NSTimeZone *(id selfObj) {
            CLDRegionState *st = CLDRegionSnap();
            if (CLDTZSpoofNow(st)) return cld_regionTZ(st);
            return orig ? ((NSTimeZone *(*)(id, SEL))orig)(selfObj, sLocTZ) : nil;
        };
    });
    SEL sTZName = NSSelectorFromString(@"name");
    if ([tz instancesRespondToSelector:sTZName]) {
        CLDSwizzleBlock(tz, sTZName, ^id(IMP orig) {
            return ^NSString *(id selfObj) {
                CLDRegionState *st = CLDRegionSnap();
                if (CLDTZSpoofNow(st) && selfObj == (id)cld_regionTZ(st)) return st.tz;
                return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, sTZName) : nil;
            };
        });
    }

    Class loc = NSLocale.class;
    SEL sCurLoc = NSSelectorFromString(@"currentLocale");
    CLDSwizzleBlock(object_getClass(loc), sCurLoc, ^id(IMP orig) {
        return ^NSLocale *(id selfObj) {
            CLDRegionState *st = CLDRegionSnap();
            if (st && st.enabled && st.cc.length) return cld_regionLocale(st);
            return orig ? ((NSLocale *(*)(id, SEL))orig)(selfObj, sCurLoc) : nil;
        };
    });
    SEL sAutoLoc = NSSelectorFromString(@"autoupdatingCurrentLocale");
    CLDSwizzleBlock(object_getClass(loc), sAutoLoc, ^id(IMP orig) {
        return ^NSLocale *(id selfObj) {
            CLDRegionState *st = CLDRegionSnap();
            if (st && st.enabled && st.cc.length) return cld_regionLocale(st);
            return orig ? ((NSLocale *(*)(id, SEL))orig)(selfObj, sAutoLoc) : nil;
        };
    });

    // Only spoof countryCode/regionCode/localeIdentifier/objectForKey: on current/autoupdating/region
    // locale instances, leaving explicit locales like en_US_POSIX and display locales untouched.
    NSMutableSet<Class> *locClasses = [NSMutableSet setWithObject:loc];
    if (gRealCurLocale)  [locClasses addObject:object_getClass(gRealCurLocale)];
    if (gRealAutoLocale) [locClasses addObject:object_getClass(gRealAutoLocale)];
    for (NSString *cn in @[@"__NSCFLocale", @"_NSSwiftLocale"]) {
        Class c = NSClassFromString(cn);
        if (c) [locClasses addObject:c];
    }
    SEL sCC = NSSelectorFromString(@"countryCode");
    SEL sRC = NSSelectorFromString(@"regionCode");
    SEL sID = NSSelectorFromString(@"localeIdentifier");
    SEL sObj = @selector(objectForKey:);
    for (Class c in locClasses) {
        if (class_getInstanceMethod(c, sCC)) {
            CLDSwizzleBlock(c, sCC, ^id(IMP orig) {
                return ^NSString *(id selfObj) {
                    CLDRegionState *st = CLDRegionSnap();
                    if (st && st.enabled && st.cc.length && CLDShouldSpoofLocaleInstance(selfObj)) return st.cc;
                    return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, sCC) : nil;
                };
            });
        }
        if (class_getInstanceMethod(c, sRC)) {
            CLDSwizzleBlock(c, sRC, ^id(IMP orig) {
                return ^NSString *(id selfObj) {
                    CLDRegionState *st = CLDRegionSnap();
                    if (st && st.enabled && st.cc.length && CLDShouldSpoofLocaleInstance(selfObj)) return st.cc;
                    return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, sRC) : nil;
                };
            });
        }
        if (class_getInstanceMethod(c, sID)) {
            CLDSwizzleBlock(c, sID, ^id(IMP orig) {
                return ^NSString *(id selfObj) {
                    CLDRegionState *st = CLDRegionSnap();
                    if (st && st.enabled && st.cc.length && CLDShouldSpoofLocaleInstance(selfObj)) {
                        return [NSString stringWithFormat:@"%@_%@", cld_baseLangCode(), st.cc];
                    }
                    return orig ? ((NSString *(*)(id, SEL))orig)(selfObj, sID) : nil;
                };
            });
        }
        if (class_getInstanceMethod(c, sObj)) {
            CLDSwizzleBlock(c, sObj, ^id(IMP orig) {
                return ^id(id selfObj, id key) {
                    CLDRegionState *st = CLDRegionSnap();
                    if (st && st.enabled && st.cc.length && CLDShouldSpoofLocaleInstance(selfObj) &&
                        ([key isEqual:NSLocaleCountryCode] || ([key isKindOfClass:NSString.class] && [(NSString *)key isEqualToString:@"kCFLocaleCountryCodeKey"]))) {
                        return st.cc;
                    }
                    return orig ? ((id (*)(id, SEL, id))orig)(selfObj, sObj, key) : nil;
                };
            });
        }
    }
    CLDLog(@"region: NSTimeZone/NSLocale (+ кластер __NSCFLocale) установлены");
}

// MARK: - Profile list diagnostics (0.36, region-gated)
// Count what the server actually delivers to the profile tabs: paginated lists
// (profile videos/reposts) parse into AWEAwemeResponseModel (maxCursor/hasMore),
// playlists into AWEAwemeMultiResponseModel (with the server's filteredReason),
// favorites into AWEFavoriteAwemeListResponseModel. Logged per GETTER read — nil
// included, that is the empty case. Gated on the spoof; first 20 reads per launch.
static IMP gOrigMultiList = NULL, gOrigFavList = NULL, gOrigPostList = NULL;
static void CLDNoteProfileList(NSString *what, NSArray *list, NSNumber *reason) {
    static int n = 0;
    if (n >= 20) return;
    n++;
    CLDLog(@"region: %@ — %lu items, filteredReason=%@", what,
           (unsigned long)(list.count), reason ?: @"-");
}
static NSArray *cld_postAwemeList(id self, SEL _cmd) {
    NSArray *l = gOrigPostList ? ((NSArray *(*)(id, SEL))gOrigPostList)(self, _cmd) : nil;
    if (CLDRegionActive()) {
        CLDNoteProfileList(@"профиль (видео/репосты)", l, nil);
        static int n = 0;   // what did the server's list actually parse into?
        if (n < 3 && l.count) {
            n++;
            NSMutableArray *kinds = [NSMutableArray array];
            for (id e in l) {
                if (kinds.count >= 3) break;
                [kinds addObject:NSStringFromClass(object_getClass(e))];
            }
            CLDLog(@"region: элементы списка: %@", [kinds componentsJoinedByString:@", "]);
        }
    }
    return l;
}
static NSArray *cld_multiAwemeList(id self, SEL _cmd) {
    NSArray *l = gOrigMultiList ? ((NSArray *(*)(id, SEL))gOrigMultiList)(self, _cmd) : nil;
    if (CLDRegionActive()) {
        NSNumber *reason = nil;
        @try { id v = [(id)self valueForKey:@"filteredReason"]; if ([v isKindOfClass:NSNumber.class]) reason = v; }
        @catch (__unused NSException *e) {}
        CLDNoteProfileList(@"multi-список", l, reason);
    }
    return l;
}
static NSArray *cld_favAwemeList(id self, SEL _cmd) {
    NSArray *l = gOrigFavList ? ((NSArray *(*)(id, SEL))gOrigFavList)(self, _cmd) : nil;
    if (CLDRegionActive()) CLDNoteProfileList(@"избранное", l, nil);
    return l;
}

static __attribute__((unused)) void CLDInstallListDiagnostics(void) {
    SEL sList = NSSelectorFromString(@"awemeList");
    Class post = NSClassFromString(@"AWEAwemeResponseModel");   // getter only — the setter is the ad hook's
    if ([post instancesRespondToSelector:sList])
        CLDSwizzle(post, sList, (IMP)cld_postAwemeList, &gOrigPostList);
    Class multi = NSClassFromString(@"AWEAwemeMultiResponseModel");
    if ([multi instancesRespondToSelector:sList])
        CLDSwizzle(multi, sList, (IMP)cld_multiAwemeList, &gOrigMultiList);
    Class fav = NSClassFromString(@"AWEFavoriteAwemeListResponseModel");
    if ([fav instancesRespondToSelector:sList])
        CLDSwizzle(fav, sList, (IMP)cld_favAwemeList, &gOrigFavList);
}

// MARK: - Model region fields (0.38) — the actual cross-border fix
// Owner's log (0.36.3) caught the real mechanism: the server delivers the FULL profile
// lists (16 items, valid AWEAwemeModel objects) and TikTok's own posts pipeline drops
// every one with filterReasons "ru_cross_border_block&ru_watch_video" — its cross-border
// policy compares each video's/author's region (a server-side fact inside the response,
// "RU" for the owner's circle) against the session region ("UA" under the spoof) and
// deletes the mismatches client-side. Same display-gate class as the geo-gates: report
// the chosen country from these in-memory model getters while the spoof is on, so the
// policy sees a same-region session. Toggle off — original values.
static IMP gOrigAwemeRegion = NULL, gOrigUserRegion = NULL, gOrigUserAccountRegion = NULL, gOrigPassportRegion = NULL;
static NSString *cld_awemeRegion(id self, SEL _cmd) {
    CLDRegionState *st = CLDRegionSnap();
    if (st && st.enabled && st.cc.length) return st.cc;
    return gOrigAwemeRegion ? ((NSString *(*)(id, SEL))gOrigAwemeRegion)(self, _cmd) : nil;
}
static NSString *cld_userRegion(id self, SEL _cmd) {
    CLDRegionState *st = CLDRegionSnap();
    if (st && st.enabled && st.cc.length) return st.cc;
    return gOrigUserRegion ? ((NSString *(*)(id, SEL))gOrigUserRegion)(self, _cmd) : nil;
}
static NSString *cld_userAccountRegion(id self, SEL _cmd) {
    CLDRegionState *st = CLDRegionSnap();
    if (st && st.enabled && st.cc.length) return st.cc;
    return gOrigUserAccountRegion ? ((NSString *(*)(id, SEL))gOrigUserAccountRegion)(self, _cmd) : nil;
}
static NSString *cld_passportRegion(id self, SEL _cmd) {
    CLDRegionState *st = CLDRegionSnap();
    if (st && st.enabled && st.cc.length) return st.cc;
    return gOrigPassportRegion ? ((NSString *(*)(id, SEL))gOrigPassportRegion)(self, _cmd) : nil;
}
// The post's own country, past our getter (CLDVideoMeta: date / region shows the real one).
NSString *CLDRegionRealAwemeRegion(id aweme) {
    if (!aweme) return nil;
    @try {
        Class awemeCls = NSClassFromString(@"AWEAwemeModel");
        if (gOrigAwemeRegion && awemeCls && [aweme isKindOfClass:awemeCls])
            return ((NSString *(*)(id, SEL))gOrigAwemeRegion)(aweme, NSSelectorFromString(@"region"));
        return CLDSafeKV(aweme, @"region");
    } @catch (__unused NSException *e) { return nil; }
}
static void CLDInstallModelRegionHooks(void) {
    Class aweme = NSClassFromString(@"AWEAwemeModel");
    if ([aweme instancesRespondToSelector:NSSelectorFromString(@"region")])
        CLDSwizzle(aweme, NSSelectorFromString(@"region"), (IMP)cld_awemeRegion, &gOrigAwemeRegion);
    Class user = NSClassFromString(@"AWEUserModel");
    if ([user instancesRespondToSelector:NSSelectorFromString(@"region")])
        CLDSwizzle(user, NSSelectorFromString(@"region"), (IMP)cld_userRegion, &gOrigUserRegion);
    if ([user instancesRespondToSelector:NSSelectorFromString(@"accountRegion")])
        CLDSwizzle(user, NSSelectorFromString(@"accountRegion"), (IMP)cld_userAccountRegion, &gOrigUserAccountRegion);
    if ([user instancesRespondToSelector:NSSelectorFromString(@"passport_region")])
        CLDSwizzle(user, NSSelectorFromString(@"passport_region"), (IMP)cld_passportRegion, &gOrigPassportRegion);
    CLDLog(@"region: поля региона моделей подменены (cross-border фикс)");
}

// MARK: - the reference parity completion (0.39): common-params providers, install/upload
// params, reachability, pyxis headers.
// The decisive missing channel: AWENetworkCommonParamUtilites/NonSensitive  +commonParams
// / -commonParams serve TikTok's CACHED common params to its own logic OUTSIDE the request
// pipeline (pickCommonParams) — the cross-border policy could read the real region there.
// the reference rewrites all of them; we do now too. Reachability: ByteDance probes
// mon/frontier.tiktokv.com, which are throttled in RU, so TikTok cancels requests as
// "No internet" — the reference forces reachable; ported per the owner's full-parity direction.
// pyxis-policy headers are zeroed like the reference does (content-availability policy ack, not a
// security check — same family as the geo-gates).
static NSDictionary *cld_rewriteCopy(NSDictionary *res) {
    if (!CLDRegionActive() || ![res isKindOfClass:NSDictionary.class]) return res;
    NSMutableDictionary *m = [res mutableCopy];
    CLDRewriteParams(m);
    return [m copy];
}
static IMP gOrigCommonParamsC1 = NULL, gOrigCommonParamsI1 = NULL, gOrigCommonParamsC2 = NULL, gOrigCommonParamsI2 = NULL;
static NSDictionary *cld_commonParamsC1(id self, SEL _cmd) {
    NSDictionary *res = gOrigCommonParamsC1 ? ((NSDictionary *(*)(id, SEL))gOrigCommonParamsC1)(self, _cmd) : nil;
    return cld_rewriteCopy(res);
}
static NSDictionary *cld_commonParamsI1(id self, SEL _cmd) {
    NSDictionary *res = gOrigCommonParamsI1 ? ((NSDictionary *(*)(id, SEL))gOrigCommonParamsI1)(self, _cmd) : nil;
    return cld_rewriteCopy(res);
}
static NSDictionary *cld_commonParamsC2(id self, SEL _cmd) {
    NSDictionary *res = gOrigCommonParamsC2 ? ((NSDictionary *(*)(id, SEL))gOrigCommonParamsC2)(self, _cmd) : nil;
    return cld_rewriteCopy(res);
}
static NSDictionary *cld_commonParamsI2(id self, SEL _cmd) {
    NSDictionary *res = gOrigCommonParamsI2 ? ((NSDictionary *(*)(id, SEL))gOrigCommonParamsI2)(self, _cmd) : nil;
    return cld_rewriteCopy(res);
}
static IMP gOrigCustomedParam = NULL;
static id cld_customedParam(id self, SEL _cmd, id arg) {
    id res = gOrigCustomedParam ? ((id (*)(id, SEL, id))gOrigCustomedParam)(self, _cmd, arg) : nil;
    return [res isKindOfClass:NSDictionary.class] ? cld_rewriteCopy(res) : res;
}
static void CLDInstallParityHooks(void) {
    // commonParams on both cached-params providers, class + instance
    NSArray *providers = @[ @"AWENetworkCommonParamUtilites", @"AWENetworkCommonParamNonSensitive" ];
    SEL sCommon = NSSelectorFromString(@"commonParams");
    for (NSUInteger i = 0; i < providers.count; i++) {
        Class cls = NSClassFromString(providers[i]);
        if (!cls) continue;
        IMP cImp = (IMP)(i == 0 ? cld_commonParamsC1 : cld_commonParamsC2);
        IMP iImp = (IMP)(i == 0 ? cld_commonParamsI1 : cld_commonParamsI2);
        IMP *cOrig = (i == 0 ? &gOrigCommonParamsC1 : &gOrigCommonParamsC2);
        IMP *iOrig = (i == 0 ? &gOrigCommonParamsI1 : &gOrigCommonParamsI2);
        if ([cls respondsToSelector:sCommon]) CLDSwizzleClassMethod(cls, sCommon, cImp, cOrig);
        if ([cls instancesRespondToSelector:sCommon]) CLDSwizzle(cls, sCommon, iImp, iOrig);
    }
    // upload custom params
    Class upload = NSClassFromString(@"TTKBDUploadClientService");
    SEL sCust = NSSelectorFromString(@"p_customedParameter:");
    if ([upload instancesRespondToSelector:sCust]) CLDSwizzle(upload, sCust, (IMP)cld_customedParam, &gOrigCustomedParam);
    // reachability: per-(class/metaclass, selector) closures so each manager calls its OWN original IMP!
    SEL sR = NSSelectorFromString(@"isReachable");
    SEL sC = NSSelectorFromString(@"isNetworkConnected");
    SEL sS = NSSelectorFromString(@"currentReachabilityStatus");
    for (NSString *n in @[ @"TTReachability", @"BDNetworkReachabilityManager", @"AWENetworkReachabilityManager",
                           @"AFNetworkReachabilityManager", @"TTNetReachability" ]) {
        Class cls = NSClassFromString(n);
        if (!cls) continue;
        Class targets[2] = { cls, object_getClass(cls) };
        for (int ti = 0; ti < 2; ti++) {
            Class t = targets[ti];
            if (class_getInstanceMethod(t, sR)) {
                CLDSwizzleBlock(t, sR, ^id(IMP orig) {
                    return ^BOOL(id selfObj) {
                        if (CLDRegionActive()) return YES;
                        return orig ? ((BOOL (*)(id, SEL))orig)(selfObj, sR) : YES;
                    };
                });
            }
            if (class_getInstanceMethod(t, sC)) {
                CLDSwizzleBlock(t, sC, ^id(IMP orig) {
                    return ^BOOL(id selfObj) {
                        if (CLDRegionActive()) return YES;
                        return orig ? ((BOOL (*)(id, SEL))orig)(selfObj, sC) : YES;
                    };
                });
            }
            if (class_getInstanceMethod(t, sS)) {
                CLDSwizzleBlock(t, sS, ^id(IMP orig) {
                    return ^NSInteger(id selfObj) {
                        NSInteger st = orig ? ((NSInteger (*)(id, SEL))orig)(selfObj, sS) : 2;
                        if (!CLDRegionActive()) return st;
                        return (st <= 0 || st > 10) ? 2 : st;
                    };
                });
            }
        }
    }
    CLDLog(@"region: commonParams/reachability каналы установлены (closures)");
}

// MARK: - Profile posts filter pipeline (0.36.2 diagnostics)
// 0.36.1 proved the SERVER delivers 16 items for profile videos/reposts while the UI
// shows an empty tab — so TikTok's own AWEUserPostsDataManager drops them client-side.
// Its pipeline: filteredAwemes: / filterInvalidEntries: / calculateFilteredDataSource,
// with a filterReasons dict recording why each item died. Log every stage in and out.
static IMP gOrigFilteredAwemes = NULL, gOrigFilterInvalid = NULL, gOrigCalcFiltered = NULL;
static IMP gOrigListSetDataSource = NULL;
static void cld_listSetDataSource(id self, SEL _cmd, NSArray *ds) {
    if (gOrigListSetDataSource) ((void (*)(id, SEL, id))gOrigListSetDataSource)(self, _cmd, ds);
    if (CLDRegionActive() && [self isKindOfClass:NSClassFromString(@"AWEListDataController")]) {
        static int n = 0;
        if (n < 20) {
            n++;
            NSString *kind = NSStringFromClass(object_getClass(self));
            NSString *what = [kind isEqualToString:@"AWEUserPostsDataManager"] ? @"посты" : kind;
            CLDLog(@"region: setDataSource[%@] — %lu items", what, (unsigned long)ds.count);
        }
    }
}
static NSArray *cld_postsFilteredAwemes(id self, SEL _cmd, id arg) {
    NSArray *out = gOrigFilteredAwemes ? ((NSArray *(*)(id, SEL, id))gOrigFilteredAwemes)(self, _cmd, arg) : nil;
    if (CLDRegionActive()) {
        static int n = 0;
        if (n < 8) {
            n++;
            NSArray *origin = nil;
            @try { origin = [(id)self valueForKey:@"originDataSource"]; } @catch (__unused NSException *e) {}
            NSDictionary *reasons = nil;
            @try { reasons = [(id)self valueForKey:@"filterReasons"]; } @catch (__unused NSException *e) {}
            CLDLog(@"region: посты-фильтр: вход %lu → выход %lu, причины %@",
                   (unsigned long)origin.count, (unsigned long)out.count,
                   reasons.count ? [NSString stringWithFormat:@"%@", reasons] : @"-");
        }
    }
    return out;
}
static id cld_postsFilterInvalid(id self, SEL _cmd, id arg) {
    id out = gOrigFilterInvalid ? ((id (*)(id, SEL, id))gOrigFilterInvalid)(self, _cmd, arg) : nil;
    if (CLDRegionActive()) {
        static int n = 0;
        if (n < 8) {
            n++;
            NSArray *outList = [out isKindOfClass:NSArray.class] ? out : nil;
            CLDLog(@"region: filterInvalidEntries → %@ (%lu)", outList ? @"массив" : NSStringFromClass(object_getClass(out)),
                   (unsigned long)outList.count);
        }
    }
    return out;
}
static void cld_postsCalcFiltered(id self, SEL _cmd) {
    if (gOrigCalcFiltered) ((void (*)(id, SEL))gOrigCalcFiltered)(self, _cmd);
    if (CLDRegionActive()) {
        static int n = 0;
        if (n < 8) {
            n++;
            NSArray *origin = nil, *normal = nil;
            NSDictionary *reasons = nil;
            @try { origin = [(id)self valueForKey:@"originDataSource"]; normal = [(id)self valueForKey:@"normalDataSource"]; } @catch (__unused NSException *e) {}
            @try { reasons = [(id)self valueForKey:@"filterReasons"]; } @catch (__unused NSException *e) {}
            CLDLog(@"region: пересчёт фильтра: origin %lu → normal %lu, причины %@", (unsigned long)origin.count,
                   (unsigned long)normal.count, reasons.count ? [NSString stringWithFormat:@"%@", reasons] : @"-");
        }
    }
}
static IMP gOrigBaseCalcFiltered = NULL, gOrigBaseFilteredDS = NULL, gOrigFilterDelete = NULL, gOrigAddNewPosts = NULL, gOrigSetReasons = NULL;
static void cld_baseCalcFiltered(id self, SEL _cmd) {
    if (gOrigBaseCalcFiltered) ((void (*)(id, SEL))gOrigBaseCalcFiltered)(self, _cmd);
    if (CLDRegionActive() && [self isKindOfClass:NSClassFromString(@"AWEListDataController")]) {
        static int n = 0;
        if (n < 20) {
            n++;
            NSArray *ds = nil, *fds = nil;
            @try { ds = [(id)self valueForKey:@"dataSource"]; fds = [(id)self valueForKey:@"filteredDataSource"]; } @catch (__unused NSException *e) {}
            if (ds.count != fds.count)
                CLDLog(@"region: базовый фильтр[%@]: %lu → %lu", NSStringFromClass(object_getClass(self)),
                       (unsigned long)ds.count, (unsigned long)fds.count);
        }
    }
}
static NSArray *cld_baseFilteredDS(id self, SEL _cmd) {
    NSArray *out = gOrigBaseFilteredDS ? ((NSArray *(*)(id, SEL))gOrigBaseFilteredDS)(self, _cmd) : nil;
    if (CLDRegionActive()) {
        static int n = 0;
        if (n < 10) {
            n++;
            NSArray *ds = nil;
            @try { ds = [(id)self valueForKey:@"dataSource"]; } @catch (__unused NSException *e) {}
            if (ds.count && out.count < ds.count)
                CLDLog(@"region: filteredDataSource[%@]: %lu → %lu", NSStringFromClass(object_getClass(self)),
                       (unsigned long)ds.count, (unsigned long)out.count);
        }
    }
    return out;
}
static id cld_postsFilterDelete(id self, SEL _cmd, id arg) {
    id out = gOrigFilterDelete ? ((id (*)(id, SEL, id))gOrigFilterDelete)(self, _cmd, arg) : nil;
    if (CLDRegionActive()) {
        static int n = 0;
        if (n < 8) {
            n++;
            NSArray *outList = [out isKindOfClass:NSArray.class] ? out : nil;
            CLDLog(@"region: p_filterDeleteItemsIfNeed → %@", outList ? [NSString stringWithFormat:@"%lu items", (unsigned long)outList.count] : (out ? NSStringFromClass(object_getClass(out)) : @"nil"));
        }
    }
    return out;
}
static void cld_postsAddNew(id self, SEL _cmd, id posts, id ds) {
    if (gOrigAddNewPosts) ((void (*)(id, SEL, id, id))gOrigAddNewPosts)(self, _cmd, posts, ds);
    if (CLDRegionActive()) {
        static int n = 0;
        if (n < 8) {
            n++;
            CLDLog(@"region: addNewPosts — вход %@", [posts isKindOfClass:NSArray.class] ? [NSString stringWithFormat:@"%lu items", (unsigned long)[(NSArray *)posts count]] : NSStringFromClass(object_getClass(posts)));
        }
    }
}
static void cld_postsSetReasons(id self, SEL _cmd, NSDictionary *reasons) {
    if (gOrigSetReasons) ((void (*)(id, SEL, id))gOrigSetReasons)(self, _cmd, reasons);
    if (CLDRegionActive() && reasons.count) {
        static int n = 0;
        if (n < 8) {
            n++;
            NSArray *origin = nil;
            @try { origin = [(id)self valueForKey:@"originDataSource"]; } @catch (__unused NSException *e) {}
            NSArray *first = reasons.allValues.firstObject;
            CLDLog(@"region: setFilterReasons — %lu причин, origin в этот момент %lu, пример: %@",
                   (unsigned long)reasons.count, (unsigned long)origin.count, first);
        }
    }
}
static __attribute__((unused)) void CLDInstallPostsFilterDiagnostics(void) {
    Class cls = NSClassFromString(@"AWEUserPostsDataManager");
    if (!cls) { CLDLog(@"region: AWEUserPostsDataManager — класса нет"); return; }
    SEL s1 = NSSelectorFromString(@"filteredAwemes:");
    if ([cls instancesRespondToSelector:s1]) CLDSwizzle(cls, s1, (IMP)cld_postsFilteredAwemes, &gOrigFilteredAwemes);
    SEL s2 = NSSelectorFromString(@"filterInvalidEntries:");
    if ([cls instancesRespondToSelector:s2]) CLDSwizzle(cls, s2, (IMP)cld_postsFilterInvalid, &gOrigFilterInvalid);
    SEL s3 = NSSelectorFromString(@"calculateFilteredDataSource");
    if ([cls instancesRespondToSelector:s3]) CLDSwizzle(cls, s3, (IMP)cld_postsCalcFiltered, &gOrigCalcFiltered);
    SEL s4 = NSSelectorFromString(@"p_filterDeleteItemsIfNeed:");
    if ([cls instancesRespondToSelector:s4]) CLDSwizzle(cls, s4, (IMP)cld_postsFilterDelete, &gOrigFilterDelete);
    SEL s5 = NSSelectorFromString(@"addNewPosts:toDataSource:");
    if ([cls instancesRespondToSelector:s5]) CLDSwizzle(cls, s5, (IMP)cld_postsAddNew, &gOrigAddNewPosts);
    SEL s6 = NSSelectorFromString(@"setFilterReasons:");
    if ([cls instancesRespondToSelector:s6]) CLDSwizzle(cls, s6, (IMP)cld_postsSetReasons, &gOrigSetReasons);

    // 0.36.3 log: favorites RECEIVED 12 items via setDataSource yet the tab is empty —
    // the cross-border filter also runs in the shared base controller AFTER insertion.
    // Instrument the base pair (dataSource in → filteredDataSource out) for every tab.
    Class base = NSClassFromString(@"AWEListDataController");
    SEL sCalc = NSSelectorFromString(@"calculateFilteredDataSource");
    if ([base instancesRespondToSelector:sCalc]) CLDSwizzle(base, sCalc, (IMP)cld_baseCalcFiltered, &gOrigBaseCalcFiltered);
    SEL sFd = NSSelectorFromString(@"filteredDataSource");
    if ([base instancesRespondToSelector:sFd]) CLDSwizzle(base, sFd, (IMP)cld_baseFilteredDS, &gOrigBaseFilteredDS);

    // Common insertion point of every tab's list controller (posts / favorites / reposts
    // all inherit AWEListDataController): which controller receives how many items.
    SEL sSet = NSSelectorFromString(@"setDataSource:");
    if ([base instancesRespondToSelector:sSet]) CLDSwizzle(base, sSet, (IMP)cld_listSetDataSource, &gOrigListSetDataSource);
}

// MARK: - TikTok 48.0.0 Wire-Level TTNet URL & Header Request Filter
// Swift / C++ feed endpoints (/aweme/v2/feed/, /tiktok/v1/, etc.) often build URL query strings
// outside -pickCommonParams:. Intercepting TTHttpRequest right before TTNet sends it guarantees
// zero RU / 250xx SIM query parameters leak over 4G or Wi-Fi.
static NSURL *CLDRewriteRequestURL(NSURL *u) {
    CLDRegionState *st = CLDRegionSnap();
    if (!u || !st || !st.enabled || !st.cc.length || !CLDSpoofRequest(u)) return nil;
    NSString *query = u.query;
    if (!query.length) return nil;
    NSURLComponents *comp = [NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO];
    NSArray<NSURLQueryItem *> *items = comp.queryItems;
    if (!items.count) return nil;

    static NSSet<NSString *> *protectedKeys;
    static NSSet<NSString *> *regionKeys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        protectedKeys = [NSSet setWithArray:@[@"account_region", @"user_region", @"home_region", @"device_region"]];
        regionKeys = [NSSet setWithArray:@[
            @"carrier_region", @"carrier_region1", @"sys_region", @"sim_region",
            @"region", @"residence", @"op_region", @"current_region",
            @"network_sim_region", @"system_region", @"app_region", @"priority_region"
        ]];
    });

    NSString *cc = st.cc;
    NSString *lang = CLDContentLanguage(st.iso);
    NSString *tzOffset = st.tz.length ? [NSString stringWithFormat:@"%ld", (long)[[NSTimeZone timeZoneWithName:st.tz] secondsFromGMT]] : nil;
    BOOL changed = NO;
    BOOL hasRegion = NO, hasSimRegion = NO, hasCarrierRegion = NO, hasCarrierV2 = NO, hasMcc = NO;
    NSMutableArray<NSURLQueryItem *> *out = [NSMutableArray arrayWithCapacity:items.count + 5];

    for (NSURLQueryItem *it in items) {
        NSString *k = it.name;
        NSString *v = it.value;
        NSString *newVal = v;
        if (k.length && ![protectedKeys containsObject:k]) {
            if ([regionKeys containsObject:k] || [k hasSuffix:@"_region"]) {
                newVal = cc;
                if ([k isEqualToString:@"region"]) hasRegion = YES;
                else if ([k isEqualToString:@"sim_region"]) hasSimRegion = YES;
                else if ([k isEqualToString:@"carrier_region"]) hasCarrierRegion = YES;
            } else if ([k isEqualToString:@"carrier_region_v2"] && st.mcc.length) {
                newVal = st.mcc;
                hasCarrierV2 = YES;
            } else if ([k isEqualToString:@"mcc_mnc"] && st.mccMnc.length) {
                newVal = st.mccMnc;
                hasMcc = YES;
            } else if ([k isEqualToString:@"carrier"] && st.carrier.length) {
                newVal = st.carrier;
            } else if ([k isEqualToString:@"content_language"] && lang.length) {
                newVal = lang;
            } else if ([k isEqualToString:@"tz_name"] && st.tz.length) {
                newVal = st.tz;
            } else if ([k isEqualToString:@"tz_offset"] && tzOffset.length) {
                newVal = tzOffset;
            }
        }
        if (newVal != v && ![newVal isEqualToString:v ?: @""]) {
            changed = YES;
            [out addObject:[NSURLQueryItem queryItemWithName:k value:newVal]];
        } else {
            [out addObject:it];
        }
    }

    NSString *lp = u.path.lowercaseString ?: @"";
    BOOL isFeedOrApi = [lp containsString:@"/feed"] || [lp containsString:@"/aweme/v"] || [lp containsString:@"/tiktok/v"] || [lp containsString:@"/search"] || [lp containsString:@"/discover"];
    if (isFeedOrApi) {
        if (!hasRegion)        { [out addObject:[NSURLQueryItem queryItemWithName:@"region" value:cc]]; changed = YES; }
        if (!hasCarrierRegion) { [out addObject:[NSURLQueryItem queryItemWithName:@"carrier_region" value:cc]]; changed = YES; }
        if (!hasSimRegion)     { [out addObject:[NSURLQueryItem queryItemWithName:@"sim_region" value:cc]]; changed = YES; }
        if (!hasCarrierV2 && st.mcc.length) { [out addObject:[NSURLQueryItem queryItemWithName:@"carrier_region_v2" value:st.mcc]]; changed = YES; }
        if (!hasMcc && st.mccMnc.length)    { [out addObject:[NSURLQueryItem queryItemWithName:@"mcc_mnc" value:st.mccMnc]]; changed = YES; }
    }
    if (!changed) return nil;
    comp.queryItems = out;
    return comp.URL;
}

static void CLDPatchRequestObject(id req) {
    CLDRegionState *st = CLDRegionSnap();
    if (!st || !st.enabled || !st.cc.length || !req) return;
    // TTHttpRequest stores URL as NSString* on TikTok 48.0.0 (whereas NSMutableURLRequest uses NSURL*).
    // Support BOTH NSString* and NSURL* and both URL/setURL: and url/setUrl: selectors!
    SEL getSel = NULL, setSel = NULL;
    if ([req respondsToSelector:@selector(URL)] && [req respondsToSelector:@selector(setURL:)]) {
        getSel = @selector(URL); setSel = @selector(setURL:);
    } else if ([req respondsToSelector:NSSelectorFromString(@"url")] && [req respondsToSelector:NSSelectorFromString(@"setUrl:")]) {
        getSel = NSSelectorFromString(@"url"); setSel = NSSelectorFromString(@"setUrl:");
    }
    id rawURL = getSel ? ((id (*)(id, SEL))objc_msgSend)(req, getSel) : nil;
    NSURL *u = [rawURL isKindOfClass:NSURL.class] ? (NSURL *)rawURL
             : [rawURL isKindOfClass:NSString.class] ? [NSURL URLWithString:(NSString *)rawURL] : nil;
    if (!u || !CLDSpoofRequest(u)) return;
    NSURL *patched = CLDRewriteRequestURL(u);
    if (patched && setSel) {
        id replacement = [rawURL isKindOfClass:NSString.class] ? (id)patched.absoluteString : (id)patched;
        ((void (*)(id, SEL, id))objc_msgSend)(req, setSel, replacement);
        CLDRegionNote(patched, YES);
    }
    SEL sSetHdr = NSSelectorFromString(@"setValue:forHTTPHeaderField:");
    if ([req respondsToSelector:sSetHdr]) {
        NSString *cc = st.cc;
        ((void (*)(id, SEL, id, id))objc_msgSend)(req, sSetHdr, cc, @"rpc-persist-pns-region-1");
        ((void (*)(id, SEL, id, id))objc_msgSend)(req, sSetHdr, cc, @"rpc-persist-pns-region-2");
        ((void (*)(id, SEL, id, id))objc_msgSend)(req, sSetHdr, cc, @"rpc-persist-pns-region-3");
        ((void (*)(id, SEL, id, id))objc_msgSend)(req, sSetHdr, @"0", @"rpc-persist-pyxis-policy-1");
        ((void (*)(id, SEL, id, id))objc_msgSend)(req, sSetHdr, @"0", @"rpc-persist-pyxis-policy-v-tnc");
    }
}

static os_unfair_lock gTTNetFilterLock = OS_UNFAIR_LOCK_INIT;
static BOOL gTTNetFilterInstalled = NO;
static void CLDInstallTTNetRequestFilter(void) {
    os_unfair_lock_lock(&gTTNetFilterLock);
    BOOL already = gTTNetFilterInstalled;
    os_unfair_lock_unlock(&gTTNetFilterLock);
    if (already) return;

    SEL sAdd = NSSelectorFromString(@"addRequestFilterBlock:");
    id nm = nil;
    @try {
        for (NSString *cn in @[@"TTNetworkManager", @"TTNetworkManagerChromium"]) {
            Class c = NSClassFromString(cn);
            if (!c) continue;
            for (NSString *sh in @[@"shareInstance", @"sharedInstance"]) {
                SEL sShare = NSSelectorFromString(sh);
                if ([c respondsToSelector:sShare]) {
                    id cand = ((id (*)(id, SEL))objc_msgSend)(c, sShare);
                    if ([cand respondsToSelector:sAdd]) { nm = cand; break; }
                }
            }
            if (nm) break;
        }
    } @catch (__unused NSException *e) { nm = nil; }
    if (!nm) return;

    os_unfair_lock_lock(&gTTNetFilterLock);
    if (gTTNetFilterInstalled) { os_unfair_lock_unlock(&gTTNetFilterLock); return; }
    gTTNetFilterInstalled = YES;
    os_unfair_lock_unlock(&gTTNetFilterLock);
    void (^filter)(id) = ^(id req) {
        @try { CLDPatchRequestObject(req); } @catch (__unused NSException *e) {}
    };
    @try {
        ((void (*)(id, SEL, id))objc_msgSend)(nm, sAdd, filter);
        CLDLog(@"region: TTNet wire-level request filter установлен (%@)", NSStringFromClass([nm class]));
    } @catch (__unused NSException *e) {
        os_unfair_lock_lock(&gTTNetFilterLock);
        gTTNetFilterInstalled = NO;
        os_unfair_lock_unlock(&gTTNetFilterLock);
    }
}

static void CLDInstallNetworkHooks(void) {
    Class base = NSClassFromString(@"TTNetworkManager");
    Class chrom = NSClassFromString(@"TTNetworkManagerChromium");
    SEL s1 = NSSelectorFromString(@"pickCommonParams:");
    SEL s0 = NSSelectorFromString(@"pickCommonParams");
    SEL s2 = NSSelectorFromString(@"pickCommonParams:commonParamLevel:");

    // Swizzle base first, then Chromium ONLY if Chromium defines its own distinct Method (each closure captures its own orig IMP).
    Class classes[2] = { base, chrom };
    for (int idx = 0; idx < 2; idx++) {
        Class cls = classes[idx];
        if (!cls) continue;
        BOOL isSub = (cls == chrom && base != Nil);
        if (class_getInstanceMethod(cls, s1) && (!isSub || class_getInstanceMethod(cls, s1) != class_getInstanceMethod(base, s1))) {
            CLDSwizzleBlock(cls, s1, ^id(IMP orig) {
                return ^NSMutableDictionary *(id selfObj, id arg) {
                    NSDictionary *p = orig ? ((NSDictionary *(*)(id, SEL, id))orig)(selfObj, s1, arg) : nil;
                    BOOL spoof = CLDRegionActive() && CLDSpoofRequest(arg);
                    CLDRegionNote(arg, spoof);
                    return spoof ? CLDPatchedParams(p) : [p mutableCopy];
                };
            });
        }
        if (class_getInstanceMethod(cls, s0) && (!isSub || class_getInstanceMethod(cls, s0) != class_getInstanceMethod(base, s0))) {
            CLDSwizzleBlock(cls, s0, ^id(IMP orig) {
                return ^NSMutableDictionary *(id selfObj) {
                    NSDictionary *p = orig ? ((NSDictionary *(*)(id, SEL))orig)(selfObj, s0) : nil;
                    return CLDRegionActive() ? CLDPatchedParams(p) : [p mutableCopy];
                };
            });
        }
        if (class_getInstanceMethod(cls, s2) && (!isSub || class_getInstanceMethod(cls, s2) != class_getInstanceMethod(base, s2))) {
            CLDSwizzleBlock(cls, s2, ^id(IMP orig) {
                return ^NSMutableDictionary *(id selfObj, id arg, NSInteger level) {
                    NSDictionary *p = orig ? ((NSDictionary *(*)(id, SEL, id, NSInteger))orig)(selfObj, s2, arg, level) : nil;
                    BOOL spoof = CLDRegionActive() && CLDSpoofRequest(arg);
                    CLDRegionNote(arg, spoof);
                    return spoof ? CLDPatchedParams(p) : [p mutableCopy];
                };
            });
        }
        CLDLog(@"region: installed network hooks on %@", NSStringFromClass(cls));
    }
    // Serializer-level hooks (per-class closures so [super URLRequestWithURL:...] never recurses!).
    SEL sReq7 = NSSelectorFromString(@"URLRequestWithURL:headerField:params:method:constructingBodyBlock:commonParams:");
    SEL sReq6 = NSSelectorFromString(@"URLRequestWithURL:params:method:constructingBodyBlock:commonParams:");
    Class serBase = NSClassFromString(@"TTHTTPRequestSerializerBase");
    Class serDef  = NSClassFromString(@"TTDefaultHTTPRequestSerializer");
    Class serClasses[2] = { serBase, serDef };
    for (int idx = 0; idx < 2; idx++) {
        Class sc = serClasses[idx];
        if (!sc) continue;
        BOOL isSub = (sc == serDef && serBase != Nil);
        if (class_getInstanceMethod(sc, sReq7) && (!isSub || class_getInstanceMethod(sc, sReq7) != class_getInstanceMethod(serBase, sReq7))) {
            CLDSwizzleBlock(sc, sReq7, ^id(IMP orig) {
                return ^id(id selfObj, NSString *url, NSDictionary *hdr, id params, NSString *method, id bodyBlk, NSDictionary *common) {
                    BOOL spoof = CLDRegionActive() && CLDSpoofRequest(url);
                    NSDictionary *pUse = (spoof && [params isKindOfClass:NSDictionary.class]) ? CLDPatchedParams(params) : params;
                    NSDictionary *cUse = (spoof && [common isKindOfClass:NSDictionary.class]) ? CLDPatchedParams(common) : common;
                    NSString *uUse = url;
                    if (spoof && [url isKindOfClass:NSString.class]) {
                        NSURL *rew = CLDRewriteRequestURL([NSURL URLWithString:url]);
                        if (rew.absoluteString.length) uUse = rew.absoluteString;
                    }
                    id req = orig ? ((id (*)(id, SEL, id, id, id, id, id, id))orig)(selfObj, sReq7, uUse, hdr, pUse, method, bodyBlk, cUse) : nil;
                    if (spoof && req) @try { CLDPatchRequestObject(req); } @catch (__unused NSException *e) {}
                    return req;
                };
            });
        }
        if (class_getInstanceMethod(sc, sReq6) && (!isSub || class_getInstanceMethod(sc, sReq6) != class_getInstanceMethod(serBase, sReq6))) {
            CLDSwizzleBlock(sc, sReq6, ^id(IMP orig) {
                return ^id(id selfObj, NSString *url, id params, NSString *method, id bodyBlk, NSDictionary *common) {
                    BOOL spoof = CLDRegionActive() && CLDSpoofRequest(url);
                    NSDictionary *pUse = (spoof && [params isKindOfClass:NSDictionary.class]) ? CLDPatchedParams(params) : params;
                    NSDictionary *cUse = (spoof && [common isKindOfClass:NSDictionary.class]) ? CLDPatchedParams(common) : common;
                    NSString *uUse = url;
                    if (spoof && [url isKindOfClass:NSString.class]) {
                        NSURL *rew = CLDRewriteRequestURL([NSURL URLWithString:url]);
                        if (rew.absoluteString.length) uUse = rew.absoluteString;
                    }
                    id req = orig ? ((id (*)(id, SEL, id, id, id, id, id))orig)(selfObj, sReq6, uUse, pUse, method, bodyBlk, cUse) : nil;
                    if (spoof && req) @try { CLDPatchRequestObject(req); } @catch (__unused NSException *e) {}
                    return req;
                };
            });
        }
    }
    CLDInstallTTNetRequestFilter();
    for (NSNumber *delay in @[@0.4, @1.8, @4.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            CLDInstallTTNetRequestFilter();
        });
    }
}

void CLDRegionInit(void) {
    CLDRegionRefresh();
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification
                                                        object:nil queue:nil
                                                    usingBlock:^(__unused NSNotification *n) {
            CLDRegionRefresh();
            CLDInstallTTNetRequestFilter();
        }];
        CLDInstallTZLocaleHooks();
        CLDInstallCarrierHook();
        CLDInstallNetworkHooks();
        CLDInstallGeoGates();
        CLDInstallChannelHooks();
        CLDInstallModelRegionHooks();
        CLDInstallParityHooks();
    });
}

// MARK: - CoreTelephony
// The CTCarrier override was removed in 0.19 (TikTok read it into its cached common params,
// so every request went out with the chosen country while profiles/DMs were meant to stay
// real) and RESTORED in 0.34: the 0.32+ shape patches all requests anyway, and the reference keeps
// the carrier hook for exactly that consistency. Auth endpoints are protected by the
// request-level never-list, not by leaving the carrier real.

// The app-wide NSTimeZone override was removed in 0.19 (watch history "1–3 h ago" ordering
// and chat dates moved into the spoofed zone) and RESTORED in 0.35 with NSLocale per the
// owner's direction to match the reference: TikTok reads both while building its own region config,
// and those reads bypass pickCommonParams. The timestamps side effect is accepted (owner).
