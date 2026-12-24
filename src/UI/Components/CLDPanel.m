// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.27: the reference's Panel, drawn for iOS (see CLDPanel.h). Its measures: the card 8 pt in from the screen's sides
// and bottom, corners of 28, at most 78 % of the screen tall, 16 pt inside; the grip 32 × 4 in a strip of 28; the title in
// 24 pt; words in 14 pt muted; rows 56 pt and up, tiles of one list 2 pt apart (16 at the list's ends, 4 inside); the
// choice ring 24 pt with a 2 pt edge; the field outlined, 56 tall, corners of 4; buttons 48 tall, corners of 20.
#import "CLDPanel.h"
#import <objc/runtime.h>
#import "CLDTheme.h"
#import "CLDLoc.h"

static UIColor *CLDPMix(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1]; [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [[UIColor alloc] initWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:1];
}
static UIColor *CLDPOnAccent(UIColor *a) {
    CGFloat r = 0, g = 0, b = 0, al = 1;
    [a getRed:&r green:&g blue:&b alpha:&al];
    return (r * 299 + g * 587 + b * 114) / 1000 > 0.59 ? [[UIColor alloc] initWithRed:0.11 green:0.17 blue:0.14 alpha:1] : UIColor.whiteColor;
}
static UIBezierPath *CLDPTile(CGRect r, CGFloat top, CGFloat bottom) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat x0 = CGRectGetMinX(r), x1 = CGRectGetMaxX(r), y0 = CGRectGetMinY(r), y1 = CGRectGetMaxY(r);
    [p moveToPoint:CGPointMake(x0 + top, y0)];
    [p addArcWithCenter:CGPointMake(x1 - top, y0 + top) radius:top startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addArcWithCenter:CGPointMake(x1 - bottom, y1 - bottom) radius:bottom startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addArcWithCenter:CGPointMake(x0 + bottom, y1 - bottom) radius:bottom startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addArcWithCenter:CGPointMake(x0 + top, y0 + top) radius:top startAngle:M_PI endAngle:M_PI * 1.5 clockwise:YES];
    [p closePath];
    return p;
}

// One row of a list: a tile whose corners depend on where it stands in the list.
@interface CLDPanelRow : UIControl
@property (nonatomic) CGFloat top, bottom;
@property (nonatomic, strong) UIColor *fill;
@property (nonatomic, copy) void (^tap)(void);
@property (nonatomic) BOOL stay;
@end
@implementation CLDPanelRow {
    CAShapeLayer *_tile;
}
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        _tile = [CAShapeLayer layer];
        _tile.name = @"cld.panelTile";
        [self.layer insertSublayer:_tile atIndex:0];
        [self addTarget:self action:@selector(down) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(up) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _tile.frame = self.bounds;
    _tile.path = CLDPTile(self.bounds, MIN(_top, self.bounds.size.height / 2), MIN(_bottom, self.bounds.size.height / 2)).CGPath;
    _tile.fillColor = _fill.CGColor;
}
- (void)down { _tile.fillColor = CLDPMix(_fill, CLDTheme.shared.textPrimary, 0.08).CGColor; }
- (void)up { _tile.fillColor = _fill.CGColor; }
@end

@interface CLDPanelScroll : UIScrollView
@end
@implementation CLDPanelScroll
- (BOOL)touchesShouldCancelInContentView:(UIView *)view { return YES; }
@end

@interface CLDPanel () <UIGestureRecognizerDelegate, UITextFieldDelegate>
- (void)layout;
@end

@interface CLDPanelView : UIView
@property (nonatomic, weak) CLDPanel *owner;
@end
@implementation CLDPanelView {
    CGSize _lastSize;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGSizeEqualToSize(_lastSize, self.bounds.size)) {
        _lastSize = self.bounds.size;
        [self.owner layout];
    }
}
- (void)willMoveToWindow:(UIWindow *)newWindow {
    [super willMoveToWindow:newWindow];
    if (!newWindow && self.window) {
        [self.owner close];
    }
}
@end

@implementation CLDPanel {
    NSString *_title;
    CLDPanelView *_root;
    UIView *_dim, *_card, *_grip;
    CLDPanelScroll *_scroll;
    UIStackView *_stack, *_group, *_buttons;
    UILabel *_error;
    UITextField *_field;
    UIColor *_cardColor, *_tileColor;
    BOOL _closing;
    CGFloat _keyboard;
    CLDPanel *_keep;   // the panel stays alive while it is on screen
}
+ (instancetype)withTitle:(NSString *)title {
    CLDPanel *p = [CLDPanel new];
    [p build:title];
    return p;
}
- (void)build:(NSString *)title {
    CLDTheme *t = CLDTheme.shared;
    BOOL lightCard = t.nothingLight;
    _cardColor = t.surface ?: (lightCard ? [[UIColor alloc] initWithRed:0.97 green:0.96 blue:0.98 alpha:1] : [[UIColor alloc] initWithRed:0.17 green:0.16 blue:0.19 alpha:1]);
    _tileColor = t.surface2 ?: CLDPMix(_cardColor, t.textPrimary, 0.06);
    _root = [CLDPanelView new];
    _root.owner = self;
    _root.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dim = [UIView new];
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)]];
    [_root addSubview:_dim];
    _card = [UIView new];
    _card.layer.name = @"cld.panelCard";
    _card.backgroundColor = _cardColor;
    _card.layer.cornerRadius = 28;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.layer.borderWidth = 1.0;
    _card.layer.borderColor = (t.design == CLDDesignNothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.22]).CGColor;
    _card.clipsToBounds = YES;
    [_root addSubview:_card];
    _grip = [UIView new];
    _grip.layer.name = @"cld.panelGrip";
    _grip.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.4];
    _grip.layer.cornerRadius = 2;
    [_card addSubview:_grip];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
    pan.delegate = self;
    [_card addGestureRecognizer:pan];
    _scroll = [CLDPanelScroll new];
    _scroll.alwaysBounceVertical = NO;
    _scroll.delaysContentTouches = NO;
    _scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    [_card addSubview:_scroll];
    _stack = [UIStackView new];
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = 0;
    [_scroll addSubview:_stack];
    _buttons = [UIStackView new];
    _buttons.axis = UILayoutConstraintAxisVertical;
    _buttons.spacing = 8;
    [_card addSubview:_buttons];
    if (title.length) {
        UILabel *h = [self label:title size:24 color:t.textPrimary];
        h.font = [t displayFontOfSize:24 weight:UIFontWeightRegular];
        [_stack addArrangedSubview:[self padded:h top:4 bottom:12]];
    }
}
- (UILabel *)label:(NSString *)text size:(CGFloat)size color:(UIColor *)c {
    UILabel *l = [UILabel new];
    l.text = text;
    l.numberOfLines = 0;
    l.font = [CLDTheme.shared bodyFontOfSize:size weight:UIFontWeightRegular];
    l.textColor = c;
    return l;
}
- (UIView *)padded:(UIView *)v top:(CGFloat)top bottom:(CGFloat)bottom {
    UIView *box = [UIView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:8],
        [v.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-8],
        [v.topAnchor constraintEqualToAnchor:box.topAnchor constant:top],
        [v.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-bottom],
    ]];
    return box;
}
- (void)endGroup { _group = nil; }
- (instancetype)subtitle:(NSString *)text { [self endGroup]; [_stack addArrangedSubview:[self padded:[self label:text size:14 color:CLDTheme.shared.textMuted] top:0 bottom:12]]; return self; }
- (instancetype)text:(NSString *)text { return [self subtitle:text]; }

- (CLDPanelRow *)rowIn {
    if (!_group) {
        _group = [UIStackView new];
        _group.axis = UILayoutConstraintAxisVertical;
        _group.spacing = 2;
        UIView *box = [UIView new];
        _group.translatesAutoresizingMaskIntoConstraints = NO;
        [box addSubview:_group];
        [NSLayoutConstraint activateConstraints:@[
            [_group.leadingAnchor constraintEqualToAnchor:box.leadingAnchor],
            [_group.trailingAnchor constraintEqualToAnchor:box.trailingAnchor],
            [_group.topAnchor constraintEqualToAnchor:box.topAnchor constant:4],
            [_group.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-8],
        ]];
        [_stack addArrangedSubview:box];
    }
    CLDPanelRow *r = [CLDPanelRow new];
    r.fill = _tileColor;
    [_group addArrangedSubview:r];
    NSArray *rows = _group.arrangedSubviews;
    for (NSUInteger i = 0; i < rows.count; i++) {
        CLDPanelRow *x = rows[i];
        x.top = i == 0 ? 16 : 4;
        x.bottom = i + 1 == rows.count ? 16 : 4;
        [x setNeedsLayout];
    }
    [r addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
    return r;
}
- (void)rowTapped:(CLDPanelRow *)r {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    void (^tap)(void) = r.tap;
    if (r.stay) { if (tap) tap(); return; }
    [self closeThen:tap];
}
- (void)fillRow:(CLDPanelRow *)r lead:(UIView *)lead title:(NSString *)title detail:(NSString *)detail color:(UIColor *)color {
    CLDTheme *t = CLDTheme.shared;
    UILabel *name = [self label:title size:16 color:color];
    UILabel *small = detail.length ? [self label:detail size:14 color:t.textMuted] : nil;
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:small ? @[name, small] : @[name]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 2;
    words.userInteractionEnabled = NO;
    lead.userInteractionEnabled = NO;
    lead.translatesAutoresizingMaskIntoConstraints = NO;
    words.translatesAutoresizingMaskIntoConstraints = NO;
    [r addSubview:lead];
    [r addSubview:words];
    [NSLayoutConstraint activateConstraints:@[
        [r.heightAnchor constraintGreaterThanOrEqualToConstant:small ? 72 : 56],
        [lead.leadingAnchor constraintEqualToAnchor:r.leadingAnchor constant:16],
        [lead.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [lead.widthAnchor constraintEqualToConstant:24],
        [lead.heightAnchor constraintEqualToConstant:24],
        [words.leadingAnchor constraintEqualToAnchor:lead.trailingAnchor constant:12],
        [words.trailingAnchor constraintEqualToAnchor:r.trailingAnchor constant:-16],
        [words.topAnchor constraintGreaterThanOrEqualToAnchor:r.topAnchor constant:10],
        [words.bottomAnchor constraintLessThanOrEqualToAnchor:r.bottomAnchor constant:-10],
        [words.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
    ]];
}
- (instancetype)option:(NSString *)title chosen:(BOOL)chosen stay:(BOOL)stay tap:(void (^)(void))tap {
    CLDTheme *t = CLDTheme.shared;
    CLDPanelRow *r = [self rowIn];
    r.tap = tap; r.stay = stay;
    UILabel *mark = [UILabel new];
    mark.textAlignment = NSTextAlignmentCenter;
    mark.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    mark.layer.cornerRadius = 12;
    mark.layer.masksToBounds = YES;
    if (chosen) { mark.backgroundColor = t.accentBright; mark.text = @"✓"; mark.textColor = CLDPOnAccent(t.accentBright); }
    else { mark.layer.borderWidth = 2; mark.layer.borderColor = t.textMuted.CGColor; }
    [self fillRow:r lead:mark title:title detail:nil color:chosen ? t.accentBright : t.textPrimary];
    return self;
}
- (UIImageView *)glyph:(NSString *)symbol color:(UIColor *)c {
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol ?: @"circle" withConfiguration:
                       [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightRegular]]];
    iv.contentMode = UIViewContentModeCenter;
    iv.tintColor = c;
    return iv;
}
- (instancetype)item:(NSString *)symbol title:(NSString *)title detail:(NSString *)detail tap:(void (^)(void))tap {
    CLDTheme *t = CLDTheme.shared;
    CLDPanelRow *r = [self rowIn];
    r.tap = tap;
    [self fillRow:r lead:[self glyph:symbol color:CLDPMix(_tileColor, t.textPrimary, 0.78)] title:title detail:detail color:t.textPrimary];
    return self;
}
- (instancetype)danger:(NSString *)symbol title:(NSString *)title detail:(NSString *)detail tap:(void (^)(void))tap {
    UIColor *red = [CLDTheme colorFromHex:0xE5484D];
    CLDPanelRow *r = [self rowIn];
    r.layer.name = @"cld.panelDanger";
    r.tap = tap;
    [self fillRow:r lead:[self glyph:symbol color:red] title:title detail:detail color:red];
    return self;
}
- (UITextField *)field:(NSString *)placeholder text:(NSString *)text {
    [self endGroup];
    CLDTheme *t = CLDTheme.shared;
    UITextField *f = [UITextField new];
    f.placeholder = placeholder;
    f.text = text;
    f.font = [t bodyFontOfSize:16 weight:UIFontWeightRegular];
    f.textColor = t.textPrimary;
    f.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder ?: @"" attributes:@{NSForegroundColorAttributeName: t.textMuted}];
    f.layer.cornerRadius = 4;
    f.layer.borderWidth = 1;
    f.layer.borderColor = t.textMuted.CGColor;
    f.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 16, 10)];
    f.leftViewMode = UITextFieldViewModeAlways;
    f.clearButtonMode = UITextFieldViewModeWhileEditing;
    f.returnKeyType = UIReturnKeyDone;
    f.delegate = self;
    [f.heightAnchor constraintEqualToConstant:56].active = YES;
    UIView *box = [UIView new];
    f.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:f];
    _error = [self label:nil size:12 color:[CLDTheme colorFromHex:0xE5484D]];
    _error.layer.name = @"cld.panelError";
    _error.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:_error];
    [NSLayoutConstraint activateConstraints:@[
        [f.leadingAnchor constraintEqualToAnchor:box.leadingAnchor],
        [f.trailingAnchor constraintEqualToAnchor:box.trailingAnchor],
        [f.topAnchor constraintEqualToAnchor:box.topAnchor constant:4],
        [_error.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:16],
        [_error.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-16],
        [_error.topAnchor constraintEqualToAnchor:f.bottomAnchor constant:4],
        [_error.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-8],
    ]];
    [_stack addArrangedSubview:box];
    _field = f;
    return f;
}
- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}
- (void)setError:(NSString *)error {
    _error.text = error;
    _field.layer.borderColor = error.length ? _error.textColor.CGColor : CLDTheme.shared.textMuted.CGColor;
    _field.layer.borderWidth = error.length ? 2 : 1;
    if (error.length) [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    [self layout];
}
- (UIButton *)button:(NSString *)title filled:(BOOL)filled {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightMedium];
    b.backgroundColor = filled ? t.accentBright : [t.textPrimary colorWithAlphaComponent:0.08];
    [b setTitleColor:filled ? CLDPOnAccent(t.accentBright) : t.textPrimary forState:UIControlStateNormal];
    b.layer.cornerRadius = 20;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintEqualToConstant:48].active = YES;
    [_buttons addArrangedSubview:b];
    return b;
}
static const void *kTapKey = &kTapKey, *kKeepKey = &kKeepKey;
- (instancetype)primary:(NSString *)title keepOpen:(BOOL)keep tap:(void (^)(void))tap {
    UIButton *b = [self button:title filled:YES];
    objc_setAssociatedObject(b, kTapKey, tap, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(b, kKeepKey, @(keep), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [b addTarget:self action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (instancetype)quiet:(NSString *)title tap:(void (^)(void))tap {
    UIButton *b = [self button:title filled:NO];
    objc_setAssociatedObject(b, kTapKey, tap, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [b addTarget:self action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)buttonTapped:(UIButton *)b {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    void (^tap)(void) = objc_getAssociatedObject(b, kTapKey);
    if ([objc_getAssociatedObject(b, kKeepKey) boolValue]) { if (tap) tap(); return; }
    [self closeThen:tap];
}

- (void)layout {
    UIView *win = _root.superview;
    if (!win) return;
    CGRect B = win.bounds;
    UIEdgeInsets sa = win.safeAreaInsets;
    _root.frame = B;
    _dim.frame = B;
    CGFloat W = MAX(200, B.size.width - 16), inner = W - 32;
    CGSize fit = [_stack systemLayoutSizeFittingSize:CGSizeMake(inner, UILayoutFittingCompressedSize.height)
                       withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat btnH = 0;
    BOOL hasBtns = _buttons.arrangedSubviews.count > 0;
    if (hasBtns) {
        btnH = [_buttons systemLayoutSizeFittingSize:CGSizeMake(inner, UILayoutFittingCompressedSize.height)
                       withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;
    }
    CGFloat footerH = hasBtns ? (btnH + 22) : 14;
    CGFloat bottomGap = MAX(sa.bottom, 8) + 8 + _keyboard;
    CGFloat avail = B.size.height - bottomGap - sa.top - 8;
    CGFloat maxH = MAX(140, MIN(B.size.height * 0.78, avail));
    CGFloat H = MIN(maxH, 28 + fit.height + footerH);
    CGFloat scrollH = MAX(20, H - 28 - footerH);
    _card.bounds = CGRectMake(0, 0, W, H);
    _card.center = CGPointMake(B.size.width / 2, B.size.height - bottomGap - H / 2);
    _grip.frame = CGRectMake((W - 32) / 2, 12, 32, 4);
    _scroll.frame = CGRectMake(16, 28, inner, scrollH);
    _stack.frame = CGRectMake(0, 0, inner, fit.height);
    _scroll.contentSize = CGSizeMake(inner, fit.height);
    _scroll.scrollEnabled = fit.height > scrollH + 1;
    _buttons.hidden = !hasBtns;
    if (hasBtns) _buttons.frame = CGRectMake(16, H - 14 - btnH, inner, btnH);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    for (UIView *v = touch.view; v && v != _card; v = v.superview) {
        if ([v isKindOfClass:UITextField.class]) return NO;
        if (v == _scroll && _scroll.scrollEnabled && _scroll.contentOffset.y > 2) return NO;
    }
    return YES;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:_root];
    return v.y > 0 && fabs(v.y) > fabs(v.x);
}
- (void)show {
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
    _keep = self;
    [win addSubview:_root];
    [self layout];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    _dim.alpha = 0;
    CGFloat drop = win.bounds.size.height - CGRectGetMinY(_card.frame);
    _card.transform = CGAffineTransformMakeTranslation(0, drop);
    [UIView animateWithDuration:0.28 animations:^{ self->_dim.alpha = 1; }];
    __weak typeof(self) ws = self;
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.2 options:0
                     animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:^(__unused BOOL f) {
        CLDPanel *s = ws;
        if (s && !s->_closing && s->_field && s->_field.window) [s->_field becomeFirstResponder];
    }];
}
- (void)keyboard:(NSNotification *)n {
    CGRect end = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    UIView *win = _root.superview;
    if (!win) return;
    CGRect k = [win convertRect:end fromView:nil];
    CGFloat over = MAX(0, CGRectGetMaxY(win.bounds) - CGRectGetMinY(k));
    _keyboard = over > 0 ? MAX(0, over - MAX(win.safeAreaInsets.bottom, 8)) : 0;
    [UIView animateWithDuration:[n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue] ?: 0.25 animations:^{ [self layout]; }];
}
- (void)drag:(UIPanGestureRecognizer *)g {
    CGFloat dy = MAX(0, [g translationInView:_root].y);
    if (g.state == UIGestureRecognizerStateChanged) _card.transform = CGAffineTransformMakeTranslation(0, dy);
    else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        if (dy > 90 || [g velocityInView:_root].y > 900) [self close];
        else [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0
                              animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
    }
}
static void CLDClearPanelBlocks(UIView *v) {
    if ([v isKindOfClass:CLDPanelRow.class]) ((CLDPanelRow *)v).tap = nil;
    if ([v isKindOfClass:UIButton.class]) {
        objc_setAssociatedObject(v, kTapKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        objc_setAssociatedObject(v, kKeepKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *sub in v.subviews) CLDClearPanelBlocks(sub);
}
- (void)close { [self closeThen:nil]; }
- (void)closeThen:(void (^)(void))after {
    if (_closing) return;
    _closing = YES;
    [_root endEditing:YES];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    CGFloat drop = _root.bounds.size.height - (_card.center.y - _card.bounds.size.height / 2);
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self->_dim.alpha = 0;
        self->_card.transform = CGAffineTransformMakeTranslation(0, drop);
    } completion:^(__unused BOOL f) {
        CLDClearPanelBlocks(self->_root);
        [self->_root removeFromSuperview];
        self->_root = nil; self->_buttons = nil; self->_stack = nil; self->_group = nil;
        if (after) after();
        self->_keep = nil;
    }];
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}
@end
