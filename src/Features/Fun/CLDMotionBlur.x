// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Моушен блюр» (fun.motionBlur). 2.1.22 (owner: «откати моушен блюр до версии 2.1.18»): this is the 2.1.18 file again.
// 2.1.17 (owner: «моушен блюр полностью переделай и возьми с the reference»): rebuilt on the reference's
// mechanism. Whatever scrolls is blurred along the way it moves, as much as it moves: the feed going to the next video
// is smeared up and down, a row sideways. Each frame a list says how far it moved since the last one; that distance is
// the blur, in its own direction — up at once with the speed, down softly as it stops (×0.72 a frame, gone under 0.6 pt).
// the reference's numbers: blur = distance per frame × (0.15 + 0.45 × strength), strength 50 % → ×0.375, at most 28 pt.
//
// How it is drawn here: a live blur of what lies under it (CABackdropLayer, the render server's own, a playing video
// included) laid right over the list — the list's content blurs, what TikTok draws over the list stays sharp. A
// Gaussian blur is round; to make it run along the motion the blur layer is squeezed along that axis four times and
// stretched back, so the same blur reaches four times as far along the motion as across it.
// Nothing exists while nothing scrolls; the display link runs only while a blur is up. Off in Low Power Mode.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL gOn = NO;
static void CLDReadBlurSettings(void) { gOn = [CLDSettings.shared boolForKey:@"fun.motionBlur"]; }

static const CGFloat kGain = 0.15 + 0.45 * 0.5;   // the reference: 0.15 + 0.45 × strength, at its default strength
static const CGFloat kMost = 28;                  // pt
static const CGFloat kFade = 0.72;                // a frame, once the motion stops growing it
static const CGFloat kSqueeze = 4;                // how much longer the blur is along the motion than across it

// The blur over one list: a backdrop layer with a Gaussian filter, squeezed along the motion.
@interface CLDMotionVeil : UIView
@property (nonatomic, weak) UIScrollView *source;
@property (nonatomic) CGPoint last;
@property (nonatomic) BOOL known;
@property (nonatomic) CGFloat blurX, blurY, shown;
@property (nonatomic) BOOL vertical;
@property (nonatomic) CFTimeInterval idleSince;
@end
@implementation CLDMotionVeil
+ (Class)layerClass {
    Class c = NSClassFromString(@"CABackdropLayer");
    return c ?: CALayer.class;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        Class F = NSClassFromString(@"CAFilter");
        SEL make = NSSelectorFromString(@"filterWithType:");
        if (F && [F respondsToSelector:make]) {
            @try {
                id blur = ((id (*)(id, SEL, id))objc_msgSend)(F, make, @"gaussianBlur");
                [blur setValue:@"blur" forKey:@"name"];
                [blur setValue:@0 forKey:@"inputRadius"];
                [blur setValue:@YES forKey:@"inputNormalizeEdges"];
                if (blur) self.layer.filters = @[blur];
                [self.layer setValue:@0.5 forKey:@"scale"];   // half resolution: a moving blur needs no more
            } @catch (__unused NSException *e) {}
        }
    }
    return self;
}
- (BOOL)live { return [self.layer isKindOfClass:NSClassFromString(@"CABackdropLayer")] && self.layer.filters.count; }
// Over the list's frame, squeezed along the motion (see above), the blur radius in the squeezed space.
- (void)placeOver:(UIScrollView *)sv radius:(CGFloat)r vertical:(BOOL)vertical {
    CGRect f = sv.frame;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.transform = CGAffineTransformIdentity;
    self.bounds = CGRectMake(0, 0, vertical ? f.size.width : f.size.width / kSqueeze, vertical ? f.size.height / kSqueeze : f.size.height);
    self.center = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
    self.transform = vertical ? CGAffineTransformMakeScale(1, kSqueeze) : CGAffineTransformMakeScale(kSqueeze, 1);
    @try { [self.layer setValue:@(r / kSqueeze) forKeyPath:@"filters.blur.inputRadius"]; } @catch (__unused NSException *e) {}
    self.hidden = r < 0.6;
    [CATransaction commit];
}
@end

static NSHashTable<CLDMotionVeil *> *gVeils;
static CADisplayLink *gLink;
static const void *kVeilKey = &kVeilKey;

static void CLDDropVeil(CLDMotionVeil *v) {
    UIScrollView *sv = v.source;
    if (sv) objc_setAssociatedObject(sv, kVeilKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [v removeFromSuperview];
    [gVeils removeObject:v];
}

// Where the list is on screen now (an animated glide has it only in the presentation).
static CGPoint CLDShownOffset(UIScrollView *sv) {
    CALayer *p = sv.layer.presentationLayer;
    return p ? p.bounds.origin : sv.contentOffset;
}

@interface CLDMotionClock : NSObject
@end
@implementation CLDMotionClock
+ (void)tick:(CADisplayLink *)l {
    CFTimeInterval now = CACurrentMediaTime();
    for (CLDMotionVeil *v in gVeils.allObjects) {
        UIScrollView *sv = v.source;
        if (!gOn || !sv || !sv.window || !sv.superview || sv.hidden || NSProcessInfo.processInfo.lowPowerModeEnabled) { CLDDropVeil(v); continue; }
        CGPoint o = CLDShownOffset(sv);
        if (!v.known) { v.last = o; v.known = YES; continue; }
        CGFloat dx = fabs(o.x - v.last.x), dy = fabs(o.y - v.last.y);
        v.last = o;
        // up at once with the speed, down softly as it stops
        v.blurX = MAX(MIN(kMost, dx * kGain), v.blurX * kFade);
        v.blurY = MAX(MIN(kMost, dy * kGain), v.blurY * kFade);
        if (v.blurX < 0.6) v.blurX = 0;
        if (v.blurY < 0.6) v.blurY = 0;
        BOOL vertical = v.blurY >= v.blurX;
        CGFloat r = MAX(v.blurX, v.blurY);
        if (v.superview != sv.superview) [sv.superview insertSubview:v aboveSubview:sv];
        if (fabs(r - v.shown) >= 0.3 || vertical != v.vertical || !CGPointEqualToPoint(v.center, CGPointMake(CGRectGetMidX(sv.frame), CGRectGetMidY(sv.frame)))) {
            v.shown = r;
            v.vertical = vertical;
            [v placeOver:sv radius:r vertical:vertical];
        }
        if (r > 0) v.idleSince = 0;
        else if (!v.idleSince) v.idleSince = now;
        else if (now - v.idleSince > 0.4) CLDDropVeil(v);   // still for a while: gone until it moves again
    }
    if (!gVeils.count) { [l invalidate]; gLink = nil; }
}
@end

static void CLDStartClock(void) {
    if (gLink) return;
    gLink = [CADisplayLink displayLinkWithTarget:CLDMotionClock.class selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) gLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    [gLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// Which lists blur: the feeds, comments, and any big list or page that really scrolls (profiles, grids, inbox, search).
static const void *kPlaceKey = &kPlaceKey;
static BOOL CLDBlurPlace(UIScrollView *sv) {
    NSNumber *known = objc_getAssociatedObject(sv, kPlaceKey);
    if (known.doubleValue == 1) return YES;
    if (known && CACurrentMediaTime() - known.doubleValue < 1.0 && known.doubleValue > 1) return NO;
    BOOL ok = NO;
    NSString *n = NSStringFromClass(sv.class);
    if ([n containsString:@"FeedTableView"] || [n isEqualToString:@"TTKStory2FeedCollectionView"]) ok = YES;
    id dl = [sv respondsToSelector:@selector(delegate)] ? sv.delegate : nil;
    if (!ok && dl && [NSStringFromClass([dl class]) containsString:@"Comment"]) ok = YES;
    if (!ok && sv.window && ![sv isKindOfClass:UITextView.class]) {
        CGFloat H = sv.window.bounds.size.height, W = sv.window.bounds.size.width;
        BOOL scrollsY = sv.contentSize.height > sv.bounds.size.height * 1.2;
        BOOL scrollsX = sv.contentSize.width > sv.bounds.size.width * 1.2;
        if ((scrollsY || scrollsX || sv.pagingEnabled) && sv.bounds.size.height >= H * 0.3 && sv.bounds.size.width >= W * 0.6) ok = YES;
    }
    if (sv.window) objc_setAssociatedObject(sv, kPlaceKey, ok ? @1 : @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return ok;
}

static void CLDBlurNoteOffset(UIScrollView *sv) {
    if (objc_getAssociatedObject(sv, kVeilKey)) return;   // already watched: the clock reads it every frame
    if (sv.bounds.size.width < 200 || sv.bounds.size.height < 200 || !sv.window || !sv.superview) return;
    if ([sv isKindOfClass:UITextView.class] || NSProcessInfo.processInfo.lowPowerModeEnabled) return;
    for (UIView *v = sv; v; v = v.superview) if ([NSStringFromClass(v.class) hasPrefix:@"CLD"]) return;
    if (!CLDBlurPlace(sv)) return;
    CLDMotionVeil *veil = [[CLDMotionVeil alloc] initWithFrame:sv.frame];
    if (![veil live]) return;
    veil.source = sv;
    veil.hidden = YES;
    [sv.superview insertSubview:veil aboveSubview:sv];
    objc_setAssociatedObject(sv, kVeilKey, veil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!gVeils) gVeils = [NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory];
    [gVeils addObject:veil];
    static int logged;
    if (logged++ < 3) CLDLog(@"motion blur: over %@", NSStringFromClass(sv.class));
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
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    CLDReadBlurSettings();
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        CLDReadBlurSettings();
        if (!gOn) for (CLDMotionVeil *v in gVeils.allObjects) CLDDropVeil(v);
    }];
}
