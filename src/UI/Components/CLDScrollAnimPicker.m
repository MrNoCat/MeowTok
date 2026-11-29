// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.10 (owner: «интерактивный выбор анимации листания, а не скучный список»): a small live feed. Its pages turn with
// exactly the transforms CLDScrollAnim.x gives TikTok's feed (flat / stack / cube); it can be swiped with a finger, and
// a choice turns one page by itself so the effect is seen at once. «Готово» keeps the choice.
#import <UIKit/UIKit.h>
#import "CLDTheme.h"
#import "CLDLoc.h"

@interface CLDScrollAnimPicker : UIViewController <UIScrollViewDelegate>
+ (void)showFrom:(UIViewController *)host selected:(NSInteger)mode onPick:(void (^)(NSInteger mode))onPick;
@end

@implementation CLDScrollAnimPicker {
    NSInteger _mode;
    void (^_onPick)(NSInteger);
    UIScrollView *_feed;
    UIView *_phone;
    NSMutableArray<UIView *> *_pages;
    NSMutableArray<UIView *> *_shades;
    NSMutableArray<UIButton *> *_chips;
    UILabel *_caption;
}

+ (void)showFrom:(UIViewController *)host selected:(NSInteger)mode onPick:(void (^)(NSInteger))onPick {
    if (!host) return;
    CLDScrollAnimPicker *p = [CLDScrollAnimPicker new];
    p->_mode = mode >= 0 && mode <= 2 ? mode : 0;
    p->_onPick = [onPick copy];
    p.modalPresentationStyle = UIModalPresentationPageSheet;
    [host presentViewController:p animated:YES completion:nil];
}

static NSArray<NSString *> *CLDModeNames(void) { return @[CLDL(@"Обычная"), CLDL(@"Стопка"), CLDL(@"Куб")]; }
static NSArray<NSString *> *CLDModeHints(void) {
    return @[CLDL(@"Видео сменяют друг друга как обычно"), CLDL(@"Следующее видео ложится сверху, прошлое уходит вглубь"),
             CLDL(@"Видео поворачиваются гранями куба")];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Анимация листания");
    title.font = [t displayFontOfSize:22 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    title.textAlignment = NSTextAlignmentCenter;
    title.tag = 1;
    [self.view addSubview:title];
    UILabel *hint = [UILabel new];
    hint.text = CLDL(@"Полистай пальцем, чтобы посмотреть");
    hint.font = [t bodyFontOfSize:14 weight:UIFontWeightRegular];
    hint.textColor = t.textMuted;
    hint.textAlignment = NSTextAlignmentCenter;
    hint.tag = 2;
    [self.view addSubview:hint];

    _phone = [UIView new];
    _phone.backgroundColor = UIColor.blackColor;
    _phone.layer.cornerRadius = 30;
    _phone.layer.cornerCurve = kCACornerCurveContinuous;
    _phone.clipsToBounds = YES;
    _phone.layer.borderWidth = 3;
    _phone.layer.borderColor = [t.textMuted colorWithAlphaComponent:0.35].CGColor;
    [self.view addSubview:_phone];
    _feed = [UIScrollView new];
    _feed.pagingEnabled = YES;
    _feed.showsVerticalScrollIndicator = NO;
    _feed.delegate = self;
    _feed.clipsToBounds = NO;   // the cube's faces and the sinking page stay visible inside the phone
    [_phone addSubview:_feed];
    _pages = [NSMutableArray array];
    _shades = [NSMutableArray array];
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [t.accentBright getHue:&h saturation:&s brightness:&b alpha:&a];
    NSArray *glyphs = @[@"play.fill", @"music.note", @"heart.fill", @"sparkles", @"camera.fill"];
    for (NSInteger i = 0; i < 5; i++) {
        UIView *pg = [UIView new];
        CAGradientLayer *g = [CAGradientLayer layer];
        CGFloat hh = fmod(h + i * 0.09, 1.0);
        g.colors = @[(id)[UIColor colorWithHue:hh saturation:MAX(0.35, s) brightness:0.75 alpha:1].CGColor,
                     (id)[UIColor colorWithHue:fmod(hh + 0.05, 1.0) saturation:MAX(0.45, s) brightness:0.32 alpha:1].CGColor];
        g.startPoint = CGPointMake(0, 0); g.endPoint = CGPointMake(1, 1);
        g.name = @"bg";
        [pg.layer addSublayer:g];
        UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:glyphs[i]
                                                                   withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:34 weight:UIImageSymbolWeightSemibold]]];
        ic.tintColor = [UIColor colorWithWhite:1 alpha:0.9];
        ic.tag = 7;
        [pg addSubview:ic];
        UIView *shade = [UIView new];
        shade.backgroundColor = UIColor.blackColor;
        shade.alpha = 0;
        shade.userInteractionEnabled = NO;
        [pg addSubview:shade];
        [_feed addSubview:pg];
        [_pages addObject:pg];
        [_shades addObject:shade];
    }
    _chips = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *c = [UIButton buttonWithType:UIButtonTypeSystem];
        [c setTitle:CLDModeNames()[i] forState:UIControlStateNormal];
        c.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
        c.layer.cornerCurve = kCACornerCurveContinuous;
        c.tag = i;
        [c addTarget:self action:@selector(chip:) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:c];
        [_chips addObject:c];
    }
    _caption = [UILabel new];
    _caption.font = [t bodyFontOfSize:14 weight:UIFontWeightRegular];
    _caption.textColor = t.textMuted;
    _caption.textAlignment = NSTextAlignmentCenter;
    _caption.numberOfLines = 2;
    [self.view addSubview:_caption];
    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    [done setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    done.titleLabel.font = [t bodyFontOfSize:17 weight:UIFontWeightSemibold];
    done.backgroundColor = t.controlOn ?: t.accentBright;
    [done setTitleColor:t.controlOnFg ?: UIColor.whiteColor forState:UIControlStateNormal];
    done.layer.cornerCurve = kCACornerCurveContinuous;
    done.tag = 99;
    [done addTarget:self action:@selector(done) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:done];
    [self refreshChips];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat W = b.size.width, top = self.view.safeAreaInsets.top + 22, bottom = self.view.safeAreaInsets.bottom;
    [self.view viewWithTag:1].frame = CGRectMake(16, top, W - 32, 28);
    [self.view viewWithTag:2].frame = CGRectMake(16, top + 32, W - 32, 20);
    UIView *done = [self.view viewWithTag:99];
    done.frame = CGRectMake(16, b.size.height - bottom - 16 - 52, W - 32, 52);
    done.layer.cornerRadius = 26;
    CGFloat chipsY = CGRectGetMinY(done.frame) - 16 - 40 - 44;
    _caption.frame = CGRectMake(16, chipsY + 48, W - 32, 40);
    CGFloat gap = 8, cw = floor((W - 32 - gap * 2) / 3);
    for (NSUInteger i = 0; i < _chips.count; i++) {
        _chips[i].frame = CGRectMake(16 + i * (cw + gap), chipsY, cw, 40);
        _chips[i].layer.cornerRadius = 20;
    }
    CGFloat avail = chipsY - 16 - (top + 64);
    CGFloat ph = MAX(160, MIN(avail, 360)), pw = round(ph * 0.5);
    _phone.frame = CGRectMake(round((W - pw) / 2), top + 64 + MAX(0, (avail - ph) / 2), pw, ph);
    _feed.frame = _phone.bounds;
    CGSize ps = _phone.bounds.size;
    if (!CGSizeEqualToSize(_feed.contentSize, CGSizeMake(ps.width, ps.height * _pages.count))) {
        _feed.contentSize = CGSizeMake(ps.width, ps.height * _pages.count);
        for (NSUInteger i = 0; i < _pages.count; i++) {
            UIView *pg = _pages[i];
            pg.layer.transform = CATransform3DIdentity;
            pg.frame = CGRectMake(0, i * ps.height, ps.width, ps.height);
            for (CALayer *l in pg.layer.sublayers) if ([l.name isEqualToString:@"bg"]) l.frame = pg.bounds;
            [pg viewWithTag:7].center = CGPointMake(ps.width / 2, ps.height / 2);
            _shades[i].frame = pg.bounds;
        }
    }
    [self apply];
}

// The same page transforms as the feed (CLDScrollAnim.x).
- (void)apply {
    CGFloat H = _feed.bounds.size.height;
    if (H < 50) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSUInteger i = 0; i < _pages.count; i++) {
        UIView *pg = _pages[i];
        UIView *shade = _shades[i];
        CGFloat p = (i * H - _feed.contentOffset.y) / H;
        pg.layer.transform = CATransform3DIdentity;
        pg.layer.zPosition = 0;
        shade.alpha = 0;
        if (_mode == 0 || fabs(p) < 0.001 || fabs(p) >= 1) continue;
        if (_mode == 1) {
            if (p < 0) {
                CGFloat k = -p;
                CATransform3D t = CATransform3DMakeTranslation(0, k * H, 0);
                pg.layer.transform = CATransform3DScale(t, 1 - 0.08 * k, 1 - 0.08 * k, 1);
                pg.layer.zPosition = -1;
                shade.alpha = 0.55 * k;
            } else pg.layer.zPosition = 1;
        } else {
            CGFloat pivot = p < 0 ? H / 2 : -H / 2;
            CATransform3D t = CATransform3DIdentity;
            t.m34 = -1.0 / (H * 2.2);
            t = CATransform3DTranslate(t, 0, pivot, 0);
            t = CATransform3DRotate(t, -p * M_PI_2, 1, 0, 0);
            pg.layer.transform = CATransform3DTranslate(t, 0, -pivot, 0);
            shade.alpha = 0.6 * fabs(p);
        }
    }
    [CATransaction commit];
}

- (void)scrollViewDidScroll:(UIScrollView *)sv { [self apply]; }

- (void)refreshChips {
    CLDTheme *t = CLDTheme.shared;
    for (UIButton *c in _chips) {
        BOOL on = c.tag == _mode;
        c.backgroundColor = on ? (t.controlOn ?: t.accentBright) : t.surface2;
        [c setTitleColor:on ? (t.controlOnFg ?: UIColor.whiteColor) : t.textPrimary forState:UIControlStateNormal];
    }
    _caption.text = CLDModeHints()[(NSUInteger)_mode];
}

- (void)chip:(UIButton *)c {
    if (c.tag == _mode) return;
    _mode = c.tag;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self refreshChips];
    [self apply];
    // Turn one page by itself, so the effect is seen without a swipe.
    CGFloat H = _feed.bounds.size.height;
    if (H < 50) return;
    NSInteger page = (NSInteger)round(_feed.contentOffset.y / H);
    NSInteger next = page + 1 < (NSInteger)_pages.count ? page + 1 : page - 1;
    [_feed setContentOffset:CGPointMake(0, next * H) animated:YES];
}

- (void)done {
    if (_onPick) _onPick(_mode);
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

void CLDShowScrollAnimPicker(UIViewController *host, NSInteger mode, void (^onPick)(NSInteger)) {
    [CLDScrollAnimPicker showFrom:host selected:mode onPick:onPick];
}
