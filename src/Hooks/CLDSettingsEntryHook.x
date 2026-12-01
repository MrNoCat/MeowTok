// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Mod settings entry points.
//
//  • Main "Settings and privacy" page (TTKSettingsViewController, modern
//    collection-view container): a Claudetok banner pinned above the first
//    section — the very first thing you see when settings open.
//  • Classic sub-pages (AWESettingBaseViewController): a "Claudetok" section
//    prepended to viewModel.sectionDataArray.
//  • Anywhere: two-finger tap opens the mod menu (replaces the old shake).
//
// VERIFY ON DEVICE: banner position (TikTok may reset contentInset on reload —
// re-applied every layout pass), classic cellType 26.
#import <objc/runtime.h>
#import "CLDLoc.h"
#import "Claudetok.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDTheme.h"
#import "CLDSurfaceView.h"
#import "CLDSettingsViewController.h"
#import "CLDDownloader.h"

BOOL CLDModDisabled(void);
void CLDVersionGateShow(void);

static void CLDPresentModSettings(void) {
    if (CLDModDisabled()) { CLDVersionGateShow(); return; }   // 2.1.1: a revoked version has no menu
    UIWindow *key = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) { if (w.isKeyWindow) { key = w; break; } }
        if (key) break;
    }
    UIViewController *top = key.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!top) return;
    if ([top isKindOfClass:UINavigationController.class] &&
        [((UINavigationController *)top).viewControllers.firstObject isKindOfClass:CLDSettingsViewController.class]) return; // already open
    CLDSettingsViewController *vc = [CLDSettingsViewController new];
    @try { vc.uiSnapshot = CLDUIDump(); } @catch (__unused NSException *e) {}
    // The video on screen behind the menu: downloadable from the menu even when TikTok
    // hides its own Share / Download buttons for it.
    if ([CLDSettings.shared boolForKey:@"feature.downloads"]) {
        UIView *hit = [key hitTest:CGPointMake(CGRectGetMidX(key.bounds), CGRectGetMidY(key.bounds)) withEvent:nil];
        @try { vc.contextAweme = [CLDDownloader findAwemeFromView:hit]; } @catch (__unused NSException *e) {}
    }
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationOverFullScreen;   // the menu animates itself in
    [top presentViewController:nav animated:NO completion:nil];
}

// ---- Classic sub-pages ----

static AWESettingSectionModel *CLDEntrySection(void) {
    AWESettingItemModel *item = [[%c(AWESettingItemModel) alloc] init];
    item.identifier  = @"claudetok.mod";
    item.title       = CLDL(@"Настройки мода");
    item.detail      = @"meowtok";
    item.type        = 0;
    item.cellType    = 26;          // disclosure row — VERIFY on-device
    item.isEnable    = YES;
    item.cellTappedBlock = ^{ CLDPresentModSettings(); };

    AWESettingSectionModel *section = [[%c(AWESettingSectionModel) alloc] init];
    section.type = 0;
    section.sectionHeaderTitle  = @"meowtok";
    section.sectionHeaderHeight = 40;
    section.itemArray = @[ item ];
    return section;
}

%hook AWESettingBaseViewController

- (void)viewDidLoad {
    %orig;
    @try {
        AWESettingBaseViewModel *vm = self.viewModel;
        if (!vm) return;

        NSArray *current = vm.sectionDataArray;
        for (AWESettingSectionModel *s in current) {
            if ([s respondsToSelector:@selector(sectionHeaderTitle)] &&
                [[s sectionHeaderTitle] isEqualToString:@"meowtok"]) {
                return; // already injected
            }
        }

        NSMutableArray *sections = current ? [current mutableCopy] : [NSMutableArray array];
        [sections insertObject:CLDEntrySection() atIndex:0];
        vm.sectionDataArray = sections;
        [self.tableView reloadData];
        CLDLog(@"mod entry injected into %@", NSStringFromClass(self.class));
    } @catch (NSException *e) {
        CLDLog(@"entry injection failed: %@", e.reason);
    }
}

%end

// ---- Main settings page: banner above the first section ----

static const NSInteger kCLDBannerTag = 0xC1D7;
__attribute__((unused)) static const CGFloat kCLDBannerH = 84;   // 2.1.6: the card of 2.0 again (68) + gaps
static char kCLDInsetKey;                    // inset.top we last applied
static char kCLDBaseInsetKey;                // TikTok's own inset.top under ours

@interface CLDEntryBanner : UIControl
@end

// 2.1.6 (owner: «верни старую кнопку меню мода в настройках, просто сделай её более с формами Material 3»; «плашка
// «меню мода» вверху настроек лагает, из-за чего цвет серый и непонятный»). The 2.0 card is back — the logo, «Настройки
// мода», a subtitle, a chevron — in Material 3 shapes: a large-radius card in a SOLID tonal colour of the accent (the
// blurred surface over TikTok's page was what came out grey and stuttered), the logo in the M3 «cookie» shape, the
// chevron in a tonal circle (an M3 icon button). It follows TikTok's own light / dark page.
#import "CLDShapes.h"
#import "CLDVersion.h"
@implementation CLDEntryBanner {
    UIView *_card, *_chevBG;
    UIImageView *_logo, *_chev;
    UILabel *_title, *_sub;
    CAShapeLayer *_logoMask;
}
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        CLDTheme *t = CLDTheme.shared;
        _card = [UIView new];
        _card.userInteractionEnabled = NO;
        _card.translatesAutoresizingMaskIntoConstraints = NO;
        _card.layer.cornerRadius = 24;   // M3 «large» shape
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_card];

        _logo = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"cld_logo"]];
        _logo.contentMode = UIViewContentModeScaleAspectFill;
        _logo.translatesAutoresizingMaskIntoConstraints = NO;
        _logoMask = [CAShapeLayer layer];
        _logo.layer.mask = _logoMask;

        _title = [UILabel new];
        _title.text = CLDL(@"Настройки мода");
        _title.font = [t displayFontOfSize:17 weight:UIFontWeightSemibold];
        _sub = [UILabel new];
        _sub.text = [NSString stringWithFormat:@"MeowTok %@", CLDVersionString()];
        _sub.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
        UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[_title, _sub]];
        texts.axis = UILayoutConstraintAxisVertical;
        texts.spacing = 2;
        texts.translatesAutoresizingMaskIntoConstraints = NO;

        _chevBG = [UIView new];
        _chevBG.translatesAutoresizingMaskIntoConstraints = NO;
        _chevBG.layer.cornerRadius = 18;
        _chev = [[UIImageView alloc] initWithImage:
            [UIImage systemImageNamed:@"chevron.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightBold]]];
        _chev.contentMode = UIViewContentModeCenter;
        _chev.translatesAutoresizingMaskIntoConstraints = NO;
        [_chevBG addSubview:_chev];
        for (UIView *v in @[_logo, texts, _chevBG]) [_card addSubview:v];

        [NSLayoutConstraint activateConstraints:@[
            [_card.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [_card.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            [_card.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
            [_card.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8],
            [_logo.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:12],
            [_logo.centerYAnchor constraintEqualToAnchor:_card.centerYAnchor],
            [_logo.widthAnchor constraintEqualToConstant:44],
            [_logo.heightAnchor constraintEqualToConstant:44],
            [texts.leadingAnchor constraintEqualToAnchor:_logo.trailingAnchor constant:14],
            [texts.centerYAnchor constraintEqualToAnchor:_card.centerYAnchor],
            [texts.trailingAnchor constraintLessThanOrEqualToAnchor:_chevBG.leadingAnchor constant:-10],
            [_chevBG.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-14],
            [_chevBG.centerYAnchor constraintEqualToAnchor:_card.centerYAnchor],
            [_chevBG.widthAnchor constraintEqualToConstant:36],
            [_chevBG.heightAnchor constraintEqualToConstant:36],
            [_chev.centerXAnchor constraintEqualToAnchor:_chevBG.centerXAnchor constant:1],
            [_chev.centerYAnchor constraintEqualToAnchor:_chevBG.centerYAnchor],
        ]];
        [self addTarget:self action:@selector(cldTap) forControlEvents:UIControlEventTouchUpInside];
        self.accessibilityLabel = CLDL(@"Настройки мода");
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.isAccessibilityElement = YES;
        [self applyColors];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    // 2.1.8 (owner: «иногда аватарка мода на половину формы на обложке меню мода в настройках»): the mask was cut to the
    // logo's bounds before its own card had laid it out (a size of the moment, often half). The logo is always 44 pt.
    CGRect b = CGRectMake(0, 0, 44, 44);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _logoMask.frame = b;
    _logoMask.path = [CLDShapes avatarPathForShape:2 inRect:b].CGPath;
    [CATransaction commit];
}
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev];
    [self applyColors];
}
// Tonal colours of the accent's hue on TikTok's page: a container tone the text reads on in either theme.
- (void)applyColors {
    BOOL light = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [CLDTheme.shared.accentBright getHue:&h saturation:&s brightness:&b alpha:&a];
    if (s < 0.08) s = 0;   // a grey accent stays grey
    _card.backgroundColor = light ? [UIColor colorWithHue:h saturation:s * 0.22 brightness:0.95 alpha:1]
                                  : [UIColor colorWithHue:h saturation:s * 0.35 brightness:0.19 alpha:1];
    _title.textColor = light ? [UIColor colorWithWhite:0.08 alpha:1] : [UIColor colorWithWhite:0.97 alpha:1];
    _sub.textColor = light ? [UIColor colorWithWhite:0 alpha:0.55] : [UIColor colorWithWhite:1 alpha:0.6];
    _chevBG.backgroundColor = light ? [UIColor colorWithHue:h saturation:s * 0.45 brightness:0.86 alpha:1]
                                    : [UIColor colorWithHue:h saturation:s * 0.55 brightness:0.32 alpha:1];
    _chev.tintColor = light ? [UIColor colorWithHue:h saturation:MIN(1, s * 1.1) brightness:0.38 alpha:1]
                            : [UIColor colorWithHue:h saturation:s * 0.6 brightness:0.95 alpha:1];
    _logo.backgroundColor = _chevBG.backgroundColor;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:h ? 0.12 : 0.35 delay:0 usingSpringWithDamping:h ? 1 : 0.6 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_card.transform = h ? CGAffineTransformMakeScale(0.97, 0.97) : CGAffineTransformIdentity;
        self->_card.alpha = h ? 0.9 : 1;
    } completion:nil];
}
- (void)cldTap { CLDPresentModSettings(); }
@end

// 2.1.31 (owner: «переделай кнопку перехода в меню мода, она должна быть как системная, прямо сверху «Управление
// публикациями» или той, что самая верхняя; надпись «Настройки MeowTok», иконка — небольшое облачко»). The card is gone:
// a row of TikTok's own look stands right above TikTok's first group of rows — its fill, corners, height, text face and
// colours read off TikTok's first row, a small cloud where TikTok has its icon, a chevron at the end. Room is made by
// the list itself (that section's top inset, through IGListKit's adapter); if the list ignores it, the row goes above
// the topmost content with the inset of the old card.
static const NSInteger kCLDRowTag = 0xC1D8;
static const CGFloat kCLDRowH = 52, kCLDRowGap = 10;
static char kCLDSectionKey;   // on the list: the section our row stands above
static char kCLDFallbackKey;  // on the list: the list ignored the room, the row is put on top

@interface CLDEntryRow : UIControl
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UIImageView *icon, *chev;
@property (nonatomic, strong) UILabel *title;
@end
@implementation CLDEntryRow
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        _card = [UIView new];
        _card.userInteractionEnabled = NO;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_card];
        _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"pawprint.fill" withConfiguration:
                 [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium]]];
        _icon.contentMode = UIViewContentModeCenter;
        _title = [UILabel new];
        _title.text = CLDL(@"Настройки MeowTok");
        _chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:
                 [UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]]];
        _chev.contentMode = UIViewContentModeCenter;
        for (UIView *v in @[_icon, _title, _chev]) [_card addSubview:v];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = _title.text;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self addTarget:self action:@selector(cldTap) forControlEvents:UIControlEventTouchUpInside];
        [self applyAccent];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applyAccent) name:CLDSettingsDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applyAccent) name:@"CLDAdaptiveDidChangeNotification" object:nil];
    }
    return self;
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}
- (void)applyAccent {
    UIColor *acc = CLDTheme.shared.accentBright;
    _icon.tintColor = acc;
    _chev.tintColor = [acc colorWithAlphaComponent:0.85];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self applyAccent];
}
// TikTok's first row: its card (TUXCellContentView), its words (TUXLabel) and its icon, as samples.
- (void)copyLookFrom:(UIView *)cell {
    UIView *content = nil;
    UILabel *label = nil;
    UIImageView *img = nil, *disc = nil;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:cell];
    for (int n = 0; q.count && n < 80; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        NSString *cn = NSStringFromClass(v.class);
        if (!content && [cn containsString:@"CellContentView"]) content = v;
        if (!label && [v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) label = (UILabel *)v;
        if ([v isKindOfClass:UIImageView.class] && !v.hidden) {
            BOOL inDisc = [NSStringFromClass(v.superview.class) containsString:@"Disclosure"] || [NSStringFromClass(v.superview.superview.class) containsString:@"Disclosure"];
            if (inDisc && !disc) disc = (UIImageView *)v; else if (!inDisc && !img) img = (UIImageView *)v;
        }
        [q addObjectsFromArray:v.subviews];
    }
    CGFloat bgA = 0;
    BOOL hasBg = content.backgroundColor && [content.backgroundColor getRed:NULL green:NULL blue:NULL alpha:&bgA] && bgA > 0.05;
    if (!hasBg && content.backgroundColor) hasBg = [content.backgroundColor getWhite:NULL alpha:&bgA] && bgA > 0.05;
    _card.backgroundColor = hasBg ? content.backgroundColor : UIColor.secondarySystemBackgroundColor;
    CGFloat r = content.layer.cornerRadius;
    _card.layer.cornerRadius = r > 1 ? r : 12;
    if (label) { _title.font = label.font; _title.textColor = label.textColor; }
    else { _title.font = [UIFont systemFontOfSize:16]; _title.textColor = UIColor.labelColor; }
    [self applyAccent];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    _card.frame = CGRectMake(8, 0, W - 16, H);
    _icon.frame = CGRectMake(16, (H - 18) / 2, 18, 18);
    _chev.frame = CGRectMake(_card.bounds.size.width - 32, (H - 16) / 2, 16, 16);
    _title.frame = CGRectMake(42, 0, _card.bounds.size.width - 42 - 40, H);
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.15 animations:^{ self.card.alpha = h ? 0.6 : 1; }];
}
- (void)cldTap { CLDPresentModSettings(); }
@end

%hook IGListAdapter
- (UIEdgeInsets)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)layout insetForSectionAtIndex:(NSInteger)section {
    UIEdgeInsets in = %orig;
    NSNumber *s = objc_getAssociatedObject(cv, &kCLDSectionKey);
    if (s && s.integerValue == section && !objc_getAssociatedObject(cv, &kCLDFallbackKey)) in.top += kCLDRowH + kCLDRowGap;
    return in;
}
%end

static void CLDAttachSettingsRow(UIViewController *vc) {
    if (!vc || ![vc respondsToSelector:@selector(collectionView)]) return;
    @try {
        UICollectionView *cv = [(id)vc collectionView];
        if (![cv isKindOfClass:UICollectionView.class] || cv.bounds.size.width < 10) return;
        [[cv viewWithTag:kCLDBannerTag] removeFromSuperview];   // the old card
        CLDEntryRow *row = (CLDEntryRow *)[cv viewWithTag:kCLDRowTag];
        BOOL fresh = row == nil;
        if (fresh) { row = [CLDEntryRow new]; row.tag = kCLDRowTag; [cv addSubview:row]; }
        if (row.superview != cv) [cv addSubview:row];
        row.hidden = NO;
        row.alpha = 1;
        // Pick any visible TikTok settings cell ONLY for copying card/font/text colors.
        Class rowCls = NSClassFromString(@"TTKSettingsCollectionViewCell");
        UICollectionViewCell *sample = nil;
        for (UICollectionViewCell *c in cv.visibleCells) {
            if ((!rowCls || [c isKindOfClass:rowCls]) && !c.hidden) { sample = c; break; }
        }
        // Anchor strictly to the VERY FIRST item (first non-empty section, item 0) using layout attributes
        // (NOT cv.visibleCells!), so scrolling down never drags the row onto item 1/2 («Предпочитаемый контент»).
        NSIndexPath *firstIP = nil;
        NSInteger nSec = cv.numberOfSections;
        for (NSInteger s = 0; s < nSec; s++) {
            if ([cv numberOfItemsInSection:s] > 0) { firstIP = [NSIndexPath indexPathForItem:0 inSection:s]; break; }
        }
        UICollectionViewLayoutAttributes *firstAttr = firstIP ? [cv layoutAttributesForItemAtIndexPath:firstIP] : nil;
        BOOL fallback = objc_getAssociatedObject(cv, &kCLDFallbackKey) != nil;
        if (firstIP && firstAttr && !CGRectIsEmpty(firstAttr.frame) && !fallback) {
            NSNumber *had = objc_getAssociatedObject(cv, &kCLDSectionKey);
            if (!had || had.integerValue != firstIP.section) {
                objc_setAssociatedObject(cv, &kCLDSectionKey, @(firstIP.section), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [cv.collectionViewLayout invalidateLayout];
                CLDLog(@"settings row: room above section %ld", (long)firstIP.section);
                __weak UIViewController *wvc = vc;
                dispatch_async(dispatch_get_main_queue(), ^{ CLDAttachSettingsRow(wvc); });
                return;
            }
            CGFloat firstY = CGRectGetMinY(firstAttr.frame);
            CGFloat top = firstY - kCLDRowGap - kCLDRowH;
            BOOL clear = (top >= -2);
            if (clear) {
                for (UIView *v in cv.subviews) {
                    if (v == row || v.hidden || v.alpha < 0.01 || [v isKindOfClass:UIImageView.class]) continue;
                    if (![v isKindOfClass:UICollectionViewCell.class]) continue;
                    CGRect f = v.frame;
                    if (CGRectGetMaxY(f) > top + 2 && CGRectGetMinY(f) < firstY - 2) { clear = NO; break; }
                }
            }
            if (!clear) {
                objc_setAssociatedObject(cv, &kCLDFallbackKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [cv.collectionViewLayout invalidateLayout];
                CLDLog(@"settings row: no clear room above (0,0), falling back to top inset");
                __weak UIViewController *wvc = vc;
                dispatch_async(dispatch_get_main_queue(), ^{ CLDAttachSettingsRow(wvc); });
                return;
            } else {
                if (sample) [row copyLookFrom:sample];
                row.frame = CGRectMake(0, top, cv.bounds.size.width, kCLDRowH);
                [cv bringSubviewToFront:row];
                return;
            }
        }
        // Fallback: pinned cleanly above the entire collection view via contentInset.top (never overlaps any cell).
        UIEdgeInsets inset = cv.contentInset;
        NSNumber *applied = objc_getAssociatedObject(cv, &kCLDInsetKey);
        NSNumber *baseN = objc_getAssociatedObject(cv, &kCLDBaseInsetKey);
        CGFloat base = (applied && baseN && fabs(applied.doubleValue - inset.top) < 0.5) ? baseN.doubleValue : inset.top;
        CGFloat top = 0;
        for (UIView *v in cv.subviews) {
            if (v == row || v.hidden || v.alpha < 0.01 || v.bounds.size.height < 2) continue;
            if ([v isKindOfClass:UIImageView.class] || [NSStringFromClass(v.class) containsString:@"ScrollIndicator"]) continue;
            top = MIN(top, CGRectGetMinY(v.frame));
        }
        CGFloat need = base + kCLDRowH + kCLDRowGap * 2 - top;
        if (!applied || fabs(applied.doubleValue - need) > 0.5) {
            inset.top = need;
            cv.contentInset = inset;
            objc_setAssociatedObject(cv, &kCLDInsetKey, @(need), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(cv, &kCLDBaseInsetKey, @(base), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (fresh) cv.contentOffset = CGPointMake(0, -cv.adjustedContentInset.top);
        }
        if (sample) [row copyLookFrom:sample];
        row.frame = CGRectMake(0, top - kCLDRowH - kCLDRowGap, cv.bounds.size.width, kCLDRowH);
        [cv bringSubviewToFront:row];
    } @catch (NSException *e) {
        CLDLog(@"settings row failed: %@", e.reason);
    }
}

%hook TTKSettingsViewController

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    UIViewController *vc = (UIViewController *)self;
    if (!previous || previous.userInterfaceStyle == vc.traitCollection.userInterfaceStyle) return;
    __weak UIViewController *wvc = vc;
    dispatch_async(dispatch_get_main_queue(), ^{ CLDAttachSettingsRow(wvc); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDAttachSettingsRow(wvc);
    });
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    __weak UIViewController *wvc = (UIViewController *)self;
    CLDAttachSettingsRow(wvc);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.06 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDAttachSettingsRow(wvc);
    });
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    __weak UIViewController *wvc = (UIViewController *)self;
    CLDAttachSettingsRow(wvc);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDAttachSettingsRow(wvc);
    });
}

- (void)viewDidLayoutSubviews {
    %orig;
    CLDAttachSettingsRow((UIViewController *)self);
}

%end

// ---- Two-finger double tap anywhere ----
//
// Read straight from the window's event stream (-sendEvent:), not with a gesture
// recognizer: TikTok's own recognizers (feed pager, double-tap like, pinch) won the
// competition for two-finger touches, so a window-level recognizer never fired.
// A "tap" = exactly two fingers down within 0.15 s, lifted within 0.35 s, moved < 12 pt;
// two taps within 0.5 s open the menu. Touches still reach TikTok unchanged.
// 0.35: a tap was counted only when both fingers were lifted in the same event; lifted one
// after the other (the usual case) the last event held one finger and the tap was lost —
// "works now and then". The fingers are now counted over the whole gesture.
static NSTimeInterval gTapDownAt, gLastTapAt;
static NSMapTable<UITouch *, NSValue *> *gTapStarts;   // finger → where it went down
static NSInteger gTapFingers;
static BOOL gTapActive, gTapValid;

// Owner 0.37: typing with two thumbs opened the menu — quick alternating key presses look
// like two-finger taps. While the keyboard is up (or in its windows) the gesture is not read.
static BOOL gKeyboardUp;
static void CLDWatchKeyboard(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIKeyboardWillShowNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) { gKeyboardUp = YES; }];
        [nc addObserverForName:UIKeyboardDidHideNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) { gKeyboardUp = NO; }];
    });
}

static void CLDTrackTwoFinger(UIEvent *event, UIWindow *w) {
    if (event.type != UIEventTypeTouches) return;
    CLDWatchKeyboard();
    NSString *wc = NSStringFromClass(w.class);
    if (gKeyboardUp || [wc containsString:@"Keyboard"] || [wc containsString:@"TextEffects"]) { gTapActive = NO; gLastTapAt = 0; return; }
    NSSet<UITouch *> *all = [event touchesForWindow:w];
    if (!all.count) return;
    // 0.68 (owner: «убери всё, что может мешать проводнику»): while Files / share is on screen the
    // touches are not looked at at all (checked once, when a gesture starts).
    if (!gTapActive) {
        extern BOOL CLDSystemSheetUp(void);
        BOOL began = NO;
        for (UITouch *x in all) if (x.phase == UITouchPhaseBegan) { began = YES; break; }
        if (!began || CLDSystemSheetUp()) { gLastTapAt = 0; return; }
    }
    if (!gTapStarts) gTapStarts = [NSMapTable weakToStrongObjectsMapTable];
    NSTimeInterval now = event.timestamp;
    NSInteger down = 0;
    for (UITouch *x in all) {
        if (x.phase == UITouchPhaseBegan) {
            if (!gTapActive) {
                gTapActive = YES; gTapValid = YES; gTapDownAt = now; gTapFingers = 0;
                [gTapStarts removeAllObjects];
            } else if (now - gTapDownAt > 0.2) {
                gTapValid = NO;   // the second finger came too late: not a two-finger tap
            }
            if (![gTapStarts objectForKey:x]) {
                [gTapStarts setObject:[NSValue valueWithCGPoint:[x locationInView:w]] forKey:x];
                gTapFingers++;
            }
        }
        // A cancelled finger counts as lifted: TikTok's own recognizers (pinch, pager) cancel
        // touches in their views, which must not cost the tap.
        if (x.phase != UITouchPhaseEnded && x.phase != UITouchPhaseCancelled) down++;
        NSValue *start = [gTapStarts objectForKey:x];
        if (start) {
            CGPoint a = start.CGPointValue, p = [x locationInView:w];
            if (hypot(p.x - a.x, p.y - a.y) > 18) gTapValid = NO;   // a swipe / pinch, not a tap
        }
    }
    if (!gTapActive) return;
    if (gTapFingers > 2) gTapValid = NO;
    if (down > 0) return;
    // Every finger is up: the gesture is over.
    gTapActive = NO;
    [gTapStarts removeAllObjects];
    BOOL tap = gTapValid && gTapFingers == 2 && now - gTapDownAt < 0.5;
    if (!tap) { gLastTapAt = 0; return; }
    if (gLastTapAt > 0 && now - gLastTapAt < 0.6) {
        gLastTapAt = 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
            @try { CLDPresentModSettings(); } @catch (__unused NSException *e) {}
        });
    } else {
        gLastTapAt = now;
    }
}

%hook UIWindow
- (void)sendEvent:(UIEvent *)event {
    @try { CLDTrackTwoFinger(event, (UIWindow *)self); } @catch (__unused NSException *e) {}
    %orig;
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
