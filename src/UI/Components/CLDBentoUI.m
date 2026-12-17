// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
#import "CLDBentoUI.h"
#import "CLDRowView.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"
#import "CLDLoc.h"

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
        [UIView animateWithDuration:0.40 delay:0 usingSpringWithDamping:0.65 initialSpringVelocity:0.55
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ v.transform = CGAffineTransformIdentity; } completion:nil];
    }
}

static UIView *CLDSignatureIconBadge(NSString *symbol, CGFloat size, CGFloat iconPt, UIColor *tint, UIColor *bg, UIColor *border, UIImageView **outIV) {
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.userInteractionEnabled = NO;
    box.backgroundColor = bg;
    box.layer.cornerRadius = round(size * 0.32);
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.borderWidth = 1.0;
    box.layer.borderColor = border.CGColor;

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:iconPt weight:UIImageSymbolWeightSemibold];
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(symbol ?: @"sparkles") withConfiguration:cfg]];
    iv.tintColor = tint;
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.userInteractionEnabled = NO;
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:iv];

    [NSLayoutConstraint activateConstraints:@[
        [box.widthAnchor constraintEqualToConstant:size],
        [box.heightAnchor constraintEqualToConstant:size],
        [iv.centerXAnchor constraintEqualToAnchor:box.centerXAnchor],
        [iv.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
    ]];
    if (outIV) *outIV = iv;
    return box;
}

#pragma mark - CLDSignatureMiniSwitch (Compact Pill Switch for 3-Column Home Cards)

@interface CLDSignatureMiniSwitch : UIControl
@property (nonatomic, assign, getter=isOn) BOOL on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

@implementation CLDSignatureMiniSwitch {
    UIView *_thumb;
    UIImageView *_glyph;
    UILabel *_stateLabel;
    NSLayoutConstraint *_thumbLeading;
    NSLayoutConstraint *_thumbTrailing;
    NSLayoutConstraint *_lblLeadingEdge;
    NSLayoutConstraint *_lblTrailingEdge;
    NSLayoutConstraint *_lblLeadingFromThumb;
    NSLayoutConstraint *_lblTrailingToThumb;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 14;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.0;

        _thumb = [UIView new];
        _thumb.userInteractionEnabled = NO;
        _thumb.layer.cornerRadius = 11;
        _thumb.layer.cornerCurve = kCACornerCurveContinuous;
        _thumb.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_thumb];

        _glyph = [UIImageView new];
        _glyph.contentMode = UIViewContentModeScaleAspectFit;
        _glyph.userInteractionEnabled = NO;
        _glyph.translatesAutoresizingMaskIntoConstraints = NO;
        [_thumb addSubview:_glyph];

        _stateLabel = [UILabel new];
        _stateLabel.font = [CLDTheme.shared displayFontOfSize:10.5 weight:UIFontWeightBold];
        _stateLabel.textAlignment = NSTextAlignmentCenter;
        _stateLabel.userInteractionEnabled = NO;
        _stateLabel.adjustsFontSizeToFitWidth = YES;
        _stateLabel.minimumScaleFactor = 0.72;
        _stateLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_stateLabel];

        _thumbLeading        = [_thumb.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:3];
        _thumbTrailing       = [_thumb.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-3];
        _lblLeadingEdge      = [_stateLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:6];
        _lblTrailingToThumb  = [_stateLabel.trailingAnchor constraintEqualToAnchor:_thumb.leadingAnchor constant:-2];
        _lblLeadingFromThumb = [_stateLabel.leadingAnchor constraintEqualToAnchor:_thumb.trailingAnchor constant:2];
        _lblTrailingEdge     = [_stateLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-6];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:28],
            [_thumb.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_thumb.widthAnchor constraintEqualToConstant:22],
            [_thumb.heightAnchor constraintEqualToConstant:22],
            [_glyph.centerXAnchor constraintEqualToAnchor:_thumb.centerXAnchor],
            [_glyph.centerYAnchor constraintEqualToAnchor:_thumb.centerYAnchor],
            [_glyph.widthAnchor constraintEqualToConstant:11],
            [_glyph.heightAnchor constraintEqualToConstant:11],
            [_stateLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        ]];

        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        [self syncVisual:NO];
    }
    return self;
}

- (void)tapped {
    [self setOn:!_on animated:YES];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)setOn:(BOOL)on {
    [self setOn:on animated:NO];
}

- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    [self syncVisual:animated];
}

- (void)syncVisual:(BOOL)animated {
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL glass = (t.design == CLDDesignGlass);
    BOOL ny = (t.design == CLDDesignNewYear);
    BOOL on = _on;

    if (on) {
        _thumbLeading.active = NO;
        _lblLeadingFromThumb.active = NO;
        _lblTrailingEdge.active = NO;
        _thumbTrailing.active = YES;
        _lblLeadingEdge.active = YES;
        _lblTrailingToThumb.active = YES;
    } else {
        _thumbTrailing.active = NO;
        _lblLeadingEdge.active = NO;
        _lblTrailingToThumb.active = NO;
        _thumbLeading.active = YES;
        _lblLeadingFromThumb.active = YES;
        _lblTrailingEdge.active = YES;
    }

    UIColor *trackBg, *trackBorder, *thumbBg, *glyphTint, *lblColor;
    if (nothing) {
        trackBg = on ? t.textPrimary : [t.bg colorWithAlphaComponent:0.55];
        trackBorder = on ? t.textPrimary : t.hairline;
        thumbBg = on ? t.bg : [t.textMuted colorWithAlphaComponent:0.45];
        glyphTint = on ? t.textPrimary : t.bg;
        lblColor = on ? t.bg : t.textMuted;
    } else if (glass) {
        trackBg = on ? [t.accentBright colorWithAlphaComponent:0.78] : [UIColor colorWithWhite:1 alpha:0.08];
        trackBorder = on ? [UIColor colorWithWhite:1 alpha:0.40] : [UIColor colorWithWhite:1 alpha:0.16];
        thumbBg = on ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.35];
        glyphTint = on ? t.accentBright : [UIColor colorWithWhite:0 alpha:0.55];
        lblColor = on ? UIColor.whiteColor : t.textMuted;
    } else if (ny) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        UIColor *gold = [CLDTheme colorFromHex:pal.accent];
        trackBg = on ? gold : [t.bg colorWithAlphaComponent:0.55];
        trackBorder = on ? gold : [gold colorWithAlphaComponent:0.25];
        thumbBg = on ? [CLDTheme colorFromHex:pal.bg0] : [t.textMuted colorWithAlphaComponent:0.40];
        glyphTint = on ? gold : t.textPrimary;
        lblColor = on ? [CLDTheme colorFromHex:pal.bg0] : t.textMuted;
    } else {
        trackBg = on ? t.accentBright : [(t.bg ?: t.surface) colorWithAlphaComponent:0.65];
        trackBorder = on ? t.accentBright : [t.accentBright colorWithAlphaComponent:0.18];
        thumbBg = on ? (t.accentPillFg ?: t.bg) : [t.textMuted colorWithAlphaComponent:0.42];
        glyphTint = on ? t.accentBright : t.surface;
        lblColor = on ? (t.accentPillFg ?: t.bg) : t.textMuted;
    }

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:9.5 weight:UIImageSymbolWeightBold];
    UIImage *ic = [UIImage systemImageNamed:(on ? @"checkmark" : @"minus") withConfiguration:cfg];

    void (^apply)(void) = ^{
        self.backgroundColor = trackBg;
        self.layer.borderColor = trackBorder.CGColor;
        self->_thumb.backgroundColor = thumbBg;
        self->_glyph.image = ic;
        self->_glyph.tintColor = glyphTint;
        self->_stateLabel.text = on ? CLDL(@"Вкл") : CLDL(@"Выкл");
        self->_stateLabel.textColor = lblColor;
        [self layoutIfNeeded];
    };

    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.74 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionBeginFromCurrentState animations:apply completion:nil];
    } else {
        apply();
    }
}
@end

#pragma mark - CLDBentoSpotlightToggleCard

@implementation CLDBentoSpotlightToggleCard {
    UIView *_bgClip;
    CAGradientLayer *_bgGrad;
    CAGradientLayer *_cornerGlow;
    UIView *_iconBox;
    UIImageView *_iconView;
    UILabel *_titleLabel;
    UIView *_statusPill;
    UIView *_statusDot;
    UILabel *_statusLabel;
    UIImageView *_chevron;
    CLDSealToggle *_toggle;
    CGRect _lastBounds;
    CFTimeInterval _lastCardTapAt;
}

- (instancetype)initWithTitle:(NSString *)title
                   statusText:(NSString *)statusText
                       symbol:(NSString *)symbol
                           on:(BOOL)on {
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
        _bgGrad.startPoint = CGPointMake(0.0, 0.0);
        _bgGrad.endPoint = CGPointMake(1.0, 1.0);
        [_bgClip.layer addSublayer:_bgGrad];

        _cornerGlow = [CAGradientLayer layer];
        _cornerGlow.type = kCAGradientLayerRadial;
        _cornerGlow.startPoint = CGPointMake(0.12, 0.25);
        _cornerGlow.endPoint = CGPointMake(0.95, 1.15);
        [_bgClip.layer addSublayer:_cornerGlow];

        CLDTheme *t = CLDTheme.shared;
        UIImageView *iv = nil;
        _iconBox = CLDSignatureIconBadge(symbol ?: @"flame.fill", 44, 20, t.accentBright, UIColor.clearColor, UIColor.clearColor, &iv);
        _iconView = iv;
        [self addSubview:_iconBox];

        _titleLabel = [UILabel new];
        _titleLabel.text = title;
        _titleLabel.font = [t displayFontOfSize:16.5 weight:UIFontWeightBold];
        _titleLabel.userInteractionEnabled = NO;
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLabel];

        _statusPill = [UIView new];
        _statusPill.userInteractionEnabled = NO;
        _statusPill.layer.cornerRadius = 10;
        _statusPill.layer.cornerCurve = kCACornerCurveContinuous;
        _statusPill.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_statusPill];

        _statusDot = [UIView new];
        _statusDot.layer.cornerRadius = 3;
        _statusDot.userInteractionEnabled = NO;
        _statusDot.translatesAutoresizingMaskIntoConstraints = NO;
        [_statusPill addSubview:_statusDot];

        _statusLabel = [UILabel new];
        _statusLabel.text = statusText;
        _statusLabel.font = [t bodyFontOfSize:11.5 weight:UIFontWeightSemibold];
        _statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _statusLabel.userInteractionEnabled = NO;
        _statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_statusPill addSubview:_statusLabel];

        _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:10.5 weight:UIImageSymbolWeightBold]]];
        _chevron.contentMode = UIViewContentModeScaleAspectFit;
        _chevron.userInteractionEnabled = NO;
        _chevron.hidden = YES;
        _chevron.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_chevron];

        _toggle = [CLDSealToggle new];
        _toggle.on = on;
        _toggle.translatesAutoresizingMaskIntoConstraints = NO;
        [_toggle addTarget:self action:@selector(switchFlipped) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_toggle];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:78],
            [_bgClip.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_bgClip.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_bgClip.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_bgClip.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],

            [_iconBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [_iconBox.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],

            [_toggle.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [_toggle.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_toggle.widthAnchor constraintEqualToConstant:52],
            [_toggle.heightAnchor constraintEqualToConstant:32],

            [_chevron.trailingAnchor constraintEqualToAnchor:_toggle.leadingAnchor constant:-10],
            [_chevron.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_chevron.widthAnchor constraintEqualToConstant:9],

            [_titleLabel.leadingAnchor constraintEqualToAnchor:_iconBox.trailingAnchor constant:12],
            [_titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_chevron.leadingAnchor constant:-6],
            [_titleLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:16],

            [_statusPill.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_statusPill.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:5],
            [_statusPill.heightAnchor constraintEqualToConstant:20],
            [_statusPill.trailingAnchor constraintLessThanOrEqualToAnchor:_chevron.leadingAnchor constant:-6],

            [_statusDot.leadingAnchor constraintEqualToAnchor:_statusPill.leadingAnchor constant:7],
            [_statusDot.centerYAnchor constraintEqualToAnchor:_statusPill.centerYAnchor],
            [_statusDot.widthAnchor constraintEqualToConstant:6],
            [_statusDot.heightAnchor constraintEqualToConstant:6],

            [_statusLabel.leadingAnchor constraintEqualToAnchor:_statusDot.trailingAnchor constant:5],
            [_statusLabel.trailingAnchor constraintEqualToAnchor:_statusPill.trailingAnchor constant:-8],
            [_statusLabel.centerYAnchor constraintEqualToAnchor:_statusPill.centerYAnchor],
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
    _chevron.hidden = (_onTapCard == nil);
    self.accessibilityHint = _onTapCard ? CLDL(@"Нажмите для подробных настроек") : nil;
}

- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.975);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.width < 10) return;
    if (!CGRectEqualToRect(_lastBounds, self.bounds)) {
        _lastBounds = self.bounds;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _bgGrad.frame = _bgClip.bounds;
        _cornerGlow.frame = _bgClip.bounds;
        [CATransaction commit];
        self.layer.shadowPath = (self.layer.shadowOpacity > 0.01)
            ? [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath
            : nil;
    }
    CLDNewYearApplySnowCap(self, 24, 6.0, CLDNewYearEnabled());
}

- (void)updateStatusText:(NSString *)statusText {
    _statusLabel.text = statusText;
    self.accessibilityValue = [NSString stringWithFormat:@"%@ · %@", _on ? CLDL(@"Включено") : CLDL(@"Выключено"), statusText ?: @""];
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

    UIColor *accent = nothing ? t.textPrimary : (ny ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent] : t.accentBright);
    UIColor *cTop, *cBot, *borderC, *glowC, *icBg, *icBorder, *icTint, *pillBg, *dotC, *statusFg;

    if (nothing) {
        cTop = on ? CLDBentoMix(t.surface, t.textPrimary, 0.11) : t.surface;
        cBot = on ? CLDBentoMix(t.surface, t.textPrimary, 0.05) : t.surface;
        borderC = on ? [t.textPrimary colorWithAlphaComponent:0.55] : t.hairline;
        glowC = [t.textPrimary colorWithAlphaComponent:on ? 0.10 : 0.0];
        icBg = [t.textPrimary colorWithAlphaComponent:on ? 0.16 : 0.07];
        icBorder = [t.textPrimary colorWithAlphaComponent:on ? 0.45 : 0.16];
        icTint = t.textPrimary;
        pillBg = [t.textPrimary colorWithAlphaComponent:on ? 0.14 : 0.06];
        dotC = on ? t.textPrimary : [t.textMuted colorWithAlphaComponent:0.45];
        statusFg = on ? t.textPrimary : t.textMuted;
    } else if (glass) {
        cTop = on ? [accent colorWithAlphaComponent:0.26] : [UIColor colorWithWhite:1 alpha:0.09];
        cBot = on ? [accent colorWithAlphaComponent:0.12] : [UIColor colorWithWhite:1 alpha:0.05];
        borderC = on ? [accent colorWithAlphaComponent:0.60] : [UIColor colorWithWhite:1 alpha:0.18];
        glowC = [accent colorWithAlphaComponent:on ? 0.28 : 0.05];
        icBg = [accent colorWithAlphaComponent:on ? 0.30 : 0.12];
        icBorder = [accent colorWithAlphaComponent:on ? 0.65 : 0.24];
        icTint = on ? UIColor.whiteColor : accent;
        pillBg = [UIColor colorWithWhite:1 alpha:on ? 0.15 : 0.07];
        dotC = on ? [CLDTheme colorFromHex:0x34D399] : [t.textMuted colorWithAlphaComponent:0.45];
        statusFg = on ? t.textPrimary : t.textMuted;
    } else {
        cTop = on ? CLDBentoMix(t.surface2 ?: t.surface, accent, 0.24) : (t.surface2 ?: t.surface);
        cBot = on ? CLDBentoMix(t.surface, accent, 0.10) : CLDBentoMix(t.surface, t.bg, 0.25);
        borderC = on ? [accent colorWithAlphaComponent:0.58] : [accent colorWithAlphaComponent:0.16];
        glowC = [accent colorWithAlphaComponent:on ? 0.26 : 0.06];
        icBg = on ? accent : [accent colorWithAlphaComponent:0.14];
        icBorder = [accent colorWithAlphaComponent:on ? 0.90 : 0.28];
        icTint = on ? (ny ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().bg0] : (t.accentPillFg ?: t.bg)) : accent;
        pillBg = on ? [accent colorWithAlphaComponent:0.18] : [(t.bg ?: t.surface) colorWithAlphaComponent:0.55];
        dotC = on ? [CLDTheme colorFromHex:0x34D399] : [t.textMuted colorWithAlphaComponent:0.45];
        statusFg = on ? t.textPrimary : t.textMuted;
    }

    BOOL wantShadow = on && !nothing;
    void (^apply)(void) = ^{
        self->_bgGrad.colors = @[(id)cTop.CGColor, (id)cBot.CGColor];
        self->_cornerGlow.colors = @[(id)glowC.CGColor, (id)UIColor.clearColor.CGColor];
        self.layer.borderColor = borderC.CGColor;
        self.layer.shadowColor = wantShadow ? accent.CGColor : UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = wantShadow ? 0.20 : 0.0;
        self.layer.shadowRadius = 14;
        self.layer.shadowOffset = CGSizeMake(0, 6);
        self.layer.shadowPath = (wantShadow && self.bounds.size.width > 10)
            ? [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath
            : nil;
        self->_iconBox.backgroundColor = icBg;
        self->_iconBox.layer.borderColor = icBorder.CGColor;
        self->_iconView.tintColor = icTint;
        self->_titleLabel.textColor = t.textPrimary;
        self->_statusPill.backgroundColor = pillBg;
        self->_statusDot.backgroundColor = dotC;
        self->_statusLabel.textColor = statusFg;
        self->_chevron.tintColor = [t.textMuted colorWithAlphaComponent:0.75];
    };
    self.accessibilityLabel = _titleLabel.text ?: @"";
    self.accessibilityValue = [NSString stringWithFormat:@"%@ · %@", on ? CLDL(@"Включено") : CLDL(@"Выключено"), _statusLabel.text ?: @""];

    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:apply completion:nil];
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

#pragma mark - CLDBentoCompactToggleCard

@implementation CLDBentoCompactToggleCard {
    UIView *_bgClip;
    CAGradientLayer *_bgGrad;
    CAGradientLayer *_cornerGlow;
    UIView *_iconBox;
    UIImageView *_iconView;
    UIView *_statusDot;
    UIImageView *_chevron;
    UILabel *_titleLabel;
    UILabel *_subLabel;
    CLDSignatureMiniSwitch *_miniSwitch;
    CLDSealToggle *_sealToggle;
    BOOL _compact3Col;
    CGRect _lastBounds;
    CFTimeInterval _lastCardTapAt;
}

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                       symbol:(NSString *)symbol
                           on:(BOOL)on
                  compact3Col:(BOOL)compact3Col {
    if ((self = [super initWithFrame:CGRectZero])) {
        _on = on;
        _compact3Col = compact3Col;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 22;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.05;

        _bgClip = [UIView new];
        _bgClip.userInteractionEnabled = NO;
        _bgClip.clipsToBounds = YES;
        _bgClip.layer.cornerRadius = 22;
        _bgClip.layer.cornerCurve = kCACornerCurveContinuous;
        _bgClip.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_bgClip];

        _bgGrad = [CAGradientLayer layer];
        _bgGrad.startPoint = CGPointMake(0.0, 0.0);
        _bgGrad.endPoint = CGPointMake(1.0, 1.0);
        [_bgClip.layer addSublayer:_bgGrad];

        _cornerGlow = [CAGradientLayer layer];
        _cornerGlow.type = kCAGradientLayerRadial;
        _cornerGlow.startPoint = CGPointMake(0.18, 0.14);
        _cornerGlow.endPoint = CGPointMake(1.0, 0.95);
        [_bgClip.layer addSublayer:_cornerGlow];

        CLDTheme *t = CLDTheme.shared;
        UIImageView *iv = nil;
        _iconBox = CLDSignatureIconBadge(symbol ?: @"sparkles", compact3Col ? 32 : 36, compact3Col ? 15 : 17, t.accentBright, UIColor.clearColor, UIColor.clearColor, &iv);
        _iconView = iv;
        [self addSubview:_iconBox];

        _titleLabel = [UILabel new];
        _titleLabel.text = title;
        _titleLabel.font = [t displayFontOfSize:(compact3Col ? 13.5 : 15) weight:UIFontWeightBold];
        _titleLabel.numberOfLines = 1;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.72;
        _titleLabel.userInteractionEnabled = NO;
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLabel];

        _subLabel = [UILabel new];
        _subLabel.text = subtitle;
        _subLabel.font = [t bodyFontOfSize:(compact3Col ? 10.5 : 11.5) weight:UIFontWeightMedium];
        _subLabel.numberOfLines = 1;
        _subLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _subLabel.userInteractionEnabled = NO;
        _subLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_subLabel];

        if (compact3Col) {
            _statusDot = [UIView new];
            _statusDot.layer.cornerRadius = 3.5;
            _statusDot.userInteractionEnabled = NO;
            _statusDot.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:_statusDot];

            _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:9.5 weight:UIImageSymbolWeightBold]]];
            _chevron.contentMode = UIViewContentModeScaleAspectFit;
            _chevron.userInteractionEnabled = NO;
            _chevron.hidden = YES;
            _chevron.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:_chevron];

            _miniSwitch = [CLDSignatureMiniSwitch new];
            _miniSwitch.on = on;
            [_miniSwitch addTarget:self action:@selector(switchFlipped) forControlEvents:UIControlEventValueChanged];
            [self addSubview:_miniSwitch];

            [NSLayoutConstraint activateConstraints:@[
                [self.heightAnchor constraintEqualToConstant:124],
                [_bgClip.topAnchor constraintEqualToAnchor:self.topAnchor],
                [_bgClip.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
                [_bgClip.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
                [_bgClip.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],

                [_iconBox.topAnchor constraintEqualToAnchor:self.topAnchor constant:11],
                [_iconBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:11],

                [_chevron.centerYAnchor constraintEqualToAnchor:_iconBox.centerYAnchor],
                [_chevron.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],
                [_chevron.widthAnchor constraintEqualToConstant:8],

                [_statusDot.centerYAnchor constraintEqualToAnchor:_iconBox.centerYAnchor],
                [_statusDot.trailingAnchor constraintEqualToAnchor:_chevron.leadingAnchor constant:-5],
                [_statusDot.widthAnchor constraintEqualToConstant:7],
                [_statusDot.heightAnchor constraintEqualToConstant:7],

                [_titleLabel.topAnchor constraintEqualToAnchor:_iconBox.bottomAnchor constant:9],
                [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:11],
                [_titleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],

                [_subLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:2],
                [_subLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:11],
                [_subLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],

                [_miniSwitch.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:10],
                [_miniSwitch.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],
                [_miniSwitch.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-10],
            ]];
        } else {
            _sealToggle = [CLDSealToggle new];
            _sealToggle.on = on;
            _sealToggle.translatesAutoresizingMaskIntoConstraints = NO;
            [_sealToggle addTarget:self action:@selector(switchFlipped) forControlEvents:UIControlEventValueChanged];
            [self addSubview:_sealToggle];

            [NSLayoutConstraint activateConstraints:@[
                [self.heightAnchor constraintEqualToConstant:104],
                [_bgClip.topAnchor constraintEqualToAnchor:self.topAnchor],
                [_bgClip.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
                [_bgClip.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
                [_bgClip.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],

                [_iconBox.topAnchor constraintEqualToAnchor:self.topAnchor constant:12],
                [_iconBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12],

                [_sealToggle.centerYAnchor constraintEqualToAnchor:_iconBox.centerYAnchor],
                [_sealToggle.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
                [_sealToggle.widthAnchor constraintEqualToConstant:50],
                [_sealToggle.heightAnchor constraintEqualToConstant:30],

                [_subLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:13],
                [_subLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
                [_subLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-12],

                [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:13],
                [_titleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
                [_titleLabel.bottomAnchor constraintEqualToAnchor:_subLabel.topAnchor constant:-2],
            ]];
        }

        [self addTarget:self action:@selector(cardTapped) forControlEvents:UIControlEventTouchUpInside];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self paintState:on animated:NO];
    }
    return self;
}

- (void)setOnTapCard:(void (^)(void))onTapCard {
    _onTapCard = [onTapCard copy];
    if (_chevron) _chevron.hidden = (_onTapCard == nil);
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
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _bgGrad.frame = _bgClip.bounds;
        _cornerGlow.frame = _bgClip.bounds;
        [CATransaction commit];
        self.layer.shadowPath = (self.layer.shadowOpacity > 0.01)
            ? [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath
            : nil;
    }
    CLDNewYearApplySnowCap(self, 22, 5.5, CLDNewYearEnabled());
}

- (void)updateSubtitle:(NSString *)subtitle {
    _subLabel.text = subtitle;
    self.accessibilityValue = [NSString stringWithFormat:@"%@ · %@", _on ? CLDL(@"Включено") : CLDL(@"Выключено"), subtitle ?: @""];
}

- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    if (_miniSwitch) [_miniSwitch setOn:on animated:animated];
    if (_sealToggle) [_sealToggle setOn:on animated:animated];
    [self paintState:on animated:animated];
}

- (void)paintState:(BOOL)on animated:(BOOL)animated {
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL glass = (t.design == CLDDesignGlass);
    BOOL ny = (t.design == CLDDesignNewYear);
    UIColor *accent = nothing ? t.textPrimary : (ny ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent] : t.accentBright);

    UIColor *cTop, *cBot, *borderC, *glowC, *icBg, *icBorder, *icTint, *dotC;
    if (nothing) {
        cTop = on ? CLDBentoMix(t.surface, t.textPrimary, 0.10) : t.surface;
        cBot = on ? CLDBentoMix(t.surface, t.textPrimary, 0.04) : t.surface;
        borderC = on ? [t.textPrimary colorWithAlphaComponent:0.55] : t.hairline;
        glowC = [t.textPrimary colorWithAlphaComponent:on ? 0.08 : 0.0];
        icBg = [t.textPrimary colorWithAlphaComponent:on ? 0.16 : 0.07];
        icBorder = [t.textPrimary colorWithAlphaComponent:on ? 0.42 : 0.16];
        icTint = t.textPrimary;
        dotC = on ? t.textPrimary : [t.textMuted colorWithAlphaComponent:0.35];
    } else if (glass) {
        cTop = on ? [accent colorWithAlphaComponent:0.25] : [UIColor colorWithWhite:1 alpha:0.09];
        cBot = on ? [accent colorWithAlphaComponent:0.12] : [UIColor colorWithWhite:1 alpha:0.04];
        borderC = on ? [accent colorWithAlphaComponent:0.58] : [UIColor colorWithWhite:1 alpha:0.17];
        glowC = [accent colorWithAlphaComponent:on ? 0.28 : 0.04];
        icBg = [accent colorWithAlphaComponent:on ? 0.30 : 0.12];
        icBorder = [accent colorWithAlphaComponent:on ? 0.62 : 0.22];
        icTint = on ? UIColor.whiteColor : accent;
        dotC = on ? [CLDTheme colorFromHex:0x34D399] : [t.textMuted colorWithAlphaComponent:0.35];
    } else {
        cTop = on ? CLDBentoMix(t.surface2 ?: t.surface, accent, 0.22) : (t.surface2 ?: t.surface);
        cBot = on ? CLDBentoMix(t.surface, accent, 0.09) : CLDBentoMix(t.surface, t.bg, 0.24);
        borderC = on ? [accent colorWithAlphaComponent:0.55] : [accent colorWithAlphaComponent:0.16];
        glowC = [accent colorWithAlphaComponent:on ? 0.26 : 0.05];
        icBg = on ? accent : [accent colorWithAlphaComponent:0.14];
        icBorder = [accent colorWithAlphaComponent:on ? 0.85 : 0.26];
        icTint = on ? (ny ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().bg0] : (t.accentPillFg ?: t.bg)) : accent;
        dotC = on ? [CLDTheme colorFromHex:0x34D399] : [t.textMuted colorWithAlphaComponent:0.35];
    }

    BOOL wantShadow = on && !nothing;
    void (^apply)(void) = ^{
        self->_bgGrad.colors = @[(id)cTop.CGColor, (id)cBot.CGColor];
        self->_cornerGlow.colors = @[(id)glowC.CGColor, (id)UIColor.clearColor.CGColor];
        self.layer.borderColor = borderC.CGColor;
        self.layer.shadowColor = wantShadow ? accent.CGColor : UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = wantShadow ? 0.18 : 0.0;
        self.layer.shadowRadius = 12;
        self.layer.shadowOffset = CGSizeMake(0, 5);
        self.layer.shadowPath = (wantShadow && self.bounds.size.width > 10)
            ? [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath
            : nil;
        self->_iconBox.backgroundColor = icBg;
        self->_iconBox.layer.borderColor = icBorder.CGColor;
        self->_iconView.tintColor = icTint;
        self->_titleLabel.textColor = t.textPrimary;
        self->_subLabel.textColor = on ? [t.textPrimary colorWithAlphaComponent:0.74] : t.textMuted;
        if (self->_statusDot) self->_statusDot.backgroundColor = dotC;
        if (self->_chevron) self->_chevron.tintColor = [t.textMuted colorWithAlphaComponent:0.70];
    };
    self.accessibilityLabel = _titleLabel.text ?: @"";
    self.accessibilityValue = [NSString stringWithFormat:@"%@ · %@", on ? CLDL(@"Включено") : CLDL(@"Выключено"), _subLabel.text ?: @""];

    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:apply completion:nil];
    } else {
        apply();
    }
}

- (void)switchFlipped {
    _on = _miniSwitch ? _miniSwitch.isOn : _sealToggle.isOn;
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
        BOOL next = !_on;
        if (_miniSwitch) [_miniSwitch setOn:next animated:YES];
        if (_sealToggle) [_sealToggle setOn:next animated:YES];
        [self switchFlipped];
    }
}
@end

#pragma mark - CLDBentoAppearanceCard (Original MeowTok «Стиль и тема» Studio)

@interface CLDSignatureThemeTile : UIControl
@end

@implementation CLDSignatureThemeTile {
    CAGradientLayer *_grad;
    CGRect _lastBounds;
}
- (instancetype)initWithTitle:(NSString *)title
                       symbol:(NSString *)symbol
                     topColor:(UIColor *)c1
                     botColor:(UIColor *)c2
                     selected:(BOOL)selected
                    monospace:(BOOL)monospace {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        UIColor *ringColor = nothing ? t.textPrimary : t.accentBright;

        self.layer.cornerRadius = 15;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        self.layer.borderWidth = selected ? 1.8 : 1.0;
        self.layer.borderColor = (selected ? ringColor : [UIColor colorWithWhite:1 alpha:0.14]).CGColor;

        _grad = [CAGradientLayer layer];
        _grad.colors = @[(id)c1.CGColor, (id)c2.CGColor];
        _grad.startPoint = CGPointMake(0.1, 0.0);
        _grad.endPoint = CGPointMake(0.9, 1.0);
        [self.layer addSublayer:_grad];

        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]]];
        iv.tintColor = selected ? ringColor : [UIColor colorWithWhite:1 alpha:0.78];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.userInteractionEnabled = NO;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:iv];

        UILabel *lbl = [UILabel new];
        lbl.text = title;
        lbl.font = monospace
            ? [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightBold]
            : [t displayFontOfSize:11 weight:UIFontWeightBold];
        lbl.textColor = selected ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.78];
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.adjustsFontSizeToFitWidth = YES;
        lbl.minimumScaleFactor = 0.72;
        lbl.userInteractionEnabled = NO;
        lbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:lbl];

        if (selected) {
            UIView *chk = [UIView new];
            chk.backgroundColor = ringColor;
            chk.layer.cornerRadius = 7;
            chk.userInteractionEnabled = NO;
            chk.translatesAutoresizingMaskIntoConstraints = NO;
            UIImageView *civ = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:8 weight:UIImageSymbolWeightHeavy]]];
            civ.tintColor = nothing ? t.bg : (t.accentPillFg ?: t.bg);
            civ.translatesAutoresizingMaskIntoConstraints = NO;
            [chk addSubview:civ];
            [self addSubview:chk];
            [NSLayoutConstraint activateConstraints:@[
                [chk.topAnchor constraintEqualToAnchor:self.topAnchor constant:5],
                [chk.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-5],
                [chk.widthAnchor constraintEqualToConstant:14],
                [chk.heightAnchor constraintEqualToConstant:14],
                [civ.centerXAnchor constraintEqualToAnchor:chk.centerXAnchor],
                [civ.centerYAnchor constraintEqualToAnchor:chk.centerYAnchor],
            ]];
        }

        [NSLayoutConstraint activateConstraints:@[
            [iv.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [iv.topAnchor constraintEqualToAnchor:self.topAnchor constant:12],
            [lbl.topAnchor constraintEqualToAnchor:iv.bottomAnchor constant:6],
            [lbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:4],
            [lbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-4],
        ]];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = title;
        self.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
    }
    return self;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.92);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_lastBounds, self.bounds)) {
        _lastBounds = self.bounds;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _grad.frame = self.bounds;
        [CATransaction commit];
    }
}
@end

@interface CLDSignatureSquircleSwatch : UIControl
@end

@implementation CLDSignatureSquircleSwatch {
    CAGradientLayer *_grad;
    UIView *_ringView;
    BOOL _chosen;
    CGRect _lastBounds;
}

- (instancetype)initWithColor1:(UIColor *)c1 color2:(UIColor *)c2 chosen:(BOOL)chosen isCustom:(BOOL)isCustom {
    if ((self = [super initWithFrame:CGRectZero])) {
        _chosen = chosen;
        self.translatesAutoresizingMaskIntoConstraints = NO;

        _ringView = [UIView new];
        _ringView.userInteractionEnabled = NO;
        _ringView.layer.cornerRadius = 13;
        _ringView.layer.cornerCurve = kCACornerCurveContinuous;
        _ringView.layer.borderWidth = chosen ? 2.0 : 0.0;
        _ringView.layer.borderColor = CLDTheme.shared.textPrimary.CGColor;
        _ringView.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_ringView];

        _grad = [CAGradientLayer layer];
        _grad.startPoint = CGPointMake(0.0, 0.0);
        _grad.endPoint = CGPointMake(1.0, 1.0);
        _grad.colors = @[(id)c1.CGColor, (id)c2.CGColor];
        _grad.cornerRadius = chosen ? 9.5 : 11.5;
        _grad.cornerCurve = kCACornerCurveContinuous;
        _grad.masksToBounds = YES;
        [self.layer addSublayer:_grad];

        if (chosen || isCustom) {
            NSString *sym = isCustom ? @"eyedropper" : @"checkmark";
            UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:sym
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12.5 weight:UIImageSymbolWeightHeavy]]];
            iv.tintColor = UIColor.whiteColor;
            iv.userInteractionEnabled = NO;
            iv.layer.shadowColor = UIColor.blackColor.CGColor;
            iv.layer.shadowOpacity = 0.35;
            iv.layer.shadowRadius = 2;
            iv.layer.shadowOffset = CGSizeZero;
            iv.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:iv];
            [NSLayoutConstraint activateConstraints:@[
                [iv.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
                [iv.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            ]];
        }

        [NSLayoutConstraint activateConstraints:@[
            [_ringView.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_ringView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_ringView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_ringView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        ]];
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
    CGFloat pad = _chosen ? 3.5 : 1.0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _grad.frame = CGRectInset(self.bounds, pad, pad);
    [CATransaction commit];
}
@end

@implementation CLDBentoAppearanceCard {
    NSArray<NSLayoutConstraint *> *_swatchSizeConstraints;
    CGFloat _lastWidth;
}

- (instancetype)initWithSelectedAccentIndex:(NSInteger)accentIdx
                             selectedDesign:(NSInteger)designIdx
                                 accentName:(NSString *)accentName
                                 onTapFonts:(void (^)(void))onTapFonts
                              onTapSettings:(void (^)(void))onTapSettings
                               onPickAccent:(void (^)(NSInteger))onPickAccent
                               onPickDesign:(void (^)(NSInteger))onPickDesign {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        UIColor *accent = nothing ? t.textPrimary : t.accentBright;

        self.backgroundColor = glass ? [UIColor colorWithWhite:1 alpha:0.08] : t.surface;
        self.layer.cornerRadius = 24;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.05;
        self.layer.borderColor = (nothing ? t.hairline : (glass ? [UIColor colorWithWhite:1 alpha:0.20] : [accent colorWithAlphaComponent:0.22])).CGColor;

        // 1. Header: paintbrush squircle badge + title + right-side compact capsule chips (Aa | Ещё ›)
        UIView *icBadge = CLDSignatureIconBadge(@"paintpalette.fill", 34, 15.5, accent,
                                                [accent colorWithAlphaComponent:nothing ? 0.10 : 0.16],
                                                [accent colorWithAlphaComponent:nothing ? 0.25 : 0.34], nil);

        UILabel *title = [UILabel new];
        title.text = CLDL(@"Стиль и тема");
        title.font = [t displayFontOfSize:16.5 weight:UIFontWeightBold];
        title.textColor = t.textPrimary;
        title.translatesAutoresizingMaskIntoConstraints = NO;

        UIButton *(^mkHeaderChip)(NSString *, NSString *, void (^)(void)) = ^UIButton *(NSString *text, NSString *sym, void (^tap)(void)) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            b.translatesAutoresizingMaskIntoConstraints = NO;
            [b setTitle:text forState:UIControlStateNormal];
            b.titleLabel.font = [t displayFontOfSize:12 weight:UIFontWeightBold];
            [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
            if (sym.length) {
                [b setImage:[UIImage systemImageNamed:sym withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
                b.tintColor = accent;
                b.imageEdgeInsets = UIEdgeInsetsMake(0, -3, 0, 3);
            }
            b.backgroundColor = nothing ? [t.textPrimary colorWithAlphaComponent:0.08] : (glass ? [UIColor colorWithWhite:1 alpha:0.10] : [accent colorWithAlphaComponent:0.13]);
            b.layer.cornerRadius = 14;
            b.layer.cornerCurve = kCACornerCurveContinuous;
            b.layer.borderWidth = 0.8;
            b.layer.borderColor = (nothing ? t.hairline : [accent colorWithAlphaComponent:0.26]).CGColor;
            b.contentEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 10);
            [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
                [[UISelectionFeedbackGenerator new] selectionChanged];
                if (tap) tap();
            }] forControlEvents:UIControlEventTouchUpInside];
            return b;
        };

        UIButton *fontChip = mkHeaderChip(@"Aa", nil, onTapFonts);
        fontChip.accessibilityLabel = CLDL(@"Шрифт");
        UIButton *allChip = mkHeaderChip(CLDL(@"Ещё"), @"slider.horizontal.3", onTapSettings);
        allChip.accessibilityLabel = CLDL(@"Настройки оформления");

        // 2. 4-Column Visual Theme Mini-Cards (Material | Glass | Nothing | New Year)
        UIStackView *themeRow = [UIStackView new];
        themeRow.axis = UILayoutConstraintAxisHorizontal;
        themeRow.distribution = UIStackViewDistributionFillEqually;
        themeRow.spacing = 7;
        themeRow.translatesAutoresizingMaskIntoConstraints = NO;

        NSArray<NSDictionary *> *themes = @[
            @{ @"t": @"Material", @"s": @"square.grid.2x2.fill",   @"c1": @(0x242038), @"c2": @(0x171425), @"m": @NO },
            @{ @"t": @"Glass",    @"s": @"drop.fill",              @"c1": @(0x223044), @"c2": @(0x111926), @"m": @NO },
            @{ @"t": @"Nothing",  @"s": @"circle.grid.2x2.fill",   @"c1": @(0x18181A), @"c2": @(0x0C0C0E), @"m": @YES },
            @{ @"t": @"New Year", @"s": @"snowflake",              @"c1": @(0x142A40), @"c2": @(0x2A1522), @"m": @NO },
        ];
        for (NSInteger i = 0; i < (NSInteger)themes.count; i++) {
            NSDictionary *th = themes[(NSUInteger)i];
            CLDSignatureThemeTile *tile = [[CLDSignatureThemeTile alloc]
                initWithTitle:th[@"t"]
                       symbol:th[@"s"]
                     topColor:[CLDTheme colorFromHex:[th[@"c1"] unsignedIntValue]]
                     botColor:[CLDTheme colorFromHex:[th[@"c2"] unsignedIntValue]]
                     selected:(designIdx == i)
                    monospace:[th[@"m"] boolValue]];
            NSInteger idx = i;
            [tile addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
                [[UISelectionFeedbackGenerator new] selectionChanged];
                if (onPickDesign) onPickDesign(idx);
            }] forControlEvents:UIControlEventTouchUpInside];
            [themeRow addArrangedSubview:tile];
        }

        // 3. Hairline divider + Accent header + 6 Rounded-Square (Squircle) Swatches
        UIView *sep = [UIView new];
        sep.translatesAutoresizingMaskIntoConstraints = NO;
        sep.backgroundColor = nothing ? t.hairline : [UIColor colorWithWhite:1 alpha:0.08];

        UILabel *accCaption = [UILabel new];
        accCaption.text = CLDL(@"Акцентный цвет");
        accCaption.font = [t bodyFontOfSize:12 weight:UIFontWeightSemibold];
        accCaption.textColor = t.textMuted;
        accCaption.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *accPill = [UILabel new];
        accPill.text = [NSString stringWithFormat:@"  %@  ", accentName.length ? accentName : CLDL(@"Облако")];
        accPill.font = [t displayFontOfSize:11 weight:UIFontWeightBold];
        accPill.textColor = accent;
        accPill.backgroundColor = [accent colorWithAlphaComponent:nothing ? 0.10 : 0.15];
        accPill.layer.cornerRadius = 9;
        accPill.layer.cornerCurve = kCACornerCurveContinuous;
        accPill.clipsToBounds = YES;
        accPill.translatesAutoresizingMaskIntoConstraints = NO;

        UIStackView *swatches = [UIStackView new];
        swatches.axis = UILayoutConstraintAxisHorizontal;
        swatches.distribution = UIStackViewDistributionEqualSpacing;
        swatches.alignment = UIStackViewAlignmentCenter;
        swatches.translatesAutoresizingMaskIntoConstraints = NO;

        // Order: Cloud (4), Purple (1), Blue (2), Green (0), Amber (3), Custom (6)
        const NSInteger swRows[] = { 4, 1, 2, 0, 3, 6 };
        const uint32_t swC1[]    = { 0x7C3AED, 0xDB2777, 0x2563EB, 0x059669, 0xD97706, 0xEC4899 };
        const uint32_t swC2[]    = { 0xA78BFA, 0xF472B6, 0x60A5FA, 0x34D399, 0xFBBF24, 0x38BDF8 };
        NSArray<NSString *> *swNames = @[CLDL(@"Облако"), CLDL(@"Фиолетовый"), CLDL(@"Синий"), CLDL(@"Зелёный"), CLDL(@"Янтарный"), CLDL(@"Свой цвет")];
        NSMutableArray<NSLayoutConstraint *> *szList = [NSMutableArray arrayWithCapacity:12];
        for (int i = 0; i < 6; i++) {
            NSInteger row = swRows[i];
            BOOL chosen = (accentIdx == row);
            CLDSignatureSquircleSwatch *sw = [[CLDSignatureSquircleSwatch alloc]
                initWithColor1:[CLDTheme colorFromHex:swC1[i]]
                        color2:[CLDTheme colorFromHex:swC2[i]]
                        chosen:chosen
                      isCustom:(row == 6)];
            sw.isAccessibilityElement = YES;
            sw.accessibilityLabel = swNames[(NSUInteger)i];
            sw.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
            NSLayoutConstraint *wc = [sw.widthAnchor constraintEqualToConstant:38];
            NSLayoutConstraint *hc = [sw.heightAnchor constraintEqualToConstant:38];
            wc.active = YES; hc.active = YES;
            [szList addObject:wc]; [szList addObject:hc];
            [sw addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
                [[UISelectionFeedbackGenerator new] selectionChanged];
                if (onPickAccent) onPickAccent(row);
            }] forControlEvents:UIControlEventTouchUpInside];
            [swatches addArrangedSubview:sw];
        }
        _swatchSizeConstraints = szList;

        for (UIView *v in @[icBadge, title, fontChip, allChip, themeRow, sep, accCaption, accPill, swatches]) [self addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [icBadge.topAnchor constraintEqualToAnchor:self.topAnchor constant:14],
            [icBadge.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],

            [allChip.centerYAnchor constraintEqualToAnchor:icBadge.centerYAnchor],
            [allChip.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [allChip.heightAnchor constraintEqualToConstant:28],

            [fontChip.centerYAnchor constraintEqualToAnchor:icBadge.centerYAnchor],
            [fontChip.trailingAnchor constraintEqualToAnchor:allChip.leadingAnchor constant:-6],
            [fontChip.heightAnchor constraintEqualToConstant:28],

            [title.leadingAnchor constraintEqualToAnchor:icBadge.trailingAnchor constant:10],
            [title.centerYAnchor constraintEqualToAnchor:icBadge.centerYAnchor],
            [title.trailingAnchor constraintLessThanOrEqualToAnchor:fontChip.leadingAnchor constant:-8],

            [themeRow.topAnchor constraintEqualToAnchor:icBadge.bottomAnchor constant:13],
            [themeRow.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [themeRow.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [themeRow.heightAnchor constraintEqualToConstant:62],

            [sep.topAnchor constraintEqualToAnchor:themeRow.bottomAnchor constant:13],
            [sep.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [sep.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [sep.heightAnchor constraintEqualToConstant:0.6],

            [accCaption.topAnchor constraintEqualToAnchor:sep.bottomAnchor constant:11],
            [accCaption.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],

            [accPill.centerYAnchor constraintEqualToAnchor:accCaption.centerYAnchor],
            [accPill.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [accPill.heightAnchor constraintEqualToConstant:20],
            [accCaption.trailingAnchor constraintLessThanOrEqualToAnchor:accPill.leadingAnchor constant:-8],

            [swatches.topAnchor constraintEqualToAnchor:accCaption.bottomAnchor constant:10],
            [swatches.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [swatches.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [swatches.heightAnchor constraintEqualToConstant:40],
            [swatches.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14],
        ]];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    if (W > 40 && fabs(W - _lastWidth) > 1.0) {
        _lastWidth = W;
        CGFloat avail = W - 28.0;
        CGFloat sz = MIN(38.0, MAX(31.0, floor((avail - 35.0) / 6.0)));
        for (NSLayoutConstraint *c in _swatchSizeConstraints) c.constant = sz;
    }
    CLDNewYearApplySnowCap(self, 24, 6.5, CLDNewYearEnabled());
}
@end

#pragma mark - CLDBentoSectionCard (MeowTok Layered Icon-Chip + Soft Corner Glow + Live Micro-Pills)

@implementation CLDBentoSectionCard {
    UIView *_bgClip;
    CAGradientLayer *_bgGrad;
    CAGradientLayer *_cornerGlow;
    CGRect _lastBounds;
}

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                       symbol:(NSString *)symbol
                         tone:(CLDBentoTone)tone
                       layout:(CLDBentoCardLayout)layout
                    badgeText:(NSString *)badgeText
                   liveBadges:(NSArray<NSDictionary *> *)liveBadges {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        CGFloat radius = (layout == CLDBentoCardLayoutHeroWide) ? 26 : 22;
        self.layer.cornerRadius = radius;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.05;

        _bgClip = [UIView new];
        _bgClip.userInteractionEnabled = NO;
        _bgClip.clipsToBounds = YES;
        _bgClip.layer.cornerRadius = radius;
        _bgClip.layer.cornerCurve = kCACornerCurveContinuous;
        _bgClip.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_bgClip];

        _bgGrad = [CAGradientLayer layer];
        _bgGrad.startPoint = CGPointMake(0.0, 0.0);
        _bgGrad.endPoint = CGPointMake(1.0, 1.0);
        [_bgClip.layer addSublayer:_bgGrad];

        _cornerGlow = [CAGradientLayer layer];
        _cornerGlow.type = kCAGradientLayerRadial;
        _cornerGlow.startPoint = CGPointMake(0.10, 0.10);
        _cornerGlow.endPoint = CGPointMake(0.90, 0.90);
        [_bgClip.layer addSublayer:_cornerGlow];

        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        BOOL ny = (t.design == CLDDesignNewYear);

        UIColor *tintAccent = t.accentBright;
        switch (tone) {
            case CLDBentoToneHeroAccent: tintAccent = ny ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent] : t.accentBright; break;
            case CLDBentoToneSapphire:   tintAccent = CLDBentoShiftHue(t.accentBright, -0.08, 0.95, 1.0); break;
            case CLDBentoToneViolet:     tintAccent = CLDBentoShiftHue(t.accentBright,  0.10, 0.92, 0.98); break;
            case CLDBentoToneEmerald:    tintAccent = [CLDTheme colorFromHex:0x34D399]; break;
            case CLDBentoToneAmber:      tintAccent = [CLDTheme colorFromHex:0xF472B6]; break;
            case CLDBentoToneGold:       tintAccent = [CLDTheme colorFromHex:0xFBBF24]; break;
            case CLDBentoToneDark:
            default:                     tintAccent = t.accentBright; break;
        }
        if (nothing) tintAccent = t.textPrimary;

        UIColor *c1, *c2, *borderC, *glowC, *icBg, *icBorder, *icTint;
        if (nothing) {
            BOOL hi = (tone == CLDBentoToneHeroAccent);
            c1 = hi ? CLDBentoMix(t.surface, t.textPrimary, 0.10) : t.surface;
            c2 = hi ? CLDBentoMix(t.surface, t.textPrimary, 0.04) : t.surface;
            borderC = hi ? [t.textPrimary colorWithAlphaComponent:0.42] : t.hairline;
            glowC = [t.textPrimary colorWithAlphaComponent:hi ? 0.08 : 0.0];
            icBg = [t.textPrimary colorWithAlphaComponent:hi ? 0.16 : 0.08];
            icBorder = [t.textPrimary colorWithAlphaComponent:hi ? 0.42 : 0.18];
            icTint = t.textPrimary;
        } else if (glass) {
            BOOL hi = (tone == CLDBentoToneHeroAccent);
            c1 = hi ? [tintAccent colorWithAlphaComponent:0.25] : [UIColor colorWithWhite:1 alpha:0.09];
            c2 = hi ? [tintAccent colorWithAlphaComponent:0.11] : [UIColor colorWithWhite:1 alpha:0.05];
            borderC = hi ? [tintAccent colorWithAlphaComponent:0.55] : [UIColor colorWithWhite:1 alpha:0.18];
            glowC = [tintAccent colorWithAlphaComponent:hi ? 0.28 : 0.14];
            icBg = [tintAccent colorWithAlphaComponent:hi ? 0.30 : 0.18];
            icBorder = [tintAccent colorWithAlphaComponent:hi ? 0.65 : 0.34];
            icTint = hi ? UIColor.whiteColor : tintAccent;
        } else if (tone == CLDBentoToneHeroAccent) {
            c1 = CLDBentoMix(t.surface2 ?: t.surface, tintAccent, 0.28);
            c2 = CLDBentoMix(t.surface, tintAccent, 0.12);
            borderC = [tintAccent colorWithAlphaComponent:0.52];
            glowC = [tintAccent colorWithAlphaComponent:0.32];
            icBg = tintAccent;
            icBorder = [tintAccent colorWithAlphaComponent:0.90];
            icTint = ny ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().bg0] : (t.accentPillFg ?: t.bg);
        } else {
            CGFloat mixTop = (tone == CLDBentoToneDark) ? 0.06 : 0.14;
            c1 = CLDBentoMix(t.surface2 ?: t.surface, tintAccent, mixTop);
            c2 = CLDBentoMix(t.surface, t.bg, 0.22);
            borderC = [tintAccent colorWithAlphaComponent:(tone == CLDBentoToneGold ? 0.48 : 0.22)];
            glowC = [tintAccent colorWithAlphaComponent:0.18];
            icBg = [tintAccent colorWithAlphaComponent:0.16];
            icBorder = [tintAccent colorWithAlphaComponent:0.34];
            icTint = tintAccent;
        }

        _bgGrad.colors = @[(id)c1.CGColor, (id)c2.CGColor];
        _cornerGlow.colors = @[(id)glowC.CGColor, (id)UIColor.clearColor.CGColor];
        self.layer.borderColor = borderC.CGColor;

        CGFloat icSize = (layout == CLDBentoCardLayoutGrid) ? 36 : 42;
        CGFloat icPt   = (layout == CLDBentoCardLayoutGrid) ? 16.5 : 19;
        UIView *icBox = CLDSignatureIconBadge(symbol ?: @"sparkles", icSize, icPt, icTint, icBg, icBorder, nil);

        UILabel *titleLbl = [UILabel new];
        titleLbl.text = title;
        titleLbl.font = [t displayFontOfSize:(layout == CLDBentoCardLayoutHeroWide ? 18 : 15.5) weight:UIFontWeightBold];
        titleLbl.textColor = t.textPrimary;
        titleLbl.numberOfLines = 1;
        titleLbl.adjustsFontSizeToFitWidth = YES;
        titleLbl.minimumScaleFactor = 0.78;
        titleLbl.userInteractionEnabled = NO;
        titleLbl.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *subLbl = [UILabel new];
        subLbl.text = subtitle;
        subLbl.font = [t bodyFontOfSize:12 weight:UIFontWeightMedium];
        subLbl.textColor = [t.textPrimary colorWithAlphaComponent:0.64];
        subLbl.numberOfLines = (layout == CLDBentoCardLayoutGrid) ? 2 : 1;
        subLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        subLbl.userInteractionEnabled = NO;
        subLbl.translatesAutoresizingMaskIntoConstraints = NO;

        UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]]];
        chev.tintColor = [t.textPrimary colorWithAlphaComponent:0.42];
        chev.contentMode = UIViewContentModeScaleAspectFit;
        chev.userInteractionEnabled = NO;
        chev.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *pillLbl = nil;
        if (badgeText.length) {
            pillLbl = [UILabel new];
            pillLbl.text = [NSString stringWithFormat:@"  %@  ", badgeText];
            pillLbl.font = [t displayFontOfSize:10.5 weight:UIFontWeightBold];
            pillLbl.textColor = tintAccent;
            pillLbl.backgroundColor = [tintAccent colorWithAlphaComponent:nothing ? 0.10 : 0.16];
            pillLbl.layer.cornerRadius = 9;
            pillLbl.layer.cornerCurve = kCACornerCurveContinuous;
            pillLbl.clipsToBounds = YES;
            pillLbl.userInteractionEnabled = NO;
            pillLbl.translatesAutoresizingMaskIntoConstraints = NO;
        }

        [self addSubview:icBox];
        [self addSubview:titleLbl];
        [self addSubview:subLbl];
        [self addSubview:chev];
        if (pillLbl) [self addSubview:pillLbl];

        [NSLayoutConstraint activateConstraints:@[
            [_bgClip.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_bgClip.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_bgClip.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_bgClip.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        ]];

        if (layout == CLDBentoCardLayoutHeroWide) {
            UIStackView *chipsRow = [UIStackView new];
            chipsRow.axis = UILayoutConstraintAxisHorizontal;
            chipsRow.spacing = 6;
            chipsRow.distribution = UIStackViewDistributionFillProportionally;
            chipsRow.userInteractionEnabled = NO;
            chipsRow.translatesAutoresizingMaskIntoConstraints = NO;

            for (NSDictionary *b in liveBadges) {
                BOOL active = [b[@"active"] boolValue];
                UIView *chip = [UIView new];
                chip.layer.cornerRadius = 11;
                chip.layer.cornerCurve = kCACornerCurveContinuous;
                chip.layer.borderWidth = 0.8;
                chip.backgroundColor = active
                    ? [tintAccent colorWithAlphaComponent:nothing ? 0.16 : 0.22]
                    : [(t.bg ?: t.surface) colorWithAlphaComponent:0.42];
                chip.layer.borderColor = (active
                    ? [tintAccent colorWithAlphaComponent:0.55]
                    : [UIColor colorWithWhite:1 alpha:0.10]).CGColor;

                UIView *dot = [UIView new];
                dot.layer.cornerRadius = 2.5;
                dot.backgroundColor = active ? [CLDTheme colorFromHex:0x34D399] : [t.textMuted colorWithAlphaComponent:0.45];
                dot.translatesAutoresizingMaskIntoConstraints = NO;

                UILabel *cl = [UILabel new];
                cl.text = b[@"title"] ?: @"";
                cl.font = [t displayFontOfSize:11 weight:UIFontWeightSemibold];
                cl.textColor = active ? t.textPrimary : t.textMuted;
                cl.adjustsFontSizeToFitWidth = YES;
                cl.minimumScaleFactor = 0.72;
                cl.translatesAutoresizingMaskIntoConstraints = NO;

                [chip addSubview:dot]; [chip addSubview:cl];
                [NSLayoutConstraint activateConstraints:@[
                    [chip.heightAnchor constraintEqualToConstant:23],
                    [dot.leadingAnchor constraintEqualToAnchor:chip.leadingAnchor constant:7],
                    [dot.centerYAnchor constraintEqualToAnchor:chip.centerYAnchor],
                    [dot.widthAnchor constraintEqualToConstant:5],
                    [dot.heightAnchor constraintEqualToConstant:5],
                    [cl.leadingAnchor constraintEqualToAnchor:dot.trailingAnchor constant:5],
                    [cl.trailingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:-7],
                    [cl.centerYAnchor constraintEqualToAnchor:chip.centerYAnchor],
                ]];
                [chipsRow addArrangedSubview:chip];
            }
            [self addSubview:chipsRow];

            [NSLayoutConstraint activateConstraints:@[
                [self.heightAnchor constraintEqualToConstant:118],
                [icBox.topAnchor constraintEqualToAnchor:self.topAnchor constant:16],
                [icBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:15],

                [chev.centerYAnchor constraintEqualToAnchor:icBox.centerYAnchor],
                [chev.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
                [chev.widthAnchor constraintEqualToConstant:10],

                [titleLbl.leadingAnchor constraintEqualToAnchor:icBox.trailingAnchor constant:12],
                [titleLbl.trailingAnchor constraintLessThanOrEqualToAnchor:chev.leadingAnchor constant:-8],
                [titleLbl.topAnchor constraintEqualToAnchor:icBox.topAnchor constant:1],

                [subLbl.leadingAnchor constraintEqualToAnchor:titleLbl.leadingAnchor],
                [subLbl.trailingAnchor constraintLessThanOrEqualToAnchor:chev.leadingAnchor constant:-8],
                [subLbl.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:2],

                [chipsRow.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:15],
                [chipsRow.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-15],
                [chipsRow.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14],
            ]];
        } else if (layout == CLDBentoCardLayoutRibbon) {
            NSMutableArray *cs = [@[
                [self.heightAnchor constraintEqualToConstant:74],
                [icBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
                [icBox.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],

                [chev.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-15],
                [chev.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
                [chev.widthAnchor constraintEqualToConstant:10],

                [titleLbl.leadingAnchor constraintEqualToAnchor:icBox.trailingAnchor constant:12],
                [titleLbl.bottomAnchor constraintEqualToAnchor:self.centerYAnchor constant:-1],

                [subLbl.leadingAnchor constraintEqualToAnchor:titleLbl.leadingAnchor],
                [subLbl.topAnchor constraintEqualToAnchor:self.centerYAnchor constant:2],
            ] mutableCopy];
            if (pillLbl) {
                [cs addObjectsFromArray:@[
                    [pillLbl.trailingAnchor constraintEqualToAnchor:chev.leadingAnchor constant:-8],
                    [pillLbl.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
                    [pillLbl.heightAnchor constraintEqualToConstant:20],
                    [titleLbl.trailingAnchor constraintLessThanOrEqualToAnchor:pillLbl.leadingAnchor constant:-8],
                    [subLbl.trailingAnchor constraintLessThanOrEqualToAnchor:pillLbl.leadingAnchor constant:-8],
                ]];
            } else {
                [cs addObjectsFromArray:@[
                    [titleLbl.trailingAnchor constraintLessThanOrEqualToAnchor:chev.leadingAnchor constant:-8],
                    [subLbl.trailingAnchor constraintLessThanOrEqualToAnchor:chev.leadingAnchor constant:-8],
                ]];
            }
            [NSLayoutConstraint activateConstraints:cs];
        } else {
            // CLDBentoCardLayoutGrid (balanced 2-column card)
            NSMutableArray *cs = [@[
                [self.heightAnchor constraintEqualToConstant:112],
                [icBox.topAnchor constraintEqualToAnchor:self.topAnchor constant:13],
                [icBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:13],

                [chev.centerYAnchor constraintEqualToAnchor:icBox.centerYAnchor],
                [chev.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-13],
                [chev.widthAnchor constraintEqualToConstant:9],

                [subLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
                [subLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
                [subLbl.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-13],

                [titleLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
                [titleLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
                [titleLbl.bottomAnchor constraintEqualToAnchor:subLbl.topAnchor constant:-2],
            ] mutableCopy];
            if (pillLbl) {
                [cs addObjectsFromArray:@[
                    [pillLbl.centerYAnchor constraintEqualToAnchor:icBox.centerYAnchor],
                    [pillLbl.trailingAnchor constraintEqualToAnchor:chev.leadingAnchor constant:-6],
                    [pillLbl.leadingAnchor constraintGreaterThanOrEqualToAnchor:icBox.trailingAnchor constant:6],
                    [pillLbl.heightAnchor constraintEqualToConstant:19],
                ]];
            }
            [NSLayoutConstraint activateConstraints:cs];
        }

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
    CLDBentoApplyPressSpring(self, h, 0.965);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGRectEqualToRect(_lastBounds, self.bounds) || self.bounds.size.width < 10) return;
    _lastBounds = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _bgGrad.frame = _bgClip.bounds;
    _cornerGlow.frame = _bgClip.bounds;
    [CATransaction commit];
    CLDNewYearApplySnowCap(self, self.layer.cornerRadius, 6.0, CLDNewYearEnabled());
}
@end

#pragma mark - CLDBentoSystemDock (Unified 3-Segment Utility Bar)

@interface CLDSignatureDockButton : UIControl
@end
@implementation CLDSignatureDockButton
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CLDBentoApplyPressSpring(self, h, 0.93);
}
@end

@implementation CLDBentoSystemDock
- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items onTap:(void (^)(NSInteger))onTap {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        UIColor *accent = nothing ? t.textPrimary : t.accentBright;

        self.backgroundColor = glass ? [UIColor colorWithWhite:1 alpha:0.08] : t.surface;
        self.layer.cornerRadius = 22;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.05;
        self.layer.borderColor = (nothing ? t.hairline : (glass ? [UIColor colorWithWhite:1 alpha:0.18] : [accent colorWithAlphaComponent:0.18])).CGColor;

        UIStackView *row = [UIStackView new];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.distribution = UIStackViewDistributionFill;
        row.alignment = UIStackViewAlignmentFill;
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:row];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:80],
            [row.topAnchor constraintEqualToAnchor:self.topAnchor],
            [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        ]];

        NSMutableArray<UIView *> *buttons = [NSMutableArray array];
        for (NSUInteger i = 0; i < items.count; i++) {
            if (i > 0) {
                UIView *divWrap = [UIView new];
                divWrap.translatesAutoresizingMaskIntoConstraints = NO;
                [divWrap.widthAnchor constraintEqualToConstant:1].active = YES;
                UIView *line = [UIView new];
                line.translatesAutoresizingMaskIntoConstraints = NO;
                line.backgroundColor = nothing ? t.hairline : [UIColor colorWithWhite:1 alpha:0.09];
                [divWrap addSubview:line];
                [NSLayoutConstraint activateConstraints:@[
                    [line.topAnchor constraintEqualToAnchor:divWrap.topAnchor constant:16],
                    [line.bottomAnchor constraintEqualToAnchor:divWrap.bottomAnchor constant:-16],
                    [line.leadingAnchor constraintEqualToAnchor:divWrap.leadingAnchor],
                    [line.trailingAnchor constraintEqualToAnchor:divWrap.trailingAnchor],
                ]];
                [row addArrangedSubview:divWrap];
            }
            NSDictionary *it = items[i];
            CLDSignatureDockButton *btn = [CLDSignatureDockButton new];
            btn.translatesAutoresizingMaskIntoConstraints = NO;
            UIView *badge = CLDSignatureIconBadge(it[@"symbol"] ?: @"circle", 32, 14.5, accent,
                                                  [accent colorWithAlphaComponent:nothing ? 0.08 : 0.14],
                                                  [accent colorWithAlphaComponent:nothing ? 0.20 : 0.26], nil);

            UILabel *lbl = [UILabel new];
            lbl.text = it[@"title"] ?: @"";
            lbl.font = [t displayFontOfSize:12 weight:UIFontWeightSemibold];
            lbl.textColor = t.textPrimary;
            lbl.textAlignment = NSTextAlignmentCenter;
            lbl.adjustsFontSizeToFitWidth = YES;
            lbl.minimumScaleFactor = 0.78;
            lbl.userInteractionEnabled = NO;
            lbl.translatesAutoresizingMaskIntoConstraints = NO;

            [btn addSubview:badge];
            [btn addSubview:lbl];
            [NSLayoutConstraint activateConstraints:@[
                [badge.centerXAnchor constraintEqualToAnchor:btn.centerXAnchor],
                [badge.topAnchor constraintEqualToAnchor:btn.topAnchor constant:14],
                [lbl.topAnchor constraintEqualToAnchor:badge.bottomAnchor constant:6],
                [lbl.leadingAnchor constraintEqualToAnchor:btn.leadingAnchor constant:4],
                [lbl.trailingAnchor constraintEqualToAnchor:btn.trailingAnchor constant:-4],
            ]];

            btn.isAccessibilityElement = YES;
            btn.accessibilityLabel = it[@"title"] ?: @"";
            btn.accessibilityTraits = UIAccessibilityTraitButton;

            NSInteger idx = (NSInteger)i;
            __block CFTimeInterval lastTap = 0;
            [btn addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
                CFTimeInterval now = CACurrentMediaTime();
                if (now - lastTap < 0.28) return;
                lastTap = now;
                [[UISelectionFeedbackGenerator new] selectionChanged];
                if (onTap) onTap(idx);
            }] forControlEvents:UIControlEventTouchUpInside];

            [row addArrangedSubview:btn];
            [buttons addObject:btn];
        }
        // Equal widths for all dock buttons
        for (NSUInteger i = 1; i < buttons.count; i++) {
            [buttons[i].widthAnchor constraintEqualToAnchor:buttons[0].widthAnchor].active = YES;
        }
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CLDNewYearApplySnowCap(self, 22, 5.5, CLDNewYearEnabled());
}
@end

#pragma mark - CLDBentoFeedHeroCard (Status Chips Left + Mini MeowTok Preview Right)

@implementation CLDBentoFeedHeroCard {
    UIView *_phone;
    CAGradientLayer *_ambientGlow;
    NSArray<UIView *> *_statusRows;
    NSArray<UIView *> *_statusDots;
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

        // Left: 4 live reactive status chips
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
        NSMutableArray *rows = [NSMutableArray array], *dots = [NSMutableArray array], *labels = [NSMutableArray array];
        for (NSString *ttl in titles) {
            UIView *pill = [UIView new];
            pill.layer.cornerRadius = 11;
            pill.layer.cornerCurve = kCACornerCurveContinuous;
            pill.translatesAutoresizingMaskIntoConstraints = NO;
            [pill.heightAnchor constraintEqualToConstant:25].active = YES;

            UIView *dot = [UIView new];
            dot.layer.cornerRadius = 3.5;
            dot.translatesAutoresizingMaskIntoConstraints = NO;

            UILabel *lb = [UILabel new];
            lb.text = ttl;
            lb.font = [t displayFontOfSize:12 weight:UIFontWeightSemibold];
            lb.adjustsFontSizeToFitWidth = YES;
            lb.minimumScaleFactor = 0.78;
            lb.translatesAutoresizingMaskIntoConstraints = NO;

            [pill addSubview:dot]; [pill addSubview:lb];
            [NSLayoutConstraint activateConstraints:@[
                [dot.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:9],
                [dot.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
                [dot.widthAnchor constraintEqualToConstant:7],
                [dot.heightAnchor constraintEqualToConstant:7],
                [lb.leadingAnchor constraintEqualToAnchor:dot.trailingAnchor constant:7],
                [lb.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-8],
                [lb.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
            ]];
            [list addArrangedSubview:pill];
            [rows addObject:pill]; [dots addObject:dot]; [labels addObject:lb];
        }
        _statusRows = rows; _statusDots = dots; _statusLabels = labels;

        // Right: mini MeowTok player preview with Ambient halo & mini notch pill
        _phone = [UIView new];
        _phone.translatesAutoresizingMaskIntoConstraints = NO;
        _phone.backgroundColor = CLDBentoMix(t.bg, nothing ? t.textPrimary : t.accentBright, 0.14);
        _phone.layer.cornerRadius = 18;
        _phone.layer.cornerCurve = kCACornerCurveContinuous;
        _phone.layer.borderWidth = 1.2;
        _phone.layer.borderColor = (nothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.38]).CGColor;
        [self addSubview:_phone];

        _ambientGlow = [CAGradientLayer layer];
        _ambientGlow.cornerRadius = 18;
        _ambientGlow.cornerCurve = kCACornerCurveContinuous;
        _ambientGlow.masksToBounds = YES;
        _ambientGlow.colors = @[
            (id)[(nothing ? t.textPrimary : t.accentBright) colorWithAlphaComponent:0.46].CGColor,
            (id)[(nothing ? t.textMuted : CLDBentoShiftHue(t.accentBright, 0.10, 0.9, 0.9)) colorWithAlphaComponent:0.10].CGColor,
            (id)[(nothing ? t.textPrimary : t.accentBright) colorWithAlphaComponent:0.38].CGColor,
        ];
        _ambientGlow.startPoint = CGPointMake(0.1, 0.0);
        _ambientGlow.endPoint = CGPointMake(0.9, 1.0);
        [_phone.layer addSublayer:_ambientGlow];

        UIView *notch = [UIView new];
        notch.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
        notch.layer.cornerRadius = 4;
        notch.translatesAutoresizingMaskIntoConstraints = NO;

        UIView *prog = [UIView new];
        prog.backgroundColor = [t.accentBright colorWithAlphaComponent:0.85];
        prog.layer.cornerRadius = 1.5;
        prog.translatesAutoresizingMaskIntoConstraints = NO;

        UIView *bar1 = [UIView new]; bar1.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.78]; bar1.layer.cornerRadius = 2.5; bar1.translatesAutoresizingMaskIntoConstraints = NO;
        UIView *bar2 = [UIView new]; bar2.backgroundColor = [t.accentPillBg ?: t.accentBright colorWithAlphaComponent:0.82]; bar2.layer.cornerRadius = 2.5; bar2.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageView *heart = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]]];
        heart.tintColor = t.accentBright; heart.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageView *comm = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"bubble.right.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:10.5 weight:UIImageSymbolWeightBold]]];
        comm.tintColor = [t.textPrimary colorWithAlphaComponent:0.82]; comm.translatesAutoresizingMaskIntoConstraints = NO;
        for (UIView *v in @[notch, bar1, bar2, prog, heart, comm]) [_phone addSubview:v];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:144],
            [list.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [list.trailingAnchor constraintEqualToAnchor:_phone.leadingAnchor constant:-14],
            [list.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],

            [_phone.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [_phone.topAnchor constraintEqualToAnchor:self.topAnchor constant:14],
            [_phone.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14],
            [_phone.widthAnchor constraintEqualToConstant:88],

            [notch.topAnchor constraintEqualToAnchor:_phone.topAnchor constant:7],
            [notch.centerXAnchor constraintEqualToAnchor:_phone.centerXAnchor],
            [notch.widthAnchor constraintEqualToConstant:28],
            [notch.heightAnchor constraintEqualToConstant:8],

            [prog.leadingAnchor constraintEqualToAnchor:_phone.leadingAnchor constant:8],
            [prog.trailingAnchor constraintEqualToAnchor:_phone.trailingAnchor constant:-8],
            [prog.bottomAnchor constraintEqualToAnchor:_phone.bottomAnchor constant:-7],
            [prog.heightAnchor constraintEqualToConstant:3],

            [comm.trailingAnchor constraintEqualToAnchor:_phone.trailingAnchor constant:-8],
            [comm.bottomAnchor constraintEqualToAnchor:prog.topAnchor constant:-10],
            [heart.trailingAnchor constraintEqualToAnchor:comm.trailingAnchor],
            [heart.bottomAnchor constraintEqualToAnchor:comm.topAnchor constant:-8],

            [bar2.leadingAnchor constraintEqualToAnchor:_phone.leadingAnchor constant:8],
            [bar2.bottomAnchor constraintEqualToAnchor:prog.topAnchor constant:-9],
            [bar2.widthAnchor constraintEqualToConstant:44],
            [bar2.heightAnchor constraintEqualToConstant:5],

            [bar1.leadingAnchor constraintEqualToAnchor:bar2.leadingAnchor],
            [bar1.bottomAnchor constraintEqualToAnchor:bar2.topAnchor constant:-5],
            [bar1.widthAnchor constraintEqualToConstant:30],
            [bar1.heightAnchor constraintEqualToConstant:5],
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
                !UIAccessibilityIsReduceMotionEnabled() &&
                (UIApplication.sharedApplication.applicationState != UIApplicationStateBackground);
    if (want) {
        if (![_ambientGlow animationForKey:@"cld.pulse"]) {
            CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
            pulse.fromValue = @0.52;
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
    _phone.layer.shadowOpacity = ambient ? (nothing ? 0.25 : 0.48) : 0.0;
    _phone.layer.shadowRadius = 11;
    _phone.layer.shadowOffset = CGSizeZero;
    _phone.layer.shadowPath = (ambient && _phone.bounds.size.width > 4)
        ? [UIBezierPath bezierPathWithRoundedRect:_phone.bounds cornerRadius:18].CGPath
        : nil;

    BOOL states[4] = { ambient, hideAds, sponsor, downloads };
    for (int i = 0; i < 4; i++) {
        BOOL on = states[i];
        _statusRows[i].backgroundColor = on
            ? [activeTone colorWithAlphaComponent:(nothing ? 0.12 : 0.16)]
            : [(t.surface2 ?: t.bg) colorWithAlphaComponent:0.45];
        _statusDots[i].backgroundColor = on
            ? (nothing ? t.textPrimary : [CLDTheme colorFromHex:0x34D399])
            : [t.textMuted colorWithAlphaComponent:0.42];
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
        self.layer.cornerRadius = 20;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.05;
        self.layer.borderColor = (nothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.20]).CGColor;

        UIView *icBox = CLDSignatureIconBadge(symbol ?: @"circle", 36, 16, tone,
                                              [tone colorWithAlphaComponent:(nothing ? 0.10 : 0.16)],
                                              [tone colorWithAlphaComponent:(nothing ? 0.22 : 0.30)], nil);

        UILabel *ttl = [UILabel new];
        ttl.text = title;
        ttl.font = [t displayFontOfSize:14.5 weight:UIFontWeightBold];
        ttl.textColor = t.textPrimary;
        ttl.adjustsFontSizeToFitWidth = YES;
        ttl.minimumScaleFactor = 0.80;
        ttl.userInteractionEnabled = NO;
        ttl.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *val = [UILabel new];
        val.text = value;
        val.font = [t bodyFontOfSize:12 weight:UIFontWeightSemibold];
        val.textColor = tone;
        val.userInteractionEnabled = NO;
        val.translatesAutoresizingMaskIntoConstraints = NO;

        UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:10 weight:UIImageSymbolWeightBold]]];
        chev.tintColor = [t.textMuted colorWithAlphaComponent:0.60];
        chev.userInteractionEnabled = NO;
        chev.translatesAutoresizingMaskIntoConstraints = NO;

        for (UIView *v in @[icBox, ttl, val, chev]) [self addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:68],
            [icBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12],
            [icBox.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],

            [chev.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
            [chev.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [chev.widthAnchor constraintEqualToConstant:9],

            [ttl.leadingAnchor constraintEqualToAnchor:icBox.trailingAnchor constant:10],
            [ttl.trailingAnchor constraintLessThanOrEqualToAnchor:chev.leadingAnchor constant:-6],
            [ttl.bottomAnchor constraintEqualToAnchor:self.centerYAnchor constant:-1],

            [val.leadingAnchor constraintEqualToAnchor:ttl.leadingAnchor],
            [val.trailingAnchor constraintLessThanOrEqualToAnchor:chev.leadingAnchor constant:-6],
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

        UIView *icWrap = CLDSignatureIconBadge(@"magnifyingglass", 52, 22, tone,
                                               [tone colorWithAlphaComponent:0.12],
                                               [tone colorWithAlphaComponent:0.24], nil);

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
