// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
#import "CLDBentoUI.h"
#import "CLDRowView.h"
#import "CLDShapes.h"
#import "CLDNewYearTheme.h"
#import "CLDKonata.h"
#import "CLDLoc.h"
#import <objc/runtime.h>
#import <math.h>

static UIColor *CLDBentoBlend(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1;
    CGFloat r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [[UIColor alloc] initWithRed:r1 + (r2 - r1) * t
                                  green:g1 + (g2 - g1) * t
                                   blue:b1 + (b2 - b1) * t
                                  alpha:a1 + (a2 - a1) * t];
}

static UIColor *CLDBentoShiftHue(UIColor *c, CGFloat hueDelta, CGFloat satMul, CGFloat briMul) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    if ([c getHue:&h saturation:&s brightness:&b alpha:&a]) {
        h = fmod(h + hueDelta + 1.0, 1.0);
        s = MIN(1.0, MAX(0.0, s * satMul));
        b = MIN(1.0, MAX(0.0, b * briMul));
        return [[UIColor alloc] initWithHue:h saturation:s brightness:b alpha:a];
    }
    return c;
}

static void CLDBentoApplyGlassIfNeeded(UIView *host, CGFloat radius, UIColor * _Nullable tint) {
    CLDTheme *t = CLDTheme.shared;
    if (t.design != CLDDesignGlass) return;
    // Lightweight frosted glass veil (avoids spawning 13+ live CABackdropLayer passes inside UIScrollView).
    UIView *veil = [[UIView alloc] initWithFrame:host.bounds];
    veil.layer.name = @"cld.bentoGlassVeil";
    veil.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    veil.backgroundColor = tint ? [tint colorWithAlphaComponent:0.14] : [[UIColor alloc] initWithWhite:1.0 alpha:0.06];
    veil.layer.cornerRadius = radius;
    veil.layer.cornerCurve = kCACornerCurveContinuous;
    veil.layer.borderWidth = 0.75;
    veil.layer.borderColor = [[UIColor alloc] initWithWhite:1.0 alpha:0.18].CGColor;
    veil.clipsToBounds = YES;
    veil.userInteractionEnabled = NO;
    [host insertSubview:veil atIndex:0];
}

static UIImage *CLDBentoCachedKonata(void) {
    static UIImage *img = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        img = CLDKonataBuiltinImage();
    });
    return img;
}

// MARK: - Custom Art Subviews (Konata Wave, Scallop Watermark, Crossed Ads, Sun Burst)

@interface CLDKonataWaveArtView : UIView
- (instancetype)initWithBannerStyle:(BOOL)bannerStyle;
- (void)applyWaveColor:(UIColor *)color;
@end

@implementation CLDKonataWaveArtView {
    CAShapeLayer *_wave;
    NSMutableArray<UIImageView *> *_sprites;
    BOOL _bannerStyle;
}

- (instancetype)initWithBannerStyle:(BOOL)bannerStyle {
    if ((self = [super initWithFrame:CGRectZero])) {
        _bannerStyle = bannerStyle;
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;
        self.backgroundColor = UIColor.clearColor;

        _wave = [CAShapeLayer layer];
        _wave.name = @"cld.bentoKonataWave";
        _wave.fillColor = UIColor.clearColor.CGColor;
        _wave.lineWidth = bannerStyle ? 2.4 : 2.2;
        _wave.lineCap = kCALineCapRound;
        _wave.lineJoin = kCALineJoinRound;
        [self.layer addSublayer:_wave];

        _sprites = [NSMutableArray array];
        UIImage *kImg = CLDBentoCachedKonata();
        NSUInteger count = bannerStyle ? 2 : 3;
        for (NSUInteger i = 0; i < count; i++) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:kImg];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.userInteractionEnabled = NO;
            [self addSubview:iv];
            [_sprites addObject:iv];
        }
    }
    return self;
}

- (void)applyWaveColor:(UIColor *)color {
    _wave.strokeColor = [color colorWithAlphaComponent:0.82].CGColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    CGFloat H = self.bounds.size.height;
    if (W < 4 || H < 4) return;

    CGFloat waveY = _bannerStyle ? (H * 0.78) : (H * 0.56);
    CGFloat amp = _bannerStyle ? 3.2 : 3.0;
    CGFloat period = _bannerStyle ? 24.0 : 20.0;
    CGFloat startX = _bannerStyle ? (W * 0.14) : 6.0;
    CGFloat endX = W - 6.0;

    UIBezierPath *p = [UIBezierPath bezierPath];
    for (CGFloat x = startX; x <= endX; x += 2.0) {
        CGFloat y = waveY + sin((x - startX) / period * M_PI * 2.0) * amp;
        if (x == startX) [p moveToPoint:CGPointMake(x, y)];
        else [p addLineToPoint:CGPointMake(x, y)];
    }
    _wave.frame = self.bounds;
    _wave.path = p.CGPath;

    if (_bannerStyle && _sprites.count >= 2) {
        // Right-side Konata pair on soft wave (matching Screenshot 2 «Приколы» banner)
        _sprites[0].transform = CGAffineTransformIdentity;
        _sprites[0].frame = CGRectMake(W * 0.14, H * 0.14, 30, 30);
        _sprites[0].transform = CGAffineTransformMakeRotation(-0.22);
        _sprites[0].alpha = 0.72;

        _sprites[1].transform = CGAffineTransformIdentity;
        _sprites[1].frame = CGRectMake(W * 0.42, waveY - 38, 46, 46);
        _sprites[1].transform = CGAffineTransformMakeRotation(0.05);
        _sprites[1].alpha = 1.0;
    } else if (_sprites.count >= 3) {
        // 3 Konata sprites bobbing on wave (matching Screenshot 1 «Конаты» toggle tile)
        _sprites[0].transform = CGAffineTransformIdentity;
        _sprites[0].frame = CGRectMake(12, 12, 24, 24);
        _sprites[0].transform = CGAffineTransformMakeRotation(-0.18);
        _sprites[0].alpha = 0.85;

        _sprites[1].transform = CGAffineTransformIdentity;
        _sprites[1].frame = CGRectMake(W * 0.24, waveY - 30, 36, 36);
        _sprites[1].transform = CGAffineTransformMakeRotation(0.04);
        _sprites[1].alpha = 1.0;

        _sprites[2].transform = CGAffineTransformIdentity;
        _sprites[2].frame = CGRectMake(W * 0.52, 10, 32, 32);
        _sprites[2].transform = CGAffineTransformMakeRotation(0.32);
        _sprites[2].alpha = 0.92;
    }
}
@end

@interface CLDCrossedAdsArtView : UIView
- (void)applyTint:(UIColor *)color;
@end

@implementation CLDCrossedAdsArtView {
    UILabel *_adsLbl;
    CAShapeLayer *_slash;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.clearColor;
        _adsLbl = [UILabel new];
        _adsLbl.text = @"Ads";
        _adsLbl.font = [CLDTheme.shared displayFontOfSize:48 weight:UIFontWeightBlack];
        _adsLbl.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_adsLbl];

        _slash = [CAShapeLayer layer];
        _slash.name = @"cld.adsSlash";
        _slash.lineWidth = 7.0;
        _slash.lineCap = kCALineCapRound;
        [self.layer addSublayer:_slash];
    }
    return self;
}

- (void)applyTint:(UIColor *)color {
    _adsLbl.textColor = [color colorWithAlphaComponent:0.24];
    _slash.strokeColor = [color colorWithAlphaComponent:0.32].CGColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    CGFloat H = self.bounds.size.height;
    _adsLbl.frame = CGRectMake(0, H * 0.14, W, H * 0.72);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(W * 0.08, H * 0.26)];
    [p addLineToPoint:CGPointMake(W * 0.92, H * 0.86)];
    _slash.frame = self.bounds;
    _slash.path = p.CGPath;
}
@end

@interface CLDScallopRingLayerView : UIView
@property (nonatomic, assign) BOOL filled;
@property (nonatomic, assign) NSInteger lobes;
- (void)applyColor:(UIColor *)color strokeAlpha:(CGFloat)sa fillAlpha:(CGFloat)fa;
@end

@implementation CLDScallopRingLayerView {
    CAShapeLayer *_ring;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.clearColor;
        _lobes = 10;
        _ring = [CAShapeLayer layer];
        _ring.name = @"cld.scallopRing";
        _ring.lineWidth = 2.0;
        [self.layer addSublayer:_ring];
    }
    return self;
}

- (void)applyColor:(UIColor *)color strokeAlpha:(CGFloat)sa fillAlpha:(CGFloat)fa {
    _ring.strokeColor = [color colorWithAlphaComponent:sa].CGColor;
    _ring.fillColor = (fa > 0.001) ? [color colorWithAlphaComponent:fa].CGColor : UIColor.clearColor.CGColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.width < 4 || self.bounds.size.height < 4) return;
    _ring.frame = self.bounds;
    _ring.path = [CLDShapes sparkPathInRect:CGRectInset(self.bounds, 2, 2) lobes:_lobes amplitude:0.065].CGPath;
}
@end

// MARK: - 1. CLDBentoQuickLinksBar (Канал | Патчер | GitHub)

@implementation CLDBentoQuickLinksBar {
    void (^_onTap)(NSUInteger);
    NSMutableArray<UIButton *> *_buttons;
    CFTimeInterval _lastTap;
}

- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items onTap:(void (^)(NSUInteger))onTap {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        _onTap = [onTap copy];
        _buttons = [NSMutableArray array];

        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        BOOL ny = (t.design == CLDDesignNewYear);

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
            [row.heightAnchor constraintEqualToConstant:44],
        ]];

        for (NSUInteger i = 0; i < items.count; i++) {
            NSDictionary *item = items[i];
            NSString *title = item[@"title"] ?: @"";
            BOOL accentHi = [item[@"highlight"] boolValue];

            UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
            btn.tag = (NSInteger)i;
            btn.translatesAutoresizingMaskIntoConstraints = NO;
            btn.layer.cornerRadius = 22;
            btn.layer.cornerCurve = kCACornerCurveContinuous;
            btn.clipsToBounds = YES;
            [btn setTitle:title forState:UIControlStateNormal];
            btn.titleLabel.font = nothing
                ? [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightBold]
                : [t displayFontOfSize:15 weight:UIFontWeightBold];
            btn.titleLabel.adjustsFontSizeToFitWidth = YES;
            btn.titleLabel.minimumScaleFactor = 0.80;
            btn.contentEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 10);

            if (nothing) {
                btn.backgroundColor = accentHi ? t.textPrimary : t.surface;
                [btn setTitleColor:(accentHi ? t.bg : t.textPrimary) forState:UIControlStateNormal];
                btn.layer.borderWidth = 1.0;
                btn.layer.borderColor = (accentHi ? t.textPrimary : t.hairline).CGColor;
            } else if (glass) {
                btn.backgroundColor = accentHi
                    ? [t.accentBright colorWithAlphaComponent:0.86]
                    : [UIColor colorWithWhite:1 alpha:0.11];
                [btn setTitleColor:(accentHi ? t.controlOnFg : t.textPrimary) forState:UIControlStateNormal];
                btn.layer.borderWidth = 1.0;
                btn.layer.borderColor = [UIColor colorWithWhite:1 alpha:(accentHi ? 0.36 : 0.18)].CGColor;
            } else if (ny) {
                CLDNewYearPalette pal = CLDNewYearCurrentPalette();
                UIColor *gold = [CLDTheme colorFromHex:pal.accent];
                UIColor *surf = [CLDTheme colorFromHex:pal.surface];
                btn.backgroundColor = accentHi ? gold : surf;
                [btn setTitleColor:(accentHi ? [CLDTheme colorFromHex:pal.bg0] : [CLDTheme colorFromHex:pal.textPrimary]) forState:UIControlStateNormal];
                btn.layer.borderWidth = 1.0;
                btn.layer.borderColor = [gold colorWithAlphaComponent:(accentHi ? 0.9 : 0.35)].CGColor;
            } else {
                // Material 3: deep blue/indigo tonal pills for first two, bright pastel accent pill for highlight
                if (accentHi) {
                    btn.backgroundColor = t.accentPillBg ?: t.accentBright;
                    [btn setTitleColor:(t.accentPillFg ?: t.bg) forState:UIControlStateNormal];
                    btn.layer.borderWidth = 0;
                } else {
                    UIColor *base = (i == 1)
                        ? CLDBentoBlend(t.surface2 ?: t.surface, CLDBentoShiftHue(t.accentBright, 0.08, 0.85, 0.72), 0.36)
                        : CLDBentoBlend(t.surface2 ?: t.surface, t.accentBright, 0.24);
                    btn.backgroundColor = base;
                    [btn setTitleColor:t.textPrimary forState:UIControlStateNormal];
                    btn.layer.borderWidth = 0.8;
                    btn.layer.borderColor = [t.accentBright colorWithAlphaComponent:0.20].CGColor;
                }
            }

            btn.accessibilityLabel = title;
            [btn addTarget:self action:@selector(linkDown:) forControlEvents:UIControlEventTouchDown];
            [btn addTarget:self action:@selector(linkUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
            [btn addTarget:self action:@selector(linkTap:) forControlEvents:UIControlEventTouchUpInside];
            [row addArrangedSubview:btn];
            [_buttons addObject:btn];
        }
    }
    return self;
}

- (void)linkDown:(UIButton *)b {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    [UIView animateWithDuration:0.10 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        b.transform = CGAffineTransformMakeScale(0.95, 0.95);
    } completion:nil];
}

- (void)linkUp:(UIButton *)b {
    if (UIAccessibilityIsReduceMotionEnabled()) { b.transform = CGAffineTransformIdentity; return; }
    [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.70 initialSpringVelocity:0.5
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ b.transform = CGAffineTransformIdentity; } completion:nil];
}

- (void)linkTap:(UIButton *)b {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastTap < 0.26) return;
    _lastTap = now;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (_onTap) _onTap((NSUInteger)b.tag);
}
@end

// MARK: - 2. CLDBentoQuickToggleTile (Roomy 2×2 Quick Toggle Tile + Feed 2-col Tiles)

@implementation CLDBentoQuickToggleTile {
    CLDBentoTileArt _art;
    BOOL _subtleActiveFill;
    BOOL _toggleOnLeft;
    CLDSealToggle *_toggle;
    UILabel *_titleLbl;
    UILabel *_subLbl;
    UIImageView *_watermark;
    CLDScallopRingLayerView *_scallopRing;
    CLDKonataWaveArtView *_konataWave;
    CLDCrossedAdsArtView *_adsArt;
    CFTimeInterval _lastTap;
}

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                       symbol:(NSString *)symbol
                          art:(CLDBentoTileArt)art
                           on:(BOOL)on
             subtleActiveFill:(BOOL)subtleActiveFill
                 toggleOnLeft:(BOOL)toggleOnLeft {
    if ((self = [super initWithFrame:CGRectZero])) {
        _art = art;
        _on = on;
        _subtleActiveFill = subtleActiveFill;
        _toggleOnLeft = toggleOnLeft;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 24;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        CLDBentoApplyGlassIfNeeded(self, 24, nil);

        // Background art layer (clipped cleanly inside card)
        if (art == CLDBentoTileArtKonataWave) {
            _konataWave = [[CLDKonataWaveArtView alloc] initWithBannerStyle:NO];
            _konataWave.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:_konataWave];
            [NSLayoutConstraint activateConstraints:@[
                [_konataWave.topAnchor constraintEqualToAnchor:self.topAnchor],
                [_konataWave.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
                [_konataWave.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
                [_konataWave.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            ]];
        } else if (art == CLDBentoTileArtCrossedAds) {
            _adsArt = [CLDCrossedAdsArtView new];
            _adsArt.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:_adsArt];
            [NSLayoutConstraint activateConstraints:@[
                [_adsArt.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:14],
                [_adsArt.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:16],
                [_adsArt.widthAnchor constraintEqualToConstant:118],
                [_adsArt.heightAnchor constraintEqualToConstant:88],
            ]];
        } else {
            BOOL isSun = (art == CLDBentoTileArtSunBurst);
            if (!isSun) {
                _scallopRing = [CLDScallopRingLayerView new];
                _scallopRing.lobes = 10;
                _scallopRing.translatesAutoresizingMaskIntoConstraints = NO;
                [self addSubview:_scallopRing];
                [NSLayoutConstraint activateConstraints:@[
                    [_scallopRing.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:26],
                    [_scallopRing.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:24],
                    [_scallopRing.widthAnchor constraintEqualToConstant:118],
                    [_scallopRing.heightAnchor constraintEqualToConstant:118],
                ]];
            }

            UIImageSymbolConfiguration *wCfg = [UIImageSymbolConfiguration configurationWithPointSize:(isSun ? 74 : 62) weight:UIImageSymbolWeightBold];
            _watermark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:wCfg]];
            _watermark.contentMode = UIViewContentModeScaleAspectFit;
            _watermark.userInteractionEnabled = NO;
            _watermark.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:_watermark];
            if (isSun) {
                [NSLayoutConstraint activateConstraints:@[
                    [_watermark.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:-18],
                    [_watermark.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:20],
                    [_watermark.widthAnchor constraintEqualToConstant:94],
                    [_watermark.heightAnchor constraintEqualToConstant:94],
                ]];
            } else {
                [NSLayoutConstraint activateConstraints:@[
                    [_watermark.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:10],
                    [_watermark.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:12],
                    [_watermark.widthAnchor constraintEqualToConstant:78],
                    [_watermark.heightAnchor constraintEqualToConstant:78],
                ]];
            }
        }

        // Full-size expressive toggle
        _toggle = [CLDSealToggle new];
        _toggle.translatesAutoresizingMaskIntoConstraints = NO;
        _toggle.on = on;
        [_toggle addTarget:self action:@selector(switchValueChanged) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_toggle];

        // Large bold title + clear subtitle
        _titleLbl = [UILabel new];
        _titleLbl.text = title;
        _titleLbl.numberOfLines = 2;
        _titleLbl.adjustsFontSizeToFitWidth = YES;
        _titleLbl.minimumScaleFactor = 0.85;
        _titleLbl.textAlignment = (art == CLDBentoTileArtSunBurst && !toggleOnLeft) ? NSTextAlignmentRight : NSTextAlignmentLeft;
        _titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLbl];

        _subLbl = [UILabel new];
        _subLbl.text = subtitle ?: @"";
        _subLbl.numberOfLines = 2;
        _subLbl.adjustsFontSizeToFitWidth = YES;
        _subLbl.minimumScaleFactor = 0.82;
        _subLbl.textAlignment = _titleLbl.textAlignment;
        _subLbl.hidden = (subtitle.length == 0);
        _subLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_subLbl];

        NSMutableArray<NSLayoutConstraint *> *cs = [NSMutableArray arrayWithObjects:
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:124],
            [_toggle.topAnchor constraintEqualToAnchor:self.topAnchor constant:12],
            [_toggle.widthAnchor constraintEqualToConstant:54],
            [_toggle.heightAnchor constraintEqualToConstant:34],
            [_titleLbl.topAnchor constraintGreaterThanOrEqualToAnchor:_toggle.bottomAnchor constant:6],
            [_titleLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [_titleLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [_subLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [_subLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            nil];

        if (toggleOnLeft) {
            [cs addObject:[_toggle.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12]];
        } else {
            [cs addObject:[_toggle.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12]];
        }

        if (subtitle.length > 0) {
            [cs addObjectsFromArray:@[
                [_subLbl.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-13],
                [_titleLbl.bottomAnchor constraintEqualToAnchor:_subLbl.topAnchor constant:-3],
            ]];
        } else {
            [cs addObject:[_titleLbl.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-15]];
        }
        [NSLayoutConstraint activateConstraints:cs];

        [self addTarget:self action:@selector(pressDown) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(pressUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addTarget:self action:@selector(cardTapped) forControlEvents:UIControlEventTouchUpInside];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = title;
        self.accessibilityHint = subtitle;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        __weak typeof(self) ws = self;
        UIAccessibilityCustomAction *toggleAct = [[UIAccessibilityCustomAction alloc]
            initWithName:CLDL(@"Переключить")
           actionHandler:^BOOL(__unused UIAccessibilityCustomAction *a) {
            CLDBentoQuickToggleTile *s = ws;
            if (!s) return NO;
            [s setOn:!s.on animated:YES];
            if (s.onToggle) s.onToggle(s.on);
            return YES;
        }];
        self.accessibilityCustomActions = @[toggleAct];
        [self applyVisualState];
    }
    return self;
}

- (void)updateSubtitle:(NSString *)subtitle {
    _subLbl.text = subtitle ?: @"";
    _subLbl.hidden = (subtitle.length == 0);
    self.accessibilityHint = subtitle;
}

- (void)setOn:(BOOL)on { [self setOn:on animated:NO]; }
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    [_toggle setOn:on animated:animated];
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{
            [self applyVisualState];
        } completion:nil];
    } else {
        [self applyVisualState];
    }
}

- (void)applyVisualState {
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL glass = (t.design == CLDDesignGlass);
    BOOL ny = (t.design == CLDDesignNewYear);

    _titleLbl.font = [t displayFontOfSize:17.0 weight:UIFontWeightBold];
    _subLbl.font = [t bodyFontOfSize:12.5 weight:UIFontWeightMedium];

    // Expressive bright pastel ON flip on Home (like «Авто огонёк» in Screenshot 1),
    // or rich deep accent fill when _subtleActiveFill is YES (like Feed «Без рекламы» in Screenshot 3).
    if (nothing) {
        self.backgroundColor = _on ? t.textPrimary : t.surface;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = (_on ? t.textPrimary : t.hairline).CGColor;
        UIColor *fg = _on ? t.bg : t.textPrimary;
        _titleLbl.textColor = fg;
        _subLbl.textColor = [fg colorWithAlphaComponent:0.74];
        _watermark.tintColor = [fg colorWithAlphaComponent:0.14];
        [_scallopRing applyColor:fg strokeAlpha:0.18 fillAlpha:0.04];
        [_konataWave applyWaveColor:fg];
        [_adsArt applyTint:fg];
    } else if (glass) {
        self.backgroundColor = _on
            ? [t.accentBright colorWithAlphaComponent:_subtleActiveFill ? 0.34 : 0.48]
            : [UIColor colorWithWhite:1 alpha:0.08];
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = (_on ? [t.accentBright colorWithAlphaComponent:0.62] : [UIColor colorWithWhite:1 alpha:0.16]).CGColor;
        _titleLbl.textColor = UIColor.whiteColor;
        _subLbl.textColor = [UIColor colorWithWhite:1 alpha:0.78];
        _watermark.tintColor = [UIColor colorWithWhite:1 alpha:0.20];
        [_scallopRing applyColor:UIColor.whiteColor strokeAlpha:0.22 fillAlpha:0.05];
        [_konataWave applyWaveColor:t.accentBright];
        [_adsArt applyTint:UIColor.whiteColor];
    } else if (ny) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        UIColor *gold = [CLDTheme colorFromHex:pal.accent];
        UIColor *surf = [CLDTheme colorFromHex:pal.surface];
        UIColor *activeBg = _subtleActiveFill
            ? CLDBentoBlend(surf, [CLDTheme colorFromHex:pal.secondary], 0.42)
            : [CLDTheme colorFromHex:pal.secondary];
        self.backgroundColor = _on ? activeBg : surf;
        self.layer.borderWidth = 1.05;
        self.layer.borderColor = [gold colorWithAlphaComponent:(_on ? 0.72 : 0.24)].CGColor;
        UIColor *fg = [CLDTheme colorFromHex:pal.textPrimary];
        _titleLbl.textColor = fg;
        _subLbl.textColor = [fg colorWithAlphaComponent:0.78];
        _watermark.tintColor = [gold colorWithAlphaComponent:_on ? 0.22 : 0.16];
        [_scallopRing applyColor:gold strokeAlpha:0.25 fillAlpha:0.05];
        [_konataWave applyWaveColor:gold];
        [_adsArt applyTint:gold];
    } else {
        // Material 3 Expressive
        if (_on && !_subtleActiveFill) {
            UIColor *bg = t.accentPillBg ?: t.accentBright;
            UIColor *fg = t.accentPillFg ?: [CLDTheme colorFromHex:0x0C1A30];
            self.backgroundColor = bg;
            self.layer.borderWidth = 0;
            _titleLbl.textColor = fg;
            _subLbl.textColor = [fg colorWithAlphaComponent:0.76];
            _watermark.tintColor = [fg colorWithAlphaComponent:0.18];
            [_scallopRing applyColor:fg strokeAlpha:0.22 fillAlpha:0.06];
            [_konataWave applyWaveColor:fg];
            [_adsArt applyTint:fg];
        } else if (_on && _subtleActiveFill) {
            UIColor *deep = CLDBentoBlend(t.bg, t.accentBright, 0.28);
            self.backgroundColor = deep;
            self.layer.borderWidth = 1.0;
            self.layer.borderColor = [t.accentBright colorWithAlphaComponent:0.30].CGColor;
            _titleLbl.textColor = UIColor.whiteColor;
            _subLbl.textColor = [UIColor colorWithWhite:1 alpha:0.75];
            _watermark.tintColor = [t.accentPillBg colorWithAlphaComponent:0.28];
            [_scallopRing applyColor:t.accentPillBg strokeAlpha:0.24 fillAlpha:0.05];
            [_konataWave applyWaveColor:t.accentBright];
            [_adsArt applyTint:t.accentPillBg];
        } else {
            self.backgroundColor = t.surface;
            self.layer.borderWidth = 0.85;
            self.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.07].CGColor;
            _titleLbl.textColor = t.textPrimary;
            _subLbl.textColor = t.textMuted;
            _watermark.tintColor = [t.textPrimary colorWithAlphaComponent:0.13];
            [_scallopRing applyColor:t.textPrimary strokeAlpha:0.14 fillAlpha:0.03];
            [_konataWave applyWaveColor:t.accentBright];
            [_adsArt applyTint:t.textPrimary];
        }
    }
    self.accessibilityValue = _on ? CLDL(@"Включено") : CLDL(@"Выключено");
}

- (void)switchValueChanged {
    _on = _toggle.isOn;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (!UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{
            [self applyVisualState];
        } completion:nil];
    } else {
        [self applyVisualState];
    }
    if (self.onToggle) self.onToggle(_on);
}

- (void)cardTapped {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastTap < 0.26) return;
    _lastTap = now;
    if (self.onTapCard) {
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        self.onTapCard();
        return;
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self setOn:!_on animated:YES];
    if (self.onToggle) self.onToggle(_on);
}

- (void)pressDown {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    [UIView animateWithDuration:0.10 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        self.transform = CGAffineTransformMakeScale(0.96, 0.96);
    } completion:nil];
}

- (void)pressUp {
    if (UIAccessibilityIsReduceMotionEnabled()) { self.transform = CGAffineTransformIdentity; return; }
    [UIView animateWithDuration:0.34 delay:0 usingSpringWithDamping:0.68 initialSpringVelocity:0.5
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.transform = CGAffineTransformIdentity; } completion:nil];
}
@end

// MARK: - 3. CLDBentoAppearanceCard (Scalloped Aa + 5 Gradient Swatches + Large Theme Pills)

@interface CLDScallopAaButton : UIControl
@property (nonatomic, copy, nullable) void (^onTap)(void);
@end

@implementation CLDScallopAaButton {
    CAShapeLayer *_scallop;
    UILabel *_lbl;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        _scallop = [CAShapeLayer layer];
        _scallop.name = @"cld.aaScallop";
        _scallop.lineWidth = 1.6;
        [self.layer addSublayer:_scallop];

        _lbl = [UILabel new];
        _lbl.text = @"Aa";
        _lbl.textAlignment = NSTextAlignmentCenter;
        _lbl.userInteractionEnabled = NO;
        _lbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_lbl];
        [NSLayoutConstraint activateConstraints:@[
            [_lbl.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_lbl.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        ]];

        [self addTarget:self action:@selector(down) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(up) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addTarget:self action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = CLDL(@"Шрифт");
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self applyTheme];
    }
    return self;
}

- (void)applyTheme {
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL ny = (t.design == CLDDesignNewYear);
    _lbl.font = [t displayFontOfSize:22 weight:UIFontWeightBold];
    _lbl.textColor = t.textPrimary;
    if (ny) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        _scallop.fillColor = [[CLDTheme colorFromHex:pal.surface2] colorWithAlphaComponent:0.95].CGColor;
        _scallop.strokeColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.75].CGColor;
    } else if (nothing) {
        _scallop.fillColor = t.surface2.CGColor;
        _scallop.strokeColor = t.textPrimary.CGColor;
    } else {
        _scallop.fillColor = [(t.bg ?: UIColor.blackColor) colorWithAlphaComponent:0.45].CGColor;
        _scallop.strokeColor = [t.textPrimary colorWithAlphaComponent:0.55].CGColor;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.width < 4) return;
    _scallop.frame = self.bounds;
    _scallop.path = [CLDShapes sparkPathInRect:CGRectInset(self.bounds, 1.5, 1.5) lobes:12 amplitude:0.048].CGPath;
}

- (void)down {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    [UIView animateWithDuration:0.10 animations:^{ self.transform = CGAffineTransformMakeScale(0.92, 0.92); }];
}
- (void)up {
    if (UIAccessibilityIsReduceMotionEnabled()) { self.transform = CGAffineTransformIdentity; return; }
    [UIView animateWithDuration:0.30 delay:0 usingSpringWithDamping:0.66 initialSpringVelocity:0.5 options:0 animations:^{
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
}
- (void)tap {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onTap) self.onTap();
}
@end

@interface CLDGradientSwatchDot : UIControl
@property (nonatomic, assign) CLDAccent accentValue;
@property (nonatomic, assign) BOOL chosen;
- (instancetype)initWithAccent:(CLDAccent)accent topColor:(UIColor *)top bottomColor:(UIColor *)bottom chosen:(BOOL)chosen;
@end

@implementation CLDGradientSwatchDot {
    CAGradientLayer *_grad;
    CAShapeLayer *_ring;
}

- (instancetype)initWithAccent:(CLDAccent)accent topColor:(UIColor *)top bottomColor:(UIColor *)bottom chosen:(BOOL)chosen {
    if ((self = [super initWithFrame:CGRectZero])) {
        _accentValue = accent;
        _chosen = chosen;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = UIColor.clearColor;

        _grad = [CAGradientLayer layer];
        _grad.name = @"cld.swatchGrad";
        _grad.colors = @[(id)top.CGColor, (id)bottom.CGColor];
        _grad.startPoint = CGPointMake(0.2, 0.0);
        _grad.endPoint = CGPointMake(0.8, 1.0);
        [self.layer addSublayer:_grad];

        _ring = [CAShapeLayer layer];
        _ring.name = @"cld.swatchRing";
        _ring.fillColor = UIColor.clearColor.CGColor;
        _ring.lineWidth = 2.4;
        [self.layer addSublayer:_ring];

        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
        [self updateRing];
    }
    return self;
}

- (void)setChosen:(BOOL)chosen {
    _chosen = chosen;
    self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
    [self updateRing];
    [self setNeedsLayout];
}

- (void)updateRing {
    _ring.strokeColor = _chosen ? CLDTheme.shared.textPrimary.CGColor : UIColor.clearColor.CGColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    if (side < 4) return;
    CGFloat inset = _chosen ? 3.5 : 1.0;
    CGRect circle = CGRectInset(self.bounds, inset, inset);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _grad.frame = circle;
    _grad.cornerRadius = circle.size.width / 2.0;
    _ring.frame = self.bounds;
    _ring.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.bounds, 1.2, 1.2)].CGPath;
    [CATransaction commit];
}
@end

@implementation CLDBentoAppearanceCard {
    CLDAccent _currentAccent;
    CLDDesign _currentDesign;
    NSMutableArray<CLDGradientSwatchDot *> *_swatches;
    NSMutableArray<UIButton *> *_designBtns;
    UIButton *_nyBtn;
}

- (instancetype)initWithCurrentAccent:(CLDAccent)accent currentDesign:(CLDDesign)design {
    if ((self = [super initWithFrame:CGRectZero])) {
        _currentAccent = accent;
        _currentDesign = design;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 28;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        BOOL ny = (t.design == CLDDesignNewYear);

        CLDBentoApplyGlassIfNeeded(self, 28, nil);
        if (nothing) {
            self.backgroundColor = t.surface;
            self.layer.borderWidth = 1.0;
            self.layer.borderColor = t.hairline.CGColor;
        } else if (glass) {
            self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.09];
            self.layer.borderWidth = 1.0;
            self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.18].CGColor;
        } else if (ny) {
            CLDNewYearPalette pal = CLDNewYearCurrentPalette();
            self.backgroundColor = [CLDTheme colorFromHex:pal.surface];
            self.layer.borderWidth = 1.1;
            self.layer.borderColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.42].CGColor;
        } else {
            self.backgroundColor = t.surface;
            self.layer.borderWidth = 0.85;
            self.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.08].CGColor;
        }

        __weak typeof(self) ws = self;

        // Left: Scalloped 60×60 Aa font button
        CLDScallopAaButton *aaBtn = [CLDScallopAaButton new];
        aaBtn.onTap = ^{
            if (ws.onTapFont) ws.onTapFont();
        };
        [self addSubview:aaBtn];

        // Title: bold «Оформление»
        UILabel *titleLbl = [UILabel new];
        titleLbl.text = CLDL(@"Оформление");
        titleLbl.font = [t displayFontOfSize:21 weight:UIFontWeightBold];
        titleLbl.textColor = t.textPrimary;
        titleLbl.adjustsFontSizeToFitWidth = YES;
        titleLbl.minimumScaleFactor = 0.80;
        titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:titleLbl];

        // Top-right: circular gear button
        UIButton *gearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        gearBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [gearBtn setImage:[UIImage systemImageNamed:@"gearshape.fill"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightBold]]
                 forState:UIControlStateNormal];
        gearBtn.tintColor = nothing ? t.textPrimary : (t.accentPillBg ?: t.accentBright);
        gearBtn.backgroundColor = nothing
            ? t.surface2
            : (glass ? [UIColor colorWithWhite:1 alpha:0.12] : [(t.surface2 ?: t.bg) colorWithAlphaComponent:0.95]);
        gearBtn.layer.cornerRadius = 21;
        gearBtn.layer.cornerCurve = kCACornerCurveContinuous;
        gearBtn.accessibilityLabel = CLDL(@"Все настройки оформления");
        [gearBtn addTarget:self action:@selector(gearTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:gearBtn];

        // Middle: Capsule tray with 5 large two-tone gradient swatches (matching Screenshot 1)
        UIView *tray = [UIView new];
        tray.translatesAutoresizingMaskIntoConstraints = NO;
        tray.backgroundColor = nothing
            ? t.surface2
            : (glass ? [UIColor colorWithWhite:1 alpha:0.08] : [(t.bg ?: UIColor.blackColor) colorWithAlphaComponent:0.35]);
        tray.layer.cornerRadius = 23;
        tray.layer.cornerCurve = kCACornerCurveContinuous;
        tray.layer.borderWidth = 1.25;
        tray.layer.borderColor = (nothing ? t.hairline : [t.textPrimary colorWithAlphaComponent:0.28]).CGColor;
        [self addSubview:tray];

        UIStackView *swatchRow = [UIStackView new];
        swatchRow.axis = UILayoutConstraintAxisHorizontal;
        swatchRow.distribution = UIStackViewDistributionEqualCentering;
        swatchRow.alignment = UIStackViewAlignmentCenter;
        swatchRow.spacing = 4;
        swatchRow.translatesAutoresizingMaskIntoConstraints = NO;
        [tray addSubview:swatchRow];

        NSArray<NSDictionary *> *presets = @[
            @{@"a": @(CLDAccentCloud),  @"c1": @0xA78BFA, @"c2": @0xD8B4FE, @"n": CLDL(@"Лаванда")},
            @{@"a": @(CLDAccentPurple), @"c1": @0xD8A7FF, @"c2": @0xFFBFD9, @"n": CLDL(@"Фиолетовый")},
            @{@"a": @(CLDAccentBlue),   @"c1": @0x67C8FF, @"c2": @0xBCEBFF, @"n": CLDL(@"Синий")},
            @{@"a": @(CLDAccentGreen),  @"c1": @0x6EDEA6, @"c2": @0xC4F4D0, @"n": CLDL(@"Зелёный")},
            @{@"a": @(CLDAccentAmber),  @"c1": @0xFFD07B, @"c2": @0xFFB5C5, @"n": CLDL(@"Янтарный")},
        ];
        _swatches = [NSMutableArray array];
        for (NSDictionary *p in presets) {
            CLDAccent acc = (CLDAccent)[p[@"a"] integerValue];
            CLDGradientSwatchDot *dot = [[CLDGradientSwatchDot alloc]
                initWithAccent:acc
                      topColor:[CLDTheme colorFromHex:[p[@"c1"] unsignedIntValue]]
                   bottomColor:[CLDTheme colorFromHex:[p[@"c2"] unsignedIntValue]]
                        chosen:(acc == accent)];
            dot.accessibilityLabel = p[@"n"];
            [dot addTarget:self action:@selector(swatchTapped:) forControlEvents:UIControlEventTouchUpInside];
            NSLayoutConstraint *prefW = [dot.widthAnchor constraintEqualToConstant:35];
            prefW.priority = UILayoutPriorityDefaultHigh;
            [NSLayoutConstraint activateConstraints:@[
                prefW,
                [dot.widthAnchor constraintLessThanOrEqualToConstant:35],
                [dot.widthAnchor constraintGreaterThanOrEqualToConstant:26],
                [dot.heightAnchor constraintEqualToAnchor:dot.widthAnchor],
            ]];
            [swatchRow addArrangedSubview:dot];
            [_swatches addObject:dot];
        }

        // Bottom Row 1: 3 large theme pills (Material 3 | Liquid Glass | NOTHING)
        UIStackView *designRow = [UIStackView new];
        designRow.axis = UILayoutConstraintAxisHorizontal;
        designRow.distribution = UIStackViewDistributionFillEqually;
        designRow.spacing = 8;
        designRow.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:designRow];

        NSArray<NSDictionary *> *mainDesigns = @[
            @{@"d": @(CLDDesignMaterial), @"t": @"Material 3",   @"m": @NO},
            @{@"d": @(CLDDesignGlass),    @"t": @"Liquid Glass", @"m": @NO},
            @{@"d": @(CLDDesignNothing),  @"t": @"NOTHING",      @"m": @YES},
        ];
        _designBtns = [NSMutableArray array];
        for (NSDictionary *md in mainDesigns) {
            CLDDesign d = (CLDDesign)[md[@"d"] integerValue];
            UIButton *b = [self makeDesignButtonWithDesign:d title:md[@"t"] mono:[md[@"m"] boolValue]];
            [designRow addArrangedSubview:b];
            [_designBtns addObject:b];
        }

        // Bottom Row 2: Roomy New Year theme pill so all 4 themes stay 1-tap accessible without squishing Row 1
        _nyBtn = [self makeDesignButtonWithDesign:CLDDesignNewYear title:CLDL(@"❄️ Новогодняя тема") mono:NO];
        [self addSubview:_nyBtn];

        [NSLayoutConstraint activateConstraints:@[
            [aaBtn.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [aaBtn.topAnchor constraintEqualToAnchor:self.topAnchor constant:24],
            [aaBtn.widthAnchor constraintEqualToConstant:62],
            [aaBtn.heightAnchor constraintEqualToConstant:62],

            [gearBtn.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            [gearBtn.topAnchor constraintEqualToAnchor:self.topAnchor constant:16],
            [gearBtn.widthAnchor constraintEqualToConstant:42],
            [gearBtn.heightAnchor constraintEqualToConstant:42],

            [titleLbl.leadingAnchor constraintEqualToAnchor:aaBtn.trailingAnchor constant:14],
            [titleLbl.trailingAnchor constraintLessThanOrEqualToAnchor:gearBtn.leadingAnchor constant:-8],
            [titleLbl.centerYAnchor constraintEqualToAnchor:gearBtn.centerYAnchor constant:-2],

            [tray.leadingAnchor constraintEqualToAnchor:aaBtn.trailingAnchor constant:12],
            [tray.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            [tray.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:10],
            [tray.heightAnchor constraintEqualToConstant:46],

            [swatchRow.leadingAnchor constraintEqualToAnchor:tray.leadingAnchor constant:8],
            [swatchRow.trailingAnchor constraintEqualToAnchor:tray.trailingAnchor constant:-8],
            [swatchRow.topAnchor constraintEqualToAnchor:tray.topAnchor],
            [swatchRow.bottomAnchor constraintEqualToAnchor:tray.bottomAnchor],

            [designRow.topAnchor constraintEqualToAnchor:tray.bottomAnchor constant:14],
            [designRow.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [designRow.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [designRow.heightAnchor constraintEqualToConstant:46],

            [_nyBtn.topAnchor constraintEqualToAnchor:designRow.bottomAnchor constant:8],
            [_nyBtn.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [_nyBtn.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [_nyBtn.heightAnchor constraintEqualToConstant:40],
            [_nyBtn.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14],
        ]];

        [self styleDesignButtons];
    }
    return self;
}

- (UIButton *)makeDesignButtonWithDesign:(CLDDesign)d title:(NSString *)title mono:(BOOL)mono {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = (NSInteger)d;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.layer.cornerRadius = (d == CLDDesignNewYear) ? 20 : 23;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.clipsToBounds = YES;
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.68;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 6, 0, 6);
    b.accessibilityLabel = title;
    objc_setAssociatedObject(b, @selector(tag), title, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (mono) {
        b.titleLabel.font = [UIFont monospacedSystemFontOfSize:13.5 weight:UIFontWeightBold];
    }
    [b addTarget:self action:@selector(designTapped:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)styleDesignButtons {
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL glass = (t.design == CLDDesignGlass);
    BOOL ny = (t.design == CLDDesignNewYear);

    NSMutableArray<UIButton *> *all = [_designBtns mutableCopy];
    if (_nyBtn) [all addObject:_nyBtn];

    for (UIButton *b in all) {
        CLDDesign d = (CLDDesign)b.tag;
        BOOL on = (d == _currentDesign);
        NSString *rawTitle = objc_getAssociatedObject(b, @selector(tag)) ?: @"";
        NSString *displayTitle = on ? [@"✓ " stringByAppendingString:rawTitle] : rawTitle;
        [b setTitle:displayTitle forState:UIControlStateNormal];

        if (d == CLDDesignNothing) {
            b.titleLabel.font = [UIFont monospacedSystemFontOfSize:13.0 weight:(on ? UIFontWeightHeavy : UIFontWeightBold)];
        } else {
            b.titleLabel.font = [t displayFontOfSize:(d == CLDDesignNewYear ? 14.0 : 14.5) weight:(on ? UIFontWeightBold : UIFontWeightSemibold)];
        }

        if (on) {
            if (d == CLDDesignNewYear) {
                CLDNewYearPalette pal = CLDNewYearCurrentPalette();
                b.backgroundColor = [CLDTheme colorFromHex:pal.accent];
                [b setTitleColor:[CLDTheme colorFromHex:pal.bg0] forState:UIControlStateNormal];
                b.layer.borderWidth = 0;
            } else if (nothing) {
                b.backgroundColor = t.textPrimary;
                [b setTitleColor:t.bg forState:UIControlStateNormal];
                b.layer.borderWidth = 0;
            } else if (glass) {
                b.backgroundColor = [t.accentBright colorWithAlphaComponent:0.88];
                [b setTitleColor:t.controlOnFg forState:UIControlStateNormal];
                b.layer.borderWidth = 1.0;
                b.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
            } else {
                b.backgroundColor = t.accentPillBg ?: t.accentBright;
                [b setTitleColor:(t.accentPillFg ?: t.bg) forState:UIControlStateNormal];
                b.layer.borderWidth = 0;
            }
        } else {
            if (nothing) {
                b.backgroundColor = t.surface2;
                [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
                b.layer.borderWidth = 1.0;
                b.layer.borderColor = t.hairline.CGColor;
            } else if (glass) {
                b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.09];
                [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
                b.layer.borderWidth = 0.8;
                b.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.16].CGColor;
            } else if (ny) {
                CLDNewYearPalette pal = CLDNewYearCurrentPalette();
                b.backgroundColor = [[CLDTheme colorFromHex:pal.surface2] colorWithAlphaComponent:0.92];
                [b setTitleColor:[CLDTheme colorFromHex:pal.textPrimary] forState:UIControlStateNormal];
                b.layer.borderWidth = 0.8;
                b.layer.borderColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.25].CGColor;
            } else {
                b.backgroundColor = [(t.surface2 ?: t.bg) colorWithAlphaComponent:0.92];
                [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
                b.layer.borderWidth = 0;
            }
        }
        b.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    }
}

- (void)gearTapped {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onTapGear) self.onTapGear();
}

- (void)swatchTapped:(CLDGradientSwatchDot *)dot {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    _currentAccent = dot.accentValue;
    for (CLDGradientSwatchDot *d in _swatches) d.chosen = (d == dot);
    if (self.onPickAccent) self.onPickAccent(dot.accentValue);
}

- (void)designTapped:(UIButton *)btn {
    CLDDesign picked = (CLDDesign)btn.tag;
    if (picked == _currentDesign) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    _currentDesign = picked;
    if (self.onPickDesign) self.onPickDesign(picked);
    [self styleDesignButtons];
}
@end

// MARK: - 4. CLDBentoSectionCard (Asymmetric Bento Grid, Konata Banner & Compact Cards)

@implementation CLDBentoSectionCard {
    CFTimeInterval _lastTap;
}

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                       symbol:(NSString *)symbol
                         tone:(CLDBentoTone)tone
                       layout:(CLDBentoCardLayout)layout
                   alignRight:(BOOL)alignRight
                   scallopArt:(BOOL)scallopArt {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        CGFloat rad = (layout == CLDBentoCardLayoutRibbon) ? 22 : 26;
        self.layer.cornerRadius = rad;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        BOOL ny = (t.design == CLDDesignNewYear);

        UIColor *cardBg = t.surface;
        UIColor *titleColor = t.textPrimary;
        UIColor *subColor = t.textMuted;
        UIColor *artColor = t.textPrimary;
        UIColor *borderColor = [t.textPrimary colorWithAlphaComponent:0.08];
        CGFloat borderWidth = 0.85;

        if (nothing) {
            BOOL hi = (tone == CLDBentoToneHeroAccent || tone == CLDBentoToneFunPastel);
            cardBg = hi ? t.textPrimary : t.surface;
            titleColor = hi ? t.bg : t.textPrimary;
            subColor = [titleColor colorWithAlphaComponent:0.72];
            artColor = titleColor;
            borderColor = hi ? t.textPrimary : t.hairline;
            borderWidth = 1.0;
        } else if (glass) {
            CLDBentoApplyGlassIfNeeded(self, rad, nil);
            if (tone == CLDBentoToneHeroAccent) {
                cardBg = [t.accentBright colorWithAlphaComponent:0.42];
                titleColor = UIColor.whiteColor;
                subColor = [UIColor colorWithWhite:1 alpha:0.82];
                artColor = UIColor.whiteColor;
                borderColor = [t.accentBright colorWithAlphaComponent:0.60];
            } else if (tone == CLDBentoToneFunPastel) {
                cardBg = [CLDBentoShiftHue(t.accentBright, 0.10, 0.9, 1.0) colorWithAlphaComponent:0.34];
                titleColor = UIColor.whiteColor;
                subColor = [UIColor colorWithWhite:1 alpha:0.82];
                artColor = UIColor.whiteColor;
                borderColor = [UIColor colorWithWhite:1 alpha:0.28];
            } else if (tone == CLDBentoToneProfileDeep) {
                cardBg = [t.accentBright colorWithAlphaComponent:0.24];
                titleColor = UIColor.whiteColor;
                subColor = [UIColor colorWithWhite:1 alpha:0.78];
                artColor = UIColor.whiteColor;
                borderColor = [UIColor colorWithWhite:1 alpha:0.22];
            } else if (tone == CLDBentoToneChatsIndigo) {
                cardBg = [CLDBentoShiftHue(t.accentBright, 0.08, 0.85, 0.9) colorWithAlphaComponent:0.26];
                titleColor = UIColor.whiteColor;
                subColor = [UIColor colorWithWhite:1 alpha:0.78];
                artColor = UIColor.whiteColor;
                borderColor = [UIColor colorWithWhite:1 alpha:0.20];
            } else if (tone == CLDBentoToneGold) {
                cardBg = [[CLDTheme colorFromHex:0xF5B942] colorWithAlphaComponent:0.26];
                titleColor = [CLDTheme colorFromHex:0xFFE7A8];
                subColor = [UIColor colorWithWhite:1 alpha:0.76];
                artColor = [CLDTheme colorFromHex:0xFFD470];
                borderColor = [[CLDTheme colorFromHex:0xF5B942] colorWithAlphaComponent:0.55];
            } else {
                cardBg = [UIColor colorWithWhite:1 alpha:0.08];
                titleColor = UIColor.whiteColor;
                subColor = [UIColor colorWithWhite:1 alpha:0.72];
                artColor = UIColor.whiteColor;
                borderColor = [UIColor colorWithWhite:1 alpha:0.16];
            }
            borderWidth = 1.0;
        } else if (ny) {
            CLDNewYearPalette pal = CLDNewYearCurrentPalette();
            UIColor *gold = [CLDTheme colorFromHex:pal.accent];
            UIColor *surf = [CLDTheme colorFromHex:pal.surface];
            UIColor *sec = [CLDTheme colorFromHex:pal.secondary];
            UIColor *frost = [CLDTheme colorFromHex:pal.frost];
            if (tone == CLDBentoToneHeroAccent) {
                cardBg = frost;
                titleColor = [CLDTheme colorFromHex:pal.bg0];
                subColor = [[CLDTheme colorFromHex:pal.bg0] colorWithAlphaComponent:0.72];
                artColor = [CLDTheme colorFromHex:pal.bg0];
                borderColor = [gold colorWithAlphaComponent:0.65];
            } else if (tone == CLDBentoToneFunPastel) {
                cardBg = CLDBentoBlend(frost, gold, 0.22);
                titleColor = [CLDTheme colorFromHex:pal.bg0];
                subColor = [[CLDTheme colorFromHex:pal.bg0] colorWithAlphaComponent:0.72];
                artColor = [CLDTheme colorFromHex:pal.bg0];
                borderColor = [gold colorWithAlphaComponent:0.55];
            } else if (tone == CLDBentoToneProfileDeep) {
                cardBg = CLDBentoBlend(surf, sec, 0.45);
                titleColor = [CLDTheme colorFromHex:pal.textPrimary];
                subColor = [[CLDTheme colorFromHex:pal.textPrimary] colorWithAlphaComponent:0.76];
                artColor = frost;
                borderColor = [gold colorWithAlphaComponent:0.40];
            } else if (tone == CLDBentoToneChatsIndigo) {
                cardBg = CLDBentoBlend(surf, [CLDTheme colorFromHex:0x4B4486], 0.50);
                titleColor = [CLDTheme colorFromHex:pal.textPrimary];
                subColor = [[CLDTheme colorFromHex:pal.textPrimary] colorWithAlphaComponent:0.76];
                artColor = frost;
                borderColor = [gold colorWithAlphaComponent:0.32];
            } else if (tone == CLDBentoToneGold) {
                cardBg = CLDBentoBlend(surf, gold, 0.25);
                titleColor = gold;
                subColor = [CLDTheme colorFromHex:pal.textMuted];
                artColor = gold;
                borderColor = [gold colorWithAlphaComponent:0.65];
            } else {
                cardBg = surf;
                titleColor = [CLDTheme colorFromHex:pal.textPrimary];
                subColor = [CLDTheme colorFromHex:pal.textMuted];
                artColor = frost;
                borderColor = [gold colorWithAlphaComponent:0.28];
            }
            borderWidth = 1.05;
        } else {
            // Material 3 Expressive — Exact vibrant tonal hierarchy from Screenshot 2
            if (tone == CLDBentoToneProfileDeep) {
                cardBg = CLDBentoBlend(t.bg, t.accentBright, 0.30);
                titleColor = UIColor.whiteColor;
                subColor = [UIColor colorWithWhite:1 alpha:0.74];
                artColor = t.accentPillBg ?: UIColor.whiteColor;
                borderWidth = 0;
            } else if (tone == CLDBentoToneHeroAccent) {
                cardBg = t.accentPillBg ?: [CLDTheme colorFromHex:0xC2DCFF];
                titleColor = t.accentPillFg ?: [CLDTheme colorFromHex:0x0C1A30];
                subColor = [titleColor colorWithAlphaComponent:0.74];
                artColor = UIColor.whiteColor;
                borderWidth = 0;
            } else if (tone == CLDBentoToneChatsIndigo) {
                UIColor *indigo = CLDBentoShiftHue(t.accentBright, 0.085, 0.72, 0.56);
                cardBg = CLDBentoBlend(t.bg, indigo, 0.62);
                titleColor = UIColor.whiteColor;
                subColor = [UIColor colorWithWhite:1 alpha:0.74];
                artColor = t.accentPillBg ?: UIColor.whiteColor;
                borderWidth = 0;
            } else if (tone == CLDBentoToneFunPastel) {
                UIColor *lav = CLDBentoShiftHue(t.accentPillBg ?: t.accentBright, 0.075, 0.92, 1.0);
                cardBg = CLDBentoBlend(lav, UIColor.whiteColor, 0.14);
                titleColor = t.accentPillFg ?: [CLDTheme colorFromHex:0x10182C];
                subColor = [titleColor colorWithAlphaComponent:0.74];
                artColor = t.accentBright;
                borderWidth = 0;
            } else if (tone == CLDBentoToneGold) {
                cardBg = CLDBentoBlend(t.surface, [CLDTheme colorFromHex:0xF5B942], 0.18);
                titleColor = [CLDTheme colorFromHex:0xFFD97D];
                subColor = [UIColor colorWithWhite:1 alpha:0.72];
                artColor = [CLDTheme colorFromHex:0xF5B942];
                borderColor = [[CLDTheme colorFromHex:0xF5B942] colorWithAlphaComponent:0.42];
                borderWidth = 1.0;
            } else {
                cardBg = t.surface;
                titleColor = t.textPrimary;
                subColor = t.textMuted;
                artColor = t.textPrimary;
                borderColor = [t.textPrimary colorWithAlphaComponent:0.07];
                borderWidth = 0.85;
            }
        }

        self.backgroundColor = cardBg;
        self.layer.borderColor = borderColor.CGColor;
        self.layer.borderWidth = borderWidth;

        // Build layout-specific visual composition
        if (layout == CLDBentoCardLayoutRibbon) {
            UIView *badge = [UIView new];
            badge.translatesAutoresizingMaskIntoConstraints = NO;
            badge.backgroundColor = [artColor colorWithAlphaComponent:0.15];
            badge.layer.cornerRadius = 14;
            badge.layer.cornerCurve = kCACornerCurveContinuous;
            badge.userInteractionEnabled = NO;
            [self addSubview:badge];

            UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightBold]]];
            iv.tintColor = (tone == CLDBentoToneGold) ? artColor : (nothing ? t.textPrimary : t.accentBright);
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.translatesAutoresizingMaskIntoConstraints = NO;
            [badge addSubview:iv];

            UILabel *tLbl = [UILabel new];
            tLbl.text = title;
            tLbl.font = [t displayFontOfSize:17.0 weight:UIFontWeightBold];
            tLbl.textColor = titleColor;
            tLbl.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:tLbl];

            UILabel *sLbl = [UILabel new];
            sLbl.text = subtitle ?: @"";
            sLbl.font = [t bodyFontOfSize:13.0 weight:UIFontWeightRegular];
            sLbl.textColor = subColor;
            sLbl.hidden = (subtitle.length == 0);
            sLbl.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:sLbl];

            UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]]];
            chev.tintColor = subColor;
            chev.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:chev];

            [NSLayoutConstraint activateConstraints:@[
                [self.heightAnchor constraintGreaterThanOrEqualToConstant:70],
                [badge.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
                [badge.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
                [badge.widthAnchor constraintEqualToConstant:44],
                [badge.heightAnchor constraintEqualToConstant:44],
                [iv.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
                [iv.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor],
                [chev.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
                [chev.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
                [tLbl.leadingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:14],
                [tLbl.trailingAnchor constraintLessThanOrEqualToAnchor:chev.leadingAnchor constant:-10],
                (subtitle.length
                    ? [tLbl.bottomAnchor constraintEqualToAnchor:self.centerYAnchor constant:-1]
                    : [tLbl.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]),
                [sLbl.leadingAnchor constraintEqualToAnchor:tLbl.leadingAnchor],
                [sLbl.trailingAnchor constraintLessThanOrEqualToAnchor:chev.leadingAnchor constant:-10],
                [sLbl.topAnchor constraintEqualToAnchor:self.centerYAnchor constant:2],
            ]];
        } else if (layout == CLDBentoCardLayoutFunBanner) {
            // Full-width pastel banner with Konata wave art on the right (matching Screenshot 2 «Приколы»)
            CLDKonataWaveArtView *kWave = [[CLDKonataWaveArtView alloc] initWithBannerStyle:YES];
            kWave.translatesAutoresizingMaskIntoConstraints = NO;
            [kWave applyWaveColor:artColor];
            [self addSubview:kWave];

            UILabel *tLbl = [UILabel new];
            tLbl.text = title;
            tLbl.font = [t displayFontOfSize:20.5 weight:UIFontWeightHeavy];
            tLbl.textColor = titleColor;
            tLbl.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:tLbl];

            UILabel *sLbl = [UILabel new];
            sLbl.text = subtitle ?: @"";
            sLbl.font = [t bodyFontOfSize:13.0 weight:UIFontWeightMedium];
            sLbl.textColor = subColor;
            sLbl.numberOfLines = 2;
            sLbl.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:sLbl];

            [NSLayoutConstraint activateConstraints:@[
                [self.heightAnchor constraintGreaterThanOrEqualToConstant:108],
                [kWave.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-4],
                [kWave.topAnchor constraintEqualToAnchor:self.topAnchor],
                [kWave.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
                [kWave.widthAnchor constraintEqualToConstant:124],

                [tLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:18],
                [tLbl.trailingAnchor constraintLessThanOrEqualToAnchor:kWave.leadingAnchor constant:-6],
                [tLbl.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-10],

                [sLbl.leadingAnchor constraintEqualToAnchor:tLbl.leadingAnchor],
                [sLbl.trailingAnchor constraintLessThanOrEqualToAnchor:kWave.leadingAnchor constant:-6],
                [sLbl.topAnchor constraintEqualToAnchor:tLbl.bottomAnchor constant:4],
            ]];
        } else {
            // Expressive Bento Cards with GIANT background watermarks
            CGFloat cardH = 124;
            CGFloat titleSize = 19.0;
            CGFloat subSize = 13.0;
            CGFloat wmSize = 86.0;
            if (layout == CLDBentoCardLayoutTallLeft) {
                cardH = 244;
                titleSize = 21.0;
                subSize = 13.5;
                wmSize = 114.0;
            } else if (layout == CLDBentoCardLayoutStackRight) {
                cardH = 117;
                titleSize = 19.5;
                subSize = 13.0;
                wmSize = 84.0;
            } else if (layout == CLDBentoCardLayoutCompactGrid) {
                cardH = 108;
                titleSize = 17.0;
                subSize = 12.5;
                wmSize = 78.0;
            }

            // Optional scalloped outer frame behind giant watermark (Profile & Badges)
            if (scallopArt) {
                CLDScallopRingLayerView *ring = [CLDScallopRingLayerView new];
                ring.lobes = (layout == CLDBentoCardLayoutTallLeft) ? 14 : 9;
                ring.translatesAutoresizingMaskIntoConstraints = NO;
                BOOL filledBadge = (layout != CLDBentoCardLayoutTallLeft);
                [ring applyColor:artColor strokeAlpha:(filledBadge ? 0.0 : 0.30) fillAlpha:(filledBadge ? 0.16 : 0.06)];
                [self addSubview:ring];
                CGFloat rSide = (layout == CLDBentoCardLayoutTallLeft) ? 156.0 : 106.0;
                if (layout == CLDBentoCardLayoutTallLeft) {
                    [NSLayoutConstraint activateConstraints:@[
                        [ring.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:34],
                        [ring.topAnchor constraintEqualToAnchor:self.topAnchor constant:-26],
                        [ring.widthAnchor constraintEqualToConstant:rSide],
                        [ring.heightAnchor constraintEqualToConstant:rSide],
                    ]];
                } else if (alignRight) {
                    [NSLayoutConstraint activateConstraints:@[
                        [ring.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:-18],
                        [ring.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:16],
                        [ring.widthAnchor constraintEqualToConstant:rSide],
                        [ring.heightAnchor constraintEqualToConstant:rSide],
                    ]];
                } else {
                    [NSLayoutConstraint activateConstraints:@[
                        [ring.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:18],
                        [ring.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:16],
                        [ring.widthAnchor constraintEqualToConstant:rSide],
                        [ring.heightAnchor constraintEqualToConstant:rSide],
                    ]];
                }
            }

            UIImageView *wm = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:wmSize weight:UIImageSymbolWeightBold]]];
            wm.contentMode = UIViewContentModeScaleAspectFit;
            wm.userInteractionEnabled = NO;
            wm.translatesAutoresizingMaskIntoConstraints = NO;
            CGFloat wmAlpha = (tone == CLDBentoToneHeroAccent) ? 0.42
                            : (tone == CLDBentoToneProfileDeep) ? 0.34
                            : (tone == CLDBentoToneChatsIndigo) ? 0.28 : 0.18;
            wm.tintColor = [artColor colorWithAlphaComponent:wmAlpha];
            if (layout == CLDBentoCardLayoutStackRight && tone == CLDBentoToneChatsIndigo) {
                wm.transform = CGAffineTransformMakeRotation(-0.18);
            } else if (layout == CLDBentoCardLayoutGrid && !alignRight) {
                wm.transform = CGAffineTransformMakeRotation(-0.22);
            } else if (layout == CLDBentoCardLayoutCompactGrid && !alignRight) {
                wm.transform = CGAffineTransformMakeRotation(-0.16);
            }
            [self addSubview:wm];

            NSMutableArray<NSLayoutConstraint *> *wmCs = [NSMutableArray array];
            if (layout == CLDBentoCardLayoutTallLeft) {
                [wmCs addObjectsFromArray:@[
                    [wm.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:24],
                    [wm.topAnchor constraintEqualToAnchor:self.topAnchor constant:-14],
                    [wm.widthAnchor constraintEqualToConstant:132],
                    [wm.heightAnchor constraintEqualToConstant:132],
                ]];
            } else if (layout == CLDBentoCardLayoutCompactGrid && alignRight) {
                // Top-left gear/export watermark, title bottom-left (like Screenshot 2 «Экспорт и импорт»)
                [wmCs addObjectsFromArray:@[
                    [wm.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:-6],
                    [wm.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
                    [wm.widthAnchor constraintEqualToConstant:78],
                    [wm.heightAnchor constraintEqualToConstant:78],
                ]];
            } else if (alignRight) {
                // Watermark on left, text aligned right (like Screenshot 2 «Бейджи»)
                [wmCs addObjectsFromArray:@[
                    [wm.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:-4],
                    [wm.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:8],
                    [wm.widthAnchor constraintEqualToConstant:74],
                    [wm.heightAnchor constraintEqualToConstant:74],
                ]];
            } else {
                // Watermark on right/bottom-right
                [wmCs addObjectsFromArray:@[
                    [wm.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:12],
                    [wm.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:14],
                    [wm.widthAnchor constraintEqualToConstant:92],
                    [wm.heightAnchor constraintEqualToConstant:92],
                ]];
            }
            [NSLayoutConstraint activateConstraints:wmCs];

            UILabel *tLbl = [UILabel new];
            tLbl.text = title;
            tLbl.font = [t displayFontOfSize:titleSize weight:UIFontWeightHeavy];
            tLbl.textColor = titleColor;
            tLbl.numberOfLines = (layout == CLDBentoCardLayoutCompactGrid) ? 2 : 1;
            tLbl.adjustsFontSizeToFitWidth = YES;
            tLbl.minimumScaleFactor = 0.82;
            BOOL textRight = (layout == CLDBentoCardLayoutGrid && alignRight);
            tLbl.textAlignment = textRight ? NSTextAlignmentRight : NSTextAlignmentLeft;
            tLbl.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:tLbl];

            UILabel *sLbl = [UILabel new];
            sLbl.text = subtitle ?: @"";
            sLbl.font = [t bodyFontOfSize:subSize weight:UIFontWeightMedium];
            sLbl.textColor = subColor;
            sLbl.numberOfLines = 2;
            sLbl.textAlignment = tLbl.textAlignment;
            sLbl.hidden = (subtitle.length == 0);
            sLbl.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:sLbl];

            NSMutableArray<NSLayoutConstraint *> *txtCs = [NSMutableArray arrayWithObjects:
                [self.heightAnchor constraintGreaterThanOrEqualToConstant:cardH],
                [tLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
                [tLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
                [sLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
                [sLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
                nil];

            if (layout == CLDBentoCardLayoutTallLeft || layout == CLDBentoCardLayoutCompactGrid) {
                if (subtitle.length > 0) {
                    [txtCs addObjectsFromArray:@[
                        [sLbl.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-16],
                        [tLbl.bottomAnchor constraintEqualToAnchor:sLbl.topAnchor constant:-3],
                    ]];
                } else {
                    [txtCs addObject:[tLbl.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-16]];
                }
            } else {
                // Vertically balanced center-left (or center-right for Badges)
                if (subtitle.length > 0) {
                    [txtCs addObjectsFromArray:@[
                        [tLbl.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-8],
                        [sLbl.topAnchor constraintEqualToAnchor:tLbl.bottomAnchor constant:3],
                    ]];
                } else {
                    [txtCs addObject:[tLbl.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]];
                }
            }
            [NSLayoutConstraint activateConstraints:txtCs];
        }

        [self addTarget:self action:@selector(pressDown) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(pressUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addTarget:self action:@selector(fireTap) forControlEvents:UIControlEventTouchUpInside];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = title;
        self.accessibilityHint = subtitle;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (void)fireTap {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastTap < 0.26) return;
    _lastTap = now;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    if (self.onTap) self.onTap();
}

- (void)pressDown {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    [UIView animateWithDuration:0.10 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        self.transform = CGAffineTransformMakeScale(0.96, 0.96);
    } completion:nil];
}

- (void)pressUp {
    if (UIAccessibilityIsReduceMotionEnabled()) { self.transform = CGAffineTransformIdentity; return; }
    [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:0.68 initialSpringVelocity:0.5
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.transform = CGAffineTransformIdentity; } completion:nil];
}
@end

// MARK: - 5. CLDBentoFeedHeroCard (Roomy Live Mini-Preview matching Screenshot 3)

@implementation CLDBentoFeedHeroCard {
    UIView *_phoneBg;
    UIView *_ambientGlow;
    UILabel *_ambLbl;
    UILabel *_adsLbl;
    UILabel *_sbLbl;
    UILabel *_dlLbl;
}

- (instancetype)initWithAmbient:(BOOL)ambient
                        hideAds:(BOOL)hideAds
                   sponsorBlock:(BOOL)sponsorBlock
                      downloads:(BOOL)downloads {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 26;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        BOOL ny = (t.design == CLDDesignNewYear);

        CLDBentoApplyGlassIfNeeded(self, 26, nil);
        if (nothing) {
            self.backgroundColor = t.surface;
            self.layer.borderWidth = 1.0;
            self.layer.borderColor = t.hairline.CGColor;
        } else if (glass) {
            self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.09];
            self.layer.borderWidth = 1.0;
            self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.18].CGColor;
        } else if (ny) {
            CLDNewYearPalette pal = CLDNewYearCurrentPalette();
            self.backgroundColor = [CLDTheme colorFromHex:pal.surface];
            self.layer.borderWidth = 1.05;
            self.layer.borderColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.38].CGColor;
        } else {
            self.backgroundColor = t.surface;
            self.layer.borderWidth = 0.85;
            self.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.08].CGColor;
        }

        // Left: larger mini TikTok screen preview (96×132 pt)
        _ambientGlow = [UIView new];
        _ambientGlow.translatesAutoresizingMaskIntoConstraints = NO;
        _ambientGlow.layer.cornerRadius = 22;
        _ambientGlow.layer.cornerCurve = kCACornerCurveContinuous;
        _ambientGlow.backgroundColor = [t.accentBright colorWithAlphaComponent:0.28];
        [self addSubview:_ambientGlow];

        _phoneBg = [UIView new];
        _phoneBg.translatesAutoresizingMaskIntoConstraints = NO;
        _phoneBg.backgroundColor = nothing ? t.surface2 : CLDBentoBlend(t.bg, t.accentBright, 0.22);
        _phoneBg.layer.cornerRadius = 18;
        _phoneBg.layer.cornerCurve = kCACornerCurveContinuous;
        _phoneBg.layer.borderWidth = 1.2;
        _phoneBg.layer.borderColor = (nothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.38]).CGColor;
        [self addSubview:_phoneBg];

        // Mini chat & share glyphs on right of mini screen
        UIColor *miniTint = nothing ? t.textPrimary : (t.accentPillBg ?: UIColor.whiteColor);
        UIImageSymbolConfiguration *mCfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightBold];
        UIImageView *chatIc = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"bubble.left.fill" withConfiguration:mCfg]];
        chatIc.tintColor = [miniTint colorWithAlphaComponent:0.88];
        chatIc.translatesAutoresizingMaskIntoConstraints = NO;
        [_phoneBg addSubview:chatIc];

        UIImageView *shareIc = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrowshape.turn.up.right.fill" withConfiguration:mCfg]];
        shareIc.tintColor = [miniTint colorWithAlphaComponent:0.88];
        shareIc.translatesAutoresizingMaskIntoConstraints = NO;
        [_phoneBg addSubview:shareIc];

        // Mini bottom caption bars
        UIView *bar1 = [UIView new];
        bar1.translatesAutoresizingMaskIntoConstraints = NO;
        bar1.backgroundColor = [miniTint colorWithAlphaComponent:0.65];
        bar1.layer.cornerRadius = 3;
        [_phoneBg addSubview:bar1];

        UIView *bar2 = [UIView new];
        bar2.translatesAutoresizingMaskIntoConstraints = NO;
        bar2.backgroundColor = [miniTint colorWithAlphaComponent:0.92];
        bar2.layer.cornerRadius = 4;
        [_phoneBg addSubview:bar2];

        // Right: bold readable live status lines
        UIStackView *col = [UIStackView new];
        col.axis = UILayoutConstraintAxisVertical;
        col.spacing = 8;
        col.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:col];

        _ambLbl = [self makeStatusLabel];
        _adsLbl = [self makeStatusLabel];
        _sbLbl  = [self makeStatusLabel];
        _dlLbl  = [self makeStatusLabel];
        for (UILabel *l in @[_ambLbl, _adsLbl, _sbLbl, _dlLbl]) [col addArrangedSubview:l];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:156],

            [_ambientGlow.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:10],
            [_ambientGlow.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_ambientGlow.widthAnchor constraintEqualToConstant:104],
            [_ambientGlow.heightAnchor constraintEqualToConstant:136],

            [_phoneBg.centerXAnchor constraintEqualToAnchor:_ambientGlow.centerXAnchor],
            [_phoneBg.centerYAnchor constraintEqualToAnchor:_ambientGlow.centerYAnchor],
            [_phoneBg.widthAnchor constraintEqualToConstant:94],
            [_phoneBg.heightAnchor constraintEqualToConstant:126],

            [chatIc.trailingAnchor constraintEqualToAnchor:_phoneBg.trailingAnchor constant:-9],
            [chatIc.topAnchor constraintEqualToAnchor:_phoneBg.topAnchor constant:26],
            [shareIc.trailingAnchor constraintEqualToAnchor:_phoneBg.trailingAnchor constant:-9],
            [shareIc.topAnchor constraintEqualToAnchor:chatIc.bottomAnchor constant:12],

            [bar2.leadingAnchor constraintEqualToAnchor:_phoneBg.leadingAnchor constant:10],
            [bar2.bottomAnchor constraintEqualToAnchor:_phoneBg.bottomAnchor constant:-12],
            [bar2.widthAnchor constraintEqualToConstant:46],
            [bar2.heightAnchor constraintEqualToConstant:8],

            [bar1.leadingAnchor constraintEqualToAnchor:bar2.leadingAnchor],
            [bar1.bottomAnchor constraintEqualToAnchor:bar2.topAnchor constant:-5],
            [bar1.widthAnchor constraintEqualToConstant:30],
            [bar1.heightAnchor constraintEqualToConstant:6],

            [col.leadingAnchor constraintEqualToAnchor:_ambientGlow.trailingAnchor constant:14],
            [col.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [col.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        ]];

        [self updateAmbient:ambient hideAds:hideAds sponsorBlock:sponsorBlock downloads:downloads];
    }
    return self;
}

- (UILabel *)makeStatusLabel {
    UILabel *l = [UILabel new];
    l.font = [CLDTheme.shared displayFontOfSize:14.5 weight:UIFontWeightBold];
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.82;
    return l;
}

- (void)styleLabel:(UILabel *)lbl active:(BOOL)active text:(NSString *)text crossedWhenOn:(BOOL)crossedWhenOn {
    CLDTheme *t = CLDTheme.shared;
    if (crossedWhenOn) {
        NSString *prefix = active ? @"✕  " : @"•  ";
        NSDictionary *attrs = active
            ? @{ NSStrikethroughStyleAttributeName: @(NSUnderlineStyleSingle),
                 NSForegroundColorAttributeName: [t.textMuted colorWithAlphaComponent:0.85] }
            : @{ NSForegroundColorAttributeName: t.textPrimary };
        lbl.attributedText = [[NSAttributedString alloc] initWithString:[prefix stringByAppendingString:text] attributes:attrs];
    } else {
        lbl.attributedText = nil;
        lbl.text = [NSString stringWithFormat:@"%@  %@", active ? @"✓" : @"○", text];
        lbl.textColor = active ? t.textPrimary : [t.textMuted colorWithAlphaComponent:0.65];
    }
}

- (void)updateAmbient:(BOOL)ambient
              hideAds:(BOOL)hideAds
         sponsorBlock:(BOOL)sponsorBlock
            downloads:(BOOL)downloads {
    _ambientGlow.alpha = ambient ? 1.0 : 0.0;
    [self styleLabel:_ambLbl active:ambient text:CLDL(@"Ambient-подсветка") crossedWhenOn:NO];
    [self styleLabel:_adsLbl active:hideAds text:CLDL(@"Реклама") crossedWhenOn:YES];
    [self styleLabel:_sbLbl  active:sponsorBlock text:@"SponsorBlock" crossedWhenOn:NO];
    [self styleLabel:_dlLbl  active:downloads text:CLDL(@"Без водяного знака") crossedWhenOn:NO];
}
@end

// MARK: - 6. CLDBentoActionCard (Large Split Cards matching Screenshot 4: «Кому? / 3 из 4» & «Время / Любое»)

@implementation CLDBentoActionCard {
    CFTimeInterval _lastTap;
}

- (instancetype)initWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                         value:(NSString *)value {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 24;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        BOOL ny = (t.design == CLDDesignNewYear);

        CLDBentoApplyGlassIfNeeded(self, 24, nil);
        if (nothing) {
            self.backgroundColor = t.surface;
            self.layer.borderWidth = 1.0;
            self.layer.borderColor = t.hairline.CGColor;
        } else if (glass) {
            self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.09];
            self.layer.borderWidth = 1.0;
            self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.18].CGColor;
        } else if (ny) {
            CLDNewYearPalette pal = CLDNewYearCurrentPalette();
            self.backgroundColor = [CLDTheme colorFromHex:pal.surface];
            self.layer.borderWidth = 1.05;
            self.layer.borderColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.35].CGColor;
        } else {
            self.backgroundColor = t.surface;
            self.layer.borderWidth = 0.85;
            self.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.08].CGColor;
        }

        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:25 weight:UIImageSymbolWeightSemibold]]];
        iv.tintColor = nothing ? t.textPrimary : (t.accentPillBg ?: t.accentBright);
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:iv];

        UILabel *tLbl = [UILabel new];
        tLbl.text = title;
        tLbl.font = [t displayFontOfSize:17.5 weight:UIFontWeightBold];
        tLbl.textColor = t.textPrimary;
        tLbl.adjustsFontSizeToFitWidth = YES;
        tLbl.minimumScaleFactor = 0.85;
        tLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:tLbl];

        UILabel *vLbl = [UILabel new];
        vLbl.text = value;
        vLbl.font = [t bodyFontOfSize:14.0 weight:UIFontWeightMedium];
        vLbl.textColor = t.textMuted;
        vLbl.adjustsFontSizeToFitWidth = YES;
        vLbl.minimumScaleFactor = 0.82;
        vLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:vLbl];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:82],
            [iv.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [iv.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [iv.widthAnchor constraintEqualToConstant:30],
            [iv.heightAnchor constraintEqualToConstant:30],
            [tLbl.leadingAnchor constraintEqualToAnchor:iv.trailingAnchor constant:12],
            [tLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
            [tLbl.bottomAnchor constraintEqualToAnchor:self.centerYAnchor constant:-1],
            [vLbl.leadingAnchor constraintEqualToAnchor:tLbl.leadingAnchor],
            [vLbl.trailingAnchor constraintEqualToAnchor:tLbl.trailingAnchor],
            [vLbl.topAnchor constraintEqualToAnchor:self.centerYAnchor constant:2],
        ]];

        [self addTarget:self action:@selector(pressDown) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(pressUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addTarget:self action:@selector(fireTap) forControlEvents:UIControlEventTouchUpInside];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", title, value];
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (void)fireTap {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastTap < 0.26) return;
    _lastTap = now;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    if (self.onTap) self.onTap();
}

- (void)pressDown {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    [UIView animateWithDuration:0.10 animations:^{ self.transform = CGAffineTransformMakeScale(0.96, 0.96); }];
}

- (void)pressUp {
    if (UIAccessibilityIsReduceMotionEnabled()) { self.transform = CGAffineTransformIdentity; return; }
    [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.68 initialSpringVelocity:0.5 options:0 animations:^{
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
}
@end

// MARK: - 7. CLDBentoMasterToggleCard (Unified Function Subpage Master Switch)

@implementation CLDBentoMasterToggleCard {
    NSString *_titleOn;
    NSString *_titleOff;
    UIView *_iconChip;
    UIImageView *_iconView;
    UILabel *_titleLbl;
    UILabel *_subLbl;
    CLDSealToggle *_toggle;
    CFTimeInterval _lastTap;
}

- (instancetype)initWithTitleOn:(NSString *)titleOn
                       titleOff:(NSString *)titleOff
                       subtitle:(NSString *)subtitle
                             on:(BOOL)on {
    return [self initWithTitleOn:titleOn titleOff:titleOff subtitle:subtitle symbol:nil on:on];
}

- (instancetype)initWithTitleOn:(NSString *)titleOn
                       titleOff:(NSString *)titleOff
                       subtitle:(NSString *)subtitle
                         symbol:(NSString *)symbol
                             on:(BOOL)on {
    if ((self = [super initWithFrame:CGRectZero])) {
        _titleOn = [titleOn copy];
        _titleOff = [titleOff copy];
        _on = on;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 26;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        CLDBentoApplyGlassIfNeeded(self, 26, nil);

        _iconChip = [UIView new];
        _iconChip.translatesAutoresizingMaskIntoConstraints = NO;
        _iconChip.layer.cornerRadius = 15;
        _iconChip.layer.cornerCurve = kCACornerCurveContinuous;
        _iconChip.userInteractionEnabled = NO;
        [self addSubview:_iconChip];

        _iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(symbol.length ? symbol : @"bolt.fill")
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightBold]]];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        [_iconChip addSubview:_iconView];

        _titleLbl = [UILabel new];
        _titleLbl.numberOfLines = 1;
        _titleLbl.adjustsFontSizeToFitWidth = YES;
        _titleLbl.minimumScaleFactor = 0.84;
        _titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLbl];

        _subLbl = [UILabel new];
        _subLbl.text = subtitle ?: @"";
        _subLbl.numberOfLines = 2;
        _subLbl.hidden = (subtitle.length == 0);
        _subLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_subLbl];

        _toggle = [CLDSealToggle new];
        _toggle.translatesAutoresizingMaskIntoConstraints = NO;
        _toggle.on = on;
        [_toggle addTarget:self action:@selector(switchChanged) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_toggle];

        NSMutableArray<NSLayoutConstraint *> *cs = [NSMutableArray arrayWithObjects:
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:78],
            [_iconChip.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [_iconChip.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_iconChip.widthAnchor constraintEqualToConstant:44],
            [_iconChip.heightAnchor constraintEqualToConstant:44],
            [_iconView.centerXAnchor constraintEqualToAnchor:_iconChip.centerXAnchor],
            [_iconView.centerYAnchor constraintEqualToAnchor:_iconChip.centerYAnchor],
            [_toggle.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            [_toggle.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_toggle.widthAnchor constraintEqualToConstant:54],
            [_toggle.heightAnchor constraintEqualToConstant:34],
            [_titleLbl.leadingAnchor constraintEqualToAnchor:_iconChip.trailingAnchor constant:14],
            [_titleLbl.trailingAnchor constraintLessThanOrEqualToAnchor:_toggle.leadingAnchor constant:-10],
            nil];

        if (subtitle.length > 0) {
            [cs addObjectsFromArray:@[
                [_titleLbl.topAnchor constraintEqualToAnchor:self.topAnchor constant:16],
                [_subLbl.leadingAnchor constraintEqualToAnchor:_titleLbl.leadingAnchor],
                [_subLbl.trailingAnchor constraintLessThanOrEqualToAnchor:_toggle.leadingAnchor constant:-10],
                [_subLbl.topAnchor constraintEqualToAnchor:_titleLbl.bottomAnchor constant:3],
                [_subLbl.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-16],
            ]];
        } else {
            [cs addObject:[_titleLbl.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]];
        }
        [NSLayoutConstraint activateConstraints:cs];

        [self addTarget:self action:@selector(cardTapped) forControlEvents:UIControlEventTouchUpInside];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self applyVisualState];
    }
    return self;
}

- (void)setOn:(BOOL)on { [self setOn:on animated:NO]; }
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    [_toggle setOn:on animated:animated];
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.24 animations:^{ [self applyVisualState]; }];
    } else {
        [self applyVisualState];
    }
}

- (void)applyVisualState {
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL glass = (t.design == CLDDesignGlass);
    BOOL ny = (t.design == CLDDesignNewYear);

    _titleLbl.text = _on ? _titleOn : _titleOff;
    _titleLbl.font = [t displayFontOfSize:17.5 weight:UIFontWeightBold];
    _subLbl.font = [t bodyFontOfSize:13.0 weight:UIFontWeightRegular];

    if (nothing) {
        self.backgroundColor = _on ? t.textPrimary : t.surface;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = (_on ? t.textPrimary : t.hairline).CGColor;
        UIColor *fg = _on ? t.bg : t.textPrimary;
        _titleLbl.textColor = fg;
        _subLbl.textColor = [fg colorWithAlphaComponent:0.74];
        _iconChip.backgroundColor = [fg colorWithAlphaComponent:0.14];
        _iconView.tintColor = fg;
    } else if (glass) {
        self.backgroundColor = _on ? [t.accentBright colorWithAlphaComponent:0.32] : [UIColor colorWithWhite:1 alpha:0.09];
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = (_on ? [t.accentBright colorWithAlphaComponent:0.55] : [UIColor colorWithWhite:1 alpha:0.18]).CGColor;
        _titleLbl.textColor = UIColor.whiteColor;
        _subLbl.textColor = [UIColor colorWithWhite:1 alpha:0.78];
        _iconChip.backgroundColor = [UIColor colorWithWhite:1 alpha:0.15];
        _iconView.tintColor = UIColor.whiteColor;
    } else if (ny) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        UIColor *gold = [CLDTheme colorFromHex:pal.accent];
        UIColor *surf = [CLDTheme colorFromHex:pal.surface];
        self.backgroundColor = _on ? CLDBentoBlend(surf, [CLDTheme colorFromHex:pal.secondary], 0.35) : surf;
        self.layer.borderWidth = 1.05;
        self.layer.borderColor = [gold colorWithAlphaComponent:(_on ? 0.72 : 0.28)].CGColor;
        _titleLbl.textColor = [CLDTheme colorFromHex:pal.textPrimary];
        _subLbl.textColor = [CLDTheme colorFromHex:pal.textMuted];
        _iconChip.backgroundColor = [gold colorWithAlphaComponent:0.18];
        _iconView.tintColor = gold;
    } else {
        self.backgroundColor = _on ? CLDBentoBlend(t.surface, t.accentBright, 0.16) : t.surface;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = (_on ? [t.accentBright colorWithAlphaComponent:0.35] : [t.textPrimary colorWithAlphaComponent:0.08]).CGColor;
        _titleLbl.textColor = t.textPrimary;
        _subLbl.textColor = t.textMuted;
        _iconChip.backgroundColor = [t.accentBright colorWithAlphaComponent:_on ? 0.24 : 0.14];
        _iconView.tintColor = t.accentBright;
    }
    self.accessibilityLabel = _titleLbl.text;
    self.accessibilityValue = _on ? CLDL(@"Включено") : CLDL(@"Выключено");
}

- (void)switchChanged {
    _on = _toggle.isOn;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (!UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.24 animations:^{ [self applyVisualState]; }];
    } else {
        [self applyVisualState];
    }
    if (self.onToggle) self.onToggle(_on);
}

- (void)cardTapped {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastTap < 0.24) return;
    _lastTap = now;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self setOn:!_on animated:YES];
    if (self.onToggle) self.onToggle(_on);
}
@end

// MARK: - 8. CLDBentoSearchEmptyView

@implementation CLDBentoSearchEmptyView {
    UILabel *_titleLbl;
    UILabel *_subLbl;
    void (^_onReset)(void);
}

- (instancetype)initWithOnReset:(void (^)(void))onReset {
    if ((self = [super initWithFrame:CGRectZero])) {
        _onReset = [onReset copy];
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 26;
        self.layer.cornerCurve = kCACornerCurveContinuous;

        CLDTheme *t = CLDTheme.shared;
        BOOL nothing = (t.design == CLDDesignNothing);
        BOOL glass = (t.design == CLDDesignGlass);
        BOOL ny = (t.design == CLDDesignNewYear);
        CLDBentoApplyGlassIfNeeded(self, 26, nil);
        self.backgroundColor = glass ? [UIColor colorWithWhite:1 alpha:0.08] : t.surface;
        self.layer.borderWidth = ny ? 1.05 : 0.9;
        self.layer.borderColor = (nothing ? t.hairline
            : (ny ? [[CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent] colorWithAlphaComponent:0.35]
            : (glass ? [UIColor colorWithWhite:1 alpha:0.18]
            : [t.textPrimary colorWithAlphaComponent:0.08]))).CGColor;

        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightSemibold]]];
        iv.tintColor = nothing ? t.textMuted : t.accentBright;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:iv];

        _titleLbl = [UILabel new];
        _titleLbl.text = CLDL(@"Ничего не найдено");
        _titleLbl.font = [t displayFontOfSize:18 weight:UIFontWeightBold];
        _titleLbl.textColor = t.textPrimary;
        _titleLbl.textAlignment = NSTextAlignmentCenter;
        _titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLbl];

        _subLbl = [UILabel new];
        _subLbl.font = [t bodyFontOfSize:13.5 weight:UIFontWeightRegular];
        _subLbl.textColor = t.textMuted;
        _subLbl.textAlignment = NSTextAlignmentCenter;
        _subLbl.numberOfLines = 2;
        _subLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_subLbl];

        UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
        btn.translatesAutoresizingMaskIntoConstraints = NO;
        [btn setTitle:CLDL(@"Сбросить поиск") forState:UIControlStateNormal];
        btn.titleLabel.font = [t displayFontOfSize:15 weight:UIFontWeightBold];
        btn.backgroundColor = nothing ? t.textPrimary : (t.accentPillBg ?: t.accentBright);
        [btn setTitleColor:(nothing ? t.bg : (t.accentPillFg ?: t.bg)) forState:UIControlStateNormal];
        btn.layer.cornerRadius = 21;
        btn.layer.cornerCurve = kCACornerCurveContinuous;
        [btn addTarget:self action:@selector(resetTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:btn];

        [NSLayoutConstraint activateConstraints:@[
            [iv.topAnchor constraintEqualToAnchor:self.topAnchor constant:26],
            [iv.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_titleLbl.topAnchor constraintEqualToAnchor:iv.bottomAnchor constant:12],
            [_titleLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:20],
            [_titleLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-20],
            [_subLbl.topAnchor constraintEqualToAnchor:_titleLbl.bottomAnchor constant:6],
            [_subLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:20],
            [_subLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-20],
            [btn.topAnchor constraintEqualToAnchor:_subLbl.bottomAnchor constant:18],
            [btn.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [btn.widthAnchor constraintEqualToConstant:196],
            [btn.heightAnchor constraintEqualToConstant:42],
            [btn.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-24],
        ]];
    }
    return self;
}

- (void)updateQuery:(NSString *)query {
    if (query.length) {
        _subLbl.text = [NSString stringWithFormat:CLDL(@"По запросу «%@» настроек не нашлось"), query];
    } else {
        _subLbl.text = CLDL(@"Попробуй другое ключевое слово");
    }
}

- (void)resetTapped {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (_onReset) _onReset();
}
@end
