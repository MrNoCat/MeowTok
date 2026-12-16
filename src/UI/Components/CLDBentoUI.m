// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
#import "CLDBentoUI.h"
#import "CLDRowView.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"
#import "CLDShapes.h"
#import "CLDLoc.h"

extern UIImage *CLDKonataBuiltinImage(void);

#pragma mark - Color & Animation Helpers

static UIColor *CLDBentoMix(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [UIColor colorWithRed:r1 + (r2 - r1) * t
                           green:g1 + (g2 - g1) * t
                            blue:b1 + (b2 - b1) * t
                           alpha:a1 + (a2 - a1) * t];
}

static UIColor *CLDBentoShiftHue(UIColor *c, CGFloat dHue, CGFloat satMul, CGFloat briMul) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [c getHue:&h saturation:&s brightness:&b alpha:&a];
    h = fmod(h + dHue + 1.0, 1.0);
    return [UIColor colorWithHue:h
                      saturation:MIN(1.0, MAX(0.0, s * satMul))
                      brightness:MIN(1.0, MAX(0.06, b * briMul))
                           alpha:a];
}

static void CLDBentoApplyPressSpring(UIView *v, BOOL down, CGFloat scale) {
    if (UIAccessibilityIsReduceMotionEnabled()) {
        v.transform = CGAffineTransformIdentity;
        v.alpha = down ? 0.78 : 1.0;
        return;
    }
    if (down) {
        [UIView animateWithDuration:0.11 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ v.transform = CGAffineTransformMakeScale(scale, scale); } completion:nil];
    } else {
        [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.64 initialSpringVelocity:0.55
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ v.transform = CGAffineTransformIdentity; } completion:nil];
    }
}

// GPU-composited live sinusoidal wave + bobbing Konata sprites (0% CPU overhead).
@interface CLDBentoKonataWaveView : UIView
@property (nonatomic, assign) BOOL brightBackdrop;
@property (nonatomic, assign) BOOL wideLayout;
@end

@implementation CLDBentoKonataWaveView {
    CAShapeLayer *_wave;
    NSArray<UIImageView *> *_sprites;
    CGRect _lastBounds;
    id _bgObs, _fgObs, _motionObs;
}
- (instancetype)initWithWide:(BOOL)wide brightBackdrop:(BOOL)bright {
    if ((self = [super initWithFrame:CGRectZero])) {
        _wideLayout = wide;
        _brightBackdrop = bright;
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;

        _wave = [CAShapeLayer layer];
        _wave.name = @"cld.bentoWave";
        _wave.fillColor = UIColor.clearColor.CGColor;
        _wave.lineWidth = 2.2;
        _wave.lineCap = kCALineCapRound;
        [self.layer addSublayer:_wave];

        UIImage *img = CLDKonataBuiltinImage();
        NSMutableArray *arr = [NSMutableArray array];
        NSInteger count = wide ? 2 : 3;
        for (NSInteger i = 0; i < count; i++) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:img];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.userInteractionEnabled = NO;
            [self addSubview:iv];
            [arr addObject:iv];
        }
        _sprites = arr;

        __weak typeof(self) ws = self;
        _bgObs = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            [ws stopAnimations];
        }];
        _fgObs = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            typeof(self) ss = ws;
            if (ss && ss.window) [ss startAnimations];
        }];
        _motionObs = [NSNotificationCenter.defaultCenter addObserverForName:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            typeof(self) ss = ws;
            if (!ss) return;
            if (UIAccessibilityIsReduceMotionEnabled()) [ss stopAnimations];
            else if (ss.window) [ss startAnimations];
        }];
    }
    return self;
}

- (void)dealloc {
    if (_bgObs) [NSNotificationCenter.defaultCenter removeObserver:_bgObs];
    if (_fgObs) [NSNotificationCenter.defaultCenter removeObserver:_fgObs];
    if (_motionObs) [NSNotificationCenter.defaultCenter removeObserver:_motionObs];
}

- (void)setBrightBackdrop:(BOOL)brightBackdrop {
    _brightBackdrop = brightBackdrop;
    CLDTheme *t = CLDTheme.shared;
    _wave.strokeColor = brightBackdrop
        ? [(t.accentPillFg ?: t.bg) colorWithAlphaComponent:0.42].CGColor
        : (t.design == CLDDesignNothing ? [t.textPrimary colorWithAlphaComponent:0.35].CGColor : [t.accentBright colorWithAlphaComponent:0.65].CGColor);
}

- (void)stopAnimations {
    [_wave removeAllAnimations];
    for (UIImageView *iv in _sprites) [iv.layer removeAllAnimations];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self startAnimations];
    else [self stopAnimations];
}

- (void)startAnimations {
    if (CLDSettings.shared.perfMode || UIAccessibilityIsReduceMotionEnabled() ||
        UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) {
        [self stopAnimations];
        return;
    }
    if (_lastBounds.size.width >= 10 && ![_wave animationForKey:@"cld.waveSlide"]) {
        CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
        slide.fromValue = @0;
        slide.toValue = @(-24.0);
        slide.duration = 1.6;
        slide.repeatCount = HUGE_VALF;
        [_wave addAnimation:slide forKey:@"cld.waveSlide"];
    }
    [_sprites enumerateObjectsUsingBlock:^(UIImageView *iv, NSUInteger i, __unused BOOL *stop) {
        if ([iv.layer animationForKey:@"cld.bob"]) return;
        CABasicAnimation *bob = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
        bob.fromValue = @(i % 2 == 0 ? -3.5 : 2.5);
        bob.toValue   = @(i % 2 == 0 ? 3.5 : -3.5);
        bob.duration = 1.35 + i * 0.28;
        bob.autoreverses = YES;
        bob.repeatCount = HUGE_VALF;
        bob.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [iv.layer addAnimation:bob forKey:@"cld.bob"];

        CABasicAnimation *tilt = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        tilt.fromValue = @(i == 1 ? -0.18 : -0.07);
        tilt.toValue   = @(i == 1 ? 0.14 : 0.08);
        tilt.duration = 1.9 + i * 0.35;
        tilt.autoreverses = YES;
        tilt.repeatCount = HUGE_VALF;
        tilt.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [iv.layer addAnimation:tilt forKey:@"cld.tilt"];
    }];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGRectEqualToRect(_lastBounds, self.bounds) || self.bounds.size.width < 10) return;
    _lastBounds = self.bounds;
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    CLDTheme *t = CLDTheme.shared;

    // Build sinusoidal wave path (2x width so horizontal shift loops seamlessly)
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat waveY = _wideLayout ? H * 0.78 : H * 0.60;
    CGFloat amp = 3.2;
    CGFloat period = 24.0;
    for (CGFloat x = -period; x <= W + period * 2; x += 3.0) {
        CGFloat y = waveY + sin(x / period * M_PI * 2.0) * amp;
        if (x == -period) [p moveToPoint:CGPointMake(x, y)];
        else [p addLineToPoint:CGPointMake(x, y)];
    }
    _wave.frame = self.bounds;
    _wave.path = p.CGPath;
    _wave.strokeColor = _brightBackdrop
        ? [(t.accentPillFg ?: t.bg) colorWithAlphaComponent:0.42].CGColor
        : (t.design == CLDDesignNothing ? [t.textPrimary colorWithAlphaComponent:0.35].CGColor : [t.accentBright colorWithAlphaComponent:0.65].CGColor);

    if (_wideLayout) {
        // Right side of full-width «Приколы» banner
        if (_sprites.count >= 2) {
            _sprites[0].frame = CGRectMake(W - 76, waveY - 36, 42, 42);
            _sprites[1].frame = CGRectMake(W - 114, 14, 28, 28);
            _sprites[1].alpha = 0.78;
        }
    } else {
        // Inside 2x2 Konata quick-toggle tile
        if (_sprites.count >= 3) {
            _sprites[0].frame = CGRectMake(12, 12, 22, 22);
            _sprites[0].alpha = 0.85;
            _sprites[1].frame = CGRectMake(34, waveY - 30, 34, 34);
            _sprites[2].frame = CGRectMake(MAX(68, W * 0.50), 16, 30, 30);
            _sprites[2].alpha = 0.92;
        }
    }
    if (self.window) [self startAnimations];
}
@end

#pragma mark - CLDBentoQuickLinksBar

@interface CLDBentoPillButton : UIControl
@property (nonatomic, copy) void (^onTap)(void);
@end

@implementation CLDBentoPillButton {
    CGRect _lastShadowBounds;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.93);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.layer.shadowOpacity > 0.01 && !CGRectEqualToRect(_lastShadowBounds, self.bounds) && self.bounds.size.width > 4) {
        _lastShadowBounds = self.bounds;
        self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath;
    }
}
@end

@implementation CLDBentoQuickLinksBar
- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items onTap:(void (^)(NSInteger))onTap {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        UIStackView *row = [UIStackView new];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 8;
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [row.topAnchor constraintEqualToAnchor:self.topAnchor],
            [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [self.heightAnchor constraintEqualToConstant:40],
        ]];

        for (NSUInteger i = 0; i < items.count; i++) {
            NSDictionary *it = items[i];
            BOOL primary = [it[@"primary"] boolValue];
            CLDBentoPillButton *b = [CLDBentoPillButton new];
            b.layer.cornerRadius = 20;
            b.layer.cornerCurve = kCACornerCurveContinuous;
            b.layer.borderWidth = 1.0;

            if (nothing) {
                b.backgroundColor = primary ? t.textPrimary : t.surface;
                b.layer.borderColor = (primary ? t.textPrimary : t.hairline).CGColor;
            } else if (glass) {
                b.backgroundColor = primary ? [t.accentBright colorWithAlphaComponent:0.88] : [UIColor colorWithWhite:1 alpha:0.10];
                b.layer.borderColor = [UIColor colorWithWhite:1 alpha:(primary ? 0.40 : 0.18)].CGColor;
            } else if (primary) {
                b.backgroundColor = t.accentPillBg ?: t.accentBright;
                b.layer.borderColor = [t.accentBright colorWithAlphaComponent:0.70].CGColor;
                b.layer.shadowColor = t.accentBright.CGColor;
                b.layer.shadowOpacity = 0.26;
                b.layer.shadowRadius = 10;
                b.layer.shadowOffset = CGSizeMake(0, 3);
            } else {
                UIColor *base = i == 0
                    ? CLDBentoMix(t.surface, t.accentBright, 0.14)
                    : CLDBentoMix(t.surface, CLDBentoShiftHue(t.accentBright, 0.08, 0.9, 0.95), 0.16);
                b.backgroundColor = base;
                b.layer.borderColor = [t.accentBright colorWithAlphaComponent:0.22].CGColor;
            }

            UIStackView *inner = [UIStackView new];
            inner.axis = UILayoutConstraintAxisHorizontal;
            inner.alignment = UIStackViewAlignmentCenter;
            inner.spacing = 5;
            inner.userInteractionEnabled = NO;
            inner.translatesAutoresizingMaskIntoConstraints = NO;

            NSString *sym = it[@"symbol"];
            UIColor *fg = nothing
                ? (primary ? t.bg : t.textPrimary)
                : (glass && primary ? UIColor.whiteColor : (primary ? (t.accentPillFg ?: t.bg) : t.textPrimary));
            if (sym.length) {
                UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:sym
                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12.5 weight:UIImageSymbolWeightBold]]];
                iv.tintColor = (nothing || primary) ? fg : t.accentBright;
                iv.contentMode = UIViewContentModeScaleAspectFit;
                [inner addArrangedSubview:iv];
            }
            UILabel *lbl = [UILabel new];
            lbl.text = it[@"title"] ?: @"";
            lbl.font = [t displayFontOfSize:13.5 weight:UIFontWeightBold];
            lbl.textColor = fg;
            lbl.adjustsFontSizeToFitWidth = YES;
            lbl.minimumScaleFactor = 0.78;
            [inner addArrangedSubview:lbl];

            [b addSubview:inner];
            [NSLayoutConstraint activateConstraints:@[
                [inner.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
                [inner.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
                [inner.leadingAnchor constraintGreaterThanOrEqualToAnchor:b.leadingAnchor constant:8],
                [inner.trailingAnchor constraintLessThanOrEqualToAnchor:b.trailingAnchor constant:-8],
            ]];

            b.isAccessibilityElement = YES;
            b.accessibilityLabel = it[@"title"] ?: @"";
            b.accessibilityTraits = UIAccessibilityTraitButton;

            NSInteger idx = (NSInteger)i;
            __block CFTimeInterval lastTap = 0;
            [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
                CFTimeInterval now = CACurrentMediaTime();
                if (now - lastTap < 0.28) return;
                lastTap = now;
                [[UISelectionFeedbackGenerator new] selectionChanged];
                if (onTap) onTap(idx);
            }] forControlEvents:UIControlEventTouchUpInside];
            [row addArrangedSubview:b];
        }
    }
    return self;
}
@end

#pragma mark - CLDBentoToggleTile

@implementation CLDBentoToggleTile {
    UIView *_bgClip;
    CAGradientLayer *_bgGrad;
    CAShapeLayer *_scallopBg;
    UIImageView *_watermark;
    CLDBentoKonataWaveView *_waveView;
    CLDSealToggle *_toggle;
    UILabel *_titleLabel;
    UILabel *_subLabel;
    UIImageView *_detailChevron;
    CGRect _lastBounds;
    CFTimeInterval _lastCardTapAt;
}

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
              watermarkSymbol:(NSString *)symbol
                           on:(BOOL)on
                   konataWave:(BOOL)konataWave
              compactTrailing:(BOOL)compact {
    if ((self = [super initWithFrame:CGRectZero])) {
        _on = on;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 24;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.1;

        _bgClip = [UIView new];
        _bgClip.userInteractionEnabled = NO;
        _bgClip.clipsToBounds = YES;
        _bgClip.layer.cornerRadius = 24;
        _bgClip.layer.cornerCurve = kCACornerCurveContinuous;
        _bgClip.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_bgClip];

        _bgGrad = [CAGradientLayer layer];
        _bgGrad.name = @"cld.bentoTileGrad";
        _bgGrad.startPoint = CGPointMake(0.0, 0.0);
        _bgGrad.endPoint = CGPointMake(1.0, 1.0);
        [_bgClip.layer addSublayer:_bgGrad];

        if (konataWave) {
            _waveView = [[CLDBentoKonataWaveView alloc] initWithWide:NO brightBackdrop:on];
            _waveView.translatesAutoresizingMaskIntoConstraints = NO;
            [_bgClip addSubview:_waveView];
            [NSLayoutConstraint activateConstraints:@[
                [_waveView.topAnchor constraintEqualToAnchor:_bgClip.topAnchor],
                [_waveView.bottomAnchor constraintEqualToAnchor:_bgClip.bottomAnchor],
                [_waveView.leadingAnchor constraintEqualToAnchor:_bgClip.leadingAnchor],
                [_waveView.trailingAnchor constraintEqualToAnchor:_bgClip.trailingAnchor],
            ]];
        } else {
            _scallopBg = [CAShapeLayer layer];
            _scallopBg.fillColor = UIColor.clearColor.CGColor;
            _scallopBg.lineWidth = 1.6;
            [_bgClip.layer addSublayer:_scallopBg];

            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:64 weight:UIImageSymbolWeightBold];
            _watermark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(symbol ?: @"sparkles") withConfiguration:cfg]];
            _watermark.contentMode = UIViewContentModeScaleAspectFit;
            _watermark.userInteractionEnabled = NO;
            _watermark.transform = CGAffineTransformMakeRotation(-0.14);
            [_bgClip addSubview:_watermark];
        }

        _toggle = [CLDSealToggle new];
        _toggle.on = on;
        _toggle.translatesAutoresizingMaskIntoConstraints = NO;
        [_toggle addTarget:self action:@selector(switchFlipped) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_toggle];

        CLDTheme *t = CLDTheme.shared;
        _titleLabel = [UILabel new];
        _titleLabel.text = title;
        _titleLabel.font = [t displayFontOfSize:(compact ? 15 : 15.5) weight:UIFontWeightBold];
        _titleLabel.numberOfLines = 2;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.80;
        _titleLabel.userInteractionEnabled = NO;
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLabel];

        _subLabel = [UILabel new];
        _subLabel.text = subtitle;
        _subLabel.font = [t bodyFontOfSize:11.5 weight:UIFontWeightMedium];
        _subLabel.numberOfLines = 1;
        _subLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _subLabel.userInteractionEnabled = NO;
        _subLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_subLabel];

        _detailChevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:10.5 weight:UIImageSymbolWeightBold]]];
        _detailChevron.contentMode = UIViewContentModeScaleAspectFit;
        _detailChevron.userInteractionEnabled = NO;
        _detailChevron.hidden = YES;
        _detailChevron.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_detailChevron];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:(compact ? 104 : 118)],
            [_bgClip.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_bgClip.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_bgClip.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_bgClip.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],

            [_toggle.topAnchor constraintEqualToAnchor:self.topAnchor constant:12],
            compact
                ? [_toggle.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12]
                : [_toggle.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
            [_toggle.widthAnchor constraintEqualToConstant:52],
            [_toggle.heightAnchor constraintEqualToConstant:32],

            [_detailChevron.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
            [_detailChevron.centerYAnchor constraintEqualToAnchor:_subLabel.centerYAnchor],
            [_detailChevron.widthAnchor constraintEqualToConstant:9],
            [_detailChevron.heightAnchor constraintEqualToConstant:11],

            [_subLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [_subLabel.trailingAnchor constraintEqualToAnchor:_detailChevron.leadingAnchor constant:-6],
            [_subLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-12],

            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
            [_titleLabel.bottomAnchor constraintEqualToAnchor:_subLabel.topAnchor constant:-2],
        ]];

        [self addTarget:self action:@selector(cardTapped) forControlEvents:UIControlEventTouchUpInside];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self paintState:on animated:NO];
    }
    return self;
}

- (void)setOnTapCard:(void (^)(void))onTapCard {
    _onTapCard = [onTapCard copy];
    _detailChevron.hidden = (_onTapCard == nil);
    self.accessibilityHint = _onTapCard ? CLDL(@"Нажмите для подробных настроек") : nil;
}

- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.96);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.width < 10) return;
    if (!CGRectEqualToRect(_lastBounds, self.bounds)) {
        _lastBounds = self.bounds;
        CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _bgGrad.frame = _bgClip.bounds;
        if (_scallopBg) {
            CGRect sr = CGRectMake(W - 96, H - 90, 118, 118);
            _scallopBg.frame = _bgClip.bounds;
            _scallopBg.path = [CLDShapes sparkPathInRect:sr lobes:12 amplitude:0.06].CGPath;
        }
        [CATransaction commit];
        if (_watermark) {
            _watermark.bounds = CGRectMake(0, 0, 74, 74);
            _watermark.center = CGPointMake(W - 30, H - 30);
        }
        self.layer.shadowPath = (self.layer.shadowOpacity > 0.01)
            ? [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath
            : nil;
    }
    CLDNewYearApplySnowCap(self, 24, 6.0, CLDNewYearEnabled());
}

- (void)updateSubtitle:(NSString *)subtitle {
    _subLabel.text = subtitle;
    self.accessibilityValue = [NSString stringWithFormat:@"%@ · %@", _on ? CLDL(@"Включено") : CLDL(@"Выключено"), subtitle ?: @""];
}

- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    [_toggle setOn:on animated:animated];
    [self paintState:on animated:animated];
}

- (void)paintState:(BOOL)on animated:(BOOL)animated {
    CLDTheme *t = CLDTheme.shared;
    BOOL ny = (t.design == CLDDesignNewYear);
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL glass = (t.design == CLDDesignGlass);
    UIColor *fgTitle = on ? (t.accentPillFg ?: t.bg) : t.textPrimary;
    UIColor *fgSub   = on ? [(t.accentPillFg ?: t.bg) colorWithAlphaComponent:0.74] : t.textMuted;

    UIColor *cTop, *cBot, *borderC, *wmC;
    if (nothing) {
        cTop = on ? CLDBentoMix(t.surface, t.textPrimary, 0.12) : t.surface;
        cBot = on ? CLDBentoMix(t.surface, t.textPrimary, 0.06) : t.surface;
        fgTitle = t.textPrimary;
        fgSub = on ? [t.textPrimary colorWithAlphaComponent:0.78] : t.textMuted;
        borderC = on ? [t.textPrimary colorWithAlphaComponent:0.55] : t.hairline;
        wmC = [t.textPrimary colorWithAlphaComponent:(on ? 0.14 : 0.08)];
    } else if (glass) {
        cTop = on ? [t.accentBright colorWithAlphaComponent:0.32] : [UIColor colorWithWhite:1 alpha:0.09];
        cBot = on ? [t.accentBright colorWithAlphaComponent:0.18] : [UIColor colorWithWhite:1 alpha:0.05];
        fgTitle = t.textPrimary;
        fgSub = on ? [t.textPrimary colorWithAlphaComponent:0.80] : t.textMuted;
        borderC = on ? [t.accentBright colorWithAlphaComponent:0.65] : [UIColor colorWithWhite:1 alpha:0.18];
        wmC = [t.textPrimary colorWithAlphaComponent:(on ? 0.16 : 0.09)];
    } else if (on) {
        if (ny) {
            CLDNewYearPalette pal = CLDNewYearCurrentPalette();
            cTop = CLDBentoMix([CLDTheme colorFromHex:pal.surface2], [CLDTheme colorFromHex:pal.accent], 0.34);
            cBot = CLDBentoMix([CLDTheme colorFromHex:pal.surface],  [CLDTheme colorFromHex:pal.secondary], 0.32);
            fgTitle = t.textPrimary;
            fgSub = [t.textPrimary colorWithAlphaComponent:0.76];
            borderC = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.65];
            wmC = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.20];
        } else {
            cTop = t.accentPillBg ?: t.accentBright;
            cBot = CLDBentoMix(t.accentPillBg ?: t.accentBright, t.accentBright, 0.42);
            borderC = [t.accentBright colorWithAlphaComponent:0.70];
            wmC = [(t.accentPillFg ?: t.bg) colorWithAlphaComponent:0.15];
        }
    } else {
        cTop = t.surface2 ?: t.surface;
        cBot = CLDBentoMix(t.surface, t.bg, 0.25);
        borderC = [t.accentBright colorWithAlphaComponent:0.16];
        wmC = [t.textPrimary colorWithAlphaComponent:0.11];
    }

    BOOL wantShadow = on && !nothing;
    void (^apply)(void) = ^{
        self->_bgGrad.colors = @[(id)cTop.CGColor, (id)cBot.CGColor];
        self.layer.borderColor = borderC.CGColor;
        self.layer.shadowColor = wantShadow ? t.accentBright.CGColor : UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = wantShadow ? 0.24 : 0.0;
        self.layer.shadowRadius = 14;
        self.layer.shadowOffset = CGSizeMake(0, 6);
        self.layer.shadowPath = (wantShadow && self.bounds.size.width > 10)
            ? [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath
            : nil;
        self->_titleLabel.textColor = fgTitle;
        self->_subLabel.textColor = fgSub;
        self->_detailChevron.tintColor = [fgSub colorWithAlphaComponent:0.75];
        self->_watermark.tintColor = wmC;
        self->_scallopBg.strokeColor = [wmC colorWithAlphaComponent:on ? 0.22 : 0.14].CGColor;
        self->_waveView.brightBackdrop = on && !ny && !nothing && !glass;
    };
    self.accessibilityLabel = _titleLabel.text ?: @"";
    self.accessibilityValue = [NSString stringWithFormat:@"%@ · %@", on ? CLDL(@"Включено") : CLDL(@"Выключено"), _subLabel.text ?: @""];

    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.32 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:apply completion:nil];
        if (_watermark) {
            [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.58 initialSpringVelocity:0.65
                                options:UIViewAnimationOptionBeginFromCurrentState animations:^{
                self->_watermark.transform = CGAffineTransformScale(CGAffineTransformMakeRotation(on ? -0.05 : -0.14), on ? 1.09 : 1.0, on ? 1.09 : 1.0);
            } completion:nil];
        }
    } else {
        apply();
    }
}

- (void)switchFlipped {
    _on = _toggle.isOn;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self paintState:_on animated:YES];
    if (self.onToggle) self.onToggle(_on);
}

- (void)cardTapped {
    if (self.onTapCard) {
        CFTimeInterval now = CACurrentMediaTime();
        if (now - _lastCardTapAt < 0.28) return;
        _lastCardTapAt = now;
        [[UISelectionFeedbackGenerator new] selectionChanged];
        self.onTapCard();
    } else {
        [_toggle setOn:!_toggle.isOn animated:YES];
        [self switchFlipped];
    }
}
@end

#pragma mark - CLDBentoAppearanceCard

@interface CLDBentoScallopButton : UIControl
@end
@implementation CLDBentoScallopButton {
    CAShapeLayer *_ring;
    CGRect _lastBounds;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _ring = [CAShapeLayer layer];
        _ring.lineWidth = 1.6;
        [self.layer insertSublayer:_ring atIndex:0];
    }
    return self;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.90);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGRectEqualToRect(_lastBounds, self.bounds) || self.bounds.size.width < 4) return;
    _lastBounds = self.bounds;
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    _ring.frame = self.bounds;
    _ring.path = [CLDShapes sparkPathInRect:CGRectInset(self.bounds, 1.5, 1.5) lobes:10 amplitude:0.075].CGPath;
    _ring.fillColor = (nothing ? [t.textPrimary colorWithAlphaComponent:0.08] : [t.accentBright colorWithAlphaComponent:0.14]).CGColor;
    _ring.strokeColor = (nothing ? [t.textPrimary colorWithAlphaComponent:0.42] : [t.accentBright colorWithAlphaComponent:0.52]).CGColor;
}
@end

@interface CLDBentoSwatchOrb : UIControl
@property (nonatomic, assign) BOOL chosen;
@property (nonatomic, strong) UIColor *c1;
@property (nonatomic, strong) UIColor *c2;
@end

@implementation CLDBentoSwatchOrb {
    CAGradientLayer *_grad;
    CAShapeLayer *_ring;
    CGRect _lastBounds;
}
- (instancetype)initWithColor1:(UIColor *)c1 color2:(UIColor *)c2 chosen:(BOOL)chosen {
    if ((self = [super initWithFrame:CGRectZero])) {
        _c1 = c1; _c2 = c2; _chosen = chosen;
        _grad = [CAGradientLayer layer];
        _grad.startPoint = CGPointMake(0.15, 0.05);
        _grad.endPoint = CGPointMake(0.85, 0.95);
        _grad.colors = @[(id)c1.CGColor, (id)c2.CGColor];
        [self.layer addSublayer:_grad];

        _ring = [CAShapeLayer layer];
        _ring.fillColor = UIColor.clearColor.CGColor;
        _ring.lineWidth = 2.0;
        [self.layer addSublayer:_ring];
    }
    return self;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.86);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGRectEqualToRect(_lastBounds, self.bounds) || self.bounds.size.width < 4) return;
    _lastBounds = self.bounds;
    CLDTheme *t = CLDTheme.shared;
    CGFloat pad = _chosen ? 4.5 : 1.5;
    CGRect inner = CGRectInset(self.bounds, pad, pad);
    _grad.frame = inner;
    _grad.cornerRadius = inner.size.width / 2;
    _ring.frame = self.bounds;
    _ring.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.bounds, 1.0, 1.0)].CGPath;
    _ring.strokeColor = _chosen ? t.textPrimary.CGColor : UIColor.clearColor.CGColor;
}
@end

@implementation CLDBentoAppearanceCard {
    NSArray<NSLayoutConstraint *> *_orbSizeConstraints;
    CGFloat _lastWidth;
}
- (instancetype)initWithSelectedAccentIndex:(NSInteger)accentIdx
                             selectedDesign:(NSInteger)designIdx
                                 onTapFonts:(void (^)(void))onTapFonts
                              onTapSettings:(void (^)(void))onTapSettings
                               onPickAccent:(void (^)(NSInteger))onPickAccent
                               onPickDesign:(void (^)(NSInteger))onPickDesign {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        self.backgroundColor = glass ? [UIColor colorWithWhite:1 alpha:0.08] : t.surface;
        self.layer.cornerRadius = 26;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.1;
        self.layer.borderColor = (nothing ? t.hairline : (glass ? [UIColor colorWithWhite:1 alpha:0.20] : [t.accentBright colorWithAlphaComponent:0.22])).CGColor;

        // Top row: scalloped Aa button + title + gear button
        CLDBentoScallopButton *aaBtn = [CLDBentoScallopButton new];
        aaBtn.translatesAutoresizingMaskIntoConstraints = NO;
        aaBtn.isAccessibilityElement = YES;
        aaBtn.accessibilityLabel = CLDL(@"Шрифт");
        aaBtn.accessibilityTraits = UIAccessibilityTraitButton;
        UILabel *aaLbl = [UILabel new];
        aaLbl.text = @"Aa";
        aaLbl.font = [t displayFontOfSize:18 weight:UIFontWeightBold];
        aaLbl.textColor = t.textPrimary;
        aaLbl.userInteractionEnabled = NO;
        aaLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [aaBtn addSubview:aaLbl];
        [NSLayoutConstraint activateConstraints:@[
            [aaLbl.centerXAnchor constraintEqualToAnchor:aaBtn.centerXAnchor],
            [aaLbl.centerYAnchor constraintEqualToAnchor:aaBtn.centerYAnchor],
        ]];
        [aaBtn addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            [[UISelectionFeedbackGenerator new] selectionChanged];
            if (onTapFonts) onTapFonts();
        }] forControlEvents:UIControlEventTouchUpInside];

        UILabel *title = [UILabel new];
        title.text = CLDL(@"Оформление");
        title.font = [t displayFontOfSize:18 weight:UIFontWeightBold];
        title.textColor = t.textPrimary;
        title.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *sub = [UILabel new];
        sub.text = CLDL(@"Акцент, стиль и шрифты");
        sub.font = [t bodyFontOfSize:12 weight:UIFontWeightRegular];
        sub.textColor = t.textMuted;
        sub.translatesAutoresizingMaskIntoConstraints = NO;

        UIButton *gear = [UIButton buttonWithType:UIButtonTypeSystem];
        gear.translatesAutoresizingMaskIntoConstraints = NO;
        [gear setImage:[UIImage systemImageNamed:@"gearshape.fill"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
        gear.tintColor = nothing ? t.textPrimary : t.accentBright;
        gear.backgroundColor = nothing ? [t.textPrimary colorWithAlphaComponent:0.08] : [t.accentBright colorWithAlphaComponent:0.15];
        gear.layer.cornerRadius = 19;
        gear.layer.cornerCurve = kCACornerCurveContinuous;
        gear.accessibilityLabel = CLDL(@"Настройки оформления");
        [gear addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            [[UISelectionFeedbackGenerator new] selectionChanged];
            if (onTapSettings) onTapSettings();
        }] forControlEvents:UIControlEventTouchUpInside];

        // Dual-tone gradient accent palette capsule (matches kAccentOrder: 0 Green, 1 Purple, 2 Blue, 3 Amber, 4 Cloud, 6 Custom)
        UIView *swatchPill = [UIView new];
        swatchPill.translatesAutoresizingMaskIntoConstraints = NO;
        swatchPill.backgroundColor = glass ? [UIColor colorWithWhite:1 alpha:0.06] : [(t.surface2 ?: t.bg) colorWithAlphaComponent:0.72];
        swatchPill.layer.cornerRadius = 23;
        swatchPill.layer.cornerCurve = kCACornerCurveContinuous;
        swatchPill.layer.borderWidth = 1.0;
        swatchPill.layer.borderColor = (nothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.26]).CGColor;

        UIStackView *swatches = [UIStackView new];
        swatches.axis = UILayoutConstraintAxisHorizontal;
        swatches.distribution = UIStackViewDistributionEqualSpacing;
        swatches.alignment = UIStackViewAlignmentCenter;
        swatches.translatesAutoresizingMaskIntoConstraints = NO;
        [swatchPill addSubview:swatches];
        [NSLayoutConstraint activateConstraints:@[
            [swatches.topAnchor constraintEqualToAnchor:swatchPill.topAnchor constant:5],
            [swatches.bottomAnchor constraintEqualToAnchor:swatchPill.bottomAnchor constant:-5],
            [swatches.leadingAnchor constraintEqualToAnchor:swatchPill.leadingAnchor constant:10],
            [swatches.trailingAnchor constraintEqualToAnchor:swatchPill.trailingAnchor constant:-10],
        ]];

        // Pairs (accentOrderRow, hex1, hex2): Cloud (MeowTok), Purple, Blue, Green, Amber, Custom
        const NSInteger orbRows[] = { 4, 1, 2, 0, 3, 6 };
        const uint32_t orbC1[]    = { 0x8B5CF6, 0xF472B6, 0x60A5FA, 0x34D399, 0xFBBF24, 0xEC4899 };
        const uint32_t orbC2[]    = { 0xDDD6FE, 0xC084FC, 0xBAE6FD, 0xA7F3D0, 0xFDE68A, 0x38BDF8 };
        NSArray<NSString *> *orbNames = @[CLDL(@"Облако"), CLDL(@"Фиолетовый"), CLDL(@"Синий"), CLDL(@"Зелёный"), CLDL(@"Янтарный"), CLDL(@"Свой цвет")];
        NSMutableArray<NSLayoutConstraint *> *orbSizes = [NSMutableArray arrayWithCapacity:12];
        for (int i = 0; i < 6; i++) {
            NSInteger row = orbRows[i];
            BOOL chosen = (accentIdx == row);
            CLDBentoSwatchOrb *orb = [[CLDBentoSwatchOrb alloc] initWithColor1:[CLDTheme colorFromHex:orbC1[i]]
                                                                        color2:[CLDTheme colorFromHex:orbC2[i]]
                                                                        chosen:chosen];
            orb.translatesAutoresizingMaskIntoConstraints = NO;
            orb.isAccessibilityElement = YES;
            orb.accessibilityLabel = orbNames[(NSUInteger)i];
            orb.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
            NSLayoutConstraint *wc = [orb.widthAnchor constraintEqualToConstant:36];
            NSLayoutConstraint *hc = [orb.heightAnchor constraintEqualToConstant:36];
            wc.active = YES; hc.active = YES;
            [orbSizes addObject:wc]; [orbSizes addObject:hc];
            if (row == 6) {
                UIImageView *plus = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"eyedropper"
                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold]]];
                plus.tintColor = UIColor.whiteColor;
                plus.userInteractionEnabled = NO;
                plus.translatesAutoresizingMaskIntoConstraints = NO;
                [orb addSubview:plus];
                [NSLayoutConstraint activateConstraints:@[
                    [plus.centerXAnchor constraintEqualToAnchor:orb.centerXAnchor],
                    [plus.centerYAnchor constraintEqualToAnchor:orb.centerYAnchor],
                ]];
            }
            [orb addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
                [[UISelectionFeedbackGenerator new] selectionChanged];
                if (onPickAccent) onPickAccent(row);
            }] forControlEvents:UIControlEventTouchUpInside];
            [swatches addArrangedSubview:orb];
        }
        _orbSizeConstraints = orbSizes;

        // Bottom row: expressive sliding segmented control for Design Systems
        CLDSegments *seg = [[CLDSegments alloc] initWithLabels:@[@"Material 3", @"Glass", @"NOTHING", @"❄️"] chosen:designIdx];
        seg.translatesAutoresizingMaskIntoConstraints = NO;
        seg.onPick = ^(NSInteger i) { if (onPickDesign) onPickDesign(i); };

        for (UIView *v in @[aaBtn, title, sub, gear, swatchPill, seg]) [self addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [aaBtn.topAnchor constraintEqualToAnchor:self.topAnchor constant:16],
            [aaBtn.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [aaBtn.widthAnchor constraintEqualToConstant:46],
            [aaBtn.heightAnchor constraintEqualToConstant:46],

            [gear.centerYAnchor constraintEqualToAnchor:aaBtn.centerYAnchor],
            [gear.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            [gear.widthAnchor constraintEqualToConstant:38],
            [gear.heightAnchor constraintEqualToConstant:38],

            [title.leadingAnchor constraintEqualToAnchor:aaBtn.trailingAnchor constant:12],
            [title.trailingAnchor constraintLessThanOrEqualToAnchor:gear.leadingAnchor constant:-10],
            [title.topAnchor constraintEqualToAnchor:aaBtn.topAnchor constant:3],

            [sub.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
            [sub.trailingAnchor constraintLessThanOrEqualToAnchor:gear.leadingAnchor constant:-10],
            [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:1],

            [swatchPill.topAnchor constraintEqualToAnchor:aaBtn.bottomAnchor constant:14],
            [swatchPill.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [swatchPill.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [swatchPill.heightAnchor constraintEqualToConstant:46],

            [seg.topAnchor constraintEqualToAnchor:swatchPill.bottomAnchor constant:12],
            [seg.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [seg.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [seg.heightAnchor constraintEqualToConstant:42],
            [seg.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14],
        ]];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    if (W > 40 && fabs(W - _lastWidth) > 1.0) {
        _lastWidth = W;
        // Adapt swatch orb diameter smoothly for compact 320..355 pt widths so 6 orbs always have generous breathing room.
        CGFloat avail = W - 48.0;
        CGFloat sz = MIN(36.0, MAX(30.0, floor((avail - 30.0) / 6.0)));
        for (NSLayoutConstraint *c in _orbSizeConstraints) c.constant = sz;
    }
    CLDNewYearApplySnowCap(self, 26, 7.0, CLDNewYearEnabled());
}
@end

#pragma mark - CLDBentoSectionCard

@implementation CLDBentoSectionCard {
    UIView *_bgClip;
    CAGradientLayer *_bgGrad;
    CAShapeLayer *_scallopRing;
    UIImageView *_watermark;
    CLDBentoKonataWaveView *_waveView;
    UILabel *_titleLabel;
    UILabel *_subLabel;
    CLDBentoTone _tone;
    BOOL _alignBottom;
    CGRect _lastBounds;
}

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
              watermarkSymbol:(NSString *)symbol
                         tone:(CLDBentoTone)tone
                 scallopBadge:(BOOL)scallopBadge
                   konataWave:(BOOL)konataWave
                  alignBottom:(BOOL)alignBottom {
    if ((self = [super initWithFrame:CGRectZero])) {
        _tone = tone;
        _alignBottom = alignBottom;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 26;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.05;

        _bgClip = [UIView new];
        _bgClip.userInteractionEnabled = NO;
        _bgClip.clipsToBounds = YES;
        _bgClip.layer.cornerRadius = 26;
        _bgClip.layer.cornerCurve = kCACornerCurveContinuous;
        _bgClip.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_bgClip];

        _bgGrad = [CAGradientLayer layer];
        _bgGrad.name = @"cld.bentoSecGrad";
        _bgGrad.startPoint = CGPointMake(0.0, 0.0);
        _bgGrad.endPoint = CGPointMake(1.0, 1.0);
        [_bgClip.layer addSublayer:_bgGrad];

        CLDTheme *t = CLDTheme.shared;
        BOOL ny = (t.design == CLDDesignNewYear);
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        UIColor *c1, *c2, *fg, *subFg, *borderC, *wmC;
        if (nothing) {
            BOOL hi = (tone == CLDBentoToneBrightAccent || tone == CLDBentoTonePastelBanner);
            c1 = hi ? CLDBentoMix(t.surface, t.textPrimary, 0.11) : t.surface;
            c2 = hi ? CLDBentoMix(t.surface, t.textPrimary, 0.05) : t.surface;
            fg = t.textPrimary;
            subFg = [t.textPrimary colorWithAlphaComponent:0.68];
            borderC = hi ? [t.textPrimary colorWithAlphaComponent:0.38] : t.hairline;
            wmC = [t.textPrimary colorWithAlphaComponent:(hi ? 0.14 : 0.09)];
        } else if (glass) {
            BOOL hi = (tone == CLDBentoToneBrightAccent || tone == CLDBentoTonePastelBanner);
            c1 = hi ? [t.accentBright colorWithAlphaComponent:0.28] : [UIColor colorWithWhite:1 alpha:0.09];
            c2 = hi ? [t.accentBright colorWithAlphaComponent:0.15] : [UIColor colorWithWhite:1 alpha:0.05];
            fg = t.textPrimary;
            subFg = [t.textPrimary colorWithAlphaComponent:0.74];
            borderC = hi ? [t.accentBright colorWithAlphaComponent:0.50] : [UIColor colorWithWhite:1 alpha:0.18];
            wmC = [t.textPrimary colorWithAlphaComponent:(hi ? 0.16 : 0.10)];
        } else switch (tone) {
            case CLDBentoToneDeepAccent:
                c1 = CLDBentoMix(t.bg, t.accentBright, 0.28);
                c2 = CLDBentoMix(t.surface, t.accentBright, 0.16);
                fg = t.textPrimary;
                subFg = [t.textPrimary colorWithAlphaComponent:0.72];
                borderC = [t.accentBright colorWithAlphaComponent:0.30];
                wmC = [t.accentPillBg ?: t.accentBright colorWithAlphaComponent:0.26];
                break;
            case CLDBentoToneBrightAccent:
                if (ny) {
                    CLDNewYearPalette pal = CLDNewYearCurrentPalette();
                    c1 = CLDBentoMix([CLDTheme colorFromHex:pal.surface2], [CLDTheme colorFromHex:pal.accent], 0.34);
                    c2 = CLDBentoMix([CLDTheme colorFromHex:pal.surface], [CLDTheme colorFromHex:pal.accent], 0.18);
                    fg = t.textPrimary;
                    subFg = [t.textPrimary colorWithAlphaComponent:0.76];
                    borderC = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.55];
                    wmC = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.22];
                } else {
                    c1 = t.accentPillBg ?: t.accentBright;
                    c2 = CLDBentoMix(t.accentPillBg ?: t.accentBright, t.accentBright, 0.35);
                    fg = t.accentPillFg ?: t.bg;
                    subFg = [(t.accentPillFg ?: t.bg) colorWithAlphaComponent:0.74];
                    borderC = [t.accentBright colorWithAlphaComponent:0.60];
                    wmC = [(t.accentPillFg ?: t.bg) colorWithAlphaComponent:0.14];
                }
                break;
            case CLDBentoToneSecondary: {
                UIColor *sec = CLDBentoShiftHue(t.accentBright, 0.11, 0.85, 0.72);
                c1 = CLDBentoMix(t.surface, sec, 0.40);
                c2 = CLDBentoMix(t.bg, sec, 0.28);
                fg = t.textPrimary;
                subFg = [t.textPrimary colorWithAlphaComponent:0.72];
                borderC = [sec colorWithAlphaComponent:0.36];
                wmC = [t.textPrimary colorWithAlphaComponent:0.18];
                break;
            }
            case CLDBentoTonePastelBanner: {
                UIColor *lav = CLDBentoShiftHue(t.accentBright, 0.06, 0.55, 0.96);
                if (ny) {
                    CLDNewYearPalette pal = CLDNewYearCurrentPalette();
                    c1 = CLDBentoMix([CLDTheme colorFromHex:pal.surface2], [CLDTheme colorFromHex:pal.secondary], 0.36);
                    c2 = CLDBentoMix([CLDTheme colorFromHex:pal.surface], [CLDTheme colorFromHex:pal.accent], 0.24);
                    fg = t.textPrimary;
                    subFg = [t.textPrimary colorWithAlphaComponent:0.76];
                    borderC = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.48];
                    wmC = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.20];
                } else {
                    c1 = CLDBentoMix(lav, UIColor.whiteColor, 0.14);
                    c2 = CLDBentoMix(t.accentPillBg ?: lav, lav, 0.55);
                    fg = t.accentPillFg ?: t.bg;
                    subFg = [(t.accentPillFg ?: t.bg) colorWithAlphaComponent:0.72];
                    borderC = [lav colorWithAlphaComponent:0.55];
                    wmC = [(t.accentPillFg ?: t.bg) colorWithAlphaComponent:0.15];
                }
                break;
            }
            case CLDBentoToneGold:
                c1 = CLDBentoMix(t.surface, [CLDTheme colorFromHex:0xF59E0B], 0.22);
                c2 = CLDBentoMix(t.bg, [CLDTheme colorFromHex:0xD97706], 0.14);
                fg = t.textPrimary;
                subFg = [t.textPrimary colorWithAlphaComponent:0.74];
                borderC = [[CLDTheme colorFromHex:0xFBBF24] colorWithAlphaComponent:0.50];
                wmC = [[CLDTheme colorFromHex:0xFBBF24] colorWithAlphaComponent:0.22];
                break;
            case CLDBentoToneDark:
            default:
                c1 = t.surface2 ?: t.surface;
                c2 = CLDBentoMix(t.surface, t.bg, 0.28);
                fg = t.textPrimary;
                subFg = t.textMuted;
                borderC = [t.accentBright colorWithAlphaComponent:0.18];
                wmC = [t.textPrimary colorWithAlphaComponent:0.13];
                break;
        }

        _bgGrad.colors = @[(id)c1.CGColor, (id)c2.CGColor];
        self.layer.borderColor = borderC.CGColor;

        if (konataWave) {
            _waveView = [[CLDBentoKonataWaveView alloc] initWithWide:YES brightBackdrop:(tone == CLDBentoTonePastelBanner && !ny && !nothing && !glass)];
            _waveView.translatesAutoresizingMaskIntoConstraints = NO;
            [_bgClip addSubview:_waveView];
            [NSLayoutConstraint activateConstraints:@[
                [_waveView.topAnchor constraintEqualToAnchor:_bgClip.topAnchor],
                [_waveView.bottomAnchor constraintEqualToAnchor:_bgClip.bottomAnchor],
                [_waveView.leadingAnchor constraintEqualToAnchor:_bgClip.leadingAnchor],
                [_waveView.trailingAnchor constraintEqualToAnchor:_bgClip.trailingAnchor],
            ]];
        } else {
            if (scallopBadge) {
                _scallopRing = [CAShapeLayer layer];
                _scallopRing.fillColor = UIColor.clearColor.CGColor;
                _scallopRing.strokeColor = [wmC colorWithAlphaComponent:0.28].CGColor;
                _scallopRing.lineWidth = 1.6;
                [_bgClip.layer addSublayer:_scallopRing];
            }
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:(alignBottom ? 82 : 64) weight:UIImageSymbolWeightBold];
            _watermark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(symbol ?: @"sparkles") withConfiguration:cfg]];
            _watermark.tintColor = wmC;
            _watermark.contentMode = UIViewContentModeScaleAspectFit;
            _watermark.userInteractionEnabled = NO;
            _watermark.transform = CGAffineTransformMakeRotation(tone == CLDBentoToneSecondary ? -0.16 : 0.08);
            [_bgClip addSubview:_watermark];
        }

        _titleLabel = [UILabel new];
        _titleLabel.text = title;
        _titleLabel.font = [t displayFontOfSize:(tone == CLDBentoTonePastelBanner ? 18 : 16.5) weight:UIFontWeightBold];
        _titleLabel.textColor = fg;
        _titleLabel.numberOfLines = 2;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.78;
        _titleLabel.userInteractionEnabled = NO;
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLabel];

        _subLabel = [UILabel new];
        _subLabel.text = subtitle;
        _subLabel.font = [t bodyFontOfSize:12 weight:UIFontWeightMedium];
        _subLabel.textColor = subFg;
        _subLabel.numberOfLines = 2;
        _subLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _subLabel.userInteractionEnabled = NO;
        _subLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_subLabel];

        CGFloat trailingPad = konataWave ? -110 : -14;
        NSMutableArray *cs = [@[
            [_bgClip.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_bgClip.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_bgClip.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_bgClip.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:trailingPad],
            [_subLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [_subLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:trailingPad],
        ] mutableCopy];

        if (subtitle.length) {
            if (alignBottom) {
                [cs addObjectsFromArray:@[
                    [_subLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-15],
                    [_titleLabel.bottomAnchor constraintEqualToAnchor:_subLabel.topAnchor constant:-3],
                ]];
            } else {
                [cs addObjectsFromArray:@[
                    [_titleLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-8],
                    [_subLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:2],
                ]];
            }
        } else {
            [cs addObject:[_titleLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-15]];
        }
        [NSLayoutConstraint activateConstraints:cs];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = title ?: @"";
        self.accessibilityHint = subtitle.length ? subtitle : nil;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        __weak typeof(self) ws = self;
        __block CFTimeInterval lastTap = 0;
        [self addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CFTimeInterval now = CACurrentMediaTime();
            if (now - lastTap < 0.28) return;
            lastTap = now;
            [[UISelectionFeedbackGenerator new] selectionChanged];
            typeof(self) ss = ws;
            if (ss && ss.onTap) ss.onTap();
        }] forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}

- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.96);
    if (_watermark && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:h ? 0.14 : 0.42 delay:0 usingSpringWithDamping:0.62 initialSpringVelocity:0.5
                            options:UIViewAnimationOptionBeginFromCurrentState animations:^{
            CGFloat ang = self->_tone == CLDBentoToneSecondary ? -0.16 : 0.08;
            self->_watermark.transform = CGAffineTransformScale(CGAffineTransformMakeRotation(h ? ang + 0.08 : ang), h ? 1.07 : 1.0, h ? 1.07 : 1.0);
        } completion:nil];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGRectEqualToRect(_lastBounds, self.bounds) || self.bounds.size.width < 10) return;
    _lastBounds = self.bounds;
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _bgGrad.frame = _bgClip.bounds;
    if (_scallopRing) {
        CGRect sr = _alignBottom ? CGRectMake(W - 96, -24, 132, 132) : CGRectMake(W - 84, H - 84, 108, 108);
        _scallopRing.frame = _bgClip.bounds;
        _scallopRing.path = [CLDShapes sparkPathInRect:sr lobes:12 amplitude:0.065].CGPath;
    }
    [CATransaction commit];
    if (_watermark) {
        if (_alignBottom && H > 140) {
            _watermark.bounds = CGRectMake(0, 0, 104, 104);
            _watermark.center = CGPointMake(W - 28, 40);
        } else {
            _watermark.bounds = CGRectMake(0, 0, 72, 72);
            _watermark.center = CGPointMake(W - 22, H - 24);
        }
    }
    CLDNewYearApplySnowCap(self, 26, 6.5, CLDNewYearEnabled());
}
@end

#pragma mark - CLDBentoFeedHeroCard

@implementation CLDBentoFeedHeroCard {
    UIView *_phone;
    CAGradientLayer *_ambientGlow;
    NSArray<UIView *> *_statusRows;
    NSArray<UIImageView *> *_statusIcons;
    NSArray<UILabel *> *_statusLabels;
    id _settingsObs;
    id _bgObs, _fgObs;
}

- (void)dealloc {
    if (_settingsObs) [NSNotificationCenter.defaultCenter removeObserver:_settingsObs];
    if (_bgObs) [NSNotificationCenter.defaultCenter removeObserver:_bgObs];
    if (_fgObs) [NSNotificationCenter.defaultCenter removeObserver:_fgObs];
}

- (instancetype)initWithAmbient:(BOOL)ambient hideAds:(BOOL)hideAds sponsorBlock:(BOOL)sponsor downloads:(BOOL)downloads {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        self.backgroundColor = (t.design == CLDDesignGlass) ? [UIColor colorWithWhite:1 alpha:0.08] : t.surface;
        self.layer.cornerRadius = 24;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.05;
        self.layer.borderColor = (nothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.22]).CGColor;

        // Left: animated mini TikTok preview phone (clipsToBounds = NO so Ambient outer shadow halo renders cleanly!)
        _phone = [UIView new];
        _phone.translatesAutoresizingMaskIntoConstraints = NO;
        _phone.backgroundColor = CLDBentoMix(t.bg, nothing ? t.textPrimary : t.accentBright, 0.14);
        _phone.layer.cornerRadius = 18;
        _phone.layer.cornerCurve = kCACornerCurveContinuous;
        _phone.layer.borderWidth = 1.2;
        _phone.layer.borderColor = (nothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.35]).CGColor;
        [self addSubview:_phone];

        _ambientGlow = [CAGradientLayer layer];
        _ambientGlow.cornerRadius = 18;
        _ambientGlow.cornerCurve = kCACornerCurveContinuous;
        _ambientGlow.masksToBounds = YES;
        _ambientGlow.colors = @[
            (id)[(nothing ? t.textPrimary : t.accentBright) colorWithAlphaComponent:0.50].CGColor,
            (id)[(nothing ? t.textMuted : CLDBentoShiftHue(t.accentBright, 0.10, 0.9, 0.9)) colorWithAlphaComponent:0.12].CGColor,
            (id)[(nothing ? t.textPrimary : t.accentBright) colorWithAlphaComponent:0.40].CGColor,
        ];
        _ambientGlow.startPoint = CGPointMake(0.1, 0.0);
        _ambientGlow.endPoint = CGPointMake(0.9, 1.0);
        [_phone.layer addSublayer:_ambientGlow];

        // Mini video bars & right-rail icons inside phone
        UIView *bar1 = [UIView new]; bar1.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.75]; bar1.layer.cornerRadius = 3; bar1.translatesAutoresizingMaskIntoConstraints = NO;
        UIView *bar2 = [UIView new]; bar2.backgroundColor = [t.accentPillBg ?: t.accentBright colorWithAlphaComponent:0.85]; bar2.layer.cornerRadius = 3; bar2.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageView *heart = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]]];
        heart.tintColor = t.accentBright; heart.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageView *comm = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"bubble.right.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]]];
        comm.tintColor = [t.textPrimary colorWithAlphaComponent:0.8]; comm.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageView *share = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrowshape.turn.up.right.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]]];
        share.tintColor = [t.textPrimary colorWithAlphaComponent:0.8]; share.translatesAutoresizingMaskIntoConstraints = NO;
        for (UIView *v in @[bar1, bar2, heart, comm, share]) [_phone addSubview:v];

        // Right: 4 live reactive status pills
        UIStackView *list = [UIStackView new];
        list.axis = UILayoutConstraintAxisVertical;
        list.spacing = 7;
        list.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:list];

        NSArray<NSString *> *titles = @[
            CLDL(@"Ambient-подсветка"),
            CLDL(@"Без рекламы"),
            CLDL(@"SponsorBlock"),
            CLDL(@"Без водяного знака"),
        ];
        NSMutableArray *rows = [NSMutableArray array], *icons = [NSMutableArray array], *labels = [NSMutableArray array];
        for (NSString *ttl in titles) {
            UIView *pill = [UIView new];
            pill.layer.cornerRadius = 11;
            pill.layer.cornerCurve = kCACornerCurveContinuous;
            pill.translatesAutoresizingMaskIntoConstraints = NO;
            [pill.heightAnchor constraintEqualToConstant:24].active = YES;

            UIImageView *ic = [UIImageView new];
            ic.contentMode = UIViewContentModeScaleAspectFit;
            ic.translatesAutoresizingMaskIntoConstraints = NO;

            UILabel *lb = [UILabel new];
            lb.text = ttl;
            lb.font = [t displayFontOfSize:12.5 weight:UIFontWeightSemibold];
            lb.adjustsFontSizeToFitWidth = YES;
            lb.minimumScaleFactor = 0.8;
            lb.translatesAutoresizingMaskIntoConstraints = NO;

            [pill addSubview:ic]; [pill addSubview:lb];
            [NSLayoutConstraint activateConstraints:@[
                [ic.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:8],
                [ic.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
                [ic.widthAnchor constraintEqualToConstant:13],
                [ic.heightAnchor constraintEqualToConstant:13],
                [lb.leadingAnchor constraintEqualToAnchor:ic.trailingAnchor constant:6],
                [lb.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-8],
                [lb.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
            ]];
            [list addArrangedSubview:pill];
            [rows addObject:pill]; [icons addObject:ic]; [labels addObject:lb];
        }
        _statusRows = rows; _statusIcons = icons; _statusLabels = labels;

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:142],
            [_phone.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [_phone.topAnchor constraintEqualToAnchor:self.topAnchor constant:14],
            [_phone.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14],
            [_phone.widthAnchor constraintEqualToConstant:88],

            [share.trailingAnchor constraintEqualToAnchor:_phone.trailingAnchor constant:-8],
            [share.bottomAnchor constraintEqualToAnchor:_phone.bottomAnchor constant:-12],
            [comm.trailingAnchor constraintEqualToAnchor:share.trailingAnchor],
            [comm.bottomAnchor constraintEqualToAnchor:share.topAnchor constant:-8],
            [heart.trailingAnchor constraintEqualToAnchor:share.trailingAnchor],
            [heart.bottomAnchor constraintEqualToAnchor:comm.topAnchor constant:-8],

            [bar2.leadingAnchor constraintEqualToAnchor:_phone.leadingAnchor constant:8],
            [bar2.bottomAnchor constraintEqualToAnchor:_phone.bottomAnchor constant:-12],
            [bar2.widthAnchor constraintEqualToConstant:44],
            [bar2.heightAnchor constraintEqualToConstant:6],

            [bar1.leadingAnchor constraintEqualToAnchor:bar2.leadingAnchor],
            [bar1.bottomAnchor constraintEqualToAnchor:bar2.topAnchor constant:-5],
            [bar1.widthAnchor constraintEqualToConstant:30],
            [bar1.heightAnchor constraintEqualToConstant:5],

            [list.leadingAnchor constraintEqualToAnchor:_phone.trailingAnchor constant:14],
            [list.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [list.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        ]];

        [self updateAmbient:ambient hideAds:hideAds sponsorBlock:sponsor downloads:downloads];
        __weak typeof(self) ws = self;
        _settingsObs = [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification
                                                                       object:nil
                                                                        queue:NSOperationQueue.mainQueue
                                                                   usingBlock:^(__unused NSNotification *n) {
            CLDSettings *cs = CLDSettings.shared;
            [ws updateAmbient:[cs storedBoolForKey:@"video.ambient"]
                      hideAds:[cs storedBoolForKey:@"feature.hideAds"]
                 sponsorBlock:[cs storedBoolForKey:@"sponsor.skip"]
                    downloads:[cs storedBoolForKey:@"feature.downloads"]];
            [ws syncPulseAnimation];
        }];
        _bgObs = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            typeof(self) ss = ws;
            if (ss) [ss->_ambientGlow removeAnimationForKey:@"cld.pulse"];
        }];
        _fgObs = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            [ws syncPulseAnimation];
        }];
    }
    return self;
}

- (void)syncPulseAnimation {
    BOOL want = (self.window != nil) && !_ambientGlow.hidden && !CLDSettings.shared.perfMode &&
                (UIApplication.sharedApplication.applicationState != UIApplicationStateBackground);
    if (want) {
        if (![_ambientGlow animationForKey:@"cld.pulse"]) {
            CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
            pulse.fromValue = @0.55;
            pulse.toValue = @1.0;
            pulse.duration = 2.0;
            pulse.autoreverses = YES;
            pulse.repeatCount = HUGE_VALF;
            [_ambientGlow addAnimation:pulse forKey:@"cld.pulse"];
        }
    } else {
        [_ambientGlow removeAnimationForKey:@"cld.pulse"];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _ambientGlow.frame = _phone.bounds;
    [CATransaction commit];
    if (_phone.bounds.size.width > 4) {
        _phone.layer.shadowPath = (_phone.layer.shadowOpacity > 0.01)
            ? [UIBezierPath bezierPathWithRoundedRect:_phone.bounds cornerRadius:18].CGPath
            : nil;
    }
    CLDNewYearApplySnowCap(self, 24, 6.0, CLDNewYearEnabled());
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self syncPulseAnimation];
}

- (void)updateAmbient:(BOOL)ambient hideAds:(BOOL)hideAds sponsorBlock:(BOOL)sponsor downloads:(BOOL)downloads {
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    UIColor *activeTone = nothing ? t.textPrimary : t.accentBright;
    _ambientGlow.hidden = !ambient;
    _phone.layer.shadowColor = ambient ? activeTone.CGColor : UIColor.clearColor.CGColor;
    _phone.layer.shadowOpacity = ambient ? (nothing ? 0.25 : 0.50) : 0.0;
    _phone.layer.shadowRadius = 11;
    _phone.layer.shadowOffset = CGSizeZero;
    _phone.layer.shadowPath = (ambient && _phone.bounds.size.width > 4)
        ? [UIBezierPath bezierPathWithRoundedRect:_phone.bounds cornerRadius:18].CGPath
        : nil;

    BOOL states[4] = { ambient, hideAds, sponsor, downloads };
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold];
    for (int i = 0; i < 4; i++) {
        BOOL on = states[i];
        _statusRows[i].backgroundColor = on
            ? [activeTone colorWithAlphaComponent:(nothing ? 0.12 : 0.16)]
            : [(t.surface2 ?: t.bg) colorWithAlphaComponent:0.45];
        _statusIcons[i].image = [UIImage systemImageNamed:(on ? @"checkmark" : @"xmark") withConfiguration:cfg];
        _statusIcons[i].tintColor = on ? activeTone : [t.textMuted colorWithAlphaComponent:0.55];
        _statusLabels[i].textColor = on ? t.textPrimary : [t.textMuted colorWithAlphaComponent:0.65];
    }
}
@end

#pragma mark - CLDBentoActionCard

@implementation CLDBentoActionCard
- (instancetype)initWithSymbol:(NSString *)symbol title:(NSString *)title value:(NSString *)value {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        UIColor *tone = nothing ? t.textPrimary : t.accentBright;
        self.backgroundColor = (t.design == CLDDesignGlass) ? [UIColor colorWithWhite:1 alpha:0.08] : t.surface;
        self.layer.cornerRadius = 22;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.05;
        self.layer.borderColor = (nothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.20]).CGColor;

        UIView *icBox = [UIView new];
        icBox.translatesAutoresizingMaskIntoConstraints = NO;
        icBox.backgroundColor = [tone colorWithAlphaComponent:(nothing ? 0.10 : 0.16)];
        icBox.layer.cornerRadius = 12;
        icBox.layer.cornerCurve = kCACornerCurveContinuous;
        icBox.userInteractionEnabled = NO;

        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(symbol ?: @"circle")
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]]];
        iv.tintColor = tone;
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [icBox addSubview:iv];

        UILabel *ttl = [UILabel new];
        ttl.text = title;
        ttl.font = [t displayFontOfSize:15 weight:UIFontWeightBold];
        ttl.textColor = t.textPrimary;
        ttl.userInteractionEnabled = NO;
        ttl.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *val = [UILabel new];
        val.text = value;
        val.font = [t bodyFontOfSize:12.5 weight:UIFontWeightMedium];
        val.textColor = t.textMuted;
        val.userInteractionEnabled = NO;
        val.translatesAutoresizingMaskIntoConstraints = NO;

        for (UIView *v in @[icBox, ttl, val]) [self addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:68],
            [icBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:13],
            [icBox.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [icBox.widthAnchor constraintEqualToConstant:36],
            [icBox.heightAnchor constraintEqualToConstant:36],
            [iv.centerXAnchor constraintEqualToAnchor:icBox.centerXAnchor],
            [iv.centerYAnchor constraintEqualToAnchor:icBox.centerYAnchor],

            [ttl.leadingAnchor constraintEqualToAnchor:icBox.trailingAnchor constant:10],
            [ttl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],
            [ttl.bottomAnchor constraintEqualToAnchor:self.centerYAnchor constant:-1],

            [val.leadingAnchor constraintEqualToAnchor:ttl.leadingAnchor],
            [val.trailingAnchor constraintEqualToAnchor:ttl.trailingAnchor],
            [val.topAnchor constraintEqualToAnchor:self.centerYAnchor constant:2],
        ]];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = title ?: @"";
        self.accessibilityValue = value ?: @"";
        self.accessibilityTraits = UIAccessibilityTraitButton;

        __weak typeof(self) ws = self;
        __block CFTimeInterval lastTap = 0;
        [self addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CFTimeInterval now = CACurrentMediaTime();
            if (now - lastTap < 0.28) return;
            lastTap = now;
            [[UISelectionFeedbackGenerator new] selectionChanged];
            typeof(self) ss = ws;
            if (ss && ss.onTap) ss.onTap();
        }] forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}

- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.95);
}
@end

#pragma mark - CLDBentoMasterToggleCard

@implementation CLDBentoMasterToggleCard {
    UIView *_dot;
    UILabel *_titleLabel;
    UILabel *_subLabel;
    CLDSealToggle *_toggle;
    NSString *_titleOn;
    NSString *_titleOff;
    CGRect _lastShadowBounds;
}

- (instancetype)initWithTitleOn:(NSString *)titleOn
                       titleOff:(NSString *)titleOff
                       subtitle:(NSString *)subtitle
                             on:(BOOL)on {
    if ((self = [super initWithFrame:CGRectZero])) {
        _on = on;
        _titleOn = [titleOn copy] ?: CLDL(@"Включено");
        _titleOff = [titleOff copy] ?: CLDL(@"Выключено");
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 24;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.1;

        _dot = [UIView new];
        _dot.layer.cornerRadius = 5;
        _dot.userInteractionEnabled = NO;
        _dot.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_dot];

        CLDTheme *t = CLDTheme.shared;
        _titleLabel = [UILabel new];
        _titleLabel.font = [t displayFontOfSize:17.5 weight:UIFontWeightBold];
        _titleLabel.userInteractionEnabled = NO;
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLabel];

        if (subtitle.length) {
            _subLabel = [UILabel new];
            _subLabel.text = subtitle;
            _subLabel.font = [t bodyFontOfSize:12 weight:UIFontWeightMedium];
            _subLabel.numberOfLines = 1;
            _subLabel.userInteractionEnabled = NO;
            _subLabel.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:_subLabel];
        }

        _toggle = [CLDSealToggle new];
        _toggle.on = on;
        _toggle.translatesAutoresizingMaskIntoConstraints = NO;
        [_toggle addTarget:self action:@selector(switchFlipped) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_toggle];

        NSMutableArray<NSLayoutConstraint *> *cs = [@[
            [self.heightAnchor constraintEqualToConstant:(subtitle.length ? 72 : 66)],
            [_dot.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:20],
            [_dot.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_dot.widthAnchor constraintEqualToConstant:10],
            [_dot.heightAnchor constraintEqualToConstant:10],
            [_toggle.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-18],
            [_toggle.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_toggle.widthAnchor constraintEqualToConstant:54],
            [_toggle.heightAnchor constraintEqualToConstant:34],
            [_titleLabel.leadingAnchor constraintEqualToAnchor:_dot.trailingAnchor constant:12],
            [_titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_toggle.leadingAnchor constant:-10],
        ] mutableCopy];
        if (_subLabel) {
            [cs addObjectsFromArray:@[
                [_titleLabel.bottomAnchor constraintEqualToAnchor:self.centerYAnchor constant:0],
                [_subLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
                [_subLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_toggle.leadingAnchor constant:-10],
                [_subLabel.topAnchor constraintEqualToAnchor:self.centerYAnchor constant:2],
            ]];
        } else {
            [cs addObject:[_titleLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]];
        }
        [NSLayoutConstraint activateConstraints:cs];

        [self addTarget:self action:@selector(cardTapped) forControlEvents:UIControlEventTouchUpInside];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self paintState:on animated:NO];
    }
    return self;
}

- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.975);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.width > 10 && !CGRectEqualToRect(_lastShadowBounds, self.bounds)) {
        _lastShadowBounds = self.bounds;
        self.layer.shadowPath = (self.layer.shadowOpacity > 0.01)
            ? [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath
            : nil;
    }
    CLDNewYearApplySnowCap(self, 24, 6.0, CLDNewYearEnabled());
}

- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    [_toggle setOn:on animated:animated];
    [self paintState:on animated:animated];
}

- (void)paintState:(BOOL)on animated:(BOOL)animated {
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL glass = (t.design == CLDDesignGlass);
    BOOL ny = (t.design == CLDDesignNewYear);

    UIColor *bg, *border, *fg, *subFg, *dotC;
    BOOL wantShadow = NO;
    if (nothing) {
        bg = on ? CLDBentoMix(t.surface, t.textPrimary, 0.12) : t.surface;
        border = on ? [t.textPrimary colorWithAlphaComponent:0.55] : t.hairline;
        fg = t.textPrimary;
        subFg = [t.textPrimary colorWithAlphaComponent:0.70];
        dotC = on ? t.textPrimary : [t.textMuted colorWithAlphaComponent:0.45];
    } else if (glass) {
        bg = on ? [t.accentBright colorWithAlphaComponent:0.30] : [UIColor colorWithWhite:1 alpha:0.09];
        border = on ? [t.accentBright colorWithAlphaComponent:0.65] : [UIColor colorWithWhite:1 alpha:0.20];
        fg = t.textPrimary;
        subFg = [t.textPrimary colorWithAlphaComponent:0.76];
        dotC = on ? t.accentBright : [t.textMuted colorWithAlphaComponent:0.45];
        wantShadow = on;
    } else if (ny) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        UIColor *gold = [CLDTheme colorFromHex:pal.accent];
        bg = on ? CLDBentoMix([CLDTheme colorFromHex:pal.surface2], [CLDTheme colorFromHex:pal.secondary], 0.38) : [CLDTheme colorFromHex:pal.surface];
        border = on ? [gold colorWithAlphaComponent:0.72] : [gold colorWithAlphaComponent:0.25];
        fg = t.textPrimary;
        subFg = [t.textPrimary colorWithAlphaComponent:0.75];
        dotC = on ? gold : [t.textMuted colorWithAlphaComponent:0.45];
        wantShadow = on;
    } else {
        bg = on ? (t.accentPillBg ?: t.accentBright) : (t.surface2 ?: t.surface);
        border = on ? [t.accentBright colorWithAlphaComponent:0.80] : [t.accentBright colorWithAlphaComponent:0.16];
        fg = on ? (t.accentPillFg ?: t.bg) : t.textPrimary;
        subFg = on ? [(t.accentPillFg ?: t.bg) colorWithAlphaComponent:0.72] : t.textMuted;
        dotC = on ? (t.accentPillFg ?: t.bg) : [t.textMuted colorWithAlphaComponent:0.45];
        wantShadow = on;
    }

    void (^apply)(void) = ^{
        self.backgroundColor = bg;
        self.layer.borderColor = border.CGColor;
        self.layer.shadowColor = wantShadow ? t.accentBright.CGColor : UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = wantShadow ? 0.24 : 0.0;
        self.layer.shadowRadius = 14;
        self.layer.shadowOffset = CGSizeMake(0, 6);
        self.layer.shadowPath = (wantShadow && self.bounds.size.width > 10)
            ? [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath
            : nil;
        self->_dot.backgroundColor = dotC;
        self->_titleLabel.text = on ? self->_titleOn : self->_titleOff;
        self->_titleLabel.textColor = fg;
        self->_subLabel.textColor = subFg;
    };
    self.accessibilityLabel = on ? _titleOn : _titleOff;
    self.accessibilityValue = on ? CLDL(@"Включено") : CLDL(@"Выключено");
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:apply completion:nil];
    } else {
        apply();
    }
}

- (void)switchFlipped {
    _on = _toggle.isOn;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self paintState:_on animated:YES];
    if (self.onToggle) self.onToggle(_on);
}

- (void)cardTapped {
    [_toggle setOn:!_toggle.isOn animated:YES];
    [self switchFlipped];
}
@end

#pragma mark - CLDBentoSearchEmptyView

@implementation CLDBentoSearchEmptyView {
    UILabel *_subLabel;
}

- (instancetype)initWithOnReset:(void (^)(void))onReset {
    if ((self = [super initWithFrame:CGRectZero])) {
        _onReset = [onReset copy];
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.accessibilityIdentifier = @"cld.settingsSearchEmpty";
        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        UIColor *tone = nothing ? t.textPrimary : t.accentBright;

        self.backgroundColor = glass ? [UIColor colorWithWhite:1 alpha:0.08] : t.surface;
        self.layer.cornerRadius = 24;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.05;
        self.layer.borderColor = (nothing ? t.hairline : (glass ? [UIColor colorWithWhite:1 alpha:0.18] : [t.accentBright colorWithAlphaComponent:0.20])).CGColor;

        UIView *icWrap = [UIView new];
        icWrap.translatesAutoresizingMaskIntoConstraints = NO;
        icWrap.backgroundColor = [tone colorWithAlphaComponent:0.12];
        icWrap.layer.cornerRadius = 26;
        icWrap.layer.cornerCurve = kCACornerCurveContinuous;

        UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold]]];
        ic.tintColor = tone;
        ic.contentMode = UIViewContentModeScaleAspectFit;
        ic.translatesAutoresizingMaskIntoConstraints = NO;
        [icWrap addSubview:ic];

        UILabel *title = [UILabel new];
        title.text = CLDL(@"Ничего не найдено");
        title.font = [t displayFontOfSize:17 weight:UIFontWeightBold];
        title.textColor = t.textPrimary;
        title.textAlignment = NSTextAlignmentCenter;
        title.translatesAutoresizingMaskIntoConstraints = NO;

        _subLabel = [UILabel new];
        _subLabel.text = CLDL(@"Попробуйте другой запрос или очистите поиск");
        _subLabel.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
        _subLabel.textColor = t.textMuted;
        _subLabel.textAlignment = NSTextAlignmentCenter;
        _subLabel.numberOfLines = 0;
        _subLabel.translatesAutoresizingMaskIntoConstraints = NO;

        UIButton *reset = [UIButton buttonWithType:UIButtonTypeSystem];
        reset.translatesAutoresizingMaskIntoConstraints = NO;
        [reset setTitle:CLDL(@"Сбросить поиск") forState:UIControlStateNormal];
        reset.titleLabel.font = [t displayFontOfSize:14 weight:UIFontWeightBold];
        [reset setTitleColor:(nothing ? t.bg : (t.accentPillFg ?: t.bg)) forState:UIControlStateNormal];
        reset.backgroundColor = nothing ? t.textPrimary : (t.accentPillBg ?: t.accentBright);
        reset.layer.cornerRadius = 18;
        reset.layer.cornerCurve = kCACornerCurveContinuous;
        reset.contentEdgeInsets = UIEdgeInsetsMake(0, 18, 0, 18);
        __weak typeof(self) ws = self;
        [reset addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            [[UISelectionFeedbackGenerator new] selectionChanged];
            if (ws.onReset) ws.onReset();
        }] forControlEvents:UIControlEventTouchUpInside];

        for (UIView *v in @[icWrap, title, _subLabel, reset]) [self addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [icWrap.topAnchor constraintEqualToAnchor:self.topAnchor constant:26],
            [icWrap.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [icWrap.widthAnchor constraintEqualToConstant:52],
            [icWrap.heightAnchor constraintEqualToConstant:52],
            [ic.centerXAnchor constraintEqualToAnchor:icWrap.centerXAnchor],
            [ic.centerYAnchor constraintEqualToAnchor:icWrap.centerYAnchor],

            [title.topAnchor constraintEqualToAnchor:icWrap.bottomAnchor constant:14],
            [title.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:20],
            [title.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-20],

            [_subLabel.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:6],
            [_subLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:24],
            [_subLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-24],

            [reset.topAnchor constraintEqualToAnchor:_subLabel.bottomAnchor constant:16],
            [reset.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [reset.heightAnchor constraintEqualToConstant:38],
            [reset.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-24],
        ]];
    }
    return self;
}

- (void)updateQuery:(NSString *)query {
    if (query.length) {
        _subLabel.text = [NSString stringWithFormat:CLDL(@"По запросу «%@» настроек не найдено"), query];
    } else {
        _subLabel.text = CLDL(@"Попробуйте другой запрос или очистите поиск");
    }
}
@end
