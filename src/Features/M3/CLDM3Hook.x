// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Material 3 look for TikTok's own chrome (both toggles in «Оформление», read at launch).
//
// Tab bar (feature.m3TabBar): drawn by the mod over TikTok's TTKTabBar, after the
// reference design — a floating capsule; the selected tab grows into a tonal pill with
// its icon and title, the others are icons only; "+" sits in its own light rounded
// square; the profile tab shows the account's avatar in the chosen avatar shape. Colours
// are tonal shades of the accent. TikTok's buttons stay in place (only made invisible):
// a tap on ours runs TikTok's own button action, titles and unread counts are read from
// them, and the bar's visibility (hidden in comments, full screen…) is TikTok's, since
// the capsule lives inside TTKTabBar.
//
// Profile (feature.m3Profile): the following / followers / likes counters sit on one
// rounded accent-tinted plate.
//
// VERIFY ON DEVICE: TTKTabBarButton.onTouchUpInside: as the tap entry point; tab roles are
// recognised from TikTok's (localised) titles.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <CoreImage/CoreImage.h>
#import <AVFoundation/AVFoundation.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"
#import "CLDShapes.h"
#import "CLDRegistry.h"
#import "CLDLogger.h"

static BOOL gTabBar = NO, gProfile = NO;
UIColor *CLDAdaptiveColor(void);
extern NSString * const CLDAdaptiveDidChangeNotification;
extern const NSTimeInterval CLDAdaptiveFlowDuration;
// «Адаптивный интерфейс» (0.83): the capsule in the resting video's colour, deep and readable.
static UIColor *CLDAdaptiveTone(CGFloat bright, CGFloat alpha) {
    UIColor *c = CLDAdaptiveColor();
    if (!c) return nil;
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [c getHue:&h saturation:&s brightness:&b alpha:&a];
    return [UIColor colorWithHue:h saturation:MIN(1, s * 0.85) brightness:bright alpha:alpha];
}


static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

#pragma mark - tab bar: colours

static CGFloat CLDAccentHue(void) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [CLDTheme.shared.accentBright getHue:&h saturation:&s brightness:&b alpha:&a];
    return h;
}
// A grey accent gives grey tones (its hue means nothing).
static UIColor *CLDTone(CGFloat s, CGFloat b) {
    CGFloat h = 0, sat = 0, br = 0, a = 1;
    [CLDTheme.shared.accentBright getHue:&h saturation:&sat brightness:&br alpha:&a];
    return [UIColor colorWithHue:h saturation:sat < 0.08 ? 0 : s brightness:b alpha:1];
}

#pragma mark - tab bar: TikTok's side

static const void *kUnreadKey = &kUnreadKey;   // on a TikTok tab button: @[show, count]

// 2.1.8: unread messages over all chats (TikTok's inbox data manager), at most once a second.
static NSInteger CLDInboxUnreadCount(void) {
    static NSInteger cached; static CFTimeInterval at;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - at < 1.0) return cached;
    at = now;
    NSInteger sum = 0;
    @try {
        Class m = NSClassFromString(@"AWEIMInboxDataManager");
        SEL shared = NSSelectorFromString(@"sharedInstance");
        id inbox = [m respondsToSelector:shared] ? ((id (*)(id, SEL))objc_msgSend)(m, shared) : nil;
        SEL all = NSSelectorFromString(@"getAllChatModels");
        NSArray *chats = [inbox respondsToSelector:all] ? ((id (*)(id, SEL))objc_msgSend)(inbox, all) : nil;
        if ([chats isKindOfClass:NSArray.class]) for (id c in chats) {
            NSInteger n = 0;
            for (NSString *k in @[@"unreadCount", @"unreadMessageCount", @"badgeCount"]) {
                if (![c respondsToSelector:NSSelectorFromString(k)]) continue;
                id v = [c valueForKey:k];
                if ([v respondsToSelector:@selector(integerValue)]) { n = [v integerValue]; break; }
            }
            if (n <= 0) {
                id conv = [c respondsToSelector:NSSelectorFromString(@"conversation")] ? [c valueForKey:@"conversation"] : nil;
                id v = [conv respondsToSelector:NSSelectorFromString(@"unreadCount")] ? [conv valueForKey:@"unreadCount"] : nil;
                if ([v respondsToSelector:@selector(integerValue)]) n = [v integerValue];
            }
            BOOL muted = [c respondsToSelector:NSSelectorFromString(@"mute")] && [[c valueForKey:@"mute"] boolValue];
            if (n > 0 && n < 100000 && !muted) sum += n;
        }
    } @catch (__unused NSException *e) {}
    cached = sum;
    return sum;
}
static const void *kBarKey = &kBarKey;         // on TTKTabBar: our capsule
static const void *kGhostKey = &kGhostKey;     // on TikTok's "+": kept tappable, drawn by us
static const void *kGhostXKey = &kGhostXKey;   // its x in TikTok's own layout (0.73)
static const void *kGhostSetKey = &kGhostSetKey; // the frame the mod gave it last

// 0.73 (owner's video: with «+» hidden the bar jumped — «+» popped up, «Друзья» vanished): the bar's
// buttons are matched to the capsule's items by x, and the hidden «+» sat at x 0 — first in line,
// every tab one slot off. Its x is TikTok's own one (remembered before the mod moves it).
static void CLDMoveGhost(UIView *b, CGRect r) {
    NSValue *set = objc_getAssociatedObject(b, kGhostSetKey);
    if (!set || !CGRectEqualToRect(set.CGRectValue, b.frame))   // TikTok laid it out since: that is its place
        objc_setAssociatedObject(b, kGhostXKey, @(b.frame.origin.x), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!CGRectEqualToRect(b.frame, r)) b.frame = r;
    objc_setAssociatedObject(b, kGhostSetKey, [NSValue valueWithCGRect:r], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static CGFloat CLDTikTokX(UIView *v) {
    NSNumber *x = objc_getAssociatedObject(v, kGhostXKey);
    return x ? x.doubleValue : v.frame.origin.x;
}

static NSArray<UIView *> *CLDTabButtons(UIView *bar) {
    NSArray *b = CLDKV(bar, @"buttons");
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    if ([b isKindOfClass:NSArray.class]) for (id v in b) if ([v isKindOfClass:UIView.class]) [out addObject:v];
    // 2.1.6 (owner: «иногда в нижнем таббаре плюс меняется местами с «Входящие»»): the «+» is moved by the mod, and the
    // x remembered for it could go stale — sorted by x it then landed after Inbox. TikTok's own list is in tab order:
    // it is taken as it is whenever the tabs other than «+» agree with it on screen.
    if (out.count >= 3) {
        BOOL ordered = YES;
        CGFloat lastX = -CGFLOAT_MAX;
        for (UIView *v in out) {
            if (objc_getAssociatedObject(v, kGhostKey) || [NSStringFromClass(v.class) containsString:@"Plus"]) continue;
            if (v.frame.origin.x < lastX - 0.5) { ordered = NO; break; }
            lastX = v.frame.origin.x;
        }
        if (ordered) return out;
    }
    if (!out.count) {
        for (UIView *v in bar.subviews) {
            NSString *n = NSStringFromClass(v.class);
            if ([n containsString:@"TabBarButton"] || [n containsString:@"TabBarPlusButton"]) [out addObject:v];
        }
    }
    [out sortUsingComparator:^NSComparisonResult(UIView *a, UIView *c) {
        CGFloat ax = CLDTikTokX(a), cx = CLDTikTokX(c);
        return ax < cx ? NSOrderedAscending : ax > cx ? NSOrderedDescending : NSOrderedSame;
    }];
    return out;
}

static NSString *CLDTabTitle(UIView *btn) {
    id l = CLDKV(CLDKV(btn, @"contentView"), @"textLabel");
    NSString *t = [l isKindOfClass:UILabel.class] ? ((UILabel *)l).text : nil;
    if (!t.length && [btn isKindOfClass:UIButton.class]) t = ((UIButton *)btn).titleLabel.text;
    return [t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

static BOOL CLDIsPlus(UIView *btn, NSString *title) {
    return [NSStringFromClass(btn.class) containsString:@"Plus"] || (!title.length && CLDKV(btn, @"type") && [CLDKV(btn, @"type") integerValue] == 2);
}

static UITabBarController *CLDTabController(UIView *bar) {
    id d = [bar isKindOfClass:UITabBar.class] ? ((UITabBar *)bar).delegate : nil;
    if ([d isKindOfClass:UITabBarController.class]) return d;
    for (UIResponder *r = bar.nextResponder; r; r = r.nextResponder)
        if ([r isKindOfClass:UITabBarController.class]) return (UITabBarController *)r;
    UIViewController *root = bar.window.rootViewController;
    return [root isKindOfClass:UITabBarController.class] ? (UITabBarController *)root : nil;
}

// 0 home, 1 friends / following, 2 inbox, 3 profile, 4 shop, 5 explore, -1 unknown.
#import "CLDTabGlyphs.h"
// 2.1.24: an SVG path (the commands Material Symbols use: M L H V C S Q T Z, either case) traced into a template picture.
static UIImage *CLDSVGImage(const char *d, CGFloat size) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"%p|%.1f", d, size];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    UIBezierPath *p = [UIBezierPath bezierPath];
    p.usesEvenOddFillRule = NO;
    __block const char *c = d;
    char cmd = 0, last = 0;
    CGFloat x = 0, y = 0, sx = 0, sy = 0, qx = 0, qy = 0, cx2 = 0, cy2 = 0, k = size / 960.0;
    CGPoint (^pt)(CGFloat, CGFloat) = ^CGPoint(CGFloat px, CGFloat py) { return CGPointMake(px * k, (py + 960) * k); };
    BOOL (^num)(CGFloat *) = ^BOOL(CGFloat *out) {
        while (*c == ' ' || *c == ',') c++;
        if (!(*c == '-' || *c == '+' || *c == '.' || (*c >= '0' && *c <= '9'))) return NO;
        char *end = NULL;
        // a second dot starts the next number («5.5.5» is 5.5 and .5): strtod stops there by itself
        double v = strtod(c, &end);
        if (end == c) return NO;
        c = end; *out = (CGFloat)v;
        return YES;
    };
    while (*c) {
        while (*c == ' ' || *c == ',') c++;
        if (!*c) break;
        if ((*c >= 'A' && *c <= 'Z') || (*c >= 'a' && *c <= 'z')) { cmd = *c++; }
        else if (!cmd) break;
        BOOL rel = cmd >= 'a';
        char C = rel ? cmd - 32 : cmd;
        CGFloat a1, a2, a3, a4, a5, a6;
        if (C == 'Z') { [p closePath]; x = sx; y = sy; last = 'Z'; continue; }
        if (C == 'M' || C == 'L' || C == 'T') {
            if (!num(&a1) || !num(&a2)) break;
            if (rel) { a1 += x; a2 += y; }
            if (C == 'M') { [p moveToPoint:pt(a1, a2)]; sx = a1; sy = a2; cmd = rel ? 'l' : 'L'; }
            else if (C == 'L') [p addLineToPoint:pt(a1, a2)];
            else {
                if (last == 'Q' || last == 'T') { qx = 2 * x - qx; qy = 2 * y - qy; } else { qx = x; qy = y; }
                [p addQuadCurveToPoint:pt(a1, a2) controlPoint:pt(qx, qy)];
            }
            x = a1; y = a2; last = C == 'M' ? 'L' : C;
        } else if (C == 'H' || C == 'V') {
            if (!num(&a1)) break;
            if (C == 'H') x = rel ? x + a1 : a1; else y = rel ? y + a1 : a1;
            [p addLineToPoint:pt(x, y)];
            last = C;
        } else if (C == 'Q') {
            if (!num(&a1) || !num(&a2) || !num(&a3) || !num(&a4)) break;
            if (rel) { a1 += x; a2 += y; a3 += x; a4 += y; }
            [p addQuadCurveToPoint:pt(a3, a4) controlPoint:pt(a1, a2)];
            qx = a1; qy = a2; x = a3; y = a4; last = 'Q';
        } else if (C == 'C' || C == 'S') {
            if (C == 'C') { if (!num(&a1) || !num(&a2)) break; }
            if (!num(&a3) || !num(&a4) || !num(&a5) || !num(&a6)) break;
            if (C == 'S') {
                if (last == 'C' || last == 'S') { a1 = 2 * x - cx2; a2 = 2 * y - cy2; } else { a1 = x; a2 = y; }
                if (rel) { a3 += x; a4 += y; a5 += x; a6 += y; }
            } else if (rel) { a1 += x; a2 += y; a3 += x; a4 += y; a5 += x; a6 += y; }
            [p addCurveToPoint:pt(a5, a6) controlPoint1:pt(a1, a2) controlPoint2:pt(a3, a4)];
            cx2 = a3; cy2 = a4; x = a5; y = a6; last = C;
        } else { c++; }   // a command these icons never use
    }
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *rc) {
        [UIColor.blackColor setFill];
        [p fill];
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (img) [cache setObject:img forKey:key];
    return img;
}
// The reference's tab icons for home / friends / inbox / profile (filled when the tab is open); nil for the others.
static UIImage *CLDTabGlyph(NSInteger role, BOOL on, CGFloat size) {
    const char *on4[4] = { kTabHomeOn, kTabFriendsOn, kTabInboxOn, kTabProfileOn };
    const char *off4[4] = { kTabHomeOff, kTabFriendsOff, kTabInboxOff, kTabProfileOff };
    if (role < 0 || role > 3) return nil;
    return CLDSVGImage(on ? on4[role] : off4[role], size);
}

static NSInteger CLDTabRole(NSString *t) {
    NSString *s = t.lowercaseString;
    NSArray *keys = @[@[@"глав", @"home"], @[@"друз", @"friend", @"подпис", @"follow"], @[@"вход", @"inbox"],
                      @[@"проф", @"profile", @"я"], @[@"магаз", @"shop"], @[@"интерес", @"explore", @"обзор"]];
    for (NSUInteger i = 0; i < keys.count; i++)
        for (NSString *k in keys[i])
            if ([s isEqualToString:k] || ([k length] > 1 && [s hasPrefix:k])) return (NSInteger)i;
    return -1;
}

// "+" (AWETabBarPlusButton) is wired by target–action from outside, not through its own
// onTouchUpInside:, which does nothing for it — so its control actions are sent first.
static void CLDPlusTap(UIView *btn) {
    UIControl *c = [btn isKindOfClass:UIControl.class] ? (UIControl *)btn : nil;
    static int logged = 0;
    if (logged++ < 3) {
        NSMutableArray *acts = [NSMutableArray array];
        for (id t in c.allTargets)
            [acts addObject:[NSString stringWithFormat:@"%@:%@", NSStringFromClass([t class]),
                             [[c actionsForTarget:t forControlEvent:UIControlEventTouchUpInside] componentsJoinedByString:@","]]];
        CLDLog(@"m3 tabbar: plus tap %@ actions=%@ gestures=%lu", NSStringFromClass(btn.class), acts, (unsigned long)btn.gestureRecognizers.count);
    }
    if (c.allTargets.count) { [c sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    SEL special = NSSelectorFromString(@"specialPlusButtonClicked"), isSpecial = NSSelectorFromString(@"isSpecialPlusBtn");
    if ([btn respondsToSelector:isSpecial] && ((BOOL (*)(id, SEL))objc_msgSend)(btn, isSpecial) && [btn respondsToSelector:special]) {
        ((void (*)(id, SEL))objc_msgSend)(btn, special);
        return;
    }
    SEL s = NSSelectorFromString(@"onTouchUpInside:");
    if ([btn respondsToSelector:s]) ((void (*)(id, SEL, id))objc_msgSend)(btn, s, btn);
}

static void CLDTabTap(UIView *btn) {
    SEL s = NSSelectorFromString(@"onTouchUpInside:");
    if ([btn respondsToSelector:s]) ((void (*)(id, SEL, id))objc_msgSend)(btn, s, btn);
    else if ([btn isKindOfClass:UIControl.class]) [(UIControl *)btn sendActionsForControlEvents:UIControlEventTouchUpInside];
}

#pragma mark - tab bar: avatar

static UIImage *gAvatar;
static void CLDLoadAvatar(void (^done)(void)) {
    static BOOL loading;
    if (gAvatar || loading) return;
    id user = [CLDRegistry.shared currentUserModel];
    NSArray *urls = CLDKV(CLDKV(user, @"avatarThumb"), @"originURLList");
    NSString *u = [urls isKindOfClass:NSArray.class] ? urls.firstObject : nil;
    NSURL *url = ([u isKindOfClass:NSString.class] && u.length) ? [NSURL URLWithString:u] : nil;
    if (!url) return;
    loading = YES;
    [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        UIImage *img = d ? [UIImage imageWithData:d] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            loading = NO;
            if (img) { gAvatar = img; if (done) done(); }
        });
    }] resume];
}

static BOOL CLDNeedsAvatar(NSArray<UIView *> *btns) {
    if (gAvatar) return NO;
    for (UIView *b in btns) if (CLDTabRole(CLDTabTitle(b)) == 3) return YES;
    return NO;
}

#pragma mark - tab bar: our capsule

@interface CLDM3Item : UIControl
@property (nonatomic, strong) UIView *pill;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UILabel *badge;
@property (nonatomic, weak) UIView *source;    // TikTok's button
@property (nonatomic) BOOL plus, avatar;
@end
@implementation CLDM3Item
@end

@interface CLDM3TabBar : UIView <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *tabBar;
@property (nonatomic, strong) UIControl *topPlus;   // «+» moved to the top of the home screen (drawing only)
- (void)sync:(BOOL)animated;
- (CLDM3Item *)plusItem;
- (CGRect)plusTargetInBar;
- (UIView *)lensView;   // 2.1.15: the glass drop (in the tab bar, over the capsule)
@end

// 0.70 (owner: «скрывать кнопку «+» и перераспределять вкладки; при желании переносить «+» в другое
// место, например в верхнюю панель»): tabbar.plus — 0 in the bar (TikTok's place), 1 hidden (the
// other tabs share its room), 2 top left / 3 top right of the HOME screen, under TikTok's LIVE /
// search icons (the top row itself is TikTok's). Only with «Новый таббар» (the capsule draws the bar).
// The «+» that opens the camera stays TikTok's own AWETabBarPlusButton (it reacts to real touches
// only), moved to wherever ours is drawn; TTKTabBar -pointInside: lets touches reach it up there.
static NSInteger CLDPlusMode(void) {
    NSInteger m = [CLDSettings.shared integerForKey:@"tabbar.plus"];
    return m >= 0 && m <= 3 ? m : 0;
}
static CGRect gPlusTopRect;   // in TTKTabBar coordinates; empty when «+» is not up there
static __weak UIView *gPlusButton;   // 0.84: the stock plus button while it sits up top

static NSInteger gLastSelected = -1;   // survives a re-created bar (TikTok may build a new one)

// 0.85 design systems for the bar (design.style). The items' frames — what a finger hits — are the same
// in every style (layoutItems); a style only changes how the capsule, the selection and the icons look:
//  Material 3   — the tonal capsule, the selected tab a tonal pill with its title (as before);
//  Liquid Glass — a floating glass capsule (UIGlassEffect on iOS 26+; the system's live material before)
//                 that shows the video through it; the selection is a separate glass LENS that flows
//                 from tab to tab on a spring, squashing as it travels; held, the lens swells and follows
//                 the finger, and lifting over another tab opens it — through the same tap as a touch;
//  Nothing UI   — a flat monochrome bar with a hairline and strict corners; the selected tab an ink
//                 rounded rectangle with the paper-coloured icon and title and Nothing's red dot.
static NSInteger CLDBarDesign(void) {
    if (CLDNewYearEnabled()) return CLDDesignNewYear;
    NSInteger v = [CLDSettings.shared integerForKey:@"design.style"];
    return v >= 0 && v <= 3 ? v : 0;
}

#pragma mark - Liquid Glass: the drop

@interface CLDLiveBlur : UIView
@property (nonatomic, readonly) BOOL live;   // the backdrop layer is there (else the caller uses the system's material)
@end
@implementation CLDLiveBlur
+ (Class)layerClass {
    Class c = NSClassFromString(@"CABackdropLayer");
    return c ?: CALayer.class;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        Class bd = NSClassFromString(@"CABackdropLayer"), F = NSClassFromString(@"CAFilter");
        SEL make = NSSelectorFromString(@"filterWithType:");
        if (bd && F && [self.layer isKindOfClass:bd] && [F respondsToSelector:make]) {
            @try {
                id blur = ((id (*)(id, SEL, id))objc_msgSend)(F, make, @"gaussianBlur");

                // 2.1.13 (owner: «материал стекла как у эталон, 1 в 1»): its live glass blurs only lightly (≈3 dp), the
                // colours as they are; the edge band bends what is under it (CLDBarRefraction).
                // 2.1.37: under Apple's glass (iOS 26+) the blur is a frosted one, as Telegram's glass bar
                // 2.1.39: the reference's blur exactly: a radius of 1.45 × 2.2 = 3.2 dp, which the GPU takes as a deviation of
                // 0.577 × 3.2 + 0.5 ≈ 2.3 pt (Android's radius-to-sigma), captured at half resolution (a small blur at a
                // quarter of it came out blocky)
                [blur setValue:@2.3 forKey:@"inputRadius"];
                [blur setValue:@YES forKey:@"inputNormalizeEdges"];
                if (blur) {
                    // 2.1.44: one pass (the saturation filter at 1.0 changed nothing and cost a pass), the backdrop taken
                    // at a quarter of the screen's resolution, as the system's own materials do
                    self.layer.filters = @[blur];
                    @try { [self.layer setValue:@0.25 forKey:@"scale"]; } @catch (__unused NSException *e) {}
                    _live = YES;
                }
            } @catch (__unused NSException *e) { _live = NO; }
        }
    }
    return self;
}
@end

// The bar's own bevel (2.1.13): an 11 pt band along the rim where the page behind the bar is bent, the reference's bar shader
// (Telegram's liquid glass: bevel min(11, a fifth of the bar), index 1.5, intensity 0.75) worked out on a mesh the render
// server warps the page's live mirror along (see CLDBubbleMesh). Without the mesh the band is the page drawn 1.08× larger.
// 2.1.39: the band lies UNDER the bar's live blur, as in the reference (what is under the glass is blurred and bent, then
// tinted): one blur for the whole bar instead of a second one over the band. The lit rim is the bar's own (CLDBarRim).
static id CLDBubbleMesh(CGSize s, CGFloat strength);
static id CLDBarMesh(CGSize s);
@interface CLDBarEdge : UIView
- (void)updateForBar:(UIView *)bar page:(UIView *)page;
@end
@implementation CLDBarEdge {
    UIView *_band, *_warp, *_portal;
    __weak UIView *_src;
    CAShapeLayer *_bandMask;
    BOOL _meshTried, _mesh;
    CGSize _meshSize, _pathSize;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        _band = [UIView new];
        _band.userInteractionEnabled = NO;
        _band.clipsToBounds = YES;
        _bandMask = [CAShapeLayer layer];
        _bandMask.fillRule = kCAFillRuleEvenOdd;
        _band.layer.mask = _bandMask;
        [self addSubview:_band];
        _warp = [UIView new];
        _warp.userInteractionEnabled = NO;
        // 2.1.39: a warped layer is drawn off screen first, at the size of all it holds — here a mirror of the whole page,
        // every frame of a playing video. The mesh takes nothing from outside the bar, so it is cut to the bar.
        _warp.clipsToBounds = YES;
        [_band addSubview:_warp];
    }
    return self;
}
- (void)updateForBar:(UIView *)bar page:(UIView *)page {
    CGRect b = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!CGSizeEqualToSize(_pathSize, b.size)) {   // the masks are made again only for a new size
        _pathSize = b.size;
        CGFloat rad = b.size.height / 2, t = MIN(11, MIN(b.size.width, b.size.height) / 5);
        _band.frame = b; _bandMask.frame = b;
        _warp.frame = b;
        UIBezierPath *ring = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:rad];
        [ring appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, t, t) cornerRadius:MAX(0, rad - t)]];
        _bandMask.path = ring.CGPath;
    }
    if (!_meshTried || (_mesh && (fabs(_meshSize.width - b.size.width) > 0.5 || fabs(_meshSize.height - b.size.height) > 0.5))) {
        id mesh = b.size.width > 20 && b.size.height > 20 ? CLDBarMesh(b.size) : nil;
        if (mesh || b.size.width > 20) _meshTried = YES;
        _mesh = mesh != nil;
        if (mesh) @try { [_warp.layer setValue:mesh forKey:@"meshTransform"]; } @catch (__unused NSException *e) { _mesh = NO; }
        _meshSize = b.size;
    }
    // 2.1.40 «Режим производительности»: no bent rim (a live mirror of the page bent on a mesh, every frame)
    _band.hidden = CLDPerfMode();
    if (_band.hidden) { [_portal removeFromSuperview]; _portal = nil; _src = nil; [CATransaction commit]; return; }
    if (page && page.window && ![self isDescendantOfView:page]) {
        if (_src != page) {
            [_portal removeFromSuperview];
            _portal = nil;
            Class pc = NSClassFromString(@"_UIPortalView");
            SEL init = NSSelectorFromString(@"initWithSourceView:");
            if (pc && [pc instancesRespondToSelector:init]) {
                @try {
                    _portal = ((id (*)(id, SEL, id))objc_msgSend)([pc alloc], init, page);
                    for (NSString *k in @[@"hidesSourceView", @"matchesPosition", @"matchesTransform", @"matchesAlpha"])
                        @try { [_portal setValue:@NO forKey:k]; } @catch (__unused NSException *e) {}
                    @try { [_portal setValue:@NO forKey:@"allowsHitTesting"]; } @catch (__unused NSException *e) {}
                } @catch (__unused NSException *e) { _portal = nil; }
                _portal.userInteractionEnabled = NO;
                if (_portal) [_warp addSubview:_portal];
            }
            _src = page;
        }
        if (_portal) {
            // the page as it lies under the bar (the mesh bends it); without the mesh 1.08× about the bar's middle
            const CGFloat m = _mesh ? 1 : 1.08;
            CGRect pr = [page convertRect:page.bounds toView:self];
            CGPoint c = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
            CGRect pb = CGRectMake(0, 0, page.bounds.size.width, page.bounds.size.height);
            CGPoint pc = CGPointMake(c.x + (CGRectGetMidX(pr) - c.x) * m, c.y + (CGRectGetMidY(pr) - c.y) * m);
            if (!CGRectEqualToRect(_portal.bounds, pb)) _portal.bounds = pb;
            if (!CGAffineTransformEqualToTransform(_portal.transform, CGAffineTransformMakeScale(m, m))) _portal.transform = CGAffineTransformMakeScale(m, m);
            if (!CGPointEqualToPoint(_portal.center, pc)) _portal.center = pc;
            _portal.hidden = NO;
        }
    } else _portal.hidden = YES;
    [CATransaction commit];
}
@end

// The lit rim of the bar (the reference's rim: 0.8 pt, a diagonal of white 0x8C → 0x14 → 0x50, inset 0.4 pt). Over the tint.
// 2.1.41: over a page with nothing to bend (no video, no picture under the bar) the reference draws its plain glass, whose
// rim is 0.65 pt of 0x90 → 0x08 → 0x65.
@interface CLDBarRim : UIView
@property (nonatomic) BOOL plain;
@end
@implementation CLDBarRim {
    CAGradientLayer *_rim;
    CAShapeLayer *_mask;
    CGSize _size;
}
- (void)setPlain:(BOOL)plain {
    if (_plain == plain && _rim.colors) return;
    _plain = plain;
    CGFloat a[3] = { plain ? 0x90 : 0x8C, plain ? 0x08 : 0x14, plain ? 0x65 : 0x50 };
    _rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:a[0] / 255.0].CGColor, (id)[UIColor colorWithWhite:1 alpha:a[1] / 255.0].CGColor,
                    (id)[UIColor colorWithWhite:1 alpha:a[2] / 255.0].CGColor];
    _mask.lineWidth = plain ? 0.65 : 0.8;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        _rim = [CAGradientLayer layer];
        _rim.startPoint = CGPointMake(0, 0);
        _rim.endPoint = CGPointMake(1, 1);
        _rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:0x8C / 255.0].CGColor, (id)[UIColor colorWithWhite:1 alpha:0x14 / 255.0].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0x50 / 255.0].CGColor];
        _mask = [CAShapeLayer layer];
        _mask.fillColor = UIColor.clearColor.CGColor;
        _mask.strokeColor = UIColor.blackColor.CGColor;
        _mask.lineWidth = 0.8;
        _rim.mask = _mask;
        [self.layer addSublayer:_rim];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    if (CGSizeEqualToSize(b.size, _size)) return;
    _size = b.size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _rim.frame = b; _mask.frame = b;
    CGFloat rad = b.size.height / 2;
    _mask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 0.4, 0.4) cornerRadius:MAX(0, rad - 0.4)].CGPath;
    [CATransaction commit];
}
@end

// The held lens: a live mirror of the bar itself (its glass and its icons), a little larger about the lens' middle,
// bent at its rim. It lives next to the bar (in the bar's superview), so the mirror never contains itself.
//
// 2.1.14 (owner, with the reference's video: «капля… её перетаскивать, анимации такие же, как на видео»; «блики, прозрачность,
// когда каплю переносишь, 1 в 1 как у the reference»). In the video the held drop bends hard at its rim: what lies under the
// edge comes from further inside, the band next to it is blown up, the very edge turns it over. That is the reference's bubble
// shader (a rounded rectangle with an 8 pt bevel, refractive index 1.5, intensity 0.12 × how far it is held, light
// of 0.035 caught along the rim, no tint, no blur). Layers cannot run a shader, but the render server can warp a layer
// along a mesh: the same formula is worked out here for every point of a fine mesh over the lens (denser at the edges),
// which tells it where each point's picture comes from. The mirror stays live (a video under the bar keeps playing).
__attribute__((unused)) static Class gBarPortalCls;   // 2.1.38–2.1.43 (the lens mirrored the bar)
typedef struct { CGFloat x, y, z; } CLDMeshPoint3D;
typedef struct { CGPoint from; CLDMeshPoint3D to; } CLDMeshVertex;
typedef struct { unsigned int indices[4]; float w[4]; } CLDMeshFace;
static CGFloat CLDSdfRound(CGFloat px, CGFloat py, CGFloat hw, CGFloat hh, CGFloat r) {
    CGFloat qx = fabs(px) - hw + r, qy = fabs(py) - hh + r;
    CGFloat ox = MAX(qx, 0), oy = MAX(qy, 0);
    return sqrt(ox * ox + oy * oy) + MIN(MAX(qx, qy), 0) - r;
}
// the reference's BUBBLE shader for one point (x, y) of a w × h lens: how far its picture is pulled (dx, dy).
static CGPoint CLDBubbleBend(CGFloat x, CGFloat y, CGFloat w, CGFloat h, CGFloat t, CGFloat intensity) {
    CGFloat hw = w / 2, hh = h / 2, rad = MIN(hw, hh);
    CGFloat px = x - hw, py = y - hh;
    CGFloat sd = CLDSdfRound(px, py, hw, hh, rad);
    if (sd >= 0) return CGPointZero;
    CGFloat sdX = CLDSdfRound(px + 1, py, hw, hh, rad), sdY = CLDSdfRound(px, py + 1, hw, hh, rad);
    CGFloat nc = MAX(t + sd, 0) / t, ns = sqrt(MAX(0, 1 - nc * nc));
    CGFloat nx = (sdX - sd) * nc, ny = (sdY - sd) * nc, nz = ns;
    CGFloat nl = sqrt(nx * nx + ny * ny + nz * nz);
    if (nl < 1e-6) return CGPointZero;
    nx /= nl; ny /= nl; nz /= nl;
    // refract((0, 0, −1), n, 1 / 1.5)
    const CGFloat eta = 1 / 1.5;
    CGFloat k = 1 - eta * eta * (1 - nz * nz);
    if (k < 0) return CGPointZero;
    CGFloat coef = -eta * nz + sqrt(k);
    CGFloat rx = -coef * nx, ry = -coef * ny, rz = -eta - coef * nz;
    CGFloat depth = sd < -t ? t : sqrt(MAX(0, sd * (-2 * t - sd)));
    CGFloat len = (depth + 8 * t) / MAX(1e-4, -rz);
    return CGPointMake(rx * len * intensity, ry * len * intensity);
}
static CGFloat CLDMeshStep(int i, int n) { return 0.5 - 0.5 * cos(M_PI * i / n); }   // finer towards both edges
static id CLDBubbleMesh(CGSize s, CGFloat strength) {
    static Class mt;
    static SEL make;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        mt = NSClassFromString(@"CAMeshTransform");
        make = NSSelectorFromString(@"meshTransformWithVertexCount:vertices:faceCount:faces:depthNormalization:");
        if (mt && ![mt respondsToSelector:make]) mt = nil;
    });
    if (!mt || s.width < 8 || s.height < 8) return nil;
    const int N = 26, M = 22;
    CGFloat t = MAX(2, MIN(s.height / 5, 8)), inten = 0.12 * strength;
    CLDMeshVertex *v = calloc((N + 1) * (M + 1), sizeof *v);
    CLDMeshFace *f = calloc(N * M, sizeof *f);
    if (!v || !f) { free(v); free(f); return nil; }
    for (int r = 0; r <= M; r++)
        for (int c = 0; c <= N; c++) {
            CGFloat u = CLDMeshStep(c, N), w = CLDMeshStep(r, M);
            CGPoint d = CLDBubbleBend(u * s.width, w * s.height, s.width, s.height, t, inten);
            CLDMeshVertex *x = &v[r * (N + 1) + c];
            x->to = (CLDMeshPoint3D){ u, w, 0 };
            x->from = CGPointMake(u + d.x / s.width, w + d.y / s.height);
        }
    for (int r = 0; r < M; r++)
        for (int c = 0; c < N; c++) {
            unsigned a = (unsigned)(r * (N + 1) + c);
            f[r * N + c] = (CLDMeshFace){ { a, a + 1, a + (unsigned)N + 2, a + (unsigned)N + 1 }, { 0, 0, 0, 0 } };
        }
    id mesh = nil;
    @try {
        mesh = ((id (*)(id, SEL, NSUInteger, const void *, NSUInteger, const void *, NSString *))objc_msgSend)(
            mt, make, (NSUInteger)((N + 1) * (M + 1)), v, (NSUInteger)(N * M), f, @"none");
    } @catch (__unused NSException *e) { mesh = nil; }
    free(v); free(f);
    return mesh;
}
// The bar's own glass (the reference's LiveGlass shader: bevel min(11, a fifth of the bar), index 1.5, intensity 0.75): the same
// optics, much stronger, on a mesh over the whole bar. Where it would reach past the bar it takes the bar's own edge.
static id CLDBarMesh(CGSize s) {
    Class mt = NSClassFromString(@"CAMeshTransform");
    SEL make = NSSelectorFromString(@"meshTransformWithVertexCount:vertices:faceCount:faces:depthNormalization:");
    if (!mt || ![mt respondsToSelector:make] || s.width < 20 || s.height < 20) return nil;
    const int N = 44, M = 18;
    CGFloat t = MAX(1, MIN(11, MIN(s.width, s.height) / 5));
    CLDMeshVertex *v = calloc((N + 1) * (M + 1), sizeof *v);
    CLDMeshFace *f = calloc(N * M, sizeof *f);
    if (!v || !f) { free(v); free(f); return nil; }
    for (int r = 0; r <= M; r++)
        for (int c = 0; c <= N; c++) {
            CGFloat u = CLDMeshStep(c, N), w = CLDMeshStep(r, M);
            CGPoint d = CLDBubbleBend(u * s.width, w * s.height, s.width, s.height, t, 0.75);
            CLDMeshVertex *x = &v[r * (N + 1) + c];
            x->to = (CLDMeshPoint3D){ u, w, 0 };
            x->from = CGPointMake(MIN(1, MAX(0, u + d.x / s.width)), MIN(1, MAX(0, w + d.y / s.height)));
        }
    for (int r = 0; r < M; r++)
        for (int c = 0; c < N; c++) {
            unsigned a = (unsigned)(r * (N + 1) + c);
            f[r * N + c] = (CLDMeshFace){ { a, a + 1, a + (unsigned)N + 2, a + (unsigned)N + 1 }, { 0, 0, 0, 0 } };
        }
    id mesh = nil;
    @try {
        mesh = ((id (*)(id, SEL, NSUInteger, const void *, NSUInteger, const void *, NSString *))objc_msgSend)(
            mt, make, (NSUInteger)((N + 1) * (M + 1)), v, (NSUInteger)(N * M), f, @"none");
    } @catch (__unused NSException *e) { mesh = nil; }
    free(v); free(f);
    if (mesh) CLDLog(@"lg bar: edge on a mesh (lens glass)");
    return mesh;
}

@interface CLDBarLens : UIView
@property (nonatomic) CGFloat fade;   // the bar's own see-through (it fades out with TikTok's bar)
@property (nonatomic, readonly) UIView *twinHost;   // the bar's icons, laid out by the bar in its own coordinates
- (void)placeOverBar:(UIView *)bar rect:(CGRect)r magnify:(CGFloat)m strength:(CGFloat)st;
@end
// 2.1.44 (owner, with the reference's video: «сделай каплю прям как на видео; она бешено меняет прозрачность и цвет, мигает;
// картинка под ней теряет качество и трясётся; добавь очень незаметную бликовую обводку»). In the video the held drop is
// clear glass over the bar: the bar's own glass shows through it unchanged, its icons and names come out larger in the
// middle (about 1.15×) and bent hard at the rim, and a faint light line runs round it.
// The lens is built so now: no live mirror of the page any more (a mirror of a playing video draws unreliably on iOS: the
// drop flickered and changed its see-through; and the mirror, its blur and the bend were three passes off screen, which
// cost the picture its sharpness). Under the lens the bar's own glass is left as it is; the bar's icons under it are cut
// out (CLDM3TabBar), and the lens draws its own copy of them (the same pictures, names, colours, the «+» key), larger about
// its middle and bent along the bubble's mesh. Only that copy goes off screen, and it is small.
@implementation CLDBarLens {
    UIView *_clip, *_veil, *_warp;
    UIView *_twin;
    CAShapeLayer *_veilMask, *_shineMask, *_lineMask;
    CAGradientLayer *_shine, *_line;
    BOOL _meshTried, _mesh;
    CGSize _meshSize, _pathSize;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        _fade = 1;
        _clip = [UIView new];
        _clip.clipsToBounds = YES;
        _clip.layer.cornerCurve = kCACornerCurveContinuous;
        _clip.userInteractionEnabled = NO;
        [self addSubview:_clip];
        // above and below the bar the bubble holds nothing: a breath of white there (the reference: max(alpha, 0.035))
        _veil = [UIView new];
        _veil.backgroundColor = [UIColor colorWithWhite:1 alpha:0.035];
        _veilMask = [CAShapeLayer layer];
        _veilMask.fillRule = kCAFillRuleEvenOdd;
        _veil.layer.mask = _veilMask;
        [_clip addSubview:_veil];
        _warp = [UIView new];
        _warp.userInteractionEnabled = NO;
        _warp.clipsToBounds = YES;
        [_clip addSubview:_warp];
        _twin = [UIView new];
        _twin.userInteractionEnabled = NO;
        [_warp addSubview:_twin];
        // the light in the bevel: from nothing inside it to 0.035 at the edge
        _shine = [CAGradientLayer layer];
        _shine.type = kCAGradientLayerRadial;
        _shine.startPoint = CGPointMake(0.5, 0.5);
        _shine.endPoint = CGPointMake(1, 1);
        _shineMask = [CAShapeLayer layer];
        _shineMask.fillRule = kCAFillRuleEvenOdd;
        _shine.mask = _shineMask;
        [_clip.layer addSublayer:_shine];
        // the faint light line round it (the video): 0.75 pt, brighter where the light falls (top left) and leaves
        _line = [CAGradientLayer layer];
        _line.startPoint = CGPointMake(0, 0);
        _line.endPoint = CGPointMake(1, 1);
        _line.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.20].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.05].CGColor,
                         (id)[UIColor colorWithWhite:1 alpha:0.14].CGColor];
        _lineMask = [CAShapeLayer layer];
        _lineMask.fillColor = UIColor.clearColor.CGColor;
        _lineMask.strokeColor = UIColor.blackColor.CGColor;
        _lineMask.lineWidth = 0.75;
        _line.mask = _lineMask;
        [self.layer addSublayer:_line];
    }
    return self;
}
- (UIView *)twinHost { return _twin; }
static CGFloat CLDPixel(CGFloat v) { CGFloat s = UIScreen.mainScreen.scale; return round(v * s) / s; }
- (void)placeOverBar:(UIView *)bar rect:(CGRect)r magnify:(CGFloat)m strength:(CGFloat)st {
    UIView *host = bar.superview;
    if (!host) return;
    // 2.1.15: added once and otherwise moved in place (taken out and put back, it made TikTok lay its bar out again)
    if (self.superview != host) { [self removeFromSuperview]; [host insertSubview:self aboveSubview:bar]; }
    else if ([host.subviews indexOfObject:self] < [host.subviews indexOfObject:bar]) [host insertSubview:self aboveSubview:bar];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect f = [host convertRect:r fromView:bar];
    f = CGRectMake(CLDPixel(f.origin.x), CLDPixel(f.origin.y), CLDPixel(f.size.width), CLDPixel(f.size.height));   // no shimmer
    self.frame = f;
    CGRect b = self.bounds;
    CGFloat rad = b.size.height / 2, t = MAX(2, MIN(b.size.height / 5, 8));
    if (!CGSizeEqualToSize(_pathSize, b.size)) {   // only for a new size (it grows only while it is taken or let go)
        _pathSize = b.size;
        _clip.frame = b; _clip.layer.cornerRadius = rad;
        _veil.frame = b; _veilMask.frame = b;
        _warp.frame = b;
        UIBezierPath *ring = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:rad];
        [ring appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, t, t) cornerRadius:MAX(0, rad - t)]];
        _shine.frame = b;
        _shineMask.frame = b; _shineMask.path = ring.CGPath;
        CGFloat in = MAX(0, MIN(1, 1 - t / MAX(1, rad)));
        _shine.locations = @[@0, @(in), @1];
        _shine.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor, (id)[UIColor colorWithWhite:1 alpha:0.035].CGColor];
        _line.frame = b; _lineMask.frame = b;
        _lineMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 0.375, 0.375) cornerRadius:MAX(0, rad - 0.375)].CGPath;
    }
    // the bar's icons, larger about the lens' middle: the copy lies in the bar's own coordinates
    CGPoint c = CGPointMake(b.size.width / 2, b.size.height / 2);
    CGRect bar0 = [bar convertRect:bar.bounds toView:self];
    _twin.bounds = CGRectMake(0, 0, bar.bounds.size.width, bar.bounds.size.height);
    _twin.transform = CGAffineTransformMakeScale(m, m);
    _twin.center = CGPointMake(CLDPixel(c.x + m * (CGRectGetMidX(bar0) - c.x)), CLDPixel(c.y + m * (CGRectGetMidY(bar0) - c.y)));
    UIBezierPath *outside = [UIBezierPath bezierPathWithRect:b];
    [outside appendPath:[UIBezierPath bezierPathWithRoundedRect:bar0 cornerRadius:bar0.size.height / 2]];
    _veilMask.path = outside.CGPath;
    // the bubble's mesh: one for each size of the lens (the bend scales with it; worked out again only for a new size)
    BOOL light = CLDPerfMode();   // 2.1.40: in «Режим производительности» the lens only magnifies
    if (light && _mesh) { @try { [_warp.layer setValue:nil forKey:@"meshTransform"]; } @catch (__unused NSException *e) {} _mesh = NO; _meshTried = NO; }
    CGSize held = CGSizeMake(round(b.size.width / 4) * 4, round(b.size.height / 4) * 4);   // steps of 4 pt: few meshes while it grows
    if (!light && (!_meshTried || (_mesh && !CGSizeEqualToSize(_meshSize, held)))) {
        id mesh = CLDBubbleMesh(held, 1);
        if (!_meshTried) CLDLog(@"lg lens: %@", mesh ? @"mesh (bubble)" : @"no mesh, magnified only");
        _meshTried = YES;
        _mesh = mesh != nil;
        if (mesh) @try { [_warp.layer setValue:mesh forKey:@"meshTransform"]; } @catch (__unused NSException *e) { _mesh = NO; }
        _meshSize = held;
    }
    _shine.opacity = MIN(1, st * 3);
    _line.opacity = MIN(1, st * 2);
    self.alpha = _fade;
    self.hidden = _fade < 0.01;
    [CATransaction commit];
}
@end

@implementation CLDM3TabBar {
    NSMutableArray<CLDM3Item *> *_items;
    NSInteger _selected;
    UIVisualEffectView *_glassBG;      // Liquid Glass: the capsule itself (the system's material, when there is no live blur)
    CLDLiveBlur *_liveBG;              // 2.1.12: the live, see-through blur of what is behind the bar
    UIView *_liveTint;                 // its faint tint
    CLDBarEdge *_edge;                 // 2.1.13: the bent edge band (under the blur since 2.1.39)
    CLDBarRim *_rim;                   // 2.1.39: the lit rim, over the tint
    CLDBarLens *_barLens;              // 2.1.12: the held lens (a mirror of the bar)
    UILongPressGestureRecognizer *_press;
    // 2.1.41 (owner: «каплю, её анимации при смене вкладки, её размытие, прозрачность, всё полностью перенеси из эталона»):
    // the reference's drop (NavBar.Capsule): where it is along the bar, how far it has grown into the held lens.
    CGFloat _mx;                       // NAN = not placed yet
    CGFloat _mHold;                    // 0 the resting drop … 1 the held lens
    BOOL _mHeld, _mMoved;
    CGFloat _mDragX, _mDownX;
    __weak CLDM3Item *_mFrom;
    CFTimeInterval _mTickAt, _mTouchedAt;
    UIColor *_quietC, *_litC;         // the tabs' glyphs: away from the drop, and on it
    UIView *_selPill;                  // Liquid Glass: the resting drop (white 34/255 on dark glass, black 20/255 on light)
    CADisplayLink *_dropLink;
    BOOL _fromDrop;                    // the tap comes from a released drop
    BOOL _glassLight;                  // light glass and dark glyphs (light theme outside the feeds)
    NSInteger _styleBuilt;
    BOOL _switchPending;     // a tab switch animation is scheduled for the next run-loop turn
    CFTimeInterval _freezeUntil;   // 2.1.1: re-tap of the open tab — titles hold still until then
    NSString *_sig, *_lastSig;
    CGRect _lastBounds;
    BOOL _animating;         // a tab switch is mid-animation; layout must not snap it
    NSUInteger _animGen;     // generation counter so interrupted animations never leave _animating stuck YES
    CGRect _lastShadowBounds;      // 2.1.9: the shadow path is made again only when these change
    CGFloat _lastShadowRadius;
    BOOL _worth, _worthKnown;      // 2.1.41: something to see through the glass under the bar (the reference's live glass)
    NSInteger _worthMisses;        // 2.1.43: plain only after 6 looks in a row found nothing (3 s), as the reference
    NSTimer *_worthTimer;
    UIView *_content;              // 2.1.43: the resting drop and the tabs, apart from the glass
    CAShapeLayer *_cut;            // 2.1.44: the tabs under the lens are cut out (the lens draws its own copy of them)
    NSMutableArray<UIView *> *_twins;   // 2.1.44: that copy, one view per tab, in the lens
    UIView *_twinPill;             // and of the resting drop
    BOOL _tActive;                 // 2.1.44: a tap's trip: the drop rises into the lens, goes over, settles into the tab
    CFTimeInterval _pickedAt;      // 2.1.45: when a tab was tapped (TikTok's report of the old one is not believed just then)
    CFTimeInterval _tStart;
    CGFloat _tFrom, _tHold0;
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _items = [NSMutableArray array];
        _selected = -1;
        _styleBuilt = -1;
        _mx = NAN;
        _content = [[UIView alloc] initWithFrame:self.bounds];
        _content.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_content];
        // The reference: the drop on the OPEN tab is taken at the touch itself (no wait) and slid along the bar; let go over
        // another tab, that one opens; a touch that did not move is the open tab's own tap. Other tabs are TikTok's own.
        _press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(pressed:)];
        _press.minimumPressDuration = 0;
        _press.allowableMovement = CGFLOAT_MAX;
        _press.cancelsTouchesInView = YES;
        _press.delaysTouchesBegan = NO;
        _press.delaysTouchesEnded = NO;
        _press.delegate = self;
        [self addGestureRecognizer:_press];
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.25;
        self.layer.shadowRadius = 12;
        self.layer.shadowOffset = CGSizeMake(0, 4);
    }
    return self;
}

#pragma mark design systems (0.85)

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g != _press) return YES;
    CLDM3Item *sel = [self selectedItem];
    return CLDBarDesign() == 1 && sel && CGRectContainsPoint(CGRectInset(sel.frame, -2, -8), [g locationInView:self]);
}

- (void)buildStyle {
    NSInteger d = CLDBarDesign();
    if (d == _styleBuilt) return;
    _styleBuilt = d;
    if (d == 1) {
        if (!_selPill) {
            // 2.1.38 (owner: «понижение прозрачности не должно влиять; прозрачнее, как у эталона»): iOS makes every system
            // material (Apple's glass too) opaque with «Понижение прозрачности». The bar is the mod's own glass, with the
            // reference's numbers (UiStyle LIQUID): the page bent at the rim (CLDBarEdge) and blurred lightly (CLDLiveBlur),
            // the surface's colour at 0x2E over it, the lit rim (CLDBarRim). The system's material only without a live blur.
            _liveBG = [[CLDLiveBlur alloc] initWithFrame:CGRectZero];
            _liveBG.clipsToBounds = YES;
            _liveBG.layer.cornerCurve = kCACornerCurveContinuous;
            _liveTint = [UIView new];
            _liveTint.userInteractionEnabled = NO;
            _liveTint.layer.cornerCurve = kCACornerCurveContinuous;
            if (!_liveBG.live) {
                _liveBG = nil;
                _glassBG = [[UIVisualEffectView alloc] initWithEffect:[CLDTheme glassEffectTint:nil clear:YES interactive:NO]];
                _glassBG.userInteractionEnabled = NO;
                _glassBG.clipsToBounds = YES;
                _glassBG.layer.cornerCurve = kCACornerCurveContinuous;
            }
            _selPill = [UIView new];
            _selPill.userInteractionEnabled = NO;
            _selPill.layer.cornerCurve = kCACornerCurveContinuous;
            // 2.1.44 (owner: «очень сильно оптимизируй всё стекло, оно очень лагает»): the bar's bent rim was a live mirror of
            // the whole page (a playing video) bent on a mesh and drawn off screen on every frame: the heaviest thing on
            // screen, for an 11 pt band. It is gone; the glass is the one light blur, its tint and its lit rim.
            _rim = [[CLDBarRim alloc] initWithFrame:CGRectZero];
        }
        // bottom to top: the bent band, the blur (of the page and the band), the tint, the rim, the resting drop, the tabs
        UIView *bg = _liveBG ?: _glassBG;
        NSMutableArray<UIView *> *stack = [NSMutableArray array];
        UIView *order[] = { _edge, bg, _liveTint, _rim, _content };
        for (size_t i = 0; i < sizeof order / sizeof order[0]; i++) if (order[i]) [stack addObject:order[i]];
        for (NSUInteger i = 0; i < stack.count; i++)
            if (i >= self.subviews.count || self.subviews[i] != stack[i]) [self insertSubview:stack[i] atIndex:(NSInteger)i];
        if (_selPill.superview != _content || _content.subviews.firstObject != _selPill) [_content insertSubview:_selPill atIndex:0];
        [self didMoveToWindowForWorth];
    } else {
        [_worthTimer invalidate];
        _worthTimer = nil;
        [self endDrop];
        for (UIView *v in @[_liveBG ?: NSNull.null, _liveTint ?: NSNull.null, _edge ?: NSNull.null, _rim ?: NSNull.null,
                            _glassBG ?: NSNull.null, _selPill ?: NSNull.null, _barLens ?: NSNull.null])
            if ([v isKindOfClass:UIView.class]) [v removeFromSuperview];
    }
    self.layer.shadowOpacity = d == 1 ? 0 : d == 2 ? 0.10 : 0.25;
    self.layer.shadowRadius = d == 1 ? 0 : d == 2 ? 6 : 12;
}

- (CLDM3Item *)selectedItem {
    return _selected >= 0 && _selected < (NSInteger)_items.count && !_items[_selected].plus ? _items[_selected] : nil;
}

// 2.1.41 (owner: «материал стекла, прозрачность и размытие, как в исходниках эталона»). The reference makes its glass live
// (the page blurred and bent under it, the surface's colour at 0x2E) only where there is something to see through it: a
// video, or a picture that is not one colour, under the glass (LiveGlass.worthIt, asked twice a second). Over a plain page
// it is its plain glass: the surface's colour at 0x18, no blur, the thinner rim.
static BOOL CLDHasPictureUnder(UIView *root, CGRect area, NSInteger budget) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    Class avl = AVPlayerLayer.class;
    for (NSUInteger i = 0; i < q.count && (NSInteger)i < budget; i++) {
        UIView *v = q[i];
        if (v.hidden || v.alpha < 0.01) continue;
        CGRect f = [v convertRect:v.bounds toView:nil];
        BOOL meets = CGRectIntersectsRect(f, area);
        if (!meets && i > 0) continue;   // 2.1.44: only what reaches the bar is looked into
        if (meets && f.size.width >= 40 && f.size.height >= 40) {
            if ([v.layer isKindOfClass:avl]) return YES;
            for (CALayer *l in v.layer.sublayers) if ([l isKindOfClass:avl]) return YES;
            if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image) return YES;
            NSString *n = NSStringFromClass(v.class);
            if ([n containsString:@"Player"] || [n containsString:@"VideoView"] || [n containsString:@"RenderView"]) return YES;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return NO;
}
- (void)checkWorth {
    if (CLDBarDesign() != 1 || !self.window || self.hidden || self.alpha < 0.01) return;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIView *page = CLDTabController(self.tabBar).selectedViewController.view;
    CGRect area = CGRectInset([self convertRect:self.bounds toView:nil], -8, -8);
    BOOL worth = YES;
    if (page.window) {
        NSInteger role = _selected >= 0 && _selected < (NSInteger)_items.count ? CLDTabRole(_items[_selected].label.text) : -1;
        worth = role == 0 || role == 1 || CLDHasPictureUnder(page, area, 700);   // the feeds are video
    }
    // the reference: live once is live until it has been plain six looks in a row (one look that missed the video used to
    // drop the glass to a tint and back: the see-through flickered)
    if (worth) _worthMisses = 0;
    else if (++_worthMisses < 3 && _worthKnown) return;   // 3 looks a second apart: the reference's 3 s
    if (worth == _worth && _worthKnown) return;
    _worth = worth; _worthKnown = YES;
    [self applyMaterial];
}
- (void)applyMaterial {
    BOOL live = !_worthKnown || _worth;
    _liveBG.hidden = !live;
    _edge.hidden = !live;
    _rim.plain = !live;
    _liveTint.backgroundColor = [(_glassLight ? [UIColor colorWithWhite:0.93 alpha:1] : [UIColor colorWithWhite:0.07 alpha:1])
                                 colorWithAlphaComponent:(live ? 0x2E : 0x18) / 255.0];
}
- (void)worthTick:(NSTimer *)t {
    if (!self.window) { [t invalidate]; _worthTimer = nil; return; }
    @try { [self checkWorth]; } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindowForWorth {
    [_worthTimer invalidate];
    _worthTimer = nil;
    if (!self.window || CLDBarDesign() != 1 || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    __weak typeof(self) ws = self;
    _worthTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) { [ws worthTick:t]; }];
    _worthTimer.tolerance = 0.3;
}
- (void)pauseForBackground {
    [_worthTimer invalidate];
    _worthTimer = nil;
    [self endDrop];
}
- (void)resumeFromBackground {
    [self didMoveToWindowForWorth];
}

// Looks that follow the items' (unchanged) frames: the glass, the drop, Nothing's corners.
- (void)styleLayout {
    NSInteger d = CLDBarDesign();
    CGRect b = self.bounds;
    if (d == 2) self.layer.cornerRadius = MIN(b.size.height / 2.0, 20);
    if (d != 1) return;
    UIView *layers[] = { _liveBG ?: (UIView *)_glassBG, _liveTint, _edge, _rim };
    for (size_t i = 0; i < sizeof layers / sizeof layers[0]; i++) {
        UIView *v = layers[i];
        if (!v) continue;
        if (!CGRectEqualToRect(v.frame, b)) v.frame = b;
        if (v.layer.cornerRadius != self.layer.cornerRadius && v != _edge && v != _rim) v.layer.cornerRadius = self.layer.cornerRadius;
    }
    [_edge updateForBar:self page:CLDTabController(self.tabBar).selectedViewController.view];
    if (_dropLink) return;   // in motion: the drop's own tick places it
    CLDM3Item *sel = [self selectedItem];
    _selPill.hidden = sel == nil;
    if (!sel) return;
    // a drop resting elsewhere slides to the open tab (also when TikTok switched the tab itself)
    if (!isnan(_mx) && fabs(_mx - CGRectGetMidX(sel.frame)) > 0.5 && self.window && !self.hidden) {
        if (!_mHeld && !_tActive && fabs(_mx - CGRectGetMidX(sel.frame)) > [self slotWidth] * 0.5) [self startTrip];
        else [self kickDrop];
        return;
    }
    _mx = CGRectGetMidX(sel.frame);
    [self placeRestDrop];
    [self paintGlyphs];
}

- (CLDM3Item *)itemAtX:(CGFloat)x {
    for (CLDM3Item *it in _items) if (!it.hidden && x >= CGRectGetMinX(it.frame) && x <= CGRectGetMaxX(it.frame)) return it;
    return nil;
}
// The tab whose middle is nearest (Telegram: findNearestVisibleChildByX), «+» left out.
- (CLDM3Item *)tabNearX:(CGFloat)x {
    CLDM3Item *best = nil;
    CGFloat bd = CGFLOAT_MAX;
    for (CLDM3Item *it in _items) {
        if (it.hidden || it.plus) continue;
        CGFloat d = fabs(CGRectGetMidX(it.frame) - x);
        if (d < bd) { bd = d; best = it; }
    }
    return best;
}
// Telegram's clampXToChildrenCenters: the held drop goes no further than the first and the last tab's middle.
- (CGFloat)clampToTabs:(CGFloat)x {
    CGFloat lo = CGFLOAT_MAX, hi = -CGFLOAT_MAX;
    for (CLDM3Item *it in _items) {
        if (it.hidden || it.plus) continue;
        lo = MIN(lo, CGRectGetMidX(it.frame)); hi = MAX(hi, CGRectGetMidX(it.frame));
    }
    return lo > hi ? x : MIN(MAX(x, lo), hi);
}

// The reference's drop and lens sizes: at rest a tab's slot less 2 pt each side and the bar less 4 pt top and bottom; held,
// 12 / 16 pt wider / taller each side than that, as far as it is held, what is under it 6 % larger.
// Its motion (settleDrop): soft exponential easing, no spring and no overshoot: it follows a finger closely (40 ms) and slides
// to a newly opened tab softly (90 ms); it grows into the lens and back in 70 ms.
static const double kDropFollow = 0.040, kDropSlide = 0.090, kDropGrow = 0.070;
static const CGFloat kLensWider = 12, kLensTaller = 16;
static const CGFloat kLensMagnify = 0.15;   // 2.1.44: what the reference's video shows (about 1.15× in the middle)

- (CGFloat)slotWidth {
    NSUInteger n = 0;
    for (CLDM3Item *it in _items) if (!it.hidden) n++;
    return n ? (self.bounds.size.width - 8) / n : self.bounds.size.width;
}
- (CGRect)restRectAt:(CGFloat)x {
    CGFloat w = MAX(20, [self slotWidth] - 4), h = MAX(20, self.bounds.size.height - 8);
    return CGRectMake(x - w / 2, CGRectGetMidY(self.bounds) - h / 2, w, h);
}
- (void)placeRestDrop {
    if (isnan(_mx)) return;
    CGRect r = [self restRectAt:_mx];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _selPill.frame = r;
    _selPill.layer.cornerRadius = r.size.height / 2;
    _selPill.alpha = 1 - _mHold;   // the resting drop fades as it grows into the lens
    _selPill.hidden = NO;
    [CATransaction commit];
    [self placeLens];
}
// The lens over the bar (CLDBarLens), only while the drop is held or still shrinking back.
- (void)placeLens {
    if (CLDBarDesign() != 1 || isnan(_mx) || !self.window || !self.superview || ![self selectedItem] || _mHold < 0.01) {
        _barLens.hidden = YES;
        [self cutLens:CGRectNull];
        return;
    }
    if (!_barLens) _barLens = [[CLDBarLens alloc] initWithFrame:CGRectZero];
    CGRect r = CGRectInset([self restRectAt:_mx], -kLensWider * _mHold, -kLensTaller * _mHold);
    for (UIView *up = self.superview; up && up != self.window; up = up.superview) {   // it rises above the bar
        if (up.clipsToBounds) up.clipsToBounds = NO;
        if (up == self.tabBar) break;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _barLens.fade = self.hidden ? 0 : self.alpha;
    [self syncTwin];
    [_barLens placeOverBar:self rect:r magnify:1 + kLensMagnify * _mHold strength:_mHold];
    [self cutLens:_barLens.hidden ? CGRectNull : r];
    [CATransaction commit];
}
// The tabs (and the resting drop) under the lens are cut out of the bar: the lens shows its own copy, larger.
- (void)cutLens:(CGRect)r {
    if (CGRectIsNull(r)) { if (_content.layer.mask) _content.layer.mask = nil; return; }
    if (!_cut) { _cut = [CAShapeLayer layer]; _cut.fillRule = kCAFillRuleEvenOdd; }
    _cut.frame = _content.bounds;
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:CGRectInset(_content.bounds, -200, -200)];
    [path appendPath:[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:r.size.height / 2]];
    _cut.path = path.CGPath;
    if (_content.layer.mask != _cut) _content.layer.mask = _cut;
}
// The lens' copy of the tabs: the same pictures, names, colours, badges and «+» key, in the bar's own coordinates.
static void CLDCopyLabel(UILabel *to, UILabel *from) {
    if (!from) { to.hidden = YES; return; }
    if (!CGRectEqualToRect(to.frame, from.frame)) to.frame = from.frame;
    if (to.text != from.text && ![to.text isEqualToString:from.text]) to.text = from.text;
    if (![to.font isEqual:from.font]) to.font = from.font;
    if (![to.textColor isEqual:from.textColor]) to.textColor = from.textColor;
    if (to.backgroundColor != from.backgroundColor && ![to.backgroundColor isEqual:from.backgroundColor]) to.backgroundColor = from.backgroundColor;
    to.textAlignment = from.textAlignment;
    to.adjustsFontSizeToFitWidth = from.adjustsFontSizeToFitWidth;
    to.minimumScaleFactor = from.minimumScaleFactor;
    to.layer.cornerRadius = from.layer.cornerRadius;
    to.clipsToBounds = from.clipsToBounds;
    to.alpha = from.alpha;
    to.hidden = from.hidden;
}
- (void)syncTwin {
    UIView *host = _barLens.twinHost;
    if (!host) return;
    if (!_twins) _twins = [NSMutableArray array];
    if (!_twinPill) { _twinPill = [UIView new]; _twinPill.layer.cornerCurve = kCACornerCurveContinuous; }
    if (_twinPill.superview != host) [host insertSubview:_twinPill atIndex:0];
    _twinPill.frame = _selPill.frame;
    _twinPill.layer.cornerRadius = _selPill.layer.cornerRadius;
    _twinPill.backgroundColor = _selPill.backgroundColor;
    _twinPill.alpha = _selPill.alpha;
    _twinPill.hidden = _selPill.hidden;
    while (_twins.count < _items.count) {
        UIView *tw = [UIView new];
        tw.userInteractionEnabled = NO;
        UIView *pill = [UIView new];
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        UIImageView *icon = [UIImageView new];
        UILabel *label = [UILabel new], *badge = [UILabel new];
        for (UIView *v in @[pill, icon, label, badge]) [tw addSubview:v];
        [host addSubview:tw];
        [_twins addObject:tw];
    }
    while (_twins.count > _items.count) { [_twins.lastObject removeFromSuperview]; [_twins removeLastObject]; }
    for (NSUInteger i = 0; i < _items.count; i++) {
        CLDM3Item *it = _items[i];
        UIView *tw = _twins[i];
        if (tw.superview != host) [host addSubview:tw];
        tw.hidden = it.hidden;
        if (it.hidden) continue;
        tw.bounds = it.bounds; tw.center = it.center; tw.transform = it.transform; tw.alpha = it.alpha;
        UIView *pill = tw.subviews[0];
        UIImageView *icon = (UIImageView *)tw.subviews[1];
        UILabel *label = (UILabel *)tw.subviews[2], *badge = (UILabel *)tw.subviews[3];
        // the «+» key and its accent edge
        pill.frame = it.pill.frame;
        pill.backgroundColor = it.pill.backgroundColor;
        pill.layer.cornerRadius = it.pill.layer.cornerRadius;
        pill.alpha = it.pill.alpha;
        pill.hidden = it.pill.hidden;
        CALayer *edge = nil, *myEdge = pill.layer.sublayers.firstObject;
        for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) edge = l;
        if (edge) {
            if (!myEdge) { myEdge = [CALayer layer]; [pill.layer insertSublayer:myEdge atIndex:0]; }
            myEdge.frame = edge.frame; myEdge.cornerRadius = edge.cornerRadius; myEdge.backgroundColor = edge.backgroundColor;
            myEdge.zPosition = edge.zPosition; myEdge.hidden = NO;
        } else myEdge.hidden = YES;
        // the icon (the profile's picture in its shape)
        if (!CGRectEqualToRect(icon.frame, it.icon.frame)) icon.frame = it.icon.frame;
        if (icon.image != it.icon.image) icon.image = it.icon.image;
        if (![icon.tintColor isEqual:it.icon.tintColor]) icon.tintColor = it.icon.tintColor;
        icon.contentMode = it.icon.contentMode;
        icon.alpha = it.icon.alpha;
        icon.hidden = it.icon.hidden;
        CAShapeLayer *shape = [it.icon.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)it.icon.layer.mask : nil;
        if (shape) {
            CAShapeLayer *mine = [icon.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)icon.layer.mask : nil;
            if (!mine) { mine = [CAShapeLayer layer]; icon.layer.mask = mine; }
            mine.frame = shape.frame;
            if (mine.path != shape.path) mine.path = shape.path;
        } else if (icon.layer.mask) icon.layer.mask = nil;
        CLDCopyLabel(label, it.label);
        CLDCopyLabel(badge, it.badge);
    }
}
- (UIView *)lensView { return _barLens; }
- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    if (hidden) _barLens.hidden = YES; else [self placeLens];
}
- (void)setAlpha:(CGFloat)alpha {
    [super setAlpha:alpha];
    // 2.1.16: the lens comes back with the bar's own alpha
    if (_barLens) { _barLens.fade = self.hidden ? 0 : alpha; if (alpha > 0.01) [self placeLens]; else _barLens.hidden = YES; }
}
- (void)removeFromSuperview {
    [_barLens removeFromSuperview];
    [super removeFromSuperview];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) {
        // off screen mid-trip or mid-hold: it comes back resting, never as a lens left hanging
        _barLens.hidden = YES; [_dropLink invalidate]; _dropLink = nil;
        _mHeld = NO; _tActive = NO; _mHold = 0;
        [self cutLens:CGRectNull];
    } else [self placeLens];
    [self didMoveToWindowForWorth];
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (previous && previous.userInterfaceStyle != self.traitCollection.userInterfaceStyle) {
        [self sync:NO];
    }
}
static UIColor *CLDBlendColor(UIColor *a, UIColor *b, CGFloat t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    if (![a getRed:&r1 green:&g1 blue:&b1 alpha:&a1] || ![b getRed:&r2 green:&g2 blue:&b2 alpha:&a2]) return t < 0.5 ? a : b;
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:a1 + (a2 - a1) * t];
}

// The tab under the drop is lit; the colour follows the drop as it slides (the reference's «lift»).
- (void)paintGlyphs {
    if (!_quietC || !_litC) return;
    CGFloat slot = MAX(1, [self slotWidth]);
    for (CLDM3Item *it in _items) {
        if (it.hidden || it.plus) continue;
        CGFloat lift = isnan(_mx) ? 0 : MAX(0, 1 - fabs(CGRectGetMidX(it.frame) - _mx) / slot);
        lift = round(lift * 20) / 20;
        UIColor *c = CLDBlendColor(_quietC, _litC, lift);
        if (!it.avatar && ![it.icon.tintColor isEqual:c]) it.icon.tintColor = c;
        if (![it.label.textColor isEqual:c]) it.label.textColor = c;
    }
}

- (void)startTrip {
    if (CLDBarDesign() != 1 || isnan(_mx) || _mHeld || !self.window) return;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        CLDM3Item *sel = [self selectedItem];
        if (sel) _mx = CGRectGetMidX(sel.frame);
        _tActive = NO;
        [self styleLayout];
        return;
    }
    _tActive = YES;
    _tStart = CACurrentMediaTime();
    _tFrom = _mx;
    _tHold0 = _mHold;
    [self kickDrop];
}
- (void)kickDrop {
    if (CLDBarDesign() != 1 || !self.window) return;
    if (!_dropLink) {
        _mTickAt = 0;
        _dropLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(dropTick:)];
        if (@available(iOS 15.0, *)) _dropLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
        [_dropLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
}

- (void)endDrop {
    [_dropLink invalidate];
    _dropLink = nil;
    _mHeld = NO;
    _mHold = 0;
    _tActive = NO;
    if (CLDBarDesign() != 1) { _barLens.hidden = YES; [self cutLens:CGRectNull]; }
    [self styleLayout];
}

// The reference's settleDrop, frame by frame.
- (void)dropTick:(CADisplayLink *)l {
    if (!self.window || CLDBarDesign() != 1) { [self endDrop]; return; }
    CFTimeInterval now = CACurrentMediaTime();
    double dt = _mTickAt > 0 ? MIN(0.064, MAX(0.001, now - _mTickAt)) : 1.0 / 60;
    _mTickAt = now;
    // a drag whose finger went away without an end or a cancel does not stay held (4 s)
    if (_mHeld && now - _mTouchedAt > 4.0) _mHeld = NO;
    CLDM3Item *sel = [self selectedItem];
    CGFloat goal = _mHeld ? _mDragX : sel ? CGRectGetMidX(sel.frame) : _mx;
    if (isnan(_mx)) _mx = goal;
    if (isnan(goal)) { [self endDrop]; return; }
    _mx += (goal - _mx) * (1 - exp(-dt / (_mHeld ? kDropFollow : kDropSlide)));
    // 2.1.44 (owner: «так и не сделано, что капля показывается, когда тапом между вкладками переключаешься»): a tap's trip
    // runs on the clock, not on easing toward the goal (that was over in a moment, and TikTok, busy opening the tab, ate
    // most of its frames): the drop rises into the lens where it was (0.14 s), goes over to the new tab (0.3–0.5 s, eased in
    // and out) and settles into its resting drop there (0.18 s).
    if (_tActive && !_mHeld) {
        double e = now - _tStart;
        const double lead = 0.06, grow = 0.14, fall = 0.18;
        CGFloat slots = MAX(1, fabs(goal - _tFrom) / MAX(1, [self slotWidth]));
        double T = 0.26 + 0.06 * MIN(4, slots);
        double pr = MIN(1, MAX(0, (e - lead) / T));
        double ease = pr < 0.5 ? 4 * pr * pr * pr : 1 - pow(-2 * pr + 2, 3) / 2;
        _mx = _tFrom + (goal - _tFrom) * ease;
        if (e < lead + T) _mHold = _tHold0 + (1 - _tHold0) * (1 - pow(1 - MIN(1, e / grow), 3));
        else { double q = MIN(1, (e - lead - T) / fall); _mHold = 1 - (q < 0.5 ? 2 * q * q : 1 - pow(-2 * q + 2, 2) / 2); }
        BOOL done = e >= lead + T + fall;
        if (done) { _tActive = NO; _mx = goal; _mHold = 0; }
        [self placeRestDrop];
        [self paintGlyphs];
        if (done) { [_dropLink invalidate]; _dropLink = nil; }
        return;
    }
    CGFloat want = _mHeld ? 1 : 0;
    _mHold += (want - _mHold) * (1 - exp(-dt / kDropGrow));
    BOOL moving = fabs(goal - _mx) > 0.5 || fabs(want - _mHold) > 0.01;
    if (!moving) { _mx = goal; _mHold = want; }
    [self placeRestDrop];   // and the lens over it
    [self paintGlyphs];
    if (!moving && !_mHeld) { [_dropLink invalidate]; _dropLink = nil; }
}

- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (CLDBarDesign() != 1) return;
    CGPoint p = [g locationInView:self];
    CGRect b = self.bounds;
    _mTouchedAt = CACurrentMediaTime();
    switch (g.state) {
        case UIGestureRecognizerStateBegan:
            _mFrom = [self selectedItem];   // only the open tab's drop is held
            if (!_mFrom) return;
            _tActive = NO;
            _mHeld = YES; _mMoved = NO;
            _mDragX = _mDownX = p.x;
            [self kickDrop];
            {   // once a minute at most, for the developer report
                static CFTimeInterval said;
                if (_mTouchedAt - said > 60) { said = _mTouchedAt; CLDLog(@"lg drop: held on tab %ld", (long)_selected); }
            }
            break;
        case UIGestureRecognizerStateChanged:
            if (!_mHeld) return;
            if (fabs(p.x - _mDownX) > 8) _mMoved = YES;   // the system's touch slop
            _mDragX = MAX(CGRectGetMinX(b), MIN(CGRectGetMaxX(b), p.x));   // to the bar's very ends
            [self kickDrop];
            break;
        case UIGestureRecognizerStateEnded: {
            if (!_mHeld) return;
            _mHeld = NO;
            CLDM3Item *over = [self itemAtX:_mDragX], *from = _mFrom;
            [self kickDrop];
            if (!_mMoved || !over || over == from) { if (from) [self tapped:from]; }   // not moved: the open tab's own tap
            else if (!over.plus) { _fromDrop = YES; [self tapped:over]; _fromDrop = NO; }
            break;
        }
        default:
            _mHeld = NO;
            [self kickDrop];
            break;
    }
}

- (CLDM3Item *)makeItem {
    CLDM3Item *it = [CLDM3Item new];
    it.pill = [UIView new];
    it.pill.userInteractionEnabled = NO;
    it.pill.layer.cornerCurve = kCACornerCurveContinuous;
    it.icon = [UIImageView new];
    it.icon.contentMode = UIViewContentModeScaleAspectFit;
    it.label = [UILabel new];
    it.label.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    it.label.adjustsFontSizeToFitWidth = YES;
    it.label.minimumScaleFactor = 0.75;
    it.badge = [UILabel new];
    it.badge.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
    it.badge.textColor = UIColor.whiteColor;
    it.badge.textAlignment = NSTextAlignmentCenter;
    it.badge.clipsToBounds = YES;
    it.clipsToBounds = YES;   // a shrinking tab cuts its title off, as in the reference
    for (UIView *v in @[it.pill, it.icon, it.label, it.badge]) [it addSubview:v];
    [it addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    return it;
}

- (CLDM3Item *)plusItem {
    for (CLDM3Item *it in _items) if (it.plus) return it;
    return nil;
}

// Touches on the capsule's background fall through (TikTok's "+" sits above it).
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    return v == self || v == _content ? nil : v;
}

- (void)tapped:(CLDM3Item *)it {
    UIView *src = it.source;
    if (!src) return;
    // The switch animation starts from the tap itself, before TikTok is told: waiting for
    // TikTok to report the new tab left the animation inside its own (animation-less)
    // transition code, or on a fresh bar — it never played. TikTok's later report then
    // matches and changes nothing; if TikTok refuses the tab, its report moves us back.
    NSInteger idx = (NSInteger)[_items indexOfObject:it];
    // 2.1.1 (owner: «тап на уже активную вкладку: текст дёргается; должно быть только тактильное нажатие + небольшое
    // увеличение и плавное возвращение»): the open tab answers with a light tap of the Taptic Engine and a short
    // swell; its title holds still while TikTok refreshes behind it.
    if (!it.plus && idx != NSNotFound && idx == _selected) {
        _freezeUntil = CACurrentMediaTime() + 1.4;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        [it.layer removeAllAnimations];
        [UIView animateWithDuration:0.11 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ it.transform = CGAffineTransformMakeScale(1.07, 1.07); }
                         completion:^(__unused BOOL f) {
            [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0
                                options:UIViewAnimationOptionAllowUserInteraction animations:^{ it.transform = CGAffineTransformIdentity; } completion:nil];
        }];
        CLDTabTap(src);
        return;
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (!it.plus && idx != NSNotFound && idx != _selected && _selected >= 0) {
        NSInteger old = _selected;
        _pickedAt = CACurrentMediaTime();
        _selected = idx;   // gLastSelected stays: a bar TikTok re-creates now still animates old → new
        NSArray<UIView *> *btns = self.tabBar ? CLDTabButtons(self.tabBar) : nil;
        if (btns.count == _items.count) [self fill:btns];
        [self switchFrom:old];
    }
    NSInteger dsn = CLDBarDesign();
    // 2.1.39 (owner: «при переходе между вкладками текст и картинки на таббаре трясутся»): with Liquid Glass the tapped tab
    // shrank to 0.9 and came back on a bouncy spring (damping 0.5) while TikTok laid the bar out under it. Neither Telegram
    // nor the reference moves a tab on a tap: only the drop goes over.
    if (dsn == 1) { if (it.plus) CLDPlusTap(src); else CLDTabTap(src);
        __weak typeof(self) wd = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wd sync:YES]; });
        return; }
    CGFloat squeeze = dsn == 2 ? 0.95 : dsn == 1 ? 0.9 : 0.92;
    [UIView animateWithDuration:dsn == 2 ? 0.08 : 0.12 animations:^{ it.transform = CGAffineTransformMakeScale(squeeze, squeeze); }
                     completion:^(__unused BOOL f) {
        if (dsn == 2) {
            [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ it.transform = CGAffineTransformIdentity; } completion:nil];
            return;
        }
        [UIView animateWithDuration:dsn == 1 ? 0.45 : 0.3 delay:0 usingSpringWithDamping:dsn == 1 ? 0.5 : 0.55 initialSpringVelocity:0.6 options:0
                         animations:^{ it.transform = CGAffineTransformIdentity; } completion:nil];
    }];
    if (it.plus) CLDPlusTap(src); else CLDTabTap(src);
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws sync:YES]; });
}

- (void)sync:(BOOL)animated {
    UIView *bar = self.tabBar;
    if (!bar) return;
    NSArray<UIView *> *btns = CLDTabButtons(bar);
    if (!btns.count) return;
    while (_items.count < btns.count) { CLDM3Item *it = [self makeItem]; [_content addSubview:it]; [_items addObject:it]; }
    while (_items.count > btns.count) { [_items.lastObject removeFromSuperview]; [_items removeLastObject]; }

    NSInteger sel = [self selectionIn:btns];
    if (sel < 0) for (NSUInteger i = 0; i < btns.count; i++)
        if ([btns[i] isKindOfClass:UIControl.class] && ((UIControl *)btns[i]).isSelected) sel = (NSInteger)i;
    if (sel < 0) sel = _selected >= 0 ? _selected : 0;

    // A tab switch: TikTok reports it from inside its own layout / transition code, often
    // under +[UIView performWithoutAnimation:] — an animation started there finishes
    // instantly (the pill just jumped). So the flow starts on the next run-loop turn,
    // outside TikTok's call; until then the bar keeps showing the old tab.
    if (_selected >= 0 && sel != _selected) {
        if (_switchPending) return;
        _switchPending = YES;
        __weak typeof(self) ws = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDM3TabBar *s = ws;
            if (!s) return;
            s->_switchPending = NO;
            NSArray<UIView *> *now = CLDTabButtons(s.tabBar);
            NSInteger cur = [s selectionIn:now];
            if (cur < 0 || cur == s->_selected) return;
            // 2.1.45 (owner: «при переключении вкладок на стеклянном таббаре на секунду пропадает иконка выбранной вкладки»):
            // right after a tap TikTok still reports the tab it is leaving; the bar went back to it and over again (the open
            // tab's icon blinked, the drop made a second trip). Its report is believed again 0.8 s after the tap.
            if (CACurrentMediaTime() - s->_pickedAt < 0.8) {
                __weak CLDM3TabBar *again = s;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.85 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [again sync:YES]; });
                return;
            }
            NSInteger old = s->_selected;
            s->_selected = cur;
            gLastSelected = cur;
            [s fill:now];
            [s switchFrom:old];
        });
        return;
    }
    if (_selected < 0 && gLastSelected >= 0 && gLastSelected != sel && gLastSelected < (NSInteger)_items.count
        && !_items[gLastSelected].plus && !CGRectIsEmpty(self.bounds)) {
        // A new bar for the same app (TikTok re-creates it on some tab switches): play the
        // switch from the tab the old bar showed.
        _selected = gLastSelected;
        [self fill:btns];
        [self layoutItems];
        [self showSelection];
        NSInteger old = _selected;
        _selected = sel;
        gLastSelected = sel;
        [self fill:btns];
        [self switchFrom:old];
        return;
    }
    BOOL first = _selected < 0;
    _selected = sel;
    gLastSelected = sel;
    [self fill:btns];
    if (_animating) return;
    BOOL resized = !CGRectEqualToRect(_lastBounds, self.bounds);
    if (first || resized || !_lastSig || ![_lastSig isEqualToString:_sig]) {
        _lastBounds = self.bounds;
        _lastSig = _sig;
        if (first || resized) {
            [self layoutItems];
            [self showSelection];
            return;
        }
        // 2.1.1: during a re-tap's settle nothing moves at all (the owner saw the title jitter).
        if (CACurrentMediaTime() < _freezeUntil) return;
        // Same tab, new content (re-tapping «Главная» changes its title / status for a
        // moment): eased, never a jump.
        BOOL was = UIView.areAnimationsEnabled;
        [UIView setAnimationsEnabled:YES];
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ [self layoutItems]; [self showSelection]; } completion:nil];
        [UIView setAnimationsEnabled:was];
    }
}

// Pill and title on the selected tab only (no animation).
- (void)showSelection {
    for (NSUInteger i = 0; i < _items.count; i++) {
        CLDM3Item *it = _items[i];
        if (it.plus) continue;
        BOOL on = (NSInteger)i == _selected;
        BOOL glass = CLDBarDesign() == 1;   // Liquid Glass: every title shows, the pill is the bar's own (_selPill)
        it.pill.alpha = on && !glass ? 1 : 0;
        it.label.alpha = on || glass ? 1 : 0;
    }
}

// 2.1.19 (owner: «после того как приложение было в фоне… таббар на вкладке, в которой ты был перед выходом, а само
// приложение в рекомендациях»): TikTok's buttons often have no view controller of their own, and after TikTok puts its
// root back on Home by itself their «selected» flag stays on the old tab. The tab TikTok really shows is then told by
// the screen its tab controller has selected (its class: feed, friends, inbox, profile, shop).
static NSInteger CLDRoleOfScreen(UIViewController *vc) {
    for (int d = 0; vc && d < 3; d++) {
        NSString *n = NSStringFromClass(vc.class);
        if ([n containsString:@"Profile"]) return 3;
        if ([n containsString:@"Inbox"] || [n containsString:@"Notification"] || [n containsString:@"Message"]) return 2;
        if ([n containsString:@"Friend"] || [n containsString:@"Following"]) return 1;
        if ([n containsString:@"Shop"] || [n containsString:@"Mall"] || [n containsString:@"ECM"]) return 4;
        if ([n containsString:@"Feed"] || [n containsString:@"Home"]) return 0;
        vc = [vc isKindOfClass:UINavigationController.class] ? ((UINavigationController *)vc).viewControllers.firstObject
                                                              : vc.childViewControllers.firstObject;
    }
    return -1;
}
static NSInteger CLDShownTab(UITabBarController *tbc, NSArray<UIView *> *btns) {
    if (!tbc) return -1;
    for (NSUInteger i = 0; i < btns.count; i++) {
        id vc = CLDKV(btns[i], @"viewController");
        if (vc && vc == tbc.selectedViewController) return (NSInteger)i;
    }
    NSInteger role = CLDRoleOfScreen(tbc.selectedViewController);
    if (role < 0) return -1;
    for (NSUInteger i = 0; i < btns.count; i++) if (CLDTabRole(CLDTabTitle(btns[i])) == role) return (NSInteger)i;
    return -1;
}
- (NSInteger)selectionIn:(NSArray<UIView *> *)btns {
    NSInteger shown = CLDShownTab(CLDTabController(self.tabBar), btns);
    if (shown >= 0) return shown;
    for (NSUInteger i = 0; i < btns.count; i++)
        if ([btns[i] isKindOfClass:UIControl.class] && ((UIControl *)btns[i]).isSelected) return (NSInteger)i;
    return -1;
}

// SF Symbols are looked up once per name (sync runs on every tab bar layout).
static UIImage *CLDSymbol(NSString *name, CGFloat size, UIImageSymbolWeight w) {
    static NSMutableDictionary<NSString *, UIImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSString *k = [NSString stringWithFormat:@"%@|%.0f|%ld", name, size, (long)w];
    UIImage *img = cache[k];
    if (!img) {
        img = [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:w]];
        if (img) cache[k] = img;
    }
    return img;
}

// Contents of every item for the current selection; _sig sums up what was drawn, so a
// layout pass with nothing new skips the relayout.
- (void)fill:(NSArray<UIView *> *)btns {
    NSInteger sel = _selected;
    NSInteger design = CLDBarDesign();
    [self buildStyle];
    if (!self.layer.name.length) self.layer.name = @"cld.m3bar";
    CLDTheme *th = CLDTheme.shared;
    NSInteger selRole = sel >= 0 && sel < (NSInteger)btns.count ? CLDTabRole(CLDTabTitle(btns[sel])) : 0;
    BOOL m3Light = (design == 0 && selRole != 0 && selRole != 1 && self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight);
    UIColor *iconC = CLDTone(0.06, 0.82), *labelC = CLDTone(0.05, 0.95), *selIconC = labelC, *pillC = CLDTone(0.22, 0.32);
    if (design == 1) {
        // Liquid Glass (2.1.6, owner: «к нему не должен применяться акцент», «в светлой теме в профиле просто не видно
        // текст»): no accent anywhere. Over the video feeds the glass is dark with white glyphs; on the other tabs it
        // follows TikTok's theme, so a light profile gets light glass with dark glyphs.
        BOOL light = selRole != 0 && selRole != 1 && self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
        if (light != _glassLight || !_selPill.backgroundColor) {
            _glassLight = light;
            _glassBG.overrideUserInterfaceStyle = light ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
            if (_glassBG && !CLDTheme.hasNativeGlass)
                _glassBG.effect = [UIBlurEffect effectWithStyle:light ? UIBlurEffectStyleSystemUltraThinMaterialLight : UIBlurEffectStyleSystemUltraThinMaterialDark];
            // 2.1.12 (the reference's look): a faint tint over the live blur, the resting drop a little lighter (darker on light).
            // 2.1.37: Telegram tints its glass with the page's colour; lighter here, so the blur under it shows
            // 2.1.38: the reference's tint — the surface's colour (the page mixed 7 % toward the ink) at 0x2E (18 %)
            // 2.1.39: exactly the reference's surface (the page 7 % toward the ink: white 0.93 on light, 0.07 on dark) at 0x2E
            // live, 0x18 plain (2.1.41)
            [self applyMaterial];
            _selPill.backgroundColor = light ? [UIColor colorWithWhite:0 alpha:20.0 / 255] : [UIColor colorWithWhite:1 alpha:34.0 / 255];
        }
        self.backgroundColor = UIColor.clearColor;
        self.layer.borderWidth = 0;   // the lit rim (CLDBarEdge) is the edge
        UIColor *ink = light ? [UIColor colorWithWhite:0.06 alpha:1] : UIColor.whiteColor;
        iconC = [ink colorWithAlphaComponent:0.86];
        labelC = iconC;
        // 2.1.10/2.1.11: the open tab takes the mod's accent blended toward ink for crisp legibility on glass
        // (grey accents stay pure ink).
        {
            CGFloat ah = 0, as = 0, ab = 0, aa = 1;
            [CLDTheme.shared.accentBright getHue:&ah saturation:&as brightness:&ab alpha:&aa];
            if (as < 0.08) {
                selIconC = ink;
            } else {
                UIColor *adj = [UIColor colorWithHue:ah saturation:MIN(1, MAX(0.45, as)) brightness:light ? MIN(0.75, MAX(0.45, ab)) : MAX(0.78, ab) alpha:1];
                CGFloat ar = 0, ag = 0, ab2 = 0, aa2 = 1, ir = 0, ig = 0, ib = 0, ia = 1;
                [adj getRed:&ar green:&ag blue:&ab2 alpha:&aa2];
                [ink getRed:&ir green:&ig blue:&ib alpha:&ia];
                selIconC = [UIColor colorWithRed:ar + (ir - ar) * 0.4 green:ag + (ig - ag) * 0.4 blue:ab2 + (ib - ab2) * 0.4 alpha:1];
            }
        }
        _quietC = iconC;
        _litC = selIconC;
        pillC = UIColor.clearColor;
    } else if (design == 2) {   // Nothing UI: ink and paper
        BOOL light = th.nothingLight;
        self.backgroundColor = light ? [UIColor colorWithWhite:0.98 alpha:0.97] : [UIColor colorWithWhite:0.02 alpha:0.94];
        self.layer.borderWidth = 1;
        self.layer.borderColor = th.hairline.CGColor;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.0;
        UIColor *ink = th.textPrimary;
        iconC = [ink colorWithAlphaComponent:0.55]; labelC = th.bg; selIconC = th.bg; pillC = ink;
    } else if (design == CLDDesignNewYear) {   // New Year: deep festive evergreen/midnight capsule with balanced golden-frost rim + snow cap
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        self.backgroundColor = [[CLDTheme colorFromHex:pal.surface] colorWithAlphaComponent:0.95];
        self.layer.borderWidth = 1.05;
        self.layer.borderColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.46].CGColor;
        self.layer.shadowColor = [CLDTheme colorFromHex:pal.accent].CGColor;
        self.layer.shadowOpacity = 0.18;
        iconC = [[CLDTheme colorFromHex:pal.frost] colorWithAlphaComponent:0.86];
        labelC = [CLDTheme colorFromHex:pal.pillFg];
        selIconC = [CLDTheme colorFromHex:pal.pillFg];
        pillC = [CLDTheme colorFromHex:pal.pillBg];
    } else if (m3Light) {
        // Material 3 on light non-video tabs (Profile, Inbox, Shop): elevated light tonal capsule with dark ink.
        self.layer.borderWidth = 0.85;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.12;
        self.backgroundColor = [CLDTone(0.07, 0.98) colorWithAlphaComponent:0.96];
        self.layer.borderColor = [CLDTone(0.22, 0.86) colorWithAlphaComponent:0.80].CGColor;
        iconC = [CLDTone(0.24, 0.28) colorWithAlphaComponent:0.82];
        labelC = CLDTone(0.55, 0.18);
        selIconC = labelC;
        pillC = [th.accentBright colorWithAlphaComponent:0.24];
    } else {
        self.layer.borderWidth = 1;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.25;
        self.backgroundColor = CLDAdaptiveTone(0.2, 0.92) ?: CLDTone(0.20, 0.17);
        self.layer.borderColor = (CLDAdaptiveTone(0.38, 1) ?: CLDTone(0.16, 0.30)).CGColor;
    }
    CLDNewYearApplySnowCap(self, self.layer.cornerRadius > 0 ? self.layer.cornerRadius : 24, 5.8, design == CLDDesignNewYear);
    NSArray *outline = @[@"house", @"person.2", @"envelope", @"person", @"bag", @"magnifyingglass"];
    NSArray *filled = @[@"house.fill", @"person.2.fill", @"envelope.fill", @"person.fill", @"bag.fill", @"magnifyingglass"];
    NSMutableString *sig = [NSMutableString stringWithFormat:@"%ld|%d|%.3f|%@|d%ld%d%d%d|ny%ld%d",
                            (long)sel, gAvatar != nil, CLDAccentHue(), CLDAdaptiveColor(), (long)design, th.nothingLight, _glassLight, m3Light,
                            (long)(design == CLDDesignNewYear ? CLDNewYearPaletteIndex() : -1),
                            (int)(design == CLDDesignNewYear ? CLDNewYearFrostEnabled() : 0)];
    for (NSUInteger i = 0; i < btns.count && i < _items.count; i++) {
        CLDM3Item *it = _items[i];
        UIView *b = btns[i];
        it.source = b;
        NSString *title = CLDTabTitle(b);
        it.plus = CLDIsPlus(b, title);
        it.userInteractionEnabled = !it.plus;   // TikTok's own "+" lies on top of it (see the bar hook)
        NSInteger role = CLDTabRole(title);
        it.avatar = role == 3 && gAvatar;
        BOOL on = (NSInteger)i == sel && !it.plus;
        // Kept on every tab (a closing one fades it out); TikTok blanks the home title while
        // it refreshes — the last real title stays.
        // 2.1.1: while a re-tap settles, TikTok's momentary title («Обновить» / a spinner state) is not taken.
        if (CACurrentMediaTime() < _freezeUntil && it.label.text.length) title = it.label.text;
        it.label.text = it.plus ? nil : (title.length ? title : it.label.text);
        if (!it.pill.layer.name.length) it.pill.layer.name = @"cld.m3pill";
        if (!it.plus) it.pill.backgroundColor = pillC;
        it.label.textColor = design == 1 ? (on ? selIconC : iconC) : labelC;
        // Liquid Glass: every tab keeps a small title under its icon (iOS 26 / the owner's video 1).
        // 2.1.39: one weight for every title (the reference): the open tab's title turning semibold changed its width and
        // the letters shifted at every switch
        UIFont *tf = design == 1 ? [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium] : [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        if (![it.label.font isEqual:tf]) it.label.font = tf;
        it.label.textAlignment = design == 1 ? NSTextAlignmentCenter : NSTextAlignmentNatural;
        // 2.1.44: no shadows on the glass bar's glyphs (the reference has none; each shadow was drawn off screen again with
        // every change of the glyph's colour while the drop moved)
        BOOL glyphShadow = NO;
        it.label.layer.shadowOpacity = glyphShadow ? 0.35 : 0;
        it.label.layer.shadowRadius = 3;
        it.label.layer.shadowOffset = CGSizeZero;
        it.icon.layer.shadowOpacity = glyphShadow ? 0.3 : 0;
        it.icon.layer.shadowRadius = 3;
        it.icon.layer.shadowOffset = CGSizeZero;
        // 2.1.9: a glyph with its soft shadow is drawn once and kept as a picture (it changes only with the tab).
        CGFloat scr = UIScreen.mainScreen.scale;
        it.label.layer.rasterizationScale = scr; it.label.layer.shouldRasterize = glyphShadow;
        it.icon.layer.rasterizationScale = scr; it.icon.layer.shouldRasterize = glyphShadow && !it.avatar;
        it.accessibilityLabel = title.length ? title : (it.plus ? @"Создать" : nil);
        it.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
        if (it.plus) {
            it.icon.image = CLDSymbol(@"plus", 22, UIImageSymbolWeightSemibold);
            // Liquid Glass: «+» is a solid key in the ink of the glyphs (white on dark glass, black on light).
            if (design == CLDDesignNewYear) {
                CLDNewYearPalette pal = CLDNewYearCurrentPalette();
                it.icon.tintColor = [CLDTheme colorFromHex:pal.frost];
                it.pill.backgroundColor = [CLDTheme colorFromHex:pal.secondary];
                it.pill.layer.borderWidth = 1.2;
                it.pill.layer.borderColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.82].CGColor;
            } else {
                it.pill.layer.borderWidth = 0;
                it.icon.tintColor = design == 1 ? (_glassLight ? UIColor.whiteColor : UIColor.blackColor)
                                  : design == 2 ? th.bg
                                  : m3Light ? UIColor.whiteColor : CLDTone(0.60, 0.16);
                it.pill.backgroundColor = design == 1 ? (_glassLight ? [UIColor colorWithWhite:0.08 alpha:0.92] : [UIColor colorWithWhite:1 alpha:0.94])
                                        : design == 2 ? th.textPrimary
                                        : m3Light ? CLDTone(0.32, 0.18) : CLDTone(0.12, 0.94);
            }
            // 2.1.24: Liquid Glass — the reference's «+»: the key in the glyphs' ink with the accent showing at its two sides
            CALayer *edge = nil;
            for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) edge = l;
            if (design == 1) {
                if (!edge) { edge = [CALayer layer]; edge.name = @"cld.plusEdge"; [it.pill.layer insertSublayer:edge atIndex:0]; }
                CGFloat r = 0, g = 0, bl = 0, a = 1, ik = _glassLight ? 0 : 1;
                [th.accentBright getRed:&r green:&g blue:&bl alpha:&a];
                edge.backgroundColor = [UIColor colorWithRed:r + (ik - r) * 0.4 green:g + (ik - g) * 0.4 blue:bl + (ik - bl) * 0.4 alpha:1].CGColor;
            } else [edge removeFromSuperlayer];
        } else if (it.avatar) {
            it.pill.layer.borderWidth = (design == CLDDesignNewYear && on) ? 1.0 : 0;
            if (design == CLDDesignNewYear && on) {
                it.pill.layer.borderColor = [[CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent] colorWithAlphaComponent:0.70].CGColor;
            }
            it.icon.image = gAvatar;
        } else {
            it.pill.layer.borderWidth = (design == CLDDesignNewYear && on) ? 1.0 : 0;
            if (design == CLDDesignNewYear && on) {
                it.pill.layer.borderColor = [[CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent] colorWithAlphaComponent:0.70].CGColor;
            }
            UIImage *ny = (design == CLDDesignNewYear && role >= 0 && role <= 3) ? CLDNewYearTabIcon(role, on, 27) : nil;
            if (ny) {
                it.icon.image = ny;
                it.icon.tintColor = nil;
            } else {
                // 2.1.24: Material 3 and Liquid Glass draw the reference's own tab icons (Material Symbols); Nothing keeps its own
                UIImage *g = design != 2 ? CLDTabGlyph(role, on, 24) : nil;
                it.icon.image = g ?: CLDSymbol(role >= 0 ? (on ? filled : outline)[role] : @"circle", 22, UIImageSymbolWeightRegular);
                it.icon.tintColor = on ? selIconC : iconC;
            }
        }
        // Unread count from TikTok's own button.
        NSArray *ur = objc_getAssociatedObject(b, kUnreadKey);
        BOOL show = [ur.firstObject boolValue];
        NSInteger count = [ur.lastObject integerValue];
        if (count < 0 || count > 100000) count = 0;
        // 2.1.8 (owner: «на новом таббаре пусть вместо точки отображается количество сообщений во входящих»): TikTok
        // gives the Inbox tab only a dot; the number is the sum of the chats' unread messages.
        if (role == 2 && show && count == 0) count = CLDInboxUnreadCount();
        it.badge.hidden = !show;
        it.badge.text = count > 0 ? (count > 99 ? @"99+" : [NSString stringWithFormat:@"%ld", (long)count]) : nil;
        it.badge.backgroundColor = design == 2 ? th.nothingRed
                                 : design == CLDDesignNewYear ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().secondary]
                                 : design == 1 ? UIColor.systemRedColor : CLDTheme.shared.accentBright;
        it.badge.layer.borderWidth = (design == CLDDesignNewYear) ? 0.9 : 0;
        if (design == CLDDesignNewYear) it.badge.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.85].CGColor;
        // Nothing UI's signature: a small red dot on the selected tab's ink pill.
        UIView *dot = [it.pill viewWithTag:4242];
        if (design == 2 && !it.plus) {
            if (!dot) { dot = [UIView new]; dot.tag = 4242; dot.userInteractionEnabled = NO; [it.pill addSubview:dot]; }
            dot.backgroundColor = th.nothingRed;
            dot.hidden = NO;
        } else dot.hidden = YES;
        [sig appendFormat:@"|%@%d%d%ld", title, it.plus, show, (long)count];
    }
    _sig = sig;
    if (CLDNeedsAvatar(btns)) CLDLoadAvatar(^{ [self sync:NO]; });
}

// Tab switch, as in the reference video: the old tab's pill shrinks back to an icon (its
// title clipped off and fading), the new tab opens into a pill with its title, the others
// slide over, all in one spring. TikTok switches tabs with UIKit animations off, which
// made the old animation finish instantly: they are switched back on for this one.
- (void)switchFrom:(NSInteger)old {
    NSInteger sel = _selected;
    CLDM3Item *from = old >= 0 && old < (NSInteger)_items.count && !_items[old].plus ? _items[old] : nil;
    CLDM3Item *to = sel >= 0 && sel < (NSInteger)_items.count && !_items[sel].plus ? _items[sel] : nil;
    if (from == to) from = nil;
    if (CLDBarDesign() == 1) {
        // Liquid Glass: the tabs keep their places; the drop slides over to the open tab (the reference: 90 ms easing).
        [self layoutItems];
        [self showSelection];
        if (!_mHeld && !_fromDrop) [self startTrip]; else [self kickDrop];
        [self checkWorth];
        return;
    }
    to.pill.alpha = 1;
    to.label.alpha = 0;
    _animating = YES;
    NSUInteger gen = ++_animGen;
    BOOL was = UIView.areAnimationsEnabled;
    CLDLog(@"m3 tabbar: switch %ld -> %ld (animations were %d)", (long)old, (long)sel, was);
    [UIView setAnimationsEnabled:YES];
    [CATransaction begin];
    [CATransaction setDisableActions:NO];
    [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ [self layoutItems]; }
                     completion:^(__unused BOOL f) {
                         if (self->_animGen == gen) { self->_animating = NO; [self setNeedsLayout]; }
                     }];
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ from.pill.alpha = 0; from.label.alpha = 0; } completion:nil];
    [UIView animateWithDuration:0.2 delay:0.06 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ to.label.alpha = 1; } completion:nil];
    [CATransaction commit];
    [UIView setAnimationsEnabled:was];
}

// The account's avatar in the chosen shape (turning with it), and the unread badge on the icon's corner.
- (void)finishItem:(CLDM3Item *)it {
    static const void *kAvatarMaskSigKey = &kAvatarMaskSigKey;
    if (it.avatar) {
        NSInteger shape = [CLDSettings.shared integerForKey:@"avatar.shape"];
        BOOL spin = [CLDSettings.shared boolForKey:@"avatar.spin"] && [CLDSettings.shared boolForKey:@"feature.avatarShape"] && shape != 0;
        double secs = [[CLDSettings.shared objectForKey:@"avatar.spinSpeed"] doubleValue];
        secs = (secs >= 1 && secs <= 30) ? secs : 8;
        CGRect ib = it.icon.bounds;
        NSString *maskSig = [NSString stringWithFormat:@"%ld|%d|%.1f|%.1f|%.1f", (long)shape, spin, secs, ib.size.width, ib.size.height];
        NSString *prevSig = objc_getAssociatedObject(it.icon, kAvatarMaskSigKey);
        if (![prevSig isEqualToString:maskSig] || ![it.icon.layer.mask isKindOfClass:CAShapeLayer.class]) {
            CAShapeLayer *m = [it.icon.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)it.icon.layer.mask : [CAShapeLayer layer];
            m.frame = ib;
            m.path = (spin ? [CLDShapes spinPathForShape:shape inRect:ib] : [CLDShapes avatarPathForShape:shape inRect:ib]).CGPath;
            [CLDShapes spinLayer:m seconds:secs on:spin base:it.icon.layer];   // the tab's avatar turns too (0.46)
            if (it.icon.layer.mask != m) it.icon.layer.mask = m;
            objc_setAssociatedObject(it.icon, kAvatarMaskSigKey, maskSig, OBJC_ASSOCIATION_COPY_NONATOMIC);
        }
        it.icon.contentMode = UIViewContentModeScaleAspectFill;
    } else {
        if (it.icon.layer.mask) {
            it.icon.layer.mask = nil;
            objc_setAssociatedObject(it.icon, kAvatarMaskSigKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        }
        it.icon.contentMode = UIViewContentModeScaleAspectFit;
    }
    CGFloat bw = MAX(16, [it.badge sizeThatFits:CGSizeMake(60, 16)].width + 8);
    if (!it.badge.text) bw = 9;
    it.badge.frame = CGRectMake(CGRectGetMaxX(it.icon.frame) - bw / 2.0 - 2, MAX(0.0, CGRectGetMinY(it.icon.frame) - 4), bw, it.badge.text ? 16 : 9);
    it.badge.layer.cornerRadius = it.badge.bounds.size.height / 2.0;
}

// Liquid Glass (2.1.6, video 1): equal slots, each an icon with its title under it; «+» a key in the middle.
- (void)layoutGlassItems {
    // 2.1.38 (owner: «при переходе между вкладками текст и картинки на таббаре трясутся»): TikTok lays its bar out inside
    // its own tab-switch animation, and our frames went along with it, sliding from where they were. Laid out flat.
    [UIView performWithoutAnimation:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [self layoutGlassItemsNow];
        [CATransaction commit];
    }];
}
- (void)layoutGlassItemsNow {
    CGRect b = self.bounds;
    self.layer.cornerRadius = b.size.height / 2.0;
    NSInteger plusMode = CLDPlusMode();
    NSUInteger n = 0;
    for (CLDM3Item *it in _items) if (!it.plus || plusMode == 0) n++;
    if (!n) return;
    // 2.1.24 (the reference's glass bar): 4 pt inside the capsule, an icon of 24, 2 pt, the name in 10.5 pt
    CGFloat pad = 4, h = b.size.height, slot = (b.size.width - pad * 2) / n;
    CGFloat iconS = 24, gap = 2, labelH = 13, top = floor((h - (iconS + gap + labelH)) / 2.0);
    CGFloat x = pad;
    for (CLDM3Item *it in _items) {
        it.icon.transform = CGAffineTransformIdentity;   // frames are set on unscaled glyphs (the drop scales them again)
        it.label.transform = CGAffineTransformIdentity;
        BOOL gone = it.plus && plusMode != 0;
        it.hidden = gone;
        if (gone) { it.bounds = CGRectMake(0, 0, 0, h); it.center = CGPointMake(x, h / 2); continue; }
        // bounds and centre, not the frame: a re-tapped tab may be mid-swell (a transform) when TikTok lays the bar out
        it.bounds = CGRectMake(0, 0, slot, h);
        it.center = CGPointMake(x + slot / 2, h / 2);
        if (it.plus) {
            // 2.1.24: the reference's key — 40 × 30 in ink, radius 11, the accent 4 pt out at each side (48 wide in all)
            CGFloat pw = MIN(slot - 12, 40), ph = MIN(30, h - 18);
            it.pill.frame = CGRectMake((slot - pw) / 2.0, (h - ph) / 2.0, pw, ph);
            it.pill.layer.cornerRadius = 11;
            it.pill.clipsToBounds = NO;
            for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) {
                l.frame = CGRectInset(it.pill.bounds, -4, 0);
                l.cornerRadius = 11;
                l.zPosition = -1;
            }
            it.pill.alpha = 1;
            it.icon.frame = CGRectMake((slot - 20) / 2.0, (h - 20) / 2.0, 20, 20);
            it.label.frame = CGRectZero;
        } else {
            it.pill.alpha = 0;
            CGFloat s = it.avatar ? 26 : iconS;
            it.icon.frame = CGRectMake((slot - s) / 2.0, top - (s - iconS) / 2.0, s, s);
            it.label.frame = CGRectMake(2, top + iconS + gap, slot - 4, labelH);
        }
        [self finishItem:it];
        x += slot;
    }
    [self styleLayout];
    CLDM3Item *plus = [self plusItem];
    UIView *src = plus.source;
    if (src && self.tabBar && objc_getAssociatedObject(src, kGhostKey)) {
        CLDMoveGhost(src, [self plusTargetInBar]);
        if (!CGRectIsEmpty(gPlusTopRect)) gPlusButton = src;
    }
}

- (void)layoutItems {
    if (CLDBarDesign() == 1) { [self layoutGlassItems]; return; }
    CGRect b = self.bounds;
    self.layer.cornerRadius = b.size.height / 2.0;
    NSUInteger n = _items.count;
    if (!n) return;
    CGFloat pad = b.size.height >= 56 ? 7 : 4, h = b.size.height - pad * 2, plusW = 54, iconS = 26;
    CGFloat selW = 0;
    NSUInteger plain = 0;
    for (NSUInteger i = 0; i < n; i++) {
        CLDM3Item *it = _items[i];
        if (it.plus) continue;
        if ((NSInteger)i == _selected) {
            CGFloat lw = it.label.text.length ? ceil([it.label sizeThatFits:CGSizeMake(200, 30)].width) : 0;
            selW = 18 + iconS + (lw ? 10 + lw : 0) + 22;
        } else plain++;
    }
    BOOL hasPlus = NO;
    NSInteger plusMode = CLDPlusMode();
    for (CLDM3Item *it in _items) hasPlus |= it.plus;
    if (plusMode != 0) hasPlus = NO;   // hidden or moved: the tabs take its room
    CGFloat avail = b.size.width - pad * 2 - (hasPlus ? plusW : 0);
    CGFloat restW = plain ? (avail - selW) / plain : 0;
    if (restW < 40) {   // a long title: shrink the pill so every icon keeps a 40 pt slot
        restW = 40;
        selW = MAX(iconS + 30, avail - restW * plain);
    }
    CGFloat x = pad;
    for (NSUInteger i = 0; i < n; i++) {
        CLDM3Item *it = _items[i];
        BOOL on = (NSInteger)i == _selected && !it.plus;
        CGFloat w = it.plus ? (plusMode == 0 ? plusW : 0) : on ? selW : restW;
        it.hidden = it.plus && plusMode != 0;
        it.frame = CGRectMake(x, pad, w, h);
        CGRect ib = it.bounds;
        if (it.plus) {
            CGFloat ph = MIN(h - 2, 46);
            it.pill.frame = CGRectMake(2, (ib.size.height - ph) / 2.0, ib.size.width - 4, ph);
            it.pill.layer.cornerRadius = 14;
            it.pill.alpha = 1;
            it.icon.frame = CGRectMake((ib.size.width - iconS) / 2.0, (ib.size.height - iconS) / 2.0, iconS, iconS);
        } else {
            it.pill.frame = ib;
            NSInteger dsn = CLDBarDesign();
            it.pill.layer.cornerRadius = dsn == 2 ? MIN(14, ib.size.height / 2.0) : ib.size.height / 2.0;
            UIView *dot = [it.pill viewWithTag:4242];
            if (dot) dot.frame = CGRectMake(ib.size.width - 12, 6, 5, 5), dot.layer.cornerRadius = 2.5;
            CGFloat s = it.avatar ? 30 : iconS;
            CGFloat ix = on ? 18 : (ib.size.width - s) / 2.0;
            it.icon.frame = CGRectMake(ix, (ib.size.height - s) / 2.0, s, s);
            // Full title width on every tab, so a closing tab clips it instead of squeezing it.
            CGFloat lw = ceil([it.label sizeThatFits:CGSizeMake(200, 30)].width);
            if (on) lw = MIN(lw, MAX(0, ib.size.width - (ix + s + 10) - 18));
            it.label.frame = CGRectMake(ix + s + 10, 0, lw, ib.size.height);
        }
        [self finishItem:it];
        x += w;
    }
    [self styleLayout];   // 0.85: the style's looks follow (inside the same animation)
    // TikTok's "+" follows ours (also inside the flow animation, so it moves along).
    CLDM3Item *plus = [self plusItem];
    UIView *src = plus.source;
    if (src && self.tabBar && objc_getAssociatedObject(src, kGhostKey))
        CLDMoveGhost(src, [self plusTargetInBar]);
}

// Where TikTok's «+» goes (TTKTabBar coordinates); CGRectZero = nowhere (hidden, or not on Home).
- (CGRect)plusTargetInBar {
    CLDM3Item *plus = [self plusItem];
    UIView *bar = self.tabBar;
    NSInteger mode = CLDPlusMode();
    gPlusTopRect = CGRectZero;
    if (!plus || !bar) { self.topPlus.hidden = YES; return CGRectZero; }
    if (mode == 0) { self.topPlus.hidden = YES; return [self convertRect:plus.frame toView:bar]; }
    CLDM3Item *sel = _selected >= 0 && _selected < (NSInteger)_items.count ? _items[_selected] : nil;
    BOOL home = sel && CLDTabRole(sel.label.text) == 0;
    if (mode == 1 || !home || !bar.window) { self.topPlus.hidden = YES; return CGRectZero; }
    UIWindow *w = bar.window;
    CGFloat side = 40, top = w.safeAreaInsets.top + 52;
    CGRect wr = CGRectMake(mode == 2 ? 14 : w.bounds.size.width - 14 - side, top, side, side);
    CGRect r = [bar convertRect:wr fromView:nil];
    gPlusTopRect = r;
    if (!self.topPlus) {
        UIControl *c = [UIControl new];
        c.userInteractionEnabled = NO;   // TikTok's own «+» lies on it and takes the touch
        c.layer.cornerRadius = side / 2;
        c.layer.borderWidth = 1;
        UIImageView *iv = [[UIImageView alloc] initWithImage:CLDSymbol(@"plus", 20, UIImageSymbolWeightBold)];
        iv.tag = 7;
        [c addSubview:iv];
        c.layer.shadowColor = UIColor.blackColor.CGColor;
        c.layer.shadowOpacity = 0.3;
        c.layer.shadowRadius = 6;
        c.layer.shadowOffset = CGSizeMake(0, 2);
        self.topPlus = c;
    }
    UIControl *c = self.topPlus;
    if (c.superview != bar) [bar addSubview:c];
    c.hidden = NO;
    c.frame = r;
    c.backgroundColor = CLDTone(0.30, 0.30);
    c.layer.borderColor = CLDTone(0.20, 0.45).CGColor;
    UIView *iv = [c viewWithTag:7];
    iv.tintColor = CLDTone(0.06, 0.95);
    iv.frame = CGRectMake((side - 22) / 2, (side - 22) / 2, 22, 22);
    return r;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_content.frame, self.bounds)) _content.frame = self.bounds;
    if (_animating) return;
    [self layoutItems];
    // 2.1.9 (owner: «очень хорошо оптимизируй жидкое стекло»): the bar's shadow from its outline. Without a path Core
    // Animation worked the shadow out from the glass and every glyph again on each frame of the video under it.
    CGRect b = self.bounds;
    if (!CGRectEqualToRect(b, _lastShadowBounds) || fabs(self.layer.cornerRadius - _lastShadowRadius) > 0.01) {
        _lastShadowBounds = b;
        _lastShadowRadius = self.layer.cornerRadius;
        self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:self.layer.cornerRadius].CGPath;
    }
}
@end

#pragma mark - tab bar: TikTok's "💬1 ❤3" bubble over Inbox

// AWETabbarMessageBubbleView points its triangle at TikTok's own Inbox button, which sits
// hidden under the capsule at another x (owner's screenshot 0.13: the bubble hung between
// "+" and Inbox). After TikTok places it, the bubble is moved so the triangle points at
// our Inbox tab; what the screen edge does not allow, the triangle takes inside the bubble.
static __weak CLDM3TabBar *gCapsule;
static NSHashTable<CLDM3TabBar *> *gAllCapsules;
static BOOL gBarSeeThrough = NO;   // TikTok's own bar is see-through (Friends): content runs under it
static void CLDRelayoutLifted(void);
static BOOL gBubbleMoving;

static UIView *CLDCapsuleInbox(void) {
    CLDM3TabBar *cap = gCapsule;
    if (!cap.window || cap.hidden || cap.alpha < 0.01) return nil;
    for (UIView *sub in cap.subviews) {
        if ([sub isKindOfClass:CLDM3Item.class] && CLDTabRole(CLDTabTitle(((CLDM3Item *)sub).source)) == 2) return sub;
        for (UIView *it in sub.subviews)
            if ([it isKindOfClass:CLDM3Item.class] && CLDTabRole(CLDTabTitle(((CLDM3Item *)it).source)) == 2) return it;
    }
    return nil;
}

static void CLDBubbleFollowInbox(UIView *bubble) {
    UIView *sup = bubble.superview, *inbox = CLDCapsuleInbox();
    UIView *tri = CLDKV(bubble, @"bubbleSmallTriangleView");
    if (gBubbleMoving || !sup || !inbox || ![tri isKindOfClass:UIView.class] || ![tri isDescendantOfView:bubble]) return;
    CGFloat w = bubble.bounds.size.width;
    if (w < 8) return;
    // In the bubble's own (untransformed) space: its pop-in animation scales it.
    CGPoint t = [tri.superview convertPoint:tri.center toView:bubble];
    CGPoint pos = bubble.layer.position, anc = bubble.layer.anchorPoint;
    CGFloat left = pos.x - anc.x * w;
    CGFloat haveX = left + t.x;
    CGFloat wantX = [inbox convertPoint:CGPointMake(CGRectGetMidX(inbox.bounds), 0) toView:sup].x;
    CGFloat dx = wantX - haveX;
    if (fabs(dx) < 0.5) return;
    CGFloat newLeft = MIN(MAX(left + dx, 8), MAX(8, sup.bounds.size.width - 8 - w));
    CGFloat rest = left + dx - newLeft;
    gBubbleMoving = YES;
    bubble.center = CGPointMake(bubble.center.x + (newLeft - left), bubble.center.y);
    if (fabs(rest) >= 0.5) {
        CGFloat r = MIN(18, w / 2);
        CGPoint c = tri.center;
        c.x = MIN(MAX(c.x + rest, r), tri.superview.bounds.size.width - r);
        tri.center = c;
    }
    gBubbleMoving = NO;
}

static void CLDBubbleFollowSoon(UIView *bubble) {
    @try { CLDBubbleFollowInbox(bubble); } @catch (__unused NSException *e) {}
    __weak UIView *wb = bubble;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { if (wb) CLDBubbleFollowInbox(wb); } @catch (__unused NSException *e) {} });
}

static void CLDScheduleSync(UIView *bar) {
    CLDM3TabBar *cap = objc_getAssociatedObject(bar, kBarKey);
    if (!cap) return;
    static const void *kPending = &kPending;
    if (objc_getAssociatedObject(cap, kPending)) return;
    objc_setAssociatedObject(cap, kPending, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak CLDM3TabBar *w = cap;
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDM3TabBar *c = w;
        if (!c) return;
        objc_setAssociatedObject(c, kPending, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [c sync:YES];
    });
}

static UIView *CLDBarOf(UIView *v) {
    static Class barCls;
    if (!barCls) barCls = NSClassFromString(@"TTKTabBar");
    for (int i = 0; v && i < 6; i++, v = v.superview) if (barCls && [v isKindOfClass:barCls]) return v;
    return nil;
}

// TikTok's newer tab bar (server experiment, owner's dump 0.34) is its own floating glass
// capsule inside TTKTabBar: containers 361×60 with UIVisualEffectViews and a selection pill,
// TikTok's buttons inside them. Our capsule (54 pt since 0.33) left 6 pt of it showing below
// — the "double tab bar". Its look is switched off; the containers stay (TikTok's buttons and
// its "+" ghost live in them), only their fills, borders, shadows and the glass go.
static BOOL CLDHoldsTabButton(UIView *v) {
    for (UIView *s in v.subviews) {
        NSString *n = NSStringFromClass(s.class);
        if ([n containsString:@"TabBarButton"] || [n containsString:@"PlusButton"] || CLDHoldsTabButton(s)) return YES;
    }
    return NO;
}

static void CLDQuietStockCapsule(UIView *bar, UIView *cap) {
    NSMutableArray<UIView *> *level = [bar.subviews mutableCopy];
    for (int d = 0; d < 7 && level.count; d++) {
        NSMutableArray<UIView *> *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v == cap) continue;
            NSString *n = NSStringFromClass(v.class);
            if ([n hasPrefix:@"CLD"] || [n containsString:@"TabBarButton"] || [n containsString:@"PlusButton"]) continue;
            // The classic bar's own full-width background stays as it always was.
            if ([n containsString:@"TabBarBackgroundView"] || [n containsString:@"TabBarBlurView"]) continue;
            if ([v isKindOfClass:UIVisualEffectView.class]) {
                UIVisualEffectView *fx = (UIVisualEffectView *)v;
                if (fx.effect) fx.effect = nil;
                fx.backgroundColor = UIColor.clearColor;
                fx.layer.borderWidth = 0;
                fx.layer.shadowOpacity = 0;
                [next addObject:fx.contentView];
                continue;
            }
            if (CLDHoldsTabButton(v)) {
                v.backgroundColor = UIColor.clearColor;
                v.layer.borderWidth = 0;
                v.layer.shadowOpacity = 0;
                [next addObjectsFromArray:v.subviews];
            } else if (!v.hidden && CGRectGetHeight(v.bounds) > 20) {
                v.hidden = YES;   // the selection pill / glass decoration
            }
        }
        level = next;
    }
}

// 2.1.6 (owner: «в профиле подложки под таббаром не было, вместо неё под таббаром должно быть профиль видно»): with
// «Liquid Glass» TikTok's own strip under the bar is not drawn, so the profile (it already runs the full screen height
// under the bar) shows through the glass. The strip is masked by an empty layer instead of being hidden: TikTok's own
// hidden / alpha (read for the Friends feed above) stay its own, and another design gets the strip back as it was.
static const void *kBareKey = &kBareKey;
static void CLDBareBar(UIView *bar, BOOL bare) {
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    for (NSString *k in @[@"backgroundView", @"blurView"]) {
        id v = CLDKV(bar, k);
        if ([v isKindOfClass:UIView.class] && ![views containsObject:v]) [views addObject:v];
    }
    for (UIView *v in bar.subviews) {
        NSString *n = NSStringFromClass(v.class);
        if (([n containsString:@"BackgroundView"] || [n containsString:@"BlurView"] || [n isEqualToString:@"_UIBarBackground"]) && ![views containsObject:v])
            [views addObject:v];
    }
    for (UIView *v in views) {
        CALayer *mine = objc_getAssociatedObject(v, kBareKey);
        if (bare && (!mine || v.layer.mask != mine)) {
            mine = [CALayer layer];
            v.layer.mask = mine;
            objc_setAssociatedObject(v, kBareKey, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (!bare && mine) {
            if (v.layer.mask == mine) v.layer.mask = nil;
            objc_setAssociatedObject(v, kBareKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    CALayer *own = objc_getAssociatedObject(bar, kBareKey);
    if (bare) {
        if (!own) objc_setAssociatedObject(bar, kBareKey, bar.backgroundColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (bar.backgroundColor && ![bar.backgroundColor isEqual:UIColor.clearColor]) bar.backgroundColor = UIColor.clearColor;
    } else if (own) {
        id saved = (id)own;
        bar.backgroundColor = saved == NSNull.null ? nil : saved;
        objc_setAssociatedObject(bar, kBareKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

BOOL CLDTikTokGlassBarUp(UIView *bar);
static void CLDStepAside(UIView *bar) {
    CLDM3TabBar *cap = objc_getAssociatedObject(bar, kBarKey);
    if (!cap) return;
    [cap removeFromSuperview];
    objc_setAssociatedObject(bar, kBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gCapsule == cap) gCapsule = nil;
    gPlusButton = nil;
    gPlusTopRect = CGRectZero;
    for (UIView *b in CLDTabButtons(bar)) {
        objc_setAssociatedObject(b, kGhostKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        b.alpha = 1;
        b.transform = CGAffineTransformIdentity;
        for (UIView *sv in b.subviews) sv.alpha = 1;
    }
    [bar setNeedsLayout];
    CLDLog(@"m3 tabbar: TikTok's Liquid Glass bar is up — capsule removed");
}

%group M3TabBar
%hook TTKTabBar
// Liquid Glass: TikTok repaints its bar (theme, Friends' see-through) — the colour is kept for another design.
- (void)setBackgroundColor:(UIColor *)c {
    UIView *bar = (UIView *)self;
    if (CLDBarDesign() == 1 && objc_getAssociatedObject(bar, kBarKey) && objc_getAssociatedObject(bar, kBareKey)) {
        if (c && ![c isEqual:UIColor.clearColor]) objc_setAssociatedObject(bar, kBareKey, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        %orig(UIColor.clearColor);
        return;
    }
    %orig;
}
// «+» up top (tabbar.plus 2 / 3) sits outside the bar's bounds: touches there are the bar's too.
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
    BOOL inside = %orig;
    if (inside) return YES;
    return !CGRectIsEmpty(gPlusTopRect) && CGRectContainsPoint(gPlusTopRect, p);
}
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *bar = (UIView *)self;
        // 0.102: with the «Liquid Glass» design TikTok's own glass bar is switched on (CLDTikTokGlass.x) — our capsule
        // steps aside and TikTok's buttons are given back while it is up.
        if (CLDTikTokGlassBarUp(bar)) { CLDStepAside(bar); return; }
        CLDM3TabBar *cap = objc_getAssociatedObject(bar, kBarKey);
        if (!cap) {
            cap = [[CLDM3TabBar alloc] initWithFrame:CGRectZero];
            cap.tabBar = bar;
            objc_setAssociatedObject(bar, kBarKey, cap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDLog(@"m3 tabbar: capsule added (%lu tabs)", (unsigned long)CLDTabButtons(bar).count);
        }
        if (bar.window) {
            gCapsule = cap;
            if (!gAllCapsules) gAllCapsules = [NSHashTable weakObjectsHashTable];
            [gAllCapsules addObject:cap];
        }
        if (cap.superview != bar) [bar addSubview:cap];
        [bar bringSubviewToFront:cap];
        UIView *lens = [cap lensView];   // the glass drop stays over the capsule
        if (lens.superview == bar) [bar insertSubview:lens aboveSubview:cap];
        UIView *sep = CLDKV(bar, @"separatorLine");
        if ([sep isKindOfClass:UIView.class]) sep.hidden = YES;
        CGRect bb = bar.bounds;
        if (bb.size.width < 40 || bb.size.height < 16) return;
        // Home-indicator phones: the capsule floats 5 pt below the bar's top, clear of the
        // indicator. Home-button phones (SE: a 49 pt bar, no inset) had it cut off at the
        // screen's bottom edge: there it fits inside the bar, slimmer.
        BOOL indicator = bar.safeAreaInsets.bottom > 0;
        // Capsule height trimmed 60 → 54 (owner, 0.33: "a bit shorter"); pad/icon/pill below
        // scale off capH, so the proportions hold and nothing clips.
        CGFloat capH = indicator ? 54 : MIN(54, bb.size.height - 6);
        // 2.1.24 (owner: «LG таббар как у эталона 1:1»): Liquid Glass floats as the reference's — 58 tall, 18 pt from the edges
        BOOL glassBar = CLDBarDesign() == 1;
        if (glassBar) capH = indicator ? 58 : MIN(58, bb.size.height - 6);
        // «Друзья» (owner 0.42, photo 6): there TikTok makes its bar see-through and lays the
        // video's caption down into the bar's lower part — a full capsule covered it. With the
        // bar's own background gone the capsule is slimmer and hugs the top edge.
        BOOL seeThrough = NO;
        for (UIView *v in bar.subviews) {
            if (![NSStringFromClass(v.class) containsString:@"BackgroundView"]) continue;
            seeThrough = v.hidden || v.alpha < 0.1;
            break;
        }
        // The Friends feed (and with «Liquid Glass» the home feed too, full-screen since 0.105) is lifted above the capsule.
        // 2.1.31 (owner: «в «Друзьях» описание и видео иногда съезжают под таббар»): the feed was measured before the bar
        // knew it was see-through, and nothing measured it again. A change here lays the visible feeds out anew.
        if (gBarSeeThrough != seeThrough) { gBarSeeThrough = seeThrough; CLDRelayoutLifted(); }
        CGFloat capSide = glassBar ? 18 : 12;
        // 2.1.39: placed flat, as the tabs inside it are: TikTok lays its bar out inside its own tab-switch animation, and a
        // capsule sliding there under tabs that were already in place shook
        CGRect capF = CGRectMake(capSide, indicator ? (glassBar ? 3 : 5) : (bb.size.height - capH) / 2.0, bb.size.width - capSide * 2, capH);
        if (!CGRectEqualToRect(cap.frame, capF)) [UIView performWithoutAnimation:^{ cap.frame = capF; }];
        CLDQuietStockCapsule(bar, cap);
        CLDBareBar(bar, CLDBarDesign() == 1);
        [cap sync:NO];
        // TikTok's buttons keep working, unseen. The tabs are driven from our items; "+"
        // only opens the camera on a real touch, so TikTok's own "+" is moved exactly over
        // ours, kept hit-testable (alpha 1) with its drawing switched off, and takes it.
        CLDM3Item *plus = [cap plusItem];
        for (UIView *b in CLDTabButtons(bar)) {
            if (plus && b == plus.source) {
                objc_setAssociatedObject(b, kGhostKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                b.alpha = 1;
                b.backgroundColor = UIColor.clearColor;
                for (UIView *sv in b.subviews) sv.alpha = 0;
                b.transform = CGAffineTransformIdentity;
                CLDMoveGhost(b, [cap plusTargetInBar]);   // in the capsule, hidden, or up top (0.70 / 0.73)
                gPlusButton = CGRectIsEmpty(gPlusTopRect) ? nil : b;
                if (cap.topPlus.superview == bar && !cap.topPlus.hidden) [bar bringSubviewToFront:cap.topPlus];
                [bar bringSubviewToFront:b];
            } else {
                b.alpha = 0;
            }
        }
    } @catch (__unused NSException *e) {}
}
%end

// TikTok redraws its "+" (theme, light progress, activity icon) from its own layout.
// 0.84 (owner: «при переносе «+» из таббара он не нажимается»): up top the button is far outside the
// views the tab bar sits in, and hit-testing stops at the first ancestor that does not contain the
// point. The window itself hands such a touch to the button (only when nothing is presented on top).
// 2.1.1 (owner: «кнопка поиска иногда не нажимается», «нельзя подписаться (иногда)»): the rect stayed armed on
// screens pushed over Home (a profile, search) where the bar is off-screen or hidden, and it won over real
// buttons there. Now the «+» takes the touch only while it is really on screen (it and every ancestor
// visible, inside the window) and only where nothing tappable of TikTok's own would get it.
static BOOL CLDViewOnScreen(UIView *v, UIWindow *w) {
    for (UIView *x = v; x; x = x.superview) {
        if (x.hidden || x.alpha < 0.01) return NO;
        if (x == (UIView *)w) return CGRectIntersectsRect([v convertRect:v.bounds toView:nil], w.bounds);
    }
    return NO;
}
static BOOL CLDHitIsControl(UIView *v, UIView *plus) {
    int n = 0;
    for (UIView *x = v; x && n < 5; x = x.superview, n++) {
        if (x == plus) return NO;
        if ([x isKindOfClass:UIControl.class] && x.userInteractionEnabled) return YES;
        if ([x isKindOfClass:UIScrollView.class] || [x isKindOfClass:UIWindow.class]) return NO;
    }
    return NO;
}
%hook UIWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *b = gPlusButton;
    if (b && b.window == (UIWindow *)self && !CGRectIsEmpty(gPlusTopRect) && b.superview) {
        CGRect r = [b.superview convertRect:gPlusTopRect toView:nil];
        UIViewController *root = ((UIWindow *)self).rootViewController;
        if (CGRectContainsPoint(r, p) && !root.presentedViewController && CLDViewOnScreen(b.superview, (UIWindow *)self)) {
            UIView *o = %orig;
            return CLDHitIsControl(o, b) ? o : b;
        }
    }
    return %orig;
}
%end

// 2.1.5 (owner: «когда из профиля выкладываешь историю, тебя перекидывает во «Входящие», а новый таббар всё ещё в
// профиле»): TikTok switches the tab itself (setSelectedIndex / setSelectedViewController), without a tap and without
// a layout of the bar. Any such switch now re-reads the selection on the next run-loop turn — animated, as a tap would.
// TikTok's own tab controller overrides the switch (TTKTabBarController -setSelectedIndex: & co., never reaching
// UITabBarController's): each of its own entry points re-syncs the bar too. Arguments are passed through untouched.
static void CLDResyncSoon(id tbc) {
    UIView *bar = [tbc respondsToSelector:@selector(tabBar)] ? [tbc tabBar] : nil;
    if (bar) CLDScheduleSync(bar);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { [gCapsule sync:YES]; } @catch (__unused NSException *e) {}
    });
}
%hook TTKTabBarController
- (void)setSelectedIndex:(NSUInteger)index { %orig; CLDResyncSoon(self); }
- (void)setSelectedButtonType:(NSInteger)type { %orig; CLDResyncSoon(self); }
- (void)updateSelectedButtonType:(NSInteger)type { %orig; CLDResyncSoon(self); }
- (void)updateTabStatusWithSelectedTab:(void *)tab allowsRepeatSelect:(BOOL)repeat { %orig; CLDResyncSoon(self); }
%end

%hook AWETabBarPlusButton
- (void)layoutSubviews {
    %orig;
    if (objc_getAssociatedObject(self, kGhostKey)) for (UIView *sv in ((UIView *)self).subviews) sv.alpha = 0;
}
%end

%hook TTKTabBarButton
- (void)layoutSubviews {
    %orig;
    if (objc_getAssociatedObject(self, kGhostKey)) for (UIView *sv in ((UIView *)self).subviews) sv.alpha = 0;
}
- (void)setShowsUnreadDot:(BOOL)show withCount:(NSInteger)count {
    %orig;
    objc_setAssociatedObject(self, kUnreadKey, @[@(show), @(count)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDScheduleSync(CLDBarOf((UIView *)self));
}
- (void)setShowsUnreadDot:(BOOL)show withCount:(NSInteger)count maxShowCount:(NSInteger)max {
    %orig;
    objc_setAssociatedObject(self, kUnreadKey, @[@(show), @(count)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDScheduleSync(CLDBarOf((UIView *)self));
}
- (void)setStatus:(NSInteger)status {
    %orig;
    CLDScheduleSync(CLDBarOf((UIView *)self));
}
%end

%hook AWETabbarMessageBubbleView
- (void)didMoveToSuperview {
    %orig;
    CLDBubbleFollowSoon((UIView *)self);
}
- (void)setFrame:(CGRect)f {
    %orig;
    if (!gBubbleMoving) CLDBubbleFollowSoon((UIView *)self);
}
- (void)setCenter:(CGPoint)c {
    %orig;
    if (!gBubbleMoving) CLDBubbleFollowSoon((UIView *)self);
}
- (void)layoutSubviews {
    %orig;
    CLDBubbleFollowSoon((UIView *)self);
}
%end

%hook UITabBarController
- (void)setSelectedViewController:(UIViewController *)vc {
    %orig;
    @try { CLDScheduleSync(self.tabBar); } @catch (__unused NSException *e) {}
}
- (void)setSelectedIndex:(NSUInteger)i {
    %orig;
    @try { CLDScheduleSync(self.tabBar); } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - profile counters plate

static const void *kPlateKey = &kPlateKey;

static NSSet<NSString *> *CLDCounterWords(void) {
    static NSSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSSet setWithArray:@[@"подписки", @"подписчиков", @"подписчика", @"подписчик", @"лайки", @"лайк", @"лайков", @"лайка",
                                   @"following", @"followers", @"follower", @"likes", @"like"]];
    });
    return set;
}

static void CLDFindCounters(UIView *v, CGFloat maxY, int depth, NSMutableArray<UIView *> *out) {
    if (depth < 0 || v.hidden || v.alpha < 0.01) return;
    if ([v isKindOfClass:UILabel.class]) {
        NSString *t = [((UILabel *)v).text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString;
        if (t && [CLDCounterWords() containsObject:t] && CGRectGetMinY([v convertRect:v.bounds toView:nil]) < maxY) [out addObject:v];
        return;
    }
    for (UIView *s in v.subviews) CLDFindCounters(s, maxY, depth - 1, out);
}

static UIView *CLDCommonAncestor(NSArray<UIView *> *views) {
    for (UIView *a = views.firstObject.superview; a; a = a.superview) {
        BOOL all = YES;
        for (UIView *v in views) if (![v isDescendantOfView:a]) { all = NO; break; }
        if (all) return a;
    }
    return nil;
}

static const void *kPlateShrunkKey = &kPlateShrunkKey;
static void CLDProfilePlate(UIViewController *vc) {
    if (!vc.isViewLoaded || !vc.view.window) return;
    UIView *plate = objc_getAssociatedObject(vc, kPlateKey);
    // 0.93: counters this plate shrank last time are measured at their natural size again (no feedback loop).
    NSHashTable *shrunk = objc_getAssociatedObject(vc, kPlateShrunkKey);
    for (UIView *b in shrunk.allObjects) b.transform = CGAffineTransformIdentity;
    [shrunk removeAllObjects];
    // Live since 0.55 (owner: «больше функций сразу после включения»): hooks always in, the
    // switch is read here — off hides the plate on the next layout, on draws it.
    // 2.1.13 (owner: «новый вид профиля как у эталон»): its look has no plate under the counters; they stand on the page.
    if (!gProfile || YES) { plate.hidden = YES; return; }
    NSMutableArray<UIView *> *labels = [NSMutableArray array];
    CLDFindCounters(vc.view, UIScreen.mainScreen.bounds.size.height * 0.6, 30, labels);
    // Only the counters row: a caption inside a button ("Подписки ▾" on another user's
    // profile) is not a counter, and the plate grew over the buttons. Then the topmost
    // row the remaining captions share.
    [labels filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(UIView *l, __unused id b) {
        for (UIView *v = l.superview; v && v != vc.view; v = v.superview) if ([v isKindOfClass:UIControl.class]) return NO;
        return YES;
    }]];
    if (labels.count > 3) {
        UIView *top = nil;
        for (UIView *l in labels)
            if (!top || CGRectGetMinY([l convertRect:l.bounds toView:nil]) < CGRectGetMinY([top convertRect:top.bounds toView:nil])) top = l;
        CGFloat y = CGRectGetMidY([top convertRect:top.bounds toView:nil]);
        [labels filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(UIView *l, __unused id b) {
            return fabs(CGRectGetMidY([l convertRect:l.bounds toView:nil]) - y) <= 6;
        }]];
    }
    if (labels.count < 3) { plate.hidden = YES; return; }
    UIView *host = CLDCommonAncestor(labels);
    if (!host) { plate.hidden = YES; return; }
    // The three captions plus their numbers: the real number label right above each caption
    // when found (the old estimate made the plate too tall, up into the badges), else a
    // tight guess.
    CGRect u = CGRectNull;
    for (UIView *l in labels) {
        CGRect f = [l convertRect:l.bounds toView:host];
        CGRect num = CGRectNull;
        for (UIView *scope = l.superview; scope && scope != host.superview && CGRectIsNull(num); scope = scope.superview) {
            for (UIView *v in scope.subviews) {
                if (v == l || v.hidden || ![v isKindOfClass:UILabel.class]) continue;
                NSString *t = ((UILabel *)v).text;
                if ([t rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet].location == NSNotFound) continue;
                CGRect g = [v convertRect:v.bounds toView:host];
                if (CGRectGetMaxY(g) <= CGRectGetMinY(f) + 2 && CGRectGetMinY(f) - CGRectGetMaxY(g) < f.size.height * 1.5
                    && CGRectGetMaxX(g) > CGRectGetMinX(f) && CGRectGetMinX(g) < CGRectGetMaxX(f)) num = CGRectUnion(num, g);
            }
            if (scope == host) break;
        }
        u = CGRectUnion(u, CGRectIsNull(num) ? CGRectMake(f.origin.x, f.origin.y - f.size.height * 1.2, f.size.width, f.size.height * 2.2)
                                             : CGRectUnion(f, num));
    }
    if (CGRectIsNull(u) || u.size.width < 60) { plate.hidden = YES; return; }
    BOOL fresh = !plate;
    if (!plate) {
        plate = [UIView new];
        plate.userInteractionEnabled = NO;
        plate.layer.name = @"cld.profilePlate";
        plate.layer.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(vc, kPlateKey, plate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // Just below the lowest branch holding a counter (index 0 could be under the
    // header's own opaque background).
    NSUInteger below = host.subviews.count;
    for (UIView *l in labels) {
        UIView *branch = l;
        while (branch.superview && branch.superview != host) branch = branch.superview;
        NSUInteger i = [host.subviews indexOfObject:branch];
        if (i != NSNotFound) below = MIN(below, i);
    }
    if (plate.superview != host || [host.subviews indexOfObject:plate] > below) {
        [plate removeFromSuperview];
        [host insertSubview:plate atIndex:MIN(below, host.subviews.count)];
    }
    CGRect f = CGRectInset(u, -14, -8);   // 2.1.12 (owner: «раздвинь чуток»): the numbers get room inside the card
    // 0.84 (owner's photo 8: with a huge likes count the plate's right end was cut square): the numbers
    // ran past the row TikTok gives them, the plate followed and was clipped there. It now stays
    // inside every clipping view above it, so both rounded ends are always seen.
    CGRect room = CGRectInfinite;
    for (UIView *a = host; a && a != vc.view.superview; a = a.superview) {
        if (!(a.clipsToBounds || a.layer.masksToBounds)) continue;
        CGRect clip = CGRectInset([a convertRect:a.bounds toView:host], 2, 0);
        room = CGRectIntersection(room, clip);
    }
    // 0.101 (owner's photo + dump: «подложку в профиле закрывает аватарка — сделай статистику компактнее»): the new
    // profile puts the avatar (TTKProfileAvatarContainerView, not a sibling of the counters) on the right, level with
    // them; TikTok's counters row runs under it. The room ends just before the avatar, so the row is scaled down to
    // fit beside it (the same scaling as for a too-long likes count below).
    BOOL besideAvatar = NO;
    {
        UIView *av = nil;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:vc.view];
        for (int n = 0; q.count && n < 600 && !av; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v.hidden || v.alpha < 0.05) continue;
            NSString *cn = NSStringFromClass(v.class);
            if ([cn containsString:@"ProfileAvatarContainerView"] || [cn containsString:@"ProfileAvatarSectionView"]) { av = v; break; }
            [q addObjectsFromArray:v.subviews];
        }
        if (av) {
            CGRect ar = [av convertRect:av.bounds toView:host];
            BOOL level = CGRectGetMinY(ar) < CGRectGetMaxY(f) && CGRectGetMaxY(ar) > CGRectGetMinY(f);
            if (level && CGRectGetMinX(ar) > CGRectGetMidX(f) && CGRectGetMinX(ar) - 8 < CGRectGetMaxX(f)) {
                CGFloat left = CGRectIsInfinite(room) ? CGRectGetMinX(f) : MAX(CGRectGetMinX(room), CGRectGetMinX(f));
                CGRect side = CGRectMake(left, -10000, CGRectGetMinX(ar) - 8 - left, 20000);
                room = CGRectIsInfinite(room) ? side : CGRectIntersection(room, side);
                besideAvatar = YES;
            }
        }
    }
    // 0.93 (owner: «если у человека слишком много лайков, подложка обрезается — не вмещается»): when the
    // counters are wider than the room they have, the whole row is scaled down (to 70% at most) about its middle,
    // so every number AND both rounded ends of the plate fit; otherwise the plate stays inside the room as before.
    if (!CGRectIsNull(room) && !CGRectIsInfinite(room) && f.size.width > room.size.width && room.size.width > 60) {
        CGFloat k = MAX(0.7, room.size.width / f.size.width);
        // Beside the avatar the row shrinks toward its own left edge (stays in line with the name); otherwise about
        // the middle of the room.
        CGFloat cx = besideAvatar ? CGRectGetMinX(f) : CGRectGetMidX(room);
        if (!shrunk) { shrunk = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(vc, kPlateShrunkKey, shrunk, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        NSMutableSet *branches = [NSMutableSet set];
        for (UIView *l in labels) {
            UIView *br = l;
            while (br.superview && br.superview != host) br = br.superview;
            // Only a branch that is the counters themselves (not a block that also holds the name / buttons).
            if (br.superview == host && br.frame.size.height <= u.size.height * 2.5) [branches addObject:br];
        }
        for (UIView *br in branches) {
            CGFloat bx = br.center.x;
            br.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation((cx + (bx - cx) * k) - bx, 0), k, k);
            [shrunk addObject:br];
        }
        CGFloat w = f.size.width * k, h = f.size.height * (0.5 + k / 2);
        f = CGRectMake(besideAvatar ? cx : cx - w / 2, CGRectGetMidY(f) - h / 2, w, h);
        static int logged;
        if (logged++ < 2) CLDLog(@"m3 profile: counters too wide, row scaled to %.2f", k);
    }
    if (!CGRectIsNull(room) && !CGRectIsInfinite(room)) {
        CGRect cut = CGRectIntersection(f, room);
        if (!CGRectIsNull(cut) && cut.size.width > 60) f = CGRectMake(cut.origin.x, f.origin.y, cut.size.width, f.size.height);
    }
    // Never under the avatar beside the counters (the new profile layout puts it on the right).
    for (UIView *s in host.subviews) {
        if (s == plate || s.hidden || s.alpha < 0.05) continue;
        NSString *n = NSStringFromClass(s.class);
        if (![n containsString:@"Avatar"]) continue;
        CGRect ar = [s convertRect:s.bounds toView:host];
        if (CGRectIntersectsRect(ar, f) && CGRectGetMinX(ar) > CGRectGetMidX(f)) f.size.width = MAX(60, CGRectGetMinX(ar) - 6 - f.origin.x);
    }
    plate.frame = f;
    plate.layer.cornerRadius = MIN(16, f.size.height / 2.0);   // 2.1.12: a Material 3 card, not a pill
    plate.backgroundColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:0.12];
    plate.hidden = NO;
    if (fresh) CLDLog(@"m3 profile: plate in %@ %@", NSStringFromClass(host.class), NSStringFromCGRect(f));
}

%group M3Profile
%hook TTKProfileHomeViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDProfilePlate((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end
%hook TTKProfileOtherViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDProfilePlate((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - profile banner: up to the top edge

// TikTok's profile banner (TTKProfileBackgroundView, see feature.profileBanner) is laid out
// below the status bar, and a white strip filled the space above it. While the profile is
// at the top: the banner is scaled up from its bottom edge (aspect kept, sides go off
// screen) until it reaches the top, and opaque full-width strips above it are hidden.
static const void *kBannerStripsKey = &kBannerStripsKey;

static void CLDBannerToTop(UIView *banner) {
    UIWindow *win = banner.window;
    CGFloat w = banner.bounds.size.width, h = banner.bounds.size.height;
    if (!win || banner.hidden || h < 60 || w < win.bounds.size.width * 0.8) return;
    // 0.91 (owner's photo: the profile «сползает» — avatar, buttons and the top bar went up under the status
    // bar, the right edge cut off): when TikTok's background view also carries header content (text, buttons)
    // or is taller than a banner, scaling it moved the whole header. Only a pure banner is stretched;
    // otherwise any earlier transform is undone.
    BOOL pure = h <= win.bounds.size.height * 0.42;
    if (pure) {
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:banner.subviews];
        for (int n = 0; q.count && n < 300 && pure; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v.hidden || v.alpha < 0.05) continue;
            if (([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) || [v isKindOfClass:UIButton.class]) pure = NO;
            [q addObjectsFromArray:v.subviews];
        }
    }
    if (!pure) {
        if (!CGAffineTransformIsIdentity(banner.transform)) {
            banner.transform = CGAffineTransformIdentity;
            CLDLog(@"banner: not a pure banner (%@, h=%.0f) — left as TikTok laid it out", NSStringFromClass(banner.class), h);
        }
        return;
    }
    // Untransformed frame (center + bounds ignore the transform).
    CGRect f = [banner.superview convertRect:CGRectMake(banner.center.x - w / 2, banner.center.y - h / 2, w, h) toView:nil];
    CGFloat gap = CGRectGetMinY(f);
    if (gap <= 0.5 || gap > 100) return;   // scrolled (the last transform stays) or not a top banner
    CGFloat sc = (h + gap) / h;
    banner.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(sc, sc), CGAffineTransformMakeTranslation(0, -gap / 2));

    NSHashTable *hid = objc_getAssociatedObject(banner, kBannerStripsKey);
    if (!hid) { hid = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(banner, kBannerStripsKey, hid, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    UIView *root = win.rootViewController.view ?: win;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    NSUInteger seen = 0;
    for (int d = 0; d < 14 && level.count && seen < 1500; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            seen++;
            if (v.hidden || v == banner || [v isDescendantOfView:banner]) continue;
            CGRect r = [v convertRect:v.bounds toView:nil];
            // Use CGColorGetAlpha instead of -getWhite:alpha: which fails on RGB accent-tinted strips.
            CGFloat a = v.backgroundColor ? CGColorGetAlpha(v.backgroundColor.CGColor) : 0;
            if (![banner isDescendantOfView:v] && CGRectGetMinY(r) <= 1 && CGRectGetMaxY(r) <= gap + 2 && r.size.height >= 10
                && r.size.width >= win.bounds.size.width * 0.9 && a >= 0.9 && v.alpha > 0.01 && ![hid containsObject:v]) {
                v.alpha = 0;
                [hid addObject:v];
                CLDLog(@"banner: hid %@ %@ over the banner", NSStringFromClass(v.class), NSStringFromCGRect(r));
            }
            if (CGRectGetMinY(r) <= gap) [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
}

// The banner image sits behind a full-size frosted overlay (UIVisualEffectView, white in the
// owner's profile dump) that covered it. When a banner picture is actually loaded, that
// overlay is dimmed so the banner shows; its alpha is remembered, so an empty profile (no
// banner → nothing to reveal) and "circle"/off restore it.
static const void *kBannerOverlayKey = &kBannerOverlayKey;
// 2.1.31 (owner, two photos: «к баннеру должен быть плавный градиент, цвета как фон профиля, учитывая акцент; такое есть
// и в оригинальном TikTok, но ты переход вырезал»): the banner's lower part melts into the profile's own background —
// the colour of the first opaque view behind it (the accent-tinted one with «Цвет акцента на все фоны»), never plain
// black or white — over 55 % of its height, eased (0 → 0.55 → 1).
static const void *kBannerFadeKey = &kBannerFadeKey;
static UIColor *CLDProfileGround(UIView *banner) {
    for (UIView *v = banner.superview; v; v = v.superview) {
        CGFloat a = 0;
        UIColor *c = v.backgroundColor;
        if (c && [c getRed:NULL green:NULL blue:NULL alpha:&a] && a > 0.9) return c;
        if ([v isKindOfClass:UIWindow.class]) break;
    }
    return UIColor.systemBackgroundColor;
}
// 2.1.40 (owner: «вместо плавного градиента перехода к баннеру просто чёрная полоска, и не совпадает с цветом профиля»):
// the first opaque view above the banner is not always what shows under it (a black container, while the page under the
// banner is accent-tinted grey). The colour is now taken from the screen itself: three points a little under the
// picture (its left edge, middle and right edge), the median by brightness, worked out again only when the picture,
// the theme or the accent changes.
static const void *kBannerGroundKey = &kBannerGroundKey;
static UIColor *CLDScreenColorAt(UIWindow *win, CGPoint p) {
    unsigned char px[4] = {0};
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, 1, 1, 8, 4, sp, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(sp);
    if (!ctx) return nil;
    CGContextTranslateCTM(ctx, -p.x, -p.y);
    [win.layer renderInContext:ctx];
    CGContextRelease(ctx);
    if (px[3] < 200) return nil;
    return [UIColor colorWithRed:px[0] / 255.0 green:px[1] / 255.0 blue:px[2] / 255.0 alpha:1];
}
// 2.1.47 (owner: «не пофикшен, что вместо перехода к баннеру плавного просто полоска чёрная»): the colour was read 3 pt
// under the picture, and there TikTok often has a dark band (the banner view's own lower part, or a container showing
// through) before the page starts: the fade went to black and the band stayed. Now two columns of the screen are read
// under the banner (one render each), down to 56 pt: the page's colour is where both settle, the band above it is the
// strip, and the strip is filled with the page's colour (a layer right above the banner, under the header's content).
static const void *kBannerStripFillKey = &kBannerStripFillKey;
static BOOL CLDScreenColumn(UIWindow *win, CGFloat x, CGFloat y0, int n, uint8_t *out) {
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(out, 1, (size_t)n, 8, 4, sp, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(sp);
    if (!ctx) return NO;
    CGContextTranslateCTM(ctx, 0, n);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextTranslateCTM(ctx, -x, -y0);
    [win.layer renderInContext:ctx];
    CGContextRelease(ctx);
    return YES;
}
static CGFloat CLDPxDist(const uint8_t *a, const uint8_t *b) {
    return (fabs((double)a[0] - b[0]) + fabs((double)a[1] - b[1]) + fabs((double)a[2] - b[2])) / (3 * 255.0);
}
// The page's colour under the banner and how tall the band between them is (0: none).
static UIColor *CLDBannerPageUnder(UIWindow *win, CGRect pic, CGFloat bottom, CGFloat *strip) {
    enum { N = 56 };
    uint8_t L[N * 4], M[N * 4];
    memset(L, 0, sizeof L); memset(M, 0, sizeof M);
    if (bottom + N > win.bounds.size.height - 2) return nil;
    // Sample left edge (0.04) and center-left (0.42) so a right-side profile avatar never corrupts the right column.
    if (!CLDScreenColumn(win, CGRectGetMinX(pic) + pic.size.width * 0.04, bottom, N, L)) return nil;
    if (!CLDScreenColumn(win, CGRectGetMinX(pic) + pic.size.width * 0.42, bottom, N, M)) return nil;
    // the page: the deepest rows where both columns agree and are opaque
    const uint8_t *g = NULL;
    for (int i = N - 1; i >= N / 2 && !g; i--)
        if (L[i * 4 + 3] > 200 && M[i * 4 + 3] > 200 && CLDPxDist(L + i * 4, M + i * 4) < 0.05) g = L + i * 4;
    if (!g) {
        // Fallback: stable opaque pixel on the far-left margin (free of counters/avatar).
        for (int i = N - 1; i >= N / 2 && !g; i--)
            if (L[i * 4 + 3] > 200 && CLDPxDist(L + i * 4, L + (i - 2) * 4) < 0.03) g = L + i * 4;
    }
    if (!g) return nil;
    int band = 0;
    while (band < N / 2 && (CLDPxDist(L + band * 4, g) > 0.06 || CLDPxDist(M + band * 4, g) > 0.06)) band++;
    if (strip) *strip = band;
    return [UIColor colorWithRed:g[0] / 255.0 green:g[1] / 255.0 blue:g[2] / 255.0 alpha:1];
}
static UIColor *CLDBannerGround(UIView *banner, UIImageView *pic, CGFloat *stripOut) {
    UIWindow *win = banner.window;
    NSString *sig = [NSString stringWithFormat:@"%p|%ld|%.3f|%.0f", pic.image, (long)banner.traitCollection.userInterfaceStyle,
                     CLDAccentHue(), round([pic convertRect:pic.bounds toView:nil].size.width)];
    NSArray *have = objc_getAssociatedObject(banner, kBannerGroundKey);
    CFTimeInterval now = CACurrentMediaTime();
    // the same picture and theme: kept, but looked at again twice in the first seconds (the accent tint of the page may
    // land after the picture)
    if ([have.firstObject isEqual:sig] && ([have[2] integerValue] >= 3 || now - [have[3] doubleValue] < 0.6)) {
        if (stripOut) *stripOut = [have[4] doubleValue];
        return have[1];
    }
    NSInteger tries = [have.firstObject isEqual:sig] ? [have[2] integerValue] + 1 : 1;
    UIColor *out = nil;
    CGFloat strip = 0;
    if (win) {
        CGRect r = [pic convertRect:pic.bounds toView:nil];
        CGRect br = [banner convertRect:banner.bounds toView:nil];
        CGFloat bottom = MAX(CGRectGetMaxY(r), MIN(CGRectGetMaxY(br), CGRectGetMaxY(r) + 80));
        out = CLDBannerPageUnder(win, r, bottom, &strip);
        if (out) strip += bottom - CGRectGetMaxY(r);   // the banner's own part under the picture is band too
        CGFloat y = CGRectGetMaxY(r) + 3;
        if (!out && y > 0 && y < win.bounds.size.height - 2) {
            NSMutableArray<UIColor *> *got = [NSMutableArray array];
            for (NSNumber *fx in @[@0.02, @0.5, @0.98]) {
                UIColor *c = CLDScreenColorAt(win, CGPointMake(CGRectGetMinX(r) + r.size.width * fx.doubleValue, y));
                if (c) [got addObject:c];
            }
            [got sortUsingComparator:^NSComparisonResult(UIColor *a, UIColor *b) {
                CGFloat ra = 0, ga = 0, ba = 0, rb = 0, gb = 0, bb = 0;
                [a getRed:&ra green:&ga blue:&ba alpha:NULL]; [b getRed:&rb green:&gb blue:&bb alpha:NULL];
                CGFloat la = 0.299 * ra + 0.587 * ga + 0.114 * ba, lb = 0.299 * rb + 0.587 * gb + 0.114 * bb;
                return la < lb ? NSOrderedAscending : la > lb ? NSOrderedDescending : NSOrderedSame;
            }];
            if (got.count) out = got[got.count / 2];
        }
    }
    if (!out) return [CLDProfileGround(banner) resolvedColorWithTraitCollection:banner.traitCollection];
    objc_setAssociatedObject(banner, kBannerGroundKey, @[sig, out, @(tries), @(now), @(strip)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    static int told;
    if (strip > 0.5 && told++ < 3) CLDLog(@"banner: %.0f pt band under the banner filled with the page colour", strip);
    if (stripOut) *stripOut = strip;
    return out;
}
// The page colour found under this banner (nil: not looked at yet); TikTok's own fades take it too (CLDAccentTint.x).
UIColor *CLDBannerPageColor(UIView *banner) {
    NSArray *have = objc_getAssociatedObject(banner, kBannerGroundKey);
    return have.count > 1 && [have[1] isKindOfClass:UIColor.class] ? have[1] : nil;
}
static void CLDBannerFade(UIView *banner, UIImageView *pic) {
    CAGradientLayer *g = objc_getAssociatedObject(banner, kBannerFadeKey);
    CALayer *fill = objc_getAssociatedObject(banner, kBannerStripFillKey);
    if (!pic) {
        [g removeFromSuperlayer]; objc_setAssociatedObject(banner, kBannerFadeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [fill removeFromSuperlayer]; objc_setAssociatedObject(banner, kBannerStripFillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!g) {
        g = [CAGradientLayer layer];
        g.name = @"cld.bannerFade";
        objc_setAssociatedObject(banner, kBannerFadeKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // the fade and the fill are left out of the sample (their own colour must not count); disable implicit CA fade
    BOOL was = g.hidden, fillWas = fill.hidden;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    g.hidden = YES;
    fill.hidden = YES;
    [CATransaction commit];
    CGFloat strip = 0;
    UIColor *ground = CLDBannerGround(banner, pic, &strip);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    g.hidden = was;
    fill.hidden = fillWas;
    CGRect b = [banner convertRect:pic.bounds fromView:pic];
    // Smooth eased fade over the picture's lower 62% into the profile background (crisp text contrast, zero hard cut).
    CGFloat top = CGRectGetMaxY(b) - b.size.height * 0.62, low = MAX(CGRectGetMaxY(b), MIN(CGRectGetMaxY(banner.bounds), CGRectGetMaxY(b) + 80));
    CGFloat H = MAX(1, low - top + 1), k = (CGRectGetMaxY(b) - top) / H;
    g.colors = @[(id)[ground colorWithAlphaComponent:0].CGColor,
                 (id)[ground colorWithAlphaComponent:0.34].CGColor,
                 (id)[ground colorWithAlphaComponent:0.84].CGColor,
                 (id)ground.CGColor,
                 (id)ground.CGColor];
    g.locations = @[@0, @(0.40 * k), @(0.82 * k), @(k), @1];
    g.frame = CGRectMake(b.origin.x, top, b.size.width, H);
    if (g.superlayer != banner.layer) [banner.layer addSublayer:g];
    else if (banner.layer.sublayers.lastObject != g) { [g removeFromSuperlayer]; [banner.layer addSublayer:g]; }
    // the band below the banner: a fill right above the banner in its superview (the header's content stays on top)
    CGFloat below = strip - (low - CGRectGetMaxY(b));
    UIView *sup = banner.superview;
    if (below > 0.5 && below <= 48 && sup) {
        if (!fill) {
            fill = [CALayer layer];
            fill.name = @"cld.bannerStrip";
            objc_setAssociatedObject(banner, kBannerStripFillKey, fill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CGRect inSup = [banner convertRect:CGRectMake(b.origin.x, low - 1, b.size.width, below + 2) toView:sup];
        fill.frame = inSup;
        fill.backgroundColor = ground.CGColor;
        fill.hidden = NO;
        if (fill.superlayer != sup.layer) { [fill removeFromSuperlayer]; [sup.layer insertSublayer:fill above:banner.layer]; }
    } else if (fill) {
        [fill removeFromSuperlayer];
        objc_setAssociatedObject(banner, kBannerStripFillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [CATransaction commit];
}
static BOOL CLDBannerRevealImage(UIView *banner) {
    UIImageView *pic = nil;
    UIView *overlay = nil;
    // BFS up to depth 4 so nested TikTok 48.0.0 banner image containers are always found.
    NSMutableArray<UIView *> *lvl = [NSMutableArray arrayWithArray:banner.subviews];
    for (int d = 0; d < 4 && lvl.count && (!pic || !overlay); d++) {
        NSMutableArray<UIView *> *nx = [NSMutableArray array];
        for (UIView *v in lvl) {
            if (!pic && [v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image && v.bounds.size.width >= banner.bounds.size.width * 0.8)
                pic = (UIImageView *)v;
            if (!overlay && [v isKindOfClass:UIVisualEffectView.class] && v.bounds.size.width >= banner.bounds.size.width * 0.8 && !v.hidden)
                overlay = v;
            if (v.subviews.count) [nx addObjectsFromArray:v.subviews];
        }
        lvl = nx;
    }
    // iOS 26+ fades the top of every scroll view under the status bar into the system
    // background (UIKit.ScrollEdgeEffectView, 393x99 in the owner's profile dump): over a
    // banner that is the white band at the top. Off for the profile's scroll views when a
    // banner picture is shown.
    if (pic) {
        UIView *sv = banner.superview;
        for (int up = 0; sv && up < 8; up++, sv = sv.superview) {
            if (![sv isKindOfClass:UIScrollView.class] || ![sv respondsToSelector:NSSelectorFromString(@"topEdgeEffect")]) continue;
            @try {
                id fx = [sv valueForKey:@"topEdgeEffect"];
                if ([fx respondsToSelector:@selector(setHidden:)]) [fx setValue:@YES forKey:@"hidden"];
            } @catch (__unused NSException *e) {}
        }
    }
    CLDBannerFade(banner, pic);
    if (!overlay) return pic != nil;
    NSNumber *saved = objc_getAssociatedObject(overlay, kBannerOverlayKey);
    if (pic) {
        if (!saved) objc_setAssociatedObject(overlay, kBannerOverlayKey, @(overlay.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (overlay.alpha > 0.25) overlay.alpha = 0.2;   // show the banner through the frosted overlay
    } else if (saved) {
        overlay.alpha = saved.floatValue;
        objc_setAssociatedObject(overlay, kBannerOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return pic != nil;
}

// A video banner plays only after a tap on it. The decision (BackgroundBizData.autoPlay) is
// made inside Swift and the banner's video is not reachable from ObjC, so the mod taps it
// itself, once, when the profile shows: the banner's own tap recognizer fires. If that tap
// tries to open a full-screen picture / preview instead (a photo banner), the presentation
// is dropped and that profile is not auto-tapped again.
static const void *kBannerTappedKey = &kBannerTappedKey;
static CFAbsoluteTime gBannerAutoTapAt;
static NSString *gBannerAutoTapUID;
static NSString * const kNoAutoTapKey = @"banner.noAutoTap";   // [uid] whose banner tap opens a screen

static NSString *CLDBannerOwnerUID(UIView *banner) {
    for (UIResponder *r = banner.nextResponder; r; r = r.nextResponder) {
        if (![r isKindOfClass:UIViewController.class]) continue;
        id user = CLDKV(r, @"user");
        id uid = CLDKV(user, @"userID");
        if ([uid isKindOfClass:NSString.class] && [(NSString *)uid length]) return uid;
    }
    return nil;
}

__attribute__((unused)) static void CLDBannerAutoPlay(UIView *banner) {
    if (!banner.window || objc_getAssociatedObject(banner, kBannerTappedKey)) return;
    BOOL pic = NO;
    for (UIView *v in banner.subviews)
        if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image && v.bounds.size.width >= banner.bounds.size.width * 0.8) pic = YES;
    if (!pic) return;   // no banner (yet)
    objc_setAssociatedObject(banner, kBannerTappedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *uid = CLDBannerOwnerUID(banner);
    NSArray *skip = [CLDSettings.shared objectForKey:kNoAutoTapKey];
    if (uid && [skip isKindOfClass:NSArray.class] && [skip containsObject:uid]) return;
    NSMutableArray<UIGestureRecognizer *> *taps = [NSMutableArray array];
    NSMutableArray<UIView *> *views = [NSMutableArray arrayWithObject:banner];
    [views addObjectsFromArray:banner.subviews];
    for (UIView *v in views)
        for (UIGestureRecognizer *g in v.gestureRecognizers)
            if ([g isKindOfClass:UITapGestureRecognizer.class] && ((UITapGestureRecognizer *)g).numberOfTapsRequired == 1 && g.enabled)
                [taps addObject:g];
    if (!taps.count) { CLDLog(@"banner: no tap on the banner to start its video"); return; }
    gBannerAutoTapAt = CFAbsoluteTimeGetCurrent();
    gBannerAutoTapUID = uid;
    for (UIGestureRecognizer *g in taps) {
        // The recognizer's own targets get the "recognized" call, as after a real tap.
        @try { [g setValue:@(UIGestureRecognizerStateRecognized) forKey:@"state"]; } @catch (__unused NSException *e) {}
    }
    CLDLog(@"banner: auto-tap sent (%lu recognizers)", (unsigned long)taps.count);
}

static const void *kBannerRetryKey = &kBannerRetryKey;
static void CLDBannerRefresh(UIView *b, BOOL allowRetry) {
    if (!b || !b.window) return;
    @try {
        CLDBannerToTop(b);
        BOOL hasPic = CLDBannerRevealImage(b);
        if (!hasPic && allowRetry && !objc_getAssociatedObject(b, kBannerRetryKey)) {
            objc_setAssociatedObject(b, kBannerRetryKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UIView *wb = b;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (wb) CLDBannerRefresh(wb, NO);
            });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (!wb) return;
                objc_setAssociatedObject(wb, kBannerRetryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                CLDBannerRefresh(wb, NO);
            });
        }
    } @catch (__unused NSException *e) {}
}

%group ProfileBanner
%hook _TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView
- (void)didMoveToWindow {
    %orig;
    UIView *b = (UIView *)self;
    if (b.window) {
        __weak UIView *wb = b;
        dispatch_async(dispatch_get_main_queue(), ^{ CLDBannerRefresh(wb, YES); });
    }
}
- (void)layoutSubviews {
    %orig;
    __weak UIView *wb = (UIView *)self;
    dispatch_async(dispatch_get_main_queue(), ^{ CLDBannerRefresh(wb, YES); });
    // 2.1.7 (owner: «видео-баннеры не должны нажиматься при заходе на профиль»): no auto-tap any more. The tap
    // started TikTok's own banner player as if the user had pressed the banner; the muted preview of
    // CLDProfileBannerPlay.x plays inside the banner instead.
}
%end

// Right after our auto-tap: a full-screen banner picture / preview is not wanted.
%hook UIViewController
- (void)presentViewController:(UIViewController *)vc animated:(BOOL)animated completion:(id)completion {
    if (CFAbsoluteTimeGetCurrent() - gBannerAutoTapAt < 1.5) {
        NSString *n = NSStringFromClass(vc.class);
        if ([n containsString:@"Background"] || [n containsString:@"Preview"] || [n containsString:@"Photo"] ||
            [n containsString:@"Browser"] || [n containsString:@"Viewer"]) {
            gBannerAutoTapAt = 0;
            CLDLog(@"banner: auto-tap would open %@ — dropped, this profile is not tapped again", n);
            if (gBannerAutoTapUID) {
                NSMutableArray *skip = [[CLDSettings.shared objectForKey:kNoAutoTapKey] isKindOfClass:NSArray.class]
                    ? [[CLDSettings.shared objectForKey:kNoAutoTapKey] mutableCopy] : [NSMutableArray array];
                if (![skip containsObject:gBannerAutoTapUID]) [skip addObject:gBannerAutoTapUID];
                while (skip.count > 500) [skip removeObjectAtIndex:0];
                [CLDSettings.shared setObject:skip forKey:kNoAutoTapKey];
            }
            return;
        }
    }
    %orig;
}
%end
%end

static NSHashTable<UIView *> *gLifted;   // the feeds' interaction layers seen (weak)
static void CLDRelayoutLifted(void) {
    dispatch_async(dispatch_get_main_queue(), ^{ for (UIView *v in gLifted.allObjects) if (v.window) [v setNeedsLayout]; });
}

// «Друзья» (owner 0.46, dump): TikTok makes its bar see-through there and puts the video's
// caption and right-hand buttons down to the screen's bottom (stack 723…850 under a bar at 769).
// The capsule covered them; the interaction layer is lifted just above the capsule instead.
%group M3Lift
%hook TTKFeedInteractionMainView
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *main = (UIView *)self;
        CLDM3TabBar *cap = gCapsule;
        CGFloat lift = 0;
        // Only for a video that stands still on screen (0.50, owner: while scrolling the feed the
        // likes / caption vanished — a cell half off screen gave a huge «overlap» and the whole
        // interface was lifted away). Measured in the cell's own coordinates, at most 120 pt.
        if (!gLifted) gLifted = [NSHashTable weakObjectsHashTable];
        [gLifted addObject:main];
        CGRect onScreen = [main convertRect:main.bounds toView:nil];
        BOOL settled = main.window && fabs(onScreen.origin.y - main.transform.ty) < 2 && onScreen.size.height > 300;
        // 2.1.31: a video still sliding in is looked at again once it has stopped (TikTok may not lay it out again)
        static const void *kLiftRetryKey = &kLiftRetryKey;
        NSInteger tries = [objc_getAssociatedObject(main, kLiftRetryKey) integerValue];
        if (!settled && main.window && tries < 4) {
            objc_setAssociatedObject(main, kLiftRetryKey, @(tries + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UIView *wm = main;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wm setNeedsLayout]; });
        } else if (settled) objc_setAssociatedObject(main, kLiftRetryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (settled && gBarSeeThrough && cap.window == main.window && !cap.hidden && cap.superview && !cap.superview.hidden && cap.superview.alpha > 0.05) {
            CGFloat capTop = [cap convertPoint:CGPointZero toView:main].y + main.transform.ty;
            CGFloat bottom = 0;
            for (UIView *v in main.subviews) {
                if (v.hidden || v.alpha < 0.05 || v.frame.size.height >= main.bounds.size.height * 0.9) continue;
                bottom = MAX(bottom, CGRectGetMaxY(v.frame));
            }
            if (bottom > capTop - 6) lift = MIN(120, bottom - (capTop - 6));
        }
        CGAffineTransform t = lift > 0 ? CGAffineTransformMakeTranslation(0, -lift) : CGAffineTransformIdentity;
        if (!CGAffineTransformEqualToTransform(main.transform, t)) main.transform = t;
    } @catch (__unused NSException *e) {}
}
%end
%end

// iOS 26 softens every scroll view's bottom edge under a tab bar (ScrollEdgeEffectView): with the
// capsule floating over the content that left a grey band and a line across the screen (owner
// 0.47, profile and inbox). Off for scroll views while the capsule is on.
%group M3Edge
%hook UIScrollView
- (void)didMoveToWindow {
    %orig;
    @try {
        SEL bottom = NSSelectorFromString(@"bottomEdgeEffect");
        if (!((UIView *)self).window || ![self respondsToSelector:bottom]) return;
        id fx = ((id (*)(id, SEL))objc_msgSend)(self, bottom);
        if ([fx respondsToSelector:@selector(setHidden:)]) [fx setValue:@YES forKey:@"hidden"];
    } @catch (__unused NSException *e) {}
}
%end
%end


BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    id banner = [CLDSettings.shared objectForKey:@"feature.profileBanner"];
    if (!banner || [banner boolValue]) %init(ProfileBanner);   // never set = on (defaults may not be registered yet)
    gTabBar = [CLDSettings.shared boolForKey:@"feature.m3TabBar"];
    gProfile = [CLDSettings.shared boolForKey:@"feature.m3Profile"];
    // Crash guard, so a crash loop can't lock the user out of the menu.
    // 0.69 (owner: «у людей вырубается «новый таббар», приходится заново врубать»): the old guard
    // switched the SETTING off whenever a launch was not 10 s old when it ended — swiping TikTok away
    // or iOS ending it in the background counted as a crash. Now a launch counts as fine once the app
    // was active for 3 s or went to the background on its own; only after TWO launches in a row that
    // never got there, the tab bar sits out ONE launch — the setting itself is never touched.
    NSInteger fails = [CLDSettings.shared integerForKey:@"m3.tabbarFails"];
    if (gTabBar && [CLDSettings.shared boolForKey:@"m3.tabbarLaunching"]) fails++;
    else fails = 0;
    if (gTabBar && fails >= 2) {
        CLDLog(@"m3 tabbar: %ld launches did not get through — skipped this launch only", (long)fails);
        gTabBar = NO;
        fails = 0;
    }
    [CLDSettings.shared setInteger:fails forKey:@"m3.tabbarFails"];
    [CLDSettings.shared setBool:gTabBar forKey:@"m3.tabbarLaunching"];
    if (gTabBar) {
        __block BOOL cleared = NO;
        void (^gotThrough)(void) = ^{
            if (cleared) return;
            cleared = YES;
            [CLDSettings.shared setBool:NO forKey:@"m3.tabbarLaunching"];
            [CLDSettings.shared setInteger:0 forKey:@"m3.tabbarFails"];
        };
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), gotThrough);
        }];
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            gotThrough();
            for (CLDM3TabBar *cap in gAllCapsules.allObjects) {
                @try { [cap pauseForBackground]; } @catch (__unused NSException *e) {}
            }
            @try { [gCapsule pauseForBackground]; } @catch (__unused NSException *e) {}
        }];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            for (CLDM3TabBar *cap in gAllCapsules.allObjects) {
                @try { [cap resumeFromBackground]; } @catch (__unused NSException *e) {}
            }
            @try { [gCapsule resumeFromBackground]; } @catch (__unused NSException *e) {}
        }];
        // 2.1.1 (owner: «надолго вышел и вернулся — таббар на «Входящих», а TikTok в рекомендациях»): after a long
        // background TikTok puts its root back on Home itself (no tap, none of the paths that re-sync us). Back in
        // the app the bar is read again from TikTok's real selection — once at once, once after TikTok's restore.
        void (^resync)(NSNotification *) = ^(__unused NSNotification *n) {
            for (NSNumber *d in @[@0.15, @0.9, @2.0]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    @try { [gCapsule sync:NO]; } @catch (__unused NSException *e) {}
                });
            }
        };
        [nc addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:resync];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:resync];
        %init(M3TabBar);
        %init(M3Lift);
        %init(M3Edge);
        [NSNotificationCenter.defaultCenter addObserverForName:CLDAdaptiveDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            CLDM3TabBar *cap = gCapsule;
            if (!cap) return;
            // 0.86: a flow from the colour on screen now (BeginFromCurrentState), not a 0.5 s step
            // restarted from the old colour every sample.
            [UIView animateWithDuration:CLDAdaptiveFlowDuration delay:0
                                options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                             animations:^{ [cap sync:NO]; } completion:nil];
        }];
    }
    %init(M3Profile);
    void (^repaintBar)(NSNotification *) = ^(__unused NSNotification *n) {
        gProfile = [CLDSettings.shared boolForKey:@"feature.m3Profile"];
        // 0.85: a new design system / New Year palette shows on the bar at once (no relaunch).
        CLDM3TabBar *cap = gCapsule;
        if (cap) [UIView animateWithDuration:0.35 animations:^{
            [cap sync:NO];
            [cap setNeedsLayout];
            [cap layoutIfNeeded];
            [cap.tabBar setNeedsLayout];
            [cap.tabBar layoutIfNeeded];
        }];
    };
    NSNotificationCenter *ncBar = NSNotificationCenter.defaultCenter;
    [ncBar addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:repaintBar];
    [ncBar addObserverForName:CLDDesignDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:repaintBar];
    [ncBar addObserverForName:CLDNewYearDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:repaintBar];
}
