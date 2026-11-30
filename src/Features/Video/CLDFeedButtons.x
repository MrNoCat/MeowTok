// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Feed side buttons (0.84), right under the search icon (owner's photo 9):
//
// «Режим настроения» (feature.mood, owner: «кнопка, где можно выбрать вайб — спокойный, энергичный или
// загадочный; весь интерфейс перекрашивается под это настроение, плюс лента листается чуть медленнее
// или быстрее — чисто интерфейсная плюшка»): a vibe is a LIVE ACCENT (CLDThemeSetLiveAccent — every
// MeowTok and tinted TikTok colour follows it) plus an animation tempo: the app windows' layer speed
// (calm 0.8×, energetic 1.25×, mysterious 0.9×) — page transitions, sheets, buttons, the feed's
// page settle.
//
// 0.98 (owner: «режим настроения не подбирает видео»): a vibe now also
//  • picks videos: the resting video's hashtags / caption are matched against the vibe's dictionary (many words,
//    spellings and word forms — ru / uk / en / translit); a video that does not match is passed by with the same
//    scroll a swipe does («mood.feed», on). Only what TikTok already shows is looked at — no requests of ours;
//  • finds videos: «Найти видео» opens TikTok's own hashtag page for one of the vibe's hashtags (through TikTok's
//    link handling, CLDOpenTikTokURL), so the clips come from TikTok's own search;
//  • styles the video: «Грустный» close to black-and-white (a saturation blend over the video) with a muted grey
//    accent, «Энергичный» brighter (a soft-light lift), «Загадочный» a little darker, «Обычный» untouched;
//  • is chosen in the mod's menu too (CLDMoodPick / CLDMoodSearch).
//
// «Автопролистывание» (feature.autoScroll, owner: «настраивается: сколько секунд смотреть или видео
// целиком, листание фото в ленте; включается кнопкой»): the button starts / stops it. While on, the
// video at rest is watched for N seconds or to its end (TikTok's own progress bar says where it is),
// a photo post's pictures are turned every few seconds, then the feed goes to the next one — by
// scrolling TikTok's own feed list, as a swipe does.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDSheet.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDSafeKV.h"

void CLDOpenTikTokURL(NSURL *url);   // CLDLinkOpen.x: a TikTok link through TikTok's own handling

extern NSString * const CLDAdaptiveDidChangeNotification;
BOOL CLDAdaptiveIsOn(void);

static const void *kSideKey = &kSideKey;
static NSHashTable<UIView *> *gFeedViews;
static BOOL gAutoOn = NO;   // the auto-scroll button's state (this session)
// 0.104 (owner: «на время полностью удали функцию авто пролистывание»): switched off in code — no button in the feed,
// no menu rows, TikTok's own long-press «Автоматическая прокрутка» is left alone. The code stays for its return.
static const BOOL kAutoScrollRemoved = YES;

#pragma mark - mood

// 0.89 (owner: «сделай режимы настроения более отличающиеся, там цветовая гамма меняется»): the vibes
// drive the live accent, so a stronger, more saturated hue repaints the whole UI more; the tempo spread
// is wider too, so «спокойный» and «энергичный» feel clearly different.
static UIColor *CLDMoodColor(NSInteger v) {
    switch (v) {
        case 1: return [UIColor colorWithHue:0.50 saturation:0.72 brightness:0.80 alpha:1];   // calm: deep teal
        case 2: return [UIColor colorWithHue:0.02 saturation:0.95 brightness:1.00 alpha:1];   // energetic: hot coral
        case 3: return [UIColor colorWithHue:0.78 saturation:0.85 brightness:0.66 alpha:1];   // mysterious: deep violet
        case 4: {   // sad: the user's own accent pulled toward grey / black — muted, not gone (owner: «но не сильно»)
            UIColor *live = CLDThemeLiveAccent();
            CLDThemeSetLiveAccent(nil);
            UIColor *base = CLDTheme.shared.accentBright;
            CLDThemeSetLiveAccent(live);
            CGFloat r = 0.5, g = 0.5, b = 0.5, a = 1;
            [base getRed:&r green:&g blue:&b alpha:&a];
            const CGFloat k = 0.5, grey = 0.34;
            return [UIColor colorWithRed:r * (1 - k) + grey * k green:g * (1 - k) + grey * k blue:b * (1 - k) + grey * k alpha:1];
        }
        default: return nil;
    }
}
static float CLDMoodSpeed(NSInteger v) { return v == 1 ? 0.6f : v == 2 ? 1.55f : v == 3 ? 0.82f : v == 4 ? 0.85f : 1.0f; }
__attribute__((unused)) static NSString *CLDMoodSymbol(NSInteger v) {
    return v == 1 ? @"leaf.fill" : v == 2 ? @"bolt.fill" : v == 3 ? @"moon.stars.fill" : v == 4 ? @"cloud.rain.fill" : @"theatermasks";
}
// 2.1.1 (owner): «Режим настроения» is removed — never on.
static BOOL CLDMoodOn(void) { return NO; }
static NSInteger CLDMoodVibe(void) { return CLDMoodOn() ? [CLDSettings.shared integerForKey:@"mood.vibe"] : 0; }

static void CLDMoodApplySpeed(void) {
    float sp = CLDMoodSpeed(CLDMoodVibe());
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            NSString *n = NSStringFromClass(w.class);
            if ([n hasPrefix:@"CLD"] || [n containsString:@"Keyboard"] || [n containsString:@"TextEffects"]) continue;
            if (w.layer.speed != sp) w.layer.speed = sp;
        }
    }
}

static NSInteger gAppliedVibe = -1;
static void CLDMoodApply(BOOL announce) {
    NSInteger v = CLDMoodVibe();
    if (v == gAppliedVibe) {
        // Another module cleared the live accent (the adaptive interface switched off): the vibe stays.
        if (v > 0 && !CLDAdaptiveIsOn() && !CLDThemeLiveAccent()) {
            CLDThemeSetLiveAccent(CLDMoodColor(v));
            if (announce) [NSNotificationCenter.defaultCenter postNotificationName:CLDAdaptiveDidChangeNotification object:nil];
        }
        CLDMoodApplySpeed();
        return;
    }
    BOOL had = gAppliedVibe > 0;
    gAppliedVibe = v;
    if (v > 0 || had) {
        if (!CLDAdaptiveIsOn()) CLDThemeSetLiveAccent(CLDMoodColor(v));
        if (announce) {
            [NSNotificationCenter.defaultCenter postNotificationName:CLDAdaptiveDidChangeNotification object:nil];
            // A one-off repaint of everything on screen in the vibe (the accent tint listens to this).
            [NSNotificationCenter.defaultCenter postNotificationName:CLDSettingsDidChangeNotification object:nil];
        }
    }
    CLDMoodApplySpeed();
}

#pragma mark - auto scroll

static UIView *CLDRestingFeed(void) {
    for (UIView *v in gFeedViews.allObjects) {
        if (!v.window || v.hidden || !v.window.isKeyWindow) continue;
        CGRect r = [v convertRect:v.bounds toView:nil];
        if (fabs(r.origin.y - v.transform.ty) < 30 && r.size.height > 300) return v;
    }
    return nil;
}

// The feed list that pages vertically through videos.
static UIScrollView *CLDFeedList(UIView *rest) {
    for (UIView *v = rest.superview; v; v = v.superview) {
        if (![v isKindOfClass:UIScrollView.class]) continue;
        UIScrollView *s = (UIScrollView *)v;
        if (s.bounds.size.height > 300 && s.contentSize.height > s.bounds.size.height * 1.5) return s;
    }
    return nil;
}

// TikTok's progress bar of the resting video (a UISlider) — where the video is.
// 0.103 (owner: «убери баги»): in 47.7 the bar (AWEFeedPlayerBottomProgressBar) is NOT in the video's cell but beside
// the feed list, in the list's container (owner's UI dump: three of them, one shown) — the cell search never found it,
// so «видео целиком» always waited the 60 s fallback. The shown bar near the list is taken now.
static UISlider *CLDProgressOf(UIView *rest) {
    UIView *cell = rest.superview;
    for (int i = 0; i < 3 && cell.superview && ![cell.superview isKindOfClass:UIScrollView.class]; i++) cell = cell.superview;
    UIView *list = cell.superview;
    NSMutableArray *roots = [NSMutableArray arrayWithObject:cell ?: rest];
    if (list.superview) [roots addObject:list.superview];
    if (list.superview.superview) [roots addObject:list.superview.superview];
    for (UIView *root in roots) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:root];
        for (int n = 0; q.count && n < 600; n++) {
            UIView *x = q.firstObject; [q removeObjectAtIndex:0];
            if (x.hidden || (x != root && x == list)) continue;   // never down into the list's other cells
            if ([x isKindOfClass:UISlider.class] && [NSStringFromClass(x.class) containsString:@"Progress"] && x.bounds.size.width > 100) return (UISlider *)x;
            [q addObjectsFromArray:x.subviews];
        }
    }
    return nil;
}

// Is something over the feed (comments, a sheet, the long-press panel, another page)? Then nothing moves on its own.
static BOOL CLDFeedCovered(UIView *rest) {
    UIWindow *w = rest.window;
    if (!w) return YES;
    CGRect r = [rest convertRect:rest.bounds toView:nil];
    for (NSValue *pv in @[[NSValue valueWithCGPoint:CGPointMake(CGRectGetMidX(r), CGRectGetMinY(r) + r.size.height * 0.4)],
                          [NSValue valueWithCGPoint:CGPointMake(CGRectGetMidX(r) * 0.6, CGRectGetMinY(r) + r.size.height * 0.75)]]) {
        UIView *hit = [w hitTest:pv.CGPointValue withEvent:nil];
        UIView *cell = rest.superview.superview ?: rest.superview;
        if (hit && cell && ![hit isDescendantOfView:cell] && ![cell isDescendantOfView:hit] && ![hit isKindOfClass:UIScrollView.class]) return YES;
    }
    return NO;
}

// TikTok's pause icon shows over a paused video.
static BOOL CLDVideoPaused(UIView *rest) {
    UIView *root = rest.superview;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root ?: rest];
    for (int n = 0; q.count && n < 300; n++) {
        UIView *x = q.firstObject; [q removeObjectAtIndex:0];
        if ([NSStringFromClass(x.class) containsString:@"PauseIcon"]) return !x.hidden && x.alpha > 0.3;
        [q addObjectsFromArray:x.subviews];
    }
    return NO;
}

// A photo post's picture pager (horizontal, paging) inside the resting cell.
static UIScrollView *CLDPhotoPager(UIView *rest) {
    UIView *cell = rest.superview;
    for (int i = 0; i < 3 && cell.superview && ![cell.superview isKindOfClass:UIScrollView.class]; i++) cell = cell.superview;
    NSMutableArray *q = [NSMutableArray arrayWithObject:cell ?: rest];
    for (int n = 0; q.count && n < 600; n++) {
        UIView *x = q.firstObject; [q removeObjectAtIndex:0];
        if ([x isKindOfClass:UIScrollView.class]) {
            UIScrollView *s = (UIScrollView *)x;
            if (s.pagingEnabled && s.bounds.size.width > 200 && s.contentSize.width > s.bounds.size.width * 1.5 && s.contentSize.height <= s.bounds.size.height + 2) return s;
        }
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}

static void CLDSettle(UIScrollView *s) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        id<UIScrollViewDelegate> d = s.delegate;
        if ([d respondsToSelector:@selector(scrollViewDidEndDecelerating:)]) [d scrollViewDidEndDecelerating:s];
    });
}

static void CLDNextVideo(UIView *rest) {
    UIScrollView *list = CLDFeedList(rest);
    if (!list) return;
    CGFloat h = list.bounds.size.height;
    CGFloat y = round(list.contentOffset.y / h) * h + h;
    if (y > list.contentSize.height - h + 1) return;
    [list setContentOffset:CGPointMake(list.contentOffset.x, y) animated:YES];
    CLDSettle(list);
}

static __weak UIView *gWatching;
static CFTimeInterval gWatchSince, gPhotoAt, gLastTick;
static double gLastFrac;
double gAutoProgress = 0;   // 0…1 to the next video, for the button's ring
static void CLDRefreshAllSide(void);
static void CLDAutoTick(void) {
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval dt = gLastTick > 0 ? MIN(1.0, now - gLastTick) : 0;
    gLastTick = now;
    if (kAutoScrollRemoved || !gAutoOn || ![CLDSettings.shared boolForKey:@"feature.autoScroll"]) return;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIView *rest = CLDRestingFeed();
    if (rest != gWatching) { gWatching = rest; gWatchSince = now; gPhotoAt = now; gLastFrac = 0; gAutoProgress = 0; CLDRefreshAllSide(); return; }
    if (!rest) return;
    // 0.103 bug fixes: no counting (and no scroll) while a sheet / comments / the long-press panel is over the feed,
    // while a finger is on the feed, or while the video is paused — the time just waits.
    UIScrollView *lst = CLDFeedList(rest);
    if (CLDFeedCovered(rest) || lst.isTracking || lst.isDragging || lst.isDecelerating || CLDVideoPaused(rest)) {
        gWatchSince += dt; gPhotoAt += dt;
        return;
    }
    NSInteger mode = [CLDSettings.shared integerForKey:@"autoScroll.mode"];
    double secs = MAX(3, [[CLDSettings.shared objectForKey:@"autoScroll.seconds"] doubleValue] ?: 15);
    // Photos: one by one, then the next post.
    UIScrollView *pager = [CLDSettings.shared boolForKey:@"autoScroll.photos"] ? CLDPhotoPager(rest) : nil;
    if (pager) {
        double each = MAX(1.5, [[CLDSettings.shared objectForKey:@"autoScroll.photoSeconds"] doubleValue] ?: 3);
        if (now - gPhotoAt < each) return;
        gPhotoAt = now;
        CGFloat w = pager.bounds.size.width, x = round(pager.contentOffset.x / w) * w + w;
        if (x <= pager.contentSize.width - w + 1) { [pager setContentOffset:CGPointMake(x, pager.contentOffset.y) animated:YES]; CLDSettle(pager); return; }
        CLDNextVideo(rest);
        return;
    }
    if (mode == 1) {   // the whole video
        UISlider *bar = CLDProgressOf(rest);
        if (bar) {
            float span = bar.maximumValue - bar.minimumValue;
            double f = span > 0 ? (bar.value - bar.minimumValue) / span : 0;
            BOOL looped = gLastFrac > 0.75 && f < 0.15;
            gLastFrac = f;
            gAutoProgress = MIN(1, MAX(0, f));
            CLDRefreshAllSide();
            if (f >= 0.985 || looped) CLDNextVideo(rest);
            return;
        }
        secs = 60;   // no progress bar found (a live, an ad card): a minute at most
    }
    gAutoProgress = MIN(1, (now - gWatchSince) / secs);
    CLDRefreshAllSide();
    if (now - gWatchSince >= secs) CLDNextVideo(rest);
}

#pragma mark - mood: videos by hashtag, the look of the video

static UIViewController *CLDTopVC(UIView *v);
static void CLDRefreshSide(UIView *feed);

// Vibes: 0 обычный · 1 спокойный · 2 энергичный · 3 загадочный · 4 грустный (stored values; 4 is new in 0.98).
// The menu lists them as: обычный, грустный, спокойный, энергичный, загадочный.
static NSArray<NSNumber *> *CLDMoodOrder(void) { return @[@0, @4, @1, @2, @3]; }
NSString *CLDMoodName(NSInteger v) {
    switch (v) {
        case 1: return CLDL(@"Спокойный");
        case 2: return CLDL(@"Энергичный");
        case 3: return CLDL(@"Загадочный");
        case 4: return CLDL(@"Грустный");
        default: return CLDL(@"Обычный");
    }
}

// What a vibe's videos are tagged with. Stems (lowercase, «ё» → «е») match the START of any word of a hashtag or the
// caption, so one stem covers every form: «грус» → грусть, грустное, грустный, грустим, #грустноевидео; uk / en /
// translit spellings are listed beside. Words that would catch other things («боль» → «больше», «сум» → «сумка»)
// are not stems: they are in `exact` and must be a whole word.
// @[stems, exact words]
static NSArray<NSArray<NSString *> *> *CLDMoodWords(NSInteger v) {
    switch (v) {
        case 4: return @[
            @[@"грус", @"печал", @"тоск", @"слез", @"плач", @"плак", @"одиноч", @"одинок", @"разбитоесерд", @"разбитое",
              @"депрес", @"уныл", @"тлен", @"расставан", @"скучаю", @"больнодуше", @"сердцеразб", @"меланхол", @"безнадеж",
              @"сумн", @"смут", @"журб", @"сльоз", @"самотн", @"сумую", @"тужу",
              @"sad", @"sadness", @"crying", @"lonely", @"loneliness", @"heartbreak", @"heartbroken", @"brokenheart",
              @"depress", @"melanchol", @"tears", @"missyou", @"grust", @"toska", @"pechal", @"odinoch"],
            @[@"боль", @"больно", @"болит", @"сум", @"cry", @"alone", @"broken", @"pain", @"hurt"]];
        case 2: return @[
            @[@"энерг", @"драйв", @"мотивац", @"спорт", @"трениров", @"качалк", @"танц", @"хайп", @"тусов", @"вечеринк",
              @"движ", @"зарядк", @"бодр", @"адреналин", @"скорост", @"дрифт", @"фонк",
              @"енерг", @"тренуван", @"танц", @"мотивац",
              @"energy", @"energetic", @"hype", @"workout", @"fitness", @"dance", @"dancing", @"party", @"motivation",
              @"adrenaline", @"phonk", @"drift", @"rave", @"gymtok", @"gymmotivation", @"sport", @"running", @"edm",
              @"energiya", @"drayv"],
            @[@"gym", @"run", @"pump", @"бег", @"огонь", @"fire", @"lit"]];
        case 1: return @[
            @[@"спокой", @"уют", @"релакс", @"медитац", @"тишин", @"природ", @"дожд", @"закат", @"рассвет", @"умиротвор",
              @"нежн", @"атмосферн", @"эстетик",
              @"спокiй", @"спокій", @"затиш", @"природ", @"дощ",
              @"calm", @"chill", @"relax", @"cozy", @"cosy", @"asmr", @"lofi", @"aesthetic", @"nature", @"rain",
              @"sunset", @"sunrise", @"peaceful", @"slowliving", @"slowlife", @"meditation", @"ambient", @"healing",
              @"spokoy", @"uyut"],
            @[@"peace", @"уют", @"тихо"]];
        case 3: return @[
            @[@"мистик", @"мистич", @"загад", @"тайн", @"крип", @"хоррор", @"ужас", @"страш", @"паранорм", @"призрак",
              @"аномал", @"неразгад", @"жутк", @"ночн",
              @"містик", @"таємн", @"загадк", @"моторош", @"жахл",
              @"mystery", @"mysterious", @"creepy", @"horror", @"scary", @"paranormal", @"ghost", @"unsolved",
              @"conspiracy", @"eerie", @"liminal", @"backrooms", @"creepypasta", @"truecrime", @"mistika"],
            @[@"жах", @"dark", @"night"]];
        default: return @[@[], @[]];
    }
}
// Hashtags offered by «Найти видео» (TikTok's own hashtag page for each): Cyrillic first on a Cyrillic phone.
static NSArray<NSString *> *CLDMoodSearchTags(NSInteger v) {
    NSArray *ru, *en;
    switch (v) {
        case 4: ru = @[@"грусть", @"грустное", @"грустныевидео", @"тоска", @"одиночество", @"печаль", @"слезы", @"грустно", @"разбитоесердце", @"меланхолия"];
                en = @[@"sad", @"sadtok", @"sadedit", @"sadvibes", @"heartbreak", @"crying", @"lonely", @"sadsong"]; break;
        case 2: ru = @[@"энергия", @"мотивация", @"танцы", @"спорт", @"фонк", @"тренировка", @"драйв", @"вечеринка"];
                en = @[@"workout", @"dance", @"hype", @"phonk", @"energy", @"gymtok", @"party", @"motivation"]; break;
        case 1: ru = @[@"спокойствие", @"уют", @"природа", @"дождь", @"релакс", @"атмосфера", @"закат", @"тишина"];
                en = @[@"relax", @"asmr", @"lofi", @"aesthetic", @"cozy", @"calm", @"nature", @"rainsounds"]; break;
        case 3: ru = @[@"мистика", @"тайна", @"страшно", @"хоррор", @"паранормальное", @"крипи", @"жуть"];
                en = @[@"mystery", @"creepy", @"horror", @"paranormal", @"scary", @"unsolved", @"liminal"]; break;
        default: return @[];
    }
    NSString *lang = NSLocale.preferredLanguages.firstObject.lowercaseString ?: @"en";
    BOOL cyr = [lang hasPrefix:@"ru"] || [lang hasPrefix:@"uk"] || [lang hasPrefix:@"be"] || [lang hasPrefix:@"kk"];
    return cyr ? [ru arrayByAddingObjectsFromArray:en] : [en arrayByAddingObjectsFromArray:ru];
}

static NSString *CLDMoodNorm(NSString *s) {
    if (!s.length) return @"";
    NSString *t = [s.lowercaseString stringByReplacingOccurrencesOfString:@"ё" withString:@"е"];
    return [t stringByReplacingOccurrencesOfString:@"ї" withString:@"і"];
}

// Words of a video: its hashtags (challenge list, text extras, «#…» in the caption) and the caption's words.
static void CLDMoodCollect(id aweme, NSMutableArray<NSString *> *tags, NSMutableArray<NSString *> *words) {
    for (id c in [CLDSafeKV(aweme, @"challengeList") isKindOfClass:NSArray.class] ? CLDSafeKV(aweme, @"challengeList") : @[]) {
        id n = CLDSafeKV(c, @"challengeName");
        if ([n isKindOfClass:NSString.class] && [n length]) [tags addObject:CLDMoodNorm(n)];
    }
    for (id x in [CLDSafeKV(aweme, @"textExtras") isKindOfClass:NSArray.class] ? CLDSafeKV(aweme, @"textExtras") : @[]) {
        id n = CLDSafeKV(x, @"hashtagName");
        if ([n isKindOfClass:NSString.class] && [n length]) [tags addObject:CLDMoodNorm(n)];
    }
    id desc = CLDSafeKV(aweme, @"descriptionString");
    if (![desc isKindOfClass:NSString.class]) return;
    NSString *d = CLDMoodNorm(desc);
    NSScanner *sc = [NSScanner scannerWithString:d];
    NSCharacterSet *stop = NSCharacterSet.alphanumericCharacterSet.invertedSet;
    while (!sc.isAtEnd) {
        [sc scanUpToString:@"#" intoString:NULL];
        if (![sc scanString:@"#" intoString:NULL]) break;
        NSString *tag = nil;
        if ([sc scanUpToCharactersFromSet:stop intoString:&tag] && tag.length) [tags addObject:tag];
    }
    for (NSString *w in [d componentsSeparatedByCharactersInSet:stop]) if (w.length >= 3) [words addObject:w];
}

static BOOL CLDMoodHit(NSString *w, NSArray<NSArray<NSString *> *> *dict) {
    for (NSString *e in dict[1]) if ([w isEqualToString:e]) return YES;
    for (NSString *st in dict[0]) if ([w hasPrefix:st]) return YES;
    return NO;
}
// A hashtag is a run of words without spaces («грустноевидео», «sadedit»): a stem may sit anywhere in it.
static BOOL CLDMoodTagHit(NSString *tag, NSArray<NSArray<NSString *> *> *dict) {
    if (CLDMoodHit(tag, dict)) return YES;
    for (NSString *st in dict[0]) if (st.length >= 4 && [tag containsString:st]) return YES;
    return NO;
}

static BOOL CLDMoodMatches(id aweme, NSInteger v) {
    NSArray<NSArray<NSString *> *> *dict = CLDMoodWords(v);
    if (!dict[0].count) return YES;
    NSMutableArray *tags = [NSMutableArray array], *words = [NSMutableArray array];
    CLDMoodCollect(aweme, tags, words);
    for (NSString *t in tags) if (CLDMoodTagHit(t, dict)) return YES;
    for (NSString *w in words) if (CLDMoodHit(w, dict)) return YES;
    return NO;
}

// The post the resting feed view shows.
// 0.103 (owner: «мод не подбирает видео под настроение»): the old lookup asked the view and its responders for a
// model — in 47.7 none of them answers, so every video read as «a live / an ad» and was never judged. The feed's own
// caption label (AWEPlayInteractionDescriptionLabel.model) and author avatar (AWEPlayInteractionUserAvatarView.model)
// carry the AWEAwemeModel (class-dump 47.7): asked first.
static id CLDAwemeOf(UIView *rest) {
    static Class awemeCls;
    if (!awemeCls) awemeCls = NSClassFromString(@"AWEAwemeModel");
    if (!awemeCls) return nil;
    {
        static Class descCls, avCls;
        if (!descCls) descCls = NSClassFromString(@"AWEPlayInteractionDescriptionLabel");
        if (!avCls) avCls = NSClassFromString(@"AWEPlayInteractionUserAvatarView");
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:rest];
        for (int k = 0; q.count && k < 500; k++) {
            UIView *x = q.firstObject; [q removeObjectAtIndex:0];
            if ((descCls && [x isKindOfClass:descCls]) || (avCls && [x isKindOfClass:avCls])) {
                id a = CLDSafeKV(x, @"model");
                if ([a isKindOfClass:awemeCls]) return a;
            }
            [q addObjectsFromArray:x.subviews];
        }
    }
    int n = 0;
    for (UIResponder *r = rest; r && n < 14; r = r.nextResponder, n++) {
        NSMutableArray *objs = [NSMutableArray arrayWithObject:r];
        id dl = CLDSafeKV(r, @"delegate"); if (dl) [objs addObject:dl];
        id vm = CLDSafeKV(r, @"viewModel"); if (vm) [objs addObject:vm];
        for (id o in objs)
            for (NSString *k in @[@"model", @"aweme", @"awemeModel", @"currentAweme", @"currentModel", @"feedModel"]) {
                id a = CLDSafeKV(o, k);
                if ([a isKindOfClass:awemeCls]) return a;
                id inner = a ? CLDSafeKV(a, @"aweme") ?: CLDSafeKV(a, @"model") : nil;
                if ([inner isKindOfClass:awemeCls]) return inner;
            }
    }
    return nil;
}

// Only the home feed is filtered — never a profile's videos, a hashtag / search / music page, a detail view.
static BOOL CLDInHomeFeed(UIView *rest) {
    int n = 0;
    for (UIResponder *r = rest; r && n < 40; r = r.nextResponder, n++) {
        if (![r isKindOfClass:UIViewController.class]) continue;   // 0.103: screens only (views named «…Collection…» are not pages)
        NSString *c = NSStringFromClass(r.class);
        for (NSString *bad in @[@"Profile", @"Detail", @"Challenge", @"Search", @"Music", @"Collection", @"Favorite", @"Hashtag", @"Playlist", @"Mix"])
            if ([c containsString:bad]) return NO;
    }
    return YES;
}

static __weak UIView *gMoodLooked;      // the resting view last judged
static CFTimeInterval gMoodRestSince;
static NSInteger gMoodSkips, gMoodSkipVibe = -1;
static BOOL gMoodHinted;
void CLDMoodSearch(UIViewController *from);

static void CLDMoodFeedTick(void) {
    NSInteger v = CLDMoodVibe();
    if (v != gMoodSkipVibe) { gMoodSkipVibe = v; gMoodSkips = 0; gMoodHinted = NO; gMoodLooked = nil; }
    if (v <= 0 || ![CLDSettings.shared boolForKey:@"mood.feed"]) return;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIView *rest = CLDRestingFeed();
    CFTimeInterval now = CACurrentMediaTime();
    if (!rest) { gMoodLooked = nil; return; }
    if (rest != gMoodLooked) { gMoodLooked = rest; gMoodRestSince = now; return; }
    if (gMoodRestSince < 0) return;                 // already judged
    if (now - gMoodRestSince < 0.35) return;        // the cell's model is bound a moment after it settles
    gMoodRestSince = -1;
    UIScrollView *list = CLDFeedList(rest);
    if (!list || list.isTracking || list.isDragging || list.isDecelerating || !CLDInHomeFeed(rest)) return;
    id aweme = CLDAwemeOf(rest);
    if (!aweme) return;                              // a live, an ad card: left alone
    if (CLDMoodMatches(aweme, v)) {
        if (gMoodSkips) CLDLog(@"mood: a %@ video after %ld skipped", CLDMoodName(v), (long)gMoodSkips);
        gMoodSkips = 0;
        return;
    }
    if (gMoodSkips >= 15) {                          // the feed has little of this vibe: stop, offer TikTok's search
        if (!gMoodHinted) {
            gMoodHinted = YES;
            CLDLog(@"mood: 15 videos in a row without %@ tags — skipping paused", CLDMoodName(v));
            UIViewController *top = CLDTopVC(rest);
            if (top) [CLDSheet showActionsFrom:top title:CLDL(@"Мало видео под настроение")
                                      subtitle:CLDL(@"В ленте почти нет роликов с такими хэштегами. Открыть видео по хэштегам настроения?")
                                       actions:@[CLDL(@"Найти видео"), CLDL(@"Не сейчас")] symbols:@[@"magnifyingglass", @"xmark"]
                                   destructive:-1 onPick:^(NSInteger i) { if (i == 0) CLDMoodSearch(CLDTopVC(rest)); }];
        }
        return;
    }
    gMoodSkips++;
    CLDNextVideo(rest);
}

// The look: one view right above the video, under every control of the feed (the interaction view's first child).
@interface CLDMoodVeil : UIView
@end
@implementation CLDMoodVeil
@end
static const void *kVeilKey = &kVeilKey;
static void CLDMoodStyleVideo(UIView *feed) {
    NSInteger v = CLDMoodVibe();
    CLDMoodVeil *veil = objc_getAssociatedObject(feed, kVeilKey);
    BOOL want = v == 4 || v == 2 || v == 3;
    if (!want) { [veil removeFromSuperview]; return; }
    if (!veil) {
        veil = [[CLDMoodVeil alloc] initWithFrame:feed.bounds];
        veil.userInteractionEnabled = NO;
        veil.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(feed, kVeilKey, veil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (veil.superview != feed || feed.subviews.firstObject != veil) [feed insertSubview:veil atIndex:0];
    if (!CGRectEqualToRect(veil.frame, feed.bounds)) veil.frame = feed.bounds;
    NSString *filter; UIColor *c; CGFloat a;
    if (v == 4) { filter = @"saturationBlendMode"; c = [UIColor colorWithWhite:0.5 alpha:1]; a = 0.9; }    // near black-and-white
    else if (v == 2) { filter = @"softLightBlendMode"; c = UIColor.whiteColor; a = 0.5; }                 // brighter, livelier
    else { filter = @"multiplyBlendMode"; c = [UIColor colorWithRed:0.62 green:0.55 blue:0.78 alpha:1]; a = 0.45; }   // a touch darker
    if (![veil.layer.compositingFilter isEqual:filter]) veil.layer.compositingFilter = filter;
    if (![veil.backgroundColor isEqual:c]) veil.backgroundColor = c;
    if (veil.alpha != a) veil.alpha = a;
}

// The vibe picker (feed button and the mod's menu), with «Найти видео» at the end.
void CLDMoodPick(UIViewController *from) {
    if (!from) return;
    NSArray<NSNumber *> *order = CLDMoodOrder();
    NSMutableArray *names = [NSMutableArray array], *sw = [NSMutableArray array];
    for (NSNumber *n in order) {
        [names addObject:CLDMoodName(n.integerValue)];
        [sw addObject:n.integerValue ? CLDMoodColor(n.integerValue) : CLDTheme.shared.accentBright];
    }
    [names addObject:CLDL(@"Найти видео по хэштегам…")];
    [sw addObject:[UIColor colorWithWhite:0.6 alpha:1]];
    NSInteger cur = [order indexOfObject:@([CLDSettings.shared integerForKey:@"mood.vibe"])];
    __weak UIViewController *wf = from;
    [CLDSheet showOptionsFrom:from title:CLDL(@"Настроение") options:names swatches:sw
                     selected:cur == NSNotFound ? 0 : cur onPick:^(NSInteger i) {
        if (i >= (NSInteger)order.count) { CLDMoodSearch(wf); return; }
        [CLDSettings.shared setInteger:order[i].integerValue forKey:@"mood.vibe"];
        if (order[i].integerValue && ![CLDSettings.shared boolForKey:@"feature.mood"]) [CLDSettings.shared setBool:YES forKey:@"feature.mood"];
        CLDMoodApply(YES);
        for (UIView *v in gFeedViews.allObjects) CLDRefreshSide(v);
    }];
}

// «Найти видео»: TikTok's own page of a vibe hashtag (its videos come from TikTok's search, not from the mod).
void CLDMoodSearch(UIViewController *from) {
    if (!from) return;
    NSInteger v = [CLDSettings.shared integerForKey:@"mood.vibe"];
    if (v <= 0) v = 4;
    NSArray<NSString *> *tags = CLDMoodSearchTags(v);
    NSMutableArray *labels = [NSMutableArray array], *syms = [NSMutableArray array];
    for (NSString *t in tags) { [labels addObject:[@"#" stringByAppendingString:t]]; [syms addObject:@"number"]; }
    // 0.103 (owner: «искать видео по многим хэштегам и показывать найденные ролики»): first, TikTok's own search over
    // several of the vibe's hashtags at once (each tap takes the next group, so the whole list is covered).
    [labels insertObject:CLDL(@"Подборка по всем хэштегам") atIndex:0];
    [syms insertObject:@"sparkle.magnifyingglass" atIndex:0];
    [CLDSheet showActionsFrom:from title:[NSString stringWithFormat:CLDL(@"Видео: %@"), CLDMoodName(v).lowercaseString]
                     subtitle:CLDL(@"«Подборка» ищет в TikTok ролики сразу по нескольким хэштегам настроения; хэштег ниже — его страница со всеми роликами.")
                      actions:labels symbols:syms destructive:-1 onPick:^(NSInteger i) {
        if (i == 0) {
            static NSInteger round;
            NSUInteger k = tags.count, start = (NSUInteger)(round++ * 3) % MAX((NSUInteger)1, k);
            NSMutableArray *q = [NSMutableArray array];
            for (NSUInteger j = 0; j < MIN((NSUInteger)4, k); j++) [q addObject:[@"#" stringByAppendingString:tags[(start + j) % k]]];
            NSString *query = [q componentsJoinedByString:@" "];
            NSURLComponents *c = [NSURLComponents componentsWithString:@"https://www.tiktok.com/search"];
            c.queryItems = @[[NSURLQueryItem queryItemWithName:@"q" value:query]];
            CLDLog(@"mood: search %@", query);
            if (c.URL) CLDOpenTikTokURL(c.URL);
            return;
        }
        i--;
        if (i < 0 || i >= (NSInteger)tags.count) return;
        NSString *enc = [tags[i] stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
        NSURL *u = [NSURL URLWithString:[@"https://www.tiktok.com/tag/" stringByAppendingString:enc ?: @""]];
        CLDLog(@"mood: open #%@", tags[i]);
        if (u) CLDOpenTikTokURL(u);
    }];
}

#pragma mark - the button

// 0.103 (owner: «настроение выбирается через меню мода, а не кнопку в ленте»; «переработай иконку включения в более
// минималистичную и красивую»): one button stays — auto-scroll. A small frosted circle with a thin ring that fills
// up to the next video while it runs; off — just the glyph. The vibe is picked in the mod's menu (CLDMoodPick).
@interface CLDSideButton : UIButton
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, strong) UIVisualEffectView *frost;
@property (nonatomic, strong) CAShapeLayer *track, *ring;
@property (nonatomic, strong) UIImageView *glyph;
@end
@implementation CLDSideButton
@end

static UIImage *CLDSideIcon(NSString *sym) {
    UIImageSymbolConfiguration *c = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
    return [UIImage systemImageNamed:sym withConfiguration:c] ?: [UIImage systemImageNamed:@"circle" withConfiguration:c];
}

static UIViewController *CLDTopVC(UIView *v) {
    UIViewController *top = v.window.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}

static void CLDRefreshSide(UIView *feed);
static void CLDRefreshAllSide(void) { for (UIView *v in gFeedViews.allObjects) if (v.window) CLDRefreshSide(v); }

void CLDAutoScrollSet(BOOL on) {
    if (on && ![CLDSettings.shared boolForKey:@"feature.autoScroll"]) [CLDSettings.shared setBool:YES forKey:@"feature.autoScroll"];
    gAutoOn = on;
    gWatching = nil;
    gAutoProgress = 0;
    CLDLog(@"autoscroll: %@", on ? @"on" : @"off");
    CLDRefreshAllSide();
}
BOOL CLDAutoScrollIsOn(void) { return gAutoOn; }

@interface CLDSideTarget : NSObject
@end
@implementation CLDSideTarget
+ (void)tap:(CLDSideButton *)b {
    [[UIImpactFeedbackGenerator.alloc initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [UIView animateWithDuration:0.1 animations:^{ b.transform = CGAffineTransformMakeScale(0.88, 0.88); } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ b.transform = CGAffineTransformIdentity; } completion:nil];
    }];
    CLDAutoScrollSet(!gAutoOn);
}
@end

static CLDSideButton *CLDMakeSide(void) {
    CLDSideButton *b = [CLDSideButton buttonWithType:UIButtonTypeCustom];
    b.kind = @"auto";
    b.accessibilityLabel = CLDL(@"Автопролистывание");
    b.frost = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
    b.frost.userInteractionEnabled = NO;
    b.frost.clipsToBounds = YES;
    [b addSubview:b.frost];
    b.track = [CAShapeLayer layer];
    b.ring = [CAShapeLayer layer];
    for (CAShapeLayer *l in @[b.track, b.ring]) {
        l.fillColor = UIColor.clearColor.CGColor;
        l.lineWidth = 2;
        l.lineCap = kCALineCapRound;
        [b.layer addSublayer:l];
    }
    b.track.strokeColor = [UIColor colorWithWhite:1 alpha:0.16].CGColor;
    b.glyph = [UIImageView new];
    b.glyph.contentMode = UIViewContentModeCenter;
    b.glyph.userInteractionEnabled = NO;
    [b addSubview:b.glyph];
    [b addTarget:CLDSideTarget.class action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

static void CLDRefreshSide(UIView *feed) {
    BOOL autoS = !kAutoScrollRemoved && [CLDSettings.shared boolForKey:@"feature.autoScroll"];
    NSMutableArray<CLDSideButton *> *btns = objc_getAssociatedObject(feed, kSideKey);
    if (!autoS) {
        for (UIView *b in btns) [b removeFromSuperview];
        objc_setAssociatedObject(feed, kSideKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!btns) {
        btns = [NSMutableArray arrayWithObject:CLDMakeSide()];
        objc_setAssociatedObject(feed, kSideKey, btns, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CLDSideButton *b = btns.firstObject;
    const CGFloat S = 34;
    CGFloat top = feed.window.safeAreaInsets.top + 112, x = feed.bounds.size.width - 15 - S;
    if (b.superview != feed) [feed addSubview:b];
    [feed bringSubviewToFront:b];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect f = CGRectMake(x, top, S, S);
    if (!CGRectEqualToRect(b.frame, f) && CGAffineTransformIsIdentity(b.transform)) b.frame = f;
    b.frost.frame = b.bounds;
    b.frost.layer.cornerRadius = S / 2;
    UIBezierPath *p = [UIBezierPath bezierPathWithArcCenter:CGPointMake(S / 2, S / 2) radius:S / 2 - 1.5
                                                 startAngle:-M_PI_2 endAngle:M_PI * 1.5 clockwise:YES];
    b.track.path = p.CGPath; b.ring.path = p.CGPath;
    b.track.frame = b.bounds; b.ring.frame = b.bounds;
    b.track.hidden = !gAutoOn;
    b.ring.hidden = !gAutoOn;
    b.ring.strokeColor = CLDTheme.shared.accentBright.CGColor;
    [CATransaction commit];
    // The ring fills smoothly between the ticks (a linear 0.25 s step per tick); a new video starts it from zero.
    CGFloat want = gAutoOn ? MAX(0.02, gAutoProgress) : 0;
    [CATransaction begin];
    [CATransaction setAnimationDuration:want < b.ring.strokeEnd ? 0 : 0.26];
    [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear]];
    b.ring.strokeEnd = want;
    [CATransaction commit];
    b.glyph.frame = b.bounds;
    b.glyph.image = CLDSideIcon(gAutoOn ? @"pause.fill" : @"chevron.down");
    b.glyph.tintColor = UIColor.whiteColor;
    b.alpha = gAutoOn ? 1 : 0.85;
}

%hook TTKFeedInteractionMainView
- (void)layoutSubviews {
    %orig;
    UIView *v = (UIView *)self;
    if (!gFeedViews) gFeedViews = [NSHashTable weakObjectsHashTable];
    [gFeedViews addObject:v];
    @try { CLDRefreshSide(v); CLDMoodStyleVideo(v); } @catch (__unused NSException *e) {}
}
%end

// 0.103 (owner: «когда в ленте зажимаешь экран и включаешь «автоматическая прокрутка», пусть врубается не встроенная
// функция TikTok, а функция нашего мода»): TikTok's long-press panel switches its auto-scroll through
// TTKVideoAutoScrollConfig (class-dump 47.7). «On» starts MeowTok's auto-scroll instead (TikTok's own stays off);
// «off» stops ours. Calls in the first seconds after launch are TikTok restoring its saved state — they only keep
// TikTok's own off.
static CFTimeInterval gLaunchAt;
@interface TTKVideoAutoScrollConfig : NSObject
@end
%group AutoScrollTakeover
%hook TTKVideoAutoScrollConfig
- (void)setAutoScrollModeStatus:(BOOL)status switchType:(long long)type awemeModel:(id)model enterFrom:(id)from enterMethod:(id)method {
    if (status) {
        if (CACurrentMediaTime() - gLaunchAt > 4) { CLDLog(@"autoscroll: TikTok's switch (%@) → MeowTok's", method); CLDAutoScrollSet(YES); }
        return;   // TikTok's own stays off
    }
    if (gAutoOn) CLDAutoScrollSet(NO);
    %orig;
}
- (void)handleStatusChangeTo:(BOOL)to model:(id)model enterFrom:(id)from enterMethod:(id)method {
    if (to) {
        if (CACurrentMediaTime() - gLaunchAt > 4) CLDAutoScrollSet(YES);
        return;
    }
    if (gAutoOn) CLDAutoScrollSet(NO);
    %orig;
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    // Both AutoScroll (kAutoScrollRemoved) and Mood (CLDMoodOn() == NO) are currently off:
    // skip installing idle 4 Hz main-thread timers and feed hooks until re-enabled.
    if (kAutoScrollRemoved && !CLDMoodOn()) return;
    gLaunchAt = CACurrentMediaTime();
    %init;
    if (!kAutoScrollRemoved) %init(AutoScrollTakeover);
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDMoodApply(YES);
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            CLDMoodApply(YES);
            for (UIView *v in gFeedViews.allObjects) { CLDRefreshSide(v); CLDMoodStyleVideo(v); }
        }];
        // New windows (sheets, the keyboard's neighbours) take the tempo too.
        [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { if (gAppliedVibe > 0) CLDMoodApplySpeed(); }];
        NSTimer *tick = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(__unused NSTimer *t) { CLDAutoTick(); CLDMoodFeedTick(); }];
        tick.tolerance = 0.06;   // 2.1.47: iOS may batch this wake-up with others
    });
}
