// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.22 (owner: «переделай окошки при нажатии на бейдж на такие же, как в маргиТ»; «бейджи одного цвета, а при нажатии
// окошко другого цвета»): the reference's dialog, drawn here. A card in the middle of the screen (up to 320 pt, 86 % of
// the width), the page's own surface, corners of 28, 24 pt inside; the title large at the start, the words under it
// muted, the picture big (96 pt) in its own colours, and one full-width button in the accent at the bottom. The screen
// dims to 60 %; a tap outside closes it. The card is neutral: only the picture carries the badge's colour, so the two
// never disagree.
#import "CLDInfoCard.h"
#import "CLDTheme.h"
#import "CLDLoc.h"

@interface CLDInfoCardView : UIView
@end
@implementation CLDInfoCardView {
    UIView *_dim, *_card;
    UIScrollView *_scroll;
    UIImageView *_picture;
    UILabel *_title, *_body, *_details;
    UIButton *_ok;
    BOOL _closing;
}
- (instancetype)initWithFrame:(CGRect)f icon:(UIImage *)icon tint:(UIColor *)tint title:(NSString *)title body:(NSString *)body details:(NSArray<NSString *> *)details {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        BOOL lightCard = t.nothingLight;
        BOOL glassCard = (t.design == CLDDesignGlass);
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.accessibilityViewIsModal = YES;
        _dim = [[UIView alloc] initWithFrame:self.bounds];
        _dim.autoresizingMask = self.autoresizingMask;
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
        [self addSubview:_dim];
        _card = [UIView new];
        _card.layer.name = @"cld.infoCard";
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
        _scroll = [UIScrollView new];
        _scroll.alwaysBounceVertical = NO;
        [_card addSubview:_scroll];
        _title = [UILabel new];
        _title.text = title;
        _title.font = [t displayFontOfSize:24 weight:UIFontWeightRegular];
        _title.textColor = t.textPrimary;
        _title.numberOfLines = 2;
        _body = [UILabel new];
        _body.text = body;
        _body.font = [t bodyFontOfSize:14 weight:UIFontWeightRegular];
        _body.textColor = t.textMuted;
        _body.numberOfLines = 0;
        _details = [UILabel new];
        _details.text = [details componentsJoinedByString:@"\n"];
        _details.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
        _details.textColor = t.textMuted;
        _details.numberOfLines = 0;
        _picture = [[UIImageView alloc] initWithImage:icon];
        _picture.contentMode = UIViewContentModeScaleAspectFit;
        _picture.tintColor = tint ?: t.accentBright;
        _picture.hidden = icon == nil;
        UIColor *btnBg = t.controlOn;
        _ok = [UIButton buttonWithType:UIButtonTypeSystem];
        [_ok setTitle:CLDL(@"Понятно") forState:UIControlStateNormal];
        _ok.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
        [_ok setTitleColor:t.controlOnFg forState:UIControlStateNormal];
        _ok.backgroundColor = btnBg;
        _ok.layer.cornerCurve = kCACornerCurveContinuous;
        [_ok addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        for (UIView *v in @[_title, _body, _details, _picture]) [_scroll addSubview:v];
        [_card addSubview:_ok];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = MIN(320, self.bounds.size.width * 0.86), pad = 24, inner = W - pad * 2, y = pad;
    CGFloat th = ceil([_title sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
    _title.frame = CGRectMake(pad, y, inner, th);
    y += th + 8;
    if (_body.text.length) {
        CGFloat h = ceil([_body sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _body.frame = CGRectMake(pad, y, inner, h); y += h + 6;
    }
    if (_details.text.length) {
        CGFloat h = ceil([_details sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _details.frame = CGRectMake(pad, y, inner, h); y += h + 6;
    }
    if (!_picture.hidden) {
        y += 10;
        _picture.frame = CGRectMake((W - 96) / 2, y, 96, 96);
        y += 96;
    }
    CGFloat contentH = y + 8;
    CGFloat footerH = 12 + 44 + 20;
    // placed by bounds and centre (the card is scaled while it opens and closes)
    UIEdgeInsets sa = self.safeAreaInsets;
    CGFloat H = self.bounds.size.height - sa.top - sa.bottom;
    CGFloat cardH = MAX(140, MIN(contentH + footerH, H - 24));
    _card.bounds = CGRectMake(0, 0, W, cardH);
    _card.center = CGPointMake(self.bounds.size.width / 2, sa.top + H / 2);
    CGFloat scrollH = MAX(20, cardH - footerH);
    _scroll.frame = CGRectMake(0, 0, W, scrollH);
    _scroll.contentSize = CGSizeMake(W, contentH);
    _scroll.scrollEnabled = contentH > scrollH + 1;
    _ok.frame = CGRectMake(pad, cardH - 20 - 44, inner, 44);
    _ok.layer.cornerRadius = 22;
}
- (BOOL)accessibilityPerformEscape {
    [self dismiss];
    return YES;
}
- (void)present {
    [self layoutIfNeeded];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        _dim.alpha = 1; _card.alpha = 1; _card.transform = CGAffineTransformIdentity;
        return;
    }
    _dim.alpha = 0;
    _card.alpha = 0;
    _card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self->_dim.alpha = 1;
        self->_card.alpha = 1;
    } completion:nil];
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.3
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_card.transform = CGAffineTransformIdentity;
    } completion:nil];
}
- (void)dismiss {
    if (_closing) return;   // the dim and the button may both be tapped
    _closing = YES;
    self.userInteractionEnabled = NO;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [self removeFromSuperview];
        return;
    }
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_dim.alpha = 0;
        self->_card.alpha = 0;
        self->_card.transform = CGAffineTransformMakeScale(0.95, 0.95);
    } completion:^(__unused BOOL f) { [self removeFromSuperview]; }];
}
@end

@implementation CLDInfoCard
+ (void)showWithIcon:(UIImage *)icon tint:(UIColor *)tint title:(NSString *)title body:(NSString *)body details:(NSArray<NSString *> *)details {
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
    if (!win) return;
    for (UIView *sub in [win.subviews copy]) {
        if ([sub isKindOfClass:CLDInfoCardView.class]) [sub removeFromSuperview];
    }
    CLDInfoCardView *v = [[CLDInfoCardView alloc] initWithFrame:win.bounds icon:icon tint:tint title:title body:body details:details];
    [win addSubview:v];
    [v present];
}
@end
