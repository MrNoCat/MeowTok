// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Анимации» (0.93, owner: «больше анимаций и динамичности почти каждому действию — подписке, всем кнопкам; в меню
// гибко всё настроить с красивыми превью»).
//
//  fx.press    every TikTok button springs: pressed in while held, bounces back on release
//  fx.follow   follow buttons pop bigger on release, with a light tap
//  fx.lists    comment and inbox rows ease in (fade + short rise) as they appear
//  fx.strength 0 мягко · 1 обычно · 2 сильно
//
// Only ADDITIVE layer animations: TikTok's own transforms / frames are never changed, so nothing of its layout or
// its own animations is disturbed; switching a toggle off stops the effect at once.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"

static BOOL gPress, gLists;
static NSInteger gStrength = 1;

// 2.1.1 (owner: «удали раздел «Анимации» и все функции в нём; верни анимации кнопок одним переключателем «желейные
// кнопки» — при нажатии на любую кнопку bounce, как желе, плавно, но не долго»): only fx.press is left (now «Желейные
// кнопки»); the follow pop and the list ease-in are gone (the latter made the comments' appearance stutter), the
// strength is fixed.
static void CLDFXRead(void) {
    CLDSettings *s = CLDSettings.shared;
    gPress = [s boolForKey:@"fx.press"];
    gLists = NO;
    gStrength = 1;
}

// 0.98 (owner: «анимации не работают / очень незаметны»): deeper presses (were 5–12 %).
static CGFloat CLDFXDepth(void) { return 0.13; }   // 2.1.6: a little deeper, so the jelly is felt (was 0.1)

// Which controls: TikTok's buttons — not ours, not text input / sliders / switches, not huge areas.
static BOOL CLDFXEligible(UIControl *c) {
    if (!c.window || c.hidden || c.alpha < 0.05) return NO;
    if ([c isKindOfClass:UITextField.class] || [c isKindOfClass:UISlider.class] || [c isKindOfClass:UISwitch.class]
        || [c isKindOfClass:UISegmentedControl.class] || [c isKindOfClass:UIDatePicker.class]) return NO;
    CGSize s = c.bounds.size;
    if (s.width < 14 || s.height < 14 || s.width > 260 || s.height > 120) return NO;
    NSString *n = NSStringFromClass(c.class);
    if ([n hasPrefix:@"CLD"] || [n hasPrefix:@"_UI"] || [n containsString:@"Keyboard"]) return NO;
    for (UIView *v = c.superview; v; v = v.superview) {
        NSString *m = NSStringFromClass(v.class);
        if ([m hasPrefix:@"CLD"] || [m containsString:@"Keyboard"] || [m hasPrefix:@"UIInput"]) return NO;
    }
    return YES;
}

__attribute__((unused)) static BOOL CLDFXIsFollow(UIControl *c) {
    NSString *n = NSStringFromClass(c.class);
    if ([n containsString:@"Follow"]) return YES;
    for (UIView *v = c.superview; v && v != c.window; v = v.superview)
        if ([NSStringFromClass(v.class) containsString:@"FollowPrompt"] || [NSStringFromClass(v.class) containsString:@"FollowButton"]) return YES;
    return NO;
}

static const void *kFXPressedKey = &kFXPressedKey;   // on a control: our press-in is on it

static void CLDFXPressIn(CALayer *l) {
    [l removeAnimationForKey:@"cld.fx.out"];
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    a.additive = YES;
    a.fromValue = @0;
    a.toValue = @(-CLDFXDepth());
    a.duration = 0.14;
    a.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.8 :0.2 :1];
    a.fillMode = kCAFillModeForwards;
    a.removedOnCompletion = NO;
    [l addAnimation:a forKey:@"cld.fx.in"];
    static const void *kFXPressGenKey = &kFXPressGenKey;
    uint64_t gen = [objc_getAssociatedObject(l, kFXPressGenKey) unsignedLongLongValue] + 1;
    objc_setAssociatedObject(l, kFXPressGenKey, @(gen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Failsafe: if touchesCancelled/touchesEnded is missed (gesture cancel / modal), unstick the 0.87x scale.
    __weak CALayer *wl = l;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CALayer *sl = wl;
        if (!sl || [objc_getAssociatedObject(sl, kFXPressGenKey) unsignedLongLongValue] != gen) return;
        if (![sl animationForKey:@"cld.fx.in"]) return;
        UIView *v = [sl.delegate isKindOfClass:UIView.class] ? (UIView *)sl.delegate : nil;
        if ([v isKindOfClass:UIControl.class] && ((UIControl *)v).isTracking) return;
        [sl removeAnimationForKey:@"cld.fx.in"];
        if (v) objc_setAssociatedObject(v, kFXPressedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}

// The jelly (2.1.6: smoother, «как старый раздел «Анимации», но более плавно»): on release the button springs back
// through a damped wobble — width and height a quarter-turn apart (wide and short, then narrow and tall), fading out
// in about half a second. Sampled from the oscillator itself (40 keyframes), so there are no corners in the motion;
// additive, so TikTok's own transforms are untouched.
static void CLDFXJelly(CALayer *l, CGFloat from) {
    const int N = 40;
    const double T = 0.52, w = 2 * M_PI * 3.1, k = 6.5;
    NSMutableArray *xs = [NSMutableArray array], *ys = [NSMutableArray array], *ts = [NSMutableArray array];
    double amp = from != 0 ? fabs(from) : CLDFXDepth() * 0.7;
    for (int i = 0; i <= N; i++) {
        double t = T * i / N, env = exp(-k * t);
        double x = -amp * env * cos(w * t);
        double y = -amp * env * (cos(w * t) * 0.35 + cos(w * t - M_PI / 2) * 0.75);
        if (i == 0) { x = from; y = from; }
        if (i == N) { x = 0; y = 0; }
        [xs addObject:@(x)];
        [ys addObject:@(y)];
        [ts addObject:@((double)i / N)];
    }
    CAKeyframeAnimation *ax = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.x"];
    CAKeyframeAnimation *ay = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.y"];
    ax.additive = ay.additive = YES;
    ax.values = xs; ay.values = ys;
    ax.keyTimes = ay.keyTimes = ts;
    ax.calculationMode = ay.calculationMode = kCAAnimationCubic;
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[ax, ay];
    g.duration = T;
    [l addAnimation:g forKey:@"cld.fx.out"];
}

static void CLDFXPressOut(CALayer *l, BOOL pop) {
    BOOL wasIn = [l animationForKey:@"cld.fx.in"] != nil;
    [l removeAnimationForKey:@"cld.fx.in"];
    if (!wasIn && !pop) return;
    if (!pop) { CLDFXJelly(l, -0.1); return; }
    CGFloat d = CLDFXDepth();
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    a.additive = YES;
    a.values = pop ? @[ @(-d), @(d * 1.9), @(-d * 0.45), @(d * 0.2), @0 ]
                   : @[ @(-d), @(d * 0.55), @(-d * 0.18), @0 ];
    a.keyTimes = pop ? @[ @0, @0.3, @0.58, @0.8, @1 ] : @[ @0, @0.4, @0.72, @1 ];
    a.duration = pop ? 0.55 : 0.38;
    [l addAnimation:a forKey:@"cld.fx.out"];
}

static const void *kFXTouchKey = &kFXTouchKey;   // when the control was last pressed (a real tap, not a re-config)

// 0.98: a pop when a control turns ON right after being touched — like, favourite, follow, toggles.
static void CLDFXPop(CALayer *l) {
    CGFloat d = CLDFXDepth();
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    a.additive = YES;
    a.values = @[ @0, @(d * 2.2), @(-d * 0.6), @(d * 0.3), @0 ];
    a.keyTimes = @[ @0, @0.28, @0.55, @0.78, @1 ];
    a.duration = 0.5;
    [l addAnimation:a forKey:@"cld.fx.pop"];
}

static BOOL CLDFXInDraggingScroll(UIView *v) {
    for (UIView *p = v.superview; p; p = p.superview) {
        if ([p isKindOfClass:UIScrollView.class]) {
            UIScrollView *sv = (UIScrollView *)p;
            if (sv.isDragging || sv.isDecelerating) return YES;
        }
    }
    return NO;
}

static void CLDFXCancel(UIControl *c) {
    if (!objc_getAssociatedObject(c, kFXPressedKey)) return;
    objc_setAssociatedObject(c, kFXPressedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CALayer *l = c.layer;
    BOOL wasIn = [l animationForKey:@"cld.fx.in"] != nil;
    [l removeAnimationForKey:@"cld.fx.in"];
    if (!wasIn) return;
    // Gentle settle without the 0.52s oscillating jelly wobble when a swipe cancels the touch.
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    a.additive = YES;
    a.fromValue = @(-CLDFXDepth() * 0.6);
    a.toValue = @0;
    a.duration = 0.12;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [l addAnimation:a forKey:@"cld.fx.out"];
}

static void CLDFXDown(UIControl *c) {
    if (!gPress || objc_getAssociatedObject(c, kFXPressedKey) || !CLDFXEligible(c)) return;
    objc_setAssociatedObject(c, kFXPressedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(c, kFXTouchKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDFXPressIn(c.layer);
}
static void CLDFXUp(UIControl *c) {
    if (!objc_getAssociatedObject(c, kFXPressedKey)) return;
    objc_setAssociatedObject(c, kFXPressedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDFXPressOut(c.layer, NO);
}

%group FXPress
%hook UIControl
// 2.1.6 (owner: «желейные анимации не работают»): TikTok's own buttons (TUXButton and others) keep their highlight to
// themselves and never reach UIControl's -setHighlighted:. The touches themselves are watched too, and whichever comes
// first presses the button in; release fires the jelly, while a swipe-cancelled touch settles cleanly without wobble.
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    %orig;
    @try { CLDFXDown((UIControl *)self); } @catch (__unused NSException *e) {}
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    %orig;
    @try { CLDFXUp((UIControl *)self); } @catch (__unused NSException *e) {}
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    %orig;
    @try { CLDFXCancel((UIControl *)self); } @catch (__unused NSException *e) {}
}
- (void)setHighlighted:(BOOL)highlighted {
    BOOL was = self.highlighted;
    %orig;
    if (was == highlighted || !gPress) return;
    @try {
        UIControl *c = (UIControl *)self;
        if (highlighted) CLDFXDown(c);
        else if (CLDFXInDraggingScroll(c)) CLDFXCancel(c);
        else CLDFXUp(c);
    } @catch (__unused NSException *e) {}
}
- (void)setSelected:(BOOL)selected {
    BOOL was = self.selected;
    %orig;
    if (!selected || was || !gPress) return;
    @try {
        UIControl *c = (UIControl *)self;
        NSNumber *t = objc_getAssociatedObject(c, kFXTouchKey);
        // Only right after a touch: a cell re-configured while scrolling (an already-liked video) must not pop.
        if (!t || CACurrentMediaTime() - t.doubleValue > 0.8 || !CLDFXEligible(c)) return;
        CLDFXPop(c.layer);
    } @catch (__unused NSException *e) {}
}
%end

// 0.98: TikTok's many buttons that are plain views with a tap gesture never get setHighlighted — they bounce when
// the tap is recognised.
%hook UITapGestureRecognizer
- (void)setState:(UIGestureRecognizerState)state {
    %orig;
    if (state != UIGestureRecognizerStateEnded || !gPress) return;
    @try {
        UITapGestureRecognizer *g = (UITapGestureRecognizer *)self;
        UIView *v = g.view;
        if (!v || [v isKindOfClass:UIControl.class] || g.numberOfTapsRequired != 1 || !v.window) return;
        CGSize sz = v.bounds.size;
        if (sz.width < 14 || sz.height < 14 || sz.width > 260 || sz.height > 120 || v.hidden || v.alpha < 0.05) return;
        for (UIView *p = v; p; p = p.superview) {
            NSString *m = NSStringFromClass(p.class);
            if ([m hasPrefix:@"CLD"] || [m containsString:@"Keyboard"] || [m hasPrefix:@"UIInput"] || [m hasPrefix:@"_UI"]) return;
        }
        if ([v.layer animationForKey:@"cld.fx.out"]) return;
        CLDFXJelly(v.layer, 0);   // 2.1.1: the same jelly as the controls
    } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - lists ease in

static const void *kFXSeenKey = &kFXSeenKey;
static BOOL CLDFXListHost(UIView *cell) {
    for (UIView *v = cell.superview; v; v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        if ([n containsString:@"Comment"] || [n containsString:@"Inbox"] || [n containsString:@"ConversationList"]) return YES;
        if ([v isKindOfClass:UIWindow.class]) break;
    }
    return NO;
}
static void CLDFXEaseIn(UIView *cell) {
    if (!gLists || !cell.window || objc_getAssociatedObject(cell, kFXSeenKey)) return;
    objc_setAssociatedObject(cell, kFXSeenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!CLDFXListHost(cell)) return;
    CGFloat rise = gStrength == 0 ? 10 : gStrength == 1 ? 18 : 28;
    CABasicAnimation *o = [CABasicAnimation animationWithKeyPath:@"opacity"];
    o.fromValue = @0; o.toValue = @1;
    CABasicAnimation *y = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    y.additive = YES; y.fromValue = @(rise); y.toValue = @0;
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[o, y];
    g.duration = 0.32;
    g.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.9 :0.25 :1];
    [cell.layer addAnimation:g forKey:@"cld.fx.ease"];
}

// 0.98: cells are reused — 0.93 eased a cell in only the first time it reached a window, so after the first
// screen almost nothing moved. Now a reused cell (new content) eases in again.
static void CLDFXReuse(UIView *cell) {
    objc_setAssociatedObject(cell, kFXSeenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *wc = cell;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *c = wc; if (c) CLDFXEaseIn(c); });
}

%group FXLists
%hook UITableViewCell
- (void)didMoveToWindow { %orig; @try { CLDFXEaseIn((UIView *)self); } @catch (__unused NSException *e) {} }
- (void)prepareForReuse { %orig; @try { if (gLists) CLDFXReuse((UIView *)self); } @catch (__unused NSException *e) {} }
%end
%hook UICollectionViewCell
- (void)didMoveToWindow { %orig; @try { CLDFXEaseIn((UIView *)self); } @catch (__unused NSException *e) {} }
- (void)prepareForReuse { %orig; @try { if (gLists) CLDFXReuse((UIView *)self); } @catch (__unused NSException *e) {} }
%end
%end

#pragma mark - animated mini previews for the menu

static CALayer *CLDFXChip(CGRect f, UIColor *c, CGFloat r) {
    CALayer *l = [CALayer layer]; l.frame = f; l.backgroundColor = c.CGColor; l.cornerRadius = r; return l;
}

// kind: 0 press · 1 follow · 2 lists · 3 strength
UIView *CLDMotionFXPreview(NSInteger kind) {
    CLDTheme *t = CLDTheme.shared;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 44, 26)];
    v.userInteractionEnabled = NO;
    UIColor *acc = t.accentBright, *muted = [t.textMuted colorWithAlphaComponent:0.55];
    CGFloat d = (kind == 3 ? CLDFXDepth() : 0.14);
    if (kind == 0 || kind == 3) {
        CALayer *b = CLDFXChip(CGRectMake(9, 6, 26, 14), [acc colorWithAlphaComponent:0.85], 7);
        [v.layer addSublayer:b];
        CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        a.values = @[ @1, @1, @(1 - d), @(1 - d), @(1 + d * 0.55), @(1 - d * 0.18), @1 ];
        a.keyTimes = @[ @0, @0.35, @0.45, @0.6, @0.72, @0.84, @1 ];
        a.duration = 1.6; a.repeatCount = HUGE_VALF;
        [b addAnimation:a forKey:@"p"];
    } else if (kind == 1) {
        CALayer *av = CLDFXChip(CGRectMake(14, 2, 16, 16), muted, 8);
        [v.layer addSublayer:av];
        CALayer *plus = CLDFXChip(CGRectMake(18.5, 15, 7, 7), acc, 3.5);
        [v.layer addSublayer:plus];
        CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        a.values = @[ @1, @1, @0.85, @1.6, @0.9, @1.08, @1 ];
        a.keyTimes = @[ @0, @0.4, @0.48, @0.62, @0.75, @0.87, @1 ];
        a.duration = 1.8; a.repeatCount = HUGE_VALF;
        [plus addAnimation:a forKey:@"p"];
    } else {
        for (int i = 0; i < 3; i++) {
            CALayer *row = CLDFXChip(CGRectMake(7, 4 + i * 7, 30, 4), muted, 2);
            [v.layer addSublayer:row];
            CAKeyframeAnimation *o = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
            o.values = @[ @0, @0, @1, @1 ];
            o.keyTimes = @[ @0, @(0.12 + i * 0.12), @(0.3 + i * 0.12), @1 ];
            CAKeyframeAnimation *y = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.y"];
            y.values = @[ @5, @5, @0, @0 ];
            y.keyTimes = o.keyTimes;
            CAAnimationGroup *g = [CAAnimationGroup animation];
            g.animations = @[o, y]; g.duration = 1.8; g.repeatCount = HUGE_VALF;
            [row addAnimation:g forKey:@"p"];
        }
    }
    return v;
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    CLDFXRead();
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDFXRead(); }];
    %init(FXPress);
    %init(FXLists);
}
