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
    UIWindow *key = nil, *fallback = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        BOOL active = (s.activationState == UISceneActivationStateForegroundActive);
        for (UIWindow *w in ((UIWindowScene *)s).windows) {
            if (w.isKeyWindow && active) { key = w; break; }
            if (!fallback && !w.hidden && w.rootViewController) fallback = w;
        }
        if (key) break;
    }
    if (!key) key = fallback;
    UIViewController *root = key.rootViewController;
    if (!root) return;
    // Walk the entire presentation chain so opening a modal over Settings cannot stack a second Settings VC.
    UIViewController *top = root;
    for (UIViewController *c = root; c; c = c.presentedViewController) {
        if ([c isKindOfClass:CLDSettingsViewController.class]) return;
        if ([c isKindOfClass:UINavigationController.class]) {
            for (UIViewController *v in ((UINavigationController *)c).viewControllers) {
                if ([v isKindOfClass:CLDSettingsViewController.class]) return;
            }
        }
        top = c;
    }
    if (top.isBeingPresented || top.isBeingDismissed) return;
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
    AWESettingSectionModel *section = [[%c(AWESettingSectionModel) alloc] init];
    if (!item || !section) return nil;
    item.identifier  = @"claudetok.mod";
    item.title       = CLDL(@"Настройки мода");
    item.detail      = @"meowtok";
    item.type        = 0;
    item.cellType    = 26;          // disclosure row — VERIFY on-device
    item.isEnable    = YES;
    item.cellTappedBlock = ^{ CLDPresentModSettings(); };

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

        AWESettingSectionModel *entry = CLDEntrySection();
        if (!entry) return;
        NSMutableArray *sections = current ? [current mutableCopy] : [NSMutableArray array];
        [sections insertObject:entry atIndex:0];
        vm.sectionDataArray = sections;
        [self.tableView reloadData];
        CLDLog(@"mod entry injected into %@", NSStringFromClass(self.class));
    } @catch (NSException *e) {
        CLDLog(@"entry injection failed: %@", e.reason);
    }
}

%end

// ---- Main settings page: native-style row above the first section ----

static char kCLDInsetKey;                    // inset.top we last applied
static char kCLDBaseInsetKey;                // TikTok's own inset.top under ours
static char kCLDRowObjKey;                   // associated CLDEntryRow on collectionView
static const CGFloat kCLDRowH = 52, kCLDRowGap = 10;
static char kCLDSectionKey;   // on the list: the section our row stands above
static char kCLDFallbackKey;  // on the list: the list ignored the room, the row is put on top

@interface CLDEntryRow : UIControl
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UIImageView *icon, *chev;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, assign) BOOL lookCopied;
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
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self applyAccent]; });
        return;
    }
    NSString *t = CLDL(@"Настройки MeowTok");
    if (![_title.text isEqualToString:t]) {
        _title.text = t;
        self.accessibilityLabel = t;
    }
    UIColor *acc = CLDTheme.shared.accentBright;
    _icon.tintColor = acc;
    _chev.tintColor = [acc colorWithAlphaComponent:0.85];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self applyAccent];
}
// TikTok's first row: its card (TUXCellContentView) and its words (TUXLabel), as samples.
- (void)copyLookFrom:(UIView *)cell {
    UIView *content = nil;
    UILabel *label = nil;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:cell];
    for (int n = 0; q.count && n < 80; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (!content && [NSStringFromClass(v.class) containsString:@"CellContentView"]) content = v;
        if (!label && [v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) label = (UILabel *)v;
        if (content && label) break;
        [q addObjectsFromArray:v.subviews];
    }
    UIColor *bg = [content.backgroundColor resolvedColorWithTraitCollection:self.traitCollection];
    CGFloat bgA = 0;
    BOOL hasBg = bg && (([bg getRed:NULL green:NULL blue:NULL alpha:&bgA] && bgA > 0.05) ||
                        ([bg getWhite:NULL alpha:&bgA] && bgA > 0.05));
    _card.backgroundColor = hasBg ? content.backgroundColor : UIColor.secondarySystemBackgroundColor;
    CGFloat r = content.layer.cornerRadius;
    _card.layer.cornerRadius = r > 1 ? r : 12;
    if (label) { _title.font = label.font; _title.textColor = label.textColor; }
    else { _title.font = [UIFont systemFontOfSize:16]; _title.textColor = UIColor.labelColor; }
    _lookCopied = YES;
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

static BOOL gInAttachSettingsRow = NO;
static void CLDAttachSettingsRow(UIViewController *vc, BOOL forceLook) {
    if (gInAttachSettingsRow || !vc || ![vc respondsToSelector:@selector(collectionView)]) return;
    gInAttachSettingsRow = YES;
    @try {
        UICollectionView *cv = [(id)vc collectionView];
        if (![cv isKindOfClass:UICollectionView.class] || cv.bounds.size.width < 10) return;
        CLDEntryRow *row = objc_getAssociatedObject(cv, &kCLDRowObjKey);
        BOOL fresh = row == nil;
        if (fresh) {
            row = [CLDEntryRow new];
            objc_setAssociatedObject(cv, &kCLDRowObjKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [cv addSubview:row];
        }
        if (row.superview != cv) [cv addSubview:row];
        // Anchor strictly to the VERY FIRST item (first non-empty section, item 0) using layout attributes
        // (NOT cv.visibleCells!), so scrolling down never drags the row onto item 1/2 («Предпочитаемый контент»).
        NSIndexPath *firstIP = nil;
        NSInteger nSec = cv.numberOfSections;
        for (NSInteger s = 0; s < nSec; s++) {
            if ([cv numberOfItemsInSection:s] > 0) { firstIP = [NSIndexPath indexPathForItem:0 inSection:s]; break; }
        }
        UICollectionViewLayoutAttributes *firstAttr = firstIP ? [cv layoutAttributesForItemAtIndexPath:firstIP] : nil;
        if (!firstIP || !firstAttr || CGRectIsEmpty(firstAttr.frame)) {
            // Collection view has not laid out sections yet — wait rather than prematurely inflating contentInset.top.
            row.hidden = YES;
            return;
        }
        row.hidden = NO;
        row.alpha = 1;
        // Only copy cell look on first attach or explicit trait change (avoids 80-node BFS on every scroll/layout pass).
        if (forceLook || !row.lookCopied) {
            Class rowCls = NSClassFromString(@"TTKSettingsCollectionViewCell");
            for (UICollectionViewCell *c in cv.visibleCells) {
                if ((!rowCls || [c isKindOfClass:rowCls]) && !c.hidden) { [row copyLookFrom:c]; break; }
            }
        }
        BOOL fallback = objc_getAssociatedObject(cv, &kCLDFallbackKey) != nil;
        if (!fallback) {
            NSNumber *had = objc_getAssociatedObject(cv, &kCLDSectionKey);
            if (!had || had.integerValue != firstIP.section) {
                objc_setAssociatedObject(cv, &kCLDSectionKey, @(firstIP.section), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [cv.collectionViewLayout invalidateLayout];
                CLDLog(@"settings row: room above section %ld", (long)firstIP.section);
                __weak UIViewController *wvc = vc;
                dispatch_async(dispatch_get_main_queue(), ^{ CLDAttachSettingsRow(wvc, NO); });
                return;
            }
            CGFloat firstY = CGRectGetMinY(firstAttr.frame);
            CGFloat top = firstY - kCLDRowGap - kCLDRowH;
            BOOL clear = (top >= -2);
            if (clear) {
                for (UIView *v in cv.subviews) {
                    if (v == row || v.hidden || v.alpha < 0.01 || ![v isKindOfClass:UICollectionViewCell.class]) continue;
                    CGRect f = v.frame;
                    if (CGRectGetMaxY(f) > top + 2 && CGRectGetMinY(f) < firstY - 2) { clear = NO; break; }
                }
            }
            if (!clear) {
                objc_setAssociatedObject(cv, &kCLDFallbackKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [cv.collectionViewLayout invalidateLayout];
                CLDLog(@"settings row: no clear room above (0,0), falling back to top inset");
                __weak UIViewController *wvc = vc;
                dispatch_async(dispatch_get_main_queue(), ^{ CLDAttachSettingsRow(wvc, NO); });
                return;
            }
            CGRect target = CGRectMake(0, top, cv.bounds.size.width, kCLDRowH);
            if (!CGRectEqualToRect(row.frame, target)) row.frame = target;
            if (cv.subviews.lastObject != row) [cv bringSubviewToFront:row];
            return;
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
            CGFloat prevOffsetY = cv.contentOffset.y;
            CGFloat prevTop = cv.adjustedContentInset.top;
            inset.top = need;
            cv.contentInset = inset;
            objc_setAssociatedObject(cv, &kCLDInsetKey, @(need), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(cv, &kCLDBaseInsetKey, @(base), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!applied && prevOffsetY <= -prevTop + 8) {
                cv.contentOffset = CGPointMake(0, -cv.adjustedContentInset.top);
            }
        }
        CGRect target = CGRectMake(0, top - kCLDRowH - kCLDRowGap, cv.bounds.size.width, kCLDRowH);
        if (!CGRectEqualToRect(row.frame, target)) row.frame = target;
        if (cv.subviews.lastObject != row) [cv bringSubviewToFront:row];
    } @catch (NSException *e) {
        CLDLog(@"settings row failed: %@", e.reason);
    } @finally {
        gInAttachSettingsRow = NO;
    }
}

%hook TTKSettingsViewController

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    UIViewController *vc = (UIViewController *)self;
    if (!previous || previous.userInterfaceStyle == vc.traitCollection.userInterfaceStyle) return;
    __weak UIViewController *wvc = vc;
    dispatch_async(dispatch_get_main_queue(), ^{ CLDAttachSettingsRow(wvc, YES); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDAttachSettingsRow(wvc, YES);
    });
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    __weak UIViewController *wvc = (UIViewController *)self;
    CLDAttachSettingsRow(wvc, NO);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.06 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDAttachSettingsRow(wvc, NO);
    });
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    __weak UIViewController *wvc = (UIViewController *)self;
    CLDAttachSettingsRow(wvc, NO);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDAttachSettingsRow(wvc, NO);
    });
}

- (void)viewDidLayoutSubviews {
    %orig;
    CLDAttachSettingsRow((UIViewController *)self, NO);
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
static __weak UIWindow *gTapWindow;
static NSInteger gTapFingers;
static BOOL gTapActive, gTapValid;

// Owner 0.37: typing with two thumbs opened the menu — quick alternating key presses look
// like two-finger taps. While the keyboard is up (or in its windows) the gesture is not read.
static BOOL gKeyboardUp;
static void CLDWatchKeyboard(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIKeyboardWillShowNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) {
            gKeyboardUp = YES; gTapActive = NO; gTapWindow = nil; [gTapStarts removeAllObjects];
        }];
        [nc addObserverForName:UIKeyboardDidHideNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) { gKeyboardUp = NO; }];
        [nc addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) {
            gTapActive = NO; gTapWindow = nil; gLastTapAt = 0; [gTapStarts removeAllObjects];
        }];
    });
}

static void CLDTrackTwoFinger(UIEvent *event, UIWindow *w) {
    if (event.type != UIEventTypeTouches) return;
    CLDWatchKeyboard();
    if (gKeyboardUp) { gTapActive = NO; gTapWindow = nil; gLastTapAt = 0; [gTapStarts removeAllObjects]; return; }
    static Class kbWin1, kbWin2;
    static dispatch_once_t kbOnce;
    dispatch_once(&kbOnce, ^{
        kbWin1 = NSClassFromString(@"UIRemoteKeyboardWindow");
        kbWin2 = NSClassFromString(@"UITextEffectsWindow");
    });
    if ((kbWin1 && [w isKindOfClass:kbWin1]) || (kbWin2 && [w isKindOfClass:kbWin2])) { gTapActive = NO; gTapWindow = nil; gLastTapAt = 0; return; }
    NSSet<UITouch *> *all = [event touchesForWindow:w];
    if (!all.count) return;
    NSTimeInterval now = event.timestamp;
    if (gTapActive && (w != gTapWindow || now - gTapDownAt > 1.5)) {
        gTapActive = NO; gTapWindow = nil; [gTapStarts removeAllObjects];
    }
    // 0.68 (owner: «убери всё, что может мешать проводнику»): while Files / share is on screen the
    // touches are not looked at at all (checked once, when a gesture starts).
    if (!gTapActive) {
        BOOL began = NO;
        for (UITouch *x in all) if (x.phase == UITouchPhaseBegan) { began = YES; break; }
        if (!began) return;   // trailing Ended/Moved between Tap 1 and Tap 2 must NOT clear gLastTapAt
        extern BOOL CLDSystemSheetUp(void);
        if (CLDSystemSheetUp()) { gLastTapAt = 0; return; }
    }
    if (!gTapStarts) gTapStarts = [NSMapTable weakToStrongObjectsMapTable];
    NSInteger down = 0;
    for (UITouch *x in all) {
        if (x.phase == UITouchPhaseBegan) {
            if (!gTapActive) {
                gTapActive = YES; gTapValid = YES; gTapWindow = w; gTapDownAt = now; gTapFingers = 0;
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
