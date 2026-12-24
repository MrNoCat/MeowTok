// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Новый вид профиля», 2.1.10 (owner, photo 2 of 23.11; ТЗ 7.3): on top of the counters plate (CLDM3Hook.x) and the tab
// capsule (CLDProfileTabs.x):
//  - the bio, its link and TikTok's row of pills sit on one rounded tonal plate;
//  - TikTok's buttons under the counters («Изменить», «Поделиться», «Подписаться»…) become capsules, the first one a
//    stronger tone;
//  - the avatar's side can be chosen (profile.avatarSide: 0 as in TikTok, 1 left, 2 right). TikTok 47.8 builds the
//    side-avatar header from two views of TTKProfileHeaderViewComponent, `sideView` (the avatar) and `mainView` (name,
//    handle, counters); the two swap places, so the whole header is mirrored while the text inside keeps its own
//    alignment. A header without a side avatar (the classic one, avatar on top) stays as it is.
// And always, as a fix (owner's photo 4: the video grid ran up over the bio): when the grid's first row starts above the
// bottom of the profile header while the page is at its top, the grid's top inset is raised by the difference. If
// TikTok moves the header along with it (then the inset was not the cause), the change is taken back and not repeated.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"

BOOL CLDModDisabled(void);

static BOOL CLDLookOn(void) { return [CLDSettings.shared boolForKey:@"feature.m3Profile"]; }
static NSInteger CLDAvatarSide(void) {
    NSInteger s = [CLDSettings.shared integerForKey:@"profile.avatarSide"];
    return s >= 0 && s <= 2 ? s : 0;
}

static UIView *CLDCompView(id comp) {
    SEL g = NSSelectorFromString(@"getView");
    if (!comp || ![comp respondsToSelector:g]) return nil;
    id v = nil;
    @try { v = ((id (*)(id, SEL))objc_msgSend)(comp, g); } @catch (__unused NSException *e) { v = nil; }
    return [v isKindOfClass:UIView.class] ? v : nil;
}

#pragma mark - avatar side

// The header component's views, kept weakly on the header view so its own layout passes can re-apply the side.
@interface CLDHeaderParts : NSObject
@property (nonatomic, weak) id comp;
@end
@implementation CLDHeaderParts @end
static const void *kPartsKey = &kPartsKey;
// 2.1.14: the header's TikTok component, for CLDRecPlaque.x to ask TikTok to measure the header again.
id CLDProfileHeaderComponent(UIView *header) {
    CLDHeaderParts *p = header ? objc_getAssociatedObject(header, kPartsKey) : nil;
    return p.comp;
}

static const void *kSideSwappedKey = &kSideSwappedKey;
static NSHashTable<UIView *> *gProfileHeaders;

static void CLDApplySide(id comp) {
    UIView *side = CLDSafeKV(comp, @"sideView"), *main = CLDSafeKV(comp, @"mainView");
    if (![side isKindOfClass:UIView.class] || ![main isKindOfClass:UIView.class]) return;
    if (!side.superview || side.superview != main.superview || side.hidden) return;
    NSInteger want = CLDLookOn() ? CLDAvatarSide() : 0;
    if (want == 0) {
        if (objc_getAssociatedObject(side, kSideSwappedKey)) {
            objc_setAssociatedObject(side, kSideSwappedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [side.superview setNeedsLayout];
        }
        return;
    }
    CGRect s = side.frame, m = main.frame;
    if (s.size.width < 20 || m.size.width < 40) return;
    BOOL sideLeft = CGRectGetMinX(s) < CGRectGetMinX(m);
    if ((want == 1) == sideLeft) return;   // already there
    CGFloat L = MIN(CGRectGetMinX(s), CGRectGetMinX(m)), R = MAX(CGRectGetMaxX(s), CGRectGetMaxX(m));
    CGFloat gap = sideLeft ? CGRectGetMinX(m) - CGRectGetMaxX(s) : CGRectGetMinX(s) - CGRectGetMaxX(m);
    gap = MAX(0, gap);
    if (want == 1) { s.origin.x = L; m.origin.x = L + s.size.width + gap; }
    else           { m.origin.x = L; s.origin.x = R - s.size.width; }
    if (CGRectGetMaxX(m) > R + 0.5) m.origin.x = R - m.size.width;
    side.frame = s;
    main.frame = m;
    objc_setAssociatedObject(side, kSideSwappedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    static int logged;
    if (logged++ < 2) CLDLog(@"profile look: avatar moved to the %@", want == 1 ? @"left" : @"right");
}

#pragma mark - bio plate and capsule buttons

static const void *kBioPlateKey = &kBioPlateKey;
static const void *kBtnBgKey = &kBtnBgKey;

static BOOL CLDNeutral(UIColor *c, CGFloat *alphaOut) {
    if (!c) return NO;
    CGFloat h = 0, s = 0, b = 0, a = 0;
    if (![c getHue:&h saturation:&s brightness:&b alpha:&a]) {
        CGFloat w = 0;
        if (![c getWhite:&w alpha:&a]) return NO;
        s = 0;
    }
    if (alphaOut) *alphaOut = a;
    return a > 0.04 && s < 0.18;
}

// The view that paints a button's fill: the button itself, else a full-size child with a colour.
static UIView *CLDFillView(UIView *b) {
    if (b.backgroundColor && CGColorGetAlpha(b.backgroundColor.CGColor) > 0.04) return b;
    for (UIView *v in b.subviews) {
        if (fabs(v.bounds.size.width - b.bounds.size.width) > 2 || fabs(v.bounds.size.height - b.bounds.size.height) > 2) continue;
        if (v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.04) return v;
    }
    return nil;
}

static void CLDStyleButtons(UIView *container) {
    if (!container.window) return;
    NSMutableArray<UIView *> *buttons = [NSMutableArray array];
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:container];
    for (int n = 0; q.count && n < 200; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05) continue;
        CGSize sz = v.bounds.size;
        if (v != container && [v isKindOfClass:UIControl.class] && sz.height >= 26 && sz.height <= 54 && sz.width >= 36) { [buttons addObject:v]; continue; }
        [q addObjectsFromArray:v.subviews];
    }
    if (!buttons.count) return;
    [buttons sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat xa = [a convertRect:a.bounds toView:nil].origin.x, xb = [b convertRect:b.bounds toView:nil].origin.x;
        return xa < xb ? NSOrderedAscending : xa > xb ? NSOrderedDescending : NSOrderedSame;
    }];
    BOOL on = CLDLookOn();
    UIColor *acc = CLDTheme.shared.accentBright;
    BOOL first = YES;
    for (UIView *b in buttons) {
        UIView *fill = CLDFillView(b) ?: b;
        NSDictionary *saved = objc_getAssociatedObject(b, kBtnBgKey);
        if (!on) {
            if (saved) {
                UIView *savedFill = [saved[@"f"] isKindOfClass:UIView.class] ? saved[@"f"] : fill;
                savedFill.backgroundColor = saved[@"c"] == NSNull.null ? nil : saved[@"c"];
                b.layer.cornerRadius = [saved[@"r"] doubleValue];
                if (savedFill != b && saved[@"fr"]) savedFill.layer.cornerRadius = [saved[@"fr"] doubleValue];
                objc_setAssociatedObject(b, kBtnBgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            continue;
        }
        CGFloat h = b.bounds.size.height;
        UIColor *cur = fill.backgroundColor;
        UIColor *mine = first ? [acc colorWithAlphaComponent:0.34] : [acc colorWithAlphaComponent:0.16];
        if (!saved) {
            // Only TikTok's grey buttons are recoloured; a coloured one («Подписаться» in red) keeps its colour.
            // Store NSNull when fill == b to avoid a strong retain cycle (b -> saved -> b).
            BOOL neutral = CLDNeutral(cur, NULL) || !cur;
            saved = @{ @"c": cur ?: (id)NSNull.null, @"r": @(b.layer.cornerRadius), @"fr": @(fill.layer.cornerRadius), @"f": (fill == b ? (id)NSNull.null : fill), @"n": @(neutral), @"m": mine };
            objc_setAssociatedObject(b, kBtnBgKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (cur && ![cur isEqual:mine] && ![cur isEqual:saved[@"m"]]) {
            // TikTok changed the button's own colour since (followed <-> unfollowed): update saved colour & neutrality.
            BOOL neutral = CLDNeutral(cur, NULL);
            saved = @{ @"c": cur, @"r": saved[@"r"], @"fr": saved[@"fr"] ?: @(fill.layer.cornerRadius), @"f": (fill == b ? (id)NSNull.null : fill), @"n": @(neutral), @"m": mine };
            objc_setAssociatedObject(b, kBtnBgKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if ([saved[@"n"] boolValue] && ![mine isEqual:saved[@"m"]]) {
            NSMutableDictionary *upd = [saved mutableCopy];
            upd[@"m"] = mine;
            saved = upd;
            objc_setAssociatedObject(b, kBtnBgKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if ([saved[@"n"] boolValue] && ![cur isEqual:mine]) fill.backgroundColor = mine;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.layer.cornerRadius = h / 2;
        if (fill != b) { fill.layer.cornerCurve = kCACornerCurveContinuous; fill.layer.cornerRadius = h / 2; }
        first = NO;
    }
}

// 2.1.13 (owner: «новый вид профиля как у эталон, прям такой же»; the owner's dump: the card started 12 pt above the bio and
// covered the counters). One card holds the bio and TikTok's chip row under it: from the bio's first line (after the
// «Изменить» · «Поделиться» row on your own profile) to the chips' foot, 12 pt from the screen's edges, 14 pt of padding,
// 24 pt corners, and never above the header's top block.
static void CLDBioPlate(id comp, UIView *header) {
    UIView *plate = objc_getAssociatedObject(header, kBioPlateKey);
    if (!CLDLookOn() || !header.window) { plate.hidden = YES; return; }
    UIView *bio = CLDCompView(CLDSafeKV(comp, @"bioComponent"));
    UIView *adv = CLDCompView(CLDSafeKV(comp, @"advancedComponent"));
    // What the bio really shows: its visible content, not our buttons, not empty room.
    CGRect u = CGRectNull;
    for (UIView *part in @[bio ?: (UIView *)NSNull.null, adv ?: (UIView *)NSNull.null]) {
        if (![part isKindOfClass:UIView.class] || part.hidden || part.alpha < 0.05 || ![part isDescendantOfView:header]) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:part.subviews];
        for (int n = 0; q.count && n < 300; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v.hidden || v.alpha < 0.05 || [NSStringFromClass(v.class) isEqualToString:@"CLDOwnButton"]) continue;
            BOOL leaf = [v isKindOfClass:UILabel.class] || [v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UIControl.class]
                     || [NSStringFromClass(v.class) hasPrefix:@"TTT"];
            if (leaf && v.bounds.size.width > 4 && v.bounds.size.height > 4) { u = CGRectUnion(u, [v convertRect:v.bounds toView:header]); continue; }
            [q addObjectsFromArray:v.subviews];
        }
    }
    if (CGRectIsNull(u) || u.size.height < 12) { plate.hidden = YES; return; }
    CGFloat W = header.bounds.size.width;
    CGRect f = CGRectMake(12, CGRectGetMinY(u) - 14, W - 24, u.size.height + 28);
    // never over the block above it (name, counters, avatar — the header's first child)
    UIView *top = header.subviews.firstObject;
    for (UIView *s in header.subviews) if (!s.hidden && s != plate && s.bounds.size.height > 40) { top = s; break; }
    if (top && CGRectGetMaxY(top.frame) + 6 > CGRectGetMinY(f) && CGRectGetMinY(u) > CGRectGetMaxY(top.frame)) {
        CGFloat t = CGRectGetMaxY(top.frame) + 6;
        f.size.height -= t - f.origin.y; f.origin.y = t;
    }
    // 2.1.14 (owner's photo: the card ran over the row of profile tabs): it ends inside the header, above TikTok's tabs.
    CGFloat lowest = header.bounds.size.height - 4;
    if (CGRectGetMaxY(f) > lowest && lowest - f.origin.y > 24) f.size.height = lowest - f.origin.y;
    if (!plate) {
        plate = [UIView new];
        plate.userInteractionEnabled = NO;
        plate.layer.name = @"cld.bioPlate";
        plate.layer.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(header, kBioPlateKey, plate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *under = bio && [bio isDescendantOfView:header] ? bio : adv;
    while (under && under.superview != header) under = under.superview;
    if (plate.superview != header || (under && [header.subviews indexOfObject:plate] > [header.subviews indexOfObject:under])) {
        [plate removeFromSuperview];
        if (under) [header insertSubview:plate belowSubview:under]; else [header insertSubview:plate atIndex:0];
    }
    BOOL dark = header.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    for (UIView *u = header; u; u = u.superview) {
        UIColor *bg = u.backgroundColor;
        if (!bg) continue;
        CGFloat br = 0, bgc = 0, bb = 0, ba = 0;
        if ([bg getRed:&br green:&bgc blue:&bb alpha:&ba] && ba > 0.7) {
            dark = (0.299 * br + 0.587 * bgc + 0.114 * bb) < 0.5;
            break;
        }
    }
    if (fabs(plate.frame.origin.x - f.origin.x) >= 0.5 || fabs(plate.frame.origin.y - f.origin.y) >= 0.5
        || fabs(plate.frame.size.width - f.size.width) >= 0.5 || fabs(plate.frame.size.height - f.size.height) >= 0.5) {
        plate.frame = f;
    }
    plate.layer.cornerRadius = 24;
    // A Material 3 surface: crisp tonal card with subtle accent rim.
    UIColor *acc = CLDTheme.shared.accentBright;
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [acc getRed:&r green:&g blue:&b alpha:&a];
    plate.backgroundColor = dark ? [UIColor colorWithRed:0.12 + r * 0.06 green:0.12 + g * 0.06 blue:0.14 + b * 0.06 alpha:0.9]
                                 : [UIColor colorWithRed:0.92 + r * 0.05 green:0.92 + g * 0.05 blue:0.935 + b * 0.05 alpha:0.96];
    plate.layer.borderWidth = 0.5;
    plate.layer.borderColor = (dark ? [acc colorWithAlphaComponent:0.16] : [acc colorWithAlphaComponent:0.18]).CGColor;
    plate.hidden = NO;
}

static void CLDLookApply(id comp) {
    @try {
        CLDApplySide(comp);
        UIView *header = CLDCompView(comp);
        if (!header) return;
        if (!gProfileHeaders) gProfileHeaders = [NSHashTable weakObjectsHashTable];
        [gProfileHeaders addObject:header];
        CLDHeaderParts *p = objc_getAssociatedObject(header, kPartsKey);
        if (!p) { p = [CLDHeaderParts new]; objc_setAssociatedObject(header, kPartsKey, p, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        p.comp = comp;
        CLDBioPlate(comp, header);
        UIView *cta = CLDCompView(CLDSafeKV(comp, @"ctaComponent"));
        UIView *box = CLDSafeKV(CLDSafeKV(comp, @"ctaComponent"), @"containerView");
        if ([box isKindOfClass:UIView.class]) cta = box;
        if (cta) CLDStyleButtons(cta);
    } @catch (__unused NSException *e) {}
}

%group Look
%hook TTKProfileHeaderViewComponent
- (void)updateUI {
    %orig;
    id me = self;
    CLDLookApply(me);
    dispatch_async(dispatch_get_main_queue(), ^{ CLDLookApply(me); });
}
%end

static BOOL gApplyingLook = NO;
%hook TTKProfileHeaderView
- (void)layoutSubviews {
    %orig;
    if (gApplyingLook) return;
    CLDHeaderParts *p = objc_getAssociatedObject(self, kPartsKey);
    if (!p.comp) return;
    gApplyingLook = YES;
    @try { CLDLookApply(p.comp); } @catch (__unused NSException *e) {}
    gApplyingLook = NO;
}
%end

%hook TTKProfileCTAComponent
- (void)p_relayoutItems {
    %orig;
    @try {
        UIView *box = CLDSafeKV(self, @"containerView");
        if ([box isKindOfClass:UIView.class]) CLDStyleButtons(box);
    } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - the grid under the header (always on)

static const void *kGridFixKey = &kGridFixKey;   // NSMutableDictionary {added, tries, before, off}

static UIView *CLDFindClass(UIView *root, NSString *name, int depth) {
    Class c = NSClassFromString(name);
    if (!c) return nil;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < depth && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) { if ([v isKindOfClass:c]) return v; [next addObjectsFromArray:v.subviews]; }
        level = next;
    }
    return nil;
}

static UIScrollView *CLDTabScroll(UIViewController *tab) {
    if (!tab.isViewLoaded) return nil;
    UIScrollView *best = nil;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:tab.view];
    for (int n = 0; q.count && n < 120; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden) continue;
        if ([v isKindOfClass:UICollectionView.class] && v.bounds.size.height >= 300) {
            if (!best || v.bounds.size.height > best.bounds.size.height) best = (UIScrollView *)v;
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return best;
}

static void CLDGridGuard(UIViewController *vc) {
    if (!vc.isViewLoaded || !vc.view.window) return;
    UIView *container = CLDFindClass(vc.view, @"TTKProfileHeaderTopContainerView", 9);
    if (!container || container.hidden) return;
    UIWindow *win = vc.view.window;
    if (container.bounds.size.height > win.bounds.size.height * 0.9) return;   // not a header-sized view
    id tab = CLDSafeKV(container, @"currentViewController");
    if (![tab isKindOfClass:UIViewController.class]) return;
    UIScrollView *sv = CLDTabScroll(tab);
    if (!sv || !sv.window || [container isDescendantOfView:sv]) return;
    NSMutableDictionary *st = objc_getAssociatedObject(sv, kGridFixKey);
    if ([st[@"off"] boolValue]) return;
    if (sv.isDragging || sv.isDecelerating || sv.isTracking) return;
    // Never mutate grid inset/offset while an ancestor scroll view (e.g. Profile horizontal Reposts <-> Videos pager
    // or outer Profile scroll view) is being dragged/decelerated, or while the tab is horizontally mid-swipe!
    for (UIView *p = sv.superview; p; p = p.superview) {
        if ([p isKindOfClass:UIScrollView.class]) {
            UIScrollView *psv = (UIScrollView *)p;
            if (psv.isDragging || psv.isDecelerating || psv.isTracking) return;
        }
    }
    CGRect svOnWin = [sv convertRect:sv.bounds toView:win];
    if (fabs(svOnWin.origin.x) > 2.0) return;
    CGFloat top = -sv.adjustedContentInset.top;
    if (fabs(sv.contentOffset.y - top) > 1) return;   // only at rest at the top: then the header is in its own place
    CGFloat headerBottom = CGRectGetMaxY([container convertRect:container.bounds toView:nil]);
    CGFloat contentTop = [sv convertPoint:CGPointZero toView:nil].y;
    CGFloat diff = headerBottom - contentTop;
    if (!st) { st = [NSMutableDictionary dictionary]; objc_setAssociatedObject(sv, kGridFixKey, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    CGFloat added = [st[@"added"] doubleValue];
    NSInteger tries = [st[@"tries"] integerValue];
    if (st[@"before"] && diff > 12 && diff >= [st[@"before"] doubleValue] - 2) {
        // The last raise did not help (the header moved down with the grid): take it back, never again here.
        UIEdgeInsets in = sv.contentInset; in.top -= added; sv.contentInset = in;
        sv.contentOffset = CGPointMake(sv.contentOffset.x, -sv.adjustedContentInset.top);
        st[@"off"] = @YES; st[@"added"] = @0;
        CLDLog(@"profile grid: raising the inset did not help (%.0f pt), taken back", diff);
        return;
    }
    [st removeObjectForKey:@"before"];
    if (diff < -12 && added > 0) {
        // Header shrunk (e.g. feature toggled off or shorter bio): reclaim previously added top inset.
        CGFloat sub = MIN(added, -diff);
        UIEdgeInsets in = sv.contentInset;
        in.top = MAX(0, in.top - sub);
        sv.contentInset = in;
        sv.contentOffset = CGPointMake(sv.contentOffset.x, -sv.adjustedContentInset.top);
        st[@"added"] = @(MAX(0, added - sub));
        return;
    }
    if (diff <= 12 || diff > 420 || tries >= 4) return;
    UIEdgeInsets in = sv.contentInset;
    in.top += diff;
    sv.contentInset = in;
    sv.contentOffset = CGPointMake(sv.contentOffset.x, -sv.adjustedContentInset.top);
    st[@"added"] = @(added + diff);
    st[@"tries"] = @(tries + 1);
    st[@"before"] = @(diff);
    CLDLog(@"profile grid: the first row was %.0f pt under the header, inset raised", diff);
}

static const void *kGridPendingKey = &kGridPendingKey;
static void CLDGridGuardSoon(UIViewController *vc) {
    if (!vc || objc_getAssociatedObject(vc, kGridPendingKey)) return;
    objc_setAssociatedObject(vc, kGridPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIViewController *w = vc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!w) return;
        objc_setAssociatedObject(w, kGridPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { CLDGridGuard(w); } @catch (__unused NSException *e) {}
    });
}

%group Grid
%hook TTKProfileHomeViewController
- (void)viewDidLayoutSubviews { %orig; CLDGridGuardSoon((UIViewController *)self); }
%end
%hook TTKProfileOtherViewController
- (void)viewDidLayoutSubviews { %orig; CLDGridGuardSoon((UIViewController *)self); }
%end
%end

%ctor {
    if (CLDModDisabled()) return;
    if (NSClassFromString(@"TTKProfileHeaderViewComponent") && NSClassFromString(@"TTKProfileHeaderView") && NSClassFromString(@"TTKProfileCTAComponent")) {
        BOOL ok = class_getInstanceMethod(NSClassFromString(@"TTKProfileHeaderViewComponent"), @selector(updateUI))
               && class_getInstanceMethod(NSClassFromString(@"TTKProfileCTAComponent"), NSSelectorFromString(@"p_relayoutItems"));
        if (ok) %init(Look);
    }
    if (NSClassFromString(@"TTKProfileHomeViewController") && NSClassFromString(@"TTKProfileOtherViewController")) %init(Grid);
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        for (UIView *h in gProfileHeaders.allObjects) {
            CLDHeaderParts *p = objc_getAssociatedObject(h, kPartsKey);
            if (p.comp) CLDLookApply(p.comp);
        }
    }];
}
