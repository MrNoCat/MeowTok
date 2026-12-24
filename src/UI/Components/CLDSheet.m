// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDSheet — see header. Floating card that springs up from the bottom,
// rows fade in staggered, drag down / tap outside to close.
#import <objc/runtime.h>
#import "CLDLoc.h"
#import "CLDSheet.h"
#import "CLDTheme.h"
#import "CLDSurfaceView.h"
#import "CLDRowView.h"

// ---- block target/action (controls keep their blocks alive) ----

@interface CLDBlockTarget : NSObject
@property (nonatomic, copy) void (^block)(id sender);
@end
@implementation CLDBlockTarget
- (void)fire:(id)sender { if (self.block) self.block(sender); }
@end

static char kCLDTargetsKey;

// Blocks must use `sender`, never capture the control itself (retain cycle).
static void CLDOn(UIControl *c, UIControlEvents ev, void (^block)(id sender)) {
    CLDBlockTarget *t = [CLDBlockTarget new];
    t.block = block;
    NSMutableArray *keep = objc_getAssociatedObject(c, &kCLDTargetsKey);
    if (!keep) {
        keep = [NSMutableArray array];
        objc_setAssociatedObject(c, &kCLDTargetsKey, keep, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [keep addObject:t];
    [c addTarget:t action:@selector(fire:) forControlEvents:ev];
}

static BOOL CLDSheetIsLight(void) {
    CLDTheme *t = CLDTheme.shared;
    CGFloat w = 1;
    [t.textPrimary getWhite:&w alpha:NULL];
    return t.nothingLight || w < 0.5;
}

static UIColor *CLDRowFill(void) {
    CLDTheme *t = CLDTheme.shared;
    if (t.usesBlur) return CLDSheetIsLight() ? [UIColor colorWithWhite:0 alpha:0.05] : [UIColor colorWithWhite:1 alpha:0.08];
    return t.surface2 ?: (CLDSheetIsLight() ? [UIColor colorWithWhite:0 alpha:0.05] : [UIColor colorWithWhite:1 alpha:0.07]);
}

// ---- row ----

@interface CLDSheetRow : UIControl
@property (nonatomic, strong, readonly) UIView *fill;
@property (nonatomic, strong, readonly) UILabel *label;
@property (nonatomic, strong, readonly) UIView *trailing;
- (instancetype)initWithTitle:(NSString *)title lead:(UIView *)lead trailing:(UIView *)trailing;
@end

@implementation CLDSheetRow
- (instancetype)initWithTitle:(NSString *)title lead:(UIView *)lead trailing:(UIView *)trailing {
    if ((self = [super initWithFrame:CGRectZero])) {
        CLDTheme *t = CLDTheme.shared;
        _fill = [UIView new];
        _fill.backgroundColor = CLDRowFill();
        _fill.layer.cornerRadius = 16;
        _fill.layer.cornerCurve = kCACornerCurveContinuous;
        _fill.layer.borderWidth = 1.0;
        _fill.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.06].CGColor;
        _fill.userInteractionEnabled = NO;
        _fill.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_fill];

        _label = [UILabel new];
        _label.text = title;
        _label.font = [t bodyFontOfSize:16 weight:UIFontWeightMedium];
        _label.textColor = t.textPrimary;
        _label.numberOfLines = 2;
        _trailing = trailing;

        NSMutableArray *parts = [NSMutableArray array];
        if (lead) [parts addObject:lead];
        [parts addObject:_label];
        if (trailing) [parts addObject:trailing];
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:parts];
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 12;
        row.userInteractionEnabled = NO;
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:row];
        [_label setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

        [NSLayoutConstraint activateConstraints:@[
            [_fill.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_fill.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_fill.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_fill.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [row.topAnchor constraintEqualToAnchor:self.topAnchor constant:12],
            [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-12],
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:52],
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = title;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.12 delay:0
                            options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ self->_fill.alpha = h ? 0.65 : 1; } completion:nil];
        return;
    }
    [UIView animateWithDuration:h ? 0.12 : 0.3 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.transform = h ? CGAffineTransformMakeScale(0.98, 0.98) : CGAffineTransformIdentity;
        self->_fill.alpha = h ? 0.65 : 1;
    } completion:nil];
}
@end

// Unified tactile button for sheets: smooth press spring (or alpha dim under Reduce Motion),
// clear disabled styling, and guaranteed 44x44 minimum hit area for compact icon buttons.
@interface CLDSheetActionButton : UIButton
@property (nonatomic) BOOL compactHitExpansion;
@end

@implementation CLDSheetActionButton
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.compactHitExpansion) {
        CGFloat dx = MIN(0, (self.bounds.size.width - 44.0) * 0.5);
        CGFloat dy = MIN(0, (self.bounds.size.height - 44.0) * 0.5);
        return CGRectContainsPoint(CGRectInset(self.bounds, dx, dy), point);
    }
    return [super pointInside:point withEvent:event];
}
- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    self.alpha = enabled ? 1.0 : 0.42;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    if (!self.enabled) return;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.12 delay:0
                            options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ self.alpha = h ? 0.68 : 1.0; } completion:nil];
        return;
    }
    [UIView animateWithDuration:h ? 0.11 : 0.30 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.transform = h ? CGAffineTransformMakeScale(0.965, 0.965) : CGAffineTransformIdentity;
        self.alpha = h ? 0.84 : 1.0;
    } completion:nil];
}
@end

// Scrolling may start on a row (UIScrollView refuses to cancel UIControls by default).
@interface CLDSheetScroll : UIScrollView
@end
@implementation CLDSheetScroll
- (BOOL)touchesShouldCancelInContentView:(UIView *)view { return ![view isKindOfClass:UISlider.class]; }
@end

static CGFloat CLDSheetButtonRadius(CLDTheme *t) {
    if (t.design == CLDDesignNothing) return 12;
    if (t.design == CLDDesignGlass) return 26;
    return 16;
}

static UIButton *CLDPrimaryButton(NSString *title) {
    CLDTheme *t = CLDTheme.shared;
    CLDSheetActionButton *b = [CLDSheetActionButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:t.controlOnFg forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.85;
    b.backgroundColor = t.controlOn;
    b.layer.cornerRadius = CLDSheetButtonRadius(t);
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintEqualToConstant:52].active = YES;
    return b;
}

// ---- secondary (grey) button ----

static UIButton *CLDSecondaryButton(NSString *title) {
    CLDTheme *t = CLDTheme.shared;
    CLDSheetActionButton *b = [CLDSheetActionButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.85;
    b.backgroundColor = CLDRowFill();
    b.layer.cornerRadius = CLDSheetButtonRadius(t);
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.layer.borderWidth = 1.0;
    b.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.07].CGColor;
    [b.heightAnchor constraintEqualToConstant:52].active = YES;
    return b;
}

// ---- photo grid ----

@interface CLDPhotoTile : UIControl
@property (nonatomic, strong) UIImageView *image;
@property (nonatomic, strong) UIView *check;
@property (nonatomic, strong) UIImageView *tick;
@property (nonatomic, strong) UILabel *number;
@property (nonatomic) BOOL picked;
@end

@implementation CLDPhotoTile
- (instancetype)initWithNumber:(NSUInteger)n {
    if ((self = [super initWithFrame:CGRectZero])) {
        CLDTheme *t = CLDTheme.shared;
        self.layer.cornerRadius = 14;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        self.backgroundColor = CLDRowFill();
        _image = [UIImageView new];
        _image.contentMode = UIViewContentModeScaleAspectFill;
        _image.clipsToBounds = YES;
        _image.userInteractionEnabled = NO;
        _image.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_image];
        _check = [UIView new];
        _check.layer.cornerRadius = 12;
        _check.layer.borderWidth = 2;
        _check.layer.borderColor = UIColor.whiteColor.CGColor;
        _check.userInteractionEnabled = NO;
        _check.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_check];
        _tick = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"
                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]]];
        _tick.tintColor = t.controlOnFg ?: t.bg;
        _tick.contentMode = UIViewContentModeCenter;
        _tick.translatesAutoresizingMaskIntoConstraints = NO;
        [_check addSubview:_tick];
        _number = [UILabel new];
        _number.text = [NSString stringWithFormat:@"%lu", (unsigned long)n];
        _number.font = [t bodyFontOfSize:12 weight:UIFontWeightBold];
        _number.textColor = UIColor.whiteColor;
        _number.shadowColor = [UIColor colorWithWhite:0 alpha:0.6];
        _number.shadowOffset = CGSizeMake(0, 1);
        _number.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_number];
        [NSLayoutConstraint activateConstraints:@[
            [_image.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_image.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_image.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_image.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_check.topAnchor constraintEqualToAnchor:self.topAnchor constant:7],
            [_check.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-7],
            [_check.widthAnchor constraintEqualToConstant:24],
            [_check.heightAnchor constraintEqualToConstant:24],
            [_tick.centerXAnchor constraintEqualToAnchor:_check.centerXAnchor],
            [_tick.centerYAnchor constraintEqualToAnchor:_check.centerYAnchor],
            [_number.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:9],
            [_number.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
            [self.heightAnchor constraintEqualToAnchor:self.widthAnchor multiplier:4.0 / 3.0],
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = [NSString stringWithFormat:CLDL(@"Фото %lu"), (unsigned long)n];
        [self applyPicked:NO animated:NO];
    }
    return self;
}
- (void)applyPicked:(BOOL)on animated:(BOOL)animated {
    _picked = on;
    CLDTheme *t = CLDTheme.shared;
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    void (^apply)(void) = ^{
        UIColor *onBg = t.controlOn ?: t.accentBright;
        self->_check.backgroundColor = on ? onBg : [UIColor colorWithWhite:0 alpha:0.28];
        self->_check.layer.borderColor = (on ? onBg : UIColor.whiteColor).CGColor;
        self->_tick.tintColor = t.controlOnFg ?: t.bg;
        self->_tick.alpha = on ? 1 : 0;
        self->_image.alpha = on ? 1 : 0.82;
        self.layer.borderWidth = on ? 3 : 0;
        self.layer.borderColor = onBg.CGColor;
        self.transform = (on && !reduce) ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity;
    };
    self.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    if (!animated || reduce) { apply(); return; }
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:apply completion:nil];
}
@end

static NSCache<NSString *, UIImage *> *CLDThumbCache(void) {
    static NSCache *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [NSCache new]; c.countLimit = 60; });
    return c;
}

static void CLDLoadThumb(NSString *url, UIImageView *into) {
    UIImage *hit = url ? [CLDThumbCache() objectForKey:url] : nil;
    if (hit) { into.image = hit; return; }
    NSURL *u = url ? [NSURL URLWithString:url] : nil;
    if (!u) return;
    __weak UIImageView *w = into;
    [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 200;
        UIImage *img = (d.length && code < 400) ? [UIImage imageWithData:d] : nil;
        if (img && (img.size.width > 360 || img.size.height > 360)) {
            CGFloat k = 360.0 / MAX(img.size.width, img.size.height);
            CGSize sz = CGSizeMake(round(img.size.width * k), round(img.size.height * k));
            if (@available(iOS 15.0, *)) {
                img = [img imageByPreparingThumbnailOfSize:sz] ?: img;
            } else {
                UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
                fmt.scale = 1.0;
                img = [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
                    [img drawInRect:CGRectMake(0, 0, sz.width, sz.height)];
                }] ?: img;
            }
        }
        if (!img) return;
        [CLDThumbCache() setObject:img forKey:url];
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImageView *iv = w;
            if (!iv) return;
            CGFloat targetAlpha = iv.alpha > 0.01 ? iv.alpha : 1.0;
            iv.alpha = 0;
            iv.image = img;
            [UIView animateWithDuration:0.25 animations:^{ iv.alpha = targetAlpha; }];
        });
    }] resume];
}

// ---- sheet ----

typedef void (^CLDSheetFill)(CLDSheet *sheet, UIStackView *body);

@interface CLDSheet () <UIGestureRecognizerDelegate>
+ (void)showOptionsFrom:(UIViewController *)host title:(NSString *)title options:(NSArray<NSString *> *)options
               swatches:(NSArray<UIColor *> *)swatches images:(NSArray<UIImage *> *)images
               selected:(NSInteger)selected onPick:(void (^)(NSInteger))onPick;
@end

@implementation CLDSheet {
    NSString *_titleText, *_subtitleText;
    UIView *_dim;
    CLDSurfaceView *_card;
    UIScrollView *_scroll;
    UIStackView *_body;
    UIView *_footer;
    NSLayoutConstraint *_cardBottom;
    CGFloat _keyboard;
    BOOL _closing, _shown;
    CLDSheetFill _fill;
    void (^_onAppear)(void);
    void (^_onCancel)(void);
}

+ (instancetype)sheetWithTitle:(NSString *)title subtitle:(NSString *)subtitle fill:(CLDSheetFill)fill {
    CLDSheet *s = [self new];
    s->_titleText = title;
    s->_subtitleText = subtitle;
    s->_fill = [fill copy];
    s.modalPresentationStyle = UIModalPresentationOverFullScreen;
    return s;
}

- (BOOL)isClosing { return _closing; }

// 0.84 (owner: «при выборе своего цвета / смене иконки всё зависает»): a sheet opened from another
// sheet's pick was put ON that sheet, which then closed — and UIKit dismissed what sat on top of it
// instead, leaving an invisible sheet over the whole screen. A new sheet now waits until a closing
// one is really gone and is presented from what is under it.
- (void)presentFrom:(UIViewController *)host {
    [self presentFrom:host attempt:0];
}
- (void)presentFrom:(UIViewController *)host attempt:(int)n {
    UIViewController *top = host;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    // Never stack an identical sheet (e.g. repeated network error alerts) on top of itself.
    if ([top isKindOfClass:CLDSheet.class] && !((CLDSheet *)top)->_closing &&
        _titleText.length && [((CLDSheet *)top)->_titleText isEqualToString:_titleText]) {
        void (^cancel)(void) = _onCancel;
        _onCancel = nil;
        if (cancel) cancel();
        return;
    }
    BOOL busy = ([top isKindOfClass:CLDSheet.class] && ((CLDSheet *)top)->_closing) || top.isBeingDismissed || top.isBeingPresented || top.presentedViewController.isBeingDismissed;
    if (busy) {
        if (n >= 25) {
            void (^cancel)(void) = _onCancel;
            _onCancel = nil;
            if (cancel) cancel();
            return;
        }
        __weak UIViewController *wh = host;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *h = wh;
            if (h) [self presentFrom:h attempt:n + 1];
            else {
                void (^cancel)(void) = self->_onCancel;
                self->_onCancel = nil;
                if (cancel) cancel();
            }
        });
        return;
    }
    if (top.presentedViewController && !top.presentedViewController.isBeingDismissed) {
        void (^cancel)(void) = _onCancel;
        _onCancel = nil;
        if (cancel) cancel();
        return;
    }
    [top presentViewController:self animated:NO completion:nil];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    UIView *v = self.view;
    v.backgroundColor = UIColor.clearColor;

    _dim = [[UIView alloc] initWithFrame:v.bounds];
    _dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:t.design == CLDDesignGlass ? 0.22 : t.nothingLight ? 0.3 : 0.5];
    _dim.alpha = 0;
    [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped)]];
    [v addSubview:_dim];

    _card = [[CLDSurfaceView alloc] initWithRadius:t.design == CLDDesignNothing ? 20 : t.design == CLDDesignGlass ? 34 : 30];
    _card.elevated = YES;
    _card.translatesAutoresizingMaskIntoConstraints = NO;
    _card.accessibilityViewIsModal = YES;
    [v addSubview:_card];
    UIView *c = _card.contentView;

    UIView *grabber = [UIView new];
    grabber.backgroundColor = t.design == CLDDesignNewYear ? [t.accentBright colorWithAlphaComponent:0.55]
                            : t.design == CLDDesignNothing ? [t.textPrimary colorWithAlphaComponent:0.3]
                            : [t.textPrimary colorWithAlphaComponent:0.20];
    grabber.layer.cornerRadius = 2.5;
    grabber.translatesAutoresizingMaskIntoConstraints = NO;
    [c addSubview:grabber];

    // Sleek circular dismiss button in top-right corner of every sheet (expanded 44x44 touch target)
    CLDSheetActionButton *closeBtn = [CLDSheetActionButton buttonWithType:UIButtonTypeSystem];
    closeBtn.compactHitExpansion = YES;
    [closeBtn setImage:[UIImage systemImageNamed:@"xmark"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]]
              forState:UIControlStateNormal];
    closeBtn.tintColor = t.textMuted;
    closeBtn.backgroundColor = CLDRowFill();
    closeBtn.layer.cornerRadius = 16;
    closeBtn.layer.cornerCurve = kCACornerCurveContinuous;
    closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    closeBtn.accessibilityLabel = CLDL(@"Закрыть");
    [closeBtn addTarget:self action:@selector(dimTapped) forControlEvents:UIControlEventTouchUpInside];
    [c addSubview:closeBtn];

    UILabel *title = [UILabel new];
    title.text = _titleText;
    title.font = [t displayFontOfSize:t.design == CLDDesignNothing ? 16 : 20 weight:UIFontWeightBold];
    if (t.design == CLDDesignNothing) title.text = _titleText.uppercaseString;   // Nothing: system-label caps
    title.textColor = t.textPrimary;
    title.numberOfLines = 2;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [c addSubview:title];

    UIView *above = title;
    if (_subtitleText.length) {
        UILabel *sub = [UILabel new];
        sub.text = _subtitleText;
        sub.font = [t bodyFontOfSize:13.5 weight:UIFontWeightRegular];
        sub.textColor = t.textMuted;
        sub.numberOfLines = 0;
        sub.translatesAutoresizingMaskIntoConstraints = NO;
        [c addSubview:sub];
        [NSLayoutConstraint activateConstraints:@[
            [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:6],
            [sub.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:20],
            [sub.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-20],
        ]];
        above = sub;
    }

    _scroll = [CLDSheetScroll new];
    _scroll.delaysContentTouches = NO;
    _scroll.alwaysBounceVertical = NO;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [c addSubview:_scroll];

    _body = [UIStackView new];
    _body.axis = UILayoutConstraintAxisVertical;
    _body.spacing = 8;
    _body.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_body];

    NSLayoutConstraint *width = [_card.widthAnchor constraintEqualToAnchor:v.safeAreaLayoutGuide.widthAnchor constant:-20];
    width.priority = UILayoutPriorityDefaultHigh;
    NSLayoutConstraint *fit = [_scroll.heightAnchor constraintEqualToAnchor:_body.heightAnchor];
    fit.priority = UILayoutPriorityDefaultHigh;
    _cardBottom = [_card.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:-12];
    [NSLayoutConstraint activateConstraints:@[
        [_card.centerXAnchor constraintEqualToAnchor:v.safeAreaLayoutGuide.centerXAnchor],
        [_card.leadingAnchor constraintGreaterThanOrEqualToAnchor:v.safeAreaLayoutGuide.leadingAnchor constant:10],
        [_card.trailingAnchor constraintLessThanOrEqualToAnchor:v.safeAreaLayoutGuide.trailingAnchor constant:-10],
        [_card.widthAnchor constraintLessThanOrEqualToConstant:520],
        width, _cardBottom,
        [_card.topAnchor constraintGreaterThanOrEqualToAnchor:v.safeAreaLayoutGuide.topAnchor constant:10],

        [grabber.topAnchor constraintEqualToAnchor:c.topAnchor constant:8],
        [grabber.centerXAnchor constraintEqualToAnchor:c.centerXAnchor],
        [grabber.widthAnchor constraintEqualToConstant:38],
        [grabber.heightAnchor constraintEqualToConstant:5],

        [closeBtn.topAnchor constraintEqualToAnchor:c.topAnchor constant:17],
        [closeBtn.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-16],
        [closeBtn.widthAnchor constraintEqualToConstant:32],
        [closeBtn.heightAnchor constraintEqualToConstant:32],

        [title.topAnchor constraintEqualToAnchor:c.topAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:20],
        [title.trailingAnchor constraintEqualToAnchor:closeBtn.leadingAnchor constant:-10],

        [_scroll.topAnchor constraintEqualToAnchor:above.bottomAnchor constant:14],
        [_scroll.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:14],
        [_scroll.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-14],
        fit,
        [_scroll.heightAnchor constraintLessThanOrEqualToAnchor:v.heightAnchor multiplier:0.62],

        [_body.leadingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.leadingAnchor],
        [_body.trailingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.trailingAnchor],
        [_body.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor],
        [_body.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor],
        [_body.widthAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.widthAnchor],
    ]];

    if (_fill) { _fill(self, _body); _fill = nil; }

    if (_footer) {
        _footer.translatesAutoresizingMaskIntoConstraints = NO;
        [c addSubview:_footer];
        [NSLayoutConstraint activateConstraints:@[
            [_footer.topAnchor constraintEqualToAnchor:_scroll.bottomAnchor constant:12],
            [_footer.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:12],
            [_footer.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-12],
            [_footer.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-16],
        ]];
    } else {
        [_scroll.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-14].active = YES;
    }

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)];
    pan.delegate = self;
    [_card addGestureRecognizer:pan];

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardWillChange:)
                                               name:UIKeyboardWillChangeFrameNotification object:nil];
}

- (void)updateGap {
    CGFloat gap = _keyboard > 0 ? _keyboard + 10 : MAX(self.view.safeAreaInsets.bottom - 6, 12);
    _cardBottom.constant = -gap;
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self updateGap];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // Scroll only when the content really overflows — no rubber-banding otherwise.
    _scroll.scrollEnabled = _scroll.contentSize.height > _scroll.bounds.size.height + 1;
}

- (void)keyboardWillChange:(NSNotification *)n {
    if (_closing) return;
    CGRect end = [self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    _keyboard = MAX(0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(end));
    [self updateGap];
    if (!_shown) return;
    double dur = [n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    NSUInteger curve = [n.userInfo[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue];
    [UIView animateWithDuration:dur > 0 ? dur : 0.25 delay:0
                        options:(curve << 16) | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ [self.view layoutIfNeeded]; } completion:nil];
}

// 0.86 (owner: «если поставить Nothing-дизайн, то при повторном нажатии „Дизайн-система“ там не будет
// никаких вкладок, и всё зависает»): -viewWillAppear: hides every row (alpha 0) for the cascade, but only
// the Material branch brought them — and the dim — back. Under Nothing / Liquid Glass the card came up
// EMPTY, and alpha-0 rows and dim take no touches, so the sheet could be neither used nor closed.
// Every design now reveals the rows and the dim; only the motion differs.
- (void)revealRowsSpring:(BOOL)spring step:(NSTimeInterval)step duration:(NSTimeInterval)duration {
    [UIView animateWithDuration:0.25 animations:^{ self->_dim.alpha = 1; }];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        for (UIView *row in _body.arrangedSubviews) { row.alpha = 1; row.transform = CGAffineTransformIdentity; }
        return;
    }
    NSInteger i = 0;
    for (UIView *row in _body.arrangedSubviews) {
        NSTimeInterval delay = 0.05 + step * MIN(i, 10);
        void (^show)(void) = ^{ row.alpha = 1; row.transform = CGAffineTransformIdentity; };
        if (spring)
            [UIView animateWithDuration:duration delay:delay usingSpringWithDamping:0.8 initialSpringVelocity:0
                                options:UIViewAnimationOptionAllowUserInteraction animations:show completion:nil];
        else
            [UIView animateWithDuration:duration delay:delay options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                             animations:show completion:nil];
        i++;
    }
}

// Distance that puts the card's top edge just below the screen.
- (CGFloat)offscreenOffset {
    CGFloat top = _card.center.y - _card.bounds.size.height / 2;   // ignores the current transform
    return CGRectGetHeight(self.view.bounds) - top + 24;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (_shown) return;
    [self updateGap];
    [self.view layoutIfNeeded];
    if (UIAccessibilityIsReduceMotionEnabled()) { _card.alpha = 0; return; }
    _card.transform = CGAffineTransformMakeTranslation(0, CGRectGetHeight(self.view.bounds) + 40);
    if (CLDTheme.shared.design == CLDDesignGlass) { _card.transform = CGAffineTransformMakeScale(0.9, 0.9); _card.alpha = 0; }
    for (UIView *row in _body.arrangedSubviews) {
        row.alpha = 0;
        row.transform = CGAffineTransformMakeTranslation(0, 14);
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_shown) return;
    _shown = YES;
    [self.view layoutIfNeeded];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.2 animations:^{ self->_card.alpha = 1; self->_dim.alpha = 1; }];
    } else if (CLDTheme.shared.design == CLDDesignGlass) {
        // Liquid Glass: the panel condenses into place — scale and transparency, a soft spring.
        _card.transform = CGAffineTransformMakeScale(0.9, 0.9);
        _card.alpha = 0;
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.74 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
        [UIView animateWithDuration:0.22 animations:^{ self->_card.alpha = 1; }];
        [self revealRowsSpring:NO step:0.03 duration:0.3];
    } else if (CLDTheme.shared.design == CLDDesignNothing) {
        // Nothing UI: a precise slide, no bounce.
        _card.transform = CGAffineTransformMakeTranslation(0, [self offscreenOffset]);
        [UIView animateWithDuration:0.34 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                         animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
        [self revealRowsSpring:NO step:0.02 duration:0.18];
    } else {
        _card.transform = CGAffineTransformMakeTranslation(0, [self offscreenOffset]);
        [UIView animateWithDuration:0.55 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
        [UIView animateWithDuration:0.3 animations:^{ self->_dim.alpha = 1; }];
        NSInteger i = 0;
        for (UIView *row in _body.arrangedSubviews) {
            [UIView animateWithDuration:0.45 delay:0.08 + 0.04 * MIN(i, 10) usingSpringWithDamping:0.8 initialSpringVelocity:0
                                options:UIViewAnimationOptionAllowUserInteraction
                             animations:^{ row.alpha = 1; row.transform = CGAffineTransformIdentity; } completion:nil];
            i++;
        }
    }
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _card);
    if (_onAppear) { _onAppear(); _onAppear = nil; }
}

- (void)closeThen:(void (^)(void))then {
    if (_closing) return;
    _closing = YES;
    [self.view endEditing:YES];
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    CGFloat off = [self offscreenOffset];
    [UIView animateWithDuration:0.26 delay:0
                        options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        if (reduce) self->_card.alpha = 0;
        else if (CLDTheme.shared.design == CLDDesignGlass) { self->_card.transform = CGAffineTransformMakeScale(0.92, 0.92); self->_card.alpha = 0; }
        else self->_card.transform = CGAffineTransformMakeTranslation(0, off);
        self->_dim.alpha = 0;
    } completion:^(BOOL finished) {
        [self dismissWhenFree:then attempt:0];
    }];
}

// Something got presented on top of this sheet meanwhile (a system alert — the app icon one —, a
// colour picker): dismissing now would dismiss THAT. This sheet stops taking touches and goes once
// the other one is closed.
- (void)dismissWhenFree:(void (^)(void))then attempt:(int)n {
    if (!self.presentingViewController) {
        if (then) then();
        return;
    }
    if (self.presentedViewController && n < 600) {
        self.view.userInteractionEnabled = NO;
        self.view.alpha = 0;
        __weak CLDSheet *ws = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [ws dismissWhenFree:then attempt:n + 1];
        });
        return;
    }
    [self dismissViewControllerAnimated:NO completion:then];
}

- (void)closeCancelled {
    void (^cancel)(void) = _onCancel;
    _onCancel = nil;
    [self closeThen:cancel];
}

- (void)dimTapped { [self closeCancelled]; }

- (BOOL)accessibilityPerformEscape { [self closeCancelled]; return YES; }

// ---- drag to dismiss ----

- (void)pan:(UIPanGestureRecognizer *)g {
    if (_closing) return;
    CGFloat raw = [g translationInView:self.view].y;
    CGFloat h = MAX(_card.bounds.size.height, 1);
    switch (g.state) {
        case UIGestureRecognizerStateChanged: {
            CGFloat ty = raw >= 0 ? raw : -sqrt(-raw) * 2;   // rubber-band upwards
            _card.transform = CGAffineTransformMakeTranslation(0, ty);
            _dim.alpha = 1 - MIN(1, MAX(0, ty) / h) * 0.8;
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            CGFloat vy = [g velocityInView:self.view].y;
            if (g.state == UIGestureRecognizerStateEnded && (raw > h * 0.3 || vy > 900)) {
                [self closeCancelled];
            } else {
                [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0
                                    options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                                 animations:^{
                    self->_card.transform = CGAffineTransformIdentity;
                    self->_dim.alpha = 1;
                } completion:nil];
            }
            break;
        }
        default: break;
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    for (UIView *v = touch.view; v && v != _card; v = v.superview) {
        if ([v isKindOfClass:UISlider.class] || [v isKindOfClass:UISwitch.class] || [v isKindOfClass:CLDSealToggle.class] || [v isKindOfClass:UITextField.class]) return NO;
        if (v == _scroll && _scroll.scrollEnabled) return NO;
    }
    return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:self.view];
    return v.y > 0 && fabs(v.y) > fabs(v.x);
}

// ---- options ----

static void CLDMark(CLDSheetRow *row, BOOL on, BOOL animated) {
    CLDTheme *t = CLDTheme.shared;
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    void (^apply)(void) = ^{
        row.fill.backgroundColor = on ? [t.controlOn colorWithAlphaComponent:t.design == CLDDesignNothing ? 0.11 : 0.17] : CLDRowFill();
        row.fill.layer.borderWidth = on ? 1.25 : 1.0;
        row.fill.layer.borderColor = (on ? [t.controlOn colorWithAlphaComponent:0.55] : [t.textPrimary colorWithAlphaComponent:0.06]).CGColor;
        row.trailing.alpha = on ? 1 : 0;
        row.trailing.transform = (on || reduce) ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.4, 0.4);
    };
    row.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    if (!animated || reduce) {
        apply();
        row.label.textColor = on ? t.controlOn : t.textPrimary;
        return;
    }
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:apply completion:nil];
    [UIView transitionWithView:row.label duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ row.label.textColor = on ? t.controlOn : t.textPrimary; } completion:nil];
}

+ (void)showOptionsFrom:(UIViewController *)host title:(NSString *)title options:(NSArray<NSString *> *)options
                 images:(NSArray<UIImage *> *)images selected:(NSInteger)selected onPick:(void (^)(NSInteger))onPick {
    [self showOptionsFrom:host title:title options:options swatches:nil images:images selected:selected onPick:onPick];
}

+ (void)showOptionsFrom:(UIViewController *)host title:(NSString *)title options:(NSArray<NSString *> *)options
               swatches:(NSArray<UIColor *> *)swatches selected:(NSInteger)selected onPick:(void (^)(NSInteger))onPick {
    [self showOptionsFrom:host title:title options:options swatches:swatches images:nil selected:selected onPick:onPick];
}

+ (void)showOptionsFrom:(UIViewController *)host title:(NSString *)title options:(NSArray<NSString *> *)options
               swatches:(NSArray<UIColor *> *)swatches images:(NSArray<UIImage *> *)images
               selected:(NSInteger)selected onPick:(void (^)(NSInteger))onPick {
    void (^pick)(NSInteger) = [onPick copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        __weak UIStackView *wb = body;
        __block NSInteger current = selected;
        __block BOOL picked = NO;
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold];
        [options enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
            UIView *lead = nil;
            if (i < images.count && [images[i] isKindOfClass:UIImage.class]) {
                UIImageView *pv = [[UIImageView alloc] initWithImage:images[i]];
                pv.contentMode = UIViewContentModeScaleAspectFit;
                [pv.widthAnchor constraintEqualToConstant:30].active = YES;
                [pv.heightAnchor constraintEqualToConstant:30].active = YES;
                lead = pv;
            } else if (i < swatches.count) {
                lead = [UIView new];
                lead.layer.name = @"cld.swatch";   // a red swatch stays red under the accent tint (0.69)
                lead.backgroundColor = swatches[i];
                lead.layer.cornerRadius = 12;
                lead.layer.borderWidth = 1;
                lead.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.2].CGColor;
                [lead.widthAnchor constraintEqualToConstant:24].active = YES;
                [lead.heightAnchor constraintEqualToConstant:24].active = YES;
            }
            UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill" withConfiguration:cfg]];
            check.tintColor = t.controlOn;
            // Fixed square: in the row's stack view an unsized image view gets stretched to fill.
            check.contentMode = UIViewContentModeScaleAspectFit;
            [check.widthAnchor constraintEqualToConstant:24].active = YES;
            [check.heightAnchor constraintEqualToConstant:24].active = YES;
            CLDSheetRow *row = [[CLDSheetRow alloc] initWithTitle:name lead:lead trailing:check];
            row.tag = (NSInteger)i;
            CLDMark(row, (NSInteger)i == selected, NO);
            CLDOn(row, UIControlEventTouchUpInside, ^(CLDSheetRow *sender) {
                CLDSheet *sh = ws;
                UIStackView *b = wb;
                if (!sh || sh->_closing || picked) return;
                picked = YES;
                b.userInteractionEnabled = NO;
                NSInteger idx = sender.tag;
                if (idx == current) {
                    [sh closeThen:^{ if (pick) pick(idx); }];
                    return;
                }
                if (current >= 0 && current < (NSInteger)b.arrangedSubviews.count)
                    CLDMark((CLDSheetRow *)b.arrangedSubviews[current], NO, YES);
                CLDMark(sender, YES, YES);
                current = idx;
                [[UISelectionFeedbackGenerator new] selectionChanged];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [ws closeThen:^{ if (pick) pick(idx); }];
                });
            });
            [body addArrangedSubview:row];
        }];
    }];
    [sheet presentFrom:host];
}

// ---- slider ----

+ (void)showSliderFrom:(UIViewController *)host title:(NSString *)title min:(float)min max:(float)max step:(float)step
                 value:(float)value format:(NSString *(^)(float))format onChange:(void (^)(float))onChange {
    NSString *(^fmt)(float) = [format copy];
    void (^change)(float) = [onChange copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        float (^snap)(float) = ^float(float v) {
            if (step > 0) v = roundf((v - min) / step) * step + min;
            return MIN(max, MAX(min, v));
        };
        __block float last = snap(value), committed = last;

        // Sleek accent-tinted readout pill with tabular digits so fast scrubbing never jitters horizontally
        UIView *badge = [UIView new];
        badge.backgroundColor = [t.controlOn colorWithAlphaComponent:0.14];
        badge.layer.cornerRadius = 18;
        badge.layer.cornerCurve = kCACornerCurveContinuous;
        badge.layer.borderWidth = 1.0;
        badge.layer.borderColor = [t.controlOn colorWithAlphaComponent:0.30].CGColor;
        UILabel *big = [UILabel new];
        big.text = fmt ? fmt(last) : [NSString stringWithFormat:@"%g", last];
        big.font = [UIFont monospacedDigitSystemFontOfSize:34 weight:UIFontWeightBold];
        big.textColor = t.controlOn;
        big.textAlignment = NSTextAlignmentCenter;
        big.translatesAutoresizingMaskIntoConstraints = NO;
        [badge addSubview:big];
        [NSLayoutConstraint activateConstraints:@[
            [big.topAnchor constraintEqualToAnchor:badge.topAnchor constant:10],
            [big.bottomAnchor constraintEqualToAnchor:badge.bottomAnchor constant:-10],
            [big.leadingAnchor constraintEqualToAnchor:badge.leadingAnchor constant:24],
            [big.trailingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:-24],
        ]];
        UIStackView *badgeWrap = [[UIStackView alloc] initWithArrangedSubviews:@[[UIView new], badge, [UIView new]]];
        badgeWrap.distribution = UIStackViewDistributionEqualCentering;

        UISlider *slider = [UISlider new];
        slider.minimumValue = min;
        slider.maximumValue = max;
        slider.value = last;
        slider.minimumTrackTintColor = t.controlOn;
        slider.maximumTrackTintColor = [t.textPrimary colorWithAlphaComponent:0.14];
        slider.accessibilityLabel = title;
        slider.accessibilityValue = big.text;

        CLDSheetActionButton *(^makeStepBtn)(NSString *, NSString *) = ^CLDSheetActionButton *(NSString *sym, NSString *a11y) {
            CLDSheetActionButton *b = [CLDSheetActionButton buttonWithType:UIButtonTypeSystem];
            b.compactHitExpansion = YES;
            [b setImage:[UIImage systemImageNamed:sym
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightBold]]
               forState:UIControlStateNormal];
            b.tintColor = t.textPrimary;
            b.backgroundColor = CLDRowFill();
            b.layer.cornerRadius = t.design == CLDDesignNothing ? 12 : 21;
            b.layer.cornerCurve = kCACornerCurveContinuous;
            b.layer.borderWidth = 1.0;
            b.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.08].CGColor;
            b.accessibilityLabel = a11y;
            [b.widthAnchor constraintEqualToConstant:42].active = YES;
            [b.heightAnchor constraintEqualToConstant:42].active = YES;
            return b;
        };
        CLDSheetActionButton *minus = makeStepBtn(@"minus", CLDL(@"Уменьшить"));
        CLDSheetActionButton *plus = makeStepBtn(@"plus", CLDL(@"Увеличить"));
        UIStackView *sliderLine = [[UIStackView alloc] initWithArrangedSubviews:@[minus, slider, plus]];
        sliderLine.alignment = UIStackViewAlignmentCenter;
        sliderLine.spacing = 12;

        UILabel *lo = [UILabel new], *hi = [UILabel new];
        lo.text = fmt ? fmt(min) : [NSString stringWithFormat:@"%g", min];
        hi.text = fmt ? fmt(max) : [NSString stringWithFormat:@"%g", max];
        for (UILabel *l in @[lo, hi]) {
            l.font = [t bodyFontOfSize:12 weight:UIFontWeightMedium];
            l.textColor = t.textMuted;
        }
        UIStackView *caps = [[UIStackView alloc] initWithArrangedSubviews:@[lo, [UIView new], hi]];
        caps.distribution = UIStackViewDistributionEqualSpacing;
        caps.layoutMarginsRelativeArrangement = YES;
        caps.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 54, 0, 54);

        UIStackView *track = [[UIStackView alloc] initWithArrangedSubviews:@[sliderLine, caps]];
        track.axis = UILayoutConstraintAxisVertical;
        track.spacing = 6;
        track.layoutMarginsRelativeArrangement = YES;
        track.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 6, 4, 6);

        __weak UISlider *wSlider = slider;
        __weak CLDSheetActionButton *wMinus = minus;
        __weak CLDSheetActionButton *wPlus = plus;
        void (^syncStepButtons)(float) = ^(float v) {
            float eps = MAX(1e-5f, (max - min) * 1e-4f);
            wMinus.enabled = (v > min + eps);
            wPlus.enabled = (v < max - eps);
        };
        syncStepButtons(last);

        // During drag, keep thumb silky smooth under the finger; snap visually on touch-up or +/- tap.
        void (^updateTo)(float, BOOL, BOOL) = ^(float rawVal, BOOL syncSlider, BOOL commitNow) {
            float v = snap(rawVal);
            if (syncSlider) {
                [wSlider setValue:v animated:!UIAccessibilityIsReduceMotionEnabled()];
            }
            if (fabsf(v - last) > 1e-6f) {
                last = v;
                [[UISelectionFeedbackGenerator new] selectionChanged];
                NSString *txt = fmt ? fmt(v) : [NSString stringWithFormat:@"%g", v];
                big.text = txt;
                wSlider.accessibilityValue = txt;
                syncStepButtons(v);
                if (!UIAccessibilityIsReduceMotionEnabled()) {
                    badge.transform = CGAffineTransformMakeScale(1.05, 1.05);
                    [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.62 initialSpringVelocity:0
                                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                                     animations:^{ badge.transform = CGAffineTransformIdentity; } completion:nil];
                }
            } else if (syncSlider) {
                syncStepButtons(v);
            }
            if (commitNow && fabsf(last - committed) > 1e-6f) {
                committed = last;
                if (change) change(last);
            }
        };
        float delta = step > 0 ? step : (max - min) / 20.0f;
        CLDOn(minus, UIControlEventTouchUpInside, ^(__unused id sender) { updateTo(last - delta, YES, YES); });
        CLDOn(plus,  UIControlEventTouchUpInside, ^(__unused id sender) { updateTo(last + delta, YES, YES); });
        CLDOn(slider, UIControlEventValueChanged, ^(UISlider *sl) { updateTo(sl.value, NO, NO); });
        void (^commit)(void) = ^{
            [wSlider setValue:last animated:!UIAccessibilityIsReduceMotionEnabled()];
            if (fabsf(last - committed) <= 1e-6f) return;
            committed = last;
            if (change) change(last);
        };
        CLDOn(slider, UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel,
              ^(__unused id sender) { commit(); });

        [body addArrangedSubview:badgeWrap];
        [body addArrangedSubview:track];
        [body setCustomSpacing:16 afterView:badgeWrap];

        UIButton *done = CLDPrimaryButton(CLDL(@"Готово"));
        CLDOn(done, UIControlEventTouchUpInside, ^(__unused id sender) {
            CLDSheet *sh = ws;
            if (!sh || sh->_closing) return;
            commit();
            [sh closeThen:nil];
        });
        s->_footer = done;
    }];
    [sheet presentFrom:host];
}

// ---- switch list ----

+ (void)showSwitchListFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                     items:(NSArray<NSString *> *)items states:(NSArray<NSNumber *> *)states
                 emptyText:(NSString *)emptyText onToggle:(void (^)(NSInteger, BOOL))onToggle {
    [self showSwitchListFrom:host title:title subtitle:subtitle items:items leads:nil states:states emptyText:emptyText
                    onToggle:onToggle doneTitle:nil onDone:nil];
}

+ (void)showSwitchListFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                     items:(NSArray<NSString *> *)items leads:(NSArray<UIView *> *)leads states:(NSArray<NSNumber *> *)states
                 emptyText:(NSString *)emptyText onToggle:(void (^)(NSInteger, BOOL))onToggle {
    [self showSwitchListFrom:host title:title subtitle:subtitle items:items leads:leads states:states emptyText:emptyText
                    onToggle:onToggle doneTitle:nil onDone:nil];
}

+ (void)showSwitchListFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                     items:(NSArray<NSString *> *)items states:(NSArray<NSNumber *> *)states
                 doneTitle:(NSString *)doneTitle onDone:(void (^)(NSArray<NSNumber *> *))onDone {
    NSMutableArray<NSNumber *> *now = states ? [states mutableCopy] : [NSMutableArray array];
    while (now.count < items.count) [now addObject:@NO];
    [self showSwitchListFrom:host title:title subtitle:subtitle items:items leads:nil states:now emptyText:nil
                    onToggle:^(NSInteger i, BOOL on) { now[(NSUInteger)i] = @(on); }
                   doneTitle:doneTitle onDone:^{ if (onDone) onDone([now copy]); }];
}

+ (void)showSwitchListFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                     items:(NSArray<NSString *> *)items leads:(NSArray<UIView *> *)leads states:(NSArray<NSNumber *> *)states
                 emptyText:(NSString *)emptyText onToggle:(void (^)(NSInteger, BOOL))onToggle
                 doneTitle:(NSString *)doneTitle onDone:(void (^)(void))onDone {
    void (^toggle)(NSInteger, BOOL) = [onToggle copy];
    void (^finish)(void) = [onDone copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:subtitle fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        if (items.count == 0) {
            UILabel *empty = [UILabel new];
            empty.text = emptyText ?: CLDL(@"Пусто");
            empty.font = [t bodyFontOfSize:14 weight:UIFontWeightRegular];
            empty.textColor = t.textMuted;
            empty.textAlignment = NSTextAlignmentCenter;
            empty.numberOfLines = 0;
            [empty.heightAnchor constraintGreaterThanOrEqualToConstant:72].active = YES;
            [body addArrangedSubview:empty];
        }
        [items enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
            BOOL isOn = i < states.count && states[i].boolValue;
            CLDSealToggle *sw = [[CLDSealToggle alloc] initWithFrame:CGRectMake(0, 0, 52, 34)];
            sw.userInteractionEnabled = NO;
            sw.isAccessibilityElement = NO;
            [sw.widthAnchor constraintEqualToConstant:52].active = YES;
            [sw.heightAnchor constraintEqualToConstant:34].active = YES;
            [sw setOn:isOn animated:NO];
            CLDSheetRow *row = [[CLDSheetRow alloc] initWithTitle:name lead:(i < leads.count ? leads[i] : nil) trailing:sw];
            row.tag = (NSInteger)i;
            row.accessibilityValue = isOn ? CLDL(@"включено") : CLDL(@"выключено");
            void (^tintRow)(CLDSheetRow *, BOOL) = ^(CLDSheetRow *r, BOOL on) {
                r.fill.backgroundColor = on ? [t.controlOn colorWithAlphaComponent:0.12] : CLDRowFill();
                r.fill.layer.borderColor = (on ? [t.controlOn colorWithAlphaComponent:0.35] : [t.textPrimary colorWithAlphaComponent:0.06]).CGColor;
            };
            tintRow(row, isOn);
            CLDOn(row, UIControlEventTouchUpInside, ^(CLDSheetRow *sender) {
                CLDSheet *sh = ws;
                if (!sh || sh->_closing) return;
                CLDSealToggle *control = (CLDSealToggle *)sender.trailing;
                BOOL on = !control.isOn;
                [control setOn:on animated:YES];
                if (UIAccessibilityIsReduceMotionEnabled()) {
                    tintRow(sender, on);
                } else {
                    [UIView animateWithDuration:0.22 animations:^{ tintRow(sender, on); }];
                }
                sender.accessibilityValue = on ? CLDL(@"включено") : CLDL(@"выключено");
                [[UISelectionFeedbackGenerator new] selectionChanged];
                if (toggle) toggle(sender.tag, on);
            });
            [body addArrangedSubview:row];
        }];
        UIButton *done = CLDPrimaryButton(doneTitle ?: CLDL(@"Готово"));
        CLDOn(done, UIControlEventTouchUpInside, ^(__unused id sender) {
            CLDSheet *sh = ws;
            if (!sh || sh->_closing) return;
            [sh closeThen:finish];
        });
        s->_footer = done;
    }];
    [sheet presentFrom:host];
}

// ---- text field (elevated focus-glow input box + Paste/Clear quick chips + Cancel/Done footer) ----

+ (void)showTextFieldFrom:(UIViewController *)host title:(NSString *)title placeholder:(NSString *)placeholder
                     text:(NSString *)text onDone:(void (^)(NSString *))onDone {
    void (^done)(NSString *) = [onDone copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        BOOL light = CLDSheetIsLight();

        UIView *box = [UIView new];
        box.backgroundColor = CLDRowFill();
        box.layer.cornerRadius = 16;
        box.layer.cornerCurve = kCACornerCurveContinuous;
        box.layer.borderWidth = 1.5;
        box.layer.borderColor = [t.controlOn colorWithAlphaComponent:0.55].CGColor;
        [box.heightAnchor constraintEqualToConstant:54].active = YES;

        UIImageView *leadIc = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"pencil.line"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]]];
        leadIc.tintColor = t.controlOn;
        leadIc.contentMode = UIViewContentModeScaleAspectFit;
        leadIc.translatesAutoresizingMaskIntoConstraints = NO;
        [box addSubview:leadIc];

        UITextField *f = [UITextField new];
        f.text = text;
        if (placeholder) f.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder
                                                                                   attributes:@{NSForegroundColorAttributeName: t.textMuted}];
        f.font = [t bodyFontOfSize:17 weight:UIFontWeightMedium];
        f.textColor = t.textPrimary;
        f.tintColor = t.controlOn;
        f.backgroundColor = UIColor.clearColor;
        f.clearButtonMode = UITextFieldViewModeWhileEditing;
        f.returnKeyType = UIReturnKeyDone;
        f.autocapitalizationType = UITextAutocapitalizationTypeNone;
        f.autocorrectionType = UITextAutocorrectionTypeNo;
        f.spellCheckingType = UITextSpellCheckingTypeNo;
        f.keyboardAppearance = light ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
        f.accessibilityLabel = title;
        f.translatesAutoresizingMaskIntoConstraints = NO;
        [box addSubview:f];

        [NSLayoutConstraint activateConstraints:@[
            [leadIc.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:16],
            [leadIc.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
            [leadIc.widthAnchor constraintEqualToConstant:20],
            [leadIc.heightAnchor constraintEqualToConstant:20],
            [f.leadingAnchor constraintEqualToAnchor:leadIc.trailingAnchor constant:10],
            [f.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-12],
            [f.topAnchor constraintEqualToAnchor:box.topAnchor],
            [f.bottomAnchor constraintEqualToAnchor:box.bottomAnchor],
        ]];
        [body addArrangedSubview:box];

        // Quick helper pills: Вставить + Очистить
        UIButton *(^makeChip)(NSString *, NSString *) = ^UIButton *(NSString *sym, NSString *label) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            [b setImage:[UIImage systemImageNamed:sym
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]]
               forState:UIControlStateNormal];
            [b setTitle:[@" " stringByAppendingString:label] forState:UIControlStateNormal];
            b.titleLabel.font = [t bodyFontOfSize:12.5 weight:UIFontWeightSemibold];
            b.tintColor = t.textPrimary;
            b.backgroundColor = CLDRowFill();
            b.layer.cornerRadius = 15;
            b.layer.cornerCurve = kCACornerCurveContinuous;
            b.layer.borderWidth = 1.0;
            b.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.08].CGColor;
            b.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
            [b.heightAnchor constraintEqualToConstant:30].active = YES;
            return b;
        };
        UIButton *pasteBtn = makeChip(@"doc.on.clipboard", CLDL(@"Вставить"));
        UIButton *clearBtn = makeChip(@"xmark.circle", CLDL(@"Очистить"));
        __weak UITextField *wf = f;
        CLDOn(pasteBtn, UIControlEventTouchUpInside, ^(__unused id sender) {
            NSString *clip = UIPasteboard.generalPasteboard.string;
            if (clip.length) {
                wf.text = clip;
                [[UISelectionFeedbackGenerator new] selectionChanged];
            }
        });
        CLDOn(clearBtn, UIControlEventTouchUpInside, ^(__unused id sender) {
            wf.text = @"";
            [[UISelectionFeedbackGenerator new] selectionChanged];
        });
        UIStackView *tools = [[UIStackView alloc] initWithArrangedSubviews:@[pasteBtn, clearBtn, [UIView new]]];
        tools.axis = UILayoutConstraintAxisHorizontal;
        tools.spacing = 8;
        [body addArrangedSubview:tools];

        void (^finish)(void) = ^{
            CLDSheet *sh = ws;
            if (!sh || sh->_closing) return;
            NSString *v = [wf.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            [sh closeThen:^{ if (done) done(v); }];
        };
        CLDOn(f, UIControlEventEditingDidEndOnExit, ^(__unused id sender) { finish(); });

        UIButton *cancel = CLDSecondaryButton(CLDL(@"Отмена"));
        CLDOn(cancel, UIControlEventTouchUpInside, ^(__unused id sender) {
            CLDSheet *sh = ws;
            if (!sh || sh->_closing) return;
            [sh closeThen:nil];
        });
        UIButton *ok = CLDPrimaryButton(CLDL(@"Готово"));
        CLDOn(ok, UIControlEventTouchUpInside, ^(__unused id sender) { finish(); });
        UIStackView *pair = [[UIStackView alloc] initWithArrangedSubviews:@[cancel, ok]];
        pair.axis = UILayoutConstraintAxisHorizontal;
        pair.spacing = 10;
        pair.distribution = UIStackViewDistributionFillEqually;
        s->_footer = pair;
        s->_onAppear = ^{ [wf becomeFirstResponder]; };
    }];
    [sheet presentFrom:host];
}

// ---- actions (tinted squircle icon badges for every action row) ----

+ (void)showActionsFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                actions:(NSArray<NSString *> *)actions symbols:(NSArray<NSString *> *)symbols
            destructive:(NSInteger)destructive onPick:(void (^)(NSInteger))onPick {
    [self showActionsFrom:host title:title subtitle:subtitle actions:actions symbols:symbols
              destructive:destructive onPick:onPick onCancel:nil];
}

+ (void)showActionsFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                actions:(NSArray<NSString *> *)actions symbols:(NSArray<NSString *> *)symbols
            destructive:(NSInteger)destructive onPick:(void (^)(NSInteger))onPick
               onCancel:(void (^)(void))onCancel {
    void (^pick)(NSInteger) = [onPick copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:subtitle fill:^(CLDSheet *s, UIStackView *body) {
        s->_onCancel = [onCancel copy];
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
        [actions enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
            BOOL red = (NSInteger)i == destructive;
            UIView *lead = nil;
            if (i < symbols.count && symbols[i].length) {
                UIColor *tint = red ? UIColor.systemRedColor : t.accentBright;
                UIView *badge = [UIView new];
                badge.layer.name = @"cld.sheetBadge";
                badge.backgroundColor = [tint colorWithAlphaComponent:0.15];
                badge.layer.cornerRadius = 10;
                badge.layer.cornerCurve = kCACornerCurveContinuous;
                badge.userInteractionEnabled = NO;
                UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbols[i] withConfiguration:cfg]];
                iv.tintColor = tint;
                iv.contentMode = UIViewContentModeScaleAspectFit;
                iv.translatesAutoresizingMaskIntoConstraints = NO;
                [badge addSubview:iv];
                [NSLayoutConstraint activateConstraints:@[
                    [badge.widthAnchor constraintEqualToConstant:34],
                    [badge.heightAnchor constraintEqualToConstant:34],
                    [iv.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
                    [iv.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor],
                    [iv.widthAnchor constraintEqualToConstant:19],
                    [iv.heightAnchor constraintEqualToConstant:19],
                ]];
                lead = badge;
            }
            CLDSheetRow *row = [[CLDSheetRow alloc] initWithTitle:name lead:lead trailing:nil];
            row.tag = (NSInteger)i;
            if (red) {
                row.fill.layer.name = @"cld.sheetRowFill";
                row.label.textColor = UIColor.systemRedColor;
                row.fill.backgroundColor = [UIColor.systemRedColor colorWithAlphaComponent:0.09];
                row.fill.layer.borderColor = [UIColor.systemRedColor colorWithAlphaComponent:0.22].CGColor;
            }
            CLDOn(row, UIControlEventTouchUpInside, ^(CLDSheetRow *sender) {
                CLDSheet *sh = ws;
                if (!sh || sh->_closing) return;
                sh->_onCancel = nil;
                [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
                NSInteger idx = sender.tag;
                [sh closeThen:^{ if (pick) pick(idx); }];
            });
            [body addArrangedSubview:row];
        }];
    }];
    [sheet presentFrom:host];
}

// ---- confirm ----

+ (void)showConfirmFrom:(UIViewController *)host title:(NSString *)title message:(NSString *)message
           confirmTitle:(NSString *)confirmTitle cancelTitle:(NSString *)cancelTitle onConfirm:(void (^)(void))onConfirm {
    void (^yes)(void) = [onConfirm copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:message fill:^(CLDSheet *s, UIStackView *body) {
        __weak CLDSheet *ws = s;
        UIButton *ok = CLDPrimaryButton(confirmTitle);
        CLDOn(ok, UIControlEventTouchUpInside, ^(__unused id sender) {
            CLDSheet *sh = ws;
            if (!sh || sh->_closing) return;
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
            [sh closeThen:yes];
        });
        UIButton *no = CLDSecondaryButton(cancelTitle);
        CLDOn(no, UIControlEventTouchUpInside, ^(__unused id sender) {
            CLDSheet *sh = ws;
            if (!sh || sh->_closing) return;
            [sh closeThen:nil];
        });
        UIStackView *pair = [[UIStackView alloc] initWithArrangedSubviews:@[ok, no]];
        pair.axis = UILayoutConstraintAxisVertical;
        pair.spacing = 10;
        s->_footer = pair;
    }];
    [sheet presentFrom:host];
}

+ (void)showPhotoPickerFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                  thumbURLs:(NSArray<NSString *> *)thumbURLs doneTitle:(NSString *)doneTitle
                     onDone:(void (^)(NSIndexSet *))onDone {
    void (^done)(NSIndexSet *) = [onDone copy];
    NSMutableIndexSet *picked = [NSMutableIndexSet indexSet];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:subtitle fill:^(CLDSheet *s, UIStackView *body) {
        __weak CLDSheet *ws = s;
        // Tiles and buttons are held weakly by the blocks (each control keeps its own blocks).
        NSHashTable<CLDPhotoTile *> *tiles = [NSHashTable weakObjectsHashTable];
        NSUInteger total = thumbURLs.count;
        UIButton *go = CLDPrimaryButton(doneTitle);
        UIButton *all = CLDSecondaryButton(CLDL(@"Выбрать все"));
        __weak UIButton *wgo = go, *wall = all;
        void (^refresh)(void) = ^{
            NSUInteger n = picked.count;
            [wgo setTitle:n ? [NSString stringWithFormat:@"%@ (%lu)", doneTitle, (unsigned long)n] : doneTitle forState:UIControlStateNormal];
            wgo.enabled = n > 0;
            [wall setTitle:n == total && n ? CLDL(@"Снять все") : CLDL(@"Выбрать все") forState:UIControlStateNormal];
        };
        const NSUInteger cols = 3;
        for (NSUInteger row = 0; row * cols < thumbURLs.count; row++) {
            UIStackView *line = [UIStackView new];
            line.axis = UILayoutConstraintAxisHorizontal;
            line.spacing = 8;
            line.distribution = UIStackViewDistributionFillEqually;
            line.alignment = UIStackViewAlignmentTop;
            for (NSUInteger c = 0; c < cols; c++) {
                NSUInteger i = row * cols + c;
                if (i >= thumbURLs.count) { [line addArrangedSubview:[UIView new]]; continue; }
                CLDPhotoTile *tile = [[CLDPhotoTile alloc] initWithNumber:i + 1];
                tile.tag = (NSInteger)i;
                CLDLoadThumb(thumbURLs[i], tile.image);
                CLDOn(tile, UIControlEventTouchUpInside, ^(CLDPhotoTile *sender) {
                    BOOL on = !sender.picked;
                    [sender applyPicked:on animated:YES];
                    if (on) [picked addIndex:(NSUInteger)sender.tag]; else [picked removeIndex:(NSUInteger)sender.tag];
                    [[UISelectionFeedbackGenerator new] selectionChanged];
                    refresh();
                });
                [tiles addObject:tile];
                [line addArrangedSubview:tile];
            }
            [body addArrangedSubview:line];
        }
        CLDOn(all, UIControlEventTouchUpInside, ^(id sender) {
            BOOL on = picked.count != total;
            [picked removeAllIndexes];
            for (CLDPhotoTile *tile in tiles.allObjects) {
                [tile applyPicked:on animated:YES];
                if (on) [picked addIndex:(NSUInteger)tile.tag];
            }
            [[UISelectionFeedbackGenerator new] selectionChanged];
            refresh();
        });
        CLDOn(go, UIControlEventTouchUpInside, ^(__unused id sender) {
            CLDSheet *sh = ws;
            if (!sh || sh->_closing || !picked.count) return;
            NSIndexSet *chosen = [picked copy];
            [sh closeThen:^{ if (done) done(chosen); }];
        });
        UIStackView *pair = [[UIStackView alloc] initWithArrangedSubviews:@[all, go]];
        pair.axis = UILayoutConstraintAxisHorizontal;
        pair.spacing = 10;
        pair.distribution = UIStackViewDistributionFillEqually;
        refresh();
        s->_footer = pair;
    }];
    [sheet presentFrom:host];
}

@end
