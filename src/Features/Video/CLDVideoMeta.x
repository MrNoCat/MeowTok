// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Время и регион видео» (feature.videoMeta): next to the author's name on any video (feed,
// video page opened from a profile / link) — how old the post is, short units, and the
// country it was posted from: «21 ч (финляндия)» (owner's mock, 0.34).
//
// Data: AWEAwemeModel.createTime (unix s) and .region (ISO country code), class-dump 47.5.0.
// Place: AWEPlayInteractionAuthorElement.timeStampLabel — TikTok's own «· 1 д. назад» label,
// already laid out after the name in the author stack (owner's dump: UIStackView → name
// button, TUXLabel). With the feature on that label shows our text instead (nothing new to
// overlap); where TikTok has no such label (the main feed) one of ours is added to the same
// stack, right after the name button, so the stack lays it out and the name truncates first.
// Off: TikTok's label gets its own text / visibility back, ours is removed.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDLoc.h"

static const void *kWantKey = &kWantKey;     // on a label: the text it must show
static const void *kOrigKey = &kOrigKey;     // on TikTok's label: @{text, hidden, lb} before us
static const void *kOursKey = &kOursKey;     // on the element: the label we added
static const void *kAskedKey = &kAskedKey;
static NSHashTable<UILabel *> *gLabels;      // every label we drive (weak, main thread only)
static NSHashTable<UIView *> *gFadeButtons;  // author buttons with gradient mask (weak, main thread only)
static _Atomic int gLabelActive = 0;         // lock-free fast-path flag for global UILabel hooks

static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

static BOOL CLDMetaOn(void) { return [CLDSettings.shared boolForKey:@"feature.videoMeta"]; }

// Russian always, like the rest of the mod (owner 0.34: an English phone showed «2d (germany)»).
__attribute__((unused)) static BOOL CLDRussian(void) { return YES; }

// Slavic plural (ru / uk / be share the rule): 1 час, 2 часа, 5 часов.
static NSString *CLDPlural(long n, NSString *one, NSString *few, NSString *many) {
    long m10 = n % 10, m100 = n % 100;
    NSString *w = (m10 == 1 && m100 != 11) ? one : (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) ? few : many;
    return [NSString stringWithFormat:@"%ld %@", n, w];
}

// Unit words per language: {one, few, many} for minute, hour, day, week, month, year; and «now».
static NSString *CLDUnit(long n, int unit) {
    static NSDictionary<NSString *, NSArray *> *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        t = @{
            @"ru": @[@[@"минута", @"минуты", @"минут"], @[@"час", @"часа", @"часов"], @[@"день", @"дня", @"дней"],
                     @[@"неделя", @"недели", @"недель"], @[@"месяц", @"месяца", @"месяцев"], @[@"год", @"года", @"лет"], @"только что"],
            @"uk": @[@[@"хвилина", @"хвилини", @"хвилин"], @[@"година", @"години", @"годин"], @[@"день", @"дні", @"днів"],
                     @[@"тиждень", @"тижні", @"тижнів"], @[@"місяць", @"місяці", @"місяців"], @[@"рік", @"роки", @"років"], @"щойно"],
            @"be": @[@[@"хвіліна", @"хвіліны", @"хвілін"], @[@"гадзіна", @"гадзіны", @"гадзін"], @[@"дзень", @"дні", @"дзён"],
                     @[@"тыдзень", @"тыдні", @"тыдняў"], @[@"месяц", @"месяцы", @"месяцаў"], @[@"год", @"гады", @"гадоў"], @"толькі што"],
            @"en": @[@[@"minute", @"minutes"], @[@"hour", @"hours"], @[@"day", @"days"],
                     @[@"week", @"weeks"], @[@"month", @"months"], @[@"year", @"years"], @"just now"],
        };
    });
    NSArray *l = t[CLDLang()] ?: t[@"en"];
    if (unit < 0) return l[6];
    NSArray *w = l[(NSUInteger)unit];
    if (w.count == 2) return [NSString stringWithFormat:@"%ld %@", n, n == 1 ? w[0] : w[1]];
    return CLDPlural(n, w[0], w[1], w[2]);
}

// Full units since 0.42 (owner: with a flag instead of the country name there is room).
static NSString *CLDAge(double created) {
    double d = MAX(0, NSDate.date.timeIntervalSince1970 - created);
    if (d < 60) return CLDUnit(0, -1);
    if (d < 3600) return CLDUnit((long)(d / 60), 0);
    if (d < 86400) return CLDUnit((long)(d / 3600), 1);
    if (d < 7 * 86400) return CLDUnit((long)(d / 86400), 2);
    if (d < 30 * 86400) return CLDUnit((long)(d / (7 * 86400)), 3);
    if (d < 365 * 86400) return CLDUnit(MAX(1, (long)(d / (30 * 86400))), 4);
    return CLDUnit((long)(d / (365 * 86400)), 5);
}

// The country as its flag (owner 0.42): two regional-indicator letters, 🇫🇮 for "FI".
static NSString *CLDFlag(NSString *code) {
    if (![code isKindOfClass:NSString.class] || code.length != 2) return nil;
    NSString *up = code.uppercaseString;
    unichar a = [up characterAtIndex:0], b = [up characterAtIndex:1];
    if (a < 'A' || a > 'Z' || b < 'A' || b > 'Z') return nil;
    uint32_t cps[2] = { 0x1F1E6 + (a - 'A'), 0x1F1E6 + (b - 'A') };
    return [[NSString alloc] initWithBytes:cps length:sizeof cps encoding:NSUTF32LittleEndianStringEncoding];
}

// The post's real country: with «Регион» on, the region module answers AWEAwemeModel.region
// with the chosen country (owner 0.42: every video showed it). Its original getter is asked.
extern NSString *CLDRegionRealAwemeRegion(id aweme);
NSString *CLDRegionJokeLabel(NSString *key, NSString *realISO);   // CLDRegionHook.x (2.1.4)
NSDictionary *CLDSocialMe(NSString *uid);

static NSString *CLDMetaText(id aweme) {
    id created = CLDKV(aweme, @"createTime");
    if (![created respondsToSelector:@selector(doubleValue)] || [created doubleValue] < 1e9) return nil;
    // 2.1.1 (owner: «добавь выбор в дате и регионе видео: не сколько назад, а дата дд.мм.гг»).
    NSString *age;
    NSDate *when = [NSDate dateWithTimeIntervalSince1970:[created doubleValue]];
    if ([CLDSettings.shared integerForKey:@"videoMeta.format"] == 1) {
        // 2.1.8 (owner: «если видео вышло сегодня, то вместо даты должно быть время»): today's posts show «14:05».
        static NSDateFormatter *df, *tf;
        if (!df) { df = [NSDateFormatter new]; df.dateFormat = @"dd.MM.yy"; df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; }
        if (!tf) { tf = [NSDateFormatter new]; tf.dateFormat = @"HH:mm"; tf.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; }
        age = [NSCalendar.currentCalendar isDateInToday:when] ? [tf stringFromDate:when] : [df stringFromDate:when];
    } else age = CLDAge([created doubleValue]);
    NSString *real = CLDRegionRealAwemeRegion(aweme);
    NSString *flag = CLDFlag(real);
    // 2.1.4: the author posts from a joke «country» (their MeowTok published it in me.json «jc»).
    @try {
        id author = CLDKV(aweme, @"author");
        id uidObj = CLDKV(author, @"uid") ?: CLDKV(author, @"userID");
        NSString *uid = [uidObj isKindOfClass:NSString.class] ? uidObj : [uidObj respondsToSelector:@selector(stringValue)] ? [uidObj stringValue] : nil;
        NSString *jc = uid ? CLDSocialMe(uid)[@"jc"] : nil;
        NSString *joke = [jc isKindOfClass:NSString.class] ? CLDRegionJokeLabel(jc, real) : nil;
        if (joke) flag = joke;
    } @catch (__unused NSException *e) {}
    return flag ? [NSString stringWithFormat:@"%@ %@", age, flag] : age;
}

static void CLDEnforce(UILabel *l) {
    NSString *want = objc_getAssociatedObject(l, kWantKey);
    if (!want) return;
    if (![l.text isEqualToString:want]) l.text = want;
    if (l.hidden) l.hidden = NO;
    if (l.alpha < 0.99) l.alpha = 1;
}

static void CLDRelease(UILabel *l) {
    if (!objc_getAssociatedObject(l, kWantKey)) return;
    NSString *asked = objc_getAssociatedObject(l, kAskedKey);
    objc_setAssociatedObject(l, kWantKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(l, kAskedKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    NSDictionary *orig = objc_getAssociatedObject(l, kOrigKey);
    if (orig) {
        id t = orig[@"text"];
        l.text = asked ?: ([t isKindOfClass:NSString.class] ? t : nil);
        l.hidden = [orig[@"hidden"] boolValue];
        if (orig[@"lb"]) l.lineBreakMode = (NSLineBreakMode)[orig[@"lb"] integerValue];
        objc_setAssociatedObject(l, kOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        [l removeFromSuperview];   // one of ours
    }
}

static UILabel *CLDOurLabel(id element, UIView *button) {
    UILabel *l = objc_getAssociatedObject(element, kOursKey);
    if (l.superview) return l;   // one released by a switch-off is gone from the stack: make a new one
    l = [UILabel new];
    l.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    l.textColor = [UIColor colorWithWhite:1 alpha:0.62];
    l.shadowColor = [UIColor colorWithWhite:0 alpha:0.35];
    l.shadowOffset = CGSizeMake(0, 1);
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    l.userInteractionEnabled = NO;
    UIView *holder = button.superview;
    if ([holder isKindOfClass:UIStackView.class]) {
        UIStackView *st = (UIStackView *)holder;
        NSUInteger i = [st.arrangedSubviews indexOfObject:button];
        [st insertArrangedSubview:l atIndex:i == NSNotFound ? st.arrangedSubviews.count : i + 1];
    } else {
        return nil;   // not a stack: no safe place without overlapping, show nothing
    }
    objc_setAssociatedObject(element, kOursKey, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return l;
}

// 2.1.7 (owner: «сделай, чтобы ник обрезался плавно, а не просто обрублено, когда стоит дата и регион»): a name that
// does not fit beside the date fades out over its last 24 pt instead of being cut with «…». The fade is a gradient mask
// on the name's own label, laid out again whenever the name or its room changes; a name that fits has none.
static const void *kFadeKey = &kFadeKey;   // on the name label: our mask layer
static void CLDNameFade(UIView *button) {
    UILabel *l = [button isKindOfClass:UIButton.class] ? ((UIButton *)button).titleLabel : nil;
    if (!l) return;
    CAGradientLayer *m = objc_getAssociatedObject(l, kFadeKey);
    CGFloat have = l.bounds.size.width;
    CGFloat need = [l sizeThatFits:CGSizeMake(CGFLOAT_MAX, l.bounds.size.height)].width;
    if (!CLDMetaOn() || have < 30 || need <= have + 0.5) {
        if (m) { if (l.layer.mask == m) l.layer.mask = nil; objc_setAssociatedObject(l, kFadeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if (l.lineBreakMode != NSLineBreakByTruncatingTail) l.lineBreakMode = NSLineBreakByTruncatingTail;
        return;
    }
    if (!m) {
        m = [CAGradientLayer layer];
        m.startPoint = CGPointMake(0, 0.5);
        m.endPoint = CGPointMake(1, 0.5);
        m.colors = @[(id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
        objc_setAssociatedObject(l, kFadeKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!gFadeButtons) gFadeButtons = [NSHashTable weakObjectsHashTable];
    [gFadeButtons addObject:button];
    if (l.lineBreakMode != NSLineBreakByClipping) l.lineBreakMode = NSLineBreakByClipping;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    m.frame = l.bounds;
    m.locations = @[@0, @(MAX(0, (have - 24) / have)), @1];
    if (l.layer.mask != m) l.layer.mask = m;
    [CATransaction commit];
}

static void CLDApplyMeta(id element) {
    UIView *button = CLDKV(element, @"authorButton");
    id timeLabel = CLDKV(element, @"timeStampLabel");
    UILabel *tikTok = [timeLabel isKindOfClass:UILabel.class] ? timeLabel : nil;
    if (tikTok && !tikTok.superview) tikTok = nil;   // built but never placed (main feed): use our own
    UILabel *ours = objc_getAssociatedObject(element, kOursKey);
    id aweme = CLDMetaOn() ? CLDKV(CLDKV(element, @"viewModel"), @"model") : nil;
    static Class awemeCls;
    if (!awemeCls) awemeCls = NSClassFromString(@"AWEAwemeModel");
    if (awemeCls && ![aweme isKindOfClass:awemeCls]) aweme = nil;   // only a real post (0.55 crash)
    NSString *text = aweme ? CLDMetaText(aweme) : nil;
    if (!text || ![button isKindOfClass:UIView.class]) {
        if ([button isKindOfClass:UIView.class]) CLDNameFade(button);   // no date: the plain «…» of TikTok
        if (tikTok) CLDRelease(tikTok);
        if (ours) { CLDRelease(ours); objc_setAssociatedObject(element, kOursKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    UILabel *target = tikTok;
    if (target) {
        if (ours) { CLDRelease(ours); objc_setAssociatedObject(element, kOursKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if (!objc_getAssociatedObject(target, kOrigKey))
            objc_setAssociatedObject(target, kOrigKey, @{@"text": target.text ?: NSNull.null, @"hidden": @(target.hidden), @"lb": @(target.lineBreakMode)}, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        target = CLDOurLabel(element, button);
        if (!target) return;
    }
    // 2.1.1 (owner: «длинный ник: обрезается дата и регион видео. Сделай, чтобы обрезался именно ник»): the
    // date + flag are short and always whole now; a long name gives way and ends in «…».
    [target setContentCompressionResistancePriority:UILayoutPriorityRequired - 1 forAxis:UILayoutConstraintAxisHorizontal];
    [target setContentHuggingPriority:UILayoutPriorityRequired - 1 forAxis:UILayoutConstraintAxisHorizontal];
    [button setContentCompressionResistancePriority:UILayoutPriorityDefaultLow - 10 forAxis:UILayoutConstraintAxisHorizontal];
    target.lineBreakMode = NSLineBreakByClipping;
    CLDNameFade(button);
    __weak UIView *wb = button;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *b = wb; if (b) CLDNameFade(b); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ UIView *b = wb; if (b) CLDNameFade(b); });
    objc_setAssociatedObject(target, kWantKey, text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (!gLabels) gLabels = [NSHashTable weakObjectsHashTable];
    [gLabels addObject:target];
    atomic_store_explicit(&gLabelActive, 1, memory_order_release);
    CLDEnforce(target);
    static int logged;
    if (logged++ < 4) CLDLog(@"video meta: «%@» (%@)", text, target == tikTok ? @"TikTok's label" : @"our label");
}

// Every point where TikTok (re)fills its time label (owner 0.42: sometimes no date, sometimes
// TikTok's own text on a video opened from a profile — it set the label after our update).
%hook AWEPlayInteractionAuthorElement
- (void)updateWithModel:(id)model {
    %orig;
    @try { CLDApplyMeta(self); } @catch (__unused NSException *e) {}
}
- (void)updateTimeStampLabel {
    %orig;
    @try { CLDApplyMeta(self); } @catch (__unused NSException *e) {}
}
- (void)layoutTimeStampLabel {
    %orig;
    @try { CLDApplyMeta(self); } @catch (__unused NSException *e) {}
}
- (void)containerWillDisplay {
    %orig;
    @try { CLDApplyMeta(self); } @catch (__unused NSException *e) {}
}
%end

// 0.70: «Точные даты» (CLDExactDates.x) pins TikTok's time labels through the same enforcement.
static NSHashTable<UILabel *> *gDatePinned;   // labels pinned by exact dates (weak)
void CLDPinLabelText(UILabel *l, NSString *text) {
    if (![l isKindOfClass:UILabel.class] || !text.length) return;
    if (!gLabels) gLabels = [NSHashTable weakObjectsHashTable];
    if (!gDatePinned) gDatePinned = [NSHashTable weakObjectsHashTable];
    if (!objc_getAssociatedObject(l, kOrigKey))
        objc_setAssociatedObject(l, kOrigKey, @{ @"text": l.text ?: @"", @"hidden": @(l.hidden), @"lb": @(l.lineBreakMode) }, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!objc_getAssociatedObject(l, kAskedKey) && l.text.length)
        objc_setAssociatedObject(l, kAskedKey, l.text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(l, kWantKey, text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [gLabels addObject:l];
    [gDatePinned addObject:l];
    atomic_store_explicit(&gLabelActive, 1, memory_order_release);
    CLDEnforce(l);
}
void CLDUnpinLabel(UILabel *l) {
    if (!l || ![gDatePinned containsObject:l]) return;
    CLDRelease(l);
    [gLabels removeObject:l];
    [gDatePinned removeObject:l];
    if (!gLabels.count) atomic_store_explicit(&gLabelActive, 0, memory_order_release);
}
void CLDUnpinAllDates(void) {
    for (UILabel *l in gDatePinned.allObjects) { CLDRelease(l); [gLabels removeObject:l]; }
    [gDatePinned removeAllObjects];
    if (!gLabels.count) atomic_store_explicit(&gLabelActive, 0, memory_order_release);
}
BOOL CLDLabelPinned(UILabel *l) { return objc_getAssociatedObject(l, kWantKey) != nil; }
// 2.1.6 (owner: «когда смотришь истории и переключаешься на другую, точная дата не меняется»): a pinned label keeps our
// text, so TikTok's new relative time for the NEXT story was swallowed and the old date stayed. What TikTok asked the
// label to show is kept beside it: the exact dates read that, not the pinned text.
NSString *CLDLabelAskedText(UILabel *l) {
    NSString *a = objc_getAssociatedObject(l, kAskedKey);
    return a ?: l.text;
}

%hook UILabel
- (void)setText:(NSString *)text {
    if (!atomic_load_explicit(&gLabelActive, memory_order_acquire) || !NSThread.isMainThread) { %orig; return; }
    NSString *want = objc_getAssociatedObject(self, kWantKey);
    if (want && ![text isEqualToString:want]) objc_setAssociatedObject(self, kAskedKey, text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    %orig(want ?: text);
}
- (void)setAttributedText:(NSAttributedString *)text {
    if (!atomic_load_explicit(&gLabelActive, memory_order_acquire) || !NSThread.isMainThread) { %orig; return; }
    NSString *want = objc_getAssociatedObject(self, kWantKey);
    if (want && ![text.string isEqualToString:want]) {
        objc_setAssociatedObject(self, kAskedKey, text.string, OBJC_ASSOCIATION_COPY_NONATOMIC);
        NSDictionary *attrs = text.length ? [text attributesAtIndex:0 effectiveRange:NULL] : @{};
        %orig([[NSAttributedString alloc] initWithString:want attributes:attrs]);
        return;
    }
    %orig;
}
- (void)setHidden:(BOOL)hidden {
    if (!hidden || !atomic_load_explicit(&gLabelActive, memory_order_acquire) || !NSThread.isMainThread) { %orig; return; }
    %orig(objc_getAssociatedObject(self, kWantKey) ? NO : hidden);
}
%end

// TikTok re-sets / hides its label on its own layout passes: our text is put back each time.
%hook AWEPlayInteractionAuthorView
- (void)layoutSubviews {
    %orig;
    @try {
        if (!atomic_load_explicit(&gLabelActive, memory_order_acquire) || !gLabels.count) return;
        for (UILabel *l in gLabels.allObjects)
            if ([l isDescendantOfView:(UIView *)self]) CLDEnforce(l);
    } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        if (CLDMetaOn()) return;   // turned on: the next update of each video fills it in
        for (UILabel *l in gLabels.allObjects) {
            if ([gDatePinned containsObject:l]) continue;   // exact dates have their own switch
            CLDRelease(l);
            [gLabels removeObject:l];
        }
        for (UIView *b in gFadeButtons.allObjects) CLDNameFade(b);
        [gFadeButtons removeAllObjects];
        if (!gLabels.count) atomic_store_explicit(&gLabelActive, 0, memory_order_release);
    }];
}
