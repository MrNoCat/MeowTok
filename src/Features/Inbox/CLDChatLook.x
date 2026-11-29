// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Новый вид чатов» (always on since 2.1.6, owner: «убери переключатель… он должен быть всегда включён»; 2.1.4, owner: «чаты должны выглядеть точно так же, как на фото 9» —
// Material You: a deep accent-toned page, the back button in a tonal circle, call / menu in tonal rounded squares,
// «Написать…» as a pill, round tonal buttons around it). TikTok's chat screen (AWEIMMessageListViewController) is
// restyled on its own layout passes, by what things ARE (a text input at the bottom, small buttons in the header,
// message bubbles) — TikTok's layout, hit areas and behaviour stay as they are. Switching it off gives every changed
// view its colour / corners back.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"

static BOOL CLDChatLookOn(void) { return YES; }
static const void *kSavedKey = &kSavedKey;
static const void *kMaskKey = &kMaskKey;   // our corner mask of a header button

static void CLDRestyle(UIView *v, UIColor *bg, CGFloat radius) {
    if (!objc_getAssociatedObject(v, kSavedKey))
        objc_setAssociatedObject(v, kSavedKey, @[v.backgroundColor ?: (id)NSNull.null, @(v.layer.cornerRadius), @(v.layer.masksToBounds)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (bg && ![v.backgroundColor isEqual:bg]) v.backgroundColor = bg;
    if (fabs(v.layer.cornerRadius - radius) > 0.5) { v.layer.cornerRadius = radius; v.layer.cornerCurve = kCACornerCurveContinuous; }
}
__attribute__((unused)) static void CLDRestore(UIView *root) {   // the look is always on (2.1.6); kept for switching it off
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int k = 0; q.count && k < 600; k++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        NSArray *s = objc_getAssociatedObject(v, kSavedKey);
        if (s) {
            v.backgroundColor = s[0] == NSNull.null ? nil : s[0];
            v.layer.cornerRadius = [s[1] doubleValue];
            v.layer.masksToBounds = [s[2] boolValue];
            objc_setAssociatedObject(v, kSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (v.layer.mask && v.layer.mask == objc_getAssociatedObject(v, kMaskKey)) v.layer.mask = nil;
        }
        [q addObjectsFromArray:v.subviews];
    }
}

// 2.1.10 (owner, photo 3 of 23.11): call and menu in the header are one connected group (outer corners round, inner
// ones nearly square), the buttons round the input are tonal circles, TikTok's quick replies above the input are
// rounded tonal chips.
static UIBezierPath *CLDCornerPath(CGRect r, CGFloat tl, CGFloat tr, CGFloat br, CGFloat bl) {
    CGFloat m = MIN(r.size.width, r.size.height) / 2;
    tl = MIN(tl, m); tr = MIN(tr, m); br = MIN(br, m); bl = MIN(bl, m);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(CGRectGetMinX(r) + tl, CGRectGetMinY(r))];
    [p addLineToPoint:CGPointMake(CGRectGetMaxX(r) - tr, CGRectGetMinY(r))];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(r) - tr, CGRectGetMinY(r) + tr) radius:tr startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMaxX(r), CGRectGetMaxY(r) - br)];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(r) - br, CGRectGetMaxY(r) - br) radius:br startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMinX(r) + bl, CGRectGetMaxY(r))];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(r) + bl, CGRectGetMaxY(r) - bl) radius:bl startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMinX(r), CGRectGetMinY(r) + tl)];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(r) + tl, CGRectGetMinY(r) + tl) radius:tl startAngle:M_PI endAngle:-M_PI_2 clockwise:YES];
    [p closePath];
    return p;
}
static void CLDGroupMask(UIView *v, CGFloat tl, CGFloat tr, CGFloat br, CGFloat bl) {
    CAShapeLayer *m = objc_getAssociatedObject(v, kMaskKey);
    if (v.layer.mask && v.layer.mask != m) return;   // TikTok's own mask stays
    if (!m) { m = [CAShapeLayer layer]; objc_setAssociatedObject(v, kMaskKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    m.frame = v.bounds;
    m.path = CLDCornerPath(v.bounds, tl, tr, br, bl).CGPath;
    if (v.layer.mask != m) v.layer.mask = m;
    [CATransaction commit];
}

// 2.1.14 (owner: «новый вид чатов не работает, кнопки интерфейса должны быть как на фото»; the photo is the reference's chat).
// TikTok 47.8 draws its own round plate inside each header button (a view of the button's size, black at 50 %), over
// the button's own background: the mod's colour was under it. Such plates are cleared (and given back when the look
// goes) and the button wears the colour itself.
static void CLDClearPlates(UIView *b) {
    CGSize bs = b.bounds.size;
    for (UIView *s in b.subviews) {
        if ([s isKindOfClass:UIImageView.class] || [s isKindOfClass:UILabel.class] || s.hidden) continue;
        if (!s.backgroundColor || CGColorGetAlpha(s.backgroundColor.CGColor) < 0.05) continue;
        if (fabs(s.bounds.size.width - bs.width) > 6 || fabs(s.bounds.size.height - bs.height) > 6) continue;
        CLDRestyle(s, UIColor.clearColor, s.layer.cornerRadius);
    }
}

// A sticker or a picture message: an image view of 60 pt or more inside.
static BOOL CLDHoldsPicture(UIView *v, int depth) {
    for (UIView *c in v.subviews) {
        if ([c isKindOfClass:UIImageView.class] && c.bounds.size.width >= 60 && c.bounds.size.height >= 60) return YES;
        if (depth > 0 && CLDHoldsPicture(c, depth - 1)) return YES;
    }
    return NO;
}
static BOOL CLDChatIsDark(UIView *root) {
    for (UIView *u = root; u; u = u.superview) {
        UIColor *bg = u.backgroundColor;
        if (!bg) continue;
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([bg getRed:&r green:&g blue:&b alpha:&a] && a > 0.7) {
            return (0.299 * r + 0.587 * g + 0.114 * b) < 0.5;
        }
    }
    return root.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
}

static void CLDChatLookApply(UIViewController *vc) {
    UIView *root = vc.view;
    if (!root.window) return;
    CLDTheme *t = CLDTheme.shared;
    BOOL dark = CLDChatIsDark(root);
    // 2.1.16 (owner: «новый вид чатов работает, но сделай элементы менее прозрачными»): solid surfaces, the accent mixed in
    CGFloat ar = 0, ag = 0, ab = 0, aa = 1;
    [t.accentBright getRed:&ar green:&ag blue:&ab alpha:&aa];
    CGFloat sv = dark ? 0.15 : 0.92, mixA = dark ? 0.32 : 0.24;
    UIColor *tonal = [UIColor colorWithRed:sv + (ar - sv) * mixA green:sv + (ag - sv) * mixA blue:sv + (ab - sv) * mixA alpha:0.97];
    // the reference's chat: the back button, the input and the round buttons by it on a neutral surface, call · menu in the accent
    UIColor *plain = dark ? [UIColor colorWithWhite:0.16 alpha:0.96] : [UIColor colorWithWhite:0.93 alpha:0.97];
    // 2.1.6 (owner: «новый вид чатов делает обои в чатах чёрными, хотя должен менять только интерфейс»): the page itself
    // (and with it the chat's wallpaper) is left alone; only the input, the header's buttons and the bubbles change.
    CGFloat H = root.bounds.size.height, W = root.bounds.size.width;
    Class listCls = NSClassFromString(@"AWEIMMessageListCollectionView");
    NSMutableArray<UIView *> *headRight = [NSMutableArray array], *bottom = [NSMutableArray array], *chips = [NSMutableArray array];
    UIView *inputBox = nil, *backBtn = nil;
    NSMutableArray<NSArray *> *q = [NSMutableArray array];
    for (UIView *v in root.subviews) [q addObject:@[v, @NO]];
    for (int k = 0; q.count && k < 900; k++) {
        NSArray *it = q.firstObject; [q removeObjectAtIndex:0];
        UIView *v = it[0];
        BOOL inList = [it[1] boolValue] || (listCls && [v isKindOfClass:listCls]);
        if (v.hidden || v.alpha < 0.01) continue;
        CGRect f = [v convertRect:v.bounds toView:root];
        NSString *cls = NSStringFromClass(v.class);
        // the text input's capsule at the bottom
        if (!inList && ([v isKindOfClass:UITextView.class] || [v isKindOfClass:UITextField.class]) && CGRectGetMinY(f) > H * 0.6) {
            UIView *box = v;
            for (int up = 0; up < 3 && box.superview && box.superview != root; up++) {
                CGRect bf = [box.superview convertRect:box.superview.bounds toView:root];
                if (bf.size.height <= 64 && bf.size.width > 140 && bf.size.width < W - 20) box = box.superview; else break;
            }
            CLDRestyle(box, plain, MIN(box.bounds.size.height / 2, 26));
            inputBox = box;
            continue;
        }
        // small buttons in the header: the back button a tonal circle, the ones on the right a connected group
        if (!inList && [v isKindOfClass:UIButton.class] && CGRectGetMaxY(f) < H * 0.16 && f.size.width >= 24 && f.size.width <= 56 && f.size.height >= 24 && f.size.height <= 56) {
            CLDClearPlates(v);
            if (CGRectGetMidX(f) < W * 0.25) backBtn = v;
            else if (CGRectGetMidX(f) > W * 0.5) [headRight addObject:v];
            else CLDRestyle(v, plain, 14);
            continue;
        }
        // the buttons round the input (camera, gallery, stickers, «+», the heart)
        if (!inList && [v isKindOfClass:UIButton.class] && CGRectGetMinY(f) > H * 0.72 && f.size.width >= 30 && f.size.width <= 52
            && f.size.height >= 30 && f.size.height <= 52) {
            [bottom addObject:v];
            continue;
        }
        // TikTok's quick replies above the input: cells of a sideways list
        if (!inList && [v isKindOfClass:UICollectionViewCell.class] && CGRectGetMinY(f) > H * 0.6 && f.size.height >= 28 && f.size.height <= 48
            && f.size.width >= 60 && f.size.width < W * 0.8) {
            UIView *sv = v.superview;
            UICollectionViewFlowLayout *fl = [sv isKindOfClass:UICollectionView.class] && [((UICollectionView *)sv).collectionViewLayout isKindOfClass:UICollectionViewFlowLayout.class]
                ? (UICollectionViewFlowLayout *)((UICollectionView *)sv).collectionViewLayout : nil;
            if (fl.scrollDirection == UICollectionViewScrollDirectionHorizontal) { [chips addObject:v]; continue; }
        }
        // message bubbles (inside a message cell, never the page-wide wallpaper / background views): rounder corners
        // 2.1.22 (owner: «стикеры закругляются, даже если функция вырублена»): a bubble that holds a sticker or a picture
        // keeps its corners unless «Круглые стикеры» is on.
        if ([cls containsString:@"Bubble"] && ![cls containsString:@"Background"] && ![cls containsString:@"Wallpaper"]
            && f.size.width > 40 && f.size.height > 24 && f.size.width < W * 0.9 && f.size.height < H * 0.6
            && ([CLDSettings.shared boolForKey:@"stickers.round"] || !CLDHoldsPicture(v, 4))) {
            CLDRestyle(v, nil, MIN(22, f.size.height / 2));
            v.layer.masksToBounds = YES;
        }
        for (UIView *s in v.subviews) [q addObject:@[s, @(inList)]];
    }
    // The header's right buttons, left to right: neighbours (gap ≤ 12 pt) form one group.
    [headRight sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat xa = [a convertRect:a.bounds toView:root].origin.x, xb = [b convertRect:b.bounds toView:root].origin.x;
        return xa < xb ? NSOrderedAscending : xa > xb ? NSOrderedDescending : NSOrderedSame;
    }];
    for (NSUInteger i = 0; i < headRight.count; i++) {
        UIView *v = headRight[i];
        CGRect f = [v convertRect:v.bounds toView:root];
        CGRect pf = i > 0 ? [headRight[i - 1] convertRect:headRight[i - 1].bounds toView:root] : CGRectNull;
        CGRect nf = i + 1 < headRight.count ? [headRight[i + 1] convertRect:headRight[i + 1].bounds toView:root] : CGRectNull;
        BOOL joinL = !CGRectIsNull(pf) && CGRectGetMinX(f) - CGRectGetMaxX(pf) <= 12 && fabs(CGRectGetMidY(f) - CGRectGetMidY(pf)) < 6;
        BOOL joinR = !CGRectIsNull(nf) && CGRectGetMinX(nf) - CGRectGetMaxX(f) <= 12 && fabs(CGRectGetMidY(f) - CGRectGetMidY(nf)) < 6;
        CGFloat big = MIN(f.size.width, f.size.height) / 2, small = 5;
        CLDRestyle(v, tonal, 0);
        CLDGroupMask(v, joinL ? small : big, joinR ? small : big, joinR ? small : big, joinL ? small : big);
    }
    // 2.1.47 (owner: «кружок для стрелочки назад чуть меньше»): the back button's circle was the button's own size, a
    // few points under the call · menu group beside it. The circle is now as tall as that group (a plate behind the
    // arrow, centred on it; the button and its hit area stay TikTok's).
    if (backBtn) {
        CGFloat own = MIN(backBtn.bounds.size.width, backBtn.bounds.size.height), D = own;
        for (UIView *h in headRight) D = MAX(D, MIN(h.bounds.size.width, h.bounds.size.height));
        D = MIN(D, 48);
        static const void *kPlateKey = &kPlateKey;
        CALayer *plate = objc_getAssociatedObject(backBtn, kPlateKey);
        if (D - own < 1) {
            [plate removeFromSuperlayer];
            objc_setAssociatedObject(backBtn, kPlateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDRestyle(backBtn, plain, own / 2);
        } else {
            CLDRestyle(backBtn, UIColor.clearColor, own / 2);
            if (!plate) {
                plate = [CALayer layer];
                plate.name = @"cld.backPlate";
                plate.cornerCurve = kCACornerCurveContinuous;
                objc_setAssociatedObject(backBtn, kPlateKey, plate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            if (plate.superlayer != backBtn.layer || backBtn.layer.sublayers.firstObject != plate) [backBtn.layer insertSublayer:plate atIndex:0];
            CGRect b = backBtn.bounds;
            plate.frame = CGRectMake(CGRectGetMidX(b) - D / 2, CGRectGetMidY(b) - D / 2, D, D);
            plate.cornerRadius = D / 2;
            plate.backgroundColor = plain.CGColor;
            if (backBtn.layer.masksToBounds) backBtn.layer.masksToBounds = NO;
            [CATransaction commit];
        }
    }
    for (UIView *v in bottom) {
        if (inputBox && [v isDescendantOfView:inputBox]) continue;   // the mic inside the input stays plain
        CLDClearPlates(v);
        CLDRestyle(v, plain, MIN(v.bounds.size.width, v.bounds.size.height) / 2);
    }
    for (UIView *c in chips) {
        UIView *cv = ((UICollectionViewCell *)c).contentView;
        CLDRestyle(cv, plain, MIN(14, cv.bounds.size.height / 2));
        cv.layer.masksToBounds = YES;
    }
    // 2.1.19 (owner's photo 5: «когда в чате нет обоев, то всё норм, а когда есть, появляется такая полоса»): with a
    // wallpaper TikTok leaves the strip under the input see-through, and the accent tint of TikTok's surfaces turned that
    // strip into a full-width band of the accent. On a chat with a wallpaper the full-width plates the input sits in
    // stay clear (their own colour comes back without a wallpaper).
    {
        BOOL wall = NO;
        NSMutableArray<UIView *> *wq = [NSMutableArray arrayWithObject:root];
        for (int k = 0; wq.count && k < 400 && !wall; k++) {
            UIView *v = wq.firstObject; [wq removeObjectAtIndex:0];
            if (v.hidden || v.alpha < 0.01) continue;
            NSString *cn = NSStringFromClass(v.class);
            if (([cn containsString:@"Wallpaper"] || [cn containsString:@"ChatBackground"]) && v.bounds.size.width >= W * 0.9) { wall = YES; break; }
            if (!listCls || ![v isKindOfClass:listCls]) [wq addObjectsFromArray:v.subviews];
        }
        static const void *kStripKey = &kStripKey;
        for (UIView *b = inputBox.superview; b && b != root; b = b.superview) {
            CGRect bf = [b convertRect:b.bounds toView:root];
            if (bf.size.width < W * 0.95 || CGRectGetMinY(bf) < H * 0.55) continue;
            id saved = objc_getAssociatedObject(b, kStripKey);
            if (wall) {
                if (!saved) objc_setAssociatedObject(b, kStripKey, b.backgroundColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (b.backgroundColor && CGColorGetAlpha(b.backgroundColor.CGColor) > 0.01) b.backgroundColor = UIColor.clearColor;
            } else if (saved) {
                b.backgroundColor = saved == NSNull.null ? nil : saved;
                objc_setAssociatedObject(b, kStripKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        static int toldWall;
        if (wall && toldWall++ < 2) CLDLog(@"chat look: wallpaper chat, strip under the input kept clear");
    }
    {   // once a minute at most: what the look found on this chat screen (the developer report)
        static CFTimeInterval said;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - said > 60) {
            said = now;
            CLDLog(@"chat look: input %@, header right %lu, round %lu, chips %lu", inputBox ? @"yes" : @"no",
                   (unsigned long)headRight.count, (unsigned long)bottom.count, (unsigned long)chips.count);
        }
    }
}

// 2.1.15 (owner: «новый вид чата всё так же не отображается»): in TikTok 47.8 the chat is a container — the header is
// the container's, the list of messages (AWEIMMessageListViewController) and the input (TikTokIMImplSwift's
// ChatInputViewController) are children of it. The look only looked inside the list, where neither the header's buttons
// nor the input are. It now goes over the whole chat screen: the outermost view controller above the list or the input
// that is still the chat's own (the one a navigation or tab controller holds).
static UIViewController *CLDChatScreen(UIViewController *vc) {
    UIViewController *top = vc;
    while (top.parentViewController && ![top.parentViewController isKindOfClass:UINavigationController.class]
           && ![top.parentViewController isKindOfClass:UITabBarController.class]) top = top.parentViewController;
    return top;
}
static BOOL CLDHoldsMessageList(UIViewController *vc, int depth) {
    static Class list;
    if (!list) list = NSClassFromString(@"AWEIMMessageListViewController");
    if (!vc || depth > 4 || !list) return NO;
    if ([vc isKindOfClass:list]) return YES;
    for (UIViewController *c in vc.childViewControllers) if (CLDHoldsMessageList(c, depth + 1)) return YES;
    return NO;
}
// 2.1.47 (owner: «в новом виде чатов материал 3 появляется только после любого взаимодействия с чатом»): the first
// passes came while the chat was still sliding in (no window yet), and each one used up the half-second limit; the
// header and the input TikTok lays out right after were then left as they were until a touch laid the screen out again.
// A pass without a window does not count, a pass the limit holds back runs at the end of it, and the look is put on
// again a little after the chat has opened.
static void CLDChatLookPass(UIViewController *vc) {
    @try {
        UIViewController *screen = CLDChatScreen(vc);
        if (!screen.view.window) return;
        if (!CLDHoldsMessageList(screen, 0)) return;   // the input is a chat's only when a list of messages is beside it
        static CFTimeInterval last;
        static __weak UIViewController *lastScreen;
        static BOOL trailing;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - last < 0.5 && lastScreen == screen) {   // at most 2 passes a second per screen; the held one comes after
            if (!trailing) {
                trailing = YES;
                __weak UIViewController *ws = screen;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.5 - (now - last) + 0.02) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    trailing = NO;
                    if (ws) CLDChatLookPass(ws);
                });
            }
            return;
        }
        last = now;
        lastScreen = screen;
        objc_setAssociatedObject(screen, kSavedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDChatLookApply(screen);
    } @catch (__unused NSException *e) {}
}

%hook AWEIMMessageListViewController
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    UIViewController *vc = (UIViewController *)self;
    if (!CLDChatLookOn() || !previous || previous.userInterfaceStyle == vc.traitCollection.userInterfaceStyle) return;
    __weak UIViewController *wvc = vc;
    dispatch_async(dispatch_get_main_queue(), ^{ if (wvc) CLDChatLookApply(CLDChatScreen(wvc)); });
}
- (void)viewDidLayoutSubviews {
    %orig;
    if (CLDChatLookOn()) CLDChatLookPass((UIViewController *)self);
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (!CLDChatLookOn()) return;
    UIViewController *vc = (UIViewController *)self;
    // the input and the header are laid out after the list: one more pass once all of it is there
    __weak UIViewController *wvc = vc;
    for (NSNumber *after in @[@0.05, @0.6, @1.6]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (wvc) CLDChatLookPass(wvc);
        });
    }
}
%end

%group ChatInput
%hook _TtC17TikTokIMImplSwift23ChatInputViewController
- (void)viewDidLayoutSubviews {
    %orig;
    if (CLDChatLookOn()) CLDChatLookPass((UIViewController *)self);
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("AWEIMMessageListViewController")) %init;
    if (objc_getClass("_TtC17TikTokIMImplSwift23ChatInputViewController")) %init(ChatInput);
}
