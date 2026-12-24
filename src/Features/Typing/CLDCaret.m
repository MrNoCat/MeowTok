// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// The thick caret (2.1.9, owner, video 3: «почему ты не изменил эту полоску при вводе текста? на толстую, с анимациями»):
// in every text field and text view the system caret is replaced by a wide rounded bar that moves like a drop — its
// front edge runs to the new place, the back edge follows, so a step stretches it and a quick jump squeezes it into a
// dot for a moment — and blinks with a soft fade.
//
// How: UIKit's own caret view stays where it is and keeps doing its work (position, hiding while text is selected);
// it is only made invisible with an empty mask, and the mod's bar, a layer beside it in the same superview, follows
// its frame. One display link runs while a field is being edited; when nothing moves it only compares one rect.
// iOS 17+: the caret is UIKit's «…CursorView»; iOS 15/16: UITextSelectionView's caret view. Nothing found → the
// system caret stays.
#import "CLDRate.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "CLDSettings.h"

BOOL CLDModDisabled(void);

@interface CLDCaret : NSObject
@property (nonatomic, weak) UIView *input;
@property (nonatomic, weak) UIView *native;      // UIKit's caret view (masked)
@property (nonatomic, strong) CALayer *bar;
@property (nonatomic, strong) CALayer *emptyMask;
@property (nonatomic) CGRect target;             // the native caret's frame, last seen
@property (nonatomic) double front, back, vf, vb; // edges' x and their speeds (in the caret's superview)
@property (nonatomic) double y, h;
@property (nonatomic) BOOL placed, visible, blinking;
@property (nonatomic) CFTimeInterval lastMove;
// 2.1.10 (owner: «сделай её чуток более адаптивной к печати, в плане анимаций, а также возможно редкие дёрганья»)
@property (nonatomic) CFTimeInterval lastNativeShown, lastKey;
@property (nonatomic) double tempo;        // keystrokes a second, smoothed
@property (nonatomic) double pulse;        // 1 right after a keystroke, fades out
@property (nonatomic) BOOL pulseDelete;    // that keystroke removed text
@property (nonatomic) NSInteger lastLen;
// 2.1.19 (owner: «когда зажимаешь пробел, то появляется оригинальная полоска для выбора текста, вместо из мода»): holding
// the space bar turns the keyboard into a trackpad and UIKit draws a second, floating caret view. It is masked too, and
// while it is up the bar follows it closely instead of the resting caret.
@property (nonatomic, weak) UIView *floating;
@property (nonatomic) CFTimeInterval floatLook;
@property (nonatomic, strong) CALayer *floatMask;
@end
@implementation CLDCaret @end

// Any other caret view UIKit put in the field (the trackpad's floating one), searched a few levels down.
static UIView *CLDFindOtherCaret(UIView *input, UIView *native) {
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:input];
    for (int d = 0; d < 7 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            NSString *n = NSStringFromClass(v.class);
            if (v != native && ![v isDescendantOfView:native] && ![n containsString:@"CLD"]
                && ([n containsString:@"Floating"] || [n containsString:@"CursorView"])) return v;
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return nil;
}

static CLDCaret *gCaret;
static CADisplayLink *gLink;
static CFTimeInterval gLast;

static BOOL CLDCaretOn(void) {
    id v = [CLDSettings.shared objectForKey:@"typing.caret"];
    return v ? ([v respondsToSelector:@selector(boolValue)] && [v boolValue]) : YES;
}

// UIKit's caret view of `input`, searched a few levels down (iOS 17+ «_UITextCursorView» / «UIStandardTextCursorView»;
// iOS 15/16 the caret view inside «UITextSelectionView»).
static UIView *CLDFindNativeCaret(UIView *input) {
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:input];
    for (int d = 0; d < 7 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            NSString *n = NSStringFromClass(v.class);
            if ([n containsString:@"CursorView"] && ![n containsString:@"CLD"]) return v;
            if ([n isEqualToString:@"UITextSelectionView"]) {
                Ivar iv = class_getInstanceVariable(v.class, "m_caretView");
                id c = iv ? object_getIvar(v, iv) : nil;
                if ([c isKindOfClass:UIView.class]) return c;
            }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return nil;
}

static void CLDCaretStop(void) {
    CLDCaret *c = gCaret;
    gCaret = nil;
    [gLink invalidate];
    gLink = nil;
    if (!c) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [c.bar removeFromSuperlayer];
    UIView *n = c.native;
    if (n && n.layer.mask == c.emptyMask) n.layer.mask = nil;
    UIView *f = c.floating;
    if (f && f.layer.mask == c.floatMask) f.layer.mask = nil;
    [CATransaction commit];
}

static void CLDCaretBlink(CLDCaret *c, BOOL on) {
    if (c.blinking == on) return;
    c.blinking = on;
    if (!on) { [c.bar removeAnimationForKey:@"cld.blink"]; return; }
    CAKeyframeAnimation *k = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    k.values = @[@1, @1, @0, @0, @1];
    k.keyTimes = @[@0, @0.42, @0.58, @0.84, @1];
    k.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear],
                          [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
                          [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear],
                          [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
    k.duration = 1.1;
    k.repeatCount = HUGE_VALF;
    CLDCapRate(k, 30);
    [c.bar addAnimation:k forKey:@"cld.blink"];
}

static NSInteger CLDTextLength(UIView *v) {
    id t = [v respondsToSelector:@selector(text)] ? [(id)v text] : nil;
    return [t isKindOfClass:NSString.class] ? (NSInteger)[(NSString *)t length] : 0;
}

@interface CLDCaretTicker : NSObject
@end
@implementation CLDCaretTicker
+ (void)tick:(CADisplayLink *)link {
    CLDCaret *c = gCaret;
    UIView *input = c.input, *native = c.native;
    if (!c || !input || !native || !input.window || !input.isFirstResponder || !native.superview) { CLDCaretStop(); return; }
    CFTimeInterval now = link.timestamp;
    double dt = gLast > 0 ? MIN(1.0 / 20.0, MAX(1.0 / 240.0, now - gLast)) : 1.0 / 60.0;
    gLast = now;

    // The bar lives right above UIKit's caret, in the same superview (scrolling and the field's own moves come along).
    if (c.bar.superlayer != native.superview.layer) {
        [c.bar removeFromSuperlayer];
        [native.superview.layer insertSublayer:c.bar above:native.layer];
        c.placed = NO;
    }
    if (native.layer.mask != c.emptyMask) native.layer.mask = c.emptyMask;
    if (now - c.floatLook > 0.12) {   // a few looks a second: is the trackpad's caret up?
        c.floatLook = now;
        UIView *f = CLDFindOtherCaret(input, native);
        if (f != c.floating) {
            if (c.floating && c.floating.layer.mask == c.floatMask) c.floating.layer.mask = nil;
            c.floating = f;
        }
    }
    UIView *fl = c.floating;
    BOOL floatUp = fl && fl.window && !fl.hidden && fl.alpha > 0.01 && fl.bounds.size.height >= 4;
    if (fl && !c.floatMask) c.floatMask = [CALayer layer];
    if (fl && fl.layer.mask != c.floatMask) fl.layer.mask = c.floatMask;

    CGRect t = floatUp ? [fl convertRect:fl.bounds toView:native.superview] : native.frame;
    if (floatUp) c.lastNativeShown = now;
    // Shown while the field is edited with no text selected. UIKit's own caret hides itself for moments (its blink on
    // older iOS, a relayout): that alone no longer hides and re-places the bar — that was the rare jump.
    BOOL selEmpty = YES;
    if (!floatUp && [input conformsToProtocol:@protocol(UITextInput)]) {
        UITextRange *r = [(id<UITextInput>)input selectedTextRange];
        selEmpty = !r || r.isEmpty;
    }
    BOOL frameOK = !CGRectIsNull(t) && !CGRectIsInfinite(t) && isfinite(t.origin.x) && isfinite(t.origin.y) && isfinite(t.size.width) && isfinite(t.size.height) && t.size.height >= 4;
    if (!native.hidden && native.alpha > 0.01) c.lastNativeShown = now;
    if (!frameOK) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        c.bar.hidden = YES;
        [CATransaction commit];
        c.placed = NO;
        return;
    }
    BOOL shown = selEmpty && now - c.lastNativeShown < 0.8;
    double H = t.size.height, W = MAX(3.0, MIN(5.0, H * 0.2));
    double tx = CGRectGetMidX(t);
    if (!c.placed || !shown) {
        if (frameOK) { c.front = c.back = tx; c.vf = c.vb = 0; c.y = CGRectGetMidY(t); c.h = H; }
        c.placed = shown;
    }
    if (frameOK && !CGRectEqualToRect(t, c.target)) {
        if (!CGRectIsNull(c.target) && fabs(CGRectGetMidY(t) - CGRectGetMidY(c.target)) > 2) { c.front = c.back = tx; c.vf = c.vb = 0; }   // another line: no drag across
        c.target = t;
        c.lastMove = now;
        CLDCaretBlink(c, NO);
        c.bar.opacity = 1;
    }
    // Two springs: the leading edge quick, the trailing one slower — a step stretches the bar, then it gathers up.
    // Adaptive: the faster you type, the stiffer both get (a short, tight trail that never lags behind the text);
    // slow typing gets the long liquid stretch. Integrated in 1/240 s steps, so a long frame never makes it shake.
    if (now - c.lastKey > 1.2) c.tempo *= exp(-dt / 0.6);
    double fast = MAX(0.0, MIN(1.0, (c.tempo - 2.0) / 7.0));
    double kf = 1500 + 1100 * fast, kb = 460 + 900 * fast;
    if (floatUp) { kf = 5200; kb = 3400; }   // the trackpad: right under the finger, a short trail only
    double df = 2 * sqrt(kf) * 0.92, db = 2 * sqrt(kb) * 0.95;
    int steps = (int)ceil(dt / (1.0 / 240.0));
    double hstep = dt / steps;
    for (int i = 0; i < steps; i++) {
        c.vf += (-(c.front - tx) * kf - c.vf * df) * hstep; c.front += c.vf * hstep;
        c.vb += (-(c.back - tx) * kb - c.vb * db) * hstep; c.back += c.vb * hstep;
    }
    c.y = CGRectGetMidY(t);
    double span = fabs(c.front - c.back);
    // The faster it moves, the lower it gets (a quick jump becomes a dot for a moment); fast typing squeezes less.
    double speed = MAX(fabs(c.vf), fabs(c.vb));
    double squash = MAX(0.0, MIN(1.0, speed / (320.0 + 380.0 * fast)));
    // Every keystroke gives it a small push: a letter makes it a touch taller and wider, a deletion a touch smaller.
    c.pulse *= exp(-dt / 0.11);
    double pk = c.pulse * (1.0 - 0.5 * fast);
    double hPulse = c.pulseDelete ? -0.08 * pk : 0.10 * pk, wPulse = c.pulseDelete ? -0.14 * pk : 0.14 * pk;
    double h = MAX(W, H * (1.0 - 0.72 * squash) * (1.0 + hPulse));
    double w = W * (1.0 + wPulse) + span;
    double cx = (c.front + c.back) / 2.0;

    BOOL settled = span < 0.2 && speed < 1 && fabs(c.front - tx) < 0.2 && c.pulse < 0.01;
    if (settled) { c.front = c.back = tx; }
    if (!isfinite(cx) || !isfinite(c.y) || !isfinite(w) || !isfinite(h) || w <= 0 || h <= 0) {
        c.placed = NO;
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    c.bar.hidden = !shown;
    c.bar.bounds = CGRectMake(0, 0, w, h);
    c.bar.cornerRadius = MIN(w, h) / 2.0;
    c.bar.position = CGPointMake(cx, c.y);
    UIColor *tint = native.tintColor ?: input.tintColor ?: UIColor.systemBlueColor;
    c.bar.backgroundColor = [tint colorWithAlphaComponent:0.92].CGColor;
    [CATransaction commit];
    if (settled && shown && now - c.lastMove > 0.55 && now - c.lastKey > 0.55) CLDCaretBlink(c, YES);
    // At rest drop to 12 fps (saves CPU/GPU while keeping tap-to-move responsive).
    link.preferredFramesPerSecond = settled ? 12 : 0;   // 0 = the display's own rate while it moves
}
@end

// A keystroke in the edited field: the tempo, the push, and the full frame rate right away.
static void CLDCaretKey(UIView *v) {
    CLDCaret *c = gCaret;
    if (!c || c.input != v) return;
    CFTimeInterval now = CACurrentMediaTime();
    NSInteger len = CLDTextLength(v);
    double gap = now - c.lastKey;
    if (c.lastKey > 0 && gap > 0.02 && gap < 1.5) c.tempo = c.tempo * 0.65 + MIN(15.0, 1.0 / gap) * 0.35;
    c.lastKey = now;
    c.pulseDelete = len < c.lastLen;
    c.lastLen = len;
    c.pulse = 1;
    CLDCaretBlink(c, NO);
    c.bar.opacity = 1;
    gLink.preferredFramesPerSecond = 0;
}

BOOL CLDInVideoEditor(UIView *v);
static void CLDCaretStart(UIView *input) {
    if (!CLDCaretOn() || !input.window || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (CLDInVideoEditor(input)) return;   // 2.1.19: TikTok's video editor keeps its own caret
    if ([input respondsToSelector:@selector(isSecureTextEntry)] && [(id)input isSecureTextEntry]) return;
    if (gCaret.input == input && gCaret.native) return;
    CLDCaretStop();
    UIView *native = CLDFindNativeCaret(input);
    if (!native) return;
    CLDCaret *c = [CLDCaret new];
    c.input = input;
    c.native = native;
    c.bar = [CALayer layer];
    c.bar.contentsScale = UIScreen.mainScreen.scale;
    c.bar.allowsEdgeAntialiasing = YES;
    c.emptyMask = [CALayer layer];   // a mask with nothing in it: UIKit's caret draws nothing
    c.target = CGRectNull;
    c.lastNativeShown = CACurrentMediaTime();
    c.lastLen = CLDTextLength(input);
    gCaret = c;
    gLast = 0;
    gLink = [CADisplayLink displayLinkWithTarget:CLDCaretTicker.class selector:@selector(tick:)];
    [gLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

@interface CLDCaretObserver : NSObject
@end
@implementation CLDCaretObserver
+ (void)began:(NSNotification *)n {
    UIView *v = n.object;
    if (![v isKindOfClass:UIView.class]) return;
    // UIKit makes its caret view a moment after editing begins.
    dispatch_async(dispatch_get_main_queue(), ^{ if (v.isFirstResponder) CLDCaretStart(v); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (v.isFirstResponder && !gCaret.native) CLDCaretStart(v);
    });
}
+ (void)changed:(NSNotification *)n {
    UIView *v = n.object;
    if (![v isKindOfClass:UIView.class] || !v.isFirstResponder) return;
    if (gCaret.input != v) CLDCaretStart(v);
    CLDCaretKey(v);
}
+ (void)ended:(NSNotification *)n {
    if (n.object == gCaret.input) CLDCaretStop();
}
+ (void)background:(__unused NSNotification *)n { CLDCaretStop(); }
@end

__attribute__((constructor)) static void CLDCaretInit(void) {
    if (CLDModDisabled()) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSNotificationCenter *c = NSNotificationCenter.defaultCenter;
        Class o = CLDCaretObserver.class;
        [c addObserver:o selector:@selector(began:) name:UITextFieldTextDidBeginEditingNotification object:nil];
        [c addObserver:o selector:@selector(began:) name:UITextViewTextDidBeginEditingNotification object:nil];
        [c addObserver:o selector:@selector(changed:) name:UITextFieldTextDidChangeNotification object:nil];
        [c addObserver:o selector:@selector(changed:) name:UITextViewTextDidChangeNotification object:nil];
        [c addObserver:o selector:@selector(ended:) name:UITextFieldTextDidEndEditingNotification object:nil];
        [c addObserver:o selector:@selector(ended:) name:UITextViewTextDidEndEditingNotification object:nil];
        [c addObserver:o selector:@selector(background:) name:UIApplicationWillResignActiveNotification object:nil];
        [c addObserver:o selector:@selector(background:) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [c addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            if (!CLDCaretOn()) CLDCaretStop();
        }];
    });
}
