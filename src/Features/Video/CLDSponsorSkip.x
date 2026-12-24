// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// TikTokBlock / SponsorBlock 2.1 (TikTok 47.9.0 verified + Cloudflare Workers sync):
//   • Direct TTVideoEngine hook + 0.25s playback timer (works on ALL videos, even when seek bar is hidden!).
//   • Multi-path seek adapter (TTVideoEngine setCurrentPlaybackTime:complete:renderComplete: / complete: / bare,
//     plus feed VC seekToTime:completion: + slider sync).
//   • Full TikTok 47.9.0 caption extractor: checks cla.captionList, claInfo.captionInfos, captionModel.captionList,
//     subtitleInfos, AND parses BOTH WebVTT and JSON caption payloads, PLUS aweme.desc sponsor hint boost!
//   • Live Cloudflare Workers community sync (https://meowtok-sponsorblock.egorillarionov69.workers.dev)
//     + Local SQLite DB (CLDSponsorDB) + 8 RU/UK/EN context-aware categories + smart merger (<= 55 s, gap <= 2 s).
#import <UIKit/UIKit.h>
#import <CommonCrypto/CommonDigest.h>
#import <math.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDLoc.h"
#import "CLDSponsorDB.h"
#import "CLDSafeKV.h"

NSString * const CLDSponsorBlocksDidUpdateNotification = @"CLDSponsorBlocksDidUpdateNotification";
static NSString * const kSponsorAPI = @"https://meowtok-sponsorblock.egorillarionov69.workers.dev";

// Real YouTube SponsorBlock SHA-256 helper (4-char hash prefix for k-anonymity lookup).
static NSString *CLDSHA256Hex(NSString *str) {
    NSData *d = [str dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    return hex;
}

// Ironclad guardrail: SponsorBlock MUST NEVER skip an entire video or jump from first 3 s to the end!
static BOOL CLDIsSafeSkipRange(double start, double end, double dur) {
    if (end <= start + 0.6) return NO;
    if (dur > 0) {
        if ((end - start) >= dur * 0.90) return NO;
        if (start <= 3.0 && end >= dur - 0.5 && (end - start) >= dur * 0.80) return NO;
    }
    return YES;
}

static BOOL CLDSponsorOn(void)          { return [CLDSettings.shared boolForKey:@"sponsor.skip"]; }
static NSInteger CLDSponsorMode(void)   { return [CLDSettings.shared integerForKey:@"sponsor.mode"]; }
static BOOL CLDSponsorSubtitlesOn(void) { return [CLDSettings.shared boolForKey:@"sponsor.subtitles"]; }
static BOOL CLDSponsorMergeOn(void)     { return [CLDSettings.shared boolForKey:@"sponsor.merge"]; }
static BOOL CLDSponsorNotifyOn(void)    { return [CLDSettings.shared boolForKey:@"sponsor.notify"]; }
static BOOL CLDSponsorStatsOn(void)     { return [CLDSettings.shared boolForKey:@"sponsor.stats"]; }
static BOOL CLDSponsorCloudOn(void)     { return [CLDSettings.shared boolForKey:@"sponsor.cloudSync"]; }
static BOOL CLDSponsorAutoLearnOn(void) { return [CLDSettings.shared boolForKey:@"sponsor.autoLearn"]; }

// Global self-learned cloud pack (loaded from Cloudflare Workers & cached locally).
static NSArray<NSDictionary *> *gLearnedFPs;
static NSArray<NSDictionary *> *gLearnedPhrases;
void CLDSponsorAudioSetLearned(NSArray<NSDictionary *> *items);
NSString *CLDSponsorAudioCaptureFingerprint(double maxSec);

static double CLDSponsorThreshold(void) {
    NSInteger pct = [CLDSettings.shared integerForKey:@"sponsor.confidence"];
    return (pct >= 50 && pct <= 95) ? (pct / 100.0) : 0.80;
}
static double CLDSponsorMaxMergeSec(void) {
    NSInteger s = [CLDSettings.shared integerForKey:@"sponsor.maxMergeSec"];
    return (s >= 20 && s <= 90) ? (double)s : 55.0;
}
static double CLDSponsorMaxGapSec(void) {
    NSInteger g = [CLDSettings.shared integerForKey:@"sponsor.maxGapSec"];
    return (g >= 1 && g <= 6) ? (double)g : 2.0;
}

static NSString *CLDSponsorDeviceID(void) {
    NSString *d = [CLDSettings.shared objectForKey:@"sponsor.deviceID"];
    if ([d isKindOfClass:NSString.class] && d.length >= 8) return d;
    d = [[NSUUID UUID].UUIDString substringToIndex:16];
    [CLDSettings.shared setObject:d forKey:@"sponsor.deviceID"];
    return d;
}

// Explicit brand triggers (RU / UK / EN).
static NSDictionary<NSString *, NSArray<NSString *> *> *CLDSponsorBrandWords(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{
            @"rubup":     @[@"rubup", @"rub up", @"rubapp", @"rub app", @"рубап", @"руб ап", @"ру бап", @"рабап",
                            @"рубаб", @"робап", @"рубапе", @"рубапа", @"рубапу", @"рубапом", @"рубапп"],
            @"musordrop": @[@"musor drop", @"musordrop", @"мусор дроп", @"мусордроп", @"мусор драп",
                            @"мусорный дроп", @"мусорный драп", @"мусор дропе", @"мусор дропа", @"мусор дропу"],
            @"natriavpn": @[@"natria", @"натрия впн", @"натрия vpn", @"натриа впн", @"натриа vpn",
                            @"натрий впн", @"натрий vpn", @"натриявпн", @"натрии впн", @"натрию впн",
                            @"натрия випиэн", @"натрия ви пи эн", @"натрий випиэн", @"натреа", @"натриа", @"натрия"],
            @"vpn":       @[@"planet vpn", @"hitvpn", @"хит впн", @"хитвпн", @"blancvpn", @"бланк впн", @"бланквпн",
                            @"amnezia vpn", @"амнезия впн", @"дядя ваня впн", @"дядя ваня", @"дед впн", @"ded vpn",
                            @"бабка впн", @"red shield", @"hidemyname", @"surfshark", @"nordvpn", @"expressvpn",
                            @"protonvpn", @"adguard vpn", @"outline vpn", @"vless",
                            @"лучший впн", @"найкращий впн", @"быстрый впн", @"швидкий впн", @"рабочий впн",
                            @"впн без рекламы", @"впн без реклами", @"впн в телеграме", @"впн в телеграмі", @"впн в тг",
                            @"впн в телеге", @"бот впн", @"впн бот"],
            @"cases":     @[@"kupikod", @"купикод", @"купи код", @"купікод", @"playerok", @"плеерок", @"плеєрок",
                            @"funpay", @"фанпей", @"case battle", @"кейс батл", @"кейсбатл", @"ggdrop", @"ггдроп", @"гг дроп",
                            @"forcedrop", @"форсдроп", @"форс дроп", @"csgorun", @"csgo run", @"ксгоран",
                            @"bulldrop", @"буллдроп", @"ggstandoff", @"ггстандофф", @"skinclub", @"скинклаб",
                            @"mycsgo", @"майксго", @"csfail", @"hellstore", @"дешевые гемы", @"робуксы дешево",
                            @"пополнение стим", @"пополнение steam", @"пополнить стим", @"поповнення стім", @"поповнити стім",
                            @"голда дешево", @"выбивай скины", @"вибивай скіни", @"открывай кейсы", @"відкривай кейси", @"крути кейсы"],
            @"betting":   @[@"1win", @"1вин", @"ванвин", @"1xbet", @"1хбет", @"melbet", @"мелбет", @"fonbet", @"фонбет",
                            @"winline", @"винлайн", @"betboom", @"бетбум", @"лига ставок", @"ліга ставок",
                            @"olimpbet", @"олимпбет", @"vavada", @"вавада", @"dragon money", @"драгон мани",
                            @"фрибет", @"фрібет", @"фриспин", @"фріспін", @"слоты онлайн", @"онлайн казино",
                            @"бездепозитный бонус", @"бонус к депозиту", @"бонус до депозиту", @"промокод на депозит", @"stake.com", @"bet365"],
            @"outro":     @[@"подписывайся на телеграм", @"підписуйся на телеграм", @"мой телеграм канал", @"мій телеграм канал",
                            @"мой тг канал", @"мій тг канал", @"мой тгк", @"мій тгк", @"залетай в тгк", @"залітай в тгк",
                            @"переходи в мой тг", @"фулл в тг", @"продолжение в тг", @"мой телеграмм",
                            @"заходи в мой телеграм", @"ссылка на тг в шапке", @"посилання на тг в шапці",
                            @"подпишись и поставь лайк", @"підпишись і постав лайк", @"ставь лайк и подписывайся",
                            @"subscribe and like", @"follow my telegram", @"join my telegram"],
        };
    });
    return d;
}

static NSDictionary<NSString *, NSArray<NSString *> *> *CLDSponsorContextWords(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{
            @"vpn":     @[@"впн", @"vpn", @"прокси", @"проксі"],
            @"cases":   @[@"кейс", @"скин", @"скін", @"донат", @"стим", @"steam", @"battlepass", @"баттлпасс", @"голда", @"робуксы", @"robux"],
            @"betting": @[@"казино", @"ставк", @"букмекер", @"слот", @"депозит", @"выигрыш", @"виграш", @"casino", @"betting"],
            @"outro":   @[@"телеграм", @"тгк", @"подписывай", @"підписуй", @"канал", @"telegram", @"subscribe"],
        };
    });
    return d;
}

NSArray<NSString *> *CLDSponsorIDs(void) {
    return @[@"rubup", @"musordrop", @"natriavpn", @"vpn", @"cases", @"betting", @"generic", @"outro"];
}

NSString *CLDSponsorName(NSString *sid) {
    NSDictionary *m = @{
        @"rubup":     @"Rubup",
        @"musordrop": @"Musor Drop",
        @"natriavpn": @"Natria VPN",
        @"vpn":       CLDL(@"VPN-интеграции"),
        @"cases":     CLDL(@"Игровые покупки и донаты"),
        @"betting":   CLDL(@"Ставки и казино"),
        @"generic":   CLDL(@"Умный детектор рекламы"),
        @"outro":     CLDL(@"Подписки и Telegram"),
    };
    return m[sid] ?: sid;
}

static NSString *CLDSponsorShortName(NSString *sid) {
    NSDictionary *m = @{
        @"rubup":     @"Rubup",
        @"musordrop": @"Musor Drop",
        @"natriavpn": @"Natria VPN",
        @"vpn":       @"VPN",
        @"cases":     CLDL(@"Игры/донат"),
        @"betting":   CLDL(@"Ставки"),
        @"generic":   CLDL(@"Реклама"),
        @"outro":     CLDL(@"ТГ/Подписка"),
    };
    return m[sid] ?: sid;
}

BOOL CLDSponsorEnabled(NSString *sid) {
    id v = [CLDSettings.shared objectForKey:[@"sponsor.off." stringByAppendingString:sid]];
    if (v) return ![v boolValue];
    if ([sid isEqualToString:@"outro"]) return NO;
    return YES;
}

static NSString *CLDFormatSec(NSInteger sec) {
    if (sec >= 3600) return [NSString stringWithFormat:CLDL(@"%ld ч %ld мин"), (long)(sec / 3600), (long)((sec % 3600) / 60)];
    if (sec >= 60)   return [NSString stringWithFormat:CLDL(@"%ld мин %ld с"), (long)(sec / 60), (long)(sec % 60)];
    return [NSString stringWithFormat:CLDL(@"%ld с"), (long)sec];
}

NSString *CLDSponsorStatsSummary(void) {
    CLDSponsorStats *st = [CLDSponsorDB.shared statsSnapshot];
    if (st.totalCount <= 0) return CLDL(@"пока 0 пропусков");
    return [NSString stringWithFormat:CLDL(@"%ld · %@"), (long)st.totalCount, CLDFormatSec(st.totalSec)];
}

NSString *CLDSponsorDetailedStatsText(void) {
    CLDSponsorStats *st = [CLDSponsorDB.shared statsSnapshot];
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:CLDL(@"Всего пропусков: %ld (%@)\n"), (long)st.totalCount, CLDFormatSec(st.totalSec)];
    [out appendFormat:CLDL(@"За сегодня: %ld (%@)\n"), (long)st.todayCount, CLDFormatSec(st.todaySec)];
    [out appendFormat:CLDL(@"Автопропуск: %ld · Вручную: %ld"), (long)st.autoCount, (long)st.manualCount];
    NSMutableArray<NSString *> *cats = [NSMutableArray array];
    for (NSString *sid in CLDSponsorIDs()) {
        NSArray<NSNumber *> *pair = st.byCategory[sid];
        if (pair.count == 2 && pair[0].integerValue > 0) {
            [cats addObject:[NSString stringWithFormat:@"• %@: %ld (%@)", CLDSponsorShortName(sid), (long)pair[0].integerValue, CLDFormatSec(pair[1].integerValue)]];
        }
    }
    if (cats.count) {
        [out appendString:CLDL(@"\n\nПо категориям:\n")];
        [out appendString:[cats componentsJoinedByString:@"\n"]];
    }
    return out;
}

NSInteger CLDSponsorCachedCount(void) { return [CLDSponsorDB.shared cachedSegmentCount]; }
void CLDSponsorClearCache(void)       { [CLDSponsorDB.shared clearSegmentCache]; }
void CLDSponsorResetStats(void)       { [CLDSponsorDB.shared resetStatistics]; }

static NSString *CLDFold(NSString *s) {
    return [s.lowercaseString stringByReplacingOccurrencesOfString:@"ё" withString:@"е"];
}

static NSString *CLDDetectLanguage(NSString *text) {
    if (!text.length) return @"ru";
    NSUInteger cyr = 0, uk = 0, lat = 0;
    for (NSUInteger i = 0; i < MIN(text.length, (NSUInteger)600); i++) {
        unichar c = [text characterAtIndex:i];
        if (c == 0x0456 || c == 0x0406 || c == 0x0457 || c == 0x0407 || c == 0x0454 || c == 0x0404 || c == 0x0491 || c == 0x0490) uk++;
        if (c >= 0x0410 && c <= 0x044F) cyr++;
        else if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) lat++;
    }
    if (uk >= 2) return @"uk";
    if (cyr >= lat) return @"ru";
    return @"en";
}

@interface CLDCue : NSObject
@property (nonatomic) double start, end;
@property (nonatomic, copy) NSString *text;
@end
@implementation CLDCue @end

static double CLDVTTTime(NSString *t) {
    NSArray *p = [[t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] componentsSeparatedByString:@":"];
    double v = 0;
    for (NSString *x in p) v = v * 60 + [[x stringByReplacingOccurrencesOfString:@"," withString:@"."] doubleValue];
    return v;
}

// Parse BOTH WebVTT and TikTok JSON caption formats!
static NSArray<CLDCue *> *CLDParseCaptions(NSData *data, NSString **outRawText) {
    if (!data.length || data.length > 800000) return @[];
    NSString *str = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!str.length) return @[];
    if (outRawText) *outRawText = str;
    NSString *trimmed = [str stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];

    // 1. JSON format ({"utterances": [{"text":..., "start_time":1200, "end_time":3400}]} or {"body":[...]})
    if ([trimmed hasPrefix:@"{"] || [trimmed hasPrefix:@"["]) {
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *items = nil;
        if ([obj isKindOfClass:NSArray.class]) items = obj;
        else if ([obj isKindOfClass:NSDictionary.class]) {
            for (NSString *k in @[@"utterances", @"body", @"captions", @"segments", @"lines"]) {
                if ([obj[k] isKindOfClass:NSArray.class]) { items = obj[k]; break; }
            }
        }
        if (items.count) {
            NSMutableArray<CLDCue *> *out = [NSMutableArray array];
            for (id it in items) {
                if (![it isKindOfClass:NSDictionary.class]) continue;
                NSString *txt = it[@"text"] ?: it[@"content"] ?: it[@"line"];
                if (![txt isKindOfClass:NSString.class] || !txt.length) continue;
                id sObj = it[@"start_time"] ?: it[@"startTime"] ?: it[@"start"] ?: it[@"from"];
                id eObj = it[@"end_time"] ?: it[@"endTime"] ?: it[@"end"] ?: it[@"to"];
                double st = [sObj respondsToSelector:@selector(doubleValue)] ? [sObj doubleValue] : 0;
                double en = [eObj respondsToSelector:@selector(doubleValue)] ? [eObj doubleValue] : 0;
                // TikTok JSON captions are usually in milliseconds.
                if (en > 1000.0 || st > 1000.0) { st /= 1000.0; en /= 1000.0; }
                if (en <= st) en = st + 2.0;
                CLDCue *c = [CLDCue new];
                c.start = st; c.end = en; c.text = txt;
                [out addObject:c];
            }
            if (out.count) return out;
        }
    }

    // 2. WebVTT / SRT format
    NSMutableArray<CLDCue *> *out = [NSMutableArray array];
    CLDCue *cur = nil;
    for (NSString *raw in [str componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSRange arrow = [line rangeOfString:@"-->"];
        if (arrow.location != NSNotFound) {
            cur = [CLDCue new];
            cur.start = CLDVTTTime([line substringToIndex:arrow.location]);
            NSString *rest = [line substringFromIndex:arrow.location + 3];
            cur.end = CLDVTTTime([rest componentsSeparatedByString:@" "].firstObject ?: rest);
            cur.text = @"";
            [out addObject:cur];
            continue;
        }
        if (!line.length) { cur = nil; continue; }
        if (cur) cur.text = cur.text.length ? [NSString stringWithFormat:@"%@ %@", cur.text, line] : line;
    }
    return out;
}

// Strict signal separation (MeowTok 1.3.0):
// Hard signals = unmistakable commercial ad / sponsor CTAs ONLY.
// Soft signals = strictly commercial/transactional promo vocabulary (zero everyday words like «бесплатно», «подарок», «приложение», «переходи», «подписка»).
static NSInteger CLDHardAdHits(NSString *folded) {
    static NSArray *hard;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        hard = @[
            @"промокод", @"промо код", @"по промокоду", @"вводи промокод", @"мой промокод", @"вводи код", @"промокод на экране",
            @"спонсор ролика", @"спонсор видео", @"спонсор выпуска", @"спонсор сегодняшнего", @"рекламная интеграция",
            @"партнер выпуска", @"спасибо компании за сотрудничество", @"при поддержке нашего партнера",
            @"ссылка в закреп", @"ссылка в шапке", @"ссылка в описании", @"ссылка в профиле", @"в закрепленном комментарии",
            @"ссылка в био", @"по ссылке в описании", @"по ссылке в шапке", @"по ссылке в закреп",
            @"ссылку оставил в описании", @"ссылку оставил в закреп", @"по моей ссылке", @"переходите по ссылке", @"переходи по ссылке",
            @"скидка по промокоду", @"бонус по промокоду", @"дарю бонус", @"забирай бонус", @"покупайте по ссылке",
            @"за промокодом", @"мій промокод", @"вводь промокод", @"спонсор відео", @"спонсор випуску",
            @"посилання в описі", @"посилання в шапці", @"посилання в профілі", @"переходь за посиланням", @"партнер випуску",
            @"promo code", @"use my code", @"use code", @"sponsored by", @"today's sponsor", @"this video is sponsored",
            @"link in bio", @"link in the description", @"link in description", @"click the link", @"thanks to our sponsor",
            @"check out the link",
        ];
    });
    NSInteger n = 0;
    for (NSString *k in hard) if ([folded containsString:k]) n++;
    return n;
}

static NSInteger CLDSoftAdHits(NSString *folded) {
    static NSArray *soft;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        soft = @[
            @"скидк", @"знижк", @"discount", @"бонус", @"bonus", @"купон", @"coupon",
            @"кэшбэк", @"кешбэк", @"кешбек", @"cashback", @"без комиссии", @"без комісії",
            @"депозит", @"пополн", @"поповн", @"регистр", @"реєстр", @"sign up", @"free trial",
            @"скачивай приложение", @"скачивайте приложение", @"завантажуй додаток", @"download the app",
            @"по ссылке", @"за посиланням", @"тариф", @"в шапке профиля", @"в закрепе",
        ];
    });
    NSInteger n = 0;
    for (NSString *k in soft) if ([folded containsString:k]) n++;
    return n;
}

static BOOL CLDAdTalk(NSString *text) {
    NSString *f = CLDFold(text);
    return CLDHardAdHits(f) >= 1 || CLDSoftAdHits(f) >= 1;
}

static BOOL CLDHasBrandTrigger(NSString *folded, NSString **outSid) {
    NSDictionary *brands = CLDSponsorBrandWords();
    for (NSString *sid in CLDSponsorIDs()) {
        if ([sid isEqualToString:@"generic"] || !CLDSponsorEnabled(sid)) continue;
        for (NSString *k in brands[sid]) {
            if ([folded containsString:k]) {
                if (([k isEqualToString:@"натрия"] || [k isEqualToString:@"натриа"] || [k isEqualToString:@"натреа"])
                    && ![folded containsString:@"впн"] && ![folded containsString:@"vpn"] && ![folded containsString:@"випиэн"]) continue;
                if (outSid) *outSid = sid;
                return YES;
            }
        }
    }
    return NO;
}

static BOOL CLDLeadIn(NSString *text) {
    NSString *t = CLDFold(text);
    for (NSString *k in @[@"спонсор", @"sponsor", @"реклам", @"партнер", @"partner",
                          @"интеграци", @"інтеграц", @"перед началом ролика", @"перед началом видео",
                          @"хочу посоветовать", @"хочу порадити", @"спасибо компании", @"при поддержке"]) {
        if ([t containsString:k]) return YES;
    }
    return NO;
}

static NSString *CLDClassifyCue(NSString *text, NSString *window, NSArray<NSString *> *extra, NSString *descHint, double *outConf) {
    NSString *t = CLDFold(text);
    NSString *w = window.length ? CLDFold(window) : t;
    NSInteger hardOwn = CLDHardAdHits(t);
    NSInteger softOwn = CLDSoftAdHits(t);
    NSInteger hardWin = CLDHardAdHits(w);
    NSInteger softWin = CLDSoftAdHits(w);

    // 1. User's explicit custom phrases
    for (NSString *k in extra) {
        if (k.length >= 3 && [t containsString:k]) {
            if (outConf) *outConf = 0.94;
            return k;
        }
    }
    // 1b. Self-learned community ad phrases (require >= 2 votes OR confirmed by a hard ad CTA in window!)
    NSArray *learnedSnap = nil;
    @synchronized(CLDSettings.class) { learnedSnap = gLearnedPhrases; }
    for (NSDictionary *lp in learnedSnap) {
        NSString *ph = lp[@"phrase"];
        NSString *cat = lp[@"category"] ?: @"generic";
        if (![ph isKindOfClass:NSString.class] || ph.length < 5) continue;
        if ([CLDSponsorIDs() containsObject:cat] && !CLDSponsorEnabled(cat)) continue;
        if ([t containsString:ph]) {
            NSInteger votes = [lp[@"votes"] integerValue];
            if (votes >= 2 || hardWin >= 1) {
                double conf = (votes >= 3 || (votes >= 2 && hardWin >= 1)) ? 0.93 : (hardWin >= 1 ? 0.90 : 0.85);
                if (outConf) *outConf = conf;
                return cat;
            }
        }
    }
    // 2. Explicit known sponsor brands
    NSDictionary *brands = CLDSponsorBrandWords();
    for (NSString *sid in CLDSponsorIDs()) {
        if ([sid isEqualToString:@"generic"] || !CLDSponsorEnabled(sid)) continue;
        for (NSString *k in brands[sid]) {
            if (![t containsString:k]) continue;
            if (([k isEqualToString:@"натрия"] || [k isEqualToString:@"натриа"] || [k isEqualToString:@"натреа"])
                && ![w containsString:@"впн"] && ![w containsString:@"vpn"] && ![w containsString:@"випиэн"] && hardWin < 1 && softWin < 1) continue;
            BOOL strongBrand = ([sid isEqualToString:@"rubup"] || [sid isEqualToString:@"musordrop"] || [sid isEqualToString:@"natriavpn"]);
            double conf = strongBrand ? 0.96 : (hardWin >= 1 ? 0.95 : (softWin >= 1 ? 0.90 : 0.86));
            if (outConf) *outConf = conf;
            return sid;
        }
    }
    // 3. Context categories (vpn, cases, betting, outro) — MUST be backed by at least 1 HARD ad signal!
    NSDictionary *ctxWords = CLDSponsorContextWords();
    for (NSString *sid in @[@"vpn", @"cases", @"betting", @"outro"]) {
        if (!CLDSponsorEnabled(sid)) continue;
        BOOL hit = NO;
        for (NSString *k in ctxWords[sid]) if ([t containsString:k]) { hit = YES; break; }
        if (!hit) continue;
        if (hardWin >= 2 || (hardWin >= 1 && softWin >= 2)) { if (outConf) *outConf = 0.92; return sid; }
        if (hardWin >= 1 && softWin >= 1) { if (outConf) *outConf = 0.86; return sid; }
    }
    // 4. Smart generic ad detector — NEVER fires without an unmistakable HARD ad CTA in the cue itself!
    if (CLDSponsorEnabled(@"generic") && hardOwn >= 1) {
        if (hardWin >= 2 || softWin >= 2 || descHint.length > 0) {
            if (outConf) *outConf = 0.91;
            return descHint ?: @"generic";
        }
        if (softOwn >= 1 || softWin >= 1) {
            if (outConf) *outConf = 0.84;
            return descHint ?: @"generic";
        }
    }
    if (outConf) *outConf = 0.0;
    return nil;
}

static NSArray<NSString *> *CLDSponsorPhrases(void) {
    id v = [CLDSettings.shared objectForKey:@"sponsor.phrases"];
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:NSArray.class]) for (id k in v) if ([k isKindOfClass:NSString.class] && [(NSString *)k length] >= 3) [out addObject:k];
    return out;
}

static NSArray<NSString *> *CLDSpeechTriggerPhrases(void) {
    NSMutableOrderedSet<NSString *> *set = [NSMutableOrderedSet orderedSetWithArray:CLDSponsorPhrases()];
    if (CLDSponsorEnabled(@"rubup"))     [set addObjectsFromArray:@[@"рубап", @"руб ап", @"ру бап", @"рабап", @"робап", @"rubup"]];
    if (CLDSponsorEnabled(@"musordrop")) [set addObjectsFromArray:@[@"мусор дроп", @"мусор драп", @"мусорный дроп"]];
    if (CLDSponsorEnabled(@"natriavpn")) [set addObjectsFromArray:@[@"натрия впн", @"натриа впн", @"натрий впн", @"натрия випиэн", @"natria"]];
    if (CLDSponsorEnabled(@"vpn"))       [set addObjectsFromArray:@[@"лучший впн", @"найкращий впн", @"быстрый впн", @"впн без рекламы", @"surfshark", @"nordvpn"]];
    if (CLDSponsorEnabled(@"cases"))     [set addObjectsFromArray:@[@"купикод", @"плеерок", @"кейс батл", @"пополнение стим", @"поповнення стім"]];
    if (CLDSponsorEnabled(@"betting"))   [set addObjectsFromArray:@[@"ванвин", @"фонбет", @"винлайн", @"мелбет", @"фрибет"]];
    if (CLDSponsorEnabled(@"generic"))   [set addObjectsFromArray:@[@"по промокоду", @"вводи промокод", @"за промокодом", @"ссылка в шапке", @"ссылка в описании", @"посилання в описі", @"спонсор ролика", @"promo code", @"link in bio"]];
    if (CLDSponsorEnabled(@"outro"))     [set addObjectsFromArray:@[@"мой телеграм канал", @"мій телеграм канал", @"залетай в тгк"]];
    // Only include community-learned phrases with >= 2 votes in offline speech recognition!
    NSArray<NSDictionary *> *learnedSnap = nil;
    @synchronized(CLDSettings.class) {
        learnedSnap = [gLearnedPhrases copy];
    }
    for (NSDictionary *lp in learnedSnap) {
        NSString *ph = lp[@"phrase"];
        NSString *cat = lp[@"category"] ?: @"generic";
        if ([lp[@"votes"] integerValue] >= 2 && [ph isKindOfClass:NSString.class] && ph.length >= 5 && (![CLDSponsorIDs() containsObject:cat] || CLDSponsorEnabled(cat))) {
            [set addObject:ph];
        }
    }
    return set.array;
}

static NSArray<CLDSponsorSegment *> *CLDMergeSegments(NSArray<CLDSponsorSegment *> *raw, NSArray<CLDCue *> *cues) {
    if (!raw.count) return @[];
    if (!CLDSponsorMergeOn()) return raw;
    double maxLen = CLDSponsorMaxMergeSec();
    double maxGap = CLDSponsorMaxGapSec();
    NSArray<CLDSponsorSegment *> *sorted = [raw sortedArrayUsingComparator:^NSComparisonResult(CLDSponsorSegment *a, CLDSponsorSegment *b) {
        return a.start < b.start ? NSOrderedAscending : a.start > b.start ? NSOrderedDescending : NSOrderedSame;
    }];
    NSMutableArray<CLDSponsorSegment *> *merged = [NSMutableArray array];
    for (CLDSponsorSegment *cur in sorted) {
        if (merged.count) {
            CLDSponsorSegment *prev = merged.lastObject;
            double gap = cur.start - prev.end;
            double span = MAX(prev.end, cur.end) - prev.start;
            BOOL sameCat = [prev.category isEqualToString:cur.category];
            double effGap = sameCat ? MAX(maxGap, 4.0) : maxGap;
            BOOL normalContentInGap = NO;
            if (gap > 0.3 && !sameCat && cues.count) {
                for (CLDCue *c in cues) {
                    if (c.start >= prev.end - 0.1 && c.end <= cur.start + 0.1 && c.text.length >= 12 && !CLDAdTalk(c.text) && !CLDLeadIn(c.text)) {
                        normalContentInGap = YES;
                        break;
                    }
                }
            }
            if (gap <= effGap && span <= maxLen && !normalContentInGap) {
                CLDSponsorSegment *comb = [prev copy];
                comb.end = MAX(prev.end, cur.end);
                comb.confidence = MAX(prev.confidence, cur.confidence);
                if (!comb.segmentID.length && cur.segmentID.length) comb.segmentID = cur.segmentID;
                comb.verified = prev.verified || cur.verified;
                NSMutableOrderedSet *cats = [NSMutableOrderedSet orderedSetWithArray:prev.categories ?: @[prev.category]];
                [cats addObjectsFromArray:cur.categories ?: @[cur.category]];
                comb.categories = cats.array;
                merged[merged.count - 1] = comb;
                continue;
            }
        }
        [merged addObject:[cur copy]];
    }
    return merged;
}

// Look-ahead full-ad cue analyzer (MeowTok 1.3.0):
//  • Bridges up to 12 s of descriptive middle sentences between ad start ("Спонсор ролика ...") and CTA ("промокод / ссылка в шапке")
//    so a 20-second ad is skipped in ONE clean jump instead of cutting off after 3 seconds.
//  • Enforces minimum real ad duration (>= 4.5 s generic/context, >= 3.5 s explicit brand) to kill ALL 1-3 s false blips!
static NSArray<CLDSponsorSegment *> *CLDAnalyzeCues(NSArray<CLDCue *> *cues, NSString *videoID, NSString *lang, NSString *descHint) {
    if (!cues.count) return @[];
    id extraObj = [CLDSettings.shared objectForKey:@"sponsor.extra"];
    NSMutableArray *extra = [NSMutableArray array];
    if ([extraObj isKindOfClass:NSArray.class]) for (id k in extraObj) if ([k isKindOfClass:NSString.class]) [extra addObject:CLDFold(k)];
    for (NSString *k in CLDSponsorPhrases()) [extra addObject:CLDFold(k)];
    double maxLen = CLDSponsorMaxMergeSec();

    NSMutableArray<CLDSponsorSegment *> *raw = [NSMutableArray array];
    for (NSUInteger i = 0; i < cues.count; i++) {
        // ±2 cue context window (within 7 s)
        NSMutableString *win = [NSMutableString stringWithString:cues[i].text ?: @""];
        for (NSInteger k = (NSInteger)i - 2; k <= (NSInteger)i + 2; k++) {
            if (k < 0 || k >= (NSInteger)cues.count || k == (NSInteger)i) continue;
            CLDCue *nb = cues[(NSUInteger)k];
            if (fabs(nb.start - cues[i].start) <= 7.0) [win appendFormat:@" %@", nb.text ?: @""];
        }
        double conf = 0;
        NSString *sid = CLDClassifyCue(cues[i].text, win, extra, descHint, &conf);
        if (!sid || conf < 0.78) continue;

        double s = cues[i].start, e = cues[i].end;
        NSInteger firstIdx = (NSInteger)i;
        // Walk backwards up to 2 cues for lead-in ("Спонсор ролика...", "Перед началом видео...")
        for (NSInteger prev = (NSInteger)i - 1; prev >= 0 && prev >= (NSInteger)i - 2; prev--) {
            CLDCue *pc = cues[(NSUInteger)prev];
            if (s - pc.end <= 3.5 && (CLDLeadIn(pc.text) || CLDAdTalk(pc.text))) { s = pc.start; firstIdx = prev; }
            else break;
        }
        // If an explicit brand/banner ad was preceded by a silent/music-only caption gap >= 1.4 s
        // (e.g., case roulette spinning visually before the voice names the sponsor), pull start into that banner intro!
        BOOL isBannerCat = ([sid isEqualToString:@"rubup"] || [sid isEqualToString:@"musordrop"] || [sid isEqualToString:@"natriavpn"]
                            || [sid isEqualToString:@"cases"] || [sid isEqualToString:@"vpn"] || [sid isEqualToString:@"betting"]);
        if (isBannerCat && s > 0.5) {
            double prevEnd = firstIdx > 0 ? cues[(NSUInteger)(firstIdx - 1)].end : 0.0;
            double gap = s - prevEnd;
            if (gap >= 1.4) {
                s = MAX(0.0, s - MIN(2.5, gap - 0.15));
            }
        }
        // Look-ahead bridging: scan forward up to maxLen allowing <= 12 s of descriptive sentences between ad cues!
        NSUInteger lastAdIdx = i;
        double lastAdEnd = e;
        NSInteger adCueCount = 1;
        NSInteger totalHard = CLDHardAdHits(CLDFold(cues[i].text ?: @""));
        for (NSUInteger k = i + 1; k < cues.count; k++) {
            CLDCue *c = cues[k];
            if (c.end - s > maxLen) break;
            if (c.start - lastAdEnd > 12.0) break;
            NSString *cf = CLDFold(c.text ?: @"");
            double nextConf = 0;
            NSString *nextCat = CLDClassifyCue(c.text, nil, extra, descHint, &nextConf);
            NSInteger h = CLDHardAdHits(cf);
            BOOL isAdCue = (nextCat != nil) || (h >= 1) || (CLDSoftAdHits(cf) >= 1) || CLDLeadIn(c.text) || CLDHasBrandTrigger(cf, nil);
            if (isAdCue) {
                lastAdEnd = c.end;
                lastAdIdx = k;
                adCueCount++;
                totalHard += h;
                if (nextConf > conf) conf = nextConf;
                if ([sid isEqualToString:@"generic"] && nextCat && ![nextCat isEqualToString:@"generic"]) sid = nextCat;
            }
        }
        e = lastAdEnd;

        // Custom user phrase skip length override
        BOOL isUserPhrase = NO;
        NSInteger skipSec = [CLDSettings.shared integerForKey:@"sponsor.phraseSkip"];
        if (skipSec <= 0) skipSec = 15;
        for (NSString *ph in CLDSponsorPhrases()) {
            if ([CLDFold(sid) isEqualToString:CLDFold(ph)]) {
                isUserPhrase = YES;
                e = MAX(e, s + (double)skipSec);
                break;
            }
        }

        // Explicit known sponsor banners (Rubup / Musor Drop / Natria VPN) often have only 1–2 spoken/captioned words
        // while the banner music keeps playing — extend short caption hits to their real banner duration!
        BOOL isExplicitBrand = ([sid isEqualToString:@"rubup"] || [sid isEqualToString:@"musordrop"] || [sid isEqualToString:@"natriavpn"]);
        if ([sid isEqualToString:@"rubup"])     e = MAX(e, s + 5.1);
        else if ([sid isEqualToString:@"musordrop"]) e = MAX(e, s + 6.0);
        else if ([sid isEqualToString:@"natriavpn"]) e = MAX(e, s + 7.2);

        // Minimum real ad duration filter — blocks 1-3 s false blips on generic talk while ALWAYS catching explicit brands!
        double minDur = isUserPhrase ? 2.5 : (isExplicitBrand ? 1.5 : ((adCueCount >= 2 || totalHard >= 2) ? 3.5 : 4.5));
        if (e - s >= minDur) {
            CLDSponsorSegment *seg = [CLDSponsorSegment new];
            seg.videoID = videoID;
            seg.start = s;
            seg.end = e;
            seg.category = sid;
            seg.categories = @[sid];
            seg.source = @"subtitles";
            seg.language = lang ?: @"ru";
            // Boost confidence when multiple cues across a real ad span (>= 6 s) confirm the integration.
            if (adCueCount >= 2 && (e - s) >= 6.0) conf = MIN(0.97, conf + 0.04);
            seg.confidence = conf;
            seg.verified = NO;
            [raw addObject:seg];
        }
        i = lastAdIdx;
    }
    return raw;
}

#pragma mark - state & Cloudflare Workers sync

static NSString *gAweme;
static BOOL gIsOfficialAd = NO;
static NSArray<CLDSponsorSegment *> *gRawSegments;
static NSArray<CLDSponsorSegment *> *gMergedSegments;
static NSArray<CLDCue *> *gLastCues;
static double gDuration = 0;
static NSMutableSet<NSNumber *> *gLetPlay;
static NSMutableSet<NSNumber *> *gPrompted;
static __weak UIViewController *gFeedVC;
static __weak id gActiveEngine;
static __weak id gLastSeenEngine;
static __weak UISlider *gActiveSlider;
static CFTimeInterval gSkipAt = 0;
static NSTimer *gPollTimer;
static NSString *gAuthor;               // author uid of the current video (adaptive learning prior)
static NSString *gDescHint;             // sponsor hint found in the description
static CFTimeInterval gSeekBusyUntil = 0; // a confirmed seek is in flight

static double CLDEngineTime(id e, NSString *key) {
    if (!e) return -1;
    SEL s = NSSelectorFromString(key);
    if (![e respondsToSelector:s]) return -1;
    Method m = class_getInstanceMethod([e class], s);
    char t[8] = {0};
    if (m) method_getReturnType(m, t, sizeof t);
    if (t[0] == 'd') return ((double (*)(id, SEL))objc_msgSend)(e, s);
    if (t[0] == 'f') return ((float (*)(id, SEL))objc_msgSend)(e, s);
    return -1;
}

id CLDPlayingEngine(void);
static id CLDCurrentEngine(void) {
    // Always prefer the visibly playing engine on keyWindow first — gActiveEngine can point to a paused/preloaded cell!
    id playing = CLDPlayingEngine();
    if (playing && CLDEngineTime(playing, @"currentPlaybackTime") >= 0) return playing;
    id e = gActiveEngine;
    if (e && CLDEngineTime(e, @"currentPlaybackTime") >= 0) return e;
    return playing ?: e;
}

static void CLDSponsorPollTimerTick(void);
static void CLDRebuildActiveSegments(void) {
    if (!gRawSegments.count) {
        gMergedSegments = nil;
    } else {
        NSMutableArray<CLDSponsorSegment *> *active = [NSMutableArray array];
        for (CLDSponsorSegment *s in gRawSegments) {
            if ([CLDSponsorIDs() containsObject:s.category] && !CLDSponsorEnabled(s.category)) continue;
            [active addObject:s];
        }
        gMergedSegments = CLDMergeSegments(active, gLastCues);
    }
    [NSNotificationCenter.defaultCenter postNotificationName:CLDSponsorBlocksDidUpdateNotification object:nil];
    if (gMergedSegments.count) {
        // Immediately evaluate current playback position (0 ms delay for intro ads at 0.0 s!).
        CLDSponsorPollTimerTick();
    }
}

// Merge incoming segments without duplicating overlapping intervals.
static void CLDAdoptSegments(NSString *aid, NSArray<CLDSponsorSegment *> *incoming, BOOL persistSQLite) {
    if (!incoming.count || ![gAweme isEqualToString:aid]) return;
    NSMutableArray<CLDSponsorSegment *> *all = gRawSegments ? [gRawSegments mutableCopy] : [NSMutableArray array];
    BOOL added = NO;
    for (CLDSponsorSegment *inc in incoming) {
        BOOL dup = NO;
        for (NSUInteger i = 0; i < all.count; i++) {
            CLDSponsorSegment *ex = all[i];
            if (fabs(ex.start - inc.start) <= 3.0 && fabs(ex.end - inc.end) <= 3.0) {
                dup = YES;
                // Prefer verified / audio_prescan timing when it catches an earlier ad start!
                if (inc.verified && (inc.start < ex.start - 0.15 || inc.end > ex.end + 0.15)) {
                    CLDSponsorSegment *upd = [ex copy];
                    upd.start = MIN(ex.start, inc.start);
                    upd.end = MAX(ex.end, inc.end);
                    upd.verified = YES;
                    upd.confidence = MAX(ex.confidence, inc.confidence);
                    all[i] = upd;
                    added = YES;
                }
                break;
            }
        }
        if (!dup) { [all addObject:inc]; added = YES; }
    }
    if (added || !gRawSegments.count) {
        gRawSegments = all;
        if (persistSQLite) [[CLDSponsorDB shared] saveSegments:all forVideoID:aid];
        CLDRebuildActiveSegments();
    }
}

// Real YouTube SponsorBlock API: POST /api/skipSegments (with videoDuration anti-full-video validation).
static void CLDUploadSegmentToCloud(CLDSponsorSegment *seg, double videoDur, void (^done)(BOOL ok, NSString *msg)) {
    if (!seg.videoID.length || !CLDIsSafeSkipRange(seg.start, seg.end, videoDur)) {
        if (done) done(NO, CLDL(@"Отрезок не может покрывать всё видео целиком."));
        return;
    }
    NSString *cat = [CLDSponsorIDs() containsObject:seg.category] ? seg.category : @"sponsor";
    NSDictionary *payload = @{
        @"videoID": seg.videoID,
        @"userID": CLDSponsorDeviceID(),
        @"videoDuration": @(videoDur > 0 ? videoDur : 0),
        @"source": seg.source ?: @"manual_user",
        @"language": seg.language ?: @"ru",
        @"confidence": @(seg.confidence > 0 ? seg.confidence : 0.96),
        @"segments": @[@{
            @"segment": @[@(seg.start), @(seg.end)],
            @"category": cat,
            @"actionType": @"skip",
        }],
    };
    NSData *body = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (!body) { if (done) done(NO, @"JSON error"); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kSponsorAPI stringByAppendingString:@"/api/skipSegments"]]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 8.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        BOOL ok = !e && code >= 200 && code < 300;
        NSString *msg = ok ? CLDL(@"Сегмент сохранён и отправлен в базу SponsorBlock (Cloudflare).") : (e.localizedDescription ?: [NSString stringWithFormat:@"HTTP %ld", (long)code]);
        if (done) dispatch_async(dispatch_get_main_queue(), ^{ done(ok, msg); });
    }] resume];
}

// Real YouTube SponsorBlock API: POST /api/voteOnSponsorTime (type: 1=upvote, 0=downvote).
static void CLDSendVoteToCloud(NSString *videoID, NSString *segmentID, NSInteger voteType) {
    if (!CLDSponsorCloudOn() || !videoID.length || !segmentID.length) return;
    NSDictionary *payload = @{
        @"videoID": videoID,
        @"UUID": segmentID,
        @"userID": CLDSponsorDeviceID(),
        @"type": @(voteType),
    };
    NSData *body = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (!body) return;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kSponsorAPI stringByAppendingString:@"/api/voteOnSponsorTime"]]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 8.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(__unused NSData *d, __unused NSURLResponse *r, __unused NSError *e) {}] resume];
}

// Real YouTube SponsorBlock API: POST /api/viewedVideoSponsorTime (increment skip count).
static void CLDSendViewedToCloud(NSString *videoID, NSString *segmentID) {
    if (!CLDSponsorCloudOn() || !videoID.length || !segmentID.length) return;
    NSDictionary *payload = @{ @"videoID": videoID, @"UUID": segmentID };
    NSData *body = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (!body) return;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kSponsorAPI stringByAppendingString:@"/api/viewedVideoSponsorTime"]]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 5.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(__unused NSData *d, __unused NSURLResponse *r, __unused NSError *e) {}] resume];
}

// Real YouTube SponsorBlock Privacy-Preserving Hash-Prefix Lookup:
// Computes SHA-256(videoID), sends ONLY the first 4 hex chars to /api/skipSegments/:prefix (k-anonymity!),
// and filters locally by exact videoID / full SHA-256 hash.
static void CLDFetchCloudSegments(NSString *aid) {
    if (!CLDSponsorCloudOn() || !aid.length) return;
    NSString *fullHash = CLDSHA256Hex(aid);
    NSString *prefix = [fullHash substringToIndex:4];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/api/skipSegments/%@", kSponsorAPI, prefix]];
    if (!url) return;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 5.0;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        if (e || code != 200 || !d.length) return;
        id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if (![obj isKindOfClass:NSArray.class]) return;
        NSArray *list = nil;
        for (id entry in (NSArray *)obj) {
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            NSString *vid = entry[@"videoID"];
            NSString *h = entry[@"hash"];
            if (([vid isKindOfClass:NSString.class] && [vid isEqualToString:aid]) ||
                ([h isKindOfClass:NSString.class] && [h.lowercaseString isEqualToString:fullHash])) {
                if ([entry[@"segments"] isKindOfClass:NSArray.class]) list = entry[@"segments"];
                break;
            }
        }
        if (!list.count) return;
        NSMutableArray<CLDSponsorSegment *> *out = [NSMutableArray array];
        for (id it in list) {
            if (![it isKindOfClass:NSDictionary.class]) continue;
            NSArray *pair = [it[@"segment"] isKindOfClass:NSArray.class] ? it[@"segment"] : nil;
            id p0 = pair.count >= 2 ? pair[0] : it[@"start"];
            id p1 = pair.count >= 2 ? pair[1] : it[@"end"];
            if (![p0 respondsToSelector:@selector(doubleValue)] || ![p1 respondsToSelector:@selector(doubleValue)]) continue;
            double st = [p0 doubleValue];
            double en = [p1 doubleValue];
            if (!isfinite(st) || !isfinite(en) || st < 0 || en <= st + 1.0 || en > 36000.0) continue;
            NSString *rawCat = [it[@"category"] isKindOfClass:NSString.class] ? it[@"category"] : @"generic";
            if ([rawCat isEqualToString:@"sponsor"]) rawCat = @"generic";
            else if ([rawCat isEqualToString:@"selfpromo"] || [rawCat isEqualToString:@"interaction"]) rawCat = @"outro";
            CLDSponsorSegment *seg = [CLDSponsorSegment new];
            seg.segmentID = [it[@"UUID"] isKindOfClass:NSString.class] ? it[@"UUID"] : ([it[@"id"] isKindOfClass:NSString.class] ? it[@"id"] : nil);
            seg.videoID = aid;
            seg.start = st;
            seg.end = en;
            seg.category = rawCat;
            seg.categories = @[seg.category];
            seg.source = @"cloud";
            seg.language = [it[@"language"] isKindOfClass:NSString.class] ? it[@"language"] : @"ru";
            id confObj = it[@"confidence"], verObj = it[@"verified"], votObj = it[@"votes"];
            double conf = [confObj respondsToSelector:@selector(doubleValue)] ? [confObj doubleValue] : 0;
            seg.confidence = (isfinite(conf) && conf > 0) ? MIN(1.0, conf) : 0.95;
            seg.verified = ([verObj respondsToSelector:@selector(boolValue)] && [verObj boolValue]) ||
                           ([votObj respondsToSelector:@selector(integerValue)] && [votObj integerValue] >= 1);
            [out addObject:seg];
        }
        if (out.count) {
            dispatch_async(dispatch_get_main_queue(), ^{
                CLDAdoptSegments(aid, out, YES);
                CLDLog(@"sponsorblock hash-prefix: loaded %lu segment(s) for %@", (unsigned long)out.count, aid);
            });
        }
    }] resume];
}

// Exported helpers for Settings UI (2-tap YouTube-style live marker & status).
static NSString *gMarkVideoID;
static double gMarkStart = -1;

NSString *CLDSponsorCurrentVideoID(void) { return gAweme; }
double CLDSponsorCurrentTime(void) {
    id e = CLDCurrentEngine();
    double t = CLDEngineTime(e, @"currentPlaybackTime");
    if (t >= 0) return t;
    UISlider *s = gActiveSlider;
    if (s && gDuration > 0 && s.maximumValue > s.minimumValue) {
        return (s.value - s.minimumValue) / (s.maximumValue - s.minimumValue) * gDuration;
    }
    return 0;
}
double CLDSponsorCurrentDuration(void) {
    if (gDuration > 0) return gDuration;
    double d = CLDEngineTime(CLDCurrentEngine(), @"duration");
    return d > 0 ? d : 0;
}
double CLDSponsorMarkStartTime(void) {
    if (!gAweme.length || !gMarkVideoID.length || ![gAweme isEqualToString:gMarkVideoID]) return -1;
    return gMarkStart;
}
void CLDSponsorSetMarkStart(void) {
    if (!gAweme.length) return;
    gMarkVideoID = [gAweme copy];
    gMarkStart = MAX(0, CLDSponsorCurrentTime());
}
void CLDSponsorClearMarkStart(void) {
    gMarkVideoID = nil;
    gMarkStart = -1;
}
NSString *CLDSponsorLiveStatus(void) {
    if (!gAweme.length) return CLDL(@"Открой любое видео в ленте");
    NSUInteger n = gMergedSegments.count;
    return [NSString stringWithFormat:CLDL(@"Видео %@ · сегментов: %lu · %.0f/%.0f с"),
            gAweme, (unsigned long)n, CLDSponsorCurrentTime(), CLDSponsorCurrentDuration()];
}
static NSArray<NSString *> *CLDExtractLearnedPhrases(double start, double end) {
    static NSSet<NSString *> *stops;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        stops = [NSSet setWithArray:@[@"это", @"как", @"что", @"для", @"или", @"при", @"под", @"над", @"уже", @"еще",
                                      @"тут", @"там", @"вот", @"все", @"всё", @"мне", @"тебе", @"вам", @"нас", @"вас",
                                      @"просто", @"очень", @"привет", @"ребята", @"короче", @"сегодня", @"видео",
                                      @"the", @"and", @"for", @"with", @"this", @"that", @"from", @"your", @"have"]];
    });
    NSMutableOrderedSet<NSString *> *out = [NSMutableOrderedSet orderedSet];
    for (CLDCue *c in gLastCues) {
        if (c.end < start - 1.5 || c.start > end + 1.5) continue;
        NSString *clean = CLDFold(c.text ?: @"");
        NSArray<NSString *> *words = [clean componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet];
        NSMutableArray<NSString *> *good = [NSMutableArray array];
        for (NSString *w in words) {
            if (w.length >= 3 && ![stops containsObject:w]) [good addObject:w];
        }
        // Extract distinctive 2-word ad phrases (e.g. «промокод скидка», «скачай приложение», «лучший впн»).
        for (NSUInteger i = 0; i + 1 < good.count && out.count < 6; i++) {
            NSString *bi = [NSString stringWithFormat:@"%@ %@", good[i], good[i + 1]];
            if (bi.length >= 6 && bi.length <= 44) [out addObject:bi];
        }
        if (out.count >= 6) break;
    }
    return out.array;
}

static void CLDApplyLearnedPack(NSDictionary *doc) {
    if (![doc isKindOfClass:NSDictionary.class]) return;
    NSArray *fps = [doc[@"fingerprints"] isKindOfClass:NSArray.class] ? doc[@"fingerprints"] : @[];
    NSArray *phs = [doc[@"phrases"] isKindOfClass:NSArray.class] ? doc[@"phrases"] : @[];
    @synchronized(CLDSettings.class) {
        gLearnedFPs = fps;
        gLearnedPhrases = phs;
    }
    CLDSponsorAudioSetLearned(fps);
}

static void CLDLoadCachedLearnedPack(void) {
    // Migration v3 (MeowTok 1.3.1): purge any legacy unvalidated silence fingerprints from local cache!
    if ([CLDSettings.shared integerForKey:@"sponsor.learnedVer"] < 3) {
        [CLDSettings.shared setObject:@{ @"fingerprints": @[], @"phrases": @[] } forKey:@"sponsor.learnedPack"];
        [CLDSettings.shared setInteger:3 forKey:@"sponsor.learnedVer"];
        CLDApplyLearnedPack(@{ @"fingerprints": @[], @"phrases": @[] });
        return;
    }
    id cached = [CLDSettings.shared objectForKey:@"sponsor.learnedPack"];
    if ([cached isKindOfClass:NSDictionary.class]) CLDApplyLearnedPack(cached);
}

static NSDictionary *CLDSanitizeLearnedPack(NSDictionary *doc) {
    if (![doc isKindOfClass:NSDictionary.class]) return @{ @"fingerprints": @[], @"phrases": @[] };
    NSMutableArray *cleanFPs = [NSMutableArray array];
    NSArray *fps = [doc[@"fingerprints"] isKindOfClass:NSArray.class] ? doc[@"fingerprints"] : @[];
    for (id item in fps) {
        if (cleanFPs.count >= 256) break;
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSString *b64 = [item[@"fp_b64"] isKindOfClass:NSString.class] ? item[@"fp_b64"] : nil;
        if (!b64.length || b64.length > 65536) continue;
        NSString *cat = [item[@"category"] isKindOfClass:NSString.class] ? item[@"category"] : @"generic";
        double dur = [item[@"dur"] respondsToSelector:@selector(doubleValue)] ? [item[@"dur"] doubleValue] : 0;
        NSInteger votes = [item[@"votes"] respondsToSelector:@selector(integerValue)] ? [item[@"votes"] integerValue] : 1;
        if (!isfinite(dur) || dur < 0 || dur > 600) dur = 0;
        [cleanFPs addObject:@{ @"category": cat, @"dur": @(dur), @"fp_b64": b64, @"votes": @(votes) }];
    }
    NSMutableArray *cleanPhs = [NSMutableArray array];
    NSArray *phs = [doc[@"phrases"] isKindOfClass:NSArray.class] ? doc[@"phrases"] : @[];
    for (id item in phs) {
        if (cleanPhs.count >= 512) break;
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSString *ph = [item[@"phrase"] isKindOfClass:NSString.class] ? item[@"phrase"] : nil;
        if (ph.length < 3 || ph.length > 120) continue;
        NSString *cat = [item[@"category"] isKindOfClass:NSString.class] ? item[@"category"] : @"generic";
        NSInteger votes = [item[@"votes"] respondsToSelector:@selector(integerValue)] ? [item[@"votes"] integerValue] : 1;
        [cleanPhs addObject:@{ @"phrase": ph, @"category": cat, @"votes": @(votes) }];
    }
    return @{ @"fingerprints": [cleanFPs copy], @"phrases": [cleanPhs copy] };
}

static void CLDSponsorAudioSync(void);
void CLDSponsorRefreshLearned(void (^done)(BOOL ok)) {
    if (!CLDSponsorCloudOn()) { if (done) done(NO); return; }
    NSURL *url = [NSURL URLWithString:[kSponsorAPI stringByAppendingString:@"/api/v1/learned"]];
    if (!CLDIsSafeHTTPSURL(url)) { if (done) done(NO); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 8.0;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        if (e || code != 200 || !d.length || d.length > 2 * 1024 * 1024) {
            if (done) dispatch_async(dispatch_get_main_queue(), ^{ done(NO); });
            return;
        }
        id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if (![obj isKindOfClass:NSDictionary.class]) {
            if (done) dispatch_async(dispatch_get_main_queue(), ^{ done(NO); });
            return;
        }
        NSDictionary *clean = CLDSanitizeLearnedPack(obj);
        dispatch_async(dispatch_get_main_queue(), ^{
            [CLDSettings.shared setQuietObject:clean forKey:@"sponsor.learnedPack"];
            CLDApplyLearnedPack(clean);
            if (CLDSponsorOn()) CLDSponsorAudioSync();
            CLDLog(@"tiktokblock learn: synced %lu audio FP(s), %lu phrase(s)",
                   (unsigned long)gLearnedFPs.count, (unsigned long)gLearnedPhrases.count);
            if (done) done(YES);
        });
    }] resume];
}

static void CLDSendLearnSignal(NSString *category, double duration, NSString *fpB64, NSArray<NSString *> *phrases) {
    if (!CLDSponsorAutoLearnOn()) return;
    if (!fpB64.length && !phrases.count) return;
    // Update local learned model immediately so it works on the very next video!
    NSMutableArray *newFPs = nil;
    NSMutableArray *newPhs = nil;
    @synchronized(CLDSettings.class) {
        newFPs = gLearnedFPs ? [gLearnedFPs mutableCopy] : [NSMutableArray array];
        newPhs = gLearnedPhrases ? [gLearnedPhrases mutableCopy] : [NSMutableArray array];
    }
    if (fpB64.length) {
        BOOL dup = NO;
        for (NSDictionary *x in newFPs) if ([x[@"fp_b64"] isEqualToString:fpB64]) { dup = YES; break; }
        if (!dup) [newFPs addObject:@{ @"category": category ?: @"generic", @"dur": @(duration), @"fp_b64": fpB64, @"votes": @1 }];
        while (newFPs.count > 256) [newFPs removeObjectAtIndex:0];
    }
    for (NSString *p in phrases) {
        BOOL dup = NO;
        for (NSDictionary *x in newPhs) if ([x[@"phrase"] isEqualToString:p]) { dup = YES; break; }
        if (!dup) [newPhs addObject:@{ @"phrase": p, @"category": category ?: @"generic", @"votes": @1 }];
        while (newPhs.count > 512) [newPhs removeObjectAtIndex:0];
    }
    NSDictionary *localDoc = @{ @"fingerprints": newFPs, @"phrases": newPhs };
    [CLDSettings.shared setQuietObject:localDoc forKey:@"sponsor.learnedPack"];
    CLDApplyLearnedPack(localDoc);
    if (CLDSponsorOn()) CLDSponsorAudioSync();

    if (!CLDSponsorCloudOn()) return;
    NSMutableDictionary *payload = [@{
        @"category": [CLDSponsorIDs() containsObject:category] ? category : @"generic",
        @"duration": @(duration),
        @"device_id": CLDSponsorDeviceID(),
    } mutableCopy];
    if (fpB64.length) payload[@"fp_b64"] = fpB64;
    if (phrases.count) payload[@"phrases"] = phrases;
    NSData *body = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (!body) return;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kSponsorAPI stringByAppendingString:@"/api/v1/learn"]]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 8.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(__unused NSData *d, __unused NSURLResponse *r, __unused NSError *e) {}] resume];
}

NSString *CLDSponsorLearnedSummary(void) {
    NSUInteger fpCnt = 0, phCnt = 0;
    @synchronized(CLDSettings.class) {
        fpCnt = gLearnedFPs.count;
        phCnt = gLearnedPhrases.count;
    }
    return [NSString stringWithFormat:CLDL(@"%lu звуков · %lu фраз"),
            (unsigned long)fpCnt, (unsigned long)phCnt];
}

void CLDSponsorSubmitManual(double start, double end, NSString *category, void (^done)(BOOL ok, NSString *msg)) {
    NSString *aid = gAweme;
    if (!aid.length) { if (done) done(NO, CLDL(@"Сначала открой видео в ленте.")); return; }
    double dur = CLDSponsorCurrentDuration();
    double st = MAX(0, start), en = MAX(st + 1.0, end);
    if (dur > 0) en = MIN(en, dur);
    if (!CLDIsSafeSkipRange(st, en, dur)) {
        if (done) done(NO, CLDL(@"Отрезок покрывает всё видео целиком — укажи только рекламную вставку."));
        return;
    }
    CLDSponsorSegment *seg = [CLDSponsorSegment new];
    seg.videoID = aid;
    seg.start = st;
    seg.end = en;
    seg.category = category.length ? category : @"generic";
    seg.categories = @[seg.category];
    seg.source = @"manual_user";
    seg.language = @"ru";
    seg.confidence = 0.98;
    seg.verified = YES;
    CLDAdoptSegments(aid, @[seg], YES);

    // Self-learning: capture live audio fingerprint ONLY when playback is actually inside [st, en]
    // so marking an older timestamp never poisons the model with unrelated video audio.
    double curPlay = CLDSponsorCurrentTime();
    BOOL inMarkedWindow = (curPlay >= seg.start + 1.5 && curPlay <= seg.end + 1.0);
    NSString *fpB64 = (CLDSponsorAutoLearnOn() && inMarkedWindow) ? CLDSponsorAudioCaptureFingerprint(4.0) : nil;
    NSArray<NSString *> *phrases = CLDSponsorAutoLearnOn() ? CLDExtractLearnedPhrases(seg.start, seg.end) : @[];
    if (fpB64.length || phrases.count) {
        CLDSendLearnSignal(seg.category, seg.end - seg.start, fpB64, phrases);
    }

    NSString *learnNote = (fpB64.length && phrases.count)
        ? CLDL(@"\nSponsorBlock также запомнил звук и фразы этой рекламы для других видео.")
        : fpB64.length
            ? CLDL(@"\nSponsorBlock запомнил звук этой рекламы для других видео.")
            : phrases.count
                ? CLDL(@"\nSponsorBlock запомнил фразы этой рекламы для других видео.")
                : @"";

    if (CLDSponsorCloudOn()) {
        CLDUploadSegmentToCloud(seg, dur, ^(BOOL ok, NSString *msg) {
            if (done) done(ok, [msg stringByAppendingString:learnNote]);
        });
    } else {
        if (done) done(YES, [CLDL(@"Сегмент сохранён локально в SQLite.") stringByAppendingString:learnNote]);
    }
}

#pragma mark - adaptive auto-learning model v2 (on-device, learns from what the user does)
//  • Tail learning: after an auto-skip, if the user still scrubs forward within 6 s, the ad was longer —
//    the real length per category is learned (EMA) and used for every next skip of that sponsor.
//  • Missed-ad learning: a manual forward scrub over an unskipped region with ad evidence (subtitles CTA,
//    brand word, description hint, author history, or a recurring same-length scrub from that author)
//    becomes a segment + an audio fingerprint + phrases, so the next video with that ad is caught.
//  • Negative learning: «Вернуться» / 👎 raise the bar for that category (fewer false skips).
//  • Author prior: authors that run integrations get a wider/faster audio pre-scan and a lower threshold.

static NSMutableDictionary *CLDLearnModel(void) {
    static NSMutableDictionary *m;
    if (!m) {
        id v = [CLDSettings.shared objectForKey:@"sponsor.learnModel"];
        m = [v isKindOfClass:NSDictionary.class] ? [v mutableCopy] : [NSMutableDictionary dictionary];
    }
    return m;
}
static void CLDLearnSave(void) {
    NSMutableDictionary *m = CLDLearnModel();
    NSDictionary *a = m[@"authors"];
    if ([a isKindOfClass:NSDictionary.class] && a.count > 500) m[@"authors"] = @{};
    NSDictionary *w = m[@"weak"];
    if ([w isKindOfClass:NSDictionary.class] && w.count > 300) m[@"weak"] = @{};
    [CLDSettings.shared setQuietObject:[m copy] forKey:@"sponsor.learnModel"];
}
static NSMutableDictionary *CLDLearnBucket(NSString *name) {
    NSMutableDictionary *m = CLDLearnModel();
    NSMutableDictionary *b = [m[name] isKindOfClass:NSDictionary.class] ? [m[name] mutableCopy] : [NSMutableDictionary dictionary];
    m[name] = b;
    return b;
}
static void CLDLearnBump(NSString *bucket, NSString *key, NSInteger delta) {
    if (!key.length) return;
    NSMutableDictionary *b = CLDLearnBucket(bucket);
    NSInteger v = MAX(0, MIN(999, [b[key] integerValue] + delta));
    b[key] = @(v);
    CLDLearnSave();
}
static NSInteger CLDAuthorAdScore(NSString *uid) {
    if (!uid.length) return 0;
    id b = CLDLearnModel()[@"authors"];
    return [b isKindOfClass:NSDictionary.class] ? [b[uid] integerValue] : 0;
}
// Higher = stricter (fewer false skips) for a category users keep rejecting.
static double CLDLearnPenalty(NSString *cat) {
    NSString *k = cat.length ? cat : @"generic";
    id neg = CLDLearnModel()[@"neg"], pos = CLDLearnModel()[@"pos"];
    double n = [neg isKindOfClass:NSDictionary.class] ? [neg[k] doubleValue] : 0;
    double p = [pos isKindOfClass:NSDictionary.class] ? [pos[k] doubleValue] : 0;
    return MAX(0.0, MIN(0.15, (n - p * 0.5) * 0.03));
}
static double CLDBrandDefaultDur(NSString *sid) {
    if ([sid isEqualToString:@"rubup"]) return 5.1;
    if ([sid isEqualToString:@"musordrop"]) return 6.0;
    if ([sid isEqualToString:@"natriavpn"]) return 7.2;
    return 0;
}
// Learned real ad length for a category (0 = unknown).
static double CLDLearnedBrandDur(NSString *sid) {
    double def = CLDBrandDefaultDur(sid);
    id d = CLDLearnModel()[@"dur"];
    double v = [d isKindOfClass:NSDictionary.class] ? [d[sid ?: @"generic"] doubleValue] : 0;
    if (v >= 1.5 && v <= 60.0) return def > 0 ? MAX(def * 0.8, v) : v;
    return def;
}
static void CLDLearnBrandDur(NSString *sid, double observed) {
    if (!sid.length || observed < 1.5 || observed > 60.0) return;
    NSMutableDictionary *d = CLDLearnBucket(@"dur");
    double old = [d[sid] doubleValue];
    double nv = old > 0 ? old * 0.6 + observed * 0.4 : MAX(observed, CLDBrandDefaultDur(sid));
    d[sid] = @(round(nv * 10.0) / 10.0);
    CLDLearnSave();
}

// Replace the segment that starts near `from` (± 3 s) with `seg`, persist and rebuild.
static void CLDReplaceSegment(NSString *aid, double from, CLDSponsorSegment *seg) {
    if (![gAweme isEqualToString:aid]) return;
    NSMutableArray<CLDSponsorSegment *> *kept = [NSMutableArray array];
    for (CLDSponsorSegment *s in gRawSegments) if (fabs(s.start - from) > 3.0) [kept addObject:s];
    [kept addObject:seg];
    gRawSegments = kept;
    [[CLDSponsorDB shared] saveSegments:kept forVideoID:aid];
    CLDRebuildActiveSegments();
}

// Post-skip watch window + playback observer state.
static NSString *gWatchAid, *gWatchCat;
static double gWatchFrom = 0, gWatchTo = 0;
static CFTimeInterval gWatchUntil = 0;
static double gObsT = -1;
static CFTimeInterval gObsAt = 0;
static BOOL gObsTracking = NO;
static NSMutableSet<NSString *> *gAuthorCounted;
static NSMutableSet<NSString *> *gLearnedThisVideo;

static void CLDLearnResetVideo(void) {
    gWatchAid = nil;
    gObsT = -1;
    gObsTracking = NO;
    gLearnedThisVideo = [NSMutableSet set];
}

static void CLDLearnAuthorHit(NSString *aid) {
    if (!gAuthor.length || !aid.length) return;
    if (!gAuthorCounted) gAuthorCounted = [NSMutableSet set];
    if ([gAuthorCounted containsObject:aid]) return;
    if (gAuthorCounted.count > 400) [gAuthorCounted removeAllObjects];
    [gAuthorCounted addObject:aid];
    CLDLearnBump(@"authors", gAuthor, 1);
}

// The user scrubbed forward right after our skip: the ad really ended at `newTo`.
static void CLDLearnExtend(NSString *cat, double from, double newTo, double dur) {
    double end = dur > 0 ? MIN(newTo, dur - 0.2) : newTo;
    if (!CLDIsSafeSkipRange(from, end, dur) || end - from > 75.0) return;
    NSString *c = cat.length ? cat : @"generic";
    CLDLearnBrandDur(c, end - from);
    CLDLearnBump(@"pos", c, 1);
    CLDSponsorSegment *seg = [CLDSponsorSegment new];
    seg.videoID = gAweme;
    seg.start = from;
    seg.end = end;
    seg.category = c;
    seg.categories = @[c];
    seg.source = @"auto_learn_tail";
    seg.language = @"ru";
    seg.confidence = 0.95;
    seg.verified = YES;
    CLDReplaceSegment(gAweme, from, seg);
    if (CLDSponsorCloudOn()) CLDUploadSegmentToCloud(seg, dur, nil);
    CLDLog(@"tiktokblock learn: %@ tail %.1f→%.1f s (learned len %.1f s)", c, from, end, CLDLearnedBrandDur(c));
}

// Manual forward scrub over a region we did not skip: decide if it was an ad and learn it.
static void CLDLearnMissed(double from, double to, double dur) {
    if (!CLDSponsorAutoLearnOn() || !gAweme.length) return;
    NSString *key = [NSString stringWithFormat:@"%.0f", from];
    if ([gLearnedThisVideo containsObject:key]) return;
    NSInteger evidence = 0;
    NSString *cat = gDescHint.length ? gDescHint : @"generic";
    for (CLDCue *c in gLastCues) {
        if (c.end < from - 2.0 || c.start > to + 1.0) continue;
        NSString *f = CLDFold(c.text ?: @"");
        NSString *sid = nil;
        if (CLDHasBrandTrigger(f, &sid)) { evidence += 3; if (sid.length) cat = sid; }
        evidence += CLDHardAdHits(f) * 2 + MIN(2, CLDSoftAdHits(f));
        if (CLDLeadIn(c.text)) evidence += 1;
    }
    if (gDescHint.length) evidence += 1;
    if (CLDAuthorAdScore(gAuthor) >= 2) evidence += 1;
    // Recurring integration pattern: same author, similar scrub length on another video.
    double len = to - from;
    if (gAuthor.length) {
        NSMutableDictionary *weak = CLDLearnBucket(@"weak");
        NSArray *prev = [weak[gAuthor] isKindOfClass:NSArray.class] ? weak[gAuthor] : @[];
        for (NSDictionary *p in prev) {
            if (![p[@"v"] isEqualToString:gAweme] && fabs([p[@"len"] doubleValue] - len) <= 4.0) { evidence += 2; break; }
        }
        NSMutableArray *next = [prev mutableCopy];
        [next addObject:@{ @"v": gAweme, @"len": @(round(len)) }];
        while (next.count > 6) [next removeObjectAtIndex:0];
        weak[gAuthor] = next;
        CLDLearnSave();
    }
    if (evidence < 2) return;
    [gLearnedThisVideo addObject:key];
    double end = dur > 0 ? MIN(to, dur - 0.2) : to;
    if (!CLDIsSafeSkipRange(from, end, dur)) return;
    CLDSponsorSegment *seg = [CLDSponsorSegment new];
    seg.videoID = gAweme;
    seg.start = from;
    seg.end = end;
    seg.category = cat;
    seg.categories = @[cat];
    seg.source = @"auto_learn_scrub";
    seg.language = @"ru";
    seg.confidence = evidence >= 4 ? 0.94 : 0.88;
    seg.verified = evidence >= 4;
    CLDAdoptSegments(gAweme, @[seg], YES);
    CLDLearnAuthorHit(gAweme);
    CLDLearnBump(@"pos", cat, 1);
    // Capture audio fingerprint only if we haven't already played far past the scrubbed ad.
    double curT = CLDSponsorCurrentTime();
    NSString *fp = (curT >= 0 && curT <= end + 1.5) ? CLDSponsorAudioCaptureFingerprint(4.0) : nil;
    NSArray<NSString *> *phrases = CLDExtractLearnedPhrases(from, end);
    if (fp.length || phrases.count) CLDSendLearnSignal(cat, end - from, fp, phrases);
    if (evidence >= 4 && CLDSponsorCloudOn()) CLDUploadSegmentToCloud(seg, dur, nil);
    CLDLog(@"tiktokblock learn: missed ad %.1f→%.1f s (%@, evidence %ld, fp %d, phrases %lu)",
           from, end, cat, (long)evidence, fp.length > 0, (unsigned long)phrases.count);
}

static void CLDLearnNegative(NSString *cat, NSInteger weight) {
    gWatchAid = nil;
    CLDLearnBump(@"neg", cat.length ? cat : @"generic", weight);
    if (gAuthor.length && weight >= 2) CLDLearnBump(@"authors", gAuthor, -1);
}

static void CLDLearnWatchSkip(NSString *cat, double from, double to) {
    gWatchAid = [gAweme copy];
    gWatchCat = cat ?: @"generic";
    gWatchFrom = from;
    gWatchTo = to;
    gWatchUntil = CACurrentMediaTime() + 8.0;
}

// Called every poll tick (50 ms) with the real playback time.
static void CLDLearnObserve(double t, double dur) {
    CFTimeInterval now = CACurrentMediaTime();
    if (gActiveSlider.isTracking) { gObsTracking = YES; return; }
    double prev = gObsT;
    CFTimeInterval prevAt = gObsAt;
    BOOL wasTracking = gObsTracking;
    gObsT = t;
    gObsAt = now;
    gObsTracking = NO;
    if (prev < 0 || t < 0 || !gAweme.length || dur < 10.0) return;
    if (!wasTracking && now - prevAt > 0.6) return;      // paused / stale sample
    if (now - gSkipAt < 1.6 || now < gSeekBusyUntil) return; // our own seek
    double jump = t - prev - (wasTracking ? 0 : (now - prevAt));
    if (jump < 1.2) return;
    // A. Ad continued after our skip → learn the real end.
    if (gWatchAid && [gWatchAid isEqualToString:gAweme] && now < gWatchUntil
        && prev >= gWatchTo - 0.8 && prev <= gWatchTo + 6.0 && t - gWatchFrom <= 90.0) {
        NSString *cat = gWatchCat;
        double from = gWatchFrom;
        gWatchAid = nil;
        CLDLearnExtend(cat, from, t, dur);
        return;
    }
    // B. Missed ad → learn it.
    if (jump >= 3.0 && jump <= 75.0 && prev >= 0.4 && t < dur - 0.8) {
        for (CLDSponsorSegment *s in gMergedSegments) {
            if (s.start <= prev + 1.0 && s.end >= prev - 0.5) return;
        }
        CLDLearnMissed(prev, t, dur);
    }
}

// Exported to CLDSeekWave.x for yellow timeline markers.
NSArray<NSArray *> *CLDSponsorCurrentBlocks(double *outDuration) {
    double dur = CLDSponsorCurrentDuration();
    if (outDuration) *outDuration = dur;
    if (!CLDSponsorOn() || gIsOfficialAd || !gMergedSegments.count) return nil;
    if (![CLDSettings.shared boolForKey:@"sponsor.markers"]) return nil;
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:gMergedSegments.count];
    for (CLDSponsorSegment *s in gMergedSegments) {
        [out addObject:@[@(s.start), @(s.end), s.category ?: @"generic"]];
    }
    return out;
}

// Recursively extract an HTTP URL string from NSString, NSURL, NSArray, or TikTok AWEURLModel.
static NSString *CLDURLFromObj(id obj, int depth) {
    if (!obj || depth > 3) return nil;
    if ([obj isKindOfClass:NSString.class]) return [(NSString *)obj hasPrefix:@"http"] ? obj : nil;
    if ([obj isKindOfClass:NSURL.class]) {
        NSString *s = ((NSURL *)obj).absoluteString;
        return [s hasPrefix:@"http"] ? s : nil;
    }
    if ([obj isKindOfClass:NSArray.class]) {
        for (id it in (NSArray *)obj) {
            NSString *u = CLDURLFromObj(it, depth + 1);
            if (u) return u;
        }
        return nil;
    }
    for (NSString *k in @[@"url", @"captionUrl", @"subtitleUrl", @"originURLList", @"urlList", @"urlListArray"]) {
        id sub = CLDSafeKV(obj, k);
        NSString *u = CLDURLFromObj(sub, depth + 1);
        if (u) return u;
    }
    return nil;
}

// Extract caption URL from EVERY known TikTok 47.9.0 model path (including originalCaptionInfo / AWEURLModel).
static NSString *CLDExtractCaptionURL(id aweme) {
    NSMutableArray *candidates = [NSMutableArray array];
    id video = CLDSafeKV(aweme, @"video");
    NSArray *paths = @[
        @[video ?: (id)NSNull.null, @"cla", @"captionList"],
        @[video ?: (id)NSNull.null, @"claInfo", @"captionInfos"],
        @[video ?: (id)NSNull.null, @"claInfo", @"captionInfosArray"],
        @[video ?: (id)NSNull.null, @"claInfo", @"captionList"],
        @[video ?: (id)NSNull.null, @"captionModel", @"captionList"],
        @[video ?: (id)NSNull.null, @"subtitleInfos"],
        @[aweme, @"claInfo", @"captionInfos"],
        @[aweme, @"claInfo", @"captionList"],
    ];
    for (NSArray *p in paths) {
        id cur = p[0];
        if (cur == NSNull.null) continue;
        for (NSUInteger i = 1; i < p.count && cur; i++) {
            cur = CLDSafeKV(cur, p[i]);
        }
        if ([cur isKindOfClass:NSArray.class] && [cur count]) [candidates addObjectsFromArray:cur];
    }
    for (id host in video ? @[video, aweme] : @[aweme]) {
        for (NSString *k in @[@"originalCaptionInfo", @"originalCaptionModel", @"originalCaption"]) {
            id o = CLDSafeKV(host, k);
            if (o) [candidates addObject:o];
        }
    }
    if (video) {
        id cm = CLDSafeKV(video, @"captionModel");
        if (cm) {
            for (NSString *k in @[@"originalCaption", @"originalCaptionInfo", @"originalCaptionModel"]) {
                id o = CLDSafeKV(cm, k);
                if (o) [candidates addObject:o];
            }
        }
    }
    if (!candidates.count) return nil;

    id pick = nil;
    for (id c in candidates) {
        id orig = CLDSafeKV(c, @"isOriginalCaption");
        if ([orig respondsToSelector:@selector(boolValue)] && [orig boolValue]) { pick = c; break; }
    }
    if (!pick) {
        for (id c in candidates) {
            id l1 = CLDSafeKV(c, @"languageName"), l2 = CLDSafeKV(c, @"languageCode"), l3 = CLDSafeKV(c, @"lang");
            NSString *lang = [l1 description].lowercaseString ?: [l2 description].lowercaseString ?: [l3 description].lowercaseString ?: @"";
            if ([lang hasPrefix:@"ru"] || [lang hasPrefix:@"uk"] || [lang hasPrefix:@"en"]) { pick = c; break; }
        }
    }
    if (pick) {
        NSString *u = CLDURLFromObj(pick, 0);
        if (u) return u;
    }
    for (id c in candidates) {
        NSString *u = CLDURLFromObj(c, 0);
        if (u) return u;
    }
    return nil;
}

static NSString *CLDExtractDescSponsorHint(id aweme) {
    id d = CLDSafeKV(aweme, @"desc");
    NSString *desc = [d isKindOfClass:NSString.class] ? d : nil;
    if (!desc.length) return nil;
    NSString *f = CLDFold(desc);
    NSString *brandSid = nil;
    if (CLDHasBrandTrigger(f, &brandSid)) return brandSid;
    if (CLDHardAdHits(f) >= 1) return @"generic";
    return nil;
}

// Pick the smallest (lowest-bitrate) video URL for ultra-fast background audio pre-scanning.
static NSString *CLDExtractSmallestVideoURL(id aweme) {
    id v = CLDSafeKV(aweme, @"video");
    if (!v) return nil;
    id models = CLDSafeKV(v, @"bitrateModels");
    NSString *bestURL = nil;
    double lowestRate = 1e18;
    for (id m in [models isKindOfClass:NSArray.class] ? (NSArray *)models : @[]) {
        id rateObj = CLDSafeKV(m, @"bitrate");
        double rate = [rateObj respondsToSelector:@selector(doubleValue)] ? [rateObj doubleValue] : 0;
        id addr = CLDSafeKV(m, @"playAddr");
        id list = CLDSafeKV(addr, @"URLList");
        if (![list isKindOfClass:NSArray.class] || ![(NSArray *)list count]) continue;
        NSString *u = nil;
        for (id item in (NSArray *)list) if ([item isKindOfClass:NSString.class] && [(NSString *)item hasPrefix:@"http"]) { u = item; break; }
        double eff = rate > 0 ? rate : 1e17;
        if (u && eff < lowestRate) {
            lowestRate = eff;
            bestURL = u;
        }
    }
    if (bestURL.length) return bestURL;
    for (NSString *k in @[@"playURL", @"h264URL", @"downloadNoWatermarkURL"]) {
        id um = CLDSafeKV(v, k);
        id list = CLDSafeKV(um, @"URLList");
        for (id item in [list isKindOfClass:NSArray.class] ? (NSArray *)list : @[]) {
            if ([item isKindOfClass:NSString.class] && [(NSString *)item hasPrefix:@"http"]) return item;
        }
    }
    return nil;
}

static void CLDHidePillNow(void);
void CLDSponsorAudioNewVideo(void);
void CLDSponsorAudioAfterSeek(double quietSec);
void CLDSponsorSpeechNewVideo(void);
void CLDSponsorSpeechAfterSeek(double quietSec);
void CLDSponsorAudioCancelPreScan(void);
void CLDSponsorAudioPreScanURL(NSString *urlStr, BOOL (^enabled)(NSString *sid), void (^completion)(NSArray<NSDictionary *> *hits));

static NSMutableSet<NSString *> *gCloudCheckedIDs;
static NSMutableSet<NSString *> *gPreScannedIDs;
static NSMutableSet<NSString *> *gSubCheckedIDs;

static BOOL CLDMarkOnce(NSMutableSet<NSString *> * __strong *setRef, NSString *aid) {
    if (!aid.length) return NO;
    if (!*setRef) *setRef = [NSMutableSet set];
    if ([*setRef containsObject:aid]) return NO;
    if ((*setRef).count > 300) [*setRef removeAllObjects];
    [*setRef addObject:aid];
    return YES;
}

static void CLDSponsorPrepare(id aweme) {
    if (!CLDSponsorOn() || !aweme) return;
    NSString *aid = nil;
    for (NSString *k in @[@"awemeId", @"awemeID", @"itemID"]) {
        id v = CLDSafeKV(aweme, k);
        if (v) { aid = [v isKindOfClass:NSString.class] ? v : [v description]; if (aid.length) break; }
    }
    if (!aid.length || [gAweme isEqualToString:aid]) return;
    CLDHidePillNow();
    CLDSponsorAudioCancelPreScan();
    CLDSponsorAudioNewVideo();
    CLDSponsorSpeechNewVideo();
    gAweme = aid;
    gRawSegments = nil;
    gMergedSegments = nil;
    gLastCues = nil;
    gSeekBusyUntil = 0;
    CLDLearnResetVideo();
    gAuthor = nil;
    id au = CLDSafeKV(aweme, @"author");
    for (NSString *k in @[@"userID", @"uid", @"userId"]) {
        id v = CLDSafeKV(au, k);
        if (v) { gAuthor = [v isKindOfClass:NSString.class] ? v : [v description]; if (gAuthor.length) break; }
    }
    gLetPlay = [NSMutableSet set];
    gPrompted = [NSMutableSet set];
    id v1 = CLDSafeKV(aweme, @"isAds");
    gIsOfficialAd = ([v1 respondsToSelector:@selector(boolValue)] && [v1 boolValue]);
    double dur = 0;
    id rawDObj = CLDSafeKV(CLDSafeKV(aweme, @"video"), @"duration");
    if ([rawDObj respondsToSelector:@selector(doubleValue)]) {
        double rawD = [rawDObj doubleValue];
        dur = rawD > 500.0 ? rawD / 1000.0 : rawD;
    }
    if (dur <= 0) dur = CLDEngineTime(CLDCurrentEngine(), @"duration");
    gDuration = MAX(0, dur);
    [NSNotificationCenter.defaultCenter postNotificationName:CLDSponsorBlocksDidUpdateNotification object:nil];
    if (gIsOfficialAd) return;

    NSString *descHint = CLDExtractDescSponsorHint(aweme);
    gDescHint = descHint;
    // Authors who already had ads get a wider audio pre-scan window (8–600 s) and a faster start.
    NSInteger authScore = CLDAuthorAdScore(gAuthor);
    BOOL wantScan = (dur >= 12.0 && dur <= 180.0) || (authScore >= 1 && dur >= 8.0 && dur <= 600.0) || (descHint.length && dur >= 8.0 && dur <= 400.0);
    NSString *scanURL = wantScan ? CLDExtractSmallestVideoURL(aweme) : nil;
    NSString *capURL = CLDSponsorSubtitlesOn() ? CLDExtractCaptionURL(aweme) : nil;

    // 1. Local SQLite (instant offline, 0 bytes network)
    [[CLDSponsorDB shared] loadSegmentsForVideoID:aid completion:^(NSArray<CLDSponsorSegment *> *cached) {
        if (![gAweme isEqualToString:aid]) return;
        if (cached.count) CLDAdoptSegments(aid, cached, NO);
    }];

    // 2. Debounced (0.35 s) Cloudflare lookup + subtitles: fast swipes cost ZERO network requests!
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (![gAweme isEqualToString:aid]) return;
        if (CLDMarkOnce(&gCloudCheckedIDs, aid)) {
            CLDFetchCloudSegments(aid);
        }
        NSURL *capNSURL = capURL.length ? [NSURL URLWithString:capURL] : nil;
        if (capNSURL && CLDMarkOnce(&gSubCheckedIDs, aid)) {
            NSURLSessionDataTask *subTask = [NSURLSession.sharedSession dataTaskWithURL:capNSURL completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
                if (!d.length) return;
                NSString *rawText = nil;
                NSArray<CLDCue *> *cues = CLDParseCaptions(d, &rawText);
                if (!cues.count) return;
                NSString *lang = CLDDetectLanguage(rawText ?: @"");
                NSArray<CLDSponsorSegment *> *segs = CLDAnalyzeCues(cues, aid, lang, descHint);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (![gAweme isEqualToString:aid]) return;
                    gLastCues = cues;
                    if (!segs.count) return;
                    CLDAdoptSegments(aid, segs, YES);
                    if (CLDSponsorCloudOn()) {
                        double curDur = CLDSponsorCurrentDuration();
                        for (CLDSponsorSegment *s in segs) {
                            if (s.confidence >= 0.94 && (s.end - s.start) >= 5.0 && CLDIsSafeSkipRange(s.start, s.end, curDur)) {
                                CLDUploadSegmentToCloud(s, curDur, nil);
                            }
                        }
                    }
                    CLDLog(@"tiktokblock: detected %lu segment(s) [%@] in %@", (unsigned long)segs.count, lang, aid);
                });
            }];
            subTask.priority = NSURLSessionTaskPriorityLow;
            [subTask resume];
        }
    });

    // 3. Debounced low-priority audio pre-scan for Rubup / Musor Drop / Natria VPN + learned ads:
    //    - Faster (0.30 s) when the video description already hints a brand/promo, 0.75 s otherwise.
    //    - Skipped on quick swipes, short clips (< 12 s), repeated videos, or if SQLite/Cloud already has segments.
    BOOL anyBuiltinOn = CLDSponsorEnabled(@"rubup") || CLDSponsorEnabled(@"musordrop") || CLDSponsorEnabled(@"natriavpn") || CLDSponsorEnabled(@"generic");
    if (scanURL.length && anyBuiltinOn) {
        double scanDelay = (descHint.length || authScore >= 1) ? 0.25 : 0.75;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(scanDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (![gAweme isEqualToString:aid]) return;
            if (gRawSegments.count > 0) return;
            if (!CLDMarkOnce(&gPreScannedIDs, aid)) return;
            CLDSponsorAudioPreScanURL(scanURL, ^BOOL(NSString *sid) { return CLDSponsorEnabled(sid); }, ^(NSArray<NSDictionary *> *hits) {
                if (![gAweme isEqualToString:aid] || !hits.count) return;
                double vDur = CLDSponsorCurrentDuration();
                NSMutableArray<CLDSponsorSegment *> *found = [NSMutableArray array];
                for (NSDictionary *h in hits) {
                    NSString *sid = h[@"sid"];
                    double st = [h[@"start"] doubleValue];
                    double en = [h[@"end"] doubleValue];
                    if (vDur > 0) en = MIN(en, vDur - 0.15);
                    if (en <= st + 1.0) continue;
                    CLDSponsorSegment *seg = [CLDSponsorSegment new];
                    seg.videoID = aid;
                    seg.start = st;
                    seg.end = en;
                    seg.category = sid;
                    seg.categories = @[sid];
                    seg.source = @"audio_prescan";
                    seg.language = @"ru";
                    seg.confidence = [h[@"conf"] doubleValue] ?: 0.96;
                    seg.verified = YES;
                    [found addObject:seg];
                }
                if (!found.count) return;
                BOOL saveLocal = YES;
                for (CLDSponsorSegment *s in found) if (!CLDIsSafeSkipRange(s.start, s.end, vDur)) { saveLocal = NO; break; }
                CLDAdoptSegments(aid, found, saveLocal);
                if (CLDSponsorCloudOn()) {
                    for (CLDSponsorSegment *s in found) {
                        if (s.confidence >= 0.94 && CLDIsSafeSkipRange(s.start, s.end, vDur)) {
                            CLDUploadSegmentToCloud(s, vDur, nil);
                        }
                    }
                }
            });
        });
    }
}

#pragma mark - notifications & YouTube-style skip pill (with downvote)

@interface CLDSkipPill : UIView
@property (nonatomic) double backTo;
@property (nonatomic) double skipTo;
@property (nonatomic) double savedSec;
@property (nonatomic) BOOL manualSkip;
@property (nonatomic, copy) NSString *category;
@property (nonatomic, copy) NSString *segmentID;
@property (nonatomic, weak) UIButton *upBtn;
@end
static CLDSkipPill *gPill;

static void CLDSeek(double t);
static void CLDShowPill(UIView *anchor, double backTo, double savedSec, NSString *cat, NSString *segID);
static void CLDSeekConfirmed(double to, double dur, NSString *aid, void (^done)(BOOL ok));

@implementation CLDSkipPill
- (void)back {
    if (!gLetPlay) gLetPlay = [NSMutableSet set];
    [gLetPlay addObject:@(round(self.backTo))];
    CLDLearnNegative(self.category, 1);
    gSkipAt = CACurrentMediaTime();
    CLDSeek(self.backTo);
    [self hideNow];
}
- (void)upvote {
    if (gAweme.length && self.segmentID.length) {
        CLDSendVoteToCloud(gAweme, self.segmentID, 1);
    }
    self.upBtn.tintColor = UIColor.systemGreenColor;
    self.upBtn.userInteractionEnabled = NO;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
}
- (void)downvote {
    if (!gLetPlay) gLetPlay = [NSMutableSet set];
    [gLetPlay addObject:@(round(self.backTo))];
    CLDLearnNegative(self.category, 2);
    gSkipAt = CACurrentMediaTime();
    CLDSeek(self.backTo);
    // Remove bad segment locally from memory + SQLite so it never skips again and disappears from the seek bar!
    NSString *aid = gAweme;
    if (aid.length) {
        NSMutableArray<CLDSponsorSegment *> *kept = [NSMutableArray array];
        for (CLDSponsorSegment *s in gRawSegments) {
            if (fabs(s.start - self.backTo) > 3.0) [kept addObject:s];
        }
        gRawSegments = kept.count ? kept : nil;
        [[CLDSponsorDB shared] removeSegmentForVideoID:aid nearStart:self.backTo];
        CLDRebuildActiveSegments();
        if (self.segmentID.length) {
            CLDSendVoteToCloud(aid, self.segmentID, 0);
        }
    }
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
    [self hideNow];
}
- (void)doSkip {
    NSString *aid = gAweme;
    double to = self.skipTo, bt = self.backTo, sv = self.savedSec;
    NSString *cat = self.category, *sid = self.segmentID;
    UIView *win = self.superview;
    [self hideNow];
    CLDLearnBump(@"pos", cat.length ? cat : @"generic", 1);
    gSeekBusyUntil = CACurrentMediaTime() + 1.8;
    CLDSeekConfirmed(to, CLDSponsorCurrentDuration(), aid, ^(BOOL ok) {
        gSeekBusyUntil = 0;
        if (!ok || ![gAweme isEqualToString:aid]) return;
        if (CLDSponsorStatsOn()) {
            [[CLDSponsorDB shared] recordSkipForVideoID:aid start:bt category:cat savedSec:sv manual:YES];
        }
        if (aid.length && sid.length) CLDSendViewedToCloud(aid, sid);
        CLDLearnWatchSkip(cat, bt, to);
        CLDLearnAuthorHit(aid);
        if (win && CLDSponsorNotifyOn()) CLDShowPill(win, bt, sv, cat, sid);
    });
}
- (void)hideNow {
    [UIView animateWithDuration:0.22 animations:^{ self.alpha = 0; self.transform = CGAffineTransformMakeTranslation(0, 8); }
                     completion:^(__unused BOOL f) { [self removeFromSuperview]; if (gPill == self) gPill = nil; }];
}
@end

static void CLDHidePillNow(void) {
    if (gPill) { [gPill removeFromSuperview]; gPill = nil; }
}

static UIWindow *CLDActiveWindow(UIView *anchor) {
    if ([anchor isKindOfClass:UIWindow.class]) return (UIWindow *)anchor;
    if (anchor.window) return anchor.window;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow && !w.hidden) return w;
    }
    return nil;
}

static void CLDShowPillInternal(UIView *anchor, BOOL manual, double backTo, double skipTo, double savedSec, NSString *cat, NSString *segID) {
    if (!manual && !CLDSponsorNotifyOn()) return;
    UIWindow *w = CLDActiveWindow(anchor);
    if (!w) return;
    [gPill removeFromSuperview];
    CLDTheme *th = CLDTheme.shared;
    UIColor *acc = th.accentBright ?: UIColor.systemOrangeColor;

    CLDSkipPill *p = [CLDSkipPill new];
    p.backTo = backTo;
    p.skipTo = skipTo;
    p.savedSec = savedSec;
    p.manualSkip = manual;
    p.category = cat;
    p.segmentID = segID;
    p.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.90];
    p.layer.cornerRadius = 19;
    p.layer.cornerCurve = kCACornerCurveContinuous;
    p.layer.borderWidth = 1.0;
    p.layer.borderColor = [acc colorWithAlphaComponent:0.50].CGColor;

    UIColor *catColor = acc;
    if ([cat isEqualToString:@"outro"]) catColor = [UIColor colorWithRed:1.00 green:0.92 blue:0.00 alpha:1.0];
    else if ([cat isEqualToString:@"vpn"] || [cat isEqualToString:@"natriavpn"]) catColor = [UIColor colorWithRed:0.00 green:0.90 blue:1.00 alpha:1.0];
    else if ([cat isEqualToString:@"cases"] || [cat isEqualToString:@"betting"]) catColor = [UIColor colorWithRed:1.00 green:0.52 blue:0.05 alpha:1.0];
    else if (cat.length) catColor = [UIColor colorWithRed:0.00 green:0.84 blue:0.22 alpha:1.0];

    UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"forward.end.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]]];
    ic.tintColor = catColor;

    // Minimal clean text: NEVER print sponsor brand names — pure YouTube SponsorBlock style!
    UILabel *l = [UILabel new];
    l.text = manual
        ? [NSString stringWithFormat:CLDL(@"Реклама · %ld с"), (long)MAX(1, llround(savedSec))]
        : [NSString stringWithFormat:CLDL(@"Пропущено %ld с"), (long)MAX(1, llround(savedSec))];
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    l.textColor = UIColor.whiteColor;

    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:(manual ? CLDL(@"Пропустить") : CLDL(@"Вернуться")) forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    [b setTitleColor:acc forState:UIControlStateNormal];
    [b addTarget:p action:(manual ? @selector(doSkip) : @selector(back)) forControlEvents:UIControlEventTouchUpInside];

    // Real YouTube SponsorBlock voting buttons (👍 + 👎) on auto-skip pills!
    UIButton *up = nil, *down = nil;
    CGFloat voteW = 0;
    if (!manual) {
        UIImageSymbolConfiguration *vc = [UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold];
        up = [UIButton buttonWithType:UIButtonTypeSystem];
        [up setImage:[UIImage systemImageNamed:@"hand.thumbsup.fill" withConfiguration:vc] forState:UIControlStateNormal];
        up.tintColor = [UIColor colorWithWhite:0.78 alpha:1.0];
        [up addTarget:p action:@selector(upvote) forControlEvents:UIControlEventTouchUpInside];
        p.upBtn = up;

        down = [UIButton buttonWithType:UIButtonTypeSystem];
        [down setImage:[UIImage systemImageNamed:@"hand.thumbsdown.fill" withConfiguration:vc] forState:UIControlStateNormal];
        down.tintColor = [UIColor colorWithWhite:0.78 alpha:1.0];
        [down addTarget:p action:@selector(downvote) forControlEvents:UIControlEventTouchUpInside];
        voteW = 8 + 26 + 2 + 26;
    }

    [l sizeToFit]; [b sizeToFit];
    CGFloat H = 38;
    CGFloat maxPillW = MAX(220.0, w.bounds.size.width - 24.0);
    CGFloat btnW = MIN(b.bounds.size.width, floor(maxPillW * 0.40));
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.80;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.80;
    CGFloat maxL = maxPillW - (14 + 16 + 7 + 10 + btnW + voteW + 10);
    CGFloat lw = MIN(l.bounds.size.width, MAX(56.0, maxL));
    CGFloat W = MIN(maxPillW, 14 + 16 + 7 + lw + 10 + btnW + voteW + 10);
    p.frame = CGRectMake(round((w.bounds.size.width - W) / 2), w.bounds.size.height - w.safeAreaInsets.bottom - 124, W, H);
    p.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin;
    ic.frame = CGRectMake(14, (H - 16) / 2, 16, 16);
    l.frame = CGRectMake(CGRectGetMaxX(ic.frame) + 7, 0, lw, H);
    b.frame = CGRectMake(CGRectGetMaxX(l.frame) + 10, 0, btnW, H);
    [p addSubview:ic]; [p addSubview:l]; [p addSubview:b];
    if (up && down) {
        up.frame = CGRectMake(CGRectGetMaxX(b.frame) + 8, 0, 26, H);
        down.frame = CGRectMake(CGRectGetMaxX(up.frame) + 2, 0, 26, H);
        [p addSubview:up];
        [p addSubview:down];
    }
    p.alpha = 0;
    p.transform = CGAffineTransformMakeTranslation(0, 12);
    [w addSubview:p];
    gPill = p;
    [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.2 options:0 animations:^{
        p.alpha = 1;
        p.transform = CGAffineTransformIdentity;
    } completion:nil];
    __weak CLDSkipPill *wp = p;
    CFTimeInterval life = manual ? MIN(14.0, MAX(4.0, savedSec)) : 5.5;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(life * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wp hideNow]; });
}

static void CLDShowPill(UIView *anchor, double backTo, double savedSec, NSString *cat, NSString *segID) {
    CLDShowPillInternal(anchor, NO, backTo, 0, savedSec, cat, segID);
}

static void CLDShowManualPill(UIView *anchor, double backTo, double skipTo, double savedSec, NSString *cat, NSString *segID) {
    CLDShowPillInternal(anchor, YES, backTo, skipTo, savedSec, cat, segID);
}

#pragma mark - multi-path TikTok 47.9.0 seek adapter & playback monitor

// Seek one TTVideoEngine (ABI-checked float vs double argument type on arm64). Real completion blocks:
// some TikTok builds ignore a seek whose completion is nil.
static BOOL CLDSeekEngine(id e, double t) {
    if (!e) return NO;
    SEL s3 = NSSelectorFromString(@"setCurrentPlaybackTime:complete:renderComplete:");
    SEL s2 = NSSelectorFromString(@"setCurrentPlaybackTime:complete:");
    SEL s1 = NSSelectorFromString(@"setCurrentPlaybackTime:");
    SEL chosen = [e respondsToSelector:s3] ? s3 : [e respondsToSelector:s2] ? s2 : [e respondsToSelector:s1] ? s1 : NULL;
    if (!chosen) return NO;
    Method m = class_getInstanceMethod([e class], chosen);
    char ty[8] = {0};
    if (m) method_getArgumentType(m, 2, ty, sizeof ty);
    BOOL isFloat = (ty[0] == 'f');
    id done = ^(__unused BOOL ok) {};
    id render = ^{};
    @try {
        if (chosen == s3) {
            if (isFloat) ((void (*)(id, SEL, float, id, id))objc_msgSend)(e, s3, (float)t, done, render);
            else         ((void (*)(id, SEL, double, id, id))objc_msgSend)(e, s3, t, done, render);
        } else if (chosen == s2) {
            if (isFloat) ((void (*)(id, SEL, float, id))objc_msgSend)(e, s2, (float)t, done);
            else         ((void (*)(id, SEL, double, id))objc_msgSend)(e, s2, t, done);
        } else {
            if (isFloat) ((void (*)(id, SEL, float))objc_msgSend)(e, s1, (float)t);
            else         ((void (*)(id, SEL, double))objc_msgSend)(e, s1, t);
        }
        return YES;
    } @catch (__unused NSException *ex) {}
    return NO;
}

static BOOL CLDSeekFeedVC(double t) {
    UIViewController *vc = gFeedVC;
    SEL sel = @selector(seekToTime:completion:);
    if (![vc respondsToSelector:sel] || !vc.view.window) return NO;
    Method m = class_getInstanceMethod(object_getClass(vc), sel);
    char ty[8] = {0};
    if (m) method_getArgumentType(m, 2, ty, sizeof ty);
    @try {
        if (ty[0] == 'f') { ((void (*)(id, SEL, float, id))objc_msgSend)(vc, sel, (float)t, nil); return YES; }
        if (ty[0] == 'd') { ((void (*)(id, SEL, double, id))objc_msgSend)(vc, sel, t, nil); return YES; }
    } @catch (__unused NSException *ex) {}
    return NO;
}

static BOOL gSettingSlider = NO;
static BOOL gSliderSynthetic = NO;

static void CLDSeekSlider(double t, BOOL fire) {
    UISlider *sl = gActiveSlider;
    double dur = CLDSponsorCurrentDuration();
    if (!sl || dur <= 0 || sl.maximumValue <= sl.minimumValue) return;
    float frac = (float)MAX(0.0, MIN(1.0, t / dur));
    gSettingSlider = YES;
    gSliderSynthetic = YES;
    sl.value = sl.minimumValue + frac * (sl.maximumValue - sl.minimumValue);
    gSettingSlider = NO;
    if (fire) {
        [sl sendActionsForControlEvents:UIControlEventValueChanged];
        [sl sendActionsForControlEvents:UIControlEventTouchUpInside];
    }
}

static void CLDSeek(double t) {
    if (t < 0) t = 0;
    BOOL sought = CLDSeekEngine(CLDCurrentEngine(), t);
    if (!sought) sought = CLDSeekFeedVC(t);
    CLDSeekSlider(t, !sought);
}

// The real time of the video on screen (engine first, progress bar as a fallback; -1 = unknown).
static double CLDObservedTime(void) {
    double t = CLDEngineTime(CLDCurrentEngine(), @"currentPlaybackTime");
    if (t >= 0) return t;
    if (gSliderSynthetic) return -1;
    UISlider *s = gActiveSlider;
    double dur = CLDSponsorCurrentDuration();
    if (s && dur > 0 && s.maximumValue > s.minimumValue) return (s.value - s.minimumValue) / (s.maximumValue - s.minimumValue) * dur;
    return -1;
}

static BOOL CLDViewIsVisiblyOnScreen(UIView *v) {
    if (![v isKindOfClass:UIView.class] || !v.window || !v.window.isKeyWindow || v.hidden || v.alpha <= 0.05) return NO;
    CGRect wb = v.window.bounds;
    CGRect r = [v convertRect:v.bounds toView:v.window];
    CGRect inter = CGRectIntersection(wb, r);
    if (CGRectIsNull(inter) || CGRectIsEmpty(inter)) return NO;
    CGFloat area = r.size.width * r.size.height;
    CGFloat visArea = inter.size.width * inter.size.height;
    return area > 0 && (visArea >= area * 0.45 || inter.size.height >= 24.0);
}

static BOOL CLDEngineIsOnScreen(id e) {
    if (!e) return NO;
    UIView *pv = CLDSafeKV(e, @"playerView");
    return CLDViewIsVisiblyOnScreen(pv);
}

// Escalating seek strategies when the previous one did not move the video:
//  1 — on-screen candidate engines, 2 — feed VC + progress bar actions,
//  3 — pause → seek → play on the on-screen engine (some builds drop seeks while buffering).
static void CLDSeekAttempt(double t, NSInteger stage) {
    if (stage <= 0) { CLDSeek(t); return; }
    id cur = CLDCurrentEngine();
    if (stage == 1) {
        NSMutableArray *cands = [NSMutableArray array];
        id p = CLDPlayingEngine(), a = gActiveEngine, l = gLastSeenEngine;
        for (id e in @[p ?: NSNull.null, a ?: NSNull.null, l ?: NSNull.null]) {
            if (e != NSNull.null && CLDEngineIsOnScreen(e) && ![cands containsObject:e]) [cands addObject:e];
        }
        if (!cands.count && cur) [cands addObject:cur];
        BOOL any = NO;
        for (id e in cands) any |= CLDSeekEngine(e, t);
        if (!any) CLDSeekFeedVC(t);
        CLDSeekSlider(t, NO);
    } else if (stage == 2) {
        CLDSeekFeedVC(t);
        CLDSeekSlider(t, YES);
    } else {
        SEL pause = NSSelectorFromString(@"pause"), play = NSSelectorFromString(@"play");
        @try {
            if ([cur respondsToSelector:pause]) ((void (*)(id, SEL))objc_msgSend)(cur, pause);
            CLDSeekEngine(cur, t);
            if ([cur respondsToSelector:play]) ((void (*)(id, SEL))objc_msgSend)(cur, play);
        } @catch (__unused NSException *ex) {}
        CLDSeekSlider(t, NO);
    }
}

static NSInteger gSeekGen = 0;
static void CLDSeekCheck(double to, double dur, NSString *aid, NSInteger gen, NSInteger attempt, double fromTime, CFTimeInterval startWall, void (^done)(BOOL ok)) {
    static const double delays[] = { 0.24, 0.32, 0.40, 0.55 };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delays[MIN(attempt, 3)] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen != gSeekGen || !CLDSponsorOn()) return;
        if (aid.length && ![gAweme isEqualToString:aid]) return;
        if (gActiveSlider.isTracking) { gSeekBusyUntil = 0; if (done) done(NO); return; }   // user took over: do not claim auto-skip
        double now = CLDObservedTime();
        double elapsed = MAX(0.0, CACurrentMediaTime() - startWall);
        BOOL jumped = (fromTime < 0) ||
                      (now - fromTime >= MAX(0.8, elapsed * 1.5 + 0.4)) ||
                      (to > fromTime + 0.5 && (now - fromTime) >= (to - fromTime) * 0.6);
        if (now >= 0 && now >= to - 0.9 && jumped) { if (done) done(YES); return; }
        if (attempt >= 3) {
            CLDLog(@"tiktokblock: seek to %.1f s did not land (from %.1f s, now %.1f s)", to, fromTime, now);
            if (done) done(NO);
            return;
        }
        gSkipAt = CACurrentMediaTime();
        double target = dur > 0 ? MIN(to + 0.3 * (attempt + 1), dur - 0.15) : to + 0.3 * (attempt + 1);
        CLDSeekAttempt(target, attempt + 1);
        CLDSponsorAudioAfterSeek(1.0);
        CLDSponsorSpeechAfterSeek(1.0);
        CLDSeekCheck(to, dur, aid, gen, attempt + 1, fromTime, startWall, done);
    });
}

// Seek and CONFIRM the video really moved past `to` (up to 4 strategies, ~1.5 s). `done(NO)` = it never landed.
static void CLDSeekConfirmed(double to, double dur, NSString *aid, void (^done)(BOOL ok)) {
    NSInteger gen = ++gSeekGen;
    double fromTime = CLDObservedTime();
    CFTimeInterval startWall = CACurrentMediaTime();
    gSkipAt = startWall;
    CLDSeekAttempt(to, 0);
    CLDSponsorAudioAfterSeek(1.2);
    CLDSponsorSpeechAfterSeek(1.2);
    CLDSeekCheck(to, dur, aid, gen, 0, fromTime, startWall, done);
}

// One auto-skip: seek, confirm, and only then say «Пропущено». If the player refused, offer a manual skip.
static void CLDPerformAutoSkip(UIView *anchor, double st, double to, double dur, NSString *cat, NSString *segID) {
    NSString *aid = gAweme;
    double from = CLDObservedTime();
    double saved = MAX(1.0, to - MAX(from >= 0 ? from : st, st));
    gSeekBusyUntil = CACurrentMediaTime() + 1.9;
    __weak UIView *wa = anchor;
    CLDSeekConfirmed(to, dur, aid, ^(BOOL ok) {
        gSeekBusyUntil = 0;
        if (![gAweme isEqualToString:aid]) return;
        UIView *an = wa ?: ((UIViewController *)gFeedVC).view;
        if (!ok) {
            if (!gPrompted) gPrompted = [NSMutableSet set];
            [gPrompted addObject:@(round(st))];
            CLDShowManualPill(an, st, to, saved, cat, segID);
            return;
        }
        if (CLDSponsorStatsOn()) {
            [[CLDSponsorDB shared] recordSkipForVideoID:aid start:st category:cat savedSec:saved manual:NO];
        }
        if (aid.length && segID.length) CLDSendViewedToCloud(aid, segID);
        CLDLearnWatchSkip(cat, st, to);
        CLDLearnAuthorHit(aid);
        CLDShowPill(an, st, saved, cat, segID);
    });
}

static void CLDEvaluateTime(double t, double dur, UIView *anchor) {
    if (!CLDSponsorOn() || gIsOfficialAd || !gMergedSegments.count || dur <= 0) return;
    if (gActiveSlider.isTracking) return;
    if (CACurrentMediaTime() - gSkipAt < 0.85 || CACurrentMediaTime() < gSeekBusyUntil) return;

    NSInteger mode = CLDSponsorMode();
    double authBoost = CLDAuthorAdScore(gAuthor) >= 2 ? 0.06 : 0.0;
    BOOL inAnyManual = NO;
    for (CLDSponsorSegment *seg in gMergedSegments) {
        if (seg.videoID.length && gAweme.length && ![seg.videoID isEqualToString:gAweme]) continue;
        double st = seg.start, en = seg.end;
        if (t >= st - 0.30 && t < en - 0.25 && ![gLetPlay containsObject:@(round(st))]) {
            double to = MIN(en + 0.12, dur - 0.18);
            if (!CLDIsSafeSkipRange(st, to, dur)) continue;
            double saved = MAX(1.0, to - t);
            double thresh = MIN(0.97, MAX(0.5, CLDSponsorThreshold() + CLDLearnPenalty(seg.category) - authBoost));
            BOOL failedBefore = [gPrompted containsObject:@(round(st))];
            BOOL useManual = (mode == 1) || failedBefore || (seg.confidence < thresh && !seg.verified);
            if (useManual) {
                inAnyManual = YES;
                if (![gPrompted containsObject:@(round(st))]) {
                    [gPrompted addObject:@(round(st))];
                    CLDShowManualPill(anchor, st, to, saved, seg.category, seg.segmentID);
                }
                return;
            }
            CLDPerformAutoSkip(anchor, st, to, dur, seg.category, seg.segmentID);
            return;
        }
    }
    if (!inAnyManual && gPill && gPill.manualSkip) [gPill hideNow];
}

static void CLDSponsorTickSlider(UISlider *s) {
    if (gSettingSlider || !CLDViewIsVisiblyOnScreen(s)) return;
    gActiveSlider = s;
    double dur = CLDSponsorCurrentDuration();
    if (dur <= 0 || s.maximumValue <= s.minimumValue) return;
    double t = (s.value - s.minimumValue) / (s.maximumValue - s.minimumValue) * dur;
    CLDEvaluateTime(t, dur, s);
}

static void CLDSponsorPollTimerTick(void) {
    if (!CLDSponsorOn()) return;
    id e = CLDCurrentEngine();
    static CFTimeInterval lastAwemeVerify = 0;
    CFTimeInterval nowWall = CACurrentMediaTime();
    BOOL switched = (e && e != gLastSeenEngine);
    // Verify active video identity on engine switch AND periodically (recovers from cancelled swipes).
    if (e && (switched || nowWall - lastAwemeVerify >= 0.45)) {
        lastAwemeVerify = nowWall;
        if (switched) gLastSeenEngine = e;
        @try {
            UIView *pv = CLDSafeKV(e, @"playerView");
            if (CLDViewIsVisiblyOnScreen(pv)) {
                Class dl = NSClassFromString(@"CLDDownloader");
                SEL f = NSSelectorFromString(@"findAwemeFromView:");
                if ([dl respondsToSelector:f]) {
                    id aw = ((id (*)(id, SEL, id))objc_msgSend)(dl, f, pv);
                    if (aw) {
                        CLDSponsorPrepare(aw);
                    } else if (switched) {
                        // New visible engine without resolvable aweme: clear stale previous video segments.
                        gAweme = nil;
                        gRawSegments = nil;
                        gMergedSegments = nil;
                        CLDHidePillNow();
                    }
                }
            }
        } @catch (__unused NSException *ex) {}
    }
    if (gIsOfficialAd) return;
    double t = CLDEngineTime(e, @"currentPlaybackTime");
    double dur = CLDSponsorCurrentDuration();
    if (dur <= 0 && e) { dur = CLDEngineTime(e, @"duration"); if (dur > 0) gDuration = dur; }
    if (t >= 0 && dur > 0) {
        CLDLearnObserve(t, dur);
        if (gMergedSegments.count) CLDEvaluateTime(t, dur, ((UIViewController *)gFeedVC).view);
    }
}

#pragma mark - audio jingle & on-device speech triggers

void CLDSponsorAudioRun(BOOL on, BOOL (^enabled)(NSString *sid), void (^onHit)(NSString *sid, double left, double into));
void CLDSponsorAudioCancelPreScan(void);

static void CLDSponsorHeard(NSString *sid, double left, double into) {
    if (!CLDSponsorOn() || gIsOfficialAd || !CLDSponsorEnabled(sid)) return;
    double now = CLDSponsorCurrentTime(), dur = CLDSponsorCurrentDuration();
    if (now < 0) return;
    double start = MAX(0, now - into);
    if ([gLetPlay containsObject:@(round(start))]) return;
    double to = now + left + 0.38;
    // Banner ads keep playing after the jingle: use the learned real length of this sponsor.
    double learnedLen = CLDLearnedBrandDur(sid);
    if (learnedLen > 0) to = MAX(to, start + learnedLen);
    for (CLDSponsorSegment *seg in gMergedSegments) {
        if (seg.start <= to && seg.end > to && seg.start >= start - 3) to = seg.end + 0.1;
    }
    if (dur > 0) to = MIN(to, dur - 0.2);
    BOOL builtinVerified = ([sid isEqualToString:@"rubup"] || [sid isEqualToString:@"musordrop"] || [sid isEqualToString:@"natriavpn"]);
    if (to <= now + 0.6 || !CLDIsSafeSkipRange(start, to, dur)) return;
    double saved = MAX(1.0, to - now);
    if (gAweme.length) {
        CLDSponsorSegment *seg = [CLDSponsorSegment new];
        seg.videoID = gAweme;
        seg.start = start;
        seg.end = to;
        seg.category = sid;
        seg.categories = @[sid];
        seg.source = @"audio_fingerprint";
        seg.language = @"ru";
        seg.confidence = builtinVerified ? 0.98 : 0.92;
        seg.verified = builtinVerified;
        BOOL saveLocal = builtinVerified && CLDIsSafeSkipRange(start, to, dur);
        CLDAdoptSegments(gAweme, @[seg], saveLocal);
        if (saveLocal && CLDSponsorCloudOn()) {
            CLDUploadSegmentToCloud(seg, dur, nil);
        }
        return;   // CLDAdoptSegments already evaluates through CLDEvaluateTime with threshold & mode checks.
    }
    UIView *anchor = ((UIViewController *)gFeedVC).view;
    if (CLDSponsorMode() == 1 || (!builtinVerified && 0.92 < CLDSponsorThreshold())) {
        if (!(gPill && gPill.manualSkip)) CLDShowManualPill(anchor, round(start), to, saved, sid, nil);
        return;
    }
    if (CACurrentMediaTime() < gSeekBusyUntil) return;
    CLDPerformAutoSkip(anchor, start, to, dur, sid, nil);
}

static void CLDSponsorPhraseHeard(NSString *phrase) {
    if (!CLDSponsorOn() || gIsOfficialAd) return;
    double now = CLDSponsorCurrentTime(), dur = CLDSponsorCurrentDuration();
    if (now < 0 || CACurrentMediaTime() - gSkipAt < 3) return;
    double start = MAX(0, now - 1.5);
    if ([gLetPlay containsObject:@(round(start))]) return;
    NSInteger step = [CLDSettings.shared integerForKey:@"sponsor.phraseSkip"];
    if (step < 5 || step > 60) step = 15;
    double to = now + step;
    for (CLDSponsorSegment *seg in gMergedSegments) {
        if (seg.start <= now + 1 && seg.end > now) to = MAX(to, seg.end + 0.1);
    }
    if (dur > 0) to = MIN(to, dur - 0.25);
    if (to <= now + 2.5 || !CLDIsSafeSkipRange(start, to, dur)) return;
    double saved = MAX(1.0, to - now);
    if (gAweme.length) {
        CLDSponsorSegment *seg = [CLDSponsorSegment new];
        seg.videoID = gAweme;
        seg.start = start;
        seg.end = to;
        seg.category = @"generic";
        seg.categories = @[@"generic"];
        seg.source = @"speech_recognition";
        seg.language = CLDDetectLanguage(phrase);
        seg.confidence = 0.88;
        seg.verified = NO;
        CLDAdoptSegments(gAweme, @[seg], YES);
        return;   // CLDAdoptSegments evaluates through CLDEvaluateTime with threshold & mode checks.
    }
    UIView *anchor = ((UIViewController *)gFeedVC).view;
    if (CLDSponsorMode() == 1 || 0.88 < CLDSponsorThreshold()) {
        if (!(gPill && gPill.manualSkip)) CLDShowManualPill(anchor, round(start), to, saved, @"generic", nil);
        return;
    }
    if (CACurrentMediaTime() < gSeekBusyUntil) return;
    CLDPerformAutoSkip(anchor, start, to, dur, @"generic", nil);
}

void CLDSponsorSpeechRun(BOOL on, NSArray<NSString *> *phrases, void (^onHit)(NSString *phrase));
static void CLDSponsorAudioSync(void) {
    CLDSponsorAudioRun(CLDSponsorOn(), ^BOOL(NSString *sid) { return CLDSponsorEnabled(sid); },
                       ^(NSString *sid, double left, double into) { CLDSponsorHeard(sid, left, into); });
    CLDSponsorSpeechRun(CLDSponsorOn() && [CLDSettings.shared boolForKey:@"sponsor.speech"], CLDSpeechTriggerPhrases(),
                        ^(NSString *phrase) { CLDSponsorPhraseHeard(phrase); });
}

%group SponsorEngine
%hook TTVideoEngine
- (void)play {
    %orig;
    __weak id eng = (id)self;
    dispatch_block_t work = ^{
        id e = eng;
        if (!e) return;
        UIView *pv = CLDSafeKV(e, @"playerView");
        if (!CLDViewIsVisiblyOnScreen(pv)) return;
        gActiveEngine = e;
        double d = CLDEngineTime(e, @"duration");
        if (d > 0) gDuration = d;
        if (CLDSponsorOn()) {
            @try {
                Class dl = NSClassFromString(@"CLDDownloader");
                SEL f = NSSelectorFromString(@"findAwemeFromView:");
                if ([dl respondsToSelector:f]) {
                    id aw = ((id (*)(id, SEL, id))objc_msgSend)(dl, f, pv);
                    if (aw) CLDSponsorPrepare(aw);
                }
            } @catch (__unused NSException *ex) {}
        }
    };
    if (NSThread.isMainThread) work(); else dispatch_async(dispatch_get_main_queue(), work);
}
%end
%end

%hook AWENewFeedTableViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    gFeedVC = (UIViewController *)self;
}
- (void)viewWillLayoutSubviews {
    %orig;
    if (!gFeedVC) gFeedVC = (UIViewController *)self;
}
%end

%hook AWEPlayInteractionAuthorElement
- (void)containerWillDisplay {
    %orig;
    if (!CLDSponsorOn()) return;
    @try {
        id me = (id)self;
        UIView *v = [me respondsToSelector:@selector(view)] ? CLDSafeKV(me, @"view") : ([me isKindOfClass:UIView.class] ? (UIView *)me : nil);
        id vm = CLDSafeKV(me, @"viewModel");
        id model = CLDSafeKV(vm, @"model");
        if (!model) return;
        if ([v isKindOfClass:UIView.class]) {
            if (CLDViewIsVisiblyOnScreen(v)) {
                CLDSponsorPrepare(model);
                return;
            }
            // Cell may attach or finish swiping onto screen right after willDisplayCell.
            __weak UIView *wv = v;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIView *vv = wv;
                if (CLDViewIsVisiblyOnScreen(vv)) CLDSponsorPrepare(model);
            });
            return;
        }
        CLDSponsorPrepare(model);
    } @catch (__unused NSException *e) {}
}
%end

%hook AWEFeedPlayerBottomProgressBar
- (void)setValue:(float)value {
    %orig;
    if (!gSettingSlider) gSliderSynthetic = NO;
    CLDSponsorTickSlider((UISlider *)self);
}
- (void)setValue:(float)value animated:(BOOL)animated {
    %orig;
    if (!gSettingSlider) gSliderSynthetic = NO;
    CLDSponsorTickSlider((UISlider *)self);
}
%end

static void CLDSponsorSyncPollTimer(BOOL foreground) {
    BOOL want = foreground && CLDSponsorOn();
    if (want && !gPollTimer) {
        gPollTimer = [NSTimer scheduledTimerWithTimeInterval:0.12 repeats:YES block:^(__unused NSTimer *t) {
            @try { CLDSponsorPollTimerTick(); } @catch (__unused NSException *e) {}
        }];
        gPollTimer.tolerance = 0.03;
    } else if (!want && gPollTimer) {
        [gPollTimer invalidate];
        gPollTimer = nil;
    }
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    if (objc_getClass("TTVideoEngine")) %init(SponsorEngine);
    // Defer disk cache load, Mach-O audio symbol rebind, and cloud sync past the first UI frame
    // so TikTok cold launch stays snappy and responsive.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDLoadCachedLearnedPack();
        if (CLDSponsorOn()) CLDSponsorRefreshLearned(nil);
        CLDSponsorSyncPollTimer(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);

        static NSString *was = nil;
        NSString *(^state)(void) = ^NSString *{
            return [NSString stringWithFormat:@"%d|%d|%d|%d|%ld|%ld|%@",
                    CLDSponsorOn(),
                    [CLDSettings.shared boolForKey:@"sponsor.speech"],
                    CLDSponsorMergeOn(),
                    CLDSponsorCloudOn(),
                    (long)CLDSponsorMaxMergeSec(),
                    (long)CLDSponsorMaxGapSec(),
                    [CLDSpeechTriggerPhrases() componentsJoinedByString:@"|"]];
        };
        was = state();
        if (CLDSponsorOn()) CLDSponsorAudioSync();
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            CLDSponsorSyncPollTimer(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
            NSString *now = state();
            if (![now isEqualToString:was]) {
                was = now;
                CLDSponsorAudioSync();
                CLDRebuildActiveSegments();
            }
        }];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            CLDSponsorSyncPollTimer(YES);
            if (CLDSponsorOn()) CLDSponsorAudioSync();
        }];
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            CLDSponsorSyncPollTimer(NO);
            CLDSponsorAudioRun(NO, nil, nil);
            CLDSponsorSpeechRun(NO, nil, nil);
            CLDSponsorAudioCancelPreScan();
        }];
    });
}
