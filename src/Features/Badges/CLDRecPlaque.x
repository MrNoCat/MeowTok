// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Рекомендуемый» as a plate in the profile (owner 0.47, photo: under the counters, full width):
// ✅ Рекомендуемый / Администрация MeowTok отметила этот аккаунт как хороший. Причина: «…».
// The profile header measures itself through -[TTKProfileHeaderView viewHeight]; the plate's
// height is added there, so TikTok makes the room itself (header, tabs, the grid below all
// move), and the header's blocks after the counters are shifted down by the same amount.
#import "CLDInfoCard.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDRegistry.h"
#import "CLDLogger.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDSheet.h"
// 2.1.21: the account's Telegram (Features/Links/CLDPatcherAccount.m)
NSString *CLDTelegramFor(NSString *uid);
void CLDTelegramOpen(NSString *username);

NSDictionary *CLDSocialRec(NSString *uid);
BOOL CLDSocialRecIsBad(NSDictionary *rec);   // CLDSocial.m
extern UIImage *CLDCustomFramePreview(NSString *style, NSString *c1Hex, NSString *c2Hex, CGFloat size);
static const void *kPlateKey = &kPlateKey;
static const void *kPlateHKey = &kPlateHKey;
static const void *kHeaderLastUIDKey = &kHeaderLastUIDKey;
static NSHashTable<UIView *> *gProfileHeaders;

static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

// Whose profile this header shows: a user model on the header / its controllers, else the own
// one in the profile tab, else the profile last opened.
static NSString *CLDHeaderUID(UIView *header) {
    for (UIResponder *r = header; r; r = r.nextResponder) {
        for (NSString *k in @[@"user", @"userModel", @"profileUser"]) {
            id u = [r respondsToSelector:NSSelectorFromString(k)] ? CLDKV(r, k) : nil;
            NSString *uid = u ? [CLDRegistry.shared uidFromUser:u] : nil;
            if (uid.length) return uid;
        }
    }
    for (UIResponder *r = header; r; r = r.nextResponder) {
        if (![r isKindOfClass:UIViewController.class]) continue;
        NSString *n = NSStringFromClass(r.class);
        if ([n containsString:@"ProfileHome"]) return [CLDRegistry.shared currentUID];
        // Don't leak the previously viewed profile's UID into another user's profile before its user model arrives.
        if ([n containsString:@"ProfileOther"]) return nil;
        if ([n containsString:@"Profile"]) break;
    }
    id uid = CLDRegistry.shared.lastViewed[@"uid"];
    return [uid isKindOfClass:NSString.class] ? uid : nil;
}

// The nickname of the user this header shows (TikTok's user model on the header or its controllers).
static NSString *CLDHeaderNick(UIView *header) {
    for (UIResponder *r = header; r; r = r.nextResponder) {
        for (NSString *k in @[@"user", @"userModel", @"profileUser"]) {
            id u = [r respondsToSelector:NSSelectorFromString(k)] ? CLDKV(r, k) : nil;
            id n = u ? CLDKV(u, @"nickname") : nil;
            if ([n isKindOfClass:NSString.class] && [n length])
                return [(NSString *)n stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        }
    }
    return nil;
}

__attribute__((unused)) static NSString *CLDRecText(NSDictionary *rec) {
    NSMutableString *t = [NSMutableString stringWithString:CLDL(@"Администрация MeowTok отметила этот аккаунт как хороший.")];
    NSString *reason = [rec[@"reason"] isKindOfClass:NSString.class] ? rec[@"reason"] : @"";
    if (reason.length) [t appendFormat:CLDL(@" Причина: «%@»."), reason];
    return t;
}

// 0.61 (owner: «плашку сделай красивее, минималистичнее, чтобы в любой ситуации идеально
// отображалась»): one compact capsule — accent seal, «Рекомендуемый», then the reason in
// secondary text, cut with … on one line; the full text on a tap. 34 pt tall (was ~90), its
// width hugs the content, so it fits every profile header.
static UIFont *CLDRecTitleFont(void) { return [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightSemibold]; }
static UIFont *CLDRecBodyFont(void) { return [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightRegular]; }
static const CGFloat kRecH = 34, kRecGap = 10;

// The plate's full height (with its gap) for this width, 0 when there is no recommendation.
static CGFloat CLDRecHeight(NSDictionary *rec, CGFloat width) {
    return rec && width >= 100 ? kRecH + kRecGap : 0;
}

static NSString *CLDRecReason(NSDictionary *rec) {
    NSString *r = [rec[@"reason"] isKindOfClass:NSString.class] ? rec[@"reason"] : @"";
    return [r stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

@interface CLDRecPlate : UIView
@property (nonatomic, strong) UIImageView *seal;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, copy) NSDictionary *rec;
@property (nonatomic) CGFloat maxW;
@end
@implementation CLDRecPlate
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.layer.cornerRadius = kRecH / 2;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        _seal = [UIImageView new];
        _seal.contentMode = UIViewContentModeScaleAspectFit;
        _label = [UILabel new];
        _label.numberOfLines = 1;
        _label.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_seal];
        [self addSubview:_label];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap)]];
    }
    return self;
}
- (void)fill:(NSDictionary *)rec {
    self.rec = rec;
    UIColor *acc = CLDTheme.shared.accentBright;
    self.backgroundColor = [acc colorWithAlphaComponent:0.16];
    _seal.image = [UIImage systemImageNamed:@"checkmark.seal.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]];
    _seal.tintColor = acc;
    NSMutableAttributedString *t = [[NSMutableAttributedString alloc] initWithString:CLDL(@"Рекомендуемый")
        attributes:@{NSFontAttributeName: CLDRecTitleFont(), NSForegroundColorAttributeName: UIColor.labelColor}];
    NSString *reason = CLDRecReason(rec);
    if (reason.length)
        [t appendAttributedString:[[NSAttributedString alloc] initWithString:[@"  ·  " stringByAppendingString:reason]
            attributes:@{NSFontAttributeName: CLDRecBodyFont(), NSForegroundColorAttributeName: UIColor.secondaryLabelColor}]];
    _label.attributedText = t;
}
// Width hugging the content, never wider than the header allows.
- (CGFloat)fitWidth {
    CGFloat textW = ceil([_label.attributedText boundingRectWithSize:CGSizeMake(1000, kRecH) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.width);
    return MIN(self.maxW, 12 + 18 + 8 + textW + 14);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.height < kRecH - 1) return;   // the small chip (0.70) is placed by CLDPlaceChip
    _seal.frame = CGRectMake(12, (kRecH - 18) / 2, 18, 18);
    _label.frame = CGRectMake(38, 0, MAX(0, self.bounds.size.width - 38 - 14), kRecH);
}
- (void)tap {
    NSMutableString *t = [NSMutableString stringWithString:CLDL(@"Администрация MeowTok отметила этот аккаунт как хороший.")];
    NSString *reason = CLDRecReason(self.rec);
    if (reason.length) [t appendFormat:CLDL(@" Причина: «%@»."), reason];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:CLDL(@"Рекомендуемый") message:t preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:a animated:YES completion:nil];
}
@end

// 0.70 (owner: «плашка «Рекомендуемый» в профиле не отображается»): TikTok 47.6 no longer has
// -[TTKProfileHeaderView viewHeight] (the class is empty in the 47.6 class-dump), so the room for
// the plate was never made and it was never drawn. Then it goes on the @handle line instead,
// after the badges: «✓ Рекомендуемый», or just the seal when the line is short; a tap shows why.
static const void *kChipKey = &kChipKey;
__unused static void CLDPlaceChip(UIView *header, NSDictionary *rec) {
    CLDRecPlate *chip = objc_getAssociatedObject(header, kChipKey);
    UILabel *handle = nil;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:header];
    for (int d = 0; d < 10 && level.count && !handle; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden || [v isKindOfClass:CLDRecPlate.class]) continue;
            if ([v isKindOfClass:UILabel.class] && [((UILabel *)v).text hasPrefix:@"@"]) { handle = (UILabel *)v; break; }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    if (!rec || !handle || !handle.window) { [chip removeFromSuperview]; return; }
    // The line: the handle's row (the view holding it and the badge row), as wide as the header column.
    UIView *row = handle.superview;
    while (row.superview && row.superview != header && row.bounds.size.width < 160) row = row.superview;
    CGFloat end = CGRectGetMaxX([handle convertRect:handle.bounds toView:row]);
    for (UIView *s in row.subviews) {
        if (s == chip || s.hidden) continue;
        CGRect f = s.frame;
        if (fabs(CGRectGetMidY(f) - CGRectGetMidY([handle convertRect:handle.bounds toView:row])) < 8) end = MAX(end, CGRectGetMaxX(f));
    }
    if (!chip) {
        chip = [CLDRecPlate new];
        objc_setAssociatedObject(header, kChipKey, chip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (chip.superview != row) [row addSubview:chip];
    [chip fill:rec];
    chip.layer.borderWidth = 0;
    CGFloat room = row.bounds.size.width - end - 6;
    CGFloat midY = CGRectGetMidY([handle convertRect:handle.bounds toView:row]);
    CGFloat ch = 22;
    chip.layer.cornerRadius = ch / 2;
    chip.maxW = room;
    CGFloat w = [chip fitWidth];
    BOOL iconOnly = room < MIN(w, 120);
    if (iconOnly) { chip.label.hidden = YES; w = ch; } else { chip.label.hidden = NO; w = MIN(w, room); }
    chip.frame = CGRectMake(end + 6, round(midY - ch / 2), w, ch);
    chip.seal.frame = iconOnly ? CGRectMake(3, 3, 16, 16) : CGRectMake(6, 3, 16, 16);
    if (!iconOnly) chip.label.frame = CGRectMake(26, 0, MAX(0, w - 26 - 8), ch);
    chip.hidden = NO;
    if (room >= ch) return;
    // The line is full (badges): a seal on the avatar's lower-left corner, like a verified mark.
    UIView *avatar = nil;
    Class avCls = NSClassFromString(@"TTKProfileAvatarContainerView");
    NSMutableArray<UIView *> *lv = [NSMutableArray arrayWithObject:header];
    for (int d = 0; d < 10 && lv.count && !avatar; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in lv) { if (avCls && [v isKindOfClass:avCls]) { avatar = v; break; } [next addObjectsFromArray:v.subviews]; }
        lv = next;
    }
    if (!avatar) { chip.hidden = YES; return; }
    if (chip.superview != header) [header addSubview:chip];
    CGRect af = [avatar convertRect:avatar.bounds toView:header];
    CGFloat s = 26;
    chip.label.hidden = YES;
    chip.layer.cornerRadius = s / 2;
    chip.frame = CGRectMake(CGRectGetMinX(af) + 2, CGRectGetMaxY(af) - s - 2, s, s);
    chip.seal.frame = CGRectMake(4, 4, s - 8, s - 8);
    chip.backgroundColor = CLDTheme.shared.bg;   // a solid ring, so the seal reads on any picture
    chip.layer.borderWidth = 2;
    chip.layer.borderColor = CLDTheme.shared.accentBright.CGColor;
    [header bringSubviewToFront:chip];
}

// 2.1.4 (owner, ТЗ 7.2, photos 2 and 3): capsules in the profile — «✅ Рекомендовано» (not a badge any more) and the
// frame the account wears («😇 Ангельское свечение»); a tap tells when, why and who (the recommendation) / what the frame is.
// Own profile: in the row of TikTok's own pills, right after «TikTok Studio» (photo 2, purple then red); any
// profile without that row: on the @handle line after the badges; no room there — the next line under it is not
// TikTok's, so they wait in the @handle line's free space only (never over TikTok's buttons).
// 2.1.14 (owner: «кнопки в новом виде профиля просто не нажимаются»): TikTok's bio block has its own tap gesture, and
// UIKit lets a parent's tap gesture win over a plain UIControl (only UIButton and a few system controls get the touch
// first). The mod's controls there carry a tap gesture of their own that every other gesture has to wait for.
@interface CLDTapFirst : NSObject <UIGestureRecognizerDelegate>
+ (void)arm:(UIControl *)c;
@end
@implementation CLDTapFirst
+ (instancetype)shared { static CLDTapFirst *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [CLDTapFirst new]; }); return s; }
+ (void)arm:(UIControl *)c {
    UITapGestureRecognizer *t = [[UITapGestureRecognizer alloc] initWithTarget:[self shared] action:@selector(tap:)];
    t.delegate = [self shared];
    [c addGestureRecognizer:t];
}
- (void)tap:(UITapGestureRecognizer *)g {
    UIControl *c = [g.view isKindOfClass:UIControl.class] ? (UIControl *)g.view : nil;
    if (!c.enabled || g.state != UIGestureRecognizerStateRecognized) return;
    [UIView animateWithDuration:0.08 animations:^{ c.transform = CGAffineTransformMakeScale(0.96, 0.96); }
                     completion:^(__unused BOOL f) { [UIView animateWithDuration:0.18 animations:^{ c.transform = CGAffineTransformIdentity; }]; }];
    [c sendActionsForControlEvents:UIControlEventTouchUpInside];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other { return YES; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)other { return NO; }
@end

@interface CLDProfileCapsule : UIControl
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UIImageView *icon;   // 2.1.13: the frame's own picture (owner: «не смайликом, а её картинкой»)
@property (nonatomic, copy) NSString *kind;   // "rec" / "frame"
@property (nonatomic, copy) NSString *uid;
@end
@implementation CLDProfileCapsule
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        _label = [UILabel new];
        _label.textAlignment = NSTextAlignmentCenter;
        _label.font = [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightSemibold];
        _label.adjustsFontSizeToFitWidth = YES;
        _label.minimumScaleFactor = 0.8;
        [self addSubview:_label];
        _icon = [UIImageView new];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        _icon.hidden = YES;
        [self addSubview:_icon];
        self.layer.cornerCurve = kCACornerCurveContinuous;
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        [CLDTapFirst arm:self];
    }
    return self;
}
// 2.1.14 (owner: «вкладки с рамкой и рекомендовано более миниатюрными, а также MD3»): a Material 3 chip — 8 pt corners,
// a leading icon, 8 pt before it and 12 pt after the words.
static CGFloat CLDChipIcon(CGFloat h) { return MAX(12, MIN(16, h - 10)); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = self.bounds.size.height;
    self.layer.cornerRadius = MIN(8, h / 2);
    BOOL pic = _icon.image && !_icon.hidden;
    CGFloat s = CLDChipIcon(h);
    _icon.frame = CGRectMake(8, (h - s) / 2, s, s);
    _label.hidden = !_label.text.length;
    _label.frame = pic ? CGRectMake(8 + s + 6, 0, MAX(0, self.bounds.size.width - (8 + s + 6) - 12), h) : CGRectInset(self.bounds, 12, 0);
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.15 animations:^{ self.transform = h ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity; }];
}
- (CGFloat)fitWidth {
    BOOL pic = _icon.image && !_icon.hidden;
    CGFloat s = CLDChipIcon(self.bounds.size.height > 0 ? self.bounds.size.height : 28);
    CGFloat tw = _label.text.length ? ceil([_label sizeThatFits:CGSizeMake(400, 40)].width) : 0;
    if (!tw) return pic ? 8 + s + 8 : 24;
    return (pic ? 8 + s + 6 : 12) + tw + 12;
}
- (void)tapped {
    // 2.1.21 (owner 24.11: «кнопка Telegram в TikTok-профиле»): the account's Telegram, linked through @m3owmeres
    if ([self.kind isEqualToString:@"tg"]) { [[UISelectionFeedbackGenerator new] selectionChanged]; CLDTelegramOpen(CLDTelegramFor(self.uid)); return; }
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!top) return;
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"ru_RU"];
    f.dateFormat = @"d MMMM yyyy";
    NSMutableArray *lines = [NSMutableArray array];
    NSString *title;
    if ([self.kind isEqualToString:@"rec"] || [self.kind isEqualToString:@"bad"]) {
        NSDictionary *rec = CLDSocialRec(self.uid);
        BOOL isBad = [self.kind isEqualToString:@"bad"];
        title = isBad ? CLDL(@"Не рекомендуемый") : CLDL(@"Рекомендовано ✅");
        [lines addObject:isBad ? CLDL(@"Администрация MeowTok отметила этот аккаунт как плохой.") : CLDL(@"Администрация MeowTok отметила этот аккаунт как хороший.")];
        double at = [rec[@"at"] respondsToSelector:@selector(doubleValue)] ? [rec[@"at"] doubleValue] : 0;
        if (at > 1e9) [lines addObject:[CLDL(@"Когда: ") stringByAppendingString:[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:at]]]];
        NSString *reason = CLDRecReason(rec);
        if (reason.length) [lines addObject:[NSString stringWithFormat:CLDL(@"За что: %@"), reason]];
        NSString *by = [rec[@"byName"] isKindOfClass:NSString.class] ? rec[@"byName"] : nil;
        if (by.length) [lines addObject:[CLDL(@"Кто выдал: @") stringByAppendingString:by]];
    } else {
        NSDictionary *fi = [CLDRegistry.shared frameInfoForUID:self.uid];
        NSString *ft = [fi[@"title"] isKindOfClass:NSString.class] && [fi[@"title"] length] ? fi[@"title"] : nil;
        if (!ft.length || [ft isEqualToString:@"_own"] || [ft isEqualToString:@"_none"]) ft = CLDL(@"Ангельское свечение");
        title = [NSString stringWithFormat:CLDL(@"Рамка «%@»"), ft];
        [lines addObject:CLDL(@"Рамка аватара MeowTok. Повторяет форму аватарки и видна всем пользователям мода.")];
        if ([fi[@"own"] boolValue]) [lines addObject:CLDL(@"Личная кастомная рамка пользователя.")];
        else if ([fi[@"frame"] isEqualToString:@"rays"]) [lines addObject:CLDL(@"Идёт вместе с бейджем Саппортера.")];
        double at = [fi[@"at"] respondsToSelector:@selector(doubleValue)] ? [fi[@"at"] doubleValue] : 0;
        if (at > 1e9) [lines addObject:[CLDL(@"Выдана: ") stringByAppendingString:[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:at]]]];
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    // 2.1.17 (owner's photo 1: «⛔ Не рекомендуемый — Администрация … отметила этот аккаунт как плохой. Причина: …»): the
    // shared Material 3 card, its colour by meaning (accent · red · gold), the first line its words, the rest details.
    BOOL bad = [self.kind isEqualToString:@"bad"], rec = [self.kind isEqualToString:@"rec"];
    UIColor *tone = bad ? UIColor.systemRedColor : rec ? CLDTheme.shared.accentBright : [UIColor colorWithRed:1 green:0.78 blue:0.3 alpha:1];
    UIImage *icon = rec || bad ? [UIImage systemImageNamed:bad ? @"minus.circle.fill" : @"checkmark.seal.fill"] : (self.icon.image ?: [UIImage systemImageNamed:@"sparkles"]);
    NSString *body = lines.firstObject;
    NSArray *rest = lines.count > 1 ? [lines subarrayWithRange:NSMakeRange(1, lines.count - 1)] : @[];
    [CLDInfoCard showWithIcon:icon tint:tone title:[title stringByReplacingOccurrencesOfString:@" ✅" withString:@""] body:body details:rest];
    (void)top;
}
@end

static const void *kCapsulesKey = &kCapsulesKey;

static UIView *CLDFindLabel(UIView *root, BOOL (^match)(NSString *), int depth) {
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < depth && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden || v.alpha < 0.01 || [v isKindOfClass:CLDProfileCapsule.class]) continue;
            NSString *t = [v isKindOfClass:UILabel.class] ? ((UILabel *)v).text : nil;
            if (t.length && match(t)) return v;
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return nil;
}

// 2.1.12: the bio's own view, marked by the height hook below with the capsule row it has room for.
static const void *kBioRowKey = &kBioRowKey;
static const void *kBioBtnKey = &kBioBtnKey;   // 2.1.12: room for the «Изменить» · «Поделиться» row at the bio's top
static const void *kBioUIDKey = &kBioUIDKey;   // 2.1.13: whose profile this bio is (TikTok's page context)
UIImage *CLDAvatarFramePreview(NSInteger kind);
static const CGFloat kCapRowH = 40, kBtnRowH = 56;
// 2.1.19 (owner: «таббар вкладок в профиле съехал, слишком близко к описанию»): room under the bio card, above the tabs.
static const CGFloat kBioGapH = 12;
static const void *kBioGapKey = &kBioGapKey;
// 2.1.15: a header can hold a bio block TikTok has put aside (an old one, a hidden copy): the one on screen with the
// mod's rows wins, not merely the first one found.
static UIView *CLDFindBioRow(UIView *header) {
    UIView *best = nil;
    int bestScore = -1;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:header];
    for (int d = 0; d < 6 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            BOOL rows = objc_getAssociatedObject(v, kBioRowKey) || objc_getAssociatedObject(v, kBioBtnKey);
            if (rows || objc_getAssociatedObject(v, kBioUIDKey)) {
                int score = (v.window && !v.hidden && v.alpha > 0.01 && v.bounds.size.height > 0 ? 2 : 0) + (rows ? 1 : 0);
                if (score > bestScore) { best = v; bestScore = score; }
                continue;
            }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return best;
}
// «Изменить» (filled, the accent) and «Поделиться» (tonal), Material 3 buttons side by side. «Изменить» taps TikTok's own
// edit control (the pencil of the left-aligned header); «Поделиться» taps TikTok's own share-profile control, or, when
// this header has none, opens the share sheet with the profile's address.
@interface CLDOwnButton : UIControl
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic) BOOL primary;
@end
@implementation CLDOwnButton
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        _label = [UILabel new];
        _label.font = [CLDTheme.shared bodyFontOfSize:15 weight:UIFontWeightSemibold];
        _label.adjustsFontSizeToFitWidth = YES;
        _label.minimumScaleFactor = 0.8;
        _icon = [UIImageView new];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_icon];
        [self addSubview:_label];
        self.layer.cornerCurve = kCACornerCurveContinuous;
        [CLDTapFirst arm:self];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize b = self.bounds.size;
    self.layer.cornerRadius = b.height / 2;
    CGFloat lw = MIN(b.width - 56, ceil([_label sizeThatFits:CGSizeMake(400, b.height)].width)), total = 18 + 8 + lw;
    CGFloat x = (b.width - total) / 2;
    _icon.frame = CGRectMake(x, (b.height - 18) / 2, 18, 18);
    _label.frame = CGRectMake(x + 26, 0, lw, b.height);
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.15 animations:^{ self.transform = h ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity; }];
}
@end

static UIControl *CLDFindControl(UIView *root, NSArray<NSString *> *words, UIView *notIn) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 1500; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || [v isKindOfClass:CLDOwnButton.class] || (notIn && [v isDescendantOfView:notIn])) continue;
        if ([v isKindOfClass:UIControl.class] || v.gestureRecognizers.count) {
            NSString *t = [[v.accessibilityLabel ?: @"" stringByAppendingFormat:@" %@", [v isKindOfClass:UIButton.class] ? ([(UIButton *)v currentTitle] ?: @"") : @""] lowercaseString];
            for (NSString *w in words) if (t.length && [t containsString:w]) return (UIControl *)v;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}

static void CLDTapView(UIView *v) {
    if ([v isKindOfClass:UIControl.class]) { [(UIControl *)v sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    for (UIGestureRecognizer *g in v.gestureRecognizers)
        if ([g isKindOfClass:UITapGestureRecognizer.class] && g.enabled)
            @try { [g setValue:@(UIGestureRecognizerStateRecognized) forKey:@"state"]; } @catch (__unused NSException *e) {}
}

@interface CLDOwnButtonTarget : NSObject
@end
@implementation CLDOwnButtonTarget
+ (void)edit:(CLDOwnButton *)b {
    UIViewController *vc = nil;
    for (UIResponder *r = b; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) vc = (UIViewController *)r;
    // 2.1.16 (owner: «кнопка «Изменить» в новом профиле не работает»): TikTok's own «edit profile» page is opened directly
    // (TIKTOKProfileEditMainViewController, made with a plain -init, it reads the signed-in account itself); finding TikTok's
    // pencil by its words missed it.
    Class page = NSClassFromString(@"TIKTOKProfileEditMainViewController");
    UINavigationController *nav = nil;
    for (UIResponder *r = b; r && !nav; r = r.nextResponder)
        if ([r isKindOfClass:UIViewController.class]) nav = ((UIViewController *)r).navigationController;
    if (page && nav) {
        @try {
            UIViewController *edit = [page new];
            if (edit) { [nav pushViewController:edit animated:YES]; return; }
        } @catch (__unused NSException *e) {}
    }
    UIView *root = vc.view ?: b.window;
    UIControl *c = CLDFindControl(root, @[@"изменить", @"редакт", @"edit"], nil);
    if (c) CLDTapView(c); else CLDLog(@"profile buttons: TikTok's edit page and control not found");
}
+ (void)share:(CLDOwnButton *)b {
    UIViewController *vc = nil;
    for (UIResponder *r = b; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) { vc = (UIViewController *)r; break; }
    UIView *root = vc.view ?: b.window;
    UIControl *c = CLDFindControl(root, @[@"поделиться профилем", @"share profile", @"поделиться", @"share"], b.superview);
    if (c) { CLDTapView(c); return; }
    NSString *handle = nil;
    for (UIResponder *r = b; r && !handle; r = r.nextResponder)
        for (NSString *k in @[@"user", @"userModel", @"profileUser"]) {
            id u = [r respondsToSelector:NSSelectorFromString(k)] ? CLDKV(r, k) : nil;
            id h = u ? CLDKV(u, @"uniqueID") ?: CLDKV(u, @"uniqueId") : nil;
            if ([h isKindOfClass:NSString.class] && [h length]) { handle = h; break; }
        }
    if (!handle.length) handle = [CLDRegistry.shared currentUsername];
    if (!handle.length || !vc) { CLDLog(@"profile buttons: nothing to share (no share control, no handle)"); return; }
    NSURL *url = [NSURL URLWithString:[@"https://www.tiktok.com/@" stringByAppendingString:handle]];
    if (!url) return;
    UIActivityViewController *a = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    a.popoverPresentationController.sourceView = b;
    [vc presentViewController:a animated:YES completion:nil];
}
@end

// 2.1.14 (owner's dump: the bio's third line under the plates, the card over the profile tabs). TikTok stretches the bio's
// content to the whole height of its block, the room the mod asked for included, and sets the text in the middle of it.
// Moving it down by a transform then pushed the text out under the next row. Now TikTok's boxes are moved down by the
// buttons' row and cut back to end where the plates' row (or the block) begins: the text keeps the room TikTok gave it.
// What TikTok set is kept, so its own next layout is taken as it is and nothing moves twice.
static const void *kFitKey = &kFitKey;
static const void *kBioExtraKey = &kBioExtraKey;   // room the text needs on top of what TikTok measured (a scaled font)
static const void *kBioAskKey = &kBioAskKey;
// 2.1.15 (owner: «описание слезает вниз»): the extra height used to be added to on every layout pass while TikTok had not
// measured again yet, and climbed to 200 pt; then the text sat in the middle of a huge block. Now it is worked out from
// what the last -viewHeight really gave (and only once TikTok's frames show it), and the text is set at its block's top.
static const void *kBioUsedKey = &kBioUsedKey;           // extra height given by the last -viewHeight
static const void *kBioMeasuredKey = &kBioMeasuredKey;   // the height the last -viewHeight gave, and when
static const void *kBioMeasuredAtKey = &kBioMeasuredAtKey;
static const void *kBioMineKey = &kBioMineKey;           // «your own profile», as seen once the block is on a screen
static const void *kBioAsksKey = &kBioAsksKey;
static void CLDFitPart(UIView *v, CGFloat dy, CGFloat limit, CGFloat exact) {
    if (!CGAffineTransformIsIdentity(v.transform)) v.transform = CGAffineTransformIdentity;   // 2.1.12–2.1.13 moved it so
    NSArray<NSValue *> *s = objc_getAssociatedObject(v, kFitKey);
    CGRect cur = v.frame, base = cur;
    if (s.count == 2 && CGRectEqualToRect(cur, s[1].CGRectValue)) base = s[0].CGRectValue;
    CGRect f = CGRectOffset(base, 0, dy);
    if (exact > 0) f.size.height = exact;
    else if (limit > 0 && CGRectGetMaxY(f) > limit + 0.5 && f.origin.y < limit) f.size.height = limit - f.origin.y;
    if (CGRectEqualToRect(f, base)) {
        if (s) {
            if (!CGRectEqualToRect(cur, base)) v.frame = base;
            objc_setAssociatedObject(v, kFitKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!CGRectEqualToRect(f, cur)) v.frame = f;
    objc_setAssociatedObject(v, kFitKey, @[[NSValue valueWithCGRect:base], [NSValue valueWithCGRect:f]], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// The frame TikTok gave a part (before our move of it), as CLDFitPart reads it.
static CGRect CLDPartBase(UIView *v) {
    NSArray<NSValue *> *saved = objc_getAssociatedObject(v, kFitKey);
    CGRect cur = v.frame;
    if (saved.count == 2 && CGRectEqualToRect(cur, saved[1].CGRectValue)) return saved[0].CGRectValue;
    return cur;
}
static UILabel *CLDBioText(UIView *root) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:root.subviews];
    for (int n = 0; q.count && n < 200; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05 || [v isKindOfClass:CLDOwnButton.class] || [v isKindOfClass:CLDProfileCapsule.class]) continue;
        if ([v isKindOfClass:UILabel.class]) {
            UILabel *l = (UILabel *)v;
            if (l.numberOfLines != 1 && (l.attributedText.length || l.text.length) && l.bounds.size.width > 40) return l;
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}
id CLDProfileHeaderComponent(UIView *header);   // CLDProfileLook.x
static void CLDAskRemeasure(UIView *bio) {
    UIView *header = bio.superview;
    while (header && ![NSStringFromClass(header.class) isEqualToString:@"TTKProfileHeaderView"]) header = header.superview;
    id comp = CLDProfileHeaderComponent(header);
    if (!comp) return;
    CFTimeInterval now = CACurrentMediaTime(), last = [objc_getAssociatedObject(bio, kBioAskKey) doubleValue];
    if (now - last < 1.0) return;
    NSInteger asks = [objc_getAssociatedObject(bio, kBioAsksKey) integerValue];
    if (asks >= 6) return;   // TikTok does not take it: no endless asking
    objc_setAssociatedObject(bio, kBioAsksKey, @(asks + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bio, kBioAskKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak id wc = comp;
    __weak UIView *wb = bio;
    dispatch_async(dispatch_get_main_queue(), ^{
        id c = wc;
        @try {
            SEL need = NSSelectorFromString(@"setNeedUpdateHeight:"), upd = NSSelectorFromString(@"setUpdateHeightIfNeed");
            if ([c respondsToSelector:need]) ((void (*)(id, SEL, BOOL))objc_msgSend)(c, need, YES);
            if ([c respondsToSelector:upd]) ((void (*)(id, SEL))objc_msgSend)(c, upd);
        } @catch (__unused NSException *e) {}
    });
    // no new measure within 0.6 s: the header is told to update itself (TikTok's own refresh of it)
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        id c = wc;
        UIView *b = wb;
        if (!c || !b || [objc_getAssociatedObject(b, kBioMeasuredAtKey) doubleValue] >= now) return;
        SEL ui = NSSelectorFromString(@"updateUI");
        @try { if ([c respondsToSelector:ui]) ((void (*)(id, SEL))objc_msgSend)(c, ui); } @catch (__unused NSException *e) {}
    });
}
// 2.1.16 (owner's dump of 23.11 23:34: the bio block still 125 pt, its text pushed under the chips). TikTok's header adds
// up its blocks' -height (TTKProfileHeaderViewComponent -viewHeight reads -height, not what -viewHeight returned — the
// mod's room never reached it, in any version), and lays a block's insides out with constraints. So the room is added
// to the bio component's -height (hook below) and TikTok's own constraint that holds the text's top is moved down by the
// buttons' row (its bottom one up by the plates' row): TikTok then lays everything out itself, nothing is stretched.
static const void *kConsKey = &kConsKey;   // on a constraint: its constant before the mod moved it
static BOOL CLDShiftByConstraint(UIView *bio, UIView *part, CGFloat top, CGFloat foot) {
    BOOL found = NO;
    for (NSLayoutConstraint *c in bio.constraints) {
        if (!c.active) continue;
        id a = c.firstItem, b = c.secondItem;
        NSLayoutAttribute fa = c.firstAttribute, sa = c.secondAttribute;
        NSNumber *orig = objc_getAssociatedObject(c, kConsKey);
        CGFloat base = orig ? orig.doubleValue : c.constant, want;
        if (a == part && b == bio && fa == NSLayoutAttributeTop && sa == NSLayoutAttributeTop) want = base + top;
        else if (a == bio && b == part && fa == NSLayoutAttributeTop && sa == NSLayoutAttributeTop) want = base - top;
        else if (a == part && b == bio && fa == NSLayoutAttributeBottom && sa == NSLayoutAttributeBottom) want = base - foot;
        else if (a == bio && b == part && fa == NSLayoutAttributeBottom && sa == NSLayoutAttributeBottom) want = base + foot;
        else continue;
        if (fa == NSLayoutAttributeTop) found = YES;
        if (!orig) objc_setAssociatedObject(c, kConsKey, @(c.constant), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (fabs(c.constant - want) > 0.25) c.constant = want;
    }
    return found;
}
static void CLDFitBio(UIView *bio) {
    if (!bio) return;
    CGFloat top = [objc_getAssociatedObject(bio, kBioBtnKey) doubleValue];
    CGFloat foot = [objc_getAssociatedObject(bio, kBioRowKey) doubleValue];
    BOOL on = top > 0 || foot > 0;
    CGFloat limit = on ? bio.bounds.size.height - foot : 0;
    UILabel *text = on ? CLDBioText(bio) : nil;
    CGFloat need = 0;
    if (text) {   // measured again only when the words, the font or the width change (this runs on every layout pass)
        static const void *kNeedKey = &kNeedKey;
        NSUInteger sig = (text.attributedText.hash ?: text.text.hash) ^ (NSUInteger)(text.font.pointSize * 1000);
        CGFloat w = text.bounds.size.width;
        NSArray *c = objc_getAssociatedObject(text, kNeedKey);
        if (c.count == 3 && [c[0] unsignedIntegerValue] == sig && fabs([c[1] doubleValue] - w) < 0.5) need = [c[2] doubleValue];
        else {
            need = ceil([text sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].height);
            objc_setAssociatedObject(text, kNeedKey, @[@(sig), @(w), @(need)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    // 2.1.28 (owner: «в новом профиле ссылка при нажатии съезжает вниз»): a tap on the link makes TikTok lay the link out
    // again under the bio text — the text we had already moved down — and the link was moved down once more. The parts are
    // gone through top to bottom; one TikTok has already put under the moved part above it is left where it is.
    NSArray<UIView *> *parts = [bio.subviews sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat ya = CGRectGetMinY(CLDPartBase(a)), yb = CGRectGetMinY(CLDPartBase(b));
        return ya < yb ? NSOrderedAscending : ya > yb ? NSOrderedDescending : NSOrderedSame;
    }];
    CGFloat prevMax = -1;
    for (UIView *v in parts) {
        if ([v isKindOfClass:CLDOwnButton.class] || [v isKindOfClass:CLDProfileCapsule.class] || [v isKindOfClass:NSClassFromString(@"CLDProfilePlate")]) continue;
        if (CLDShiftByConstraint(bio, v, on ? top : 0, on ? foot : 0)) {   // TikTok's constraints carry it
            CLDFitPart(v, 0, 0, 0);   // a frame moved by 2.1.14–2.1.15 goes back
            if (!v.hidden) prevMax = MAX(prevMax, CGRectGetMaxY(v.frame));
            continue;
        }
        CGFloat dy = on ? top : 0;
        CGRect base = CLDPartBase(v);
        if (dy > 0 && prevMax > 0 && base.size.height > 0 && CGRectGetMinY(base) >= prevMax - 1) dy = 0;
        CLDFitPart(v, dy, limit, 0);
        if (!v.hidden && v.frame.size.height > 0) prevMax = MAX(prevMax, CGRectGetMaxY(v.frame));
        // its inner boxes were stretched to the old height as well
        NSMutableArray<UIView *> *level = [NSMutableArray arrayWithArray:v.subviews];
        for (int d = 0; d < 3 && level.count; d++) {
            NSMutableArray<UIView *> *next = [NSMutableArray array];
            for (UIView *c in level) {
                CLDFitPart(c, 0, on ? c.superview.bounds.size.height : 0, on && c == text ? need : 0);
                [next addObjectsFromArray:c.subviews];
            }
            level = next;
        }
    }
    if (!on || !text || need < 8) return;
    // A scaled font needs more room than TikTok measured with its own: the difference is added to the block's height
    // (-viewHeight below) and TikTok is asked to measure the header again. Worked out only once the block has the height
    // TikTok was last given (its frames show that measure), from what that measure held.
    NSNumber *measured = objc_getAssociatedObject(bio, kBioMeasuredKey);
    if (!measured) return;
    // settled: the block has the height TikTok was given, or (TikTok adds something of its own) the same height for half
    // a second since that measure
    static const void *kSeenKey = &kSeenKey;
    CGFloat H = bio.bounds.size.height, seen = [objc_getAssociatedObject(bio, kSeenKey) doubleValue];
    objc_setAssociatedObject(bio, kSeenKey, @(H), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL settled = fabs(H - measured.doubleValue) < 1.5
                || (CACurrentMediaTime() - [objc_getAssociatedObject(bio, kBioMeasuredAtKey) doubleValue] > 0.5 && fabs(seen - H) < 0.5);
    if (!settled) return;
    CGFloat room = limit - CGRectGetMinY([text convertRect:text.bounds toView:bio]);
    CGFloat used = [objc_getAssociatedObject(bio, kBioUsedKey) doubleValue], extra = [objc_getAssociatedObject(bio, kBioExtraKey) doubleValue];
    CGFloat want = MAX(0, MIN(120, ceil(need - (room - used))));
    if (fabs(want - extra) <= 3) return;
    objc_setAssociatedObject(bio, kBioExtraKey, @(want), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDLog(@"profile bio: text needs %.0f pt, room %.0f (extra in it %.0f): extra %.0f", need, room, used, want);
    CLDAskRemeasure(bio);
}

static const void *kOwnBtnsKey = &kOwnBtnsKey;
static UIView *CLDFindClassIn(UIView *root, NSString *name, int depth);
static void CLDLayoutOwnButtons(UIView *header, UIView *bio) {
    NSArray<CLDOwnButton *> *btns = objc_getAssociatedObject(header, kOwnBtnsKey);
    CGFloat rowH = bio ? [objc_getAssociatedObject(bio, kBioBtnKey) doubleValue] : 0;
    if (rowH <= 0) {
        for (UIView *b in btns) [b removeFromSuperview];
        CLDFitBio(bio ?: CLDFindClassIn(header, @"TTKProfileBIOSectionView", 6));
        return;
    }
    if (!btns) {
        CLDOwnButton *e = [CLDOwnButton new], *sh = [CLDOwnButton new];
        e.primary = YES;
        e.label.text = CLDL(@"Изменить");
        sh.label.text = CLDL(@"Поделиться");
        e.icon.image = [UIImage systemImageNamed:@"pencil"];
        sh.icon.image = [UIImage systemImageNamed:@"square.and.arrow.up"];
        [e addTarget:CLDOwnButtonTarget.class action:@selector(edit:) forControlEvents:UIControlEventTouchUpInside];
        [sh addTarget:CLDOwnButtonTarget.class action:@selector(share:) forControlEvents:UIControlEventTouchUpInside];
        btns = @[e, sh];
        objc_setAssociatedObject(header, kOwnBtnsKey, btns, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // TikTok's bio moves down by the row, its boxes cut back to the room it measured (see CLDFitBio).
    CLDFitBio(bio);
    UIColor *acc = CLDTheme.shared.accentBright;
    CGFloat ab = 0; [acc getHue:NULL saturation:NULL brightness:&ab alpha:NULL];
    // 2.1.15 (owner: «кнопки всё так же не отображаются»): the row lies in the header itself, over the top of the bio
    // block. Inside TikTok's block it went when TikTok put the block aside or made a new one, and the block's own tap
    // took its touches.
    UIView *host = [bio isDescendantOfView:header] ? header : bio;
    CGRect bf = [bio convertRect:bio.bounds toView:host];
    CGFloat W = bf.size.width, gap = 8, x0 = 12, w = (W - x0 * 2 - gap) / 2, y = CGRectGetMinY(bf) + 4, h = rowH - 16;
    for (NSUInteger i = 0; i < btns.count; i++) {
        CLDOwnButton *b = btns[i];
        if (b.superview != host) [host addSubview:b];
        b.hidden = bio.hidden || bio.alpha < 0.01;
        b.frame = CGRectMake(CGRectGetMinX(bf) + x0 + i * (w + gap), y, w, h);
        b.backgroundColor = b.primary ? acc : [acc colorWithAlphaComponent:0.22];
        UIColor *ink = b.primary ? (ab > 0.7 ? [UIColor colorWithWhite:0.08 alpha:1] : UIColor.whiteColor) : UIColor.labelColor;
        b.label.textColor = ink;
        b.icon.tintColor = ink;
        [host bringSubviewToFront:b];
    }
}

static UIView *CLDFindClassIn(UIView *root, NSString *name, int depth) {
    Class c = NSClassFromString(name);
    if (!c) return nil;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < depth && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) { if ([v isKindOfClass:c]) return v; [next addObjectsFromArray:v.subviews]; }
        level = next;
    }
    return nil;
}

static NSUInteger CLDCapsuleCount(NSString *uid) {
    if (!uid) return 0;
    return (CLDSocialRec(uid) ? 1 : 0) + ([CLDRegistry.shared frameIDForUID:uid].length ? 1 : 0) + (CLDTelegramFor(uid) ? 1 : 0);
}

// 2.1.15: whose profile a view is on, from the screen it lies in — the Profile tab is TTKProfileHomeViewController.
// Only a «yes»: your own profile opened from elsewhere may be shown by the other screen.
static BOOL CLDOnOwnProfileScreen(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder)
        if ([r isKindOfClass:UIViewController.class] && [NSStringFromClass(r.class) containsString:@"ProfileHome"]) return YES;
    return NO;
}
// 2.1.23 (owner: «если нету нового вида профиля, сделай рек и рамку как на фото 5»): without the new profile look the
// recommendation and the frame are plates across the profile, under its bio: a soft tinted card with a thin edge of the
// same tone, a title and the words under it (green «Рекомендуемый» with the reason, red «Не рекомендуемый», the frame
// with its own picture). TikTok's bio block is measured with room for them (TTKProfileBIOComponent below). When the
// profile has no bio block to make room in, the recommendation stays a badge (CLDBadgeHook asks CLDPlatedUIDs).
static const void *kBioPlatesKey = &kBioPlatesKey;   // on the bio view: the height of the plates at its foot
NSMutableSet<NSString *> *CLDPlatedUIDs(void) {
    static NSMutableSet<NSString *> *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ set = [NSMutableSet set]; });
    return set;
}
static UIFont *CLDPlateTitleFont(void) { return [CLDTheme.shared bodyFontOfSize:15 weight:UIFontWeightMedium]; }
static UIFont *CLDPlateBodyFont(void) { return [CLDTheme.shared bodyFontOfSize:13 weight:UIFontWeightRegular]; }
static const CGFloat kPlatePadX = 14, kPlatePadY = 11, kPlatePic = 40, kPlateGap = 8, kPlateTop = 10, kPlateBottom = 6;
static NSArray<NSString *> *CLDPlateKinds(NSString *uid) {
    if (!uid.length) return @[];
    NSMutableArray *k = [NSMutableArray array];
    NSDictionary *rec = CLDSocialRec(uid);
    if (rec) [k addObject:CLDSocialRecIsBad(rec) ? @"bad" : @"rec"];
    if ([CLDRegistry.shared frameIDForUID:uid].length) [k addObject:@"frame"];
    return k;
}
static NSString *CLDFrameDisplayNameForUID(NSString *uid) {
    NSDictionary *fi = uid.length ? [CLDRegistry.shared frameInfoForUID:uid] : nil;
    NSString *t = [fi[@"title"] isKindOfClass:NSString.class] ? fi[@"title"] : nil;
    if (t.length && ![t isEqualToString:@"_own"] && ![t isEqualToString:@"_none"]) return t;
    NSString *fid = [fi[@"frame"] isKindOfClass:NSString.class] ? fi[@"frame"] : [CLDRegistry.shared frameIDForUID:uid];
    if ([fid isEqualToString:@"_own"]) return CLDL(@"Своя рамка");
    if ([fid isEqualToString:@"rays"] || !fid.length || [fid isEqualToString:@"_none"]) return CLDL(@"Ангельское свечение");
    return fid;
}
static NSString *CLDPlateTitle(NSString *kind, NSString *uid) {
    if ([kind isEqualToString:@"frame"]) return CLDFrameDisplayNameForUID(uid);
    return [kind isEqualToString:@"bad"] ? CLDL(@"Не рекомендуемый") : CLDL(@"Рекомендуемый");
}
static NSString *CLDPlateBody(NSString *kind, NSString *uid) {
    if ([kind isEqualToString:@"frame"]) return CLDL(@"Рамка аватара MeowTok. Её видят все, у кого стоит мод.");
    NSString *reason = CLDRecReason(CLDSocialRec(uid));
    BOOL bad = [kind isEqualToString:@"bad"];
    if (reason.length)
        return [NSString stringWithFormat:bad ? CLDL(@"Администрация MeowTok отметила этот аккаунт как плохой. Причина: «%@».")
                                              : CLDL(@"Администрация MeowTok отметила этот аккаунт как хороший. Причина: «%@»."), reason];
    return bad ? CLDL(@"Администрация MeowTok отметила этот аккаунт как плохой.") : CLDL(@"Администрация MeowTok отметила этот аккаунт как хороший.");
}
static uint32_t CLDPlateTone(NSString *kind) {
    if ([kind isEqualToString:@"bad"]) return 0xE5484D;
    if ([kind isEqualToString:@"frame"]) return 0xD9A441;
    return 0x2EAD5B;
}
static CGFloat CLDPlateTextX(NSString *kind) { return [kind isEqualToString:@"frame"] ? kPlatePadX + kPlatePic + 12 : kPlatePadX; }
static CGFloat CLDPlateBodyH(NSString *body, CGFloat w) {
    UIFont *f = CLDPlateBodyFont();
    CGFloat h = ceil([body boundingRectWithSize:CGSizeMake(MAX(20, w), CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                                     attributes:@{NSFontAttributeName: f} context:nil].size.height);
    return MIN(h, ceil(f.lineHeight * 4));   // four lines at most
}
static CGFloat CLDPlateHeight(NSString *kind, NSString *uid, CGFloat W) {
    CGFloat tw = W - CLDPlateTextX(kind) - kPlatePadX;
    CGFloat h = kPlatePadY + ceil(CLDPlateTitleFont().lineHeight) + 3 + CLDPlateBodyH(CLDPlateBody(kind, uid), tw) + kPlatePadY;
    if ([kind isEqualToString:@"frame"]) h = MAX(h, kPlatePadY * 2 + kPlatePic);
    return h;
}
static CGFloat CLDPlatesHeight(NSArray<NSString *> *kinds, NSString *uid, CGFloat W) {
    if (!kinds.count || W < 120) return 0;
    CGFloat h = kPlateTop + kPlateBottom + kPlateGap * (kinds.count - 1);
    for (NSString *k in kinds) h += CLDPlateHeight(k, uid, W);
    return h;
}
static UIColor *CLDHexColor(uint32_t c, CGFloat a) {
    return [UIColor colorWithRed:((c >> 16) & 0xFF) / 255.0 green:((c >> 8) & 0xFF) / 255.0 blue:(c & 0xFF) / 255.0 alpha:a];
}

@interface CLDProfilePlate : UIView
@property (nonatomic, copy) NSString *kind, *uid;
@property (nonatomic, strong) UIImageView *pic;
@property (nonatomic, strong) UILabel *title, *body;
@end
@implementation CLDProfilePlate
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.layer.cornerRadius = 16;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1;
        _pic = [UIImageView new];
        _pic.contentMode = UIViewContentModeScaleAspectFit;
        _title = [UILabel new];
        _title.font = CLDPlateTitleFont();
        _title.textColor = UIColor.labelColor;
        _body = [UILabel new];
        _body.font = CLDPlateBodyFont();
        _body.numberOfLines = 4;
        _body.lineBreakMode = NSLineBreakByTruncatingTail;
        for (UIView *v in @[_pic, _title, _body]) [self addSubview:v];
    }
    return self;
}
- (void)fillKind:(NSString *)kind uid:(NSString *)uid {
    self.kind = kind; self.uid = uid;
    uint32_t tone = CLDPlateTone(kind);
    self.backgroundColor = CLDHexColor(tone, 0.16);
    self.layer.borderColor = CLDHexColor(tone, 0.38).CGColor;
    BOOL frame = [kind isEqualToString:@"frame"];
    NSDictionary *fi = frame ? [CLDRegistry.shared frameInfoForUID:uid] : nil;
    _pic.image = frame ? (fi ? CLDCustomFramePreview(fi[@"style"], fi[@"c1"], fi[@"c2"], 60) : CLDAvatarFramePreview(200)) : nil;
    _pic.hidden = !frame || !_pic.image;
    NSString *t = CLDPlateTitle(kind, uid);
    _title.text = frame ? t : [([kind isEqualToString:@"bad"] ? @"⛔ " : @"✅ ") stringByAppendingString:t];
    _body.text = CLDPlateBody(kind, uid);
    _body.textColor = [UIColor.labelColor colorWithAlphaComponent:0.8];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, x = _pic.hidden && ![_kind isEqualToString:@"frame"] ? kPlatePadX : CLDPlateTextX(_kind), tw = W - x - kPlatePadX;
    CGFloat th = ceil(_title.font.lineHeight), bh = CLDPlateBodyH(_body.text ?: @"", tw);
    CGFloat block = th + 3 + bh, y = MAX(kPlatePadY, (self.bounds.size.height - block) / 2);
    _pic.frame = CGRectMake(kPlatePadX, (self.bounds.size.height - kPlatePic) / 2, kPlatePic, kPlatePic);
    _title.frame = CGRectMake(x, y, tw, th);
    _body.frame = CGRectMake(x, y + th + 3, tw, bh);
}
@end

static const void *kPlatesViewsKey = &kPlatesViewsKey;
// Lays the plates into the room at the bio's foot (the old profile look). YES when it did.
static BOOL CLDLayoutPlates(UIView *bioRow, NSString *uid) {
    CGFloat room = [objc_getAssociatedObject(bioRow, kBioPlatesKey) doubleValue];
    NSMutableArray<CLDProfilePlate *> *views = objc_getAssociatedObject(bioRow, kPlatesViewsKey);
    NSArray<NSString *> *kinds = room > 1 ? CLDPlateKinds(uid) : @[];
    if (!views && kinds.count) { views = [NSMutableArray array]; objc_setAssociatedObject(bioRow, kPlatesViewsKey, views, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    while (views.count > kinds.count) { [views.lastObject removeFromSuperview]; [views removeLastObject]; }
    if (!kinds.count) return NO;
    while (views.count < kinds.count) [views addObject:[CLDProfilePlate new]];
    CGFloat W = bioRow.bounds.size.width - 32, y = bioRow.bounds.size.height - room + kPlateTop;
    for (NSUInteger i = 0; i < kinds.count; i++) {
        CLDProfilePlate *p = views[i];
        if (![p.kind isEqualToString:kinds[i]] || ![p.uid isEqualToString:uid] || !p.title.text.length) [p fillKind:kinds[i] uid:uid];
        CGFloat h = CLDPlateHeight(kinds[i], uid, W);
        if (p.superview != bioRow) [bioRow addSubview:p];
        p.frame = CGRectMake(16, y, W, h);
        [bioRow bringSubviewToFront:p];
        y += h + kPlateGap;
    }
    return YES;
}

static void CLDLayoutCapsules(UIView *header) {
    if (!gProfileHeaders) gProfileHeaders = [NSHashTable weakObjectsHashTable];
    if (header) [gProfileHeaders addObject:header];
    UIView *bioRow = CLDFindBioRow(header);
    NSString *freshUID = objc_getAssociatedObject(bioRow, kBioUIDKey) ?: CLDHeaderUID(header);
    if (freshUID.length) {
        objc_setAssociatedObject(header, kHeaderLastUIDKey, freshUID, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    // Keep last known valid UID across momentary nil states during pull-to-refresh!
    NSString *uid = freshUID.length ? freshUID : objc_getAssociatedObject(header, kHeaderLastUIDKey);
    // TikTok measured the block before it knew it was your profile (no room for the buttons): now, on screen, it is known
    // — the block is marked and TikTok is asked to measure again.
    if (bioRow && bioRow.window && [CLDSettings.shared boolForKey:@"feature.m3Profile"] && !objc_getAssociatedObject(bioRow, kBioBtnKey)) {
        NSString *me = [CLDRegistry.shared currentUID];
        if (CLDOnOwnProfileScreen(header) || (uid.length && me.length && [uid isEqualToString:me])) {
            if (!objc_getAssociatedObject(bioRow, kBioMineKey)) CLDLog(@"profile buttons: own profile known only on screen, asking TikTok to measure again");
            objc_setAssociatedObject(bioRow, kBioMineKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDAskRemeasure(bioRow);
        }
    }
    NSMutableArray<NSString *> *kinds = [NSMutableArray array];
    // 2.1.19: without the new profile look «рекомендовано» / «не рекомендовано» is a badge in the badge row (CLDBadgeHook).
    BOOL newLook = [CLDSettings.shared boolForKey:@"feature.m3Profile"];
    if (newLook && uid && CLDSocialRec(uid)) [kinds addObject:CLDSocialRecIsBad(CLDSocialRec(uid)) ? @"bad" : @"rec"];
    // 2.1.12 (owner: «не отображается капсула с названием твоей рамки»): every frame the account wears, not only «rays».
    if (newLook && bioRow) {
        NSArray<UIView *> *oldPlates = objc_getAssociatedObject(bioRow, kPlatesViewsKey);
        if (oldPlates.count) {
            for (UIView *op in oldPlates) [op removeFromSuperview];
            objc_setAssociatedObject(bioRow, kPlatesViewsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    BOOL plated = !newLook && bioRow && CLDLayoutPlates(bioRow, uid);
    if (uid && !plated && [CLDRegistry.shared frameIDForUID:uid].length) [kinds addObject:@"frame"];
    if (uid && CLDTelegramFor(uid)) [kinds addObject:@"tg"];
    NSMutableArray<CLDProfileCapsule *> *caps = objc_getAssociatedObject(header, kCapsulesKey);
    if (!caps) { caps = [NSMutableArray array]; objc_setAssociatedObject(header, kCapsulesKey, caps, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    while (caps.count > kinds.count) { [caps.lastObject removeFromSuperview]; [caps removeLastObject]; }
    // 2.1.14 (owner: «кнопки «Изменить» и «Поделиться» часто пропадают»): they were laid out only after the plates, so a
    // profile with no plate yet (the list of recommendations and frames not loaded) had none.
    @try { CLDLayoutOwnButtons(header, bioRow); } @catch (__unused NSException *e) {}
    static const void *kAdvInsetKey = &kAdvInsetKey;
    if (!kinds.count) {
        UIScrollView *adv = (UIScrollView *)CLDFindClassIn(header, @"TTKProfileAdvancedSectionView", 8);
        if ([adv isKindOfClass:UIScrollView.class]) {
            CGFloat had = [objc_getAssociatedObject(adv, kAdvInsetKey) doubleValue];
            if (had > 0.5) {
                UIEdgeInsets in = adv.contentInset;
                in.left = MAX(0, in.left - had);
                adv.contentInset = in;
                objc_setAssociatedObject(adv, kAdvInsetKey, @(0), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        return;
    }
    while (caps.count < kinds.count) [caps addObject:[CLDProfileCapsule new]];
    UIColor *acc = CLDTheme.shared.accentBright;
    for (NSUInteger i = 0; i < kinds.count; i++) {
        CLDProfileCapsule *c = caps[i];
        c.kind = kinds[i]; c.uid = uid;
        BOOL frame = [kinds[i] isEqualToString:@"frame"];
        // 2.1.13 (owner: «рамка должна показываться не смайликом, а её картинкой»): the frame's own picture, then its name.
        BOOL bad = [kinds[i] isEqualToString:@"bad"];
        if ([kinds[i] isEqualToString:@"tg"]) {
            UIColor *tgBlue = [UIColor colorWithRed:0x2A / 255.0 green:0xAB / 255.0 blue:0xEE / 255.0 alpha:1];
            c.icon.image = [UIImage systemImageNamed:@"paperplane.fill"];
            c.icon.hidden = NO;
            c.icon.tintColor = tgBlue;
            c.label.text = @"Telegram";
            c.label.textColor = UIColor.labelColor;
            c.backgroundColor = [tgBlue colorWithAlphaComponent:0.16];
            continue;
        }
        NSDictionary *fdef = frame ? [CLDRegistry.shared frameInfoForUID:uid] : nil;
        UIImage *pic = frame
            ? (fdef ? CLDCustomFramePreview(fdef[@"style"], fdef[@"c1"], fdef[@"c2"], 44) : CLDAvatarFramePreview(200))
            : [UIImage systemImageNamed:bad ? @"minus.circle.fill" : @"checkmark.seal.fill"];
        c.icon.image = pic;
        c.icon.hidden = pic == nil;
        c.icon.tintColor = bad ? UIColor.systemRedColor : acc;
        NSString *frameName = frame ? CLDFrameDisplayNameForUID(uid) : @"";
        c.label.text = frame ? (pic ? frameName : [@"🖼 " stringByAppendingString:frameName])
                     : bad ? CLDL(@"Не рекомендовано") : (pic ? CLDL(@"Рекомендовано") : CLDL(@"✅ Рекомендовано"));
        c.label.textColor = UIColor.labelColor;
        // Material 3 tonal chips: one surface, a breath of the accent (red for «не рекомендовано»); the icon tells them apart
        c.backgroundColor = bad ? [UIColor.systemRedColor colorWithAlphaComponent:0.16] : [acc colorWithAlphaComponent:0.16];
    }
    // 2.1.13 (owner: «новый вид профиля как у эталон, прям такой же»): the mod's plates are chips at the START of TikTok's
    // own row of chips (TTKProfileAdvancedSectionView: «TikTok Studio» …), inside the bio card. TikTok's chips move right
    // by their room (the list's left inset), so nothing overlaps and no height is needed.
    if ([CLDSettings.shared boolForKey:@"feature.m3Profile"]) {
        UIScrollView *adv = (UIScrollView *)CLDFindClassIn(header, @"TTKProfileAdvancedSectionView", 8);
        if ([adv isKindOfClass:UIScrollView.class] && !adv.hidden && adv.bounds.size.height >= 24) {
            CGFloat h = MIN(28, adv.bounds.size.height - 4), y = (adv.bounds.size.height - h) / 2, x = 16, gap = 8;
            NSMutableArray<CLDProfileCapsule *> *placed = [NSMutableArray array];
            for (CLDProfileCapsule *c in caps) {
                c.label.font = [CLDTheme.shared bodyFontOfSize:13 weight:UIFontWeightMedium];
                c.bounds = CGRectMake(0, 0, 100, h);
                CGFloat w = MIN(220, [c fitWidth]);
                if (c.superview != adv) [adv addSubview:c];
                c.bounds = CGRectMake(0, 0, w, h);
                [placed addObject:c];
                x += w + gap;
            }
            CGFloat room = placed.count ? x - 16 : 0;
            CGFloat had = [objc_getAssociatedObject(adv, kAdvInsetKey) doubleValue];
            // Also re-apply when TikTok pull-to-refresh resets adv.contentInset.left back to 0 while had == room!
            if (fabs(room - had) > 0.5 || (room > 0.5 && adv.contentInset.left < room - 0.5)) {
                UIEdgeInsets in = adv.contentInset;
                CGFloat base = (in.left >= had - 0.5) ? MAX(0, in.left - had) : in.left;
                in.left = base + room;
                adv.contentInset = in;
                if (adv.contentOffset.x <= 0) adv.contentOffset = CGPointMake(-in.left, adv.contentOffset.y);
                objc_setAssociatedObject(adv, kAdvInsetKey, @(room), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            } else if (room > 0.5 && fabs(adv.contentOffset.x) < 1.0 && !adv.isTracking && !adv.isDragging && !adv.isDecelerating) {
                adv.contentOffset = CGPointMake(-adv.contentInset.left, adv.contentOffset.y);
            }
            // in the list's content space: left of TikTok's first chip, which now starts after them
            CGFloat cx = 16 - room;
            for (CLDProfileCapsule *c in placed) { c.frame = CGRectMake(cx, y, c.bounds.size.width, h); cx += c.bounds.size.width + gap; [adv bringSubviewToFront:c]; }
            return;
        }
    }
    CGFloat bioGap = [objc_getAssociatedObject(bioRow, kBioGapKey) doubleValue];
    if (newLook && bioRow && [objc_getAssociatedObject(bioRow, kBioRowKey) doubleValue] > bioGap + 1) {
        CGFloat bh = 28, bx = 16, by = bioRow.bounds.size.height - bioGap - kCapRowH + (kCapRowH - bh) / 2, bend = bioRow.bounds.size.width - 16;
        for (CLDProfileCapsule *c in caps) {
            c.label.font = [CLDTheme.shared bodyFontOfSize:13 weight:UIFontWeightMedium];
            c.bounds = CGRectMake(0, 0, 100, bh);
            CGFloat w = MIN([c fitWidth], bend - bx);
            if (w < 36) { [c removeFromSuperview]; continue; }
            if (c.superview != bioRow) [bioRow addSubview:c];
            c.frame = CGRectMake(bx, by, w, bh);
            [bioRow bringSubviewToFront:c];
            bx += w + 8;
        }
        return;
    }
    // a) the own profile's pill row («TikTok Studio» …)
    UIView *studio = CLDFindLabel(header, ^BOOL(NSString *t) { return [t containsString:@"TikTok Studio"]; }, 12);
    UIView *pill = nil;
    for (UIView *v = studio; v && v != header; v = v.superview) {
        CGFloat h = v.bounds.size.height;
        if (h >= 26 && h <= 48 && v.bounds.size.width > studio.bounds.size.width + 10) { pill = v; break; }
    }
    UIView *row = pill.superview;
    CGFloat x = 0, midY = 0, h = 34, endX = 0;
    BOOL compact = NO;   // the nickname line of TikTok's own header: an emoji-only chip when the words do not fit
    if (pill && row) {
        CGRect pf = pill.frame;
        x = CGRectGetMaxX(pf) + 8; midY = CGRectGetMidY(pf); h = MIN(pf.size.height, 36);
        endX = row.bounds.size.width - 8;
        for (UIView *s in row.subviews) {   // TikTok's own pills after Studio come first
            if (s == pill || s.hidden || [s isKindOfClass:CLDProfileCapsule.class]) continue;
            if (fabs(CGRectGetMidY(s.frame) - midY) < 6 && CGRectGetMinX(s.frame) >= CGRectGetMaxX(pf) - 1) x = MAX(x, CGRectGetMaxX(s.frame) + 8);
        }
    } else {
        // b) the @handle line, after everything already on it
        UIView *handle = CLDFindLabel(header, ^BOOL(NSString *t) { return [t hasPrefix:@"@"]; }, 10);
        // c) 2.1.7 (owner: «сделай, чтобы даже без нового вида профиля «рекомендовано» отображалось»): TikTok's own
        // header has no @handle line (the handle is in the top bar), so the capsule had nowhere to go. Then it goes
        // after the nickname: the header label whose text is this user's nickname (TikTok may cut it with «…»).
        if (!handle) {
            NSString *nick = CLDHeaderNick(header);
            if (nick.length)
                handle = CLDFindLabel(header, ^BOOL(NSString *t) {
                    NSString *x = [t stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" \n▼▾…."]];
                    return x.length >= MIN((NSUInteger)3, nick.length) && ([x isEqualToString:nick] || [nick hasPrefix:x] || [x hasPrefix:nick]);
                }, 12);
            compact = handle != nil;
        }
        row = handle.superview;
        while (row.superview && row.superview != header && row.bounds.size.width < 200) row = row.superview;
        if (!handle || !row) { for (UIView *c in caps) [c removeFromSuperview]; return; }
        CGRect hf = [handle convertRect:handle.bounds toView:row];
        if (compact && [handle isKindOfClass:UILabel.class]) {
            // The nickname label is often as wide as the header with its text centred: the capsule goes after the
            // text itself, not after the label's frame.
            UILabel *l = (UILabel *)handle;
            CGFloat tw = MIN(hf.size.width, ceil([l sizeThatFits:CGSizeMake(CGFLOAT_MAX, hf.size.height)].width));
            CGFloat x0 = l.textAlignment == NSTextAlignmentCenter ? CGRectGetMinX(hf) + (hf.size.width - tw) / 2
                       : l.textAlignment == NSTextAlignmentRight ? CGRectGetMaxX(hf) - tw : CGRectGetMinX(hf);
            hf = CGRectMake(x0, hf.origin.y, tw, hf.size.height);
        }
        midY = CGRectGetMidY(hf); h = 24;
        x = CGRectGetMaxX(hf) + 6;
        for (UIView *s in row.subviews) {
            if (s.hidden || [s isKindOfClass:CLDProfileCapsule.class]) continue;
            if (compact && (s == handle || [handle isDescendantOfView:s])) continue;   // the nickname's own (wide) box
            if (fabs(CGRectGetMidY(s.frame) - midY) < 9 && CGRectGetMinX(s.frame) >= CGRectGetMinX(hf)) x = MAX(x, CGRectGetMaxX(s.frame) + 6);
        }
        endX = row.bounds.size.width - 6;
        // Never overlap the profile avatar on the right (new profile layout puts avatar right of @handle)
        UIView *avView = CLDFindClassIn(header, @"TTKProfileAvatarContainerView", 10);
        if (avView && !avView.hidden) {
            CGRect af = [avView convertRect:avView.bounds toView:row];
            if (CGRectGetMinY(af) <= midY + 14 && CGRectGetMaxY(af) >= midY - 14 && CGRectGetMinX(af) > CGRectGetMaxX(hf)) {
                endX = MIN(endX, CGRectGetMinX(af) - 8);
            }
        }
        // 2.1.12 + 1.3.29: the mod's badge row on this line comes first — check live CLDBadgeView AND reserve
        // expected badge width if CLDBadgeView hasn't finished laying out yet so capsules NEVER overlap badges!
        BOOL foundLiveBadges = NO;
        Class bv = NSClassFromString(@"CLDBadgeView");
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:header];
        for (int n = 0; q.count && n < 400 && bv; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if ([v isKindOfClass:bv] && !v.hidden && v.alpha > 0.05 && v.bounds.size.width > 4) {
                CGRect bf = [v convertRect:v.bounds toView:row];
                if (fabs(CGRectGetMidY(bf) - midY) < 16) {
                    x = MAX(x, CGRectGetMaxX(bf) + 6);
                    foundLiveBadges = YES;
                }
                continue;
            }
            [q addObjectsFromArray:v.subviews];
        }
        if (!foundLiveBadges && uid.length) {
            NSUInteger bCount = [CLDRegistry.shared styleForUID:uid].badges.count;
            if (bCount > 0) {
                CGFloat estW = MIN(112.0, bCount * 22.0 + 4.0);
                x = MAX(x, CGRectGetMaxX(hf) + 6 + estW + 6);
            }
        }
        compact = YES;   // if full text doesn't fit after badges before avatar, show clean icon pill instead of disappearing!
    }
    for (CLDProfileCapsule *c in caps) {
        c.label.font = [CLDTheme.shared bodyFontOfSize:h >= 30 ? 14 : 12 weight:UIFontWeightSemibold];
        CGFloat w = [c fitWidth];
        if (compact && x + w > endX) {   // only the icon (or the emoji), the words open on a tap as before
            BOOL pic = c.icon.image && !c.icon.hidden;
            c.label.text = pic ? @"" : ([c.kind isEqualToString:@"rec"] ? @"✅" : [c.kind isEqualToString:@"bad"] ? @"⛔" : @"😇");
            c.bounds = CGRectMake(0, 0, 100, h);
            w = [c fitWidth];
        }
        if (x + w > endX) { [c removeFromSuperview]; continue; }   // no room on this line: never over TikTok's own
        if (c.superview != row) [row addSubview:c];
        c.frame = CGRectMake(x, round(midY - h / 2), w, h);
        [row bringSubviewToFront:c];
        x += w + 6;
    }
}

static void CLDLayoutPlate(UIView *header) {
    @try { CLDLayoutCapsules(header); } @catch (__unused NSException *e) {}
    NSDictionary *rec = CLDSocialRec(CLDHeaderUID(header));
    // TikTok never measured the header through -viewHeight (47.6+): the @handle line instead.
    if (!objc_getAssociatedObject(header, kPlateHKey)) {
        // 0.71: it is a chip in the badge row now (CLDBadgeHook, CLDStyleWithRec).
        [(UIView *)objc_getAssociatedObject(header, kPlateKey) removeFromSuperview];
        [(UIView *)objc_getAssociatedObject(header, kChipKey) removeFromSuperview];
        return;
    }
    CLDRecPlate *plate = objc_getAssociatedObject(header, kPlateKey);
    NSArray<UIView *> *kids = [header.subviews filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(UIView *v, __unused id b) {
        return ![v isKindOfClass:CLDRecPlate.class];
    }]];
    CGFloat h = CLDRecHeight(rec, header.bounds.size.width);
    UIView *top = kids.firstObject;
    // Draw only when TikTok's height already has the plate in it (0.49, owner's photo: on another
    // user's profile the height was taken before the user was known, so the plate and the moved
    // buttons fell over the tabs and the grid). Otherwise ask TikTok to measure again.
    CGFloat counted = [objc_getAssociatedObject(header, kPlateHKey) doubleValue];
    static const void *kAskKey = &kAskKey;
    NSInteger asked = [objc_getAssociatedObject(header, kAskKey) integerValue];
    if (h && fabs(counted - h) > 0.5) {
        h = 0;
        if (asked >= 3) goto noPlate;   // TikTok does not measure again here: no plate rather than overlap
        objc_setAssociatedObject(header, kAskKey, @(asked + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SEL upd = NSSelectorFromString(@"setUpdateHeightIfNeed");
        @try { [header setValue:@YES forKey:@"needUpdateHeight"]; } @catch (__unused NSException *e) {}
        if ([header respondsToSelector:upd]) ((void (*)(id, SEL))objc_msgSend)(header, upd);
        dispatch_async(dispatch_get_main_queue(), ^{ [header.superview setNeedsLayout]; [header setNeedsLayout]; });
    } else if (h) objc_setAssociatedObject(header, kAskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
noPlate:
    if (!h || !top) {
        [plate removeFromSuperview];
        for (UIView *v in kids) if (v.transform.ty != 0) v.transform = CGAffineTransformIdentity;
        return;
    }
    if (!plate) {
        plate = [CLDRecPlate new];
        objc_setAssociatedObject(header, kPlateKey, plate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (plate.superview != header) [header addSubview:plate];
    [plate fill:rec];
    CGFloat y = CGRectGetMaxY(top.frame) + 4;
    plate.maxW = header.bounds.size.width - 32;
    plate.frame = CGRectMake(16, y, [plate fitWidth], kRecH);
    // Every block below the counters moves down by the plate.
    for (UIView *v in kids) {
        if (v == top) continue;
        CGAffineTransform t = CGRectGetMinY(v.frame) - v.transform.ty >= CGRectGetMaxY(top.frame) - 1
            ? CGAffineTransformMakeTranslation(0, h) : CGAffineTransformIdentity;
        if (!CGAffineTransformEqualToTransform(v.transform, t)) v.transform = t;
    }
}

static const void *kCompRowsKey = &kCompRowsKey;   // on the bio component: the mod's rows in its height
static BOOL gInBioMeasure;
%group BioRow
%hook TTKProfileBIOComponent
// TikTok's header adds up its blocks' -height: the mod's rows go in there (not while the block measures itself).
- (double)height {
    double h = %orig;
    if (gInBioMeasure || h <= 0) return h;
    return h + [objc_getAssociatedObject(self, kCompRowsKey) doubleValue];
}
- (double)viewHeight {
    BOOL was = gInBioMeasure;
    gInBioMeasure = YES;
    double h = %orig;
    gInBioMeasure = was;
    @try {
        SEL g = NSSelectorFromString(@"getView");
        id me = (id)self;
        UIView *v = [me respondsToSelector:g] ? ((id (*)(id, SEL))objc_msgSend)(me, g) : nil;
        if (![v isKindOfClass:UIView.class]) return h;
        BOOL look = [CLDSettings.shared boolForKey:@"feature.m3Profile"] && h > 4;
        // 2.1.13 (owner's dump: the buttons vanished while the bio stayed moved down, over «TikTok Studio»): whose profile
        // it is came from the view, which is not on screen yet when TikTok measures — it often said «not yours». TikTok's
        // own page context knows it then already.
        id ctx = CLDKV(me, @"profileContext");
        id pageUser = CLDKV(ctx, @"currentPageUser");
        NSString *uid = pageUser ? [CLDRegistry.shared uidFromUser:pageUser] : nil;
        if (!uid.length) uid = CLDHeaderUID(v);
        id isCur = CLDKV(ctx, @"isCurrentUser");
        BOOL mine = look && ([isCur respondsToSelector:@selector(boolValue)] ? [isCur boolValue]
                                                                              : (uid.length && [uid isEqualToString:[CLDRegistry.shared currentUID]]));
        // 2.1.15: what the screen showed it (once on screen) or the Profile tab's own screen says «yours» too
        if (look && !mine && ([objc_getAssociatedObject(v, kBioMineKey) boolValue] || CLDOnOwnProfileScreen(v))) mine = YES;
        // Your own profile has TikTok's chip row («TikTok Studio»): the plates go there (no room needed). Anyone else's: a
        // row at the bio's foot.
        BOOL caps = look && !mine && CLDCapsuleCount(uid) > 0;
        objc_setAssociatedObject(v, kBioUIDKey, uid, OBJC_ASSOCIATION_COPY_NONATOMIC);
        // 2.1.23: the old look's plates (recommendation, frame) at the bio's foot
        BOOL oldLook = ![CLDSettings.shared boolForKey:@"feature.m3Profile"] && h > 4;
        CGFloat plateW = (v.bounds.size.width > 100 ? v.bounds.size.width : UIScreen.mainScreen.bounds.size.width) - 32;
        CGFloat plates = oldLook ? CLDPlatesHeight(CLDPlateKinds(uid), uid, plateW) : 0;
        objc_setAssociatedObject(v, kBioPlatesKey, plates > 0 ? @(plates) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (plates > 0 && CLDSocialRec(uid) && ![CLDPlatedUIDs() containsObject:uid]) {
            [CLDPlatedUIDs() addObject:uid];   // the recommendation is a plate here now: the profile's badge row drops it
            dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil]; });
        } else if (plates <= 0 && uid.length && [CLDPlatedUIDs() containsObject:uid]) {
            [CLDPlatedUIDs() removeObject:uid];   // no bio plates room anymore: let the classic badge row show rec again
            dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil]; });
        }
        CGFloat gap = look ? kBioGapH : 0, foot = (caps ? kCapRowH : 0) + gap + plates;
        objc_setAssociatedObject(v, kBioRowKey, foot > 0 ? @(foot) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioGapKey, gap > 0 ? @(gap) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioBtnKey, mine ? @(kBtnRowH) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        h += foot;
        if (mine) h += kBtnRowH;
        // 2.1.14: the room a scaled font needs on top of TikTok's measure (CLDFitBio)
        CGFloat extra = foot > 0 || mine ? [objc_getAssociatedObject(v, kBioExtraKey) doubleValue] : 0;
        if (!(foot > 0 || mine)) objc_setAssociatedObject(v, kBioExtraKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        h += extra;
        objc_setAssociatedObject(me, kCompRowsKey, @(foot + (mine ? kBtnRowH : 0) + extra), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioUsedKey, @(extra), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioMeasuredKey, @(h), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioMeasuredAtKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *e) {}
    return h;
}
%end
// 2.1.14: TikTok lays its bio out again by itself (a translation arriving, «…ещё»): the room for the mod's rows is kept.
%hook TTKProfileBIOSectionView
- (void)layoutSubviews {
    %orig;
    @try { CLDFitBio((UIView *)self); } @catch (__unused NSException *e) {}
}
%end
%end

%hook TTKProfileHeaderView
- (double)viewHeight {
    double h = %orig;
    @try {
        UIView *v = (UIView *)self;
        CGFloat add = 0;   // 2.1.4: capsules sit on existing lines — no extra height
        (void)v;
        objc_setAssociatedObject(self, kPlateHKey, @(add), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        h += add;
    } @catch (__unused NSException *e) {}
    return h;
}
- (void)layoutSubviews {
    %orig;
    @try { CLDLayoutPlate((UIView *)self); } @catch (__unused NSException *e) {}
    // Coalesced post-refresh pass: catches async pull-to-refresh & late CLDBadgeView layout!
    static const void *kRelayoutPendingKey = &kRelayoutPendingKey;
    if (![objc_getAssociatedObject(self, kRelayoutPendingKey) boolValue]) {
        objc_setAssociatedObject(self, kRelayoutPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *wh = (UIView *)self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *h = wh;
            if (!h) return;
            objc_setAssociatedObject(h, kRelayoutPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (h.window) @try { CLDLayoutPlate(h); } @catch (__unused NSException *e) {}
        });
    }
}
%end

static void CLDRelayoutAllProfileHeaders(void) {
    for (UIView *h in gProfileHeaders.allObjects) {
        if (h.window) @try { CLDLayoutPlate(h); } @catch (__unused NSException *e) {}
    }
}

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    Class bio = objc_getClass("TTKProfileBIOComponent");
    Method vh = bio ? class_getInstanceMethod(bio, @selector(viewHeight)) : NULL;
    char rt[4] = {0};
    if (vh) method_getReturnType(vh, rt, sizeof rt);
    if (vh && rt[0] == 'd') %init(BioRow);
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    void (^refresh)(NSNotification *) = ^(__unused NSNotification *n) { CLDRelayoutAllProfileHeaders(); };
    [nc addObserverForName:@"CLDSocialChanged" object:nil queue:NSOperationQueue.mainQueue usingBlock:refresh];
    [nc addObserverForName:CLDRegistryNamesChangedNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:refresh];
    [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:refresh];
}
