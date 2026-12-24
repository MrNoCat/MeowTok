// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Развлечения → Невесомость (fun.zeroG).
//
// Shake: every small UI element on screen (labels, icons, buttons, avatars — leaves of the
// view tree, not the video or full-screen containers) flies off and floats, pulled by the
// phone's tilt (CoreMotion gravity), bouncing off the screen edges. Shake again: everything
// springs back. Only view.transform is touched (layout, touches and TikTok's state stay), and
// each view gets back exactly the transform it had.
//
// Shake arrives as a motion event through -[UIApplication sendEvent:] (a first responder that
// eats -motionEnded: can't hide it); began/ended of one shake are debounced into one toggle.
#import <UIKit/UIKit.h>
#import <CoreMotion/CoreMotion.h>
#import <stdatomic.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

@interface CLDFloatBody : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, strong) UIView *snap;     // what actually flies (see -lift)
@property (nonatomic) CGFloat origAlpha;
@property (nonatomic) CGPoint base, off, vel;   // base: centre in window space at the start
@property (nonatomic) CGFloat angle, spin, radius;
@end
@implementation CLDFloatBody @end

@interface CLDZeroG : NSObject
+ (instancetype)shared;
- (BOOL)floating;
- (void)toggle;
- (void)landAnimated:(BOOL)animated;
- (CMMotionManager *)motionManager;
@end

@implementation CLDZeroG {
    NSMutableArray<CLDFloatBody *> *_bodies;
    UIView *_stage;
    NSArray<CLDFloatBody *> *_landingBodies;
    UIView *_landingStage;
    __weak UIView *_liftedRoot;
    CADisplayLink *_link;
    CMMotionManager *_motion;
    CFTimeInterval _last, _reliftAt;
    NSUInteger _frames;
    CGSize _screen;
}

static UIView *CLDTopRootView(UIWindow *win) {
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
        vc = vc.presentedViewController;
    }
    if ([vc isKindOfClass:UINavigationController.class]) {
        UIViewController *top = ((UINavigationController *)vc).topViewController;
        if (top && top.isViewLoaded && top.view.window == win) return top.view;
    }
    return (vc && vc.isViewLoaded && vc.view.window == win) ? vc.view : win;
}

+ (instancetype)shared {
    static CLDZeroG *z;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ z = [CLDZeroG new]; });
    return z;
}

- (BOOL)floating { return _bodies != nil; }
- (CMMotionManager *)motionManager {
    if (!_motion) _motion = [CMMotionManager new];
    return _motion;
}

- (void)finalizeLandingNow {
    NSArray<CLDFloatBody *> *lb = _landingBodies;
    UIView *ls = _landingStage;
    _landingBodies = nil;
    _landingStage = nil;
    for (CLDFloatBody *b in lb) {
        [b.snap.layer removeAllAnimations];
        if (b.view) b.view.alpha = b.origAlpha;
    }
    [ls removeFromSuperview];
}

- (void)toggle {
    if (_bodies) [self landAnimated:!UIAccessibilityIsReduceMotionEnabled()];
    else if (!UIAccessibilityIsReduceMotionEnabled()) [self lift];
}

static BOOL CLDFloatable(UIView *v) {
    if ([v isKindOfClass:UILabel.class] || [v isKindOfClass:UIImageView.class] || [v isKindOfClass:UIControl.class]) return YES;
    NSString *n = NSStringFromClass(v.class);
    if ([n containsString:@"Avatar"] || [n containsString:@"Button"] || [n containsString:@"Label"] || [n containsString:@"Icon"]) return YES;
    // Plates and chips too (0.42, owner: «прям всё летает»): a small view that draws something.
    CGFloat a = v.backgroundColor ? CGColorGetAlpha(v.backgroundColor.CGColor) : 0;
    if (a > 0.1 || v.layer.contents) return YES;
    return !v.subviews.count && v.layer.sublayers.count > 0;   // a drawn leaf (shape / gradient layers)
}

// 0.69 (owner: «при невесомости в ленте само видео тоже падает, а оно должно быть на месте»): the
// video stays — a view that shows it (the player's layer, its render / cover / photo views, any big
// picture) neither flies nor is looked into.
static BOOL CLDIsVideoSurface(UIView *v, CGFloat area, CGFloat screenArea) {
    NSString *lc = NSStringFromClass(v.layer.class);
    if ([lc containsString:@"AVPlayerLayer"] || [lc containsString:@"MetalLayer"] || [lc containsString:@"AVSampleBuffer"]) return YES;
    for (CALayer *l in v.layer.sublayers) {
        NSString *ln = NSStringFromClass(l.class);
        if ([ln containsString:@"AVPlayerLayer"] || [ln containsString:@"MetalLayer"] || [ln containsString:@"AVSampleBuffer"]) return YES;
    }
    if (area < screenArea * 0.08) return NO;
    // Only the player's own surfaces by name (a cell or page named «…Video…» holds the buttons,
    // which must still fly).
    NSString *n = NSStringFromClass(v.class);
    for (NSString *m in @[@"PlayerView", @"RenderView", @"PlaybackView", @"PlayerContainerView", @"PlayerLayerView", @"CoverView"])
        if ([n hasSuffix:m]) return YES;
    return [v isKindOfClass:UIImageView.class];   // a big picture: the cover / a photo post
}

// 0.42 (owner: «все элементы куда-то пропадают»): moving the views themselves left most of
// them clipped away by the cells / scroll views / stacks they sit in. Now each element is
// snapshotted into one stage over the whole window, the original turns invisible (layout,
// touches and TikTok's state stay as they were), and the snapshots fly; landing puts them
// back over the originals, then the originals return.
- (void)lift {
    [self finalizeLandingNow];
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    UIWindow *win = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) return;
    UIView *rootView = CLDTopRootView(win);
    _liftedRoot = rootView;
    _screen = win.bounds.size;
    CGFloat screenArea = _screen.width * _screen.height;
    NSMutableArray<CLDFloatBody *> *bodies = [NSMutableArray array];
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:rootView];
    for (int d = 0; d < 40 && level.count && bodies.count < 140; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            // 0.84 (owner: «значки не летают»): MeowTok's own badges / frames fly too; only the
            // konatas (they float by themselves) and this stage stay out.
            NSString *cn = NSStringFromClass(v.class);
            if (v.hidden || v.alpha < 0.05 || v == _stage || [cn hasPrefix:@"CLDKonata"] || [cn hasPrefix:@"CLDFloat"]) continue;
            CGRect f = [v convertRect:v.bounds toView:win];
            if (!CGRectIntersectsRect(f, win.bounds)) continue;
            CGFloat area = f.size.width * f.size.height;
            if (v != win && CLDIsVideoSurface(v, area, screenArea)) continue;   // the video stays put
            if (v != win && CLDFloatable(v) && f.size.width >= 6 && f.size.height >= 6 && area < screenArea * 0.3) {
                UIView *snap = [v snapshotViewAfterScreenUpdates:NO];
                if (!snap) continue;
                CLDFloatBody *b = [CLDFloatBody new];
                b.view = v;
                b.snap = snap;
                b.origAlpha = v.alpha;
                snap.frame = f;
                b.base = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
                double dir = arc4random_uniform(6283) / 1000.0, speed = 250 + arc4random_uniform(450);
                b.vel = CGPointMake(cos(dir) * speed, sin(dir) * speed);
                b.spin = (arc4random_uniform(600) / 100.0 - 3.0);
                b.radius = MIN(MAX(f.size.width, f.size.height) / 2.0, 60);
                [bodies addObject:b];
                if (bodies.count >= 140) break;
                continue;   // its insides fly with it
            }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    if (!bodies.count) { [_motion stopDeviceMotionUpdates]; return; }
    _stage = [[UIView alloc] initWithFrame:win.bounds];
    _stage.userInteractionEnabled = NO;
    _stage.layer.zPosition = 9000;
    [win addSubview:_stage];
    for (CLDFloatBody *b in bodies) {
        [_stage addSubview:b.snap];
        b.view.alpha = 0;
    }
    _bodies = bodies;
    CMMotionManager *mm = [self motionManager];
    if (mm.deviceMotionAvailable) {
        mm.deviceMotionUpdateInterval = 1.0 / 60;
        [mm startDeviceMotionUpdates];
    }
    _last = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    if (@available(iOS 15.0, *)) _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy] impactOccurred];
    CLDLog(@"zero-g: %lu views afloat", (unsigned long)bodies.count);
}

// 0.84 (owner: «врубаешь невесомость на одном видео, переходишь на другое — интерфейс остаётся с
// прошлого»): the snapshots belong to the screen they were taken from. When most originals left
// the window or moved away (the feed went to another video, a page was pushed), the old pieces go
// at once, and once the new screen has settled it takes off instead.
- (BOOL)screenChanged {
    UIWindow *win = (UIWindow *)_stage.superview;
    if (![win isKindOfClass:UIWindow.class]) return YES;
    if (!_liftedRoot || !_liftedRoot.window || CLDTopRootView(win) != _liftedRoot) return YES;
    NSUInteger gone = 0, n = 0;
    for (CLDFloatBody *b in _bodies) {
        n++;
        UIView *v = b.view;
        if (!v || !v.window || v.hidden) { gone++; continue; }
        CGRect f = [v convertRect:v.bounds toView:win];
        if (hypot(CGRectGetMidX(f) - b.base.x, CGRectGetMidY(f) - b.base.y) > 60) gone++;
    }
    return n && gone * 10 >= n * 2;
}

- (void)step:(CADisplayLink *)link {
    CFTimeInterval now = link.timestamp, dt = _last ? MIN(now - _last, 1.0 / 30) : 1.0 / 60;
    _last = now;
    if (_reliftAt > 0) {   // waiting for the new screen to settle
        if (now >= _reliftAt) {
            _reliftAt = 0;
            [_link invalidate];
            _link = nil;
            _bodies = nil;
            [self lift];
        }
        return;
    }
    if (++_frames % 10 == 0 && [self screenChanged]) {
        for (CLDFloatBody *b in _bodies) if (b.view) b.view.alpha = b.origAlpha;
        [_stage removeFromSuperview];
        _stage = nil;
        _bodies = [NSMutableArray array];   // still «floating» while the new screen settles
        _reliftAt = now + 0.6;
        return;
    }
    CMAcceleration g = _motion.deviceMotion ? _motion.deviceMotion.gravity : (CMAcceleration){0, -1, 0};
    CGPoint acc = CGPointMake(g.x * 1400, -g.y * 1400);   // screen y grows downwards
    CGFloat drag = pow(0.55, dt);
    for (CLDFloatBody *b in _bodies) {
        if (b.view && b.view.alpha > 0.01) b.view.alpha = 0;   // TikTok faded it back in
        CGPoint vel = CGPointMake((b.vel.x + acc.x * dt) * drag, (b.vel.y + acc.y * dt) * drag);
        CGPoint off = CGPointMake(b.off.x + vel.x * dt, b.off.y + vel.y * dt);
        CGFloat x = b.base.x + off.x, y = b.base.y + off.y, r = b.radius;
        if (x < r) { off.x += r - x; vel.x = fabs(vel.x) * 0.7; b.spin = -b.spin * 0.8; }
        if (x > _screen.width - r) { off.x -= x - (_screen.width - r); vel.x = -fabs(vel.x) * 0.7; b.spin = -b.spin * 0.8; }
        if (y < r) { off.y += r - y; vel.y = fabs(vel.y) * 0.7; }
        if (y > _screen.height - r) { off.y -= y - (_screen.height - r); vel.y = -fabs(vel.y) * 0.7; }
        b.vel = vel;
        b.off = off;
        b.spin *= pow(0.8, dt);
        b.angle += b.spin * dt;
        b.snap.transform = CGAffineTransformConcat(CGAffineTransformMakeRotation(b.angle), CGAffineTransformMakeTranslation(off.x, off.y));
    }
}

- (void)landAnimated:(BOOL)animated {
    _reliftAt = 0;
    [_link invalidate];
    _link = nil;
    [_motion stopDeviceMotionUpdates];
    [self finalizeLandingNow];
    NSArray<CLDFloatBody *> *bodies = _bodies;
    UIView *stage = _stage;
    _bodies = nil;
    _stage = nil;
    if (!bodies.count && !stage) return;
    if (!animated) {
        for (CLDFloatBody *b in bodies) if (b.view) b.view.alpha = b.origAlpha;
        [stage removeFromSuperview];
        return;
    }
    _landingBodies = bodies;
    _landingStage = stage;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    __weak typeof(self) ws = self;
    [UIView animateWithDuration:0.9 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ for (CLDFloatBody *b in bodies) b.snap.transform = CGAffineTransformIdentity; }
                     completion:^(__unused BOOL f) {
        CLDZeroG *s = ws;
        if (s && s->_landingStage == stage) {
            [s finalizeLandingNow];
        } else {
            for (CLDFloatBody *b in bodies) if (b.view) b.view.alpha = b.origAlpha;
            [stage removeFromSuperview];
        }
    }];
}

@end

// One shake = one toggle (began/ended and both routes below are debounced). Landing works
// even after the switch was turned off mid-float.
// 2.1.22 (owner: «Невесомость врубается после каждого шороха»): iOS calls a light jolt a shake too. It now takes a real
// shake: the strongest jolt of the last 0.8 s must reach 2 g (the phone's own accelerometer, read at 30 Hz on a serial
// background queue sharing CLDZeroG's single CMMotionManager).
static BOOL gShakeMeterActive = NO;
static NSOperationQueue *gShakeQueue;
static _Atomic double gShakePeak = 0.0;
static _Atomic double gShakePeakAt = 0.0;
static void CLDShakeMeter(BOOL on) {
    CMMotionManager *mm = [CLDZeroG.shared motionManager];
    if (on && !gShakeMeterActive) {
        if (!mm.accelerometerAvailable) return;
        if (!gShakeQueue) {
            gShakeQueue = [NSOperationQueue new];
            gShakeQueue.maxConcurrentOperationCount = 1;
            gShakeQueue.qualityOfService = NSQualityOfServiceUtility;
        }
        gShakeMeterActive = YES;
        mm.accelerometerUpdateInterval = 1.0 / 30;
        [mm startAccelerometerUpdatesToQueue:gShakeQueue withHandler:^(CMAccelerometerData *d, __unused NSError *e) {
            if (!d) return;
            double g = sqrt(d.acceleration.x * d.acceleration.x + d.acceleration.y * d.acceleration.y + d.acceleration.z * d.acceleration.z);
            double now = CACurrentMediaTime();
            double prev = atomic_load_explicit(&gShakePeak, memory_order_relaxed);
            double prevAt = atomic_load_explicit(&gShakePeakAt, memory_order_relaxed);
            if (g > prev || now - prevAt > 0.8) {
                atomic_store_explicit(&gShakePeak, g, memory_order_relaxed);
                atomic_store_explicit(&gShakePeakAt, now, memory_order_relaxed);
            }
        }];
    } else if (!on && gShakeMeterActive) {
        gShakeMeterActive = NO;
        [mm stopAccelerometerUpdates];
    }
}

static void CLDZeroGShake(void) {
    static CFTimeInterval lastToggle;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - lastToggle < 1.2) return;
    @try {
        if (![CLDZeroG.shared floating] && (![CLDSettings.shared boolForKey:@"fun.zeroG"] || UIAccessibilityIsReduceMotionEnabled())) return;
        double peak = atomic_load_explicit(&gShakePeak, memory_order_relaxed);
        double peakAt = atomic_load_explicit(&gShakePeakAt, memory_order_relaxed);
        if (gShakeMeterActive && (peak < 2.0 || now - peakAt > 0.8)) return;   // a light jolt, not a shake
        lastToggle = now;
        [CLDZeroG.shared toggle];
    } @catch (__unused NSException *e) {}
}

%hook UIApplication
- (void)sendEvent:(UIEvent *)event {
    %orig;
    if (event.type == UIEventTypeMotion && event.subtype == UIEventSubtypeMotionShake) CLDZeroGShake();
}
%end

%hook UIWindow
- (void)motionEnded:(UIEventSubtype)motion withEvent:(UIEvent *)event {
    %orig;
    if (motion == UIEventSubtypeMotionShake) CLDZeroGShake();
}
%end

// For the konatas (CLDKonata): they float with everything else while zero-g is on, pulled by
// the same tilt.
@interface CLDZeroG (CLDKonata)
- (CGPoint)tiltPull;
@end
@implementation CLDZeroG (CLDKonata)
- (CGPoint)tiltPull {
    CMMotionManager *m = [self motionManager];
    CMAcceleration g = m.deviceMotion ? m.deviceMotion.gravity : (CMAcceleration){0, -1, 0};
    return CGPointMake(g.x * 1400, -g.y * 1400);
}
@end

BOOL CLDZeroGFloating(void) { return [CLDZeroG.shared floating]; }
CGPoint CLDZeroGPull(void) { return [CLDZeroG.shared tiltPull]; }

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL (^wantZeroG)(void) = ^{
            return (BOOL)([CLDSettings.shared boolForKey:@"fun.zeroG"] && !CLDPerfMode() && !UIAccessibilityIsReduceMotionEnabled());
        };
        CLDShakeMeter(wantZeroG() && UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            BOOL on = wantZeroG();
            CLDShakeMeter(on && UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
            if (!on && [CLDZeroG.shared floating]) [CLDZeroG.shared landAnimated:YES];
        }];
        [nc addObserverForName:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            BOOL on = wantZeroG();
            CLDShakeMeter(on && UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
            if (!on && [CLDZeroG.shared floating]) [CLDZeroG.shared landAnimated:NO];
        }];
        [nc addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            CLDShakeMeter(NO);
        }];
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            CLDShakeMeter(NO);
            if ([CLDZeroG.shared floating]) [CLDZeroG.shared landAnimated:NO];
        }];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            CLDShakeMeter(wantZeroG());
        }];
    });
}
