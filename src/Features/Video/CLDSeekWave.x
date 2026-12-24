// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Video seek bar as the download HUD's wave: AWEFeedPlayerBottomProgressBar (feed + video
// detail, a slider) keeps its touch handling; its track views and TikTok's own thumb are hidden,
// and a wave in the accent colour is drawn up to the played fraction, a thin flat line after it,
// with our own thin vertical bar at the playhead (owner, photo 1). The bar is part of the wave
// view, so it shows whenever the seek bar does — TikTok's thumb only appeared while scrubbing.
// The wave moves by a repeating layer animation (no per-frame redraw: the feed keeps up to
// four of these bars alive). On while the accent tint is on (feature.accentTint).
#import "CLDRate.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"

static const void *kSeekWaveKey = &kSeekWaveKey;
static const CGFloat kLambda = 34;   // wave length, pt (stretched, photo 1)

@interface CLDSeekWaveView : UIView
@property (nonatomic) double fraction;
@property (nonatomic) CFTimeInterval valueAt;   // 2.1.1: when its slider last got a value from the player
@property (nonatomic) BOOL ghosted;             // hidden as a stale copy over a live bar
- (void)cldRefreshWave;
- (void)place;
@end

extern NSArray<NSArray *> *CLDSponsorCurrentBlocks(double *outDuration);
static __weak CLDSeekWaveView *gLiveWave;

@implementation CLDSeekWaveView {
    CAShapeLayer *_rest, *_wave;
    CALayer *_clip, *_restClip, *_knob, *_sponsorMarks;
    CGSize _builtFor;
    CFTimeInterval _lastAt;   // when the fraction last moved
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        _rest = [CAShapeLayer layer];
        _clip = [CALayer layer];
        _clip.masksToBounds = YES;
        _restClip = [CALayer layer];
        _restClip.masksToBounds = YES;
        _wave = [CAShapeLayer layer];
        for (CAShapeLayer *l in @[_rest, _wave]) { l.fillColor = UIColor.clearColor.CGColor; l.lineCap = kCALineCapRound; }
        _sponsorMarks = [CALayer layer];
        _knob = [CALayer layer];
        _knob.cornerCurve = kCACornerCurveContinuous;
        [_restClip addSublayer:_rest];
        [self.layer addSublayer:_restClip];
        [self.layer addSublayer:_clip];
        [_clip addSublayer:_wave];
        [self.layer addSublayer:_sponsorMarks];
        [self.layer addSublayer:_knob];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(cldRefreshWave) name:CLDSettingsDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(cldRefreshWave) name:@"CLDAdaptiveDidChangeNotification" object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(cldUpdateSponsorMarks) name:@"CLDSponsorBlocksDidUpdateNotification" object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(cldSyncFlowAnimation) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(cldSyncFlowAnimation) name:UIApplicationWillEnterForegroundNotification object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self cldSyncFlowAnimation];
}
- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    [self cldSyncFlowAnimation];
}
- (void)setGhosted:(BOOL)ghosted {
    _ghosted = ghosted;
    [self cldSyncFlowAnimation];
}
- (void)cldSyncFlowAnimation {
    CLDSettings *st = CLDSettings.shared;
    NSInteger style = [st integerForKey:@"seekWave.style"];
    NSInteger spdIdx = [st objectForKey:@"seekWave.speed"] ? [st integerForKey:@"seekWave.speed"] : 2;
    BOOL bg = (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground);
    BOOL wantFlow = (spdIdx != 0 && style != 3 && !bg && self.window != nil && !self.hidden && !_ghosted && self.bounds.size.width >= 4 && !UIAccessibilityIsReduceMotionEnabled());
    if (!wantFlow) {
        [_wave removeAnimationForKey:@"cld.flow"];
        return;
    }
    if ([_wave animationForKey:@"cld.flow"]) return;
    CFTimeInterval dur = spdIdx == 1 ? 3.0 : spdIdx == 3 ? 0.85 : 1.7;
    CABasicAnimation *flow = [CABasicAnimation animationWithKeyPath:@"position.x"];
    flow.fromValue = @(_wave.position.x);
    flow.toValue = @(_wave.position.x - kLambda);
    flow.duration = dur;
    flow.repeatCount = HUGE_VALF;
    flow.removedOnCompletion = NO;
    CLDCapRate(flow, 60);
    [_wave addAnimation:flow forKey:@"cld.flow"];
}
- (void)cldUpdateSponsorMarks {
    CGSize s = self.bounds.size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _sponsorMarks.frame = self.bounds;
    for (CALayer *sub in [_sponsorMarks.sublayers copy]) [sub removeFromSuperlayer];
    // Only draw SponsorBlock segments on the actively playing visible seek bar (never on preloaded neighbor cells!).
    BOOL isLiveBar = (self.window != nil && !self.ghosted && !self.hidden && self.alpha > 0.05 && (!gLiveWave || self == gLiveWave));
    if (isLiveBar) {
        CGRect onWin = [self convertRect:self.bounds toView:self.window];
        isLiveBar = CGRectIntersectsRect(self.window.bounds, onWin);
    }
    double dur = 0;
    NSArray<NSArray *> *blocks = isLiveBar ? CLDSponsorCurrentBlocks(&dur) : nil;
    if (blocks.count && dur > 0 && s.width > 10 && ![self.superview isKindOfClass:NSClassFromString(@"CLDSeekWavePreviewHost")]) {
        CGFloat h = 4.0, y = (s.height - h) / 2.0;
        for (NSArray *b in blocks) {
            double st = MAX(0, MIN(dur, [b[0] doubleValue]));
            double en = MAX(st, MIN(dur, [b[1] doubleValue]));
            CGFloat x1 = (CGFloat)(st / dur) * s.width;
            CGFloat x2 = (CGFloat)(en / dur) * s.width;
            CGFloat w = MAX(5.0, x2 - x1);
            CALayer *seg = [CALayer layer];
            seg.frame = CGRectMake(x1, y, MIN(w, s.width - x1), h);
            seg.cornerRadius = h / 2.0;
            NSString *cat = b.count > 2 ? b[2] : @"generic";
            // Official YouTube SponsorBlock color palette:
            UIColor *mc = [UIColor colorWithRed:0.00 green:0.83 blue:0.00 alpha:0.95];                                          // #00d400 sponsor green
            if ([cat isEqualToString:@"outro"] || [cat isEqualToString:@"selfpromo"])
                mc = [UIColor colorWithRed:1.00 green:0.94 blue:0.00 alpha:0.95];                                              // #fff000 self-promo/TG yellow
            else if ([cat isEqualToString:@"vpn"] || [cat isEqualToString:@"natriavpn"])
                mc = [UIColor colorWithRed:0.00 green:0.90 blue:1.00 alpha:0.95];                                              // #00e5ff VPN cyan
            else if ([cat isEqualToString:@"cases"] || [cat isEqualToString:@"betting"])
                mc = [UIColor colorWithRed:1.00 green:0.48 blue:0.00 alpha:0.95];                                              // #ff7a00 gaming/betting orange
            seg.backgroundColor = mc.CGColor;
            [_sponsorMarks addSublayer:seg];
        }
    }
    [CATransaction commit];
}
- (void)cldRefreshWave {
    _builtFor = CGSizeZero;
    [self rebuild];
    [self cldUpdateSponsorMarks];
}

static UIColor *CLDSeekWaveColor(void) {
    id hexStr = [CLDSettings.shared objectForKey:@"seekWave.color"];
    if ([hexStr isKindOfClass:NSString.class] && [(NSString *)hexStr length] >= 6) {
        unsigned hex = 0;
        NSString *clean = [(NSString *)hexStr stringByReplacingOccurrencesOfString:@"#" withString:@""];
        if ([[NSScanner scannerWithString:clean] scanHexInt:&hex]) {
            return [CLDTheme colorFromHex:hex];
        }
    }
    return CLDTheme.shared.accentBright;
}

- (void)rebuild {
    CGSize s = self.bounds.size;
    if (s.width < 4 || CGSizeEqualToSize(s, _builtFor)) return;
    _builtFor = s;
    CLDSettings *st = CLDSettings.shared;
    NSInteger style = [st integerForKey:@"seekWave.style"];   // 0 wave, 1 zigzag, 2 dashed, 3 straight
    NSInteger ampIdx = [st objectForKey:@"seekWave.amp"] ? [st integerForKey:@"seekWave.amp"] : 1;
    NSInteger thkIdx = [st objectForKey:@"seekWave.thick"] ? [st integerForKey:@"seekWave.thick"] : 1;
    NSInteger knobIdx = [st integerForKey:@"seekWave.knob"];  // 0 bar, 1 dot, 2 hidden

    UIColor *c = CLDSeekWaveColor();
    CGFloat mid = s.height / 2.0;
    CGFloat line = thkIdx == 0 ? 2.5 : thkIdx == 2 ? 5.5 : MAX(3, MIN(4.5, s.height / 2.5));
    CGFloat baseA = MAX(1.2, mid - line / 2.0 - 0.5);
    CGFloat ampMul = ampIdx == 0 ? 0.55 : ampIdx == 2 ? 1.45 : 1.0;
    CGFloat A = MAX(1.0, MIN(mid - 0.5, baseA * ampMul));

    _wave.strokeColor = c.CGColor;
    _wave.lineWidth = line;
    _wave.lineDashPattern = (style == 2) ? @[@(MAX(6, line * 2.2)), @(MAX(5, line * 1.8))] : nil;
    _rest.strokeColor = [c colorWithAlphaComponent:0.3].CGColor;
    _rest.lineWidth = MAX(1.8, line - 1.2);

    UIBezierPath *p = [UIBezierPath bezierPath];
    if (style == 3 || style == 2) {
        [p moveToPoint:CGPointMake(0, mid)];
        [p addLineToPoint:CGPointMake(s.width + kLambda, mid)];
    } else if (style == 1) {
        // Zigzag triangle wave
        [p moveToPoint:CGPointMake(0, mid)];
        CGFloat q = kLambda / 4.0;
        for (CGFloat x = q; x <= s.width + kLambda + q; x += q) {
            NSInteger step = (NSInteger)llround(x / q) % 4;
            CGFloat y = (step == 1) ? mid - A : (step == 3) ? mid + A : mid;
            [p addLineToPoint:CGPointMake(x, y)];
        }
    } else {
        // Classic smooth sine wave
        [p moveToPoint:CGPointMake(0, mid)];
        for (CGFloat x = 0; x <= s.width + kLambda; x += 1) [p addLineToPoint:CGPointMake(x, mid + A * sin(x / kLambda * 2 * M_PI))];
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _wave.frame = CGRectMake(0, 0, s.width + kLambda, s.height);
    _wave.path = p.CGPath;
    [_wave removeAnimationForKey:@"cld.flow"];
    UIBezierPath *r = [UIBezierPath bezierPath];
    [r moveToPoint:CGPointMake(0, mid)];
    [r addLineToPoint:CGPointMake(s.width, mid)];
    _rest.frame = CGRectMake(0, 0, s.width, s.height);
    _rest.path = r.CGPath;

    BOOL nyFX = CLDNewYearEnabled() && CLDNewYearFXEnabled();
    _knob.hidden = (knobIdx == 2);
    // Avoid dynamic shadowOpacity on the 400+ vertex animating CAShapeLayer (forces 60fps offscreen blur);
    // keep the festive glow on the lightweight star knob instead.
    _wave.shadowOpacity = 0;
    if (nyFX) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        UIColor *gold = [CLDTheme colorFromHex:pal.accent];
        _knob.backgroundColor = UIColor.clearColor.CGColor;
        _knob.contents = (__bridge id)CLDNewYearStarImage(16, gold).CGImage;
        _knob.contentsScale = UIScreen.mainScreen.scale;
        _knob.bounds = CGRectMake(0, 0, 15, 15);
        _knob.cornerRadius = 0;
        _knob.shadowColor = gold.CGColor;
        _knob.shadowOpacity = 0.9;
        _knob.shadowRadius = 4.0;
        _knob.shadowOffset = CGSizeZero;
        _knob.shadowPath = [UIBezierPath bezierPathWithOvalInRect:_knob.bounds].CGPath;
    } else {
        _knob.contents = nil;
        _knob.shadowOpacity = 0;
        _knob.shadowPath = nil;
        _knob.backgroundColor = c.CGColor;
        if (knobIdx == 1) {
            CGFloat d = MAX(9, line + 5);
            _knob.bounds = CGRectMake(0, 0, d, d);
            _knob.cornerRadius = d / 2.0;
        } else {
            _knob.bounds = CGRectMake(0, 0, 3, MAX(14, s.height + 4));
            _knob.cornerRadius = 1.5;
        }
    }
    [CATransaction commit];
    [self cldSyncFlowAnimation];
    [self placeOver:0];
}

// The played part (the wave), the rest (a flat line from 4 pt past it) and the playhead bar
// move together. `over` > 0 slides them there linearly in that time: the player reports
// progress a few times a second, and jumping to each report read as the wave jerking (0.19).
- (void)placeOver:(CFTimeInterval)over {
    CGSize s = self.bounds.size;
    CGFloat end = MAX(0, MIN(1, _fraction)) * s.width, from = MIN(s.width, end + 4);
    [CATransaction begin];
    if (over > 0) {
        [CATransaction setAnimationDuration:over];
        [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear]];
    } else {
        [CATransaction setDisableActions:YES];
    }
    _clip.frame = CGRectMake(0, 0, end, s.height);
    _restClip.frame = CGRectMake(from, 0, s.width - from, s.height);
    _rest.frame = CGRectMake(-from, 0, s.width, s.height);
    _knob.position = CGPointMake(MIN(s.width - 1.5, MAX(1.5, end)), s.height / 2.0);
    [CATransaction commit];
}

- (void)place { [self placeOver:0]; }

- (void)setFraction:(double)f {
    if (fabs(f - _fraction) < 0.0005) return;
    double was = _fraction;
    _fraction = f;
    CFTimeInterval now = CACurrentMediaTime(), dt = now - _lastAt;
    _lastAt = now;
    // Playing forward: glide over the time since the last report (long videos report seldom —
    // up to 2 s apart). A backwards move, a big seek or a new video: jump.
    BOOL glide = f > was && f - was < 0.25 && dt > 0.02 && dt < 2.0;
    [self placeOver:glide ? dt : 0];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize was = _builtFor;
    [self rebuild];
    if (!CGSizeEqualToSize(was, _builtFor)) {
        [self place];
        [self cldUpdateSponsorMarks];
    }
}
@end

@interface CLDSeekWavePreviewHost : UIView
@end
@implementation CLDSeekWavePreviewHost {
    CLDSeekWaveView *_wave;
    UILabel *_t1, *_t2;
    UIView *_bg;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        _bg = [UIView new];
        _bg.layer.cornerRadius = 16;
        _bg.layer.cornerCurve = kCACornerCurveContinuous;
        _bg.layer.borderWidth = 1.0;
        [self addSubview:_bg];

        _t1 = [UILabel new];
        _t1.text = @"0:42";
        _t1.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
        [_bg addSubview:_t1];

        _t2 = [UILabel new];
        _t2.text = @"1:05";
        _t2.textAlignment = NSTextAlignmentRight;
        _t2.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
        [_bg addSubview:_t2];

        _wave = [[CLDSeekWaveView alloc] initWithFrame:CGRectZero];
        _wave.fraction = 0.65;
        [_bg addSubview:_wave];

        [self applyStyle];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applyStyle) name:CLDSettingsDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applyStyle) name:@"CLDAdaptiveDidChangeNotification" object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)applyStyle {
    CLDTheme *t = CLDTheme.shared;
    _bg.backgroundColor = [t.bg colorWithAlphaComponent:0.92];
    _bg.layer.borderColor = [t.accentBright colorWithAlphaComponent:0.28].CGColor;
    _t1.textColor = t.textMuted;
    _t2.textColor = t.textMuted;
    [_wave cldRefreshWave];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _bg.frame = CGRectInset(b, 4, 4);
    CGFloat W = _bg.bounds.size.width, H = _bg.bounds.size.height;
    _t1.frame = CGRectMake(14, 10, 60, 14);
    _t2.frame = CGRectMake(W - 74, 10, 60, 14);
    _wave.frame = CGRectMake(14, H - 30, W - 28, 18);
    [_wave place];
}
@end

UIView *CLDSeekWavePreviewView(void) {
    return [[CLDSeekWavePreviewHost alloc] initWithFrame:CGRectMake(0, 0, 300, 74)];
}

// 0.84 (owner: «добавь возможность вырубить кастомную полоску перемотки»): its own switch.
static BOOL CLDSeekWaveOn(void) { return [CLDSettings.shared boolForKey:@"feature.seekWave"]; }

static double CLDFractionOf(UISlider *s) {
    float span = s.maximumValue - s.minimumValue;
    return span > 0 ? (s.value - s.minimumValue) / span : 0;
}

// Everything the slider draws itself (tracks and TikTok's thumb): touches still go to the slider.
// 2.1.37 (owner: «иногда странная синяя полоска появляется поверх волны для перемотки»): on iOS 26+ the slider's own
// fill is not always inside a «VisualElement» view any more, and it showed through (in the accent's blue). Everything the
// slider has besides the wave is hidden, and its track colours are clear.
static const void *kSeekWaveKey2 = &kSeekWaveKey2;
static void CLDHideTracks(UIView *bar, BOOL hide) {
    __unsafe_unretained UIView *wave = objc_getAssociatedObject(bar, kSeekWaveKey2);   // compared, never messaged
    for (UIView *v in bar.subviews) {
        if (v == wave) continue;
        if ([NSStringFromClass(v.class) containsString:@"VisualElement"]) for (UIView *t in v.subviews) t.alpha = hide ? 0 : 1;
        else v.alpha = hide ? 0 : 1;
    }
    if (![bar isKindOfClass:UISlider.class]) return;
    UISlider *s = (UISlider *)bar;
    static const void *kTrackColorsKey = &kTrackColorsKey;   // TikTok's own track colours, back when the wave goes
    if (hide) {
        if (!objc_getAssociatedObject(s, kTrackColorsKey))
            objc_setAssociatedObject(s, kTrackColorsKey, @[s.minimumTrackTintColor ?: (id)NSNull.null, s.maximumTrackTintColor ?: (id)NSNull.null], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![s.minimumTrackTintColor isEqual:UIColor.clearColor]) s.minimumTrackTintColor = UIColor.clearColor;
        if (![s.maximumTrackTintColor isEqual:UIColor.clearColor]) s.maximumTrackTintColor = UIColor.clearColor;
    } else {
        NSArray *was = objc_getAssociatedObject(s, kTrackColorsKey);
        if (was.count == 2) {
            s.minimumTrackTintColor = was[0] == NSNull.null ? nil : was[0];
            s.maximumTrackTintColor = was[1] == NSNull.null ? nil : was[1];
            objc_setAssociatedObject(s, kTrackColorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

// A transparent thumb: TikTok's round knob never shows, even for the moment of a scrub when
// the slider rebuilds its thumb view (owner 0.48: «на секунду появляется старый кружок»).
static UIImage *CLDClearThumb(void) {
    static UIImage *img;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(1, 1)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {}];
    });
    return img;
}
static __thread BOOL gSettingThumb = NO;
static NSHashTable<UISlider *> *gWaveBars;
static const void *kOrigThumbsKey = &kOrigThumbsKey;

static void CLDSeekWaveUpdate(UISlider *bar) {
    CLDSeekWaveView *w = objc_getAssociatedObject(bar, kSeekWaveKey);
    if (!CLDSeekWaveOn()) {
        if (w) {
            [w removeFromSuperview];
            objc_setAssociatedObject(bar, kSeekWaveKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(bar, kSeekWaveKey2, nil, OBJC_ASSOCIATION_ASSIGN);
            CLDHideTracks(bar, NO);
            NSDictionary *origThumbs = objc_getAssociatedObject(bar, kOrigThumbsKey);
            if (origThumbs) {
                gSettingThumb = YES;
                for (NSNumber *st in origThumbs) {
                    id img = origThumbs[st];
                    [bar setThumbImage:[img isKindOfClass:UIImage.class] ? img : nil forState:st.unsignedIntegerValue];
                }
                gSettingThumb = NO;
                objc_setAssociatedObject(bar, kOrigThumbsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        return;
    }
    if (!w) {
        w = [CLDSeekWaveView new];
        w.valueAt = CACurrentMediaTime();
        objc_setAssociatedObject(bar, kSeekWaveKey, w, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gWaveBars) gWaveBars = [NSHashTable weakObjectsHashTable];
        [gWaveBars addObject:bar];
    }
    if (w.superview != bar) [bar insertSubview:w atIndex:0];
    objc_setAssociatedObject(bar, kSeekWaveKey2, w, OBJC_ASSOCIATION_ASSIGN);
    // Taller than the 2 pt bar so the wave has room; centred on it.
    CGRect b = bar.bounds;
    CGFloat h = MAX(13, b.size.height + 9);
    w.frame = CGRectMake(0, (b.size.height - h) / 2.0, b.size.width, h);
    w.fraction = CLDFractionOf(bar);
    CLDHideTracks(bar, YES);
    if ([bar thumbImageForState:UIControlStateNormal] != CLDClearThumb()) {
        if (!objc_getAssociatedObject(bar, kOrigThumbsKey)) {
            NSMutableDictionary *orig = [NSMutableDictionary dictionary];
            for (NSNumber *st in @[@(UIControlStateNormal), @(UIControlStateHighlighted), @(UIControlStateSelected)]) {
                UIImage *img = [bar thumbImageForState:st.unsignedIntegerValue];
                orig[st] = img ?: NSNull.null;
            }
            objc_setAssociatedObject(bar, kOrigThumbsKey, orig, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        gSettingThumb = YES;
        for (NSNumber *st in @[@(UIControlStateNormal), @(UIControlStateHighlighted), @(UIControlStateSelected)])
            [bar setThumbImage:CLDClearThumb() forState:st.unsignedIntegerValue];
        gSettingThumb = NO;
    }
}

// 2.1.1 (owner: «полоска перемотки иногда двоится: фантомная неподвижная полоска, не исчезает до перезапуска»):
// TikTok sometimes leaves a retired progress bar in the cell and lays a new one over the same place — the old
// one keeps OUR wave (TikTok only hides its own drawing), frozen. A wave whose slider has had no value for 1.5 s
// while another bar over the same spot is being fed by the player is such a leftover: it fades out (and comes
// back on its own if the player ever feeds its slider again).
static void CLDGhostStale(UISlider *live, CLDSeekWaveView *lw) {
    static CFTimeInterval lastScan;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - lastScan < 0.5 || !live.window) return;
    lastScan = now;
    CGRect lf = [live convertRect:live.bounds toView:nil];
    for (UISlider *b in gWaveBars.allObjects) {
        if (b == live || b.window != live.window) continue;
        CLDSeekWaveView *w = objc_getAssociatedObject(b, kSeekWaveKey);
        if (!w || w.ghosted || now - w.valueAt < 1.5) continue;
        CGRect f = [b convertRect:b.bounds toView:nil];
        if (!CGRectIntersectsRect(CGRectInset(f, 0, -12), lf)) continue;
        w.ghosted = YES;
        [UIView animateWithDuration:0.2 animations:^{ w.alpha = 0; }];
    }
}

static void CLDSeekWaveValue(UISlider *bar) {
    CLDSeekWaveView *w = objc_getAssociatedObject(bar, kSeekWaveKey);
    if (!w) return;
    w.valueAt = CACurrentMediaTime();
    if (w.ghosted) { w.ghosted = NO; w.alpha = 1; }
    CLDGhostStale(bar, w);
    if (bar.window && gLiveWave != w) {
        CLDSeekWaveView *old = gLiveWave;
        gLiveWave = w;
        if (old) [old cldUpdateSponsorMarks];
        [w cldUpdateSponsorMarks];
    }
    w.fraction = CLDFractionOf(bar);
    if (bar.isTracking) CLDHideTracks(bar, YES);   // a scrub may bring TikTok's knob view back
}

%hook AWEFeedPlayerBottomProgressBar
- (void)layoutSubviews {
    %orig;
    @try { CLDSeekWaveUpdate((UISlider *)self); } @catch (__unused NSException *e) {}
}
- (void)setValue:(float)value {
    %orig;
    CLDSeekWaveValue((UISlider *)self);
}
// The player also moves it with -setValue:animated:, which does not go through -setValue:
// (owner 0.34: on long videos the wave only caught up in big jumps).
- (void)setValue:(float)value animated:(BOOL)animated {
    %orig;
    CLDSeekWaveValue((UISlider *)self);
}
- (void)setThumbImage:(UIImage *)image forState:(UIControlState)state {
    if (!gSettingThumb && objc_getAssociatedObject(self, kSeekWaveKey)) image = CLDClearThumb();
    %orig(image, state);
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        for (UISlider *bar in gWaveBars.allObjects) CLDSeekWaveUpdate(bar);
    }];
}
