// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDBurnInGuard.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static NSString * const kFlag      = @"feature.oledShift";
__unused static NSString * const kIntensity = @"oled.intensity";   // points, 1…4
static const NSTimeInterval kPeriod = 20.0;
static const void *kShiftedKey = &kShiftedKey;            // marks windows whose transform is ours

// Pixel shift, as OLED TVs/phones do it: every 20 s all app windows drift to the
// next point of a Lissajous path (frequency ratio ≈ golden, so the path never closes
// and no pixel is reused on a fixed cycle). Moving the whole window moves every
// static element — tab bar, top tabs, side buttons, captions — and its touch areas
// with it. System keyboard windows are left alone; a window whose transform someone
// else set is skipped. The window is also zoomed by ~1–2 % so the shift never
// uncovers the screen edge. VERIFY ON DEVICE: text softening from the zoom.
@implementation CLDBurnInGuard {
    NSTimer *_timer;
    NSInteger _step;
    CGPoint _offset;
    CGFloat _amp;          // amplitude of the current path, to spot intensity changes
}

+ (instancetype)shared {
    static CLDBurnInGuard *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [CLDBurnInGuard new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserver:self selector:@selector(refresh) name:CLDSettingsDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(didBecomeActive) name:UIApplicationDidBecomeActiveNotification object:nil];
        [nc addObserver:self selector:@selector(didEnterBackground) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [nc addObserver:self selector:@selector(reapply) name:UIWindowDidBecomeVisibleNotification object:nil];
    }
    return self;
}

// 2.1.1 (owner, ТЗ 6.17: «убери настройку силы, оставь только переключатель»): one amplitude, 2 pt — enough to move
// every static pixel off its spot on the cycle, small enough that nothing reaches a screen edge.
- (CGFloat)intensity {
    return 2;
}

- (void)refresh {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    BOOL on = [CLDSettings.shared boolForKey:kFlag];
    if (on && !_timer) {
        _timer = [NSTimer scheduledTimerWithTimeInterval:kPeriod target:self
                                                selector:@selector(tick) userInfo:nil repeats:YES];
        _timer.tolerance = 2.0;
        CLDLog(@"OLED anti burn-in: on (±%.0f pt every %.0f s)", [self intensity], kPeriod);
        [self tick];
    } else if (!on) {
        if (_timer) {
            [_timer invalidate];
            _timer = nil;
        }
        if (!CGPointEqualToPoint(_offset, CGPointZero)) {
            _offset = CGPointZero;
            [self applyAnimated:YES];
            CLDLog(@"OLED anti burn-in: off");
        }
    } else if (on && [self intensity] != _amp) {
        [self tick];   // intensity changed
    }
}

- (void)tick {
    // While a system sheet is up (Files, share, pickers) the mod's window shift is a prime
    // suspect for «интерфейс ломается» on these remote-hosted sheets (owner 0.56): hold still,
    // keeping every window at identity until it closes.
    extern BOOL CLDSystemSheetUp(void);
    if (CLDSystemSheetUp()) { if (!CGPointEqualToPoint(_offset, CGPointZero)) { _offset = CGPointZero; [self applyAnimated:NO]; } return; }
    CGFloat r = _amp = [self intensity];
    CGFloat px = UIScreen.mainScreen.scale ?: 2.0;
    // A bounded there-and-back cycle (owner, 0.33): the old Lissajous used a golden
    // frequency ratio so the window never returned to the origin and slowly wandered
    // off — read on device as "it just shifts everything somewhere". Now the offset
    // walks a small 4-point diamond around the centre and comes straight back, so the
    // drift is always within ±r px and averages to zero.
    // Sideways only to the LEFT (owner 0.35): the feed's story-ringed avatars sit 2 pt from the
    // right edge and a step right pushed them off screen. See applyAnimated for how the right
    // edge stays put.
    static const CGPoint kCycle[4] = {{-1, 0}, {0, 1}, {-1, 0}, {0, -1}};
    CGPoint u = kCycle[_step++ & 3];
    _offset = CGPointMake(round(r * u.x * px) / px, round(r * u.y * px) / px);
    [self applyAnimated:YES];
}

// 0.69 (owner: «иногда проводник всё так же зависает — после открытия не отвечает на нажатия»): the
// shift used to go back to identity only on the NEXT tick (up to 20 s later), so a Files window
// opened meanwhile sat inside a stretched, shifted window and took no touches. Now at once.
- (void)holdForSheet {
    if (CGPointEqualToPoint(_offset, CGPointZero)) return;
    _offset = CGPointZero;
    [self applyAnimated:NO];
    CLDLog(@"OLED anti burn-in: held for a system window");
}

- (void)didBecomeActive {
    [self refresh];
    [self reapply];
}

- (void)didEnterBackground {
    if (_timer) {
        [_timer invalidate];
        _timer = nil;
    }
    if (!CGPointEqualToPoint(_offset, CGPointZero)) {
        _offset = CGPointZero;
        [self applyAnimated:NO];
    }
}

// New window, or back from background: put it at the current offset at once.
- (void)reapply {
    extern BOOL CLDSystemSheetUp(void);
    if (_timer && !CLDSystemSheetUp()) [self applyAnimated:NO];
}

- (void)applyAnimated:(BOOL)animated {
    BOOL reset = CGPointEqualToPoint(_offset, CGPointZero);
    // A bare shift uncovers a black sliver at the screen edge. Old way: zoom by 2×amplitude —
    // which also pushed edge content outwards (the feed's avatars went off the right edge).
    // Now, sideways: stretch by `dx` px and slide left by half of it, so the LEFT side moves
    // left by dx while the right edge stays exactly where it was (nothing leaves the screen,
    // no sliver). Up / down: a vertical stretch of 2×amplitude covers both edges while
    // shifting (≤ 1 %, not visible on text).
    CGFloat dx = fabs(MIN(0, _offset.x));
    NSMutableArray<UIWindow *> *wins = [NSMutableArray array];
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) {
            NSString *cls = NSStringFromClass(w.class);
            NSString *ln = w.layer.name ?: @"";
            // Never pixel-shift hardware-cutout aligned windows (CLDNotchLogoWindow), splash, lock, prank, or snow overlay windows!
            if ([cls containsString:@"Keyboard"] || [cls containsString:@"TextEffects"] ||
                [cls containsString:@"CLDLock"] || [cls containsString:@"CLDNotchLogo"] ||
                [cls containsString:@"CLDNewYear"] || [ln isEqualToString:@"cld.notch.win"] ||
                [ln isEqualToString:@"cld.splash.win"] || [ln isEqualToString:@"cld.prank.win"]) continue;
            BOOL ours = objc_getAssociatedObject(w, kShiftedKey) != nil;
            if (!ours && !CGAffineTransformIsIdentity(w.transform)) continue;
            if (!ours && reset) continue;
            objc_setAssociatedObject(w, kShiftedKey, reset ? nil : @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [wins addObject:w];
        }
    }
    void (^move)(void) = ^{
        for (UIWindow *w in wins) {
            if (reset) {
                w.transform = CGAffineTransformIdentity;
            } else {
                CGSize sz = w.bounds.size;
                CGFloat W = MAX(1.0, sz.width), H = MAX(1.0, sz.height);
                CGFloat sx = 1.0 + dx / W;
                CGFloat sy = self->_offset.y == 0 ? 1.0 : 1.0 + 2.0 * fabs(self->_offset.y) / H;
                w.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(sx, sy),
                                                      CGAffineTransformMakeTranslation(-dx / 2.0, self->_offset.y));
            }
        }
    };
    if (!animated) { move(); return; }
    [UIView animateWithDuration:2.5 delay:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction |
                                UIViewAnimationOptionCurveEaseInOut
                     animations:move completion:nil];
}

@end
