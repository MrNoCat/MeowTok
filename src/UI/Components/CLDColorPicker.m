// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.26: the colour window. The card is the info card's (centre of the screen, corners of 28, 24 pt inside, the screen
// dimmed to 60 %); in it, as the reference draws its picker: the colour as a sample with its code, a square where
// saturation runs left → right (white → the pure hue) and brightness top → bottom (→ black), a rounded hue strip under
// it, and seven ready colours (round; the chosen one a rounded square with a ring). Colours are plain RGB maths — the
// UIColor factories go through the accent tint.
#import "CLDColorPicker.h"
#import "CLDTheme.h"
#import "CLDLoc.h"

static CGColorRef CLDRGB(CGFloat r, CGFloat g, CGFloat b) {
    static CGColorSpaceRef sp;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ sp = CGColorSpaceCreateDeviceRGB(); });
    CGFloat c[4] = { r, g, b, 1 };
    return (CGColorRef)CFAutorelease(CGColorCreate(sp, c));
}
static void CLDHSVtoRGB(CGFloat h, CGFloat s, CGFloat v, CGFloat *r, CGFloat *g, CGFloat *b) {
    h = fmod(fmod(h, 1) + 1, 1) * 6;
    CGFloat C = v * s, X = C * (1 - fabs(fmod(h, 2) - 1)), m = v - C, R = 0, G = 0, B = 0;
    switch ((int)floor(h)) {
        case 0: R = C; G = X; break;
        case 1: R = X; G = C; break;
        case 2: G = C; B = X; break;
        case 3: G = X; B = C; break;
        case 4: R = X; B = C; break;
        default: R = C; B = X; break;
    }
    *r = R + m; *g = G + m; *b = B + m;
}
static void CLDRGBtoHSV(CGFloat r, CGFloat g, CGFloat b, CGFloat *h, CGFloat *s, CGFloat *v) {
    CGFloat mx = MAX(r, MAX(g, b)), mn = MIN(r, MIN(g, b)), d = mx - mn;
    *v = mx; *s = mx > 0 ? d / mx : 0;
    if (d < 1e-6) { *h = 0; return; }
    CGFloat hh = mx == r ? fmod((g - b) / d, 6) : mx == g ? (b - r) / d + 2 : (r - g) / d + 4;
    if (hh < 0) hh += 6;
    *h = hh / 6;
}

@interface CLDColorPickerView : UIView
@property (nonatomic, copy) void (^onPick)(UIColor *);
@property (nonatomic, copy) void (^onCancel)(void);
- (instancetype)initWithFrame:(CGRect)f title:(NSString *)title initial:(UIColor *)initial;
- (void)present;
@end

@implementation CLDColorPickerView {
    UIView *_dim, *_card, *_sample, *_square, *_squareMark, *_hueTouch, *_hueStrip, *_hueMark;
    CAGradientLayer *_white, *_black, *_hue;
    UILabel *_title, *_hex;
    UIButton *_ok, *_cancel;
    NSMutableArray<UIView *> *_dots;
    CGFloat _h, _s, _v;
    BOOL _closing;
}
static const uint32_t kReady[7] = { 0xFFA726, 0x44D65B, 0xAA45EE, 0xF343C9, 0x405FE8, 0x35B8E5, 0xFA4654 };

- (instancetype)initWithFrame:(CGRect)f title:(NSString *)title initial:(UIColor *)initial {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        BOOL lightCard = t.nothingLight;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.accessibilityViewIsModal = YES;
        CGFloat r = 1, g = 0, b = 0, a = 1;
        if (initial) {
            CGFloat w = 0;
            if (![initial getRed:&r green:&g blue:&b alpha:&a]) {
                if ([initial getWhite:&w alpha:&a]) { r = g = b = w; }
            }
        }
        CLDRGBtoHSV(MIN(MAX(r, 0), 1), MIN(MAX(g, 0), 1), MIN(MAX(b, 0), 1), &_h, &_s, &_v);
        (void)a;
        _dim = [[UIView alloc] initWithFrame:self.bounds];
        _dim.autoresizingMask = self.autoresizingMask;
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cancel)]];
        [self addSubview:_dim];
        _card = [UIView new];
        _card.layer.name = @"cld.cpCard";
        BOOL glassCard = (t.design == CLDDesignGlass);
        _card.backgroundColor = glassCard ? [[UIColor alloc] initWithWhite:0.08 alpha:0.78]
            : (t.surface ?: (lightCard ? [[UIColor alloc] initWithRed:0.97 green:0.96 blue:0.98 alpha:1] : [[UIColor alloc] initWithRed:0.17 green:0.16 blue:0.19 alpha:1]));
        _card.layer.cornerRadius = 28;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        _card.layer.borderWidth = 1.0;
        _card.layer.borderColor = (t.design == CLDDesignNothing ? t.hairline : (glassCard ? [[UIColor alloc] initWithWhite:1 alpha:0.22] : [t.accentBright colorWithAlphaComponent:0.24])).CGColor;
        _card.clipsToBounds = YES;
        if (glassCard) {
            UIVisualEffectView *ev = [[UIVisualEffectView alloc] initWithEffect:[CLDTheme glassEffectTint:nil clear:NO interactive:NO]];
            ev.frame = _card.bounds;
            ev.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            ev.userInteractionEnabled = NO;
            [_card insertSubview:ev atIndex:0];
        }
        [self addSubview:_card];
        _title = [UILabel new];
        _title.text = title.length ? title : CLDL(@"Цвет");
        _title.font = [t displayFontOfSize:22 weight:UIFontWeightRegular];
        _title.textColor = t.textPrimary;
        _title.numberOfLines = 2;
        [_card addSubview:_title];
        _sample = [UIView new];
        _sample.layer.name = @"cld.swatch";
        _sample.layer.cornerRadius = 14;
        _sample.layer.borderWidth = 1;
        _sample.layer.borderColor = [t.textMuted colorWithAlphaComponent:0.35].CGColor;
        [_card addSubview:_sample];
        _hex = [UILabel new];
        _hex.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightMedium];
        _hex.textColor = t.textMuted;
        [_card addSubview:_hex];
        _square = [UIView new];
        _square.layer.cornerRadius = 12;
        _square.clipsToBounds = YES;
        _white = [CAGradientLayer layer];
        _white.name = @"cld.cpWhite";
        _white.startPoint = CGPointMake(0, 0.5); _white.endPoint = CGPointMake(1, 0.5);
        _black = [CAGradientLayer layer];
        _black.name = @"cld.cpBlack";
        _black.colors = @[ (id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)[UIColor colorWithWhite:0 alpha:1].CGColor ];
        [_square.layer addSublayer:_white];
        [_square.layer addSublayer:_black];
        [_card addSubview:_square];
        _squareMark = [self ring:16 inner:YES];
        _squareMark.layer.name = @"cld.swatch";
        [_card addSubview:_squareMark];
        _hueTouch = [UIView new];
        _hueTouch.backgroundColor = UIColor.clearColor;
        [_card addSubview:_hueTouch];
        _hueStrip = [UIView new];
        _hueStrip.userInteractionEnabled = NO;
        _hueStrip.layer.cornerRadius = 11;
        _hueStrip.clipsToBounds = YES;
        _hue = [CAGradientLayer layer];
        _hue.name = @"cld.cpHue";
        _hue.startPoint = CGPointMake(0, 0.5); _hue.endPoint = CGPointMake(1, 0.5);
        NSMutableArray *rainbow = [NSMutableArray array];
        for (int i = 0; i <= 6; i++) { CGFloat rr, gg, bb; CLDHSVtoRGB(i / 6.0, 1, 1, &rr, &gg, &bb); [rainbow addObject:(__bridge id)CLDRGB(rr, gg, bb)]; }
        _hue.colors = rainbow;
        [_hueStrip.layer addSublayer:_hue];
        [_hueTouch addSubview:_hueStrip];
        _hueMark = [self ring:18 inner:NO];
        [_card addSubview:_hueMark];
        for (UIView *v in @[_square, _hueTouch]) {
            [v addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
            [v addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
        }
        _dots = [NSMutableArray array];
        for (int i = 0; i < 7; i++) {
            UIView *d = [UIView new];
            d.tag = i;
            d.layer.name = @"cld.swatch";
            uint32_t c = kReady[i];
            d.backgroundColor = [CLDTheme colorFromHex:c];
            d.layer.cornerCurve = kCACornerCurveContinuous;
            [d addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(ready:)]];
            [_card addSubview:d];
            [_dots addObject:d];
        }
        UIColor *btnBg = t.controlOn;
        _ok = [UIButton buttonWithType:UIButtonTypeSystem];
        [_ok setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
        _ok.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
        _ok.backgroundColor = btnBg;
        [_ok setTitleColor:t.controlOnFg forState:UIControlStateNormal];
        _ok.layer.cornerRadius = 20;
        [_ok addTarget:self action:@selector(done) forControlEvents:UIControlEventTouchUpInside];
        [_card addSubview:_ok];
        _cancel = [UIButton buttonWithType:UIButtonTypeSystem];
        [_cancel setTitle:CLDL(@"Отмена") forState:UIControlStateNormal];
        _cancel.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
        [_cancel setTitleColor:btnBg forState:UIControlStateNormal];
        [_cancel addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
        [_card addSubview:_cancel];
        [self paint];
    }
    return self;
}
- (UIView *)ring:(CGFloat)size inner:(BOOL)inner {
    UIView *m = [[UIView alloc] initWithFrame:CGRectMake(0, 0, size, size)];
    m.userInteractionEnabled = NO;
    m.layer.cornerRadius = size / 2;
    m.layer.borderWidth = inner ? 2 : 3;
    m.layer.borderColor = UIColor.whiteColor.CGColor;
    m.layer.shadowColor = UIColor.blackColor.CGColor;
    m.layer.shadowOpacity = 0.45;
    m.layer.shadowRadius = 2;
    m.layer.shadowOffset = CGSizeZero;
    m.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, size, size)].CGPath;
    return m;
}
- (UIColor *)color {
    CGFloat r, g, b;
    CLDHSVtoRGB(_h, _s, _v, &r, &g, &b);
    return [UIColor colorWithCGColor:CLDRGB(r, g, b)];
}
- (void)paint {
    CGFloat r, g, b, pr, pg, pb;
    CLDHSVtoRGB(_h, _s, _v, &r, &g, &b);
    CLDHSVtoRGB(_h, 1, 1, &pr, &pg, &pb);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _white.colors = @[ (__bridge id)CLDRGB(1, 1, 1), (__bridge id)CLDRGB(pr, pg, pb) ];
    _sample.backgroundColor = [UIColor colorWithCGColor:CLDRGB(r, g, b)];
    _squareMark.backgroundColor = [UIColor colorWithCGColor:CLDRGB(r, g, b)];
    [CATransaction commit];
    _hex.text = [NSString stringWithFormat:@"#%02lX%02lX%02lX", lround(r * 255), lround(g * 255), lround(b * 255)];
    uint32_t now = (uint32_t)((lround(r * 255) << 16) | (lround(g * 255) << 8) | lround(b * 255));
    for (UIView *d in _dots) {
        BOOL on = kReady[d.tag] == now;
        d.layer.cornerRadius = on ? 10 : d.bounds.size.width / 2;
        d.layer.borderWidth = on ? 2 : 0;
        d.layer.borderColor = CLDTheme.shared.textPrimary.CGColor;
    }
    [self placeMarks];
}
- (void)placeMarks {
    CGRect sq = _square.frame, hb = _hueTouch.frame;
    _squareMark.center = CGPointMake(CGRectGetMinX(sq) + _s * sq.size.width, CGRectGetMinY(sq) + (1 - _v) * sq.size.height);
    _hueMark.center = CGPointMake(CGRectGetMinX(hb) + _h * hb.size.width, CGRectGetMidY(hb));
}
- (void)layoutSubviews {
    [super layoutSubviews];
    UIEdgeInsets sa = self.safeAreaInsets;
    CGFloat H = self.bounds.size.height - sa.top - sa.bottom;
    CGFloat maxCardH = MAX(220, H - 16);
    CGFloat W = MIN(340, self.bounds.size.width * 0.9), pad = (maxCardH < 360 ? 16 : 24), inner = MAX(180, W - pad * 2);
    CGFloat th = ceil([_title sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
    CGFloat dsz = MIN(34, floor((inner - 24) / 7.0));
    CGFloat g1 = maxCardH < 360 ? 10 : 16;
    CGFloat g2 = maxCardH < 360 ? 10 : 14;
    CGFloat g3 = maxCardH < 360 ? 12 : 20;
    CGFloat fixedH = pad + th + g1 + 28 + g2 + g2 + 22 + g1 + dsz + g3 + 40 + pad;
    CGFloat sqH = MAX(44, MIN(180, maxCardH - fixedH));
    CGFloat y = pad;
    _title.frame = CGRectMake(pad, y, inner, th); y += th + g1;
    _sample.frame = CGRectMake(pad, y, 56, 28);
    _hex.frame = CGRectMake(pad + 56 + 12, y, inner - 68, 28); y += 28 + g2;
    _square.frame = CGRectMake(pad, y, inner, sqH); y += sqH + g2;
    _white.frame = _square.bounds; _black.frame = _square.bounds;
    _hueTouch.frame = CGRectMake(pad, y - 8, inner, 38);
    _hueStrip.frame = CGRectMake(0, 8, inner, 22);
    _hue.frame = _hueStrip.bounds;
    y += 22 + g1;
    CGFloat gap = (inner - dsz * 7) / 6;
    for (UIView *d in _dots) d.frame = CGRectMake(pad + d.tag * (dsz + gap), y, dsz, dsz);
    y += dsz + g3;
    CGFloat okW = MAX(96, ceil([_ok sizeThatFits:CGSizeMake(200, 40)].width) + 32);
    _ok.frame = CGRectMake(W - pad - okW, y, okW, 40);
    CGFloat cw = ceil([_cancel sizeThatFits:CGSizeMake(200, 40)].width) + 24;
    _cancel.frame = CGRectMake(CGRectGetMinX(_ok.frame) - 8 - cw, y, cw, 40);
    y += 40 + pad;
    _card.bounds = CGRectMake(0, 0, W, MIN(y, maxCardH));
    _card.center = CGPointMake(self.bounds.size.width / 2, sa.top + H / 2);
    [self paint];
}
- (void)drag:(UIGestureRecognizer *)g {
    UIView *v = g.view;
    CGPoint p = [g locationInView:v];
    CGFloat w = MAX(1, v.bounds.size.width), h = MAX(1, v.bounds.size.height);
    if (v == _square) { _s = MIN(MAX(p.x / w, 0), 1); _v = 1 - MIN(MAX(p.y / h, 0), 1); }
    else _h = MIN(MAX(p.x / w, 0), 0.9999);
    if (g.state == UIGestureRecognizerStateBegan || [g isKindOfClass:UITapGestureRecognizer.class]) [[UISelectionFeedbackGenerator new] selectionChanged];
    [self paint];
}
- (void)ready:(UITapGestureRecognizer *)g {
    uint32_t c = kReady[g.view.tag];
    CLDRGBtoHSV(((c >> 16) & 0xFF) / 255.0, ((c >> 8) & 0xFF) / 255.0, (c & 0xFF) / 255.0, &_h, &_s, &_v);
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [UIView animateWithDuration:0.25 animations:^{ [self paint]; }];
}
- (BOOL)accessibilityPerformEscape {
    [self cancel];
    return YES;
}
- (void)present {
    [self layoutIfNeeded];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        _dim.alpha = 1; _card.alpha = 1; _card.transform = CGAffineTransformIdentity;
        return;
    }
    _dim.alpha = 0; _card.alpha = 0;
    _card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.18 animations:^{ self->_dim.alpha = 1; self->_card.alpha = 1; }];
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.3 options:0
                     animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
}
- (void)closeThen:(void (^)(void))after {
    if (_closing) return;
    _closing = YES;
    self.userInteractionEnabled = NO;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [self removeFromSuperview];
        if (after) after();
        return;
    }
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self->_dim.alpha = 0; self->_card.alpha = 0;
        self->_card.transform = CGAffineTransformMakeScale(0.95, 0.95);
    } completion:^(__unused BOOL f) { [self removeFromSuperview]; if (after) after(); }];
}
- (void)done {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    UIColor *c = [self color];
    void (^pick)(UIColor *) = self.onPick;
    [self closeThen:^{ if (pick) pick(c); }];
}
- (void)cancel {
    void (^back)(void) = self.onCancel;
    [self closeThen:^{ if (back) back(); }];
}
@end

@implementation CLDColorPicker
+ (void)showWithTitle:(NSString *)title initial:(UIColor *)initial onPick:(void (^)(UIColor *))onPick onCancel:(void (^)(void))onCancel {
    UIWindow *win = nil, *fallback = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        BOOL fg = (s.activationState == UISceneActivationStateForegroundActive || s.activationState == UISceneActivationStateForegroundInactive);
        if (!fg) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) {
            if (w.hidden || !w.userInteractionEnabled || w.windowLevel != UIWindowLevelNormal) continue;
            if (w.isKeyWindow) { win = w; break; }
            if (!fallback) fallback = w;
        }
        if (win) break;
    }
    if (!win) win = fallback;
    if (!win) { if (onCancel) onCancel(); return; }
    for (UIView *sub in [win.subviews copy]) {
        if ([sub isKindOfClass:CLDColorPickerView.class]) [sub removeFromSuperview];
    }
    CLDColorPickerView *v = [[CLDColorPickerView alloc] initWithFrame:win.bounds title:title initial:initial];
    v.onPick = onPick;
    v.onCancel = onCancel;
    [win addSubview:v];
    [v present];
}
@end
