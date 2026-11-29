// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// MeowTok SponsorBlock Pro (sponsor.skip):
//   • 8 smart built-in categories: Rubup, Musor Drop, Natria VPN, VPN-интеграции, Кейсы/скины/донат,
//     Ставки/казино, Умный авто-детектор рекламы (any sponsor with ad-phrase clusters), and Призывы «подпишись / ТГК».
//   • Multi-track caption scanning + adjacent block merging (up to 55 s) + audio jingle & on-device speech triggers.
//   • Two modes: Auto-skip (with «Вернуться» undo pill) or Skip Button («Пропустить · <Категория> →»).
//   • Live timeline segment markers on the seek bar + saved-time statistics.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDLoc.h"

NSString * const CLDSponsorBlocksDidUpdateNotification = @"CLDSponsorBlocksDidUpdateNotification";

static BOOL CLDSponsorOn(void) { return [CLDSettings.shared boolForKey:@"sponsor.skip"]; }
static NSInteger CLDSponsorMode(void) { return [CLDSettings.shared integerForKey:@"sponsor.mode"]; } // 0 = auto, 1 = button

// Built-in categories and speech/caption triggers.
static NSDictionary<NSString *, NSArray<NSString *> *> *CLDSponsorWords(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{
            @"rubup":     @[@"rubup", @"rub up", @"рубап", @"руб ап", @"рабап", @"рубаб", @"рубапе", @"рубапа"],
            @"musordrop": @[@"musor drop", @"musordrop", @"мусор дроп", @"мусордроп", @"мусор драп", @"мусорный дроп"],
            @"natriavpn": @[@"natria", @"натрия впн", @"натрия vpn", @"натриа впн", @"натрий впн", @"натриявпн"],
            @"vpn":       @[@"planet vpn", @"hitvpn", @"хит впн", @"blancvpn", @"бланк впн", @"amnezia", @"амнезия впн",
                            @"лучший впн", @"быстрый впн", @"рабочий впн", @"впн без рекламы", @"впн в телеграме",
                            @"бот впн", @"впн бот", @"vless", @"outline vpn", @"surfshark", @"nordvpn", @"adguard vpn"],
            @"cases":     @[@"kupikod", @"купикод", @"купи код", @"playerok", @"плеерок", @"funpay", @"фанпей",
                            @"case battle", @"кейс батл", @"кейсбатл", @"ggdrop", @"ггдроп", @"гг дроп",
                            @"forcedrop", @"форсдроп", @"форс дроп", @"csgorun", @"csgo run", @"ксгоран",
                            @"battlepass", @"пополнение стим", @"пополнение steam", @"пополнить стим", @"голда дешево",
                            @"выбивай скины", @"открывай кейсы", @"крути кейсы"],
            @"betting":   @[@"1win", @"1вин", @"ванвин", @"1xbet", @"1хбет", @"melbet", @"мелбет", @"fonbet", @"фонбет",
                            @"winline", @"винлайн", @"betboom", @"бетбум", @"лига ставок", @"фрибет", @"фриспин",
                            @"слоты онлайн", @"онлайн казино", @"бонус к депозиту", @"промокод на депозит"],
            @"outro":     @[@"подписывайся на телеграм", @"мой телеграм канал", @"мой тг канал", @"мой тгк",
                            @"залетай в тгк", @"заходи в мой телеграм", @"ссылка на тг в шапке",
                            @"подпишись и поставь лайк", @"ставь лайк и подписывайся", @"переходи в мой телеграм"],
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
        @"cases":     CLDL(@"Кейсы, скины и донат"),
        @"betting":   CLDL(@"Ставки и казино"),
        @"generic":   CLDL(@"Умный авто-детектор рекламы"),
        @"outro":     CLDL(@"Призывы «подпишись / ТГК»"),
    };
    return m[sid] ?: sid;
}

static NSString *CLDSponsorShortName(NSString *sid) {
    NSDictionary *m = @{
        @"rubup":     @"Rubup",
        @"musordrop": @"Musor Drop",
        @"natriavpn": @"Natria VPN",
        @"vpn":       @"VPN",
        @"cases":     CLDL(@"Кейсы/донат"),
        @"betting":   CLDL(@"Ставки"),
        @"generic":   CLDL(@"Реклама"),
        @"outro":     CLDL(@"Призыв/ТГК"),
    };
    return m[sid] ?: sid;
}

BOOL CLDSponsorEnabled(NSString *sid) {
    id v = [CLDSettings.shared objectForKey:[@"sponsor.off." stringByAppendingString:sid]];
    if (v) return ![v boolValue];
    // «outro» is opt-in so regular videos aren't cut early unless the user enables it.
    if ([sid isEqualToString:@"outro"]) return NO;
    return YES;
}

static void CLDSponsorRecordStat(double savedSec) {
    if (savedSec < 0.5 || savedSec > 120) return;
    CLDSettings *st = CLDSettings.shared;
    NSInteger count = [st integerForKey:@"sponsor.stats.count"] + 1;
    NSInteger sec = [st integerForKey:@"sponsor.stats.sec"] + (NSInteger)llround(savedSec);
    [st setInteger:count forKey:@"sponsor.stats.count"];
    [st setInteger:sec forKey:@"sponsor.stats.sec"];
}

NSString *CLDSponsorStatsSummary(void) {
    NSInteger count = [CLDSettings.shared integerForKey:@"sponsor.stats.count"];
    NSInteger sec = [CLDSettings.shared integerForKey:@"sponsor.stats.sec"];
    if (count <= 0) return CLDL(@"пока 0 пропусков");
    if (sec >= 3600) {
        return [NSString stringWithFormat:CLDL(@"%ld пропусков · %ld ч %ld мин"), (long)count, (long)(sec / 3600), (long)((sec % 3600) / 60)];
    }
    if (sec >= 60) {
        return [NSString stringWithFormat:CLDL(@"%ld пропусков · %ld мин %ld с"), (long)count, (long)(sec / 60), (long)(sec % 60)];
    }
    return [NSString stringWithFormat:CLDL(@"%ld пропусков · %ld с"), (long)count, (long)sec];
}

void CLDSponsorResetStats(void) {
    [CLDSettings.shared setInteger:0 forKey:@"sponsor.stats.count"];
    [CLDSettings.shared setInteger:0 forKey:@"sponsor.stats.sec"];
}

static NSString *CLDFold(NSString *s) {
    return [s.lowercaseString stringByReplacingOccurrencesOfString:@"ё" withString:@"е"];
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

static NSInteger CLDAdScore(NSString *folded) {
    static NSArray *strong, *medium;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        strong = @[@"промокод", @"промо код", @"promo code", @"спонсор ролика", @"спонсор видео", @"спонсор выпуска",
                   @"рекламная интеграция", @"партнер выпуска", @"ссылка в закреп", @"ссылка в шапке",
                   @"ссылка в описании", @"ссылка в профиле", @"по моей ссылке", @"по ссылке в профиле",
                   @"по ссылке в описании", @"по ссылке в шапке", @"по промокоду", @"вводи промокод", @"мой промокод"];
        medium = @[@"ссылк", @"скидк", @"бонус", @"кейс", @"дроп", @"впн", @"vpn", @"регистр", @"описани",
                   @"переход", @"бесплатн", @"подписк", @"депозит", @"пополн", @"выигр", @"шанс", @"сайт",
                   @"приложени", @"акци", @"подарок", @"купон", @"кэшбэк", @"кешбэк", @"тариф", @"выгодн"];
    });
    NSInteger score = 0;
    for (NSString *k in strong) if ([folded containsString:k]) score += 2;
    for (NSString *k in medium) if ([folded containsString:k]) score += 1;
    return score;
}

static BOOL CLDAdTalk(NSString *text) {
    return CLDAdScore(CLDFold(text)) >= 1;
}

static BOOL CLDLeadIn(NSString *text) {
    NSString *t = CLDFold(text);
    for (NSString *k in @[@"кстати", @"спонсор", @"реклам", @"партнер", @"интеграци", @"перед началом", @"а пока", @"хочу посоветовать", @"хочу порекомендовать"]) {
        if ([t containsString:k]) return YES;
    }
    return NO;
}

static NSString *CLDCueSponsor(NSString *text, NSArray<NSString *> *extra, NSString *neighborWindow) {
    NSString *t = CLDFold(text);
    NSDictionary *w = CLDSponsorWords();
    for (NSString *sid in CLDSponsorIDs()) {
        if ([sid isEqualToString:@"generic"]) continue;
        if (!CLDSponsorEnabled(sid)) continue;
        for (NSString *k in w[sid]) if ([t containsString:k]) return sid;
    }
    for (NSString *k in extra) if (k.length >= 3 && [t containsString:k]) return k;
    // Smart generic ad detector: triggers when strong ad cues cluster in this cue or adjacent 2-cue window.
    if (CLDSponsorEnabled(@"generic")) {
        if (CLDAdScore(t) >= 3) return @"generic";
        if (neighborWindow.length && CLDAdScore(t) >= 2 && CLDAdScore(neighborWindow) >= 4) return @"generic";
    }
    return nil;
}

// User phrases («переходи по ссылке», «промокод …»).
static NSArray<NSString *> *CLDSponsorPhrases(void) {
    id v = [CLDSettings.shared objectForKey:@"sponsor.phrases"];
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:NSArray.class]) for (id k in v) if ([k isKindOfClass:NSString.class] && [(NSString *)k length] >= 3) [out addObject:k];
    return out;
}

// Combined phrases for on-device speech recognition: user's phrases + compact triggers for enabled categories.
static NSArray<NSString *> *CLDSpeechTriggerPhrases(void) {
    NSMutableOrderedSet<NSString *> *set = [NSMutableOrderedSet orderedSetWithArray:CLDSponsorPhrases()];
    if (CLDSponsorEnabled(@"rubup"))     [set addObjectsFromArray:@[@"рубап", @"руб ап"]];
    if (CLDSponsorEnabled(@"musordrop")) [set addObjectsFromArray:@[@"мусор дроп"]];
    if (CLDSponsorEnabled(@"natriavpn")) [set addObjectsFromArray:@[@"натрия впн"]];
    if (CLDSponsorEnabled(@"vpn"))       [set addObjectsFromArray:@[@"лучший впн", @"быстрый впн", @"впн без рекламы"]];
    if (CLDSponsorEnabled(@"cases"))     [set addObjectsFromArray:@[@"купикод", @"плеерок", @"кейс батл", @"пополнение стим"]];
    if (CLDSponsorEnabled(@"betting"))   [set addObjectsFromArray:@[@"ванвин", @"фонбет", @"винлайн", @"мелбет"]];
    if (CLDSponsorEnabled(@"generic"))   [set addObjectsFromArray:@[@"по промокоду", @"вводи промокод", @"ссылка в шапке", @"ссылка в описании", @"спонсор ролика"]];
    if (CLDSponsorEnabled(@"outro"))     [set addObjectsFromArray:@[@"мой телеграм канал", @"залетай в тгк"]];
    return set.array;
}

// Blocks: @[start, end, sponsor]
static NSArray<NSArray *> *CLDFindBlocks(NSArray<CLDCue *> *cues) {
    id extraObj = [CLDSettings.shared objectForKey:@"sponsor.extra"];
    NSMutableArray *extra = [NSMutableArray array];
    if ([extraObj isKindOfClass:NSArray.class]) for (id k in extraObj) if ([k isKindOfClass:NSString.class]) [extra addObject:CLDFold(k)];
    for (NSString *k in CLDSponsorPhrases()) [extra addObject:CLDFold(k)];

    NSMutableArray *rawBlocks = [NSMutableArray array];
    for (NSUInteger i = 0; i < cues.count; i++) {
        NSString *win = cues[i].text ?: @"";
        if (i + 1 < cues.count && cues[i + 1].start - cues[i].end <= 3.0) {
            win = [win stringByAppendingFormat:@" %@", cues[i + 1].text ?: @""];
        }
        NSString *sid = CLDCueSponsor(cues[i].text, extra, CLDFold(win));
        if (!sid) continue;
        double s = cues[i].start, e = cues[i].end;
        // Include up to 2 lead-in cues right before the sponsor mention.
        for (NSInteger prev = (NSInteger)i - 1; prev >= 0 && prev >= (NSInteger)i - 2; prev--) {
            CLDCue *pc = cues[(NSUInteger)prev];
            if (s - pc.end <= 4.0 && (CLDLeadIn(pc.text) || CLDAdTalk(pc.text))) s = pc.start;
            else break;
        }
        NSUInteger j = i + 1;
        NSInteger nonAdBridge = 0;
        for (; j < cues.count; j++) {
            CLDCue *c = cues[j];
            if (c.start - e > 4.5 || c.end - s > 55.0) break;
            if (CLDCueSponsor(c.text, extra, nil) || CLDAdTalk(c.text)) {
                e = c.end;
                nonAdBridge = 0;
            } else if (nonAdBridge == 0 && j + 1 < cues.count && cues[j + 1].start - c.end <= 2.5 && CLDAdTalk(cues[j + 1].text)) {
                // Allow a single short bridge cue (e.g. «и да, ребята») between two ad cues.
                nonAdBridge = 1;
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
        if (e - s >= 0.8) [rawBlocks addObject:@[@(s), @(e), sid]];
        i = j - 1;
    }

    // Merge adjacent blocks separated by <= 3.5 s (up to 55 s total) for one smooth skip.
    NSMutableArray *merged = [NSMutableArray array];
    for (NSArray *b in rawBlocks) {
        if (merged.count) {
            NSArray *prev = merged.lastObject;
            double ps = [prev[0] doubleValue], pe = [prev[1] doubleValue];
            double cs = [b[0] doubleValue], ce = [b[1] doubleValue];
            if (cs - pe <= 3.5 && ce - ps <= 55.0) {
                merged[merged.count - 1] = @[@(ps), @(MAX(pe, ce)), prev[2]];
                continue;
            }
        }
        [merged addObject:b];
    }
    return merged;
}

#pragma mark - state of the video on screen

static NSString *gAweme;
static NSArray<NSArray *> *gBlocks;
static double gDuration = 0;
static NSMutableSet<NSNumber *> *gLetPlay;
static NSMutableSet<NSNumber *> *gPrompted;
static NSCache<NSString *, NSArray *> *gBlockCache;
static __weak UIViewController *gFeedVC;
static CFTimeInterval gSkipAt = 0;

NSArray<NSArray *> *CLDSponsorCurrentBlocks(double *outDuration) {
    if (outDuration) *outDuration = gDuration;
    if (!CLDSponsorOn()) return nil;
    id m = [CLDSettings.shared objectForKey:@"sponsor.markers"];
    if (m && ![m boolValue]) return nil;
    return gBlocks;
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
    gBlocks = nil;
    gLetPlay = [NSMutableSet set];
    gPrompted = [NSMutableSet set];
    @try { gDuration = [[[aweme valueForKey:@"video"] valueForKey:@"duration"] doubleValue] / 1000.0; } @catch (__unused NSException *e) { gDuration = 0; }
    [NSNotificationCenter.defaultCenter postNotificationName:CLDSponsorBlocksDidUpdateNotification object:nil];
    if (!gBlockCache) { gBlockCache = [NSCache new]; gBlockCache.countLimit = 60; }
    NSArray *cached = [gBlockCache objectForKey:aid];
    if (cached) {
        gBlocks = cached;
        [NSNotificationCenter.defaultCenter postNotificationName:CLDSponsorBlocksDidUpdateNotification object:nil];
        return;
    }
    NSArray *list = nil;
    @try { list = [[[aweme valueForKey:@"video"] valueForKey:@"cla"] valueForKey:@"captionList"]; } @catch (__unused NSException *e) {}
    if (![list isKindOfClass:NSArray.class] || !list.count) return;
    // Prefer original caption, then Russian/Ukrainian/English tracks, then first track.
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
        NSArray *blocks = vtt ? CLDFindBlocks(CLDParseVTT(vtt)) : @[];
        dispatch_async(dispatch_get_main_queue(), ^{
            [gBlockCache setObject:blocks forKey:aid];
            if ([gAweme isEqualToString:aid]) {
                gBlocks = blocks;
                [NSNotificationCenter.defaultCenter postNotificationName:CLDSponsorBlocksDidUpdateNotification object:nil];
            }
            if (blocks.count) CLDLog(@"sponsor: %lu block(s) in %@ (%@)", (unsigned long)blocks.count, aid, blocks.firstObject[2]);
        });
    }] resume];
}

#pragma mark - the pill (Auto-skip undo OR Manual Skip button)

@interface CLDSkipPill : UIView
@property (nonatomic) double backTo;
@property (nonatomic) double skipTo;
@property (nonatomic) double savedSec;
@property (nonatomic) BOOL manualSkip;
@property (nonatomic, copy) NSString *sid;
@end
static CLDSkipPill *gPill;

static void CLDSeek(double t);
static void CLDShowPill(UIView *anchor, double backTo, double savedSec, NSString *sid);

@implementation CLDSkipPill
- (void)back {
    if (!gLetPlay) gLetPlay = [NSMutableSet set];
    [gLetPlay addObject:@(self.backTo)];
    CLDSeek(self.backTo);
    [self hideNow];
}
- (void)doSkip {
    gSkipAt = CACurrentMediaTime();
    CLDSeek(self.skipTo);
    CLDSponsorRecordStat(self.savedSec);
    UIView *win = self.superview;
    double bt = self.backTo, sv = self.savedSec;
    NSString *s = self.sid;
    [self hideNow];
    if (win) CLDShowPill(win, bt, sv, s);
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

static void CLDShowPillInternal(UIView *anchor, BOOL manual, double backTo, double skipTo, double savedSec, NSString *sid) {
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
    p.sid = sid;
    p.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.88];
    p.layer.cornerRadius = 19;
    p.layer.cornerCurve = kCACornerCurveContinuous;
    p.layer.borderWidth = 1.0;
    p.layer.borderColor = [acc colorWithAlphaComponent:0.45].CGColor;

    UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"forward.end.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]]];
    ic.tintColor = acc;

    NSString *name = [CLDSponsorIDs() containsObject:sid] ? CLDSponsorShortName(sid) : sid;
    UILabel *l = [UILabel new];
    if (manual) {
        l.text = [NSString stringWithFormat:CLDL(@"%@ · %ld с"), name, (long)MAX(1, llround(savedSec))];
    } else {
        l.text = [NSString stringWithFormat:CLDL(@"Пропущено %ld с · %@"), (long)MAX(1, llround(savedSec)), name];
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
    CFTimeInterval life = manual ? MIN(12.0, MAX(4.0, savedSec)) : 5.0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(life * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wp hideNow]; });
}

static void CLDShowPill(UIView *anchor, double backTo, double savedSec, NSString *sid) {
    CLDShowPillInternal(anchor, NO, backTo, 0, savedSec, sid);
}

static void CLDShowManualPill(UIView *anchor, double backTo, double skipTo, double savedSec, NSString *sid) {
    CLDShowPillInternal(anchor, YES, backTo, skipTo, savedSec, sid);
}

#pragma mark - seeking

id CLDPlayingEngine(void);
static void CLDSeek(double t) {
    UIViewController *vc = gFeedVC;
    SEL sel = @selector(seekToTime:completion:);
    if (![vc respondsToSelector:sel] || !vc.view.window) {
        id e = CLDPlayingEngine();
        SEL es = NSSelectorFromString(@"setCurrentPlaybackTime:complete:");
        if ([e respondsToSelector:es]) { @try { ((void (*)(id, SEL, double, id))objc_msgSend)(e, es, t, nil); } @catch (__unused NSException *x) {} return; }
        CLDLog(@"sponsor: no feed controller to seek");
        return;
    }
    Method m = class_getInstanceMethod(object_getClass(vc), sel);
    char ty[8] = {0};
    if (m) method_getArgumentType(m, 2, ty, sizeof ty);
    @try {
        if (ty[0] == 'f') ((void (*)(id, SEL, float, id))objc_msgSend)(vc, sel, (float)t, nil);
        else if (ty[0] == 'd') ((void (*)(id, SEL, double, id))objc_msgSend)(vc, sel, t, nil);
        else CLDLog(@"sponsor: seekToTime takes '%s' — skipped", ty);
    } @catch (__unused NSException *e) {}
}

static void CLDSponsorTick(UISlider *s) {
    if (!CLDSponsorOn() || !gBlocks.count || gDuration <= 0 || !s.window) return;
    float span = s.maximumValue - s.minimumValue;
    if (span <= 0 || s.isTracking) return;
    double t = (s.value - s.minimumValue) / span * gDuration;
    if (CACurrentMediaTime() - gSkipAt < 1.5) return;
    NSInteger mode = CLDSponsorMode();
    for (NSArray *b in gBlocks) {
        double st = [b[0] doubleValue], en = [b[1] doubleValue];
        if (t >= st - 0.25 && t < en - 0.6 && ![gLetPlay containsObject:@(st)]) {
            double to = MIN(en + 0.1, gDuration - 0.2);
            double saved = MAX(1.0, to - t);
            if (mode == 1) {
                if (![gPrompted containsObject:@(st)]) {
                    [gPrompted addObject:@(st)];
                    CLDShowManualPill(s, st, to, saved, b[2]);
                }
                return;
            }
            gSkipAt = CACurrentMediaTime();
            CLDSeek(to);
            CLDSponsorRecordStat(saved);
            CLDShowPill(s, st, saved, b[2]);
            static int n; if (n++ < 6) CLDLog(@"sponsor: skipped %.1f–%.1f s (%@)", st, en, b[2]);
            return;
        }
    }
}

#pragma mark - by sound & on-device speech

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
    if (!CLDSponsorOn() || !CLDSponsorEnabled(sid)) return;
    id e = CLDPlayingEngine();
    double now = CLDEngineTime(e, @"currentPlaybackTime"), dur = CLDEngineTime(e, @"duration");
    if (now < 0) return;
    double start = MAX(0, now - into);
    if ([gLetPlay containsObject:@(round(start))]) return;
    double to = now + left + 0.15;
    for (NSArray *b in gBlocks) {
        double st = [b[0] doubleValue], en = [b[1] doubleValue];
        if (st <= to && en > to && st >= start - 3) to = en + 0.1;
    }
    if (dur > 0) to = MIN(to, dur - 0.2);
    if (to <= now + 0.3) return;
    double saved = MAX(1.0, to - now);
    UIView *anchor = ((UIViewController *)gFeedVC).view ?: UIApplication.sharedApplication.keyWindow;
    if (CLDSponsorMode() == 1) {
        CLDShowManualPill(anchor, round(start), to, saved, sid);
        return;
    }
    gSkipAt = CACurrentMediaTime();
    CLDSeek(to);
    CLDSponsorRecordStat(saved);
    CLDShowPill(anchor, round(start), saved, sid);
    CLDLog(@"sponsor: heard %@ at %.1f s, skipped to %.1f s", sid, start, to);
}

static void CLDSponsorPhraseHeard(NSString *phrase) {
    if (!CLDSponsorOn()) return;
    id e = CLDPlayingEngine();
    double now = CLDEngineTime(e, @"currentPlaybackTime"), dur = CLDEngineTime(e, @"duration");
    if (now < 0 || CACurrentMediaTime() - gSkipAt < 3) return;
    double start = MAX(0, now - 1.5);
    if ([gLetPlay containsObject:@(round(start))]) return;
    NSInteger step = [CLDSettings.shared integerForKey:@"sponsor.phraseSkip"];
    if (step < 5 || step > 60) step = 15;
    double to = now + step;
    for (NSArray *b in gBlocks) {
        double st = [b[0] doubleValue], en = [b[1] doubleValue];
        if (st <= now + 1 && en > now) to = MAX(to, en + 0.1);
    }
    if (dur > 0) to = MIN(to, dur - 0.2);
    if (to <= now + 0.5) return;
    double saved = MAX(1.0, to - now);
    UIView *anchor = ((UIViewController *)gFeedVC).view ?: UIApplication.sharedApplication.keyWindow;
    NSString *label = [NSString stringWithFormat:@"«%@»", phrase];
    if (CLDSponsorMode() == 1) {
        CLDShowManualPill(anchor, round(start), to, saved, label);
        return;
    }
    gSkipAt = CACurrentMediaTime();
    CLDSeek(to);
    CLDSponsorRecordStat(saved);
    CLDShowPill(anchor, round(start), saved, label);
    CLDLog(@"sponsor: phrase «%@» at %.1f s, skipped to %.1f s", phrase, now, to);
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
            return [NSString stringWithFormat:@"%d|%d|%@", CLDSponsorOn(), [CLDSettings.shared boolForKey:@"sponsor.speech"],
                    [CLDSpeechTriggerPhrases() componentsJoinedByString:@"|"]];
        };
        was = state();
        if (CLDSponsorOn()) CLDSponsorAudioSync();
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            NSString *now = state();
            if (![now isEqualToString:was]) { was = now; CLDSponsorAudioSync(); }
        }];
    });
}
