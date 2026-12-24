// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Против укачивания» (fun.motionCues, owner 0.84: «как на айфонах — появляются точки, двигаются в
// зависимости от движения, подстраивают цвет под то, где они»).
//
// Like iOS 18's Vehicle Motion Cues: two columns of dots along the left and right edges. The phone's
// accelerometer (CoreMotion userAcceleration: the push of the car, gravity removed) moves them the way
// the body feels it — braking slides them forward, a turn slides them sideways — on a damped spring,
// so they glide and settle. Each dot is drawn in DIFFERENCE blend: light over dark parts of the
// screen, dark over light ones, always visible. They sit in their own window that takes no touches.
//
// 2.1.24 (owner: «оптимизируй точки укачивания»): no blending with the screen any more (it made the GPU redraw what lies
// under every dot each frame). A dot is dark grey with a thin white rim, seen on any picture; one dot a row, the rows
// staggered between two distances from the edge; all of them are one layer that moves as a whole (one change a frame).
// When the phone has been still for 5 s they fade out and the display link drops to 10 frames a second without drawing;
// a push brings them back.
#import <UIKit/UIKit.h>
#import <CoreMotion/CoreMotion.h>
#import "CLDSettings.h"

@interface CLDCuesWindow : UIWindow
@end
@implementation CLDCuesWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e { return nil; }   // never takes a touch
@end

@interface CLDMotionCues : NSObject
+ (instancetype)shared;
- (void)sync;
@end

@implementation CLDMotionCues {
    CLDCuesWindow *_win;
    CALayer *_field;   // every dot, moved as one
    CMMotionManager *_mm;
    CADisplayLink *_link;
    CGPoint _off, _vel;
    CGPoint _push;     // low-passed felt push: x sideways, y forward (g)
    CGPoint _steady;   // slower: a car pushes for seconds, a hand only trembles
    CFTimeInterval _last, _moved;
    BOOL _shown;
}
+ (instancetype)shared { static CLDMotionCues *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [self new]; }); return s; }

- (UIWindowScene *)scene {
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class] && sc.activationState == UISceneActivationStateForegroundActive) return (UIWindowScene *)sc;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) if ([sc isKindOfClass:UIWindowScene.class]) return (UIWindowScene *)sc;
    return nil;
}

- (void)start {
    if (_win) return;
    UIWindowScene *sc = [self scene];
    if (!sc) return;
    _win = [[CLDCuesWindow alloc] initWithWindowScene:sc];
    _win.windowLevel = UIWindowLevelAlert + 5;
    _win.userInteractionEnabled = NO;
    _win.backgroundColor = UIColor.clearColor;
    _win.rootViewController = [UIViewController new];
    _win.rootViewController.view.backgroundColor = UIColor.clearColor;
    _win.rootViewController.view.userInteractionEnabled = NO;
    _win.hidden = NO;
    CGSize S = _win.bounds.size;
    _field = [CALayer layer];
    _field.frame = CGRectMake(0, 0, S.width, S.height);
    _field.opacity = 0;
    // Rows 62 pt apart over the middle 72 % of the height; each row one dot a side, 16 or 40 pt from the edge in turn.
    CGFloat gap = 62;
    int rows = MAX(3, (int)floor(S.height * 0.72 / gap));
    CGFloat top = (S.height - gap * (rows - 1)) / 2;
    CGColorRef fill = [UIColor colorWithRed:0x2A / 255.0 green:0x2A / 255.0 blue:0x2E / 255.0 alpha:0.67].CGColor;
    CGColorRef rim = [UIColor colorWithWhite:1 alpha:0.43].CGColor;
    for (int i = 0; i < rows; i++) {
        CGFloat inset = i % 2 == 0 ? 16 : 40, y = top + i * gap;
        for (int side = 0; side < 2; side++) {
            CALayer *d = [CALayer layer];
            d.bounds = CGRectMake(0, 0, 9, 9);
            d.cornerRadius = 4.5;
            d.backgroundColor = fill;
            d.borderColor = rim;
            d.borderWidth = 1;
            d.position = CGPointMake(side == 0 ? inset : S.width - inset, y);
            [_field addSublayer:d];
        }
    }
    [_win.rootViewController.view.layer addSublayer:_field];
    if (!_mm) _mm = [CMMotionManager new];
    if (_mm.deviceMotionAvailable) { _mm.deviceMotionUpdateInterval = 1.0 / 30; [_mm startDeviceMotionUpdates]; }
    _off = _vel = _push = _steady = CGPointZero;
    _last = 0;
    _moved = 0;
    _shown = NO;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    [self pace:NO];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)pace:(BOOL)fast {
    if (@available(iOS 15.0, *)) _link.preferredFrameRateRange = fast ? CAFrameRateRangeMake(30, 60, 60) : CAFrameRateRangeMake(10, 10, 10);
    else _link.preferredFramesPerSecond = fast ? 60 : 10;
}

- (void)stop {
    [_link invalidate]; _link = nil;
    [_mm stopDeviceMotionUpdates];
    _win.hidden = YES;
    _win.windowScene = nil;
    _win = nil;
    _field = nil;
}

// 2.1.6 (owner: «точки против укачивания должны повторять логику и физику как у айфонов»). As in iOS 18's Vehicle
// Motion Cues the dots show the push the body feels: the car speeds up — they slide back (down the screen); it brakes —
// forward (up); a turn — outward, away from its centre. CoreMotion's userAcceleration already points along that felt push
// (its sign is the reverse of the motion). The car's forward / sideways directions are found from gravity, whatever the
// phone's tilt: the screen's top and the phone's back, laid flat into the horizontal plane, are «forward», the screen's
// right edge is «sideways» (the old code read raw device axes, so a phone held upright saw braking as nothing, and both
// directions were reversed). A short low-pass keeps hand jitter out; a near-critically damped spring carries the dots.
typedef struct { double x, y, z; } CLDV3;
static CLDV3 CLDV(double x, double y, double z) { return (CLDV3){ x, y, z }; }
static double CLDDot(CLDV3 a, CLDV3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static CLDV3 CLDFlat(CLDV3 v, CLDV3 g) { double k = CLDDot(v, g); return CLDV(v.x - k * g.x, v.y - k * g.y, v.z - k * g.z); }
static CLDV3 CLDNorm(CLDV3 v) { double n = sqrt(CLDDot(v, v)); return n > 1e-6 ? CLDV(v.x / n, v.y / n, v.z / n) : CLDV(0, 0, 0); }

- (void)step:(CADisplayLink *)l {
    CFTimeInterval now = l.timestamp, dt = _last ? MIN(now - _last, 1.0 / 20) : 1.0 / 60;
    _last = now;
    CMDeviceMotion *m = _mm.deviceMotion;
    double fwd = 0, side = 0;
    if (m) {
        CLDV3 g = CLDNorm(CLDV(m.gravity.x, m.gravity.y, m.gravity.z));
        CLDV3 u = CLDV(m.userAcceleration.x, m.userAcceleration.y, m.userAcceleration.z);
        CLDV3 top = CLDFlat(CLDV(0, 1, 0), g), back = CLDFlat(CLDV(0, 0, -1), g);
        // Pick the axis with larger horizontal projection (summing top + back cancels out at ~45 deg forward tilt).
        CLDV3 F = CLDNorm(CLDDot(top, top) >= CLDDot(back, back) ? top : back);
        CLDV3 R = CLDNorm(CLDFlat(CLDV(1, 0, 0), g));
        fwd = CLDDot(u, F);    // felt push towards the screen's top (forward), in g
        side = CLDDot(u, R);   // felt push towards the screen's right, in g
        if (fabs(fwd) < 0.012) fwd = 0;   // a still hand / a smooth road: the dots rest
        if (fabs(side) < 0.012) side = 0;
    }
    double lp = MIN(1.0, dt / 0.16), slow = MIN(1.0, dt * 60 * 0.08);
    _push.x += (side - _push.x) * lp;
    _push.y += (fwd - _push.y) * lp;
    _steady.x += (side - _steady.x) * slow;
    _steady.y += (fwd - _steady.y) * slow;
    if (fabs(_steady.x) > 0.036 || fabs(_steady.y) > 0.036 || !_moved) _moved = now;   // about 0.35 m/s²
    BOOL want = now - _moved < 5.0;
    if (want != _shown) {
        _shown = want;
        [self pace:want];
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
        a.fromValue = @(_field.presentationLayer ? _field.presentationLayer.opacity : _field.opacity);
        a.toValue = @(want ? 1 : 0);
        a.duration = want ? 0.25 : 0.7;
        _field.opacity = want ? 1 : 0;
        [_field addAnimation:a forKey:@"cld.fade"];
    }
    if (!want) { _off = _vel = CGPointZero; return; }   // faded out: nothing to move
    // Screen points: up for a forward push, outward (left / right) for a sideways one.
    CGPoint target = CGPointMake(MAX(-38, MIN(38, _push.x * 380)), MAX(-80, MIN(80, -_push.y * 560)));
    const CGFloat k = 34, c = 2 * sqrt(34) * 0.92;
    _vel.x += ((target.x - _off.x) * k - _vel.x * c) * dt;
    _vel.y += ((target.y - _off.y) * k - _vel.y * c) * dt;
    _off.x += _vel.x * dt;
    _off.y += _vel.y * dt;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _field.transform = CATransform3DMakeTranslation(_off.x, _off.y, 0);
    [CATransaction commit];
}

- (void)sync {
    BOOL on = [CLDSettings.shared boolForKey:@"fun.motionCues"] && UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    if (on) [self start]; else [self stop];
}
@end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    dispatch_async(dispatch_get_main_queue(), ^{
        [CLDMotionCues.shared sync];
        for (NSString *n in @[CLDSettingsDidChangeNotification, UIApplicationDidBecomeActiveNotification, UIApplicationWillResignActiveNotification, UIApplicationDidEnterBackgroundNotification])
            [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue
                                                        usingBlock:^(__unused NSNotification *x) { [CLDMotionCues.shared sync]; }];
    });
}
