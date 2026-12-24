// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Моушен блюр» (fun.motionBlur) — v2.3 jitter-free rewrite:
//   • Pure CABackdropLayer sublayer (NEVER inserts a UIView into sv.superview, so TikTok's profile tab pager,
//     Reposts ↔ Videos horizontal swipe, AutoLayout and UICollectionView layoutSubviews are NEVER disturbed!).
//   • Singleton active backdrop across the entire app: impossible to stack nested CABackdropLayers when scrolling
//     inside nested scroll views (Profile outer scroll + horizontal tab pager + Videos/Reposts grid).
//   • Exact ownership handoff: never lets a stationary ancestor (isTracking only) steal blur from an actively
//     dragging child pager, while still handing off from a synced inner grid to its dragging parent pager.
//   • Geometry caching on CABackdropLayer: bounds/position/transform are only updated on actual frame/axis changes
//     (eliminates per-frame QuartzCore backdrop surface reallocation stutter!).
//   • Axis lock per gesture (eliminates horizontal ↔ vertical squeeze flip shaking during diagonal swipes!).
//   • dt-normalized velocity & exponential decay (rock-steady across 60 / 80 / 120 Hz ProMotion!).
//   • Programmatic teleport rejection (ignores instant tab-switch / contentInset jumps > 160 pt/frame).
//   • Silky opacity ramp + higher sampling resolution (scale 0.75, squeeze 2.5) + masksToBounds -> zero shimmer/bleed.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL gOn = NO;
static void CLDReadBlurSettings(void) { gOn = [CLDSettings.shared boolForKey:@"fun.motionBlur"]; }

static const CGFloat kGain    = 0.30;   // smooth directional smear calibrated at 60 Hz equivalent
static const CGFloat kMost    = 18.0;   // max blur radius in pt (crisp, never muddy)
static const CGFloat kFade60  = 0.74;   // per-1/60s exponential decay factor
static const CGFloat kSqueeze = 2.5;    // anisotropic stretch along motion axis (zero coarse 8-pt shimmer!)
static const CGFloat kJumpCap = 160.0;  // single-frame offset jump above this is a programmatic reset/teleport

// Singleton active blur state: only ONE scroll view blurs at any moment (zero nested CABackdropLayer feedback!).
@interface CLDMotionState : NSObject
@property (nonatomic, weak) UIScrollView *source;
@property (nonatomic, strong) CALayer *veil;       // CABackdropLayer
@property (nonatomic) CGPoint lastOffset;
@property (nonatomic) BOOL hasLast;
@property (nonatomic) CGFloat blur;
@property (nonatomic) CGFloat shownBlur;
@property (nonatomic) BOOL axisLocked;
@property (nonatomic) BOOL vertical;
@property (nonatomic) BOOL lastVertical;
@property (nonatomic) BOOL hasLayout;
@property (nonatomic) CFTimeInterval lastTick;
@property (nonatomic) CFTimeInterval idleSince;
@property (nonatomic) CGRect lastFrame;
@end
@implementation CLDMotionState @end

static CLDMotionState *gActive;
static CADisplayLink *gLink;

static CALayer *CLDCreateBackdropLayer(void) {
    Class B = NSClassFromString(@"CABackdropLayer");
    Class F = NSClassFromString(@"CAFilter");
    SEL make = NSSelectorFromString(@"filterWithType:");
    if (!B || !F || ![F respondsToSelector:make]) return nil;
    CALayer *layer = [B layer];
    @try {
        id blur = ((id (*)(id, SEL, id))objc_msgSend)(F, make, @"gaussianBlur");
        if (!blur) return nil;
        [blur setValue:@"blur" forKey:@"name"];
        [blur setValue:@0 forKey:@"inputRadius"];
        [blur setValue:@YES forKey:@"inputNormalizeEdges"];
        layer.filters = @[blur];
        [layer setValue:@0.75 forKey:@"scale"];
        layer.allowsGroupOpacity = NO;
        layer.masksToBounds = YES;
        layer.opacity = 0;
        layer.hidden = YES;
        layer.name = @"cld.motionVeil";
    } @catch (__unused NSException *e) {
        return nil;
    }
    return layer;
}

static void CLDDropActive(void) {
    if (gActive) {
        [gActive.veil removeFromSuperlayer];
        gActive = nil;
    }
    if (gLink) {
        [gLink invalidate];
        gLink = nil;
    }
}

static BOOL CLDHasScrollAnim(UIScrollView *sv) {
    if (!sv) return NO;
    return [sv.layer animationForKey:@"bounds"] != nil || [sv.layer animationForKey:@"bounds.origin"] != nil;
}

static BOOL CLDScrollMoving(UIScrollView *sv) {
    if (!sv) return NO;
    // Never count isTracking alone: a resting finger or stationary nested ancestor is NOT moving.
    return sv.isDragging || sv.isDecelerating || CLDHasScrollAnim(sv);
}

// If sv is NOT itself dragging, check whether an ancestor UIScrollView IS actively dragging/decelerating
// (e.g., Profile horizontal Reposts <-> Videos pager owns the blur, not the synced inner grid).
// Conversely, if sv IS dragging (e.g. the horizontal pager itself), never let a stationary outer scroll steal it.
static UIScrollView *CLDMovingAncestorScroll(UIScrollView *sv) {
    if (!sv || sv.isDragging) return nil;
    for (UIView *p = sv.superview; p; p = p.superview) {
        if ([p isKindOfClass:UIScrollView.class]) {
            UIScrollView *psv = (UIScrollView *)p;
            if ((psv.isDragging || psv.isDecelerating) && psv.bounds.size.width >= 200 && psv.bounds.size.height >= 200) {
                return psv;
            }
        }
    }
    return nil;
}

static CGPoint CLDCurrentOffset(UIScrollView *sv) {
    // While the finger drags directly, contentOffset is exact (presentationLayer can lag 1 frame and jitter).
    // During CA scroll-bounds glides, presentationLayer tracks the animated frame position.
    if (sv.isDragging) return sv.contentOffset;
    if (CLDHasScrollAnim(sv)) {
        CALayer *p = sv.layer.presentationLayer;
        if (p) return p.bounds.origin;
    }
    return sv.contentOffset;
}

static void CLDPlaceVeil(CLDMotionState *st, UIScrollView *sv, CGFloat r, BOOL vertical) {
    CALayer *veil = st.veil;
    CALayer *host = sv.superview.layer;
    if (!veil || !host) return;
    CGRect f = sv.frame;
    if (f.size.width < 10 || f.size.height < 10) return;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    BOOL hostChanged = (veil.superlayer != host);
    if (hostChanged) {
        [veil removeFromSuperlayer];
        [host insertSublayer:veil above:sv.layer];
        st.hasLayout = NO;
    }
    if (veil.zPosition != sv.layer.zPosition) {
        veil.zPosition = sv.layer.zPosition;
    }
    if (r < 0.15) {
        veil.opacity = 0;
        veil.hidden = YES;
        @try { [veil setValue:@0 forKeyPath:@"filters.blur.inputRadius"]; } @catch (__unused NSException *e) {}
    } else {
        // Only touch bounds/position/transform when geometry or axis actually changed:
        // avoids forcing QuartzCore to reallocate the CABackdropLayer capture buffer every frame!
        if (!st.hasLayout || !CGRectEqualToRect(f, st.lastFrame) || vertical != st.lastVertical) {
            CGFloat bw = vertical ? f.size.width : (f.size.width / kSqueeze);
            CGFloat bh = vertical ? (f.size.height / kSqueeze) : f.size.height;
            veil.transform = CATransform3DIdentity;
            veil.bounds = CGRectMake(0, 0, bw, bh);
            veil.position = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
            veil.transform = vertical ? CATransform3DMakeScale(1, kSqueeze, 1) : CATransform3DMakeScale(kSqueeze, 1, 1);
            st.lastFrame = f;
            st.lastVertical = vertical;
            st.hasLayout = YES;
        }
        @try { [veil setValue:@(r / kSqueeze) forKeyPath:@"filters.blur.inputRadius"]; } @catch (__unused NSException *e) {}
        // Silky opacity ramp-in / ramp-out eliminates abrupt pop and low-radius texel shimmer!
        veil.opacity = (float)MIN(1.0, r / 4.5);
        veil.hidden = NO;
    }
    [CATransaction commit];
}

static BOOL CLDMotionBlurAllowed(void) {
    return gOn && !CLDPerfMode() && !NSProcessInfo.processInfo.lowPowerModeEnabled &&
           !UIAccessibilityIsReduceMotionEnabled() && !UIAccessibilityIsReduceTransparencyEnabled();
}

@interface CLDMotionClock : NSObject
@end
@implementation CLDMotionClock
+ (void)tick:(CADisplayLink *)l {
    CLDMotionState *st = gActive;
    UIScrollView *sv = st.source;
    if (!CLDMotionBlurAllowed() || !st || !sv || !sv.window || !sv.superview || sv.hidden || !CGAffineTransformIsIdentity(sv.transform)) {
        CLDDropActive();
        return;
    }
    // If a parent scroll view (e.g. Profile Reposts <-> Videos pager) is actively moving while sv is not, hand off!
    UIScrollView *parentMover = CLDMovingAncestorScroll(sv);
    if (parentMover && parentMover != sv) {
        st.source = parentMover;
        sv = parentMover;
        st.hasLast = NO;
        st.blur = 0;
        st.shownBlur = 0;
        st.axisLocked = NO;
        st.hasLayout = NO;
        st.lastFrame = CGRectZero;
        CLDPlaceVeil(st, sv, 0, NO);
        return;
    }

    CFTimeInterval now = l.timestamp;
    double dt = st.lastTick > 0 ? (now - st.lastTick) : (1.0 / 60.0);
    if (dt < 1.0 / 160.0) dt = 1.0 / 160.0;
    if (dt > 1.0 / 18.0)  dt = 1.0 / 18.0;
    st.lastTick = now;

    CGPoint o = CLDCurrentOffset(sv);
    if (!st.hasLast) {
        st.lastOffset = o;
        st.hasLast = YES;
        return;
    }

    CGFloat rawDx = fabs(o.x - st.lastOffset.x);
    CGFloat rawDy = fabs(o.y - st.lastOffset.y);
    st.lastOffset = o;

    // Ignore programmatic teleports (tab switches, contentInset corrections, UIPageViewController recentering)
    BOOL teleport = (rawDx > kJumpCap || rawDy > kJumpCap);
    BOOL activeMotion = CLDScrollMoving(sv) && !teleport;

    // Normalize delta to 60 Hz equivalent so 60 / 80 / 120 Hz ProMotion never pulses!
    CGFloat norm = (CGFloat)((1.0 / 60.0) / dt);
    CGFloat dx = activeMotion ? rawDx * norm : 0;
    CGFloat dy = activeMotion ? rawDy * norm : 0;

    // Lock blur axis for the duration of the gesture so diagonal thumb wobble NEVER flips horizontal <-> vertical!
    if (!st.axisLocked && (dx > 1.5 || dy > 1.5)) {
        BOOL canX = sv.contentSize.width > sv.bounds.size.width + 2 || sv.pagingEnabled;
        BOOL canY = sv.contentSize.height > sv.bounds.size.height + 2;
        if (canX && !canY)      st.vertical = NO;
        else if (canY && !canX) st.vertical = YES;
        else                    st.vertical = (dy >= dx);
        st.axisLocked = YES;
    }

    CGFloat axisSpeed = st.axisLocked ? (st.vertical ? dy : dx) : MAX(dx, dy);
    CGFloat target = MIN(kMost, axisSpeed * kGain);
    if (axisSpeed < 1.2) target = 0; // deadzone ignores 1-px touch jitter

    // Smooth low-pass attack + frame-rate-independent exponential release
    CGFloat decay = (CGFloat)pow(kFade60, dt * 60.0);
    if (target > st.blur) {
        st.blur = st.blur * 0.45 + target * 0.55;
    } else {
        st.blur *= decay;
    }
    if (st.blur < 0.25) {
        st.blur = 0;
        st.axisLocked = NO;
    }

    BOOL frameMoved = st.hasLayout && !CGRectEqualToRect(sv.frame, st.lastFrame);
    if (fabs(st.blur - st.shownBlur) >= 0.15 || frameMoved || (st.blur == 0 && st.shownBlur > 0)) {
        st.shownBlur = st.blur;
        CLDPlaceVeil(st, sv, st.blur, st.vertical);
    }

    if (st.blur > 0 || activeMotion) {
        st.idleSince = 0;
    } else if (!st.idleSince) {
        st.idleSince = now;
    } else if (now - st.idleSince > 0.35) {
        CLDDropActive();
    }
}
@end

static void CLDStartClock(void) {
    if (gLink) return;
    gLink = [CADisplayLink displayLinkWithTarget:CLDMotionClock.class selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) gLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    [gLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// Eligible full-area scroll views (feed, comments, profile pager/grids, inbox, search).
static const void *kPlaceKey = &kPlaceKey;
static BOOL CLDBlurPlace(UIScrollView *sv) {
    NSNumber *known = objc_getAssociatedObject(sv, kPlaceKey);
    if (known.doubleValue == 1) return YES;
    if (known && CACurrentMediaTime() - known.doubleValue < 0.3 && known.doubleValue > 1) return NO;
    BOOL ok = NO;
    NSString *n = NSStringFromClass(sv.class);
    if ([n containsString:@"FeedTableView"] || [n isEqualToString:@"TTKStory2FeedCollectionView"]) ok = YES;
    id dl = [sv respondsToSelector:@selector(delegate)] ? sv.delegate : nil;
    if (!ok && dl && [NSStringFromClass([dl class]) containsString:@"Comment"]) ok = YES;
    if (!ok && sv.window && ![sv isKindOfClass:UITextView.class]) {
        CGFloat H = sv.window.bounds.size.height, W = sv.window.bounds.size.width;
        BOOL scrollsY = sv.contentSize.height > sv.bounds.size.height * 1.15;
        BOOL scrollsX = sv.contentSize.width > sv.bounds.size.width * 1.15;
        if ((scrollsY || scrollsX || sv.pagingEnabled) && sv.bounds.size.height >= H * 0.3 && sv.bounds.size.width >= W * 0.6) ok = YES;
    }
    if (sv.window) objc_setAssociatedObject(sv, kPlaceKey, ok ? @1 : @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return ok;
}

static void CLDBlurNoteOffset(UIScrollView *sv) {
    if (!CLDMotionBlurAllowed()) return;
    if (!CLDScrollMoving(sv)) return; // ignore programmatic resets when user isn't scrolling!
    if (sv.bounds.size.width < 200 || sv.bounds.size.height < 200 || !sv.window || !sv.superview) return;
    if (!CGAffineTransformIsIdentity(sv.transform)) return;
    if ([sv isKindOfClass:UITextView.class]) return;
    for (UIView *v = sv; v; v = v.superview) if ([NSStringFromClass(v.class) hasPrefix:@"CLD"]) return;

    // Prefer an actively moving parent pager (e.g. Reposts <-> Videos swipe) over its synced child grid!
    UIScrollView *parentMover = CLDMovingAncestorScroll(sv);
    if (parentMover) sv = parentMover;
    if (!CLDBlurPlace(sv)) return;

    if (gActive && gActive.source == sv) {
        CLDStartClock();
        return;
    }
    // If another scroll view is already actively moving with visible blur, only switch when sv is actively being dragged.
    if (gActive && gActive.source && gActive.blur > 1.0 && !sv.isDragging) return;

    CALayer *veil = gActive ? gActive.veil : CLDCreateBackdropLayer();
    if (!veil) return;
    if (!gActive) gActive = [CLDMotionState new];
    gActive.veil = veil;
    gActive.source = sv;
    gActive.lastOffset = CLDCurrentOffset(sv);
    gActive.hasLast = YES;
    gActive.blur = 0;
    gActive.shownBlur = 0;
    gActive.axisLocked = NO;
    gActive.hasLayout = NO;
    gActive.lastTick = 0;
    gActive.idleSince = 0;
    gActive.lastFrame = CGRectZero;
    CLDPlaceVeil(gActive, sv, 0, NO);
    static int logged;
    if (logged++ < 3) CLDLog(@"motion blur: watching %@", NSStringFromClass(sv.class));
    CLDStartClock();
}

%hook UIScrollView
- (void)setContentOffset:(CGPoint)offset {
    %orig;
    if (!gOn) return;
    @try { CLDBlurNoteOffset((UIScrollView *)self); } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    CLDReadBlurSettings();
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        CLDReadBlurSettings();
        if (!gOn) CLDDropActive();
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        CLDDropActive();
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        CLDDropActive();
    }];
    %init;
}
