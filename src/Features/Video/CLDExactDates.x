// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Точные даты» (feature.exactDates, 0.70, owner: «точные даты и время публикаций в историях и
// репостах вместо «2 дня назад»»). Display only: TikTok's own time labels show «12 нояб., 14:35»
// (the year too when it is not this year), in the app language. Nothing is requested anywhere —
// the times are already in the models TikTok has.
//
// Where (ipsw class-dump of MusicallyCore, TikTok 47.6.0):
//   • Stories — TTKStoryImmersiveTopTimestampElement : TTKPlayInteractionTopElement
//       (: TTKFeedInteractionBizViewElement : TTKFeedInteractionViewElement : TTKCViewComponent).
//       -updateWithModel: fills its `timestampLabel` — a Swift `lazy var`, NOT @objc, so it can't be
//       asked for by name; the label is found in the element's -viewIfLoaded (TTKCViewComponent) as
//       the one whose whole text is a relative time. The time: element -model (AWEAwemeModel,
//       TTKFeedInteractionViewElement) → createTime (NSNumber, unix seconds).
//   • Reshared stories — TTKStoryImmersiveTopReshareSubtitleElement: the relative part inside its
//       labels (prefix / between / suffix, Swift lazy vars too) is replaced, the rest stays.
//   • Reposts in the feed («X репостнул(а) · 2 дн.») — TTKFWTFRepostBarElement, ivar `timeLabel`.
//       The time of the REPOST: TTKFWTFRepostModel.repostTime (q, unix s), reached through
//       TTKFWTFAwemeExt -repostData (an AWEAwemeModel biz extension). The extension is caught when
//       TikTok reads it (getter hook) and its time is noted on its aweme for the bar.
// If a TikTok update renames them: tools/analysis/class-index.sh, then grep objc-classes.txt for
// «TopTimestampElement» / «RepostBarElement» / «FWTFAwemeExt», and MusicallyCore.objc.h for
// «repostTime». Another route that needs no element: +[AWEDateTimeFormatter
// formattedDateForInsStyleTimestamp:] (Instagram-style «2 д.», check its argument type with
// method_getTypeEncoding before hooking — NSNumber vs double vs long long).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLoc.h"
#import "CLDLogger.h"

void CLDPinLabelText(UILabel *l, NSString *text);
void CLDUnpinLabel(UILabel *l);
NSString *CLDLabelAskedText(UILabel *l);   // what TikTok last asked a (pinned) label to show
void CLDUnpinAllDates(void);

static const void *kRepostTimeKey = &kRepostTimeKey;   // on an AWEAwemeModel: its repost's time (NSNumber)
static const void *kDateGenKey = &kDateGenKey;         // per-element reuse generation counter

static BOOL CLDDatesOn(void) {
    id v = [CLDSettings.shared objectForKey:@"feature.exactDates"];
    return v ? [v boolValue] : YES;
}

static id CLDKV(id o, NSString *k) { return o ? CLDSafeKV(o, k) : nil; }

// «12 нояб., 14:35» / «12 нояб. 2024, 14:35» — the app's language, the phone's 12/24 h.
static NSString *CLDExactDate(double unix) {
    if (unix < 1e9) return nil;
    if (unix > 1e12) unix /= 1000;   // milliseconds
    static NSDateFormatter *thisYear, *otherYear;
    static NSString *lang;
    NSString *l = CLDLang();
    if (!thisYear || ![lang isEqualToString:l]) {
        lang = l;
        NSDictionary *ids = @{ @"ru": @"ru_RU", @"uk": @"uk_UA", @"be": @"be_BY", @"en": @"en_US" };
        NSLocale *loc = [NSLocale localeWithLocaleIdentifier:ids[l] ?: @"en_US"];
        thisYear = [NSDateFormatter new];
        thisYear.locale = loc;
        [thisYear setLocalizedDateFormatFromTemplate:@"d MMM jj:mm"];
        otherYear = [NSDateFormatter new];
        otherYear.locale = loc;
        [otherYear setLocalizedDateFormatFromTemplate:@"d MMM yyyy jj:mm"];
    }
    NSDate *d = [NSDate dateWithTimeIntervalSince1970:unix];
    NSCalendar *cal = NSCalendar.currentCalendar;
    BOOL same = [cal component:NSCalendarUnitYear fromDate:d] == [cal component:NSCalendarUnitYear fromDate:NSDate.date];
    return [(same ? thisYear : otherYear) stringFromDate:d];
}

// A relative time as TikTok writes it (ru / en / uk / be): «2 дн.», «5 ч назад», «3w ago», «Только что».
// Unit alternatives are ordered longest-first and wrapped in Unicode letter/digit lookarounds so
// "5 min" never matches "5 m" and usernames like "alex1s" are never rewritten.
static NSRegularExpression *CLDRelativeRE(void) {
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *units = @"(?:месяцев|месяца|месяц|недели|недель|неделя|часов|часа|час|дней|день|дня|года|год|лет|тыдз|гадз|сек|мин|нед|мес|тиж|міс|дн|хв|дз|с|м|ч|д|н|г|р|"
                          @"seconds|second|minutes|minute|hours|hour|weeks|week|months|month|years|year|days|day|secs|sec|mins|min|hrs|hr|wks|wk|yrs|yr|mo|s|m|h|d|w|y)";
        NSString *p = [NSString stringWithFormat:@"(?<![\\p{L}\\p{N}])(?:(?:\\d+\\s?%@\\.?(?:\\s?(?:назад|ago|тому|таму))?)|(?:только что|just now|щойно|толькі што|вчера|yesterday|учора))(?![\\p{L}\\p{N}])", units];
        re = [NSRegularExpression regularExpressionWithPattern:p options:NSRegularExpressionCaseInsensitive error:nil];
    });
    return re;
}

static NSRange CLDRelativeRange(NSString *t) {
    if (!t.length || t.length > 60) return NSMakeRange(NSNotFound, 0);
    NSTextCheckingResult *m = [CLDRelativeRE() firstMatchInString:t options:0 range:NSMakeRange(0, t.length)];
    return m ? m.range : NSMakeRange(NSNotFound, 0);
}

static void CLDCollectLabels(UIView *v, int depth, NSMutableArray<UILabel *> *out) {
    for (UIView *s in v.subviews) {
        if ([s isKindOfClass:UILabel.class]) [out addObject:(UILabel *)s];
        else if (depth > 0) CLDCollectLabels(s, depth - 1, out);
    }
}

// Every label in `root` whose relative time (the whole text, or just that part) becomes the date.
static void CLDDateLabelsIn(UIView *root, double unix, BOOL wholeOnly) {
    if (!root) return;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    CLDCollectLabels(root, 5, labels);
    NSString *date = CLDExactDate(unix);
    if (!date) {
        for (UILabel *l in labels) CLDUnpinLabel(l);
        return;
    }
    for (UILabel *l in labels) {
        NSString *t = CLDLabelAskedText(l);
        NSRange r = CLDRelativeRange(t);
        if (r.location == NSNotFound) { CLDUnpinLabel(l); continue; }
        NSString *trimmed = [t stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ·•"]];
        BOOL whole = r.length >= trimmed.length;
        if (wholeOnly && !whole) { CLDUnpinLabel(l); continue; }
        CLDPinLabelText(l, [t stringByReplacingCharactersInRange:r withString:date]);
    }
}

static double CLDCreateTime(id aweme) {
    id t = CLDKV(aweme, @"createTime");
    return [t respondsToSelector:@selector(doubleValue)] ? [t doubleValue] : 0;
}

static UIView *CLDElementView(id element) {
    id v = CLDKV(element, @"viewIfLoaded");
    if (![v isKindOfClass:UIView.class]) v = CLDKV(element, @"view");
    return [v isKindOfClass:UIView.class] ? v : nil;
}

static id CLDElementAweme(id element, id model) {
    Class awemeCls = objc_getClass("AWEAwemeModel");
    if (awemeCls && [model isKindOfClass:awemeCls]) return model;
    id m = CLDKV(element, @"model");
    if (awemeCls && [m isKindOfClass:awemeCls]) return m;
    for (NSString *k in @[@"aweme", @"awemeModel", @"model"]) {
        id a = CLDKV(model, k);
        if (awemeCls && [a isKindOfClass:awemeCls]) return a;
    }
    return nil;
}

// After TikTok's own update (the label is filled by then); once more on the next turn, for
// labels a later layout fills. Uses a per-element generation counter to prevent stale async overwrites on reuse.
static void CLDDateElementSoon(id element, id model, BOOL wholeOnly, BOOL repost) {
    if (!CLDDatesOn() || !element) return;
    NSUInteger gen = [objc_getAssociatedObject(element, kDateGenKey) unsignedIntegerValue] + 1;
    objc_setAssociatedObject(element, kDateGenKey, @(gen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak id we = element;
    __weak id wm = model;
    void (^apply)(void) = ^{
        id e = we;
        if (!e || [objc_getAssociatedObject(e, kDateGenKey) unsignedIntegerValue] != gen) return;
        @try {
            id aweme = CLDElementAweme(e, wm);
            double t = 0;
            if (repost) {
                NSNumber *rt = aweme ? objc_getAssociatedObject(aweme, kRepostTimeKey) : nil;
                t = rt.doubleValue;
                UILabel *time = CLDKV(e, @"timeLabel");
                NSString *date = CLDExactDate(t);
                if ([time isKindOfClass:UILabel.class]) {
                    if (date) {
                        NSString *origText = CLDLabelAskedText(time) ?: time.text;
                        NSRange r = CLDRelativeRange(origText);
                        CLDPinLabelText(time, r.location == NSNotFound ? date : [origText stringByReplacingCharactersInRange:r withString:date]);
                    } else {
                        CLDUnpinLabel(time);
                    }
                    return;
                }
            } else t = CLDCreateTime(aweme);
            CLDDateLabelsIn(CLDElementView(e), t, wholeOnly);
        } @catch (__unused NSException *x) {}
    };
    if (NSThread.isMainThread) apply();
    dispatch_async(dispatch_get_main_queue(), apply);
}

%hook TTKStoryImmersiveTopTimestampElement
- (void)updateWithModel:(id)model {
    %orig;
    CLDDateElementSoon(self, model, YES, NO);
}
%end

%hook TTKStoryImmersiveTopReshareSubtitleElement
- (void)updateWithModel:(id)model {
    %orig;
    CLDDateElementSoon(self, model, NO, NO);
}
%end

%hook TTKFWTFRepostBarElement
- (void)updateWithModel:(id)model {
    %orig;
    CLDDateElementSoon(self, model, NO, YES);
}
%end

// The repost's own time, noted on its post when TikTok reads it.
%hook TTKFWTFAwemeExt
- (id)repostData {
    id r = %orig;
    @try {
        id aweme = r ? CLDKV(self, @"aweme") : nil;
        id t = CLDKV(r, @"repostTime");
        if (aweme && [t respondsToSelector:@selector(doubleValue)] && [t doubleValue] > 1e9)
            objc_setAssociatedObject(aweme, kRepostTimeKey, @([t doubleValue]), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *e) {}
    return r;
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        if (!CLDDatesOn()) CLDUnpinAllDates();
    }];
}
