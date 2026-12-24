// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDRowView.h"
#import "CLDSparkChip.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"
#import "CLDShapes.h"
#import "CLDInfoCard.h"
#import "CLDLoc.h"

// The menu's switch. 0.85: one per design system, drawn in the same 34 pt control (its touch area never
// changes; the drawing may reach a little past it):
//  Material 3   — the scalloped seal (0.42): filled with the accent and a check when on, an outline when off;
//  Liquid Glass — iOS 26's switch: a capsule track (accent when on, frosted when off) and a glass knob
//                 with a light rim that stretches while the finger holds it and springs across;
//  Nothing UI   — a monochrome pill outline with a dot: on, the pill fills with ink and the dot turns
//                 paper-coloured; the dot travels with a precise, damped ease.
@implementation CLDSealToggle {
    CAShapeLayer *_track;       // glass / nothing / material / new year
    UIView *_knob;
    UIImageView *_knobGlyph;    // crisp expressive check / cross glyph inside the knob
    CAGradientLayer *_knobRim;
    BOOL _pressed;
    NSInteger _builtFor;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _builtFor = -1;
        _track = [CAShapeLayer layer];
        _track.name = @"cld.switchTrack";
        [self.layer insertSublayer:_track atIndex:0];
        _knob = [UIView new];
        _knob.layer.name = @"cld.switchKnob";
        _knob.userInteractionEnabled = NO;
        _knob.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_knob];
        _knobRim = [CAGradientLayer layer];
        _knobRim.name = @"cld.switchKnobRim";
        _knobRim.startPoint = CGPointMake(0.2, 0);
        _knobRim.endPoint = CGPointMake(0.8, 1);
        [_knob.layer addSublayer:_knobRim];
        _knobGlyph = [UIImageView new];
        _knobGlyph.contentMode = UIViewContentModeScaleAspectFit;
        _knobGlyph.userInteractionEnabled = NO;
        [_knob addSubview:_knobGlyph];
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityValue = CLDL(@"Выключено");
    }
    return self;
}
- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    self.alpha = enabled ? 1.0 : 0.42;
}
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGRect hit = CGRectUnion(self.bounds, CGRectInset([self trackRect], -6, -8));
    return CGRectContainsPoint(hit, point);
}
- (CGSize)intrinsicContentSize { return CGSizeMake(52, 36); }

// Track and knob rectangles (self coordinates; they may extend past the 34 pt control).
- (CGRect)trackRect {
    CLDDesign d = CLDTheme.shared.design;
    // MeowTok Expressive pill switch: 52 × 30 capsule track
    if (d == CLDDesignMaterial || d == CLDDesignNewYear) {
        CGRect b = self.bounds;
        return CGRectMake(CGRectGetMaxX(b) - 52, CGRectGetMidY(b) - 15, 52, 30);
    }
    CGSize s = d == CLDDesignGlass ? CGSizeMake(48, 28) : CGSizeMake(44, 24);
    CGRect b = self.bounds;
    return CGRectMake(CGRectGetMaxX(b) - s.width + 2, CGRectGetMidY(b) - s.height / 2, s.width, s.height);
}
- (CGRect)knobRectOn:(BOOL)on {
    CLDDesign d = CLDTheme.shared.design;
    CGRect t = [self trackRect];
    if (d == CLDDesignMaterial || d == CLDDesignNewYear) {
        // Expressive morphing thumb: 24 pt when ON, 20 pt when OFF, stretches smoothly while pressed
        CGFloat h = on ? 24 : 20;
        CGFloat w = _pressed ? (h + 6) : h;
        CGFloat pad = on ? 3.0 : 5.0;
        CGFloat x = on ? CGRectGetMaxX(t) - pad - w : CGRectGetMinX(t) + pad;
        return CGRectMake(x, CGRectGetMidY(t) - h / 2, w, h);
    }
    if (d == CLDDesignGlass) {
        CGFloat h = t.size.height - 4, w = _pressed ? h + 9 : h + 4;   // a capsule knob, wider while held
        CGFloat x = on ? CGRectGetMaxX(t) - 2 - w : CGRectGetMinX(t) + 2;
        return CGRectMake(x, CGRectGetMinY(t) + 2, w, h);
    }
    CGFloat dsz = on ? 12 : 9, inset = (t.size.height - dsz) / 2;   // Nothing: a dot
    CGFloat x = on ? CGRectGetMaxX(t) - inset - dsz - 2 : CGRectGetMinX(t) + inset + 2;
    return CGRectMake(x, CGRectGetMidY(t) - dsz / 2, dsz, dsz);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self paint];
}

- (void)updateKnobGlyph {
    CLDTheme *t = CLDTheme.shared;
    CLDDesign d = t.design;
    BOOL show = (d == CLDDesignMaterial || d == CLDDesignNewYear);
    _knobGlyph.hidden = !show;
    if (!show) return;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:(self.on ? 11.5 : 9.5) weight:UIImageSymbolWeightBold];
    _knobGlyph.image = [UIImage systemImageNamed:(self.on ? @"checkmark" : @"xmark") withConfiguration:cfg];
    if (d == CLDDesignNewYear) {
        _track.shadowOpacity = 0;
        _track.shadowPath = nil;
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        _knobGlyph.tintColor = self.on ? [CLDTheme colorFromHex:pal.secondary] : [CLDTheme colorFromHex:pal.bg0];
    } else {
        _knobGlyph.tintColor = self.on ? t.accentPillFg : [t.bg colorWithAlphaComponent:0.85];
    }
    CGFloat gs = self.on ? 13 : 10;
    _knobGlyph.frame = CGRectMake((_knob.bounds.size.width - gs) / 2, (_knob.bounds.size.height - gs) / 2, gs, gs);
    _knobGlyph.alpha = self.on ? 1.0 : 0.72;
}

- (void)paint {
    CLDTheme *t = CLDTheme.shared;
    CLDDesign d = t.design;
    _track.hidden = NO;
    _knob.hidden = NO;
    _builtFor = d;
    CGRect tr = [self trackRect];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _track.frame = self.bounds;
    _track.path = [UIBezierPath bezierPathWithRoundedRect:tr cornerRadius:tr.size.height / 2].CGPath;
    if (d == CLDDesignNewYear) {
        _track.shadowOpacity = 0;
        _track.shadowPath = nil;
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        UIColor *gold = [CLDTheme colorFromHex:pal.accent];
        _track.fillColor = (self.on ? [CLDTheme colorFromHex:pal.secondary] : [CLDTheme colorFromHex:pal.surface2]).CGColor;
        _track.strokeColor = [gold colorWithAlphaComponent:self.on ? 0.82 : 0.28].CGColor;
        _track.lineWidth = 1.05;
        _knob.backgroundColor = [CLDTheme colorFromHex:self.on ? pal.frost : pal.textMuted];
        _knob.layer.borderWidth = self.on ? 1.35 : 0;
        _knob.layer.borderColor = gold.CGColor;
        _knob.layer.shadowColor = (self.on ? gold : UIColor.blackColor).CGColor;
        _knob.layer.shadowOpacity = self.on ? 0.38 : 0.20;
        _knob.layer.shadowRadius = self.on ? 4.5 : 3.5;
        _knob.layer.shadowOffset = CGSizeMake(0, self.on ? 1 : 2);
        _knobRim.hidden = YES;
    } else if (d == CLDDesignMaterial) {
        _knob.layer.borderWidth = 0;
        [self m3Track];
        [self m3Knob];
        _knob.layer.shadowColor = UIColor.blackColor.CGColor;
        _knob.layer.shadowOpacity = 0.24;
        _knob.layer.shadowRadius = 4;
        _knob.layer.shadowOffset = CGSizeMake(0, 2);
        _knobRim.hidden = YES;
    } else if (d == CLDDesignGlass) {
        _track.shadowOpacity = 0;
        _track.shadowPath = nil;
        _knob.layer.borderWidth = 0;
        _track.fillColor = (self.on ? [t.accentBright colorWithAlphaComponent:0.95] : [UIColor colorWithWhite:1 alpha:0.16]).CGColor;
        _track.strokeColor = [UIColor colorWithWhite:1 alpha:self.on ? 0.25 : 0.22].CGColor;
        _track.lineWidth = 1;
        _knob.backgroundColor = [UIColor colorWithWhite:1 alpha:_pressed ? 0.72 : 0.97];
        _knob.layer.shadowColor = UIColor.blackColor.CGColor;
        _knob.layer.shadowOpacity = 0.28;
        _knob.layer.shadowRadius = 4;
        _knob.layer.shadowOffset = CGSizeMake(0, 2);
        _knobRim.hidden = NO;
        _knobRim.colors = @[ (id)[UIColor colorWithWhite:1 alpha:0.9].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.0].CGColor ];
    } else {
        _track.shadowOpacity = 0;
        _track.shadowPath = nil;
        _knob.layer.borderWidth = 0;
        UIColor *ink = t.textPrimary;
        _track.fillColor = (self.on ? ink : UIColor.clearColor).CGColor;
        _track.strokeColor = (self.on ? ink : [ink colorWithAlphaComponent:0.55]).CGColor;
        _track.lineWidth = 1.4;
        _knob.backgroundColor = self.on ? t.bg : [ink colorWithAlphaComponent:0.85];
        _knob.layer.shadowOpacity = 0;
        _knobRim.hidden = YES;
    }
    [CATransaction commit];
    CGRect kr = [self knobRectOn:self.on];
    _knob.bounds = CGRectMake(0, 0, kr.size.width, kr.size.height);
    _knob.center = CGPointMake(CGRectGetMidX(kr), CGRectGetMidY(kr));
    _knob.layer.cornerRadius = kr.size.height / 2;
    _knob.layer.shadowPath = (_knob.layer.shadowOpacity > 0)
        ? [UIBezierPath bezierPathWithRoundedRect:_knob.bounds cornerRadius:kr.size.height / 2].CGPath
        : nil;
    _knobRim.frame = _knob.bounds;
    _knobRim.cornerRadius = kr.size.height / 2;
    [self updateKnobGlyph];
}
- (void)m3Track {
    CLDTheme *t = CLDTheme.shared;
    _track.fillColor = (self.on ? t.accentBright : [t.textPrimary colorWithAlphaComponent:0.10]).CGColor;
    _track.strokeColor = (self.on ? [t.accentBright colorWithAlphaComponent:0.95] : [t.textMuted colorWithAlphaComponent:0.36]).CGColor;
    _track.lineWidth = 1.3;
    _track.shadowColor = self.on ? t.accentBright.CGColor : UIColor.clearColor.CGColor;
    _track.shadowOpacity = self.on ? 0.35 : 0.0;
    _track.shadowRadius = 7;
    _track.shadowOffset = CGSizeZero;
    _track.shadowPath = self.on ? _track.path : nil;
}
- (void)m3Knob {
    CLDTheme *t = CLDTheme.shared;
    _knob.backgroundColor = self.on ? t.accentPillBg : [t.textMuted colorWithAlphaComponent:0.75];
}

- (void)setOn:(BOOL)on { [self setOn:on animated:NO]; }
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    self.accessibilityValue = on ? CLDL(@"Включено") : CLDL(@"Выключено");
    CLDDesign d = CLDTheme.shared.design;
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [self paint];
        [CATransaction commit];
        return;
    }
    // The track colour cross-fades (layer action), the knob travels.
    [CATransaction begin];
    [CATransaction setAnimationDuration:d == CLDDesignGlass ? 0.3 : 0.22];
    [self paintTrackOnly];
    [CATransaction commit];
    if (d == CLDDesignMaterial || d == CLDDesignNewYear) {   // expressive spring travel with subtle glyph pop
        _knobGlyph.transform = CGAffineTransformMakeScale(0.55, 0.55);
        [UIView animateWithDuration:0.38 delay:0 usingSpringWithDamping:0.62 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            [self paintKnobOnly];
            self->_knobGlyph.transform = CGAffineTransformIdentity;
        } completion:nil];
    } else if (d == CLDDesignGlass) {
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.68 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ [self paintKnobOnly]; } completion:nil];
    } else {
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                         animations:^{ [self paintKnobOnly]; } completion:nil];
    }
}
- (void)paintTrackOnly {
    CLDTheme *t = CLDTheme.shared;
    if (t.design == CLDDesignNewYear) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        _track.fillColor = (self.on ? [CLDTheme colorFromHex:pal.secondary] : [CLDTheme colorFromHex:pal.surface2]).CGColor;
        _track.strokeColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:self.on ? 0.85 : 0.35].CGColor;
    } else if (t.design == CLDDesignMaterial) [self m3Track];
    else if (t.design == CLDDesignGlass) {
        _track.fillColor = (self.on ? [t.accentBright colorWithAlphaComponent:0.95] : [UIColor colorWithWhite:1 alpha:0.16]).CGColor;
    } else {
        UIColor *ink = t.textPrimary;
        _track.fillColor = (self.on ? ink : UIColor.clearColor).CGColor;
        _track.strokeColor = (self.on ? ink : [ink colorWithAlphaComponent:0.55]).CGColor;
    }
}
- (void)paintKnobOnly {
    CLDTheme *t = CLDTheme.shared;
    CGRect kr = [self knobRectOn:self.on];
    _knob.bounds = CGRectMake(0, 0, kr.size.width, kr.size.height);
    _knob.center = CGPointMake(CGRectGetMidX(kr), CGRectGetMidY(kr));
    _knob.layer.cornerRadius = kr.size.height / 2;
    if (t.design == CLDDesignNewYear) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        UIColor *gold = [CLDTheme colorFromHex:pal.accent];
        _knob.backgroundColor = [CLDTheme colorFromHex:self.on ? pal.frost : pal.textMuted];
        _knob.layer.borderWidth = self.on ? 1.35 : 0;
        _knob.layer.borderColor = gold.CGColor;
        _knob.layer.shadowColor = (self.on ? gold : UIColor.blackColor).CGColor;
        _knob.layer.shadowOpacity = self.on ? 0.38 : 0.20;
        _knob.layer.shadowRadius = self.on ? 4.5 : 3.5;
    } else if (t.design == CLDDesignMaterial) { _knob.layer.borderWidth = 0; [self m3Knob]; }
    else if (t.design == CLDDesignNothing) { _knob.layer.borderWidth = 0; _knob.backgroundColor = self.on ? t.bg : [t.textPrimary colorWithAlphaComponent:0.85]; }
    else { _knob.layer.borderWidth = 0; _knob.backgroundColor = [UIColor colorWithWhite:1 alpha:_pressed ? 0.72 : 0.97]; }
    _knob.layer.shadowPath = (_knob.layer.shadowOpacity > 0)
        ? [UIBezierPath bezierPathWithRoundedRect:_knob.bounds cornerRadius:kr.size.height / 2].CGPath
        : nil;
    _knobRim.frame = _knob.bounds;
    _knobRim.cornerRadius = kr.size.height / 2;
    [self updateKnobGlyph];
}

// Held: the glass knob grows and goes clearer (Apple's «lifted» glass); Nothing: a small, exact press.
- (void)setPressedLook:(BOOL)p {
    if (_pressed == p) return;
    _pressed = p;
    CLDDesign d = CLDTheme.shared.design;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        _knob.transform = CGAffineTransformIdentity;
        [self paintKnobOnly];
        return;
    }
    if (d == CLDDesignMaterial || d == CLDDesignNewYear) {
        [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ [self paintKnobOnly]; } completion:nil];
    } else if (d == CLDDesignGlass) {
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            [self paintKnobOnly];
            self->_knob.transform = p ? CGAffineTransformMakeScale(1.12, 1.12) : CGAffineTransformIdentity;
        } completion:nil];
    } else {
        [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ self->_knob.transform = p ? CGAffineTransformMakeScale(0.82, 0.82) : CGAffineTransformIdentity; } completion:nil];
    }
}
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self setPressedLook:YES];
    return [super beginTrackingWithTouch:touch withEvent:event];
}
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [super endTrackingWithTouch:touch withEvent:event];
    [self setPressedLook:NO];
}
- (void)cancelTrackingWithEvent:(UIEvent *)event {
    [super cancelTrackingWithEvent:event];
    [self setPressedLook:NO];
}

- (void)tapped {
    [self setOn:!self.on animated:YES];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
@end

@implementation CLDMiniPreview
+ (instancetype)previewWithDraw:(void (^)(CGContextRef, CGRect))draw {
    CLDMiniPreview *p = [[CLDMiniPreview alloc] initWithFrame:CGRectMake(0, 0, 44, 26)];
    p.draw = draw;
    p.opaque = NO;
    p.backgroundColor = UIColor.clearColor;
    p.userInteractionEnabled = NO;
    p.contentMode = UIViewContentModeRedraw;
    return p;
}
- (void)drawRect:(CGRect)rect {
    if (self.draw) self.draw(UIGraphicsGetCurrentContext(), self.bounds);
}
@end

// 2.1.24: a tile with its own top and bottom corners (one path, so the corners can move between two shapes)
static UIBezierPath *CLDTilePath(CGRect r, CGFloat top, CGFloat bottom) {
    CGFloat lim = r.size.height / 2;
    top = MAX(0, MIN(top, lim)); bottom = MAX(0, MIN(bottom, lim));
    CGFloat x0 = CGRectGetMinX(r), x1 = CGRectGetMaxX(r), y0 = CGRectGetMinY(r), y1 = CGRectGetMaxY(r);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(x0 + top, y0)];
    [p addLineToPoint:CGPointMake(x1 - top, y0)];
    [p addArcWithCenter:CGPointMake(x1 - top, y0 + top) radius:top startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(x1, y1 - bottom)];
    [p addArcWithCenter:CGPointMake(x1 - bottom, y1 - bottom) radius:bottom startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(x0 + bottom, y1)];
    [p addArcWithCenter:CGPointMake(x0 + bottom, y1 - bottom) radius:bottom startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(x0, y0 + top)];
    [p addArcWithCenter:CGPointMake(x0 + top, y0 + top) radius:top startAngle:M_PI endAngle:M_PI * 1.5 clockwise:YES];
    [p closePath];
    return p;
}
static UIColor *CLDMixColor(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1]; [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [[UIColor alloc] initWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:a1 + (a2 - a1) * t];
}

@implementation CLDRowView {
    CLDRowTrailing _trailing;
    CLDSparkChip *_chip;
    UIImageView *_icon;          // 2.1.24: Material 3 — a plain icon, as in the reference's lists
    CAShapeLayer *_tile;
    BOOL _held;
    UILabel *_title, *_subtitle, *_valueLabel;
    CLDSealToggle *_toggle;
    UIImageView *_chevron;
    UIView *_separator;
    UIView *_highlight;
    UIButton *_info;
    CFTimeInterval _lastTapAt;
}

- (instancetype)initWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                      subtitle:(NSString *)subtitle
                      trailing:(CLDRowTrailing)trailing {
    if ((self = [super initWithFrame:CGRectZero])) {
        _trailing = trailing;
        _symbolName = [symbol copy];

        _highlight = [[UIView alloc] init];
        _highlight.alpha = 0;
        _highlight.userInteractionEnabled = NO;
        [self addSubview:_highlight];

        _chip = [[CLDSparkChip alloc] initWithSymbol:symbol soft:NO];
        [self addSubview:_chip];
        _tile = [CAShapeLayer layer];
        _tile.name = @"cld.rowTile";
        _tile.hidden = YES;
        [self.layer insertSublayer:_tile atIndex:0];
        UIImage *glyph = symbol.length ? [UIImage systemImageNamed:symbol withConfiguration:
                          [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightRegular]] : nil;
        _icon = [[UIImageView alloc] initWithImage:glyph];
        _icon.contentMode = UIViewContentModeCenter;
        _icon.userInteractionEnabled = NO;
        [self addSubview:_icon];

        // 0.85: text written for Material 3 names the design system chosen now.
        title = [CLDTheme styled:title]; subtitle = [CLDTheme styled:subtitle];
        _title = [UILabel new]; _title.text = title;
        _subtitle = [UILabel new]; _subtitle.text = subtitle;
        [self addSubview:_title];
        if (subtitle.length) [self addSubview:_subtitle];

        if (trailing == CLDTrailingToggle) {
            _toggle = [CLDSealToggle new];
            [_toggle addTarget:self action:@selector(toggleChanged) forControlEvents:UIControlEventValueChanged];
            [self addSubview:_toggle];
            if (subtitle.length) {
                _info = [UIButton buttonWithType:UIButtonTypeSystem];
                [_info setImage:[UIImage systemImageNamed:@"info.circle" withConfiguration:
                                 [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
                _info.alpha = 0;
                _info.accessibilityLabel = subtitle;
                [_info addTarget:self action:@selector(infoTapped) forControlEvents:UIControlEventTouchUpInside];
                [self addSubview:_info];
            }
        }
        if (trailing == CLDTrailingValueChevron) {
            _valueLabel = [UILabel new];
            _valueLabel.textAlignment = NSTextAlignmentRight;
            [self addSubview:_valueLabel];
        }
        if (trailing == CLDTrailingChevron || trailing == CLDTrailingValueChevron) {
            _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
            _chevron.contentMode = UIViewContentModeScaleAspectFit;
            [self addSubview:_chevron];
        }

        _separator = [[UIView alloc] init];
        [self addSubview:_separator];

        [self addTarget:self action:@selector(touchDown) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(touchUp)   forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addTarget:self action:@selector(fire)      forControlEvents:UIControlEventTouchUpInside];

        self.isAccessibilityElement = (trailing != CLDTrailingNone);
        [self applyTheme];
        [self updateAccessibility];
    }
    return self;
}

- (void)updateAccessibility {
    self.isAccessibilityElement = (_below == nil) && (_title.text.length > 0 || _trailing != CLDTrailingNone);
    if (!self.isAccessibilityElement) return;
    self.accessibilityLabel = _title.text ?: @"";
    if (_trailing == CLDTrailingToggle) {
        self.accessibilityValue = _toggle.isOn ? CLDL(@"Включено") : CLDL(@"Выключено");
        self.accessibilityHint = _subtitle.text.length ? _subtitle.text : nil;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    } else if (_trailing == CLDTrailingValueChevron) {
        self.accessibilityValue = _valueLabel.text ?: @"";
        self.accessibilityHint = _subtitle.text.length ? _subtitle.text : nil;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    } else {
        self.accessibilityValue = nil;
        self.accessibilityHint = _subtitle.text.length ? _subtitle.text : nil;
        self.accessibilityTraits = self.onTap ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText;
    }
}

- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    self.alpha = enabled ? 1.0 : 0.45;
    _toggle.enabled = enabled;
}

- (void)setValue:(NSString *)value {
    _value = [value copy];
    _valueLabel.text = value;
    [self updateAccessibility];
    [self setNeedsLayout];
}
- (void)setPreview:(UIView *)preview {
    [_preview removeFromSuperview];
    _preview = preview;
    preview.userInteractionEnabled = NO;
    if (preview) [self addSubview:preview];
    [self setNeedsLayout];
}
- (void)infoTapped {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onInfo) { self.onInfo(); return; }
    // 2.1.24: what the function does, in the same window as the badges' (the reference's (i))
    [CLDInfoCard showWithIcon:nil tint:nil title:_title.text body:_subtitle.text details:@[]];
}
static BOOL CLDM3(void) { return CLDTheme.shared.design == CLDDesignMaterial; }
// Keep clean subtitles visible under titles in Expressive M3 & New Year (like modern cards).
- (BOOL)folded { return NO; }
- (void)setTileFill:(UIColor *)f { _tileFill = f; [self setNeedsLayout]; }
- (void)setBelow:(UIView *)below {
    [_below removeFromSuperview];
    _below = below;
    if (below) [self addSubview:below];
    [self updateAccessibility];
    [self setNeedsLayout];
}
- (CGFloat)preferredHeight {
    CLDTheme *t = CLDTheme.shared;
    CGFloat bh = _below.bounds.size.height > 1 ? _below.bounds.size.height : 40;
    if (_below && !_title.text.length && !_symbolName.length) return bh + 24;   // 2.1.26: a preview tile — the picture only
    CGFloat baseW = self.bounds.size.width > 60 ? self.bounds.size.width : MIN(680.0, UIScreen.mainScreen.bounds.size.width - 32.0);
    CGFloat titleH = _title.font ? ceil(_title.font.lineHeight) : 20.0;
    if (!CLDM3()) {
        CGFloat rowBase = MAX(62.0, MAX(t.rowHeight, titleH + (_subtitle.superview ? 36.0 : 30.0)));
        return rowBase + (_below ? bh + 16 : 0);
    }
    if (_below) return MAX(60.0, titleH + 32.0) + bh + 16;
    if (_subtitle.superview && ![self folded]) {
        CGFloat w = baseW - 60 - 16 - (_toggle ? 60 : 0) - (_chevron ? 24 : 0) - (_preview ? 52 : 0) - (_valueLabel ? 96 : 0);
        UIFont *subFont = _subtitle.font ?: [t bodyFontOfSize:13.0 weight:UIFontWeightRegular];
        CGFloat h = [_subtitle.text boundingRectWithSize:CGSizeMake(MAX(60, w), CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                                              attributes:@{NSFontAttributeName: subFont} context:nil].size.height;
        CGFloat needed = titleH + MIN(h, subFont.lineHeight * 2.2) + 28.0;
        return MAX(72.0, MIN(100.0, ceil(needed)));
    }
    return MAX(62.0, titleH + 36.0);
}
- (CLDRowTrailing)trailingKind { return _trailing; }
- (BOOL)isOn { return _toggle.isOn; }
- (NSString *)titleText { return _title.text; }
- (NSString *)subtitleText { return _subtitle.text; }
- (void)setOn:(BOOL)on { [_toggle setOn:on animated:NO]; [self updateAccessibility]; [self setNeedsLayout]; }
- (void)setShowSeparator:(BOOL)show { _showSeparator = show; _separator.hidden = !show; }

- (void)toggleChanged {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self updateAccessibility];
    if (_info) {
        [self setNeedsLayout];
        if (UIAccessibilityIsReduceMotionEnabled()) [self layoutIfNeeded];
        else [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.4
                                  options:UIViewAnimationOptionBeginFromCurrentState animations:^{ [self layoutIfNeeded]; } completion:nil];
    }
    if (self.onToggle) self.onToggle(_toggle.isOn);
}
- (void)fire {
    CFTimeInterval now = CACurrentMediaTime();
    if (_toggle && !self.onTap) {
        if (now - _lastTapAt < 0.22) return;
        _lastTapAt = now;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        [_toggle setOn:!_toggle.isOn animated:YES];
        [self toggleChanged];
        return;
    }
    // Prevent accidental rapid double-tap from pushing duplicate screens or double-opening sheets
    if (now - _lastTapAt < 0.24) return;
    _lastTapAt = now;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    if (self.onTap) self.onTap();
}

// Press (0.85): Material — a soft highlight; Liquid Glass — the row also gives a little under the finger
// and springs back; Nothing — an exact, quick dip. The row's frame stays: only a transform.
- (void)holdTile:(BOOL)held {
    if (_tile.hidden || _held == held) return;
    _held = held;
    CGPathRef to = CLDTilePath(self.bounds, held ? 16 : _tileTop, held ? 16 : _tileBottom).CGPath;
    UIColor *fill = held ? CLDMixColor(_tileFill, CLDTheme.shared.textPrimary, 0.08) : _tileFill;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _tile.path = to;
        _tile.fillColor = fill.CGColor;
        [CATransaction commit];
        return;
    }
    CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:@"path"];
    a.fromValue = (__bridge id)(_tile.presentationLayer.path ?: _tile.path);
    a.toValue = (__bridge id)to;
    a.damping = held ? 14 : 24; a.stiffness = held ? 420 : 380; a.mass = 1;
    a.duration = a.settlingDuration;
    _tile.path = to;
    [_tile addAnimation:a forKey:@"cld.corners"];
    CABasicAnimation *c = [CABasicAnimation animationWithKeyPath:@"fillColor"];
    c.fromValue = (__bridge id)(_tile.presentationLayer.fillColor ?: _tile.fillColor);
    c.toValue = (__bridge id)fill.CGColor;
    c.duration = held ? 0.12 : 0.22;
    _tile.fillColor = fill.CGColor;
    [_tile addAnimation:c forKey:@"cld.fill"];
}
- (void)touchDown {
    CLDDesign d = CLDTheme.shared.design;
    if (!_tile.hidden) { [self holdTile:YES]; return; }
    if (UIAccessibilityIsReduceMotionEnabled()) {
        _highlight.alpha = 1;
        self.transform = CGAffineTransformIdentity;
        return;
    }
    [UIView animateWithDuration:d == CLDDesignNothing ? 0.08 : 0.11 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_highlight.alpha = 1;
        CGFloat sc = (d == CLDDesignGlass) ? 0.975 : 0.986;
        self.transform = CGAffineTransformMakeScale(sc, sc);
    } completion:nil];
}
- (void)touchUp {
    CLDDesign d = CLDTheme.shared.design;
    if (!_tile.hidden) { [self holdTile:NO]; return; }
    if (UIAccessibilityIsReduceMotionEnabled()) {
        _highlight.alpha = 0;
        self.transform = CGAffineTransformIdentity;
        return;
    }
    [UIView animateWithDuration:d == CLDDesignNothing ? 0.18 : 0.38 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0.45
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self->_highlight.alpha = 0; self.transform = CGAffineTransformIdentity; } completion:nil];
}

- (void)applyTheme {
    CLDTheme *t = CLDTheme.shared;
    [_chip applyTheme];
    BOOL m3 = CLDM3();
    // icons of rows: the text colour a little back (on-surface-variant)
    _icon.tintColor = CLDMixColor(t.surface, t.textPrimary, 0.78);
    _highlight.backgroundColor = t.design == CLDDesignNothing ? [t.textPrimary colorWithAlphaComponent:0.06]
                               : [UIColor colorWithWhite:1 alpha:t.design == CLDDesignGlass ? 0.10 : 0.06];
    _highlight.layer.cornerRadius = t.design == CLDDesignMaterial ? 0 : 12;
    _highlight.layer.cornerCurve = kCACornerCurveContinuous;
    _title.font = [t displayFontOfSize:16.5 weight:UIFontWeightBold];
    _title.textColor = t.textPrimary;
    _subtitle.font = [t bodyFontOfSize:13.0 weight:UIFontWeightRegular];
    _subtitle.textColor = t.textMuted;
    _valueLabel.font = [t displayFontOfSize:13.5 weight:UIFontWeightBold];
    _valueLabel.textColor = t.design == CLDDesignNothing ? t.textPrimary : t.accentBright;
    _valueLabel.textAlignment = NSTextAlignmentCenter;
    _valueLabel.backgroundColor = t.design == CLDDesignNothing
        ? [t.textPrimary colorWithAlphaComponent:0.10]
        : [t.accentBright colorWithAlphaComponent:0.16];
    _valueLabel.layer.name = @"cld.rowValue";
    _valueLabel.layer.cornerRadius = 14;
    _valueLabel.layer.cornerCurve = kCACornerCurveContinuous;
    _valueLabel.layer.masksToBounds = YES;
    _chevron.tintColor = t.textMuted;
    _separator.backgroundColor = t.design == CLDDesignMaterial ? [t.textPrimary colorWithAlphaComponent:0.08] : t.hairline;
    _title.font = t.design == CLDDesignNothing ? [t bodyFontOfSize:16.0 weight:UIFontWeightSemibold] : _title.font;
    if (m3) {   // Expressive MeowTok row typography: bold readable title + crisp subtitle (matches competitor scale)
        _title.font = [t displayFontOfSize:16.5 weight:UIFontWeightBold];
        _subtitle.font = [t bodyFontOfSize:13.0 weight:UIFontWeightRegular];
        _subtitle.numberOfLines = 2;
        _valueLabel.backgroundColor = [t.accentBright colorWithAlphaComponent:0.20];
        _valueLabel.textColor = t.accentPillBg ?: t.accentBright;
        _valueLabel.font = [t displayFontOfSize:13.5 weight:UIFontWeightBold];
        [_info setImage:[UIImage systemImageNamed:@"info.circle.fill" withConfiguration:
                         [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular]] forState:UIControlStateNormal];
        _info.tintColor = [t.textMuted colorWithAlphaComponent:0.75];
    } else {
        _subtitle.numberOfLines = 2;
        [_info setImage:[UIImage systemImageNamed:@"info.circle" withConfiguration:
                         [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
        _info.tintColor = t.design == CLDDesignNothing ? t.textPrimary : t.accentBright;
    }
    [_toggle setNeedsLayout];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CLDTheme *t = CLDTheme.shared;
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, pad = 15, chip = t.chipSize;
    BOOL tiled = _tileFill && CLDM3();
    _tile.hidden = !tiled;
    if (tiled) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _tile.frame = self.bounds;
        if (![_tile animationForKey:@"cld.corners"]) _tile.path = CLDTilePath(self.bounds, _held ? 16 : _tileTop, _held ? 16 : _tileBottom).CGPath;
        if (![_tile animationForKey:@"cld.fill"]) _tile.fillColor = (_held ? CLDMixColor(_tileFill, t.textPrimary, 0.08) : _tileFill).CGColor;
        [CATransaction commit];
    }
    if (CLDM3()) { [self layoutM3]; return; }
    if (_below && !_title.text.length && !_symbolName.length) {
        _icon.hidden = YES; _chip.hidden = YES; _separator.hidden = YES;
        _below.frame = CGRectMake(pad, 12, W - pad * 2, H - 24);
        return;
    }
    _icon.hidden = YES;
    _chip.hidden = NO;
    _subtitle.hidden = NO;
    _highlight.hidden = NO;
    _separator.hidden = !_showSeparator;
    _title.numberOfLines = 1;
    if (_below) { CGFloat bh = _below.bounds.size.height > 1 ? _below.bounds.size.height : 40; _below.frame = CGRectMake(pad, H - bh - 8, W - pad * 2, bh); }
    // 2.1.35 (owner's photos: with Liquid Glass the name of a row with tiles under it — «Иконка», «Дизайн-система» — sat in
    // the middle of the tiles): the name, its icon and its controls take the line above the tiles, not the whole row.
    CGFloat rowH = H;
    if (_below) H = MAX(44, H - (_below.bounds.size.height > 1 ? _below.bounds.size.height : 40) - 14);

    _highlight.frame = CGRectMake(0, 0, W, rowH);
    _separator.frame = CGRectMake(pad + chip + 14, 0, W - (pad + chip + 14), 1.0 / UIScreen.mainScreen.scale);
    _chip.frame = CGRectMake(pad, (H - chip) / 2, chip, chip);

    CGFloat rightX = W - pad;
    if (_toggle)   { _toggle.frame = CGRectMake(rightX - 52, (H - 36) / 2, 52, 36); rightX -= 56; }
    if (_chevron)  { _chevron.frame = CGRectMake(rightX - 9, (H - 15) / 2, 9, 15); rightX -= 22; }
    if (_preview) {
        CGSize ps = _preview.bounds.size;
        if (ps.width < 1) ps = CGSizeMake(44, 26);
        _preview.frame = CGRectMake(rightX - ps.width, (H - ps.height) / 2, ps.width, ps.height);
        rightX -= ps.width + 8;
    }
    if (_valueLabel) {
        BOOL hasVal = _valueLabel.text.length > 0;
        _valueLabel.hidden = !hasVal;
        if (hasVal) {
            CGFloat rawW = ceil([_valueLabel sizeThatFits:CGSizeMake(W / 2, 26)].width) + 20;
            CGFloat vw = MIN(rawW, MAX(48, (rightX - (pad + chip + 14)) * 0.48));
            _valueLabel.frame = CGRectMake(rightX - vw, (H - 28) / 2, vw, 28);
            _valueLabel.layer.cornerRadius = 14;
            rightX -= vw + 8;
        }
    }

    CGFloat textX = pad + chip + 14;
    CGFloat textW = MAX(20, rightX - textX - 6);
    BOOL fold = [self folded];
    CGFloat thLine = MAX(20.0, ceil(_title.font ? _title.font.lineHeight : 20.0));
    if (_subtitle.superview && !fold) {
        CGFloat sh = MIN(ceil([_subtitle sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height), 38.0);
        CGFloat blk = thLine + 2.0 + sh;
        CGFloat ty = MAX(4.0, floor((H - blk) / 2.0));
        _title.frame = CGRectMake(textX, ty, textW, thLine);
        // 0.71 (owner's photo: the text of a switched-off row ran onto its icon): a frame set while
        // the folded scale was still on came out wider — identity first, then the frame.
        _subtitle.transform = CGAffineTransformIdentity;
        _subtitle.frame = CGRectMake(textX, ty + thLine + 2.0, textW, sh);
        _subtitle.alpha = 1;
        _info.alpha = 0;
        _info.transform = CGAffineTransformMakeScale(0.4, 0.4);
    } else {
        CGFloat tw = _info ? MAX(0, MIN(textW - 30, ceil([_title sizeThatFits:CGSizeMake(textW, thLine)].width))) : textW;
        _title.frame = CGRectMake(textX, floor((H - thLine) / 2.0), tw, thLine);
        if (_subtitle.superview) {   // folded: the subtitle melts into the ⓘ
            _subtitle.transform = CGAffineTransformIdentity;
            _subtitle.frame = CGRectMake(textX, H / 2 + 1, textW, 16);
            _subtitle.alpha = 0;
            _subtitle.transform = CGAffineTransformMakeScale(0.85, 0.85);
        }
        _info.alpha = 1;
        _info.transform = CGAffineTransformIdentity;
    }
    if (_info) _info.frame = CGRectMake(CGRectGetMaxX(_title.frame) + 2, (H - 34) / 2, 34, 34);
}
// 2.1.24: the reference's list row — 16 pt in, a 24 pt icon, the name at 56 pt, then the (i) and the switch on the right;
// a choice row holds its segments under the name.
- (void)layoutM3 {
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, pad = 16;
    if (_below && !_title.text.length && !_symbolName.length) {   // a preview tile
        _icon.hidden = YES; _chip.hidden = YES; _separator.hidden = YES; _highlight.hidden = YES;
        _below.frame = CGRectMake(pad, 12, W - pad * 2, H - 24);
        return;
    }
    CGFloat top = _below ? 56 : H;   // the line with the name
    // 2.1.31 (owner: «убери значок в начале функций, по типу у конаты заяц, замени их на разные формы Material 3»): a row
    // starts with a Material 3 Expressive shape of its own (cookie, four-leaf, eight-leaf, burst, sunny — the same one
    // for the same row every time), in the accent's tonal colour, no picture in it.
    // Unified MeowTok Expressive squircle icon chip on every row (no plain floating icons)
    _icon.hidden = YES;
    _chip.hidden = !_symbolName.length;
    if (!_chip.hidden) {
        if (!_chip.soft) _chip.soft = YES;
        _chip.glyph.hidden = NO;
    }
    _highlight.frame = self.bounds;
    _highlight.hidden = !_tile.hidden ? YES : NO;
    _separator.hidden = !_showSeparator;
    CGFloat sepX = !_chip.hidden ? (pad + 42 + 14) : pad;
    _separator.frame = CGRectMake(sepX, 0, MAX(0, W - sepX - pad), 1.0 / UIScreen.mainScreen.scale);
    if (!_chip.hidden) _chip.frame = CGRectMake(pad, (top - 42) / 2, 42, 42);
    CGFloat textX = !_chip.hidden ? (pad + 42 + 14) : pad, rightX = W - pad;
    if (_toggle) { _toggle.frame = CGRectMake(rightX - 54, (top - 34) / 2, 54, 34); rightX -= 54 + 6; }
    if (_info) {
        _info.alpha = 0;
        _info.hidden = YES;
    }
    if (_chevron) { _chevron.frame = CGRectMake(rightX - 9, (top - 15) / 2, 9, 15); rightX -= 20; }
    if (_preview) {
        CGSize ps = _preview.bounds.size;
        if (ps.width < 1) ps = CGSizeMake(44, 26);
        _preview.frame = CGRectMake(rightX - ps.width, (top - ps.height) / 2, ps.width, ps.height);
        rightX -= ps.width + 8;
    }
    if (_valueLabel) {
        BOOL hasVal = _valueLabel.text.length > 0;
        _valueLabel.hidden = !hasVal;
        if (hasVal) {
            CGFloat rawW = ceil([_valueLabel sizeThatFits:CGSizeMake(W / 2, 26)].width) + 20;
            CGFloat vw = MIN(rawW, MAX(48, (rightX - textX) * 0.48));
            _valueLabel.frame = CGRectMake(rightX - vw, (top - 28) / 2, vw, 28);
            _valueLabel.layer.cornerRadius = 14;
            rightX -= vw + 10;
        }
    }
    CGFloat textW = MAX(20, rightX - textX);
    BOOL sub = _subtitle.superview && ![self folded];
    _subtitle.transform = CGAffineTransformIdentity;
    _subtitle.hidden = !sub;
    if (sub) {
        _title.numberOfLines = 1;
        CGFloat th = MAX(21.0, ceil(_title.font ? _title.font.lineHeight : 21.0));
        CGFloat sh = MIN(ceil([_subtitle sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height), 42.0);
        CGFloat block = th + 2.0 + sh, y = MAX(4.0, floor((top - block) / 2.0));
        _title.frame = CGRectMake(textX, y, textW, th);
        _subtitle.frame = CGRectMake(textX, y + th + 2.0, textW, sh);
        _subtitle.alpha = 1;
    } else {
        _title.numberOfLines = 2;
        CGFloat th = MIN(ceil([_title sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height), 48.0);
        _title.frame = CGRectMake(textX, floor((top - th) / 2.0), textW, th);
    }
    if (_below) { CGFloat bh = _below.bounds.size.height > 1 ? _below.bounds.size.height : 44; _below.frame = CGRectMake(pad, 60, W - pad * 2, bh); }
}
@end

// Expressive MeowTok sliding capsule segmented control (floating pill indicator, crisp contrast, spring bounce).
@implementation CLDSegments {
    NSArray<NSString *> *_labels;
    NSMutableArray<UILabel *> *_parts;
    CAShapeLayer *_outline;
    UIView *_fill;
}
- (instancetype)initWithLabels:(NSArray<NSString *> *)labels chosen:(NSInteger)chosen {
    if ((self = [super initWithFrame:CGRectZero])) {
        _labels = [labels copy];
        _chosen = chosen;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        _fill = [UIView new];
        _fill.layer.name = @"cld.segFill";
        _fill.layer.cornerCurve = kCACornerCurveContinuous;
        _fill.userInteractionEnabled = NO;
        [self addSubview:_fill];
        _parts = [NSMutableArray array];
        for (NSUInteger i = 0; i < labels.count; i++) {
            UILabel *l = [UILabel new];
            l.textAlignment = NSTextAlignmentCenter;
            l.adjustsFontSizeToFitWidth = YES;
            l.minimumScaleFactor = 0.68;
            [self addSubview:l];
            [_parts addObject:l];
        }
        _outline = [CAShapeLayer layer];
        _outline.name = @"cld.segOutline";
        _outline.fillColor = UIColor.clearColor.CGColor;
        _outline.lineWidth = 1.0;
        [self.layer addSublayer:_outline];
        self.clipsToBounds = YES;
        [self addTarget:self action:@selector(tapped:forEvent:) forControlEvents:UIControlEventTouchUpInside];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self paint];
    }
    return self;
}
- (void)setChosen:(NSInteger)chosen { _chosen = chosen; [self paint]; [self setNeedsLayout]; }
- (void)paint {
    CLDTheme *t = CLDTheme.shared;
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL glass = (t.design == CLDDesignGlass);
    BOOL ny = (t.design == CLDDesignNewYear);
    if (nothing) {
        self.backgroundColor = t.surface2 ?: t.surface;
        _outline.strokeColor = t.hairline.CGColor;
        _fill.backgroundColor = t.textPrimary;
        _fill.layer.shadowOpacity = 0.0;
    } else if (glass) {
        self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        _outline.strokeColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
        _fill.backgroundColor = [t.accentBright colorWithAlphaComponent:0.88];
        _fill.layer.shadowColor = t.accentBright.CGColor;
        _fill.layer.shadowOpacity = 0.24;
        _fill.layer.shadowRadius = 8;
        _fill.layer.shadowOffset = CGSizeMake(0, 2);
    } else if (ny) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        UIColor *gold = [CLDTheme colorFromHex:pal.accent];
        self.backgroundColor = [[CLDTheme colorFromHex:pal.surface2] colorWithAlphaComponent:0.95];
        _outline.strokeColor = [gold colorWithAlphaComponent:0.35].CGColor;
        _fill.backgroundColor = [CLDTheme colorFromHex:pal.secondary];
        _fill.layer.shadowColor = gold.CGColor;
        _fill.layer.shadowOpacity = 0.28;
        _fill.layer.shadowRadius = 8;
        _fill.layer.shadowOffset = CGSizeMake(0, 2);
    } else {
        self.backgroundColor = [(t.surface2 ?: t.surface) colorWithAlphaComponent:0.95];
        _outline.strokeColor = [t.accentBright colorWithAlphaComponent:0.22].CGColor;
        _fill.backgroundColor = t.accentPillBg ?: t.accentBright;
        _fill.layer.shadowColor = t.accentBright.CGColor;
        _fill.layer.shadowOpacity = 0.28;
        _fill.layer.shadowRadius = 8;
        _fill.layer.shadowOffset = CGSizeMake(0, 2);
    }
    UIColor *activeFg = nothing ? t.bg : (glass ? t.controlOnFg : (ny ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().frost] : (t.accentPillFg ?: t.bg)));
    for (NSUInteger i = 0; i < _parts.count; i++) {
        BOOL on = (NSInteger)i == _chosen;
        NSString *lbl = _labels[i];
        BOOL mono = [lbl.uppercaseString isEqualToString:@"NOTHING"] || [lbl.uppercaseString isEqualToString:@"NOTHING UI"];
        _parts[i].text = on ? [@"✓ " stringByAppendingString:lbl] : lbl;
        _parts[i].font = mono
            ? [UIFont monospacedSystemFontOfSize:13.5 weight:(on ? UIFontWeightBold : UIFontWeightMedium)]
            : [t displayFontOfSize:14.5 weight:(on ? UIFontWeightBold : UIFontWeightSemibold)];
        _parts[i].textColor = on ? activeFg : t.textPrimary;
    }
    if (_chosen >= 0 && _chosen < (NSInteger)_labels.count) {
        self.accessibilityValue = _labels[(NSUInteger)_chosen];
    }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    if (W < 2 || H < 2) return;
    CGFloat n = MAX(1, _parts.count), inset = 3.5;
    CGFloat w = (W - inset * 2) / n;
    self.layer.cornerRadius = H / 2;
    _outline.frame = self.bounds;
    _outline.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.5, 0.5) cornerRadius:MAX(0, H / 2 - 0.5)].CGPath;
    for (NSUInteger i = 0; i < _parts.count; i++) {
        _parts[i].frame = CGRectMake(inset + i * w + 4, 0, MAX(0, w - 8), H);
    }
    if (_chosen >= 0 && _chosen < (NSInteger)_parts.count) {
        CGRect f = CGRectMake(inset + _chosen * w, inset, w, H - inset * 2);
        _fill.frame = f;
        _fill.layer.cornerRadius = f.size.height / 2;
        _fill.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_fill.bounds cornerRadius:_fill.layer.cornerRadius].CGPath;
    }
    _fill.hidden = _chosen < 0 || _chosen >= (NSInteger)_parts.count;
}
- (void)tapped:(UIControl *)c forEvent:(UIEvent *)e {
    UITouch *touch = e.allTouches.anyObject;
    NSInteger i = touch
        ? (NSInteger)floor([touch locationInView:self].x / MAX(1, self.bounds.size.width / MAX(1, _parts.count)))
        : (_chosen + 1) % MAX(1, (NSInteger)_parts.count);
    if (i < 0 || i >= (NSInteger)_parts.count || i == _chosen) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    _chosen = i;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [self paint];
        [self layoutSubviews];
    } else {
        _fill.transform = CGAffineTransformMakeScale(0.94, 0.94);
        [UIView animateWithDuration:0.38 delay:0 usingSpringWithDamping:0.68 initialSpringVelocity:0.55
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            [self paint];
            [self layoutSubviews];
            self->_fill.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
    if (self.onPick) self.onPick(i);
}
@end

// 2.1.32 (owner's photos 27.11: the icons, accents and design systems lay over each other, with a hole after them): each
// tile's tag is its number, and its picture and name were found by the tags 1 and 2 — -viewWithTag: answers with the view
// itself first, so tile 1 «was» its own picture (and was moved onto tile 0) and tile 2 its own name (and was hidden).
// The picture and the name have tags no tile number can reach.
static const NSInteger kTilePicTag = 0x71E1, kTileNameTag = 0x71E2;
@implementation CLDTileChoice {
    NSMutableArray<UIView *> *_tiles;
    NSInteger _chosen;
    CGSize _tile;
    CGSize _lastSize;
    BOOL _needsStyle;
}
- (instancetype)initWithImages:(NSArray<UIImage *> *)images labels:(NSArray<NSString *> *)labels chosen:(NSInteger)chosen tile:(CGSize)tile {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 300, tile.height)])) {
        _chosen = chosen;
        _tile = tile;
        _needsStyle = YES;
        self.showsHorizontalScrollIndicator = NO;
        self.alwaysBounceHorizontal = YES;
        // 2.1.45 (owner: «в превью акцентов, иконок и т. д., когда листаешь, они выходят за окно, где находятся»): the row
        // keeps its tiles inside itself while they scroll; 2 pt of room at its ends so a chosen tile's ring is whole
        self.clipsToBounds = YES;
        self.contentInset = UIEdgeInsetsMake(0, 2, 0, 2);
        _tiles = [NSMutableArray array];
        NSUInteger n = MAX(images.count, labels.count);
        for (NSUInteger i = 0; i < n; i++) {
            UIView *t = [UIView new];
            t.tag = (NSInteger)i;
            t.layer.name = @"cld.choiceTile";
            UIImageView *iv = [[UIImageView alloc] initWithImage:i < images.count ? images[i] : nil];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.tag = kTilePicTag;
            [t addSubview:iv];
            UILabel *l = [UILabel new];
            l.tag = kTileNameTag;
            l.text = i < labels.count ? labels[i] : nil;
            l.textAlignment = NSTextAlignmentCenter;
            // 2.1.31 (owner: «в выборе акцента / иконки названия баганно отображаются»): a name gets two lines, never
            // squeezed into one
            l.numberOfLines = 2;
            l.lineBreakMode = NSLineBreakByWordWrapping;
            l.adjustsFontSizeToFitWidth = YES;
            l.minimumScaleFactor = 0.85;
            [t addSubview:l];
            [t addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
            t.isAccessibilityElement = YES;
            t.accessibilityLabel = l.text.length ? l.text : [NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)];
            t.accessibilityTraits = UIAccessibilityTraitButton | ((NSInteger)i == chosen ? UIAccessibilityTraitSelected : 0);
            [self addSubview:t];
            [_tiles addObject:t];
        }
    }
    return self;
}
- (void)setDots:(BOOL)dots {
    _dots = dots;
    _needsStyle = YES;
    [self setNeedsLayout];
}
- (void)refreshTiles {
    CLDTheme *t = CLDTheme.shared;
    CGFloat x = 0, gap = 6, H = self.bounds.size.height;
    if (H < 2) return;
    UIColor *tileBg = _dots ? UIColor.clearColor : CLDMixColor(t.surface, t.textPrimary, 0.06);
    UIFont *fontOn = _dots ? nil : [t bodyFontOfSize:11 weight:UIFontWeightSemibold];
    UIFont *fontOff = _dots ? nil : [t bodyFontOfSize:11 weight:UIFontWeightRegular];
    UIColor *txtOn = t.textPrimary, *txtOff = t.textMuted;
    CGColorRef borderC = (_dots ? t.textPrimary : (t.design == CLDDesignNothing ? t.textPrimary : t.accentBright)).CGColor;
    for (UIView *tile in _tiles) {
        BOOL on = tile.tag == _chosen;
        tile.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
        tile.frame = CGRectMake(x, 0, _tile.width, H);
        UIImageView *iv = [tile viewWithTag:kTilePicTag];
        UILabel *l = [tile viewWithTag:kTileNameTag];
        if (_dots) {
            tile.backgroundColor = tileBg;
            iv.frame = CGRectInset(tile.bounds, on ? 5 : 2, on ? 5 : 2);
            iv.layer.cornerRadius = on ? 10 : iv.bounds.size.width / 2;
            iv.clipsToBounds = YES;
            tile.layer.cornerRadius = 14;
            tile.layer.borderWidth = on ? 2 : 0;
            tile.layer.borderColor = borderC;
            l.hidden = YES;
        } else {
            tile.backgroundColor = tileBg;
            tile.layer.cornerRadius = 20;
            tile.layer.cornerCurve = kCACornerCurveContinuous;
            tile.layer.borderWidth = on ? 2 : 0;
            tile.layer.borderColor = borderC;
            CGFloat ih = l.text.length ? H - 40 : H - 16;
            iv.frame = CGRectMake(8, 6, _tile.width - 16, ih);
            l.frame = CGRectMake(3, H - 33, _tile.width - 6, 30);
            l.font = on ? fontOn : fontOff;
            l.textColor = on ? txtOn : txtOff;
            l.hidden = !l.text.length;
        }
        x += _tile.width + gap;
    }
    self.contentSize = CGSizeMake(MAX(0, x - gap), H);
    _lastSize = self.bounds.size;
    _needsStyle = NO;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_needsStyle || !CGSizeEqualToSize(_lastSize, self.bounds.size)) {
        [self refreshTiles];
    }
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || _chosen < 0 || _chosen >= (NSInteger)_tiles.count) return;
    _needsStyle = YES;
    [self layoutIfNeeded];   // the chosen tile in sight
    CGRect f = _tiles[_chosen].frame;
    CGFloat maxX = MAX(0, self.contentSize.width - self.bounds.size.width);
    self.contentOffset = CGPointMake(MIN(maxX, MAX(0, CGRectGetMidX(f) - self.bounds.size.width / 2)), 0);
}
- (void)tapped:(UITapGestureRecognizer *)g {
    NSInteger i = g.view.tag;
    if (i == _chosen) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    _chosen = i;
    _needsStyle = YES;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [self refreshTiles];
    } else {
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.3
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ [self refreshTiles]; } completion:nil];
    }
    if (self.onPick) self.onPick(i);
}
@end
