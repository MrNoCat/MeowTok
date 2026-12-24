// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// The feed's top tabs as a capsule (feature.feedTopTabs, owner 0.42, photo 21): «Подписки /
// Рекомендации / …» sit on one dark rounded plate, and the selected tab gets a lighter pill that
// flows to the next one on a switch. TikTok's tab bar here is Swift with no class to name, so it
// is found by its titles: two or more known tab labels side by side near the top of the screen.
// The selected one is the most opaque / white of them (TikTok dims the others). Only layers
// are added behind the labels; TikTok's taps and logic are untouched.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"

static const void *kTopCapsuleKey = &kTopCapsuleKey;
static const void *kTopPillKey = &kTopPillKey;
static __thread BOOL gInTopTabs = NO;
UIColor *CLDAdaptiveColor(void);
extern NSString * const CLDAdaptiveDidChangeNotification;
extern const NSTimeInterval CLDAdaptiveFlowDuration;

// Read on every label colour change: cached, refreshed when settings change.
static BOOL gTopOn = NO;
static BOOL CLDTopTabsOn(void) { return gTopOn; }


static BOOL CLDIsTopTabTitle(NSString *t) {
    static NSSet *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = [NSSet setWithArray:@[@"рекомендации", @"подписки", @"для вас", @"друзья", @"интересное", @"местное",
                                      @"магазин", @"флашинг", @"stem", @"for you", @"following", @"friends", @"explore", @"nearby", @"shop",
                                      @"для тебе", @"підписки", @"рекомендації", @"для цябе", @"падпіскі",
                                      @"сообщество", @"community", @"спільнота", @"супольнасць", @"суполка"]];   // 0.54: «Сообщество» tab
    });
    return t.length && t.length < 20 && [names containsObject:t.lowercaseString];
}

static __unused CGFloat CLDLabelWeight(UILabel *l) {
    CGFloat w = 0, a = 1;
    [l.textColor getWhite:&w alpha:&a];
    return l.alpha * a * (0.5 + 0.5 * w);
}

// How visible a label really is (0.67, owner: «чёрная штука слева от «Подписок» осталась»): TikTok
// fades the tabs at the row's edges — by the labels' / containers' alpha, or by a gradient MASK on
// the row. A label faded that way still counted as a tab and the capsule reached out to it, an
// empty dark end. Alpha of the label, its text colour, every container up to the host, and the
// edge-fade mask at the label's centre — multiplied.
static CGFloat CLDMaskAlphaAt(CALayer *mask, CGPoint p, int depth) {
    if (!mask || depth > 3) return 1;
    CGRect b = mask.bounds;
    if (b.size.width < 1 || b.size.height < 1) return 1;
    if (!CGRectContainsPoint(CGRectInset(b, -0.5, -0.5), p)) return 0;   // outside a mask = clipped
    if ([mask isKindOfClass:CAGradientLayer.class]) {
        CAGradientLayer *g = (CAGradientLayer *)mask;
        NSArray *cols = g.colors;
        if (cols.count < 2) return 1;
        CGPoint u = CGPointMake(p.x / b.size.width, p.y / b.size.height), s0 = g.startPoint, e0 = g.endPoint;
        CGFloat dx = e0.x - s0.x, dy = e0.y - s0.y, len2 = dx * dx + dy * dy;
        CGFloat t = len2 > 0 ? ((u.x - s0.x) * dx + (u.y - s0.y) * dy) / len2 : 0;
        t = MIN(1, MAX(0, t));
        NSArray<NSNumber *> *locs = g.locations;
        CGFloat prevL = 0, prevA = CGColorGetAlpha((__bridge CGColorRef)cols[0]);
        for (NSUInteger i = 0; i < cols.count; i++) {
            CGFloat L = locs.count == cols.count ? locs[i].doubleValue : (CGFloat)i / (cols.count - 1);
            CGFloat A = CGColorGetAlpha((__bridge CGColorRef)cols[i]);
            if (t <= L) return L > prevL ? prevA + (A - prevA) * (t - prevL) / (L - prevL) : A;
            prevL = L; prevA = A;
        }
        return prevA;
    }
    CGFloat a = mask.backgroundColor ? CGColorGetAlpha(mask.backgroundColor) : 0;
    for (CALayer *sub in mask.sublayers) {
        if (!CGRectContainsPoint(sub.frame, p)) continue;
        a = MAX(a, CLDMaskAlphaAt(sub, CGPointMake(p.x - sub.frame.origin.x, p.y - sub.frame.origin.y), depth + 1));
    }
    if (mask.contents) a = MAX(a, 1);   // an image mask can't be sampled here: treat as visible
    return a;
}

__attribute__((unused)) static CGFloat CLDSeenAlpha(UILabel *l, UIView *host) {
    CGFloat w = 0, ca = 1;
    if (![l.textColor getWhite:&w alpha:&ca]) { CGFloat r, g, b2; [l.textColor getRed:&r green:&g blue:&b2 alpha:&ca]; }
    CGFloat a = l.alpha * l.layer.opacity * ca;
    CGPoint c = CGPointMake(CGRectGetMidX(l.bounds), CGRectGetMidY(l.bounds));
    for (UIView *u = l; u && a > 0.01; u = u.superview) {
        if (u != l) a *= u.alpha * u.layer.opacity;
        if (u.hidden) return 0;
        if (u.layer.mask) {
            CALayer *m = u.layer.mask;
            CGPoint pu = [l convertPoint:c toView:u];
            a *= CLDMaskAlphaAt(m, CGPointMake(pu.x - m.frame.origin.x, pu.y - m.frame.origin.y), 0);
        }
        if (u == host) break;
    }
    return a;
}

// 0.69 (owner: «ты так и не убрал остаток серого фона сверху слева вкладки «Подписки»»): ONE capsule
// on screen. Labels at different depths found different rows (hosts), and the capsule left on the
// other one was never updated again — a stale grey piece behind the tabs. Whatever host draws the
// capsule now, the previous host's capsule and pill go.
static __weak UIView *gCapsuleHost;
static const void *kTopGlassKey;
static void CLDDropCapsule(UIView *host) {
    CALayer *capsule = objc_getAssociatedObject(host, kTopCapsuleKey), *pill = objc_getAssociatedObject(host, kTopPillKey);
    [capsule removeFromSuperlayer];
    [pill removeFromSuperlayer];
    [(UIView *)objc_getAssociatedObject(host, kTopGlassKey) removeFromSuperview];
}

// 0.75 (owner's photo: two tabs, a dark empty piece left of «Подписки»): a tab's label is wider
// than its words (TikTok sizes the tab item, the text sits centred / at one side in it), and the
// capsule was fitted to the labels' frames. Only the text itself counts now.
// 0.81 (owner's photo again: the dark piece left of «Подписки» stayed, the right end was tight): the
// labels report a natural/left alignment yet TikTok draws the title CENTRED in the tab — the text
// rect sat ~7 pt left of the words on both tabs. The words are measured with the label's own font
// and centred unless the label says right-aligned.
// 0.98: a title inside a tab «Скрытие интерфейса» collapsed (its item at alpha 0) is not part of the bar.
static BOOL CLDInHiddenItem(UIView *v, UIView *stop) {
    for (UIView *p = v.superview; p && p != stop; p = p.superview)
        if (p.hidden || p.alpha < 0.02) return YES;
    return NO;
}

static CGRect CLDTextRect(UILabel *l) {
    CGRect b = l.bounds;
    CGFloat w = 0;
    if (l.attributedText.length) w = ceil([l.attributedText boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)
                                                                       options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.width);
    if (w <= 0 && l.text.length && l.font) w = ceil([l.text sizeWithAttributes:@{ NSFontAttributeName: l.font }].width);
    if (w <= 0 || w >= b.size.width) return b;
    CGFloat x = l.textAlignment == NSTextAlignmentRight ? CGRectGetMaxX(b) - w : CGRectGetMidX(b) - w / 2;
    return CGRectMake(x, b.origin.y, w, b.size.height);
}

// 0.84 (owner's photo: four tabs, a dark circle over «Под» and the light pill over «Подписки Магазин»;
// video: the pill on «Following» while «For You» was chosen). Three causes, all fixed here:
//  1. The layers lived INSIDE the tab row's scroll view, whose bounds start at its scroll offset —
//     the plate was clamped to a width measured from 0, came out negative (the dark circle) and the
//     pill was clamped to that. Now the plate and pill are drawn in the row's non-scrolling parent,
//     right below the row, and every rect is clipped to the row's VISIBLE part in that space.
//  2. The chosen tab was guessed from the labels' whiteness; `getWhite:` fails on RGB colours (all
//     read as grey) and TikTok cross-fades them while swiping. TikTok's own underline under the
//     chosen tab is now the main signal (the label nearest to it); whiteness is only a fallback.
//  3. Every label alpha/colour change restyled at once — dozens of times per swipe, each restarting
//     the flow. Passes are coalesced to one per run loop, and the flow runs only when the chosen
//     tab really changes.
static const void *kTopSelKey = &kTopSelKey;
static const void *kTopGlassKey = &kTopGlassKey;   // 0.85: Liquid Glass plate (a view, under the row)
static const void *kTopUnderKey = &kTopUnderKey;   // TikTok's native underline bar hidden while capsule pill is active
static __weak UIView *gLastUnderline;
static __weak UIView *gLabelHost;

static CGFloat CLDLabelWhite(UILabel *l) {
    CGFloat w = 0, a = 1, r = 0, g = 0, b = 0;
    UIColor *c = l.textColor;
    if (![c getWhite:&w alpha:&a]) {
        if ([c getRed:&r green:&g blue:&b alpha:&a]) w = 0.299 * r + 0.587 * g + 0.114 * b;
    }
    return l.alpha * l.layer.opacity * a * (0.4 + 0.6 * w);
}

// TikTok's underline under the chosen tab: a short, thin, opaque bar just below the titles.
static UIView *CLDFindUnderline(UIView *root, CGRect titles, UIView *draw, int depth) {
    if (!root || depth > 6 || root.hidden) return nil;
    if (root.alpha < 0.3 && !objc_getAssociatedObject(root, kTopUnderKey)) return nil;
    for (UIView *s in root.subviews) {
        BOOL tagged = objc_getAssociatedObject(s, kTopUnderKey) != nil;
        if (s.hidden || (!tagged && s.alpha < 0.3) || [s isKindOfClass:UILabel.class]) continue;
        CGRect f = [s convertRect:s.bounds toView:draw];
        BOOL thin = f.size.height >= 1 && f.size.height <= 4.5 && f.size.width >= 8 && f.size.width <= 70;
        BOOL below = CGRectGetMinY(f) >= CGRectGetMidY(titles) && CGRectGetMinY(f) <= CGRectGetMaxY(titles) + 16;
        if (thin && below) {
            if (tagged) return s;
            CGColorRef bg = s.layer.backgroundColor ?: s.backgroundColor.CGColor;
            if (bg && CGColorGetAlpha(bg) > 0.4) return s;
            for (CALayer *sub in s.layer.sublayers) if (sub.backgroundColor && CGColorGetAlpha(sub.backgroundColor) > 0.4) return s;
        }
        UIView *hit = CLDFindUnderline(s, titles, draw, depth + 1);
        if (hit) return hit;
    }
    return nil;
}

// 0.90 rewrite (owner: «капсула должна переводиться на выбранную вкладку, а не пропадать и не съезжать при
// листании верхнего таббара»; video IMG_6437: the plate cut «Подписки», the pill sat beside «Рекомендации»).
// Before, plate and pill lived in the row's NON-scrolling parent and were placed from a snapshot of the
// labels — when TikTok scrolled the row they stayed behind, and edge / clip rules removed them. Now both
// live INSIDE the scrolling row, in its content coordinates, under the titles: they scroll with the titles
// by themselves, and the pill is always the chosen tab's rect. Only the feature switch removes them.
static void CLDCenterTopRow(UIView *row, CGRect all, BOOL on);
static void CLDStyleTopTabs(UIView *host) {
    if (!host.window) return;
    gLabelHost = host;
    NSMutableArray<UILabel *> *tabs = [NSMutableArray array];
    NSMutableArray *level = [NSMutableArray arrayWithObject:host];
    for (int d = 0; d < 5 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if ([v isKindOfClass:UILabel.class] && !v.hidden && CLDIsTopTabTitle(((UILabel *)v).text)) [tabs addObject:(UILabel *)v];
            else [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    // The tab row: the scroll view most titles share (not the LIVE icon's own label).
    NSCountedSet *rows = [NSCountedSet set];
    NSMapTable *rowOf = [NSMapTable weakToWeakObjectsMapTable];
    for (UILabel *l in tabs) {
        UIView *sv = l.superview;
        while (sv && sv != host && ![sv isKindOfClass:UIScrollView.class]) sv = sv.superview;
        id key = sv ?: NSNull.null;
        [rows addObject:key];
        [rowOf setObject:key forKey:l];
    }
    id mainRow = nil; NSUInteger best = 0;
    for (id r in rows) if ([rows countForObject:r] > best) { best = [rows countForObject:r]; mainRow = r; }
    if (best >= 2) [tabs filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(UILabel *l, __unused id bb) { return [rowOf objectForKey:l] == mainRow; }]];
    UIView *row = [mainRow isKindOfClass:UIView.class] ? (UIView *)mainRow : host;
    UIView *draw = row;   // content space of the row: scrolls with the titles
    if (CLDTopTabsOn()) {   // TikTok's empty, narrow tab item right before «Подписки» (0.71)
        for (UIView *sv in row.subviews) {
            if (![NSStringFromClass(sv.class) containsString:@"TabItem"] || sv.bounds.size.width >= 30) continue;
            BOOL titled = NO;
            for (UIView *x in sv.subviews) if ([x isKindOfClass:UILabel.class] && ((UILabel *)x).text.length) titled = YES;
            if (!titled && sv.alpha > 0) sv.alpha = 0;
        }
    }
    CALayer *capsule = objc_getAssociatedObject(draw, kTopCapsuleKey), *pill = objc_getAssociatedObject(draw, kTopPillKey);
    // Every title, measured by its words, in the row's content space (no clipping: what is scrolled out
    // is simply outside the row's bounds and clipped by the row itself).
    NSMutableArray<UILabel *> *seen = [NSMutableArray array];
    NSMutableArray<NSValue *> *rects = [NSMutableArray array];
    CGRect all = CGRectNull;
    for (UILabel *l in tabs) {
        if (l.hidden || l.alpha < 0.02 || !l.text.length || CLDInHiddenItem(l, draw)) continue;
        CGRect r = [l convertRect:CLDTextRect(l) toView:draw];
        if (r.size.width < 4) continue;
        [seen addObject:l];
        [rects addObject:[NSValue valueWithCGRect:r]];
        all = CGRectUnion(all, r);
    }
    if (!CLDTopTabsOn() || seen.count >= 2) CLDCenterTopRow(row, all, CLDTopTabsOn());   // mid-rebuild: leave it
    if (!CLDTopTabsOn()) {
        [capsule removeFromSuperlayer]; [pill removeFromSuperlayer];
        [(UIView *)objc_getAssociatedObject(draw, kTopGlassKey) removeFromSuperview];
        UIView *prevU = gLastUnderline;
        if (prevU) { prevU.layer.opacity = 1.0f; objc_setAssociatedObject(prevU, kTopUnderKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); gLastUnderline = nil; }
        if (gCapsuleHost && gCapsuleHost != draw) CLDDropCapsule(gCapsuleHost);
        if (gCapsuleHost == draw) gCapsuleHost = nil;
        return;
    }
    if (seen.count < 2) return;   // mid-rebuild: keep what is drawn, never blank the bar
    // The chosen tab: nearest to TikTok's underline; else the brightest title.
    NSUInteger selIdx = NSNotFound;
    UIView *under = CLDFindUnderline(row, all, draw, 0) ?: (row.superview ? CLDFindUnderline(row.superview, all, draw, 0) : nil);
    if (under) {
        UIView *prevU = gLastUnderline;
        if (prevU && prevU != under) { prevU.layer.opacity = 1.0f; objc_setAssociatedObject(prevU, kTopUnderKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        objc_setAssociatedObject(under, kTopUnderKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (under.layer.opacity > 0.02f) under.layer.opacity = 0.01f;
        gLastUnderline = under;
        CGFloat ux = CGRectGetMidX([under convertRect:under.bounds toView:draw]), bestD = CGFLOAT_MAX;
        for (NSUInteger i = 0; i < rects.count; i++) {
            CGFloat dd = fabs(CGRectGetMidX(rects[i].CGRectValue) - ux);
            if (dd < bestD) { bestD = dd; selIdx = i; }
        }
        if (bestD > 80) selIdx = NSNotFound;
    }
    if (selIdx == NSNotFound) {
        CGFloat bw = -1;
        for (NSUInteger i = 0; i < seen.count; i++) { CGFloat w = CLDLabelWhite(seen[i]); if (w > bw) { bw = w; selIdx = i; } }
    }
    UILabel *sel = seen[selIdx];
    CGRect selRect = rects[selIdx].CGRectValue;
    UIView *prevHost = gCapsuleHost;
    if (prevHost && prevHost != draw) CLDDropCapsule(prevHost);   // one capsule on screen (0.69)
    gCapsuleHost = draw;
    if (!capsule) {
        capsule = [CALayer layer];
        capsule.name = @"cld.toptabs";
        capsule.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(draw, kTopCapsuleKey, capsule, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        pill = [CALayer layer];
        pill.name = @"cld.toptabs.pill";
        pill.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(draw, kTopPillKey, pill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL placed = capsule.superlayer != nil;
    id capFrom = (__bridge id)(((CALayer *)capsule.presentationLayer ?: capsule).backgroundColor);
    id pillFrom = (__bridge id)(((CALayer *)pill.presentationLayer ?: pill).backgroundColor);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    // Behind every title: the very bottom of the row's layer.
    if (capsule.superlayer != draw.layer || draw.layer.sublayers.firstObject != capsule) [draw.layer insertSublayer:capsule atIndex:0];
    if (pill.superlayer != draw.layer || [draw.layer.sublayers indexOfObject:pill] != 1) [draw.layer insertSublayer:pill atIndex:1];
    const CGFloat pillPad = 9, edge = 3;
    CGFloat h = all.size.height + 12;
    CGRect cap = CGRectMake(CGRectGetMinX(all) - pillPad - edge, CGRectGetMidY(all) - h / 2,
                            all.size.width + 2 * (pillPad + edge), h);
    CGRect target = CGRectMake(CGRectGetMinX(selRect) - pillPad, cap.origin.y + 3, selRect.size.width + 2 * pillPad, h - 6);
    // 0.101 (owner's photo + dump: «верхняя панель чуток обрезается справа»): with «Рекомендации» chosen the title
    // ends 8 pt before the row's visible edge, so the capsule (+12 pt) and the pill (+9 pt) ran past it and were cut
    // square. Both stay inside the row's visible part (its bounds, in content space), keeping their rounded ends;
    // the pill keeps at least a few points of air round the title.
    {
        CGRect vis = CGRectInset(draw.bounds, 1, 0);
        if (!CGRectIsEmpty(vis) && vis.size.width > 80) {
            CGFloat l = MAX(CGRectGetMinX(cap), CGRectGetMinX(vis)), r = MIN(CGRectGetMaxX(cap), CGRectGetMaxX(vis));
            if (r - l > 40) cap = CGRectMake(l, cap.origin.y, r - l, cap.size.height);
            CGFloat pl = MAX(CGRectGetMinX(target), CGRectGetMinX(cap) + edge), pr = MIN(CGRectGetMaxX(target), CGRectGetMaxX(cap) - edge);
            if (pr - pl > 20) target = CGRectMake(pl, target.origin.y, pr - pl, target.size.height);
        }
    }
    capsule.frame = cap;
    capsule.cornerRadius = h / 2;
    capsule.hidden = NO; pill.hidden = NO;
    UIColor *ad = CLDAdaptiveColor();
    if (ad) { CGFloat ah = 0, as = 0, ab = 0, aa = 1; [ad getHue:&ah saturation:&as brightness:&ab alpha:&aa]; ad = [UIColor colorWithHue:ah saturation:MIN(1, as * 0.8) brightness:0.2 alpha:0.78]; }
    capsule.backgroundColor = (ad ?: [UIColor colorWithWhite:0.08 alpha:0.72]).CGColor;
    pill.cornerRadius = target.size.height / 2;
    pill.backgroundColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:0.45].CGColor;
    capsule.borderWidth = 0; pill.borderWidth = 0;
    CLDTheme *th = CLDTheme.shared;
    UIVisualEffectView *glass = objc_getAssociatedObject(draw, kTopGlassKey);
    if (th.design == CLDDesignGlass) {
        if (!glass) {
            glass = [[UIVisualEffectView alloc] initWithEffect:[CLDTheme glassEffectTint:nil clear:NO interactive:NO]];
            glass.userInteractionEnabled = NO;
            glass.clipsToBounds = YES;
            glass.layer.cornerCurve = kCACornerCurveContinuous;
            objc_setAssociatedObject(draw, kTopGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (glass.superview != draw) [draw insertSubview:glass atIndex:0];
        glass.frame = cap;
        glass.layer.cornerRadius = h / 2;
        capsule.backgroundColor = UIColor.clearColor.CGColor;
        capsule.borderWidth = 0.8;
        capsule.borderColor = [UIColor colorWithWhite:1 alpha:0.28].CGColor;
        pill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2].CGColor;
        pill.borderWidth = 0.8;
        pill.borderColor = [UIColor colorWithWhite:1 alpha:0.55].CGColor;
        [draw.layer insertSublayer:capsule above:glass.layer];
        [draw.layer insertSublayer:pill above:capsule];
    } else {
        [glass removeFromSuperview];
        if (th.design == CLDDesignNothing) {
            capsule.backgroundColor = [UIColor colorWithWhite:0 alpha:0.78].CGColor;
            capsule.borderWidth = 1;
            capsule.borderColor = [UIColor colorWithWhite:1 alpha:0.18].CGColor;
            capsule.cornerRadius = MIN(h / 2, 12);
            pill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08].CGColor;
            pill.borderWidth = 1;
            pill.borderColor = [UIColor colorWithWhite:1 alpha:0.85].CGColor;
            pill.cornerRadius = MIN(target.size.height / 2, 9);
        } else if (th.design == CLDDesignNewYear) {
            CLDNewYearPalette pal = CLDNewYearCurrentPalette();
            capsule.backgroundColor = [[CLDTheme colorFromHex:pal.surface] colorWithAlphaComponent:0.92].CGColor;
            capsule.borderWidth = 1.1;
            capsule.borderColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.55].CGColor;
            pill.backgroundColor = [[CLDTheme colorFromHex:pal.secondary] colorWithAlphaComponent:0.72].CGColor;
            pill.borderWidth = 0.9;
            pill.borderColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.85].CGColor;
        }
    }
    if (placed && !NO /* 2.1.31: Reduce Motion does not change the mod (owner) */) {
        for (NSArray *pr in @[@[capsule, capFrom ?: NSNull.null], @[pill, pillFrom ?: NSNull.null]]) {
            CALayer *l = pr[0]; id from = pr[1];
            if (from == NSNull.null || !l.backgroundColor || CGColorEqualToColor((__bridge CGColorRef)from, l.backgroundColor)) continue;
            CABasicAnimation *an = [CABasicAnimation animationWithKeyPath:@"backgroundColor"];
            an.fromValue = from; an.toValue = (__bridge id)l.backgroundColor;
            an.duration = CLDAdaptiveFlowDuration;
            an.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            [l addAnimation:an forKey:@"cld.colorflow"];
        }
    }
    NSString *prevSel = objc_getAssociatedObject(pill, kTopSelKey);
    NSString *selKey = sel.text.lowercaseString ?: @"";
    BOOL first = CGRectIsEmpty(pill.frame) || !prevSel;
    objc_setAssociatedObject(pill, kTopSelKey, selKey, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (first || [prevSel isEqualToString:selKey] || CGRectEqualToRect(pill.frame, target)) {
        [pill removeAnimationForKey:@"cld.flow"];
        [pill removeAnimationForKey:@"cld.flow.size"];
        pill.frame = target;
        [CATransaction commit];
        return;
    }
    [CATransaction commit];
    // A new tab: the pill glides over to it on a spring, from wherever it is on screen right now.
    // 2.1.10 (owner: «пилюля верхних вкладок с рывком»): it used to stretch across both tabs and then settle; when the
    // chosen tab changed again mid-way (a swipe across the middle, or TikTok's late underline) that restarted from a
    // stretched shape — the jerk. Now one motion that only changes its target, never its shape.
    CALayer *pres = pill.presentationLayer;
    CGRect from = pres ? pres.frame : pill.frame;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    pill.frame = target;
    [CATransaction commit];
    if (NO /* 2.1.31: Reduce Motion does not change the mod (owner) */) { [pill removeAnimationForKey:@"cld.flow"]; [pill removeAnimationForKey:@"cld.flow.size"]; return; }
    CASpringAnimation *pos = [CASpringAnimation animationWithKeyPath:@"position"];
    pos.fromValue = [NSValue valueWithCGPoint:CGPointMake(CGRectGetMidX(from), CGRectGetMidY(from))];
    pos.toValue = [NSValue valueWithCGPoint:CGPointMake(CGRectGetMidX(target), CGRectGetMidY(target))];
    pos.mass = 1; pos.stiffness = 320; pos.damping = 2 * sqrt(320) * 0.84;
    pos.duration = pos.settlingDuration;
    CASpringAnimation *size = [CASpringAnimation animationWithKeyPath:@"bounds.size"];
    size.fromValue = [NSValue valueWithCGSize:from.size];
    size.toValue = [NSValue valueWithCGSize:target.size];
    size.mass = 1; size.stiffness = 260; size.damping = 2 * sqrt(260) * 0.92;
    size.duration = size.settlingDuration;
    [pill addAnimation:pos forKey:@"cld.flow"];
    [pill addAnimation:size forKey:@"cld.flow.size"];
}

// 2.1.10 (owner: «вкладки сверху не по центру после скрытия»): with some top tabs hidden, the titles left over kept
// TikTok's places and sat off-centre. When they all fit in the row, the row is moved so they are centred on the screen,
// never past the row's own space (nothing lands on the LIVE icon or the search button).
static const void *kTopShiftKey = &kTopShiftKey;
static void CLDCenterTopRow(UIView *row, CGRect all, BOOL on) {
    if (![row isKindOfClass:UIScrollView.class] || !row.window) return;
    CGAffineTransform t = row.transform;
    BOOL ours = [objc_getAssociatedObject(row, kTopShiftKey) boolValue];
    if (t.a != 1 || t.d != 1 || t.b != 0 || t.c != 0 || (fabs(t.tx) > 0.5 && !ours)) return;   // someone else's transform
    CGFloat dx = 0;
    CGRect vis = row.bounds;
    if (on && !CGRectIsNull(all) && all.size.width <= vis.size.width - 16 && !((UIScrollView *)row).isDragging) {
        CGFloat mid = CGRectGetMidX([row convertRect:all toView:nil]) - t.tx;
        dx = row.window.bounds.size.width / 2 - mid;
        CGFloat lo = CGRectGetMinX(vis) + 4 - CGRectGetMinX(all), hi = CGRectGetMaxX(vis) - 4 - CGRectGetMaxX(all);
        if (lo <= hi) dx = MAX(lo, MIN(hi, dx)); else dx = 0;
        if (fabs(dx) < 1.5) dx = 0;
    }
    if (fabs(dx - t.tx) < 0.5) return;
    objc_setAssociatedObject(row, kTopShiftKey, dx != 0 ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ row.transform = CGAffineTransformMakeTranslation(dx, 0); } completion:nil];
}

// One pass per run loop for a host, plus a late one when TikTok's own row scroll has settled.
static NSHashTable *gPendingHosts;
static void CLDScheduleTopTabs(UIView *host) {
    if (!gPendingHosts) gPendingHosts = [NSHashTable weakObjectsHashTable];
    if ([gPendingHosts containsObject:host]) return;
    [gPendingHosts addObject:host];
    __weak UIView *wh = host;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *h = wh;
        if (h) [gPendingHosts removeObject:h];
        if (!h || !CLDTopTabsOn()) return;
        gInTopTabs = YES;
        @try { CLDStyleTopTabs(h); } @catch (__unused NSException *e) {}
        gInTopTabs = NO;
    });
    // 0.86: a TRAILING pass 0.4 s after the LAST trigger (was: at most one late pass per 0.2 s, which
    // could run before TikTok finished scrolling the row to the chosen tab — the pill stayed behind).
    static NSUInteger gen = 0;
    NSUInteger mine = ++gen;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *h = wh;
        if (mine != gen || !h || !h.window || !CLDTopTabsOn()) return;
        gInTopTabs = YES;
        @try { CLDStyleTopTabs(h); } @catch (__unused NSException *e) {}
        gInTopTabs = NO;
    });
}

// Where the tabs live: the label's container two to four levels up (the row of tabs).
static void CLDTopTabsFromLabel(UILabel *l) {
    if (gInTopTabs || !CLDTopTabsOn() || !l.window || !CLDIsTopTabTitle(l.text)) return;
    CGRect r = [l convertRect:l.bounds toView:nil];
    if (CGRectGetMinY(r) > 140) return;   // the top bar only
    gInTopTabs = YES;
    UIView *host = l.superview;
    for (int i = 0; host && i < 4; i++, host = host.superview) {
        NSUInteger n = 0;
        NSMutableArray *level = [NSMutableArray arrayWithObject:host];
        for (int d = 0; d < 4 && level.count; d++) {
            NSMutableArray *next = [NSMutableArray array];
            for (UIView *v in level) {
                if ([v isKindOfClass:UILabel.class] && CLDIsTopTabTitle(((UILabel *)v).text)) n++;
                else [next addObjectsFromArray:v.subviews];
            }
            level = next;
        }
        if (n >= 2) { CLDScheduleTopTabs(host); break; }
    }
    gInTopTabs = NO;
}

// Label hooks only while the feature is on (0.49 optimisation: every label's colour / alpha
// change in TikTok went through them).
%group TopTabs
%hook UILabel
- (void)didMoveToWindow {
    %orig;
    CLDTopTabsFromLabel((UILabel *)self);
}
- (void)setAlpha:(CGFloat)alpha {
    %orig;
    if (gInTopTabs || ((UILabel *)self).text.length > 19) return;
    CLDTopTabsFromLabel((UILabel *)self);
}
- (void)setTextColor:(UIColor *)color {
    %orig;
    if (gInTopTabs || ((UILabel *)self).text.length > 19) return;
    CLDTopTabsFromLabel((UILabel *)self);
}
%end
%end

static void CLDTopTabsInstall(void) {
    static BOOL inited = NO;
    if (inited || !gTopOn) return;
    inited = YES;
    %init(TopTabs);
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    // 2.1.9 (owner: «добавь тумблер выключения нового вида таббара (верхнего)»): topTabs.new, on by default.
    gTopOn = [CLDSettings.shared boolForKey:@"feature.feedTopTabs"] && [CLDSettings.shared boolForKey:@"topTabs.new"];
    CLDTopTabsInstall();
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        BOOL was = gTopOn;
        gTopOn = [CLDSettings.shared boolForKey:@"feature.feedTopTabs"] && [CLDSettings.shared boolForKey:@"topTabs.new"];
        CLDTopTabsInstall();
        UIView *h = gLabelHost;
        if (h && (was != gTopOn || gTopOn)) {   // switched off or theme/accent changed: update capsule and pill at once
            gInTopTabs = YES;
            @try { CLDStyleTopTabs(h); } @catch (__unused NSException *e) {}
            gInTopTabs = NO;
        }
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:CLDAdaptiveDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        UIView *h = gLabelHost;
        if (!h) return;
        gInTopTabs = YES;
        @try { CLDStyleTopTabs(h); } @catch (__unused NSException *e) {}
        gInTopTabs = NO;
    }];
}
