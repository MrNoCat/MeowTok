// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// TikTokBlock / SponsorBlock Pro (v2.0):
//   • 8 independent categories (RU/UK/EN) with context-aware confidence scoring (0.00–1.00) & false-positive guards.
//   • Local SQLite storage (CLDSponsorDB) for known segments, instant offline cache & deduplicated statistics.
//   • Smart segment merger (configurable max length 55 s, max gap 2 s) with non-ad gap protection & preserved inner categories.
//   • Auto Skip (high confidence >= threshold), Manual Skip (button mode + doubtful 0.65..<threshold segments), undo pill.
//   • Yellow timeline segment markers (CLDSeekWave.x) + on-device RU/UK/EN speech recognition + audio jingle detector.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDLoc.h"
#import "CLDSponsorDB.h"

NSString * const CLDSponsorBlocksDidUpdateNotification = @"CLDSponsorBlocksDidUpdateNotification";

static BOOL CLDSponsorOn(void)         { return [CLDSettings.shared boolForKey:@"sponsor.skip"]; }
static NSInteger CLDSponsorMode(void)  { return [CLDSettings.shared integerForKey:@"sponsor.mode"]; } // 0 = auto, 1 = manual button
static BOOL CLDSponsorSubtitlesOn(void){ return [CLDSettings.shared boolForKey:@"sponsor.subtitles"]; }
static BOOL CLDSponsorMergeOn(void)    { return [CLDSettings.shared boolForKey:@"sponsor.merge"]; }
static BOOL CLDSponsorNotifyOn(void)   { return [CLDSettings.shared boolForKey:@"sponsor.notify"]; }
static BOOL CLDSponsorStatsOn(void)    { return [CLDSettings.shared boolForKey:@"sponsor.stats"]; }

static double CLDSponsorThreshold(void) {
    NSInteger pct = [CLDSettings.shared integerForKey:@"sponsor.confidence"];
    return (pct >= 50 && pct <= 95) ? (pct / 100.0) : 0.85;
}
static double CLDSponsorMaxMergeSec(void) {
    NSInteger s = [CLDSettings.shared integerForKey:@"sponsor.maxMergeSec"];
    return (s >= 20 && s <= 90) ? (double)s : 55.0;
}
static double CLDSponsorMaxGapSec(void) {
    NSInteger g = [CLDSettings.shared integerForKey:@"sponsor.maxGapSec"];
    return (g >= 1 && g <= 6) ? (double)g : 2.0;
}

// Explicit brand triggers (high confidence on match) — RU / UK / EN.
static NSDictionary<NSString *, NSArray<NSString *> *> *CLDSponsorBrandWords(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{
            @"rubup":     @[@"rubup", @"rub up", @"рубап", @"руб ап", @"рабап", @"рубаб", @"рубапе", @"рубапа"],
            @"musordrop": @[@"musor drop", @"musordrop", @"мусор дроп", @"мусордроп", @"мусор драп", @"мусорный дроп"],
            @"natriavpn": @[@"natria", @"натрия впн", @"натрия vpn", @"натриа впн", @"натрий впн", @"натриявпн", @"натрия"],
            @"vpn":       @[@"planet vpn", @"hitvpn", @"хит впн", @"blancvpn", @"бланк впн", @"amnezia vpn", @"амнезия впн",
                            @"surfshark", @"nordvpn", @"expressvpn", @"protonvpn", @"adguard vpn", @"outline vpn",
                            @"лучший впн", @"найкращий впн", @"быстрый впн", @"швидкий впн", @"рабочий впн",
                            @"впн без рекламы", @"впн без реклами", @"впн в телеграме", @"впн в телеграмі", @"бот впн", @"впн бот"],
            @"cases":     @[@"kupikod", @"купикод", @"купи код", @"купікод", @"playerok", @"плеерок", @"плеєрок",
                            @"funpay", @"фанпей", @"case battle", @"кейс батл", @"кейсбатл", @"ggdrop", @"ггдроп", @"гг дроп",
                            @"forcedrop", @"форсдроп", @"форс дроп", @"csgorun", @"csgo run", @"ксгоран",
                            @"пополнение стим", @"пополнение steam", @"пополнить стим", @"поповнення стім", @"поповнити стім",
                            @"голда дешево", @"выбивай скины", @"вибивай скіни", @"открывай кейсы", @"відкривай кейси", @"крути кейсы"],
            @"betting":   @[@"1win", @"1вин", @"ванвин", @"1xbet", @"1хбет", @"melbet", @"мелбет", @"fonbet", @"фонбет",
                            @"winline", @"винлайн", @"betboom", @"бетбум", @"лига ставок", @"ліга ставок",
                            @"фрибет", @"фрібет", @"фриспин", @"фріспін", @"слоты онлайн", @"онлайн казино",
                            @"бонус к депозиту", @"бонус до депозиту", @"промокод на депозит", @"stake.com", @"bet365"],
            @"outro":     @[@"подписывайся на телеграм", @"підписуйся на телеграм", @"мой телеграм канал", @"мій телеграм канал",
                            @"мой тг канал", @"мій тг канал", @"мой тгк", @"мій тгк", @"залетай в тгк", @"залітай в тгк",
                            @"заходи в мой телеграм", @"ссылка на тг в шапке", @"посилання на тг в шапці",
                            @"подпишись и поставь лайк", @"підпишись і постав лайк", @"ставь лайк и подписывайся",
                            @"subscribe and like", @"follow my telegram", @"join my telegram"],
        };
    });
    return d;
}

// Context-dependent keywords (require ad context to reach high confidence; bare mention never skips).
static NSDictionary<NSString *, NSArray<NSString *> *> *CLDSponsorContextWords(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{
            @"vpn":     @[@"впн", @"vpn", @"vless", @"прокси", @"проксі"],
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
    if ([sid isEqualToString:@"outro"]) return NO; // ТЗ §3.2: default OFF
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

// Language detector (RU / UK / EN) from subtitle/caption text.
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

static NSArray<CLDCue *> *CLDParseVTT(NSString *vtt) {
    NSMutableArray *out = [NSMutableArray array];
    CLDCue *cur = nil;
    for (NSString *raw in [vtt componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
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

// Multi-language (RU / UK / EN) ad-context scoring (prevents false positives on bare keyword mentions).
static NSInteger CLDAdSignalCount(NSString *folded) {
    static NSArray *strong, *medium;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        strong = @[
            // Russian
            @"промокод", @"промо код", @"по промокоду", @"вводи промокод", @"мой промокод",
            @"спонсор ролика", @"спонсор видео", @"спонсор выпуска", @"рекламная интеграция",
            @"партнер выпуска", @"спасибо компании за сотрудничество", @"при поддержке нашего партнера",
            @"ссылка в закреп", @"ссылка в шапке", @"ссылка в описании", @"ссылка в профиле",
            @"ссылку оставил в описании", @"по моей ссылке", @"переходите по ссылке", @"переходи по ссылке",
            @"скачивайте приложение", @"скачивай приложение", @"покупайте по ссылке",
            // Ukrainian
            @"за промокодом", @"мій промокод", @"вводь промокод", @"спонсор відео", @"спонсор випуску",
            @"посилання в описі", @"посилання в шапці", @"посилання в профілі", @"переходь за посиланням",
            @"завантажуй додаток", @"завантажуйте додаток", @"партнер випуску",
            // English
            @"promo code", @"use my code", @"use code", @"sponsored by", @"today's sponsor", @"this video is sponsored",
            @"link in bio", @"link in the description", @"link in description", @"click the link", @"download the app",
            @"thanks to our sponsor", @"special discount", @"check out the link",
        ];
        medium = @[
            @"ссылк", @"посиланн", @"скидк", @"знижк", @"discount", @"бонус", @"bonus", @"бесплатн", @"безкоштовн", @"free trial",
            @"регистр", @"реєстр", @"sign up", @"переход", @"скачив", @"завантаж", @"download", @"приложени", @"додаток",
            @"подарок", @"подарунок", @"купон", @"coupon", @"кэшбэк", @"кешбэк", @"кешбек", @"cashback",
            @"акци", @"акці", @"выгодн", @"вигідн", @"депозит", @"пополн", @"поповн", @"тариф", @"подписк", @"підписк",
        ];
    });
    NSInteger score = 0;
    for (NSString *k in strong) if ([folded containsString:k]) score += 2;
    for (NSString *k in medium) if ([folded containsString:k]) score += 1;
    return score;
}

static BOOL CLDAdTalk(NSString *text) {
    return CLDAdSignalCount(CLDFold(text)) >= 1;
}

static BOOL CLDLeadIn(NSString *text) {
    NSString *t = CLDFold(text);
    for (NSString *k in @[@"кстати", @"до речі", @"by the way", @"спонсор", @"sponsor", @"реклам", @"партнер", @"partner",
                          @"интеграци", @"інтеграц", @"перед началом", @"перед початком", @"before we start",
                          @"хочу посоветовать", @"хочу порадити", @"спасибо компании", @"при поддержке"]) {
        if ([t containsString:k]) return YES;
    }
    return NO;
}

// Classify a cue + neighbor window -> category + confidence (0.00 ... 1.00).
static NSString *CLDClassifyCue(NSString *text, NSString *window, NSArray<NSString *> *extra, double *outConf) {
    NSString *t = CLDFold(text);
    NSString *w = window.length ? CLDFold(window) : t;
    NSInteger sigOwn = CLDAdSignalCount(t);
    NSInteger sigWin = CLDAdSignalCount(w);

    // 1. User's custom sponsors / phrases (explicit opt-in -> high confidence 0.92).
    for (NSString *k in extra) {
        if (k.length >= 3 && [t containsString:k]) {
            if (outConf) *outConf = 0.92;
            return k;
        }
    }

    // 2. Explicit brand names per enabled category.
    NSDictionary *brands = CLDSponsorBrandWords();
    for (NSString *sid in CLDSponsorIDs()) {
        if ([sid isEqualToString:@"generic"] || !CLDSponsorEnabled(sid)) continue;
        for (NSString *k in brands[sid]) {
            if (![t containsString:k]) continue;
            // Bare «натрия» needs VPN/ad context (avoid chemistry videos!).
            if ([k isEqualToString:@"натрия"] && ![w containsString:@"впн"] && ![w containsString:@"vpn"] && sigWin < 2) continue;
            double conf = ([sid isEqualToString:@"rubup"] || [sid isEqualToString:@"musordrop"] || [sid isEqualToString:@"natriavpn"]) ? 0.95 : (sigWin >= 2 ? 0.94 : 0.88);
            if (outConf) *outConf = conf;
            return sid;
        }
    }

    // 3. Context-dependent category keywords (require ad context -> prevents false positives!).
    NSDictionary *ctxWords = CLDSponsorContextWords();
    for (NSString *sid in @[@"vpn", @"cases", @"betting", @"outro"]) {
        if (!CLDSponsorEnabled(sid)) continue;
        BOOL hit = NO;
        for (NSString *k in ctxWords[sid]) if ([t containsString:k]) { hit = YES; break; }
        if (!hit) continue;
        if (sigWin >= 3) { if (outConf) *outConf = 0.90; return sid; }
        if (sigWin == 2) { if (outConf) *outConf = 0.78; return sid; }
        // sigWin < 2 -> bare casual mention (e.g. "я пользуюсь VPN"), DO NOT SKIP!
    }

    // 4. Smart Generic Ad Detector (ТЗ §4.4: never single coincidence; needs multi-signal ad context).
    if (CLDSponsorEnabled(@"generic")) {
        if (sigWin >= 5 || sigOwn >= 4) { if (outConf) *outConf = 0.92; return @"generic"; }
        if (sigWin >= 4 || (sigOwn >= 3 && sigWin >= 3)) { if (outConf) *outConf = 0.86; return @"generic"; }
        if (sigOwn >= 2 && sigWin >= 3) { if (outConf) *outConf = 0.74; return @"generic"; } // doubtful -> Manual Skip only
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
    if (CLDSponsorEnabled(@"rubup"))     [set addObjectsFromArray:@[@"рубап", @"руб ап"]];
    if (CLDSponsorEnabled(@"musordrop")) [set addObjectsFromArray:@[@"мусор дроп"]];
    if (CLDSponsorEnabled(@"natriavpn")) [set addObjectsFromArray:@[@"натрия впн"]];
    if (CLDSponsorEnabled(@"vpn"))       [set addObjectsFromArray:@[@"лучший впн", @"найкращий впн", @"быстрый впн", @"впн без рекламы", @"surfshark", @"nordvpn"]];
    if (CLDSponsorEnabled(@"cases"))     [set addObjectsFromArray:@[@"купикод", @"плеерок", @"кейс батл", @"пополнение стим", @"поповнення стім"]];
    if (CLDSponsorEnabled(@"betting"))   [set addObjectsFromArray:@[@"ванвин", @"фонбет", @"винлайн", @"мелбет", @"фрибет"]];
    if (CLDSponsorEnabled(@"generic"))   [set addObjectsFromArray:@[@"по промокоду", @"вводи промокод", @"за промокодом", @"ссылка в шапке", @"ссылка в описании", @"посилання в описі", @"спонсор ролика", @"promo code", @"link in bio"]];
    if (CLDSponsorEnabled(@"outro"))     [set addObjectsFromArray:@[@"мой телеграм канал", @"мій телеграм канал", @"залетай в тгк"]];
    return set.array;
}

// Segment Merger (ТЗ §5.2 & §5.3): preserves raw segments, merges gaps <= maxGapSec up to maxMergeSec,
// NEVER merges across non-ad normal content cues, and preserves inner categories!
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
            BOOL normalContentInGap = NO;
            if (gap > 0.2 && cues.count) {
                for (CLDCue *c in cues) {
                    if (c.start >= prev.end - 0.1 && c.end <= cur.start + 0.1 && c.text.length >= 6 && !CLDAdTalk(c.text) && !CLDLeadIn(c.text)) {
                        normalContentInGap = YES;
                        break;
                    }
                }
            }
            if (gap <= maxGap && span <= maxLen && !normalContentInGap) {
                CLDSponsorSegment *comb = [prev copy];
                comb.end = MAX(prev.end, cur.end);
                comb.confidence = MAX(prev.confidence, cur.confidence);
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

static NSArray<CLDSponsorSegment *> *CLDAnalyzeCues(NSArray<CLDCue *> *cues, NSString *videoID, NSString *lang) {
    if (!cues.count) return @[];
    id extraObj = [CLDSettings.shared objectForKey:@"sponsor.extra"];
    NSMutableArray *extra = [NSMutableArray array];
    if ([extraObj isKindOfClass:NSArray.class]) for (id k in extraObj) if ([k isKindOfClass:NSString.class]) [extra addObject:CLDFold(k)];
    for (NSString *k in CLDSponsorPhrases()) [extra addObject:CLDFold(k)];

    NSMutableArray<CLDSponsorSegment *> *raw = [NSMutableArray array];
    for (NSUInteger i = 0; i < cues.count; i++) {
        NSMutableString *win = [NSMutableString stringWithString:cues[i].text ?: @""];
        if (i > 0 && cues[i].start - cues[i - 1].end <= 2.5) [win appendFormat:@" %@", cues[i - 1].text ?: @""];
        if (i + 1 < cues.count && cues[i + 1].start - cues[i].end <= 2.5) [win appendFormat:@" %@", cues[i + 1].text ?: @""];
        double conf = 0;
        NSString *sid = CLDClassifyCue(cues[i].text, win, extra, &conf);
        if (!sid || conf < 0.65) continue;

        double s = cues[i].start, e = cues[i].end;
        for (NSInteger prev = (NSInteger)i - 1; prev >= 0 && prev >= (NSInteger)i - 2; prev--) {
            CLDCue *pc = cues[(NSUInteger)prev];
            if (s - pc.end <= 3.0 && (CLDLeadIn(pc.text) || CLDAdTalk(pc.text))) s = pc.start;
            else break;
        }
        NSUInteger j = i + 1;
        for (; j < cues.count; j++) {
            CLDCue *c = cues[j];
            if (c.start - e > 3.5 || c.end - s > CLDSponsorMaxMergeSec()) break;
            double nextConf = 0;
            NSString *nextCat = CLDClassifyCue(c.text, nil, extra, &nextConf);
            if (nextCat || CLDAdTalk(c.text)) {
                e = c.end;
                if (nextConf > conf) conf = nextConf;
            } else {
                break;
            }
        }
        NSInteger skipSec = [CLDSettings.shared integerForKey:@"sponsor.phraseSkip"];
        if (skipSec <= 0) skipSec = 15;
        if (e - s < (double)skipSec && [CLDSponsorPhrases() count] > 0) {
            for (NSString *ph in CLDSponsorPhrases()) {
                if ([CLDFold(sid) isEqualToString:CLDFold(ph)]) { e = MAX(e, s + (double)skipSec); break; }
            }
        }
        if (e - s >= 0.8) {
            CLDSponsorSegment *seg = [CLDSponsorSegment new];
            seg.videoID = videoID;
            seg.start = s;
            seg.end = e;
            seg.category = sid;
            seg.categories = @[sid];
            seg.source = @"subtitles";
            seg.language = lang ?: @"ru";
            seg.confidence = conf;
            seg.verified = NO;
            [raw addObject:seg];
        }
        i = j - 1;
    }
    return raw;
}

#pragma mark - state of the video on screen

static NSString *gAweme;
static BOOL gIsOfficialAd = NO;
static NSArray<CLDSponsorSegment *> *gRawSegments;
static NSArray<CLDSponsorSegment *> *gMergedSegments;
static NSArray<CLDCue *> *gLastCues;
static double gDuration = 0;
static NSMutableSet<NSNumber *> *gLetPlay;
static NSMutableSet<NSNumber *> *gPrompted;
static __weak UIViewController *gFeedVC;
static CFTimeInterval gSkipAt = 0;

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
}

// Exported to CLDSeekWave.x for yellow timeline markers: @[@[@(start), @(end), label], ...]
NSArray<NSArray *> *CLDSponsorCurrentBlocks(double *outDuration) {
    if (outDuration) *outDuration = gDuration;
    if (!CLDSponsorOn() || gIsOfficialAd || !gMergedSegments.count) return nil;
    if (![CLDSettings.shared boolForKey:@"sponsor.markers"]) return nil;
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:gMergedSegments.count];
    for (CLDSponsorSegment *s in gMergedSegments) {
        [out addObject:@[@(s.start), @(s.end), s.category ?: @"generic"]];
    }
    return out;
}

static void CLDHidePillNow(void);
void CLDSponsorAudioNewVideo(void);
void CLDSponsorSpeechNewVideo(void);

static void CLDSponsorPrepare(id aweme) {
    if (!CLDSponsorOn() || !aweme) return;
    NSString *aid = nil;
    @try { id v = [aweme valueForKey:@"awemeId"]; aid = [v isKindOfClass:NSString.class] ? v : [v description]; } @catch (__unused NSException *e) {}
    if (!aid.length) return;
    if (![gAweme isEqualToString:aid]) {
        CLDHidePillNow();
        CLDSponsorAudioNewVideo();
        CLDSponsorSpeechNewVideo();
    }
    gAweme = aid;
    gRawSegments = nil;
    gMergedSegments = nil;
    gLastCues = nil;
    gLetPlay = [NSMutableSet set];
    gPrompted = [NSMutableSet set];
    // ТЗ §11.4: Detect official TikTok ad cards so we never force-seek them and break playback.
    BOOL isAd = NO;
    @try {
        id v1 = [aweme valueForKey:@"isAds"];
        if ([v1 respondsToSelector:@selector(boolValue)] && [v1 boolValue]) isAd = YES;
    } @catch (__unused NSException *e) {}
    gIsOfficialAd = isAd;
    @try { gDuration = [[[aweme valueForKey:@"video"] valueForKey:@"duration"] doubleValue] / 1000.0; } @catch (__unused NSException *e) { gDuration = 0; }
    [NSNotificationCenter.defaultCenter postNotificationName:CLDSponsorBlocksDidUpdateNotification object:nil];
    if (gIsOfficialAd) return;

    // Step 1 (ТЗ §4.1): Check local SQLite database FIRST (instant offline load, no network delay).
    [[CLDSponsorDB shared] loadSegmentsForVideoID:aid completion:^(NSArray<CLDSponsorSegment *> *cached) {
        if (![gAweme isEqualToString:aid]) return;
        if (cached.count) {
            gRawSegments = cached;
            CLDRebuildActiveSegments();
            CLDLog(@"tiktokblock: loaded %lu segment(s) from SQLite for %@", (unsigned long)cached.count, aid);
            return;
        }
        // Step 2 (ТЗ §4.2): Analyze available TikTok subtitles (RU / UK / EN) if enabled.
        if (!CLDSponsorSubtitlesOn()) return;
        NSArray *list = nil;
        @try { list = [[[aweme valueForKey:@"video"] valueForKey:@"cla"] valueForKey:@"captionList"]; } @catch (__unused NSException *e) {}
        if (![list isKindOfClass:NSArray.class] || !list.count) return;
        id pick = nil;
        for (id c in list) { @try { if ([[c valueForKey:@"isOriginalCaption"] boolValue]) { pick = c; break; } } @catch (__unused NSException *e) {} }
        if (!pick) {
            for (id c in list) {
                @try {
                    NSString *lang = [[c valueForKey:@"languageName"] description].lowercaseString ?: [[c valueForKey:@"lang"] description].lowercaseString ?: @"";
                    if ([lang hasPrefix:@"ru"] || [lang hasPrefix:@"uk"] || [lang hasPrefix:@"en"]) { pick = c; break; }
                } @catch (__unused NSException *e) {}
            }
        }
        if (!pick) pick = list.firstObject;
        NSString *url = nil;
        @try {
            url = [pick valueForKey:@"url"];
            if (![url isKindOfClass:NSString.class] || ![url hasPrefix:@"http"]) { id l = [pick valueForKey:@"urlList"]; url = [l isKindOfClass:NSArray.class] ? [l firstObject] : nil; }
        } @catch (__unused NSException *e) {}
        if (![url isKindOfClass:NSString.class] || ![url hasPrefix:@"http"]) return;
        [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:url] completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
            NSString *vtt = d.length && d.length < 500000 ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
            NSArray<CLDCue *> *cues = vtt ? CLDParseVTT(vtt) : @[];
            NSString *lang = CLDDetectLanguage(vtt ?: @"");
            NSArray<CLDSponsorSegment *> *segs = CLDAnalyzeCues(cues, aid, lang);
            if (segs.count) [[CLDSponsorDB shared] saveSegments:segs forVideoID:aid];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (![gAweme isEqualToString:aid]) return;
                gLastCues = cues;
                gRawSegments = segs;
                CLDRebuildActiveSegments();
                if (segs.count) CLDLog(@"tiktokblock: found %lu segment(s) [%@] in %@", (unsigned long)segs.count, lang, aid);
            });
        }] resume];
    }];
}

#pragma mark - notifications & skip button (ТЗ §6)

@interface CLDSkipPill : UIView
@property (nonatomic) double backTo;
@property (nonatomic) double skipTo;
@property (nonatomic) double savedSec;
@property (nonatomic) BOOL manualSkip;
@property (nonatomic, copy) NSString *category;
@property (nonatomic, copy) NSString *labelText;
@end
static CLDSkipPill *gPill;

static void CLDSeek(double t);
static void CLDShowPill(UIView *anchor, double backTo, double savedSec, NSString *cat, NSString *labelText);

@implementation CLDSkipPill
- (void)back {
    if (!gLetPlay) gLetPlay = [NSMutableSet set];
    [gLetPlay addObject:@(round(self.backTo))];
    CLDSeek(self.backTo);
    [self hideNow];
}
- (void)doSkip {
    gSkipAt = CACurrentMediaTime();
    CLDSeek(self.skipTo);
    if (CLDSponsorStatsOn()) {
        [[CLDSponsorDB shared] recordSkipForVideoID:gAweme start:self.backTo category:self.category savedSec:self.savedSec manual:YES];
    }
    UIView *win = self.superview;
    double bt = self.backTo, sv = self.savedSec;
    NSString *cat = self.category, *lbl = self.labelText;
    [self hideNow];
    if (win && CLDSponsorNotifyOn()) CLDShowPill(win, bt, sv, cat, lbl);
}
- (void)hideNow {
    [UIView animateWithDuration:0.22 animations:^{ self.alpha = 0; self.transform = CGAffineTransformMakeTranslation(0, 8); }
                     completion:^(__unused BOOL f) { [self removeFromSuperview]; if (gPill == self) gPill = nil; }];
}
@end

static void CLDHidePillNow(void) {
    if (gPill) {
        [gPill removeFromSuperview];
        gPill = nil;
    }
}

static NSString *CLDSegmentLabel(CLDSponsorSegment *seg) {
    if (seg.categories.count > 1) {
        NSMutableArray *parts = [NSMutableArray array];
        for (NSString *c in seg.categories) [parts addObject:CLDSponsorShortName(c)];
        return [parts componentsJoinedByString:@" + "];
    }
    return [CLDSponsorIDs() containsObject:seg.category] ? CLDSponsorShortName(seg.category) : (seg.category ?: CLDL(@"Реклама"));
}

static void CLDShowPillInternal(UIView *anchor, BOOL manual, double backTo, double skipTo, double savedSec, NSString *cat, NSString *labelText) {
    if (!manual && !CLDSponsorNotifyOn()) return;
    UIWindow *w = [anchor isKindOfClass:UIWindow.class] ? (UIWindow *)anchor : anchor.window;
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
    p.labelText = labelText;
    p.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.88];
    p.layer.cornerRadius = 19;
    p.layer.cornerCurve = kCACornerCurveContinuous;
    p.layer.borderWidth = 1.0;
    p.layer.borderColor = [acc colorWithAlphaComponent:0.45].CGColor;

    UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"forward.end.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]]];
    ic.tintColor = acc;

    UILabel *l = [UILabel new];
    if (manual) {
        l.text = [NSString stringWithFormat:CLDL(@"%@ · %ld с"), labelText, (long)MAX(1, llround(savedSec))];
    } else {
        l.text = [NSString stringWithFormat:CLDL(@"Пропущено %ld с · %@"), (long)MAX(1, llround(savedSec)), labelText];
    }
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    l.textColor = UIColor.whiteColor;

    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:(manual ? CLDL(@"Пропустить") : CLDL(@"Вернуться")) forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    [b setTitleColor:acc forState:UIControlStateNormal];
    [b addTarget:p action:(manual ? @selector(doSkip) : @selector(back)) forControlEvents:UIControlEventTouchUpInside];

    [l sizeToFit]; [b sizeToFit];
    CGFloat H = 38;
    CGFloat maxL = w.bounds.size.width - b.bounds.size.width - 76;
    CGFloat lw = MIN(l.bounds.size.width, MAX(80, maxL));
    CGFloat W = 14 + 16 + 7 + lw + 12 + b.bounds.size.width + 14;
    p.frame = CGRectMake((w.bounds.size.width - W) / 2, w.bounds.size.height - w.safeAreaInsets.bottom - 124, W, H);
    ic.frame = CGRectMake(14, (H - 16) / 2, 16, 16);
    l.frame = CGRectMake(CGRectGetMaxX(ic.frame) + 7, 0, lw, H);
    b.frame = CGRectMake(CGRectGetMaxX(l.frame) + 12, 0, b.bounds.size.width, H);
    [p addSubview:ic]; [p addSubview:l]; [p addSubview:b];
    p.alpha = 0;
    p.transform = CGAffineTransformMakeTranslation(0, 12);
    [w addSubview:p];
    gPill = p;
    [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.2 options:0 animations:^{
        p.alpha = 1;
        p.transform = CGAffineTransformIdentity;
    } completion:nil];
    __weak CLDSkipPill *wp = p;
    CFTimeInterval life = manual ? MIN(14.0, MAX(4.0, savedSec)) : 5.0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(life * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wp hideNow]; });
}

static void CLDShowPill(UIView *anchor, double backTo, double savedSec, NSString *cat, NSString *labelText) {
    CLDShowPillInternal(anchor, NO, backTo, 0, savedSec, cat, labelText);
}

static void CLDShowManualPill(UIView *anchor, double backTo, double skipTo, double savedSec, NSString *cat, NSString *labelText) {
    CLDShowPillInternal(anchor, YES, backTo, skipTo, savedSec, cat, labelText);
}

#pragma mark - player adapter & playback tick

id CLDPlayingEngine(void);
static void CLDSeek(double t) {
    UIViewController *vc = gFeedVC;
    SEL sel = @selector(seekToTime:completion:);
    if (![vc respondsToSelector:sel] || !vc.view.window) {
        id e = CLDPlayingEngine();
        SEL es = NSSelectorFromString(@"setCurrentPlaybackTime:complete:");
        if ([e respondsToSelector:es]) { @try { ((void (*)(id, SEL, double, id))objc_msgSend)(e, es, t, nil); } @catch (__unused NSException *x) {} return; }
        CLDLog(@"tiktokblock: no feed controller to seek");
        return;
    }
    Method m = class_getInstanceMethod(object_getClass(vc), sel);
    char ty[8] = {0};
    if (m) method_getArgumentType(m, 2, ty, sizeof ty);
    @try {
        if (ty[0] == 'f') ((void (*)(id, SEL, float, id))objc_msgSend)(vc, sel, (float)t, nil);
        else if (ty[0] == 'd') ((void (*)(id, SEL, double, id))objc_msgSend)(vc, sel, t, nil);
    } @catch (__unused NSException *e) {}
}

static void CLDSponsorTick(UISlider *s) {
    if (!CLDSponsorOn() || gIsOfficialAd || !gMergedSegments.count || gDuration <= 0 || !s.window) return;
    float span = s.maximumValue - s.minimumValue;
    if (span <= 0 || s.isTracking) return;
    double t = (s.value - s.minimumValue) / span * gDuration;
    if (CACurrentMediaTime() - gSkipAt < 1.5) return;

    NSInteger mode = CLDSponsorMode();
    double thresh = CLDSponsorThreshold();
    BOOL inAnyManual = NO;
    for (CLDSponsorSegment *seg in gMergedSegments) {
        double st = seg.start, en = seg.end;
        if (t >= st - 0.35 && t < en - 0.5 && ![gLetPlay containsObject:@(round(st))]) {
            double to = MIN(en + 0.1, gDuration - 0.2);
            double saved = MAX(1.0, to - t);
            NSString *lbl = CLDSegmentLabel(seg);
            // Manual button if Manual mode is chosen OR if segment confidence is doubtful (< threshold, ТЗ §4.4).
            BOOL useManual = (mode == 1) || (seg.confidence < thresh);
            if (useManual) {
                inAnyManual = YES;
                if (![gPrompted containsObject:@(round(st))]) {
                    [gPrompted addObject:@(round(st))];
                    CLDShowManualPill(s, st, to, saved, seg.category, lbl);
                }
                return;
            }
            gSkipAt = CACurrentMediaTime();
            CLDSeek(to);
            if (CLDSponsorStatsOn()) {
                [[CLDSponsorDB shared] recordSkipForVideoID:gAweme start:st category:seg.category savedSec:saved manual:NO];
            }
            CLDShowPill(s, st, saved, seg.category, lbl);
            return;
        }
    }
    if (!inAnyManual && gPill && gPill.manualSkip) [gPill hideNow];
}

#pragma mark - audio jingle & on-device speech triggers

void CLDSponsorAudioRun(BOOL on, BOOL (^enabled)(NSString *sid), void (^onHit)(NSString *sid, double left, double into));
static double CLDEngineTime(id e, NSString *key) {
    SEL s = NSSelectorFromString(key);
    if (![e respondsToSelector:s]) return -1;
    Method m = class_getInstanceMethod([e class], s);
    char t[8] = {0};
    if (m) method_getReturnType(m, t, sizeof t);
    if (t[0] == 'd') return ((double (*)(id, SEL))objc_msgSend)(e, s);
    if (t[0] == 'f') return ((float (*)(id, SEL))objc_msgSend)(e, s);
    return -1;
}

static void CLDSponsorHeard(NSString *sid, double left, double into) {
    if (!CLDSponsorOn() || gIsOfficialAd || !CLDSponsorEnabled(sid)) return;
    id e = CLDPlayingEngine();
    double now = CLDEngineTime(e, @"currentPlaybackTime"), dur = CLDEngineTime(e, @"duration");
    if (now < 0) return;
    double start = MAX(0, now - into);
    if ([gLetPlay containsObject:@(round(start))]) return;
    double to = now + left + 0.15;
    for (CLDSponsorSegment *seg in gMergedSegments) {
        if (seg.start <= to && seg.end > to && seg.start >= start - 3) to = seg.end + 0.1;
    }
    if (dur > 0) to = MIN(to, dur - 0.2);
    if (to <= now + 0.3) return;
    double saved = MAX(1.0, to - now);
    UIView *anchor = ((UIViewController *)gFeedVC).view ?: UIApplication.sharedApplication.keyWindow;
    NSString *lbl = CLDSponsorShortName(sid);
    if (CLDSponsorMode() == 1) {
        CLDShowManualPill(anchor, round(start), to, saved, sid, lbl);
        return;
    }
    gSkipAt = CACurrentMediaTime();
    CLDSeek(to);
    if (CLDSponsorStatsOn()) {
        [[CLDSponsorDB shared] recordSkipForVideoID:gAweme start:start category:sid savedSec:saved manual:NO];
    }
    CLDShowPill(anchor, round(start), saved, sid, lbl);
}

static void CLDSponsorPhraseHeard(NSString *phrase) {
    if (!CLDSponsorOn() || gIsOfficialAd) return;
    // ТЗ §12: Don't interrupt if known/subtitle segments already handle this moment.
    id e = CLDPlayingEngine();
    double now = CLDEngineTime(e, @"currentPlaybackTime"), dur = CLDEngineTime(e, @"duration");
    if (now < 0 || CACurrentMediaTime() - gSkipAt < 3) return;
    double start = MAX(0, now - 1.5);
    if ([gLetPlay containsObject:@(round(start))]) return;
    NSInteger step = [CLDSettings.shared integerForKey:@"sponsor.phraseSkip"];
    if (step < 5 || step > 60) step = 15;
    double to = now + step;
    for (CLDSponsorSegment *seg in gMergedSegments) {
        if (seg.start <= now + 1 && seg.end > now) to = MAX(to, seg.end + 0.1);
    }
    if (dur > 0) to = MIN(to, dur - 0.2);
    if (to <= now + 0.5) return;
    double saved = MAX(1.0, to - now);
    // Persist speech-detected segment into local SQLite cache for future offline replays (ТЗ §4.3).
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
        NSMutableArray *all = gRawSegments ? [gRawSegments mutableCopy] : [NSMutableArray array];
        [all addObject:seg];
        gRawSegments = all;
        [[CLDSponsorDB shared] saveSegments:all forVideoID:gAweme];
        CLDRebuildActiveSegments();
    }
    UIView *anchor = ((UIViewController *)gFeedVC).view ?: UIApplication.sharedApplication.keyWindow;
    NSString *lbl = [NSString stringWithFormat:@"«%@»", phrase];
    if (CLDSponsorMode() == 1) {
        CLDShowManualPill(anchor, round(start), to, saved, @"generic", lbl);
        return;
    }
    gSkipAt = CACurrentMediaTime();
    CLDSeek(to);
    if (CLDSponsorStatsOn()) {
        [[CLDSponsorDB shared] recordSkipForVideoID:gAweme start:start category:@"generic" savedSec:saved manual:NO];
    }
    CLDShowPill(anchor, round(start), saved, @"generic", lbl);
}

void CLDSponsorSpeechRun(BOOL on, NSArray<NSString *> *phrases, void (^onHit)(NSString *phrase));
static void CLDSponsorAudioSync(void) {
    CLDSponsorAudioRun(CLDSponsorOn(), ^BOOL(NSString *sid) { return CLDSponsorEnabled(sid); },
                       ^(NSString *sid, double left, double into) { CLDSponsorHeard(sid, left, into); });
    CLDSponsorSpeechRun(CLDSponsorOn() && [CLDSettings.shared boolForKey:@"sponsor.speech"], CLDSpeechTriggerPhrases(),
                        ^(NSString *phrase) { CLDSponsorPhraseHeard(phrase); });
}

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
    @try { if (CLDSponsorOn()) CLDSponsorPrepare([[(id)self valueForKey:@"viewModel"] valueForKey:@"model"]); } @catch (__unused NSException *e) {}
}
%end

%hook AWEFeedPlayerBottomProgressBar
- (void)setValue:(float)value {
    %orig;
    CLDSponsorTick((UISlider *)self);
}
- (void)setValue:(float)value animated:(BOOL)animated {
    %orig;
    CLDSponsorTick((UISlider *)self);
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        static NSString *was = nil;
        NSString *(^state)(void) = ^NSString *{
            return [NSString stringWithFormat:@"%d|%d|%d|%ld|%ld|%@",
                    CLDSponsorOn(),
                    [CLDSettings.shared boolForKey:@"sponsor.speech"],
                    CLDSponsorMergeOn(),
                    (long)CLDSponsorMaxMergeSec(),
                    (long)CLDSponsorMaxGapSec(),
                    [CLDSpeechTriggerPhrases() componentsJoinedByString:@"|"]];
        };
        was = state();
        if (CLDSponsorOn()) CLDSponsorAudioSync();
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            NSString *now = state();
            if (![now isEqualToString:was]) {
                was = now;
                CLDSponsorAudioSync();
                CLDRebuildActiveSegments();
            }
        }];
    });
}
