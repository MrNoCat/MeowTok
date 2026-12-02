// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDSurfaceView.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"

// A card of the mod's UI in the design system chosen (0.85):
//  Material 3   — a tonal accent fill (the look up to 0.84, unchanged);
//  Liquid Glass — no fill at all: a glass material (Apple's UIGlassEffect on iOS 26+, the system's live
//                 thin material before) shows what is behind it, with a specular rim — light on the
//                 top-left edge, fading round the card — so it reads as a lens, not a grey plate;
//  Nothing UI   — a flat monochrome card, a 1 px hairline, no shadow, tighter corners.
// Only the look: the card's frame and its content never move.
@implementation CLDSurfaceView {
    UIView *_content;
    UIVisualEffectView *_glass;
    CAGradientLayer *_glassFill;   // 2.1.9: the light card's veil (no backdrop)
    CAGradientLayer *_nySheen;     // New Year: subtle frosted diagonal winter gradient
    CAGradientLayer *_rim;
    CAShapeLayer *_rimMask;
    NSInteger _builtFor;
}
@synthesize contentView = _content;

- (instancetype)initWithRadius:(CGFloat)radius {
    if ((self = [super initWithFrame:CGRectZero])) {
        _radius = radius;
        _builtFor = -1;
        _content = [[UIView alloc] init];
        _content.backgroundColor = UIColor.clearColor;
        _content.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_content];
        [NSLayoutConstraint activateConstraints:@[
            [_content.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_content.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_content.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_content.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        ]];
        [self applyTheme];
    }
    return self;
}

- (void)setRadius:(CGFloat)radius { _radius = radius; [self setNeedsLayout]; [self applyTheme]; }
- (void)setElevated:(BOOL)elevated { _elevated = elevated; [self applyTheme]; }

- (void)setLight:(BOOL)light { _light = light; [self applyTheme]; }
- (void)setBare:(BOOL)bare { _bare = bare; [self applyTheme]; }

- (void)dropGlass {
    [_glassFill removeFromSuperlayer]; _glassFill = nil;
    [_nySheen removeFromSuperlayer]; _nySheen = nil;
    [_glass removeFromSuperview]; _glass = nil;
    [_rim removeFromSuperlayer]; _rim = nil; _rimMask = nil;
}

// 2.1.19: glass cards are rounder than the other styles' (as round as the card allows).
- (CGFloat)shownRadius {
    if (CLDTheme.shared.design != CLDDesignGlass) return _radius;
    CGFloat r = _radius > 0 ? _radius + 10 : 0;
    CGFloat h = self.bounds.size.height;
    return h > 1 ? MIN(r, h / 2) : r;
}

- (void)applyTheme {
    CLDTheme *t = CLDTheme.shared;
    CLDDesign d = t.design;
    self.layer.cornerRadius = [self shownRadius];
    self.layer.cornerCurve = kCACornerCurveContinuous;
    if (d != CLDDesignGlass) [self dropGlass];
    // 2.1.38 (owner: «понижение прозрачности не должно влиять»): iOS makes Apple's glass opaque with «Понижение
    // прозрачности», so the menu's cards are the drawn veil again (2.1.36 used Apple's glass on iOS 26+).
    if (d == CLDDesignGlass && _light) {
        // 2.1.9 (owner: «очень хорошо оптимизируй жидкое стекло»): a card in a long list (the menu's sections) is
        // frosted glass drawn without sampling what is under it — a light veil, a sheen from the top left and the bright
        // rim. Over the menu's calm background it looks the same and costs nothing per frame; with real glass every
        // card re-blurred the screen under it on each frame of a scroll.
        [_glass removeFromSuperview]; _glass = nil;
        self.backgroundColor = UIColor.clearColor;
        self.layer.borderWidth = 0;
        self.layer.shadowOpacity = 0;
        if (!_glassFill) {
            _glassFill = [CAGradientLayer layer];
            _glassFill.startPoint = CGPointMake(0, 0);
            _glassFill.endPoint = CGPointMake(1, 1);
            [self.layer insertSublayer:_glassFill atIndex:0];
        }
        CGFloat ink = 1;
        [t.textPrimary getWhite:&ink alpha:NULL];
        BOOL lightUI = ink < 0.5;   // dark text: the light appearance
        _glassFill.colors = lightUI
            ? @[ (id)[UIColor colorWithWhite:1 alpha:0.55].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.55].CGColor ]
            : @[ (id)[UIColor colorWithWhite:1 alpha:0.09].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.09].CGColor ];
        _glassFill.cornerRadius = [self shownRadius];
        _glassFill.cornerCurve = kCACornerCurveContinuous;
        // 2.1.19 (owner: «убери блики на разделах в меню мода ликвид глас, сделай их более скругленными»): no rim of light,
        // an even veil, rounder corners.
        [_rim removeFromSuperlayer]; _rim = nil; _rimMask = nil;

    } else if (d == CLDDesignGlass) {
        [_glassFill removeFromSuperlayer]; _glassFill = nil;
        self.backgroundColor = UIColor.clearColor;
        self.layer.borderWidth = 0;
        if (!_glass) {
            _glass = [[UIVisualEffectView alloc] initWithEffect:[CLDTheme glassEffectTint:nil clear:NO interactive:NO]];
            _glass.userInteractionEnabled = NO;
            _glass.clipsToBounds = YES;
            _glass.layer.cornerCurve = kCACornerCurveContinuous;
            [self insertSubview:_glass atIndex:0];
        }
        [_rim removeFromSuperlayer]; _rim = nil; _rimMask = nil;
        _glass.layer.cornerRadius = [self shownRadius];
        self.layer.shadowOpacity = _elevated ? 0.22 : 0.0;
        if (_elevated) {
            self.layer.shadowColor = UIColor.blackColor.CGColor;
            self.layer.shadowRadius = 22;
            self.layer.shadowOffset = CGSizeMake(0, 10);
        }
    } else if (d == CLDDesignNothing) {
        self.backgroundColor = t.surface;
        self.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale * 1.5;
        self.layer.borderColor = t.hairline.CGColor;
        self.layer.shadowOpacity = _elevated ? 0.12 : 0.0;
        if (_elevated) {
            self.layer.shadowColor = UIColor.blackColor.CGColor;
            self.layer.shadowRadius = 10;
            self.layer.shadowOffset = CGSizeMake(0, 4);
        }
    } else if (d == CLDDesignNewYear && !_bare) {
        // Festive winter card: frosted diagonal winter gradient, balanced golden hairline & sculpted snowdrift cap!
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        UIColor *s1 = [CLDTheme colorFromHex:pal.surface];
        UIColor *s2 = [CLDTheme colorFromHex:pal.surface2];
        self.backgroundColor = s1;
        if (!_nySheen) {
            _nySheen = [CAGradientLayer layer];
            _nySheen.cornerCurve = kCACornerCurveContinuous;
            _nySheen.startPoint = CGPointMake(0.0, 0.0);
            _nySheen.endPoint = CGPointMake(1.0, 1.0);
            [self.layer insertSublayer:_nySheen atIndex:0];
        }
        _nySheen.colors = @[
            (id)[s2 colorWithAlphaComponent:0.94].CGColor,
            (id)[s1 colorWithAlphaComponent:0.98].CGColor,
        ];
        _nySheen.cornerRadius = [self shownRadius];
        self.layer.borderWidth = 0.95;
        self.layer.borderColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.36].CGColor;
        self.layer.shadowOpacity = _elevated ? 0.28 : 0.14;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowRadius = _elevated ? 18 : 10;
        self.layer.shadowOffset = CGSizeMake(0, _elevated ? 8 : 4);
    } else if (_bare) {
        [_nySheen removeFromSuperlayer]; _nySheen = nil;
        self.backgroundColor = UIColor.clearColor;
        self.layer.borderWidth = 0;
        self.layer.shadowOpacity = 0;
    } else {
        [_nySheen removeFromSuperlayer]; _nySheen = nil;
        // MeowTok signature floating card: soft tonal fill + subtle accent-tinted rim.
        self.backgroundColor = t.surface;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = [t.accentBright colorWithAlphaComponent:0.18].CGColor;
        self.layer.shadowOpacity = _elevated ? 0.24 : 0.0;
        if (_elevated) {
            self.layer.shadowColor = UIColor.blackColor.CGColor;
            self.layer.shadowRadius = 16;
            self.layer.shadowOffset = CGSizeMake(0, 8);
        }
    }
    _builtFor = d;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_builtFor != CLDTheme.shared.design) [self applyTheme];   // the style changed while we were off screen
    CGFloat R = [self shownRadius];
    if (fabs(self.layer.cornerRadius - R) > 0.1) { self.layer.cornerRadius = R; _glass.layer.cornerRadius = R; _glassFill.cornerRadius = R; _nySheen.cornerRadius = R; }
    if (_nySheen) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _nySheen.frame = self.bounds;
        _nySheen.cornerRadius = R;
        [CATransaction commit];
    }
    if (self.layer.shadowOpacity > 0)   // 2.1.9: from the outline (no offscreen pass per frame)
        self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:R].CGPath;
    if (_glassFill) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _glassFill.frame = self.bounds;
        _rim.frame = self.bounds;
        _rimMask.frame = self.bounds;
        _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.6, 0.6) cornerRadius:MAX(0, R - 0.6)].CGPath;
        [CATransaction commit];
    }
    if (_glass) {
        _glass.frame = self.bounds;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _rim.frame = self.bounds;
        _rimMask.frame = self.bounds;
        _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.6, 0.6) cornerRadius:MAX(0, R - 0.6)].CGPath;
        [CATransaction commit];
        [self sendSubviewToBack:_glass];
    }
    [self bringSubviewToFront:_content];
    CLDNewYearApplySnowCap(self, R, 7.5, CLDTheme.shared.design == CLDDesignNewYear && !_bare);
}
@end
