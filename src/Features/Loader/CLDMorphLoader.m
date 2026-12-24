// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDMorphLoader.h"
#import "CLDTheme.h"
#import "CLDRate.h"

// Every shape is a closed polar curve r(θ) sampled at the same N angles, so Core
// Animation can morph between them point by point (same point count = smooth path
// interpolation, done by the render server).
static const int kPoints = 144;
static const CFTimeInterval kPerShape = 0.65;   // s per shape (hold + morph)
static const CFTimeInterval kSpin = 2.4;        // s per full turn

typedef CGFloat (*CLDRadiusFn)(CGFloat theta);

static CGFloat CLDPentagon(CGFloat t) { return 1.0 + 0.075 * cos(5 * t); }
static CGFloat CLDBurst(CGFloat t)    { return 1.0 + 0.13 * cos(8 * t); }
static CGFloat CLDCookie(CGFloat t)   { return 1.0 + 0.06 * cos(9 * t); }
static CGFloat CLDOval(CGFloat t) {
    const CGFloat a = 1.0, b = 0.62;
    return a * b / sqrt(pow(b * cos(t), 2) + pow(a * sin(t), 2));
}
static CGFloat CLDRoundSquare(CGFloat t) {   // superellipse |x|^4 + |y|^4 = 1
    return 1.0 / pow(pow(fabs(cos(t)), 4) + pow(fabs(sin(t)), 4), 0.25);
}

static UIBezierPath *CLDShapePath(CLDRadiusFn fn, CGFloat radius) {
    CGFloat maxR = 0, r[kPoints];
    for (int i = 0; i < kPoints; i++) { r[i] = fn(2 * M_PI * i / kPoints - M_PI_2); maxR = MAX(maxR, r[i]); }
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (int i = 0; i < kPoints; i++) {
        CGFloat t = 2 * M_PI * i / kPoints - M_PI_2, k = radius * r[i] / maxR;   // every shape fits the same circle
        CGPoint pt = CGPointMake(k * cos(t), k * sin(t));
        if (i == 0) [p moveToPoint:pt]; else [p addLineToPoint:pt];
    }
    [p closePath];
    return p;
}

@implementation CLDMorphLoader {
    CAShapeLayer *_shape;
    CGFloat _builtRadius;
    BOOL _animating;
    BOOL _wantsAnimating;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.clearColor;
        _shape = [CAShapeLayer layer];
        _shape.lineWidth = 0;
        _shape.hidden = YES;
        [self.layer addSublayer:_shape];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.bounds.size;
    if (MIN(s.width, s.height) < 1.0) {
        _shape.hidden = YES;
        if (_animating) {
            _animating = NO;
            [_shape removeAllAnimations];
        }
        return;
    }
    CGFloat radius = floor(MAX(8.0, MIN(s.width, s.height)) / 2.0);
    _shape.frame = CGRectMake(s.width / 2.0, s.height / 2.0, 0, 0);   // path is centred on the layer origin
    if (fabs(radius - _builtRadius) > 0.5) {
        _builtRadius = radius;
        _shape.path = CLDShapePath(CLDPentagon, radius).CGPath;
        if (_animating) {
            _animating = NO;
            [_shape removeAllAnimations];
        }
    }
    if (_wantsAnimating && !_animating && self.window) [self startAnimating];
    [self refreshColor];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        [self refreshColor];
        if (_wantsAnimating && !_animating) [self startAnimating];
    } else if (_animating) {
        _animating = NO;
        [_shape removeAllAnimations];
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self refreshColor];
}

// First (mostly) opaque background behind us; falls back to light/dark mode.
- (UIColor *)backdrop {
    for (UIView *v = self.superview; v; v = v.superview) {
        UIColor *c = [v.backgroundColor resolvedColorWithTraitCollection:self.traitCollection];
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if (c && [c getRed:&r green:&g blue:&b alpha:&a] && a > 0.4) return c;
    }
    return self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? UIColor.blackColor : UIColor.whiteColor;
}

- (void)refreshColor {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [[[self backdrop] resolvedColorWithTraitCollection:self.traitCollection] getRed:&r green:&g blue:&b alpha:&a];
    BOOL darkBackdrop = (0.2126 * r + 0.7152 * g + 0.0722 * b) < 0.5;
    CGFloat h = 0, sat = 0, br = 0;
    [CLDTheme.shared.accentBright getHue:&h saturation:&sat brightness:&br alpha:NULL];
    BOOL grey = sat < 0.08;   // a grey accent: a grey loader
    UIColor *c = darkBackdrop ? [UIColor colorWithHue:h saturation:grey ? 0 : MIN(sat, 0.55) brightness:0.92 alpha:1]
                              : [UIColor colorWithHue:h saturation:grey ? 0 : MAX(sat, 0.75) brightness:0.48 alpha:1];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _shape.fillColor = c.CGColor;
    [CATransaction commit];
}

- (void)startAnimating {
    _wantsAnimating = YES;
    if (_animating && [_shape animationForKey:@"morph"]) {
        _shape.hidden = NO;
        return;
    }
    if (_builtRadius <= 0 || !self.window) return;   // layoutSubviews / didMoveToWindow starts it once sized & attached
    _animating = YES;
    CLDRadiusFn seq[] = { CLDPentagon, CLDOval, CLDBurst, CLDRoundSquare, CLDCookie };
    int n = sizeof seq / sizeof seq[0];
    NSMutableArray *values = [NSMutableArray array], *times = [NSMutableArray array], *timing = [NSMutableArray array];
    CAMediaTimingFunction *ease = [CAMediaTimingFunction functionWithControlPoints:0.3 :0.0 :0.2 :1.0];   // quick, soft landing
    CAMediaTimingFunction *flat = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    for (int i = 0; i <= n; i++) {
        id path = (__bridge id)CLDShapePath(seq[i % n], _builtRadius).CGPath;
        double t0 = (double)i / n;
        [values addObject:path]; [times addObject:@(t0)];
        if (i < n) {   // hold 30% of the slot, morph the rest
            [values addObject:path]; [times addObject:@(t0 + 0.3 / n)];
            [timing addObject:flat]; [timing addObject:ease];
        }
    }
    CAKeyframeAnimation *morph = [CAKeyframeAnimation animationWithKeyPath:@"path"];
    morph.values = values;
    morph.keyTimes = times;
    morph.timingFunctions = timing;
    morph.duration = kPerShape * n;
    morph.repeatCount = HUGE_VALF;
    morph.removedOnCompletion = NO;
    CLDCapRate(morph, 60);
    [_shape addAnimation:morph forKey:@"morph"];

    CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    spin.fromValue = @0;
    spin.toValue = @(2 * M_PI);
    spin.duration = kSpin;
    spin.repeatCount = HUGE_VALF;
    spin.removedOnCompletion = NO;
    CLDCapRate(spin, 60);
    _shape.hidden = NO;
    [_shape addAnimation:spin forKey:@"spin"];
}

- (void)stopAnimating {
    _wantsAnimating = NO;
    _animating = NO;
    [_shape removeAllAnimations];
    _shape.hidden = YES;
}

@end
