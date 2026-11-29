// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Пропуск спонсор-блока» (sponsor.skip, 2.1.4, owner ТЗ 6.1: Rubup, Musor Drop, Natria VPN и другие).
// Honest note: TikTok's player never hands its audio to anyone, so a live audio fingerprint of what plays is not
// possible from a tweak. What TikTok DOES give is the video's own speech as timed captions (aweme.video.cla.captionList
// → TTKCaptionModel.url, WebVTT — the auto captions of the original language). The insert is found there:
//   1. a cue naming a sponsor the user keeps on (built-in: Rubup, Musor Drop, Natria VPN — spelled every way the
//      speech recogniser writes them; plus the user's own words) starts a block;
//   2. the block grows over the next cues that keep talking ad language (промокод, ссылка, скидка, бонус, кейс,
//      VPN …), at most 45 s, and takes in a «кстати / спонсор / реклама» lead-in right before it;
//   3. while the video plays (TikTok's own seek bar gives the time) entering a block jumps past it through the feed's
//      own -[AWENewFeedTableViewController seekToTime:completion:]; a small pill «Баннер пропущен · Вернуться» shows
//      for 5 s — «Вернуться» goes back to the block's start and lets it play this time.
// No captions on a video → nothing is skipped (no guessing). CPU: one small text file per video, nothing per frame.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDLoc.h"

static BOOL CLDSponsorOn(void) { return [CLDSettings.shared boolForKey:@"sponsor.skip"]; }

// The built-in sponsors: id → the ways captions write it.
static NSDictionary<NSString *, NSArray<NSString *> *> *CLDSponsorWords(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{
            @"rubup":     @[@"rubup", @"rub up", @"рубап", @"руб ап", @"рабап", @"рубаб", @"рубапе", @"рубапа"],
            @"musordrop": @[@"musor drop", @"musordrop", @"мусор дроп", @"мусордроп", @"мусор драп", @"мусорный дроп"],
            @"natriavpn": @[@"natria", @"натрия впн", @"натрия vpn", @"натриа впн", @"натрий впн", @"натриявпн"],   // never a bare «натрия» (chemistry)
        };
    });
    return d;
}
NSArray<NSString *> *CLDSponsorIDs(void) { return @[@"rubup", @"musordrop", @"natriavpn"]; }
NSString *CLDSponsorName(NSString *sid) {
    return @{ @"rubup": @"Rubup", @"musordrop": @"Musor Drop", @"natriavpn": @"Natria VPN" }[sid] ?: sid;
}
static BOOL CLDSponsorEnabled(NSString *sid) {
    id v = [CLDSettings.shared objectForKey:[@"sponsor.off." stringByAppendingString:sid]];
    return !(v && [v boolValue]);
}

static NSString *CLDFold(NSString *s) {
    s = [s.lowercaseString stringByReplacingOccurrencesOfString:@"ё" withString:@"е"];
    return s;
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

static NSString *CLDCueSponsor(NSString *text, NSArray<NSString *> *extra) {
    NSString *t = CLDFold(text);
    NSDictionary *w = CLDSponsorWords();
    for (NSString *sid in CLDSponsorIDs()) {
        if (!CLDSponsorEnabled(sid)) continue;
        for (NSString *k in w[sid]) if ([t containsString:k]) return sid;
    }
    for (NSString *k in extra) if (k.length >= 3 && [t containsString:k]) return k;
    return nil;
}
static BOOL CLDAdTalk(NSString *text) {
    static NSArray *ad;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ad = @[@"промокод", @"промо код", @"ссылк", @"скидк", @"бонус", @"кейс", @"дроп", @"впн", @"vpn", @"регистр", @"описани",
               @"переход", @"бесплатн", @"подписк", @"депозит", @"пополн", @"выигр", @"шанс", @"сайт", @"приложени"];
    });
    NSString *t = CLDFold(text);
    for (NSString *k in ad) if ([t containsString:k]) return YES;
    return NO;
}
static BOOL CLDLeadIn(NSString *text) {
    NSString *t = CLDFold(text);
    for (NSString *k in @[@"кстати", @"спонсор", @"реклам", @"партнер", @"интеграци"]) if ([t containsString:k]) return YES;
    return NO;
}

// Blocks: @[start, end, sponsor]
// 2.1.7 (owner: «добавь к нему так же пропуск по фразам»): the user's phrases («переходи по ссылке», «промокод …»).
static NSArray<NSString *> *CLDSponsorPhrases(void) {
    id v = [CLDSettings.shared objectForKey:@"sponsor.phrases"];
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:NSArray.class]) for (id k in v) if ([k isKindOfClass:NSString.class] && [(NSString *)k length] >= 3) [out addObject:k];
    return out;
}
static NSArray<NSArray *> *CLDFindBlocks(NSArray<CLDCue *> *cues) {
    id extraObj = [CLDSettings.shared objectForKey:@"sponsor.extra"];
    NSMutableArray *extra = [NSMutableArray array];
    if ([extraObj isKindOfClass:NSArray.class]) for (id k in extraObj) if ([k isKindOfClass:NSString.class]) [extra addObject:CLDFold(k)];
    // A phrase in a caption starts a block the same way a sponsor's name does.
    for (NSString *k in CLDSponsorPhrases()) [extra addObject:CLDFold(k)];
    NSMutableArray *blocks = [NSMutableArray array];
    for (NSUInteger i = 0; i < cues.count; i++) {
        NSString *sid = CLDCueSponsor(cues[i].text, extra);
        if (!sid) continue;
        double s = cues[i].start, e = cues[i].end;
        if (i > 0 && cues[i - 1].end > s - 5 && (CLDLeadIn(cues[i - 1].text) || CLDAdTalk(cues[i - 1].text))) s = cues[i - 1].start;
        NSUInteger j = i + 1;
        for (; j < cues.count; j++) {
            CLDCue *c = cues[j];
            if (c.start - e > 4 || c.end - s > 45) break;
            if (CLDCueSponsor(c.text, extra) || CLDAdTalk(c.text)) e = c.end; else break;
        }
        NSInteger skipSec = [CLDSettings.shared integerForKey:@"sponsor.phraseSkip"];
        if (skipSec <= 0) skipSec = 10;
        if (e - s < (double)skipSec && [CLDSponsorPhrases() count] > 0) {
            for (NSString *ph in CLDSponsorPhrases()) {
                if ([CLDFold(sid) isEqualToString:CLDFold(ph)]) { e = MAX(e, s + (double)skipSec); break; }
            }
        }
        if (e - s >= 0.8) [blocks addObject:@[@(s), @(e), sid]];
        i = j - 1;
    }
    return blocks;
}

#pragma mark - state of the video on screen

static NSString *gAweme;                 // id of the video on screen
static NSArray<NSArray *> *gBlocks;      // its blocks
static double gDuration = 0;
static NSMutableSet<NSNumber *> *gLetPlay;   // block starts the user chose to watch («Вернуться»)
static NSCache<NSString *, NSArray *> *gBlockCache;
static __weak UIViewController *gFeedVC;
static CFTimeInterval gSkipAt = 0;

void CLDSponsorAudioNewVideo(void);
void CLDSponsorSpeechNewVideo(void);
static void CLDSponsorPrepare(id aweme) {
    if (!CLDSponsorOn() || !aweme) return;
    NSString *aid = nil;
    @try { id v = [aweme valueForKey:@"awemeId"]; aid = [v isKindOfClass:NSString.class] ? v : [v description]; } @catch (__unused NSException *e) {}
    if (!aid.length) return;
    if (![gAweme isEqualToString:aid]) { CLDSponsorAudioNewVideo(); CLDSponsorSpeechNewVideo(); }
    gAweme = aid;
    gBlocks = nil;
    gLetPlay = [NSMutableSet set];
    @try { gDuration = [[[aweme valueForKey:@"video"] valueForKey:@"duration"] doubleValue] / 1000.0; } @catch (__unused NSException *e) { gDuration = 0; }
    if (!gBlockCache) { gBlockCache = [NSCache new]; gBlockCache.countLimit = 40; }
    NSArray *cached = [gBlockCache objectForKey:aid];
    if (cached) { gBlocks = cached; return; }
    NSArray *list = nil;
    @try { list = [[[aweme valueForKey:@"video"] valueForKey:@"cla"] valueForKey:@"captionList"]; } @catch (__unused NSException *e) {}
    if (![list isKindOfClass:NSArray.class] || !list.count) return;
    id pick = nil;
    for (id c in list) { @try { if ([[c valueForKey:@"isOriginalCaption"] boolValue]) { pick = c; break; } } @catch (__unused NSException *e) {} }
    if (!pick) pick = list.firstObject;
    NSString *url = nil;
    @try {
        url = [pick valueForKey:@"url"];
        if (![url isKindOfClass:NSString.class] || ![url hasPrefix:@"http"]) { id l = [pick valueForKey:@"urlList"]; url = [l isKindOfClass:NSArray.class] ? [l firstObject] : nil; }
    } @catch (__unused NSException *e) {}
    if (![url isKindOfClass:NSString.class] || ![url hasPrefix:@"http"]) return;
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:url] completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
        NSString *vtt = d.length && d.length < 400000 ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
        NSArray *blocks = vtt ? CLDFindBlocks(CLDParseVTT(vtt)) : @[];
        dispatch_async(dispatch_get_main_queue(), ^{
            [gBlockCache setObject:blocks forKey:aid];
            if ([gAweme isEqualToString:aid]) gBlocks = blocks;
            if (blocks.count) CLDLog(@"sponsor: %lu block(s) in %@ (%@)", (unsigned long)blocks.count, aid, blocks.firstObject[2]);
        });
    }] resume];
}

#pragma mark - the pill

@interface CLDSkipPill : UIView
@property (nonatomic) double backTo;
@end
static CLDSkipPill *gPill;

static void CLDSeek(double t);

@implementation CLDSkipPill
- (void)back {
    if (!gLetPlay) gLetPlay = [NSMutableSet set];
    [gLetPlay addObject:@(self.backTo)];
    CLDSeek(self.backTo);
    [self hideNow];
}
- (void)hideNow {
    [UIView animateWithDuration:0.25 animations:^{ self.alpha = 0; } completion:^(__unused BOOL f) { [self removeFromSuperview]; if (gPill == self) gPill = nil; }];
}
@end

static void CLDShowPill(UIView *anchor, double backTo, NSString *sid) {
    UIWindow *w = anchor.window;
    if (!w) return;
    [gPill removeFromSuperview];
    CLDSkipPill *p = [CLDSkipPill new];
    p.backTo = backTo;
    p.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.82];
    p.layer.cornerRadius = 18;
    p.layer.cornerCurve = kCACornerCurveContinuous;
    UILabel *l = [UILabel new];
    l.text = [NSString stringWithFormat:CLDL(@"Баннер пропущен · %@"), [CLDSponsorIDs() containsObject:sid] ? CLDSponsorName(sid) : sid];
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    l.textColor = UIColor.whiteColor;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:CLDL(@"Вернуться") forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    [b setTitleColor:CLDTheme.shared.accentBright forState:UIControlStateNormal];
    [b addTarget:p action:@selector(back) forControlEvents:UIControlEventTouchUpInside];
    [l sizeToFit]; [b sizeToFit];
    CGFloat W = l.bounds.size.width + b.bounds.size.width + 40, H = 36;
    p.frame = CGRectMake((w.bounds.size.width - W) / 2, w.bounds.size.height - w.safeAreaInsets.bottom - 120, W, H);
    l.frame = CGRectMake(14, 0, l.bounds.size.width, H);
    b.frame = CGRectMake(CGRectGetMaxX(l.frame) + 10, 0, b.bounds.size.width, H);
    [p addSubview:l]; [p addSubview:b];
    p.alpha = 0;
    p.transform = CGAffineTransformMakeTranslation(0, 12);
    [w addSubview:p];
    gPill = p;
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{ p.alpha = 1; p.transform = CGAffineTransformIdentity; } completion:nil];
    __weak CLDSkipPill *wp = p;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wp hideNow]; });
}

#pragma mark - seeking

id CLDPlayingEngine(void);
static void CLDSeek(double t) {
    UIViewController *vc = gFeedVC;
    SEL sel = @selector(seekToTime:completion:);
    if (![vc respondsToSelector:sel] || !vc.view.window) {
        // 2.1.6: no feed on screen (a profile's video, search): the playing engine itself.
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
    if (CACurrentMediaTime() - gSkipAt < 1.5) return;   // the seek is still landing
    for (NSArray *b in gBlocks) {
        double st = [b[0] doubleValue], en = [b[1] doubleValue];
        if (t >= st - 0.25 && t < en - 0.6 && ![gLetPlay containsObject:@(st)]) {
            gSkipAt = CACurrentMediaTime();
            CLDSeek(MIN(en + 0.1, gDuration - 0.2));
            CLDShowPill(s, st, b[2]);
            static int n; if (n++ < 6) CLDLog(@"sponsor: skipped %.1f–%.1f s (%@)", st, en, b[2]);
            return;
        }
    }
}

#pragma mark - by sound (2.1.6, CLDSponsorAudio.m)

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
// The sponsor's sound was heard: `into` seconds of it played, `left` to go — the video jumps to its end.
static void CLDSponsorHeard(NSString *sid, double left, double into) {
    if (!CLDSponsorOn() || !CLDSponsorEnabled(sid)) return;
    id e = CLDPlayingEngine();
    double now = CLDEngineTime(e, @"currentPlaybackTime"), dur = CLDEngineTime(e, @"duration");
    if (now < 0) return;
    double start = MAX(0, now - into);
    if ([gLetPlay containsObject:@(round(start))]) return;   // «Вернуться» was tapped for this one
    double to = now + left + 0.15;
    // The captions may know a longer insert (a talk after the jingle): its end wins.
    for (NSArray *b in gBlocks) {
        double st = [b[0] doubleValue], en = [b[1] doubleValue];
        if (st <= to && en > to && st >= start - 3) to = en + 0.1;
    }
    if (dur > 0) to = MIN(to, dur - 0.2);
    if (to <= now + 0.3) return;
    gSkipAt = CACurrentMediaTime();
    CLDSeek(to);
    UIView *anchor = ((UIViewController *)gFeedVC).view ?: UIApplication.sharedApplication.keyWindow;
    CLDShowPill(anchor, round(start), sid);
    CLDLog(@"sponsor: heard %@ at %.1f s, skipped to %.1f s", sid, start, to);
}
// 2.1.7: a phrase was heard in the speech (CLDSponsorSpeech.m). Where it ends is not known from one phrase, so the
// video moves on by the user's step («Пропускать после фразы», 15 s by default) — or to the end of a caption block that
// covers that moment; «Вернуться» goes back to where it was.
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
    gSkipAt = CACurrentMediaTime();
    CLDSeek(to);
    UIView *anchor = ((UIViewController *)gFeedVC).view ?: UIApplication.sharedApplication.keyWindow;
    CLDShowPill(anchor, round(start), [NSString stringWithFormat:@"«%@»", phrase]);
    CLDLog(@"sponsor: phrase «%@» at %.1f s, skipped to %.1f s", phrase, now, to);
}
void CLDSponsorSpeechRun(BOOL on, NSArray<NSString *> *phrases, void (^onHit)(NSString *phrase));
static void CLDSponsorAudioSync(void) {
    CLDSponsorAudioRun(CLDSponsorOn(), ^BOOL(NSString *sid) { return CLDSponsorEnabled(sid); },
                       ^(NSString *sid, double left, double into) { CLDSponsorHeard(sid, left, into); });
    CLDSponsorSpeechRun(CLDSponsorOn() && [CLDSettings.shared boolForKey:@"sponsor.speech"], CLDSponsorPhrases(),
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
        // On / off, the speech switch and the phrases: any change of them starts or stops the listeners again.
        NSString *(^state)(void) = ^NSString *{
            return [NSString stringWithFormat:@"%d|%d|%@", CLDSponsorOn(), [CLDSettings.shared boolForKey:@"sponsor.speech"],
                    [CLDSponsorPhrases() componentsJoinedByString:@"|"]];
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
