// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDDownloadHUD.h"
#import "CLDTheme.h"
#import "CLDSurfaceView.h"
#import "CLDSparkChip.h"

// Progress as a travelling sine wave up to the downloaded fraction, a flat thin line
// after it (Material 3 "wavy" progress). The wave length tracks real progress; the
// phase animates while the HUD is up, the amplitude settles flat at 100 %.
@interface CLDWaveProgressView : UIView
@property (nonatomic) double progress;
- (void)stop;
- (void)tick;
@end

// Weak proxy breaks CADisplayLink -> target retain cycle so CLDWaveProgressView can never leak.
@interface CLDWaveLinkProxy : NSObject
@property (nonatomic, weak) CLDWaveProgressView *target;
@end
@implementation CLDWaveLinkProxy
- (void)tick:(CADisplayLink *)link {
    CLDWaveProgressView *t = self.target;
    if (!t) { [link invalidate]; return; }
    [t tick];
}
@end

@implementation CLDWaveProgressView {
    CAShapeLayer *_wave, *_rest;
    CADisplayLink *_link;
    id _bgObs, _fgObs;
    double _shown;     // eased towards progress each frame
    CGFloat _phase, _amp;
}
- (instancetype)initWithFrame:(CGRect)f color:(UIColor *)c {
    if ((self = [super initWithFrame:f])) {
        _wave = [CAShapeLayer layer]; _rest = [CAShapeLayer layer];
        for (CAShapeLayer *l in @[_rest, _wave]) {
            l.fillColor = UIColor.clearColor.CGColor;
            l.lineCap = kCALineCapRound;
            [self.layer addSublayer:l];
        }
        _wave.strokeColor = c.CGColor; _wave.lineWidth = 3.5;
        _rest.strokeColor = [c colorWithAlphaComponent:0.28].CGColor; _rest.lineWidth = 2;
        _amp = 1;
        CLDWaveLinkProxy *proxy = [CLDWaveLinkProxy new];
        proxy.target = self;
        _link = [CADisplayLink displayLinkWithTarget:proxy selector:@selector(tick:)];
        if (@available(iOS 15.0, *)) _link.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);   // smooth on ProMotion (0.71)
        else _link.preferredFramesPerSecond = 60;
        [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        __weak typeof(self) ws = self;
        _bgObs = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            typeof(self) ss = ws;
            if (ss && ss->_link) ss->_link.paused = YES;
        }];
        _fgObs = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            typeof(self) ss = ws;
            if (ss && ss->_link && (ss->_progress < 1.0 || ss->_amp > 0.001)) ss->_link.paused = NO;
        }];
    }
    return self;
}
- (void)dealloc {
    [_link invalidate];
    _link = nil;
    if (_bgObs) [NSNotificationCenter.defaultCenter removeObserver:_bgObs];
    if (_fgObs) [NSNotificationCenter.defaultCenter removeObserver:_fgObs];
}
- (void)stop { [_link invalidate]; _link = nil; }
- (void)setProgress:(double)progress {
    _progress = progress;
    if (_link && _link.paused && progress < 1.0) {
        _amp = 1.0;
        _link.paused = NO;
    }
}
- (void)tick {
    _shown += (_progress - _shown) * 0.18;
    _phase += 0.16;
    if (_progress >= 1 && fabs(_shown - 1) < 0.01) {
        _amp = MAX(0, _amp - 0.06);   // calm down when done
    }
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, mid = h / 2.0;
    if (w <= 4.0 || h <= 2.0) return;
    CGFloat end = w * _shown, A = (h / 2.0 - 2) * _amp, lambda = 22;
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(2, mid + A * sin(_phase))];
    for (CGFloat x = 2; x <= end; x += 1.5) [p addLineToPoint:CGPointMake(x, mid + A * sin(x / lambda * 2 * M_PI - _phase))];
    UIBezierPath *r = [UIBezierPath bezierPath];
    [r moveToPoint:CGPointMake(MIN(w - 2, end + 6), mid)];
    [r addLineToPoint:CGPointMake(w - 2, mid)];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _wave.frame = _rest.frame = self.bounds;
    _wave.path = end > 3 ? p.CGPath : nil;
    _rest.path = end + 6 < w - 2 ? r.CGPath : nil;
    [CATransaction commit];
    if (_progress >= 1.0 && _amp <= 0.001) {
        _link.paused = YES;
    }
}
@end

@interface CLDDownloadHUD ()
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) CLDSurfaceView *card;
@property (nonatomic, strong) CLDSparkChip *chip;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subLabel;
@property (nonatomic, strong) UILabel *pctLabel;
@property (nonatomic, strong) CLDWaveProgressView *wave;
@property (nonatomic, assign) CGFloat trackWidth;
@property (nonatomic, assign) BOOL dismissing;
@end

@implementation CLDDownloadHUD

+ (instancetype)showInKeyWindow {
    CLDDownloadHUD *hud = [CLDDownloadHUD new];
    if (NSThread.isMainThread) {
        [hud build];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{ [hud build]; });
    }
    return hud;
}

- (UIWindowScene *)activeScene {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive)
            return (UIWindowScene *)s;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class]) return (UIWindowScene *)s;
    return nil;
}

- (void)build {
    CLDTheme *t = CLDTheme.shared;

    UIWindowScene *scene = [self activeScene];
    self.window = scene ? [[UIWindow alloc] initWithWindowScene:scene]
                        : [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.windowLevel = UIWindowLevelAlert + 1;
    self.window.backgroundColor = UIColor.clearColor;
    self.window.userInteractionEnabled = NO;
    self.window.rootViewController = [UIViewController new];
    self.window.rootViewController.view.backgroundColor = UIColor.clearColor;
    self.window.hidden = NO;

    UIView *root = self.window.rootViewController.view;
    self.card = [[CLDSurfaceView alloc] initWithRadius:22];
    self.card.elevated = YES;
    self.card.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:self.card];

    UILayoutGuide *sa = root.safeAreaLayoutGuide;
    NSLayoutConstraint *lead = [self.card.leadingAnchor constraintGreaterThanOrEqualToAnchor:sa.leadingAnchor constant:16];
    NSLayoutConstraint *trail = [self.card.trailingAnchor constraintLessThanOrEqualToAnchor:sa.trailingAnchor constant:-16];
    NSLayoutConstraint *prefW = [self.card.widthAnchor constraintEqualToConstant:420];
    prefW.priority = UILayoutPriorityDefaultHigh;
    // Stay cleanly above both standard TikTok tabbar (49 pt) and floating M3 capsule tabbar (~62 pt) in any orientation.
    [NSLayoutConstraint activateConstraints:@[
        [self.card.centerXAnchor constraintEqualToAnchor:sa.centerXAnchor],
        lead, trail, prefW,
        [self.card.heightAnchor constraintEqualToConstant:76],
        [self.card.bottomAnchor constraintEqualToAnchor:sa.bottomAnchor constant:-68],
    ]];

    UIView *c = self.card.contentView;
    self.chip = [[CLDSparkChip alloc] initWithSymbol:@"arrow.down" soft:YES];
    self.chip.translatesAutoresizingMaskIntoConstraints = NO;
    [c addSubview:self.chip];

    self.titleLabel = [UILabel new];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
    self.titleLabel.textColor = t.textPrimary;
    [c addSubview:self.titleLabel];

    self.subLabel = [UILabel new];
    self.subLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.subLabel.font = [t bodyFontOfSize:12.5 weight:UIFontWeightRegular];
    self.subLabel.textColor = t.textMuted;
    [c addSubview:self.subLabel];

    self.pctLabel = [UILabel new];
    self.pctLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.pctLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
    self.pctLabel.textColor = t.textMuted;
    self.pctLabel.textAlignment = NSTextAlignmentRight;
    [self.pctLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [c addSubview:self.pctLabel];

    self.wave = [[CLDWaveProgressView alloc] initWithFrame:CGRectMake(0, 0, 220, 14) color:t.accentBright];
    self.wave.translatesAutoresizingMaskIntoConstraints = NO;
    [c addSubview:self.wave];

    [NSLayoutConstraint activateConstraints:@[
        [self.chip.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:14],
        [self.chip.topAnchor constraintEqualToAnchor:c.topAnchor constant:14],
        [self.chip.widthAnchor constraintEqualToConstant:36],
        [self.chip.heightAnchor constraintEqualToConstant:36],

        [self.pctLabel.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-14],
        [self.pctLabel.topAnchor constraintEqualToAnchor:c.topAnchor constant:16],
        [self.pctLabel.widthAnchor constraintGreaterThanOrEqualToConstant:38],

        [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.chip.trailingAnchor constant:12],
        [self.titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.pctLabel.leadingAnchor constant:-8],
        [self.titleLabel.topAnchor constraintEqualToAnchor:c.topAnchor constant:15],

        [self.subLabel.leadingAnchor constraintEqualToAnchor:self.titleLabel.leadingAnchor],
        [self.subLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.pctLabel.leadingAnchor constant:-8],
        [self.subLabel.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:2],

        [self.wave.leadingAnchor constraintEqualToAnchor:self.titleLabel.leadingAnchor],
        [self.wave.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-14],
        [self.wave.topAnchor constraintEqualToAnchor:c.topAnchor constant:53],
        [self.wave.heightAnchor constraintEqualToConstant:14],
    ]];

    self.card.alpha = 0;
    self.card.transform = CGAffineTransformMakeTranslation(0, 12);
    [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.card.alpha = 1; self.card.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle {
    if (!NSThread.isMainThread) {
        NSString *t = [title copy], *s = [subtitle copy];
        dispatch_async(dispatch_get_main_queue(), ^{ [self setTitle:t subtitle:s]; });
        return;
    }
    self.titleLabel.text = title; self.subLabel.text = subtitle;
}

- (void)setProgress:(double)fraction {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self setProgress:fraction]; });
        return;
    }
    fraction = MAX(0, MIN(1, fraction));
    self.pctLabel.text = [NSString stringWithFormat:@"%d%%", (int)round(fraction * 100)];
    self.wave.progress = fraction;
}

- (void)finishWithTitle:(NSString *)title subtitle:(NSString *)subtitle {
    if (!NSThread.isMainThread) {
        NSString *t = [title copy], *s = [subtitle copy];
        dispatch_async(dispatch_get_main_queue(), ^{ [self finishWithTitle:t subtitle:s]; });
        return;
    }
    [self setProgress:1.0];
    self.pctLabel.text = @"";
    self.chip.glyph.image = [UIImage systemImageNamed:@"checkmark"];
    self.titleLabel.text = title; self.subLabel.text = subtitle;
    [self dismissAfter:1.6];
}

- (void)failWithTitle:(NSString *)title {
    if (!NSThread.isMainThread) {
        NSString *t = [title copy];
        dispatch_async(dispatch_get_main_queue(), ^{ [self failWithTitle:t]; });
        return;
    }
    self.pctLabel.text = @"";
    self.chip.glyph.image = [UIImage systemImageNamed:@"exclamationmark.triangle"];
    self.titleLabel.text = title; self.subLabel.text = @"";
    [self dismissAfter:1.8];
}

- (void)dismiss {
    [self dismissAfter:0.0];
}

- (void)dismissAfter:(NSTimeInterval)delay {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self dismissAfter:delay]; });
        return;
    }
    if (self.dismissing) return;
    self.dismissing = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.25 animations:^{
            self.card.alpha = 0; self.card.transform = CGAffineTransformMakeTranslation(0, 10);
        } completion:^(__unused BOOL done) {
            [self.wave stop];
            self.window.hidden = YES; self.window = nil;
        }];
    });
}

@end
