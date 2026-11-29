// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Адаптивный интерфейс» (feature.adaptiveUI) — BACK in 0.101 (owner: «верни функцию «адаптивный интерфейс», только
// сделай переключения цветов очень плавными, без дёрганий, и чтобы они без перезагрузки применялись везде»).
//
// What changed against the 0.84–0.97 version (removed in 0.98 for its jerky steps):
//  • The colour no longer JUMPS twice a second (a 0.5 s timer that set a new colour and let every surface run its
//    own 0.32 s animation — overlapping restarts were the jerk). Sampling only moves a TARGET; a display link
//    (≤ 60 Hz, only while the colour is still moving) eases the live colour toward it with an exponential curve
//    (time constant 0.9 s), so the colour flows continuously, frame by frame, with no steps and no overshoot.
//  • The feed glows are written every frame with implicit animations off — they never lag or restart.
//  • MeowTok's own chrome (tab bar capsule, feed tabs plate, glass panels, accent) hears the colour ~12 times a second
//    and follows with a short blend from where it is on screen (BeginFromCurrentState), so it moves as one flow.
//  • Samples are cheap and never taken mid-gesture: only the video player's own view is drawn into a 12×16 bitmap
//    (not the whole window), not while the feed is being dragged or decelerating, and a run of samples is averaged
//    (a cut in the video turns the colour, a flicker does not).
//  • Switching it on / off needs no restart: the glows fade in / out, the live accent hands back to the chosen one.
// TikTok's own colours tinted by «Цвета TikTok под акцент» take the live hue for everything drawn from then on.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDTheme.h"

NSString * const CLDAdaptiveDidChangeNotification = @"CLDAdaptiveDidChangeNotification";
// How long a surface blends to the colour it is told (consumers animate BeginFromCurrentState). A little longer than
// the interval between notifications, so consecutive blends overlap into one smooth motion.
const NSTimeInterval CLDAdaptiveFlowDuration = 0.18;

static BOOL gOn = NO;
static double gCur[3], gTgt[3];            // live colour and the target, RGB 0…1
static BOOL gHasCur = NO, gHasTgt = NO;
static double gGlow = 0, gGlowTgt = 0;     // glow strength (0…1): fades in when switched on, out when off
static UIColor *gCurrent;                  // the live colour as last announced (nil while off)
static NSHashTable<UIView *> *gViews;      // feed interaction views (weak)
static const void *kGlowKey = &kGlowKey;   // @[bottom, top] gradient layers on a feed view
static CADisplayLink *gLink;
static CFTimeInterval gLastNotify;

UIColor *CLDAdaptiveColor(void) { return gOn ? gCurrent : nil; }
BOOL CLDAdaptiveIsOn(void) { return gOn; }

static UIColor *CLDRGB(const double c[3]) { return [UIColor colorWithRed:c[0] green:c[1] blue:c[2] alpha:1]; }

#pragma mark - glows

static CAGradientLayer *CLDGlowLayer(void) {
    CAGradientLayer *l = [CAGradientLayer layer];
    l.name = @"cld.ambient";   // «cld.»: the accent tint leaves its colours alone
    l.startPoint = CGPointMake(0.5, 0);
    l.endPoint = CGPointMake(0.5, 1);
    return l;
}

// One feed view's two glows (a soft rise from the bottom behind the caption, a lighter one from the top behind the
// tabs), in the live colour at the current strength. No implicit animation: called every frame while moving.
static void CLDPaintGlows(UIView *main) {
    NSArray<CAGradientLayer *> *glow = objc_getAssociatedObject(main, kGlowKey);
    if (gGlow <= 0.001 || !gHasCur) {
        if (glow) {
            for (CALayer *l in glow) [l removeFromSuperlayer];
            objc_setAssociatedObject(main, kGlowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!glow) {
        glow = @[CLDGlowLayer(), CLDGlowLayer()];
        glow[0].locations = @[@0, @0.45, @1];
        objc_setAssociatedObject(main, kGlowKey, glow, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CAGradientLayer *bottom = glow[0], *top = glow[1];
    if (bottom.superlayer != main.layer) [main.layer insertSublayer:bottom atIndex:0];
    if (top.superlayer != main.layer) [main.layer insertSublayer:top atIndex:0];
    CGRect b = main.bounds;
    CGRect bf = CGRectMake(0, b.size.height * 0.52, b.size.width, b.size.height * 0.48);
    CGRect tf = CGRectMake(0, 0, b.size.width, b.size.height * 0.24);
    if (!CGRectEqualToRect(bottom.frame, bf)) bottom.frame = bf;
    if (!CGRectEqualToRect(top.frame, tf)) top.frame = tf;
    UIColor *c = CLDRGB(gCur);
    double k = gGlow;
    bottom.colors = @[(id)[c colorWithAlphaComponent:0].CGColor, (id)[c colorWithAlphaComponent:0.28 * k].CGColor,
                      (id)[c colorWithAlphaComponent:0.62 * k].CGColor];
    top.colors = @[(id)[c colorWithAlphaComponent:0.42 * k].CGColor, (id)[c colorWithAlphaComponent:0].CGColor];
    [CATransaction commit];
}

#pragma mark - sampling

// The feed view resting on screen (not mid-swipe, not under a sheet or another page).
static UIView *CLDRestingFeedView(void) {
    for (UIView *v in gViews.allObjects) {
        if (!v.window || v.hidden || !v.window.isKeyWindow) continue;
        CGRect r = [v convertRect:v.bounds toView:nil];
        if (fabs(r.origin.y) > 40 || fabs(r.origin.x) > 40 || r.size.height < 300) continue;
        CGPoint probe = CGPointMake(CGRectGetMidX(r), CGRectGetMinY(r) + r.size.height * 0.38);
        UIView *hit = [v.window hitTest:probe withEvent:nil];
        UIView *cell = v.superview.superview ?: v.superview;
        if (hit && cell && ![hit isDescendantOfView:cell] && ![cell isDescendantOfView:hit]) continue;
        return v;
    }
    return nil;
}

// Is any list between the view and the window being dragged / still moving? Then no sample (no hitch mid-gesture).
static BOOL CLDInMotion(UIView *v) {
    for (UIView *s = v.superview; s; s = s.superview)
        if ([s isKindOfClass:UIScrollView.class] && (((UIScrollView *)s).isDragging || ((UIScrollView *)s).isDecelerating)) return YES;
    return NO;
}

// The video player of the feed cell that holds `main` (only that view is drawn — cheap).
static UIView *CLDPlayerViewNear(UIView *main) {
    static Class player;
    if (!player) player = objc_getClass("AWEPlayVideoPlayerControllerBackgroundView") ?: objc_getClass("TTKFeedPlayerContainerView");
    UIView *root = main.superview;
    if (!root || !player) return nil;
    for (UIView *s in root.subviews) if ([s isKindOfClass:player]) return s;
    for (UIView *s in root.subviews) for (UIView *t in s.subviews) if ([t isKindOfClass:player]) return t;
    return nil;
}

static BOOL CLDSampleView(UIView *v, double out[3]) {
    CGSize vs = v.bounds.size;
    if (vs.width < 50 || vs.height < 100) return NO;
    const int W = 12, H = 16;
    uint8_t *px = calloc(W * H, 4);
    if (!px) return NO;
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, W, H, 8, W * 4, sp, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(sp);
    if (!ctx) { free(px); return NO; }
    // Band 20 %…70 % of the player: the picture, not the caption / tabs areas.
    CGFloat y0 = vs.height * 0.20, bh = vs.height * 0.50;
    UIGraphicsPushContext(ctx);
    CGContextTranslateCTM(ctx, 0, H);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextScaleCTM(ctx, W / vs.width, H / bh);
    CGContextTranslateCTM(ctx, 0, -y0);
    BOOL ok = [v drawViewHierarchyInRect:v.bounds afterScreenUpdates:NO];
    UIGraphicsPopContext();
    CGContextRelease(ctx);
    if (!ok) { free(px); return NO; }
    double r = 0, g = 0, b = 0, wt = 0, maxV = 0;
    for (int i = 0; i < W * H; i++) {
        double R = px[i * 4] / 255.0, G = px[i * 4 + 1] / 255.0, B = px[i * 4 + 2] / 255.0;
        double mx = MAX(R, MAX(G, B)), mn = MIN(R, MIN(G, B));
        maxV = MAX(maxV, mx);
        double sat = mx > 0 ? (mx - mn) / mx : 0;
        double k = 0.12 + sat * sat * 2.0 + (mx > 0.15 && mx < 0.95 ? 0.2 : 0);
        r += R * k; g += G * k; b += B * k; wt += k;
    }
    free(px);
    if (wt <= 0 || maxV < 0.06) return NO;   // nothing drawn / a black frame: keep the colour
    UIColor *avg = [UIColor colorWithRed:r / wt green:g / wt blue:b / wt alpha:1];
    CGFloat h = 0, s = 0, br = 0, a = 1;
    [avg getHue:&h saturation:&s brightness:&br alpha:&a];
    if (s < 0.1) s = 0.1;   // a grey scene: a quiet tint of its hue, not grey chrome
    UIColor *c = [UIColor colorWithHue:h saturation:MIN(0.85, s * 1.4) brightness:MIN(0.82, MAX(0.5, br)) alpha:1];
    CGFloat R2, G2, B2, A2;
    [c getRed:&R2 green:&G2 blue:&B2 alpha:&A2];
    out[0] = R2; out[1] = G2; out[2] = B2;
    return YES;
}

#pragma mark - the flow

static void CLDAnnounce(BOOL force) {
    CFTimeInterval now = CACurrentMediaTime();
    if (!force && now - gLastNotify < 0.08) return;   // ~12 Hz: the consumers blend in between
    gLastNotify = now;
    gCurrent = gOn && gHasCur ? CLDRGB(gCur) : nil;
    CLDThemeSetLiveAccent(gCurrent);
    [NSNotificationCenter.defaultCenter postNotificationName:CLDAdaptiveDidChangeNotification object:nil];
}

static void CLDStopLink(void) { [gLink invalidate]; gLink = nil; }

@interface CLDAdaptiveClock : NSObject
@end
@implementation CLDAdaptiveClock
+ (void)tick:(CADisplayLink *)link {
    static CFTimeInterval last;
    CFTimeInterval now = link.timestamp, dt = last > 0 ? MIN(0.1, MAX(0.001, now - last)) : 1.0 / 60;
    last = now;
    if (!gHasTgt) { CLDStopLink(); last = 0; return; }
    if (!gHasCur) { memcpy(gCur, gTgt, sizeof gCur); gHasCur = YES; }
    double k = 1 - exp(-dt / 0.9);                    // colour: time constant 0.9 s
    double moved = 0;
    for (int i = 0; i < 3; i++) { double d = (gTgt[i] - gCur[i]) * k; gCur[i] += d; moved += fabs(gTgt[i] - gCur[i]); }
    double gk = 1 - exp(-dt / 0.45);                  // glow strength: 0.45 s
    gGlow += (gGlowTgt - gGlow) * gk;
    BOOL glowDone = fabs(gGlowTgt - gGlow) < 0.004;
    if (glowDone) gGlow = gGlowTgt;
    for (UIView *v in gViews.allObjects) if (v.window) CLDPaintGlows(v);
    BOOL done = moved < 0.003 && glowDone;
    if (done) memcpy(gCur, gTgt, sizeof gCur);
    if (gOn) CLDAnnounce(done);
    if (done) {
        CLDStopLink(); last = 0;
        if (!gOn) { gHasCur = gHasTgt = NO; gCurrent = nil; }
    }
}
@end

static void CLDStartLink(void) {
    if (gLink) return;
    gLink = [CADisplayLink displayLinkWithTarget:CLDAdaptiveClock.class selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) gLink.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    [gLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// A run of samples is averaged: the target follows the video, a single odd frame does not swing it.
static void CLDSample(void) {
    if (!gOn || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIView *rest = CLDRestingFeedView();
    if (!rest || CLDInMotion(rest)) return;
    UIView *player = CLDPlayerViewNear(rest) ?: rest.superview;
    double c[3];
    BOOL ok = NO;
    @try { ok = player && CLDSampleView(player, c); } @catch (__unused NSException *e) {}
    if (!ok) return;
    if (!gHasTgt) { memcpy(gTgt, c, sizeof gTgt); gHasTgt = YES; }
    else for (int i = 0; i < 3; i++) gTgt[i] += (c[i] - gTgt[i]) * 0.55;
    double diff = 0;
    for (int i = 0; i < 3; i++) diff += fabs(gTgt[i] - gCur[i]);
    if (!gHasCur || diff > 0.004 || fabs(gGlowTgt - gGlow) > 0.004) CLDStartLink();
}

static void CLDAdaptiveTrack(UIView *main) {
    if (!main.window) return;
    if (!gViews) gViews = [NSHashTable weakObjectsHashTable];
    [gViews addObject:main];
    CLDPaintGlows(main);
}

%hook TTKFeedInteractionMainView
- (void)didMoveToWindow {
    %orig;
    if (!gOn && !objc_getAssociatedObject(self, kGlowKey)) return;
    @try { CLDAdaptiveTrack((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    if (!gOn && !objc_getAssociatedObject(self, kGlowKey)) return;
    @try { CLDAdaptiveTrack((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

static void CLDAdaptiveSwitch(BOOL on) {
    if (on == gOn) return;
    gOn = on;
    if (on) {
        gGlowTgt = 1;
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {   // feed views already on screen
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) [w setNeedsLayout];
        }
        CLDSample();
    } else {
        // Glows fade out on the clock; the chosen accent comes back at once (its surfaces blend to it).
        gGlowTgt = 0;
        gCurrent = nil;
        CLDThemeSetLiveAccent(nil);
        [NSNotificationCenter.defaultCenter postNotificationName:CLDAdaptiveDidChangeNotification object:nil];
        if (gHasCur) { memcpy(gTgt, gCur, sizeof gTgt); gHasTgt = YES; CLDStartLink(); }
    }
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    // 2.1.1 (owner: «удали адаптированный интерфейс»): removed. Nothing is installed — no sampling timer, no display
    // link; the exported helpers stay (always «off») for the modules that ask.
    if ((YES)) return;
    gOn = [CLDSettings.shared boolForKey:@"feature.adaptiveUI"];
    gGlowTgt = gOn ? 1 : 0;
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        CLDAdaptiveSwitch([CLDSettings.shared boolForKey:@"feature.adaptiveUI"]);
    }];
    // A sample every 0.4 s while on (cheap: one small view into a 12×16 bitmap); the display link does the motion.
    NSTimer *tick = [NSTimer scheduledTimerWithTimeInterval:0.4 repeats:YES block:^(__unused NSTimer *t) {
        if (gOn) CLDSample();
    }];
    tick.tolerance = 0.08;
    %init;
}
