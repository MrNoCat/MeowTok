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
@end

@implementation CLDWaveProgressView {
    CAShapeLayer *_wave, *_rest;
    CADisplayLink *_link;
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
        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
        if (@available(iOS 15.0, *)) _link.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);   // smooth on ProMotion (0.71)
        else _link.preferredFramesPerSecond = 60;
        [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    return self;
}
- (void)stop { [_link invalidate]; _link = nil; }
- (void)tick {
    _shown += (_progress - _shown) * 0.18;
    _phase += 0.16;
    if (_progress >= 1 && fabs(_shown - 1) < 0.01) _amp = MAX(0, _amp - 0.06);   // calm down when done
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, mid = h / 2.0;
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
@end

@implementation CLDDownloadHUD

+ (instancetype)showInKeyWindow {
    CLDDownloadHUD *hud = [CLDDownloadHUD new];
    [hud build];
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

    CGFloat W = MIN(self.window.bounds.size.width - 32, 420);
    CGFloat X = (self.window.bounds.size.width - W) / 2.0;
    CGFloat H = 76;
    CGFloat bottomInset = self.window.safeAreaInsets.bottom;
    if (bottomInset < 1 && scene) {
        for (UIWindow *w in scene.windows) {
            if (w != self.window && w.safeAreaInsets.bottom > bottomInset) bottomInset = w.safeAreaInsets.bottom;
        }
    }
    // Above the tab bar (49 pt + the home-indicator inset), not on top of it.
    CGFloat Y = self.window.bounds.size.height - bottomInset - 49 - H - 14;

    self.card = [[CLDSurfaceView alloc] initWithRadius:20];
    self.card.elevated = YES;
    self.card.frame = CGRectMake(X, Y, W, H);
    [self.window.rootViewController.view addSubview:self.card];
    UIView *c = self.card.contentView;

    CGFloat chipS = 36;
    self.chip = [[CLDSparkChip alloc] initWithSymbol:@"arrow.down" soft:YES];
    self.chip.frame = CGRectMake(14, 14, chipS, chipS);
    [c addSubview:self.chip];

    CGFloat textX = 14 + chipS + 12;
    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(textX, 16, W - textX - 56, 19)];
    self.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
    self.titleLabel.textColor = t.textPrimary;
    [c addSubview:self.titleLabel];

    self.subLabel = [[UILabel alloc] initWithFrame:CGRectMake(textX, 35, W - textX - 56, 16)];
    self.subLabel.font = [t bodyFontOfSize:12.5 weight:UIFontWeightRegular];
    self.subLabel.textColor = t.textMuted;
    [c addSubview:self.subLabel];

    self.pctLabel = [[UILabel alloc] initWithFrame:CGRectMake(W - 50, 16, 36, 19)];
    self.pctLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
    self.pctLabel.textColor = t.textMuted;
    self.pctLabel.textAlignment = NSTextAlignmentRight;
    [c addSubview:self.pctLabel];

    self.trackWidth = W - textX - 14;
    self.wave = [[CLDWaveProgressView alloc] initWithFrame:CGRectMake(textX, 53, self.trackWidth, 14) color:t.accentBright];
    [c addSubview:self.wave];

    self.card.alpha = 0;
    self.card.transform = CGAffineTransformMakeTranslation(0, 12);
    [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.card.alpha = 1; self.card.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle {
    self.titleLabel.text = title; self.subLabel.text = subtitle;
}

- (void)setProgress:(double)fraction {
    fraction = MAX(0, MIN(1, fraction));
    self.pctLabel.text = [NSString stringWithFormat:@"%d%%", (int)round(fraction * 100)];
    self.wave.progress = fraction;
}

- (void)finishWithTitle:(NSString *)title subtitle:(NSString *)subtitle {
    [self setProgress:1.0];
    self.pctLabel.text = @"";
    self.chip.glyph.image = [UIImage systemImageNamed:@"checkmark"];
    self.titleLabel.text = title; self.subLabel.text = subtitle;
    [self dismissAfter:1.6];
}

- (void)failWithTitle:(NSString *)title {
    self.pctLabel.text = @"";
    self.chip.glyph.image = [UIImage systemImageNamed:@"exclamationmark.triangle"];
    self.titleLabel.text = title; self.subLabel.text = @"";
    [self dismissAfter:1.8];
}

- (void)dismiss {
    [self dismissAfter:0.0];
}

- (void)dismissAfter:(NSTimeInterval)delay {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.25 animations:^{
            self.card.alpha = 0; self.card.transform = CGAffineTransformMakeTranslation(0, 10);
        } completion:^(BOOL done) {
            [self.wave stop];
            self.window.hidden = YES; self.window = nil;
        }];
    });
}

@end
