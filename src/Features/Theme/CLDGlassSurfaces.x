// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Liquid Glass on TikTok's own panels (0.85, design.style = 1).
//
// The comment panel (TTKCommentPanelViewController) becomes a glass sheet over the video: a glass
// material fills the panel from behind, and the panel's own opaque page-sized backgrounds (the panel
// root, its lists, their cells' plain fills) turn clear so the video shows through the glass. Only
// colours change — every view keeps its frame, gestures and actions; text, avatars, stickers and
// pictures are never touched. A light tint keeps TikTok's text readable (dark on the light theme,
// light on the dark one). Switching the style back restores each colour that was changed.
//
// 0.86 (owner: «в комментах под адаптивный интерфейс фон не красится»): with the adaptive interface on,
// the same sheet gets a plain fill in the playing video's colour instead (deep on the dark theme, pale
// on the light one) — the panel's own fills turn clear the same reversible way — and it flows with the
// colour while the panel is open. With Liquid Glass the glass takes the video's tint.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"

static const void *kGlassBGKey = &kGlassBGKey;      // on the panel's view: our glass view
static const void *kWasColorKey = &kWasColorKey;    // on a view we cleared: its colour before
static const void *kClearedSetKey = &kClearedSetKey; // on panel root: weak set of every cleared descendant (incl. table cells)

static BOOL CLDGlassOn(void) { return CLDTheme.shared.design == CLDDesignGlass; }

UIColor *CLDAdaptiveColor(void);
extern NSString * const CLDAdaptiveDidChangeNotification;
extern const NSTimeInterval CLDAdaptiveFlowDuration;
static NSHashTable<UIViewController *> *gPanels;   // comment panels we painted (weak)

typedef NS_ENUM(NSInteger, CLDPanelMode) { CLDPanelNone = 0, CLDPanelGlass, CLDPanelAdaptive };
static CLDPanelMode CLDPanelModeNow(void) {
    if (CLDGlassOn()) return CLDPanelGlass;
    if (CLDAdaptiveColor()) return CLDPanelAdaptive;
    return CLDPanelNone;
}

// The sheet's colour under the adaptive interface: TikTok's text stays readable on it.
static UIColor *CLDPanelTone(BOOL light) {
    UIColor *ad = CLDAdaptiveColor();
    if (!ad) return nil;
    CGFloat h = 0, sat = 0, b = 0, a = 1;
    [ad getHue:&h saturation:&sat brightness:&b alpha:&a];
    return light ? [UIColor colorWithHue:h saturation:MIN(0.16, sat * 0.3) brightness:0.98 alpha:1]
                 : [UIColor colorWithHue:h saturation:MIN(0.6, sat * 0.75) brightness:0.15 alpha:1];
}

static const void *kPaintSigKey = &kPaintSigKey;

// Fills the background view for the mode (no animation here; the flow is added by the caller).
static void CLDPanelPaint(UIView *bg, CLDPanelMode mode, BOOL light) {
    if (mode == CLDPanelAdaptive) {
        UIColor *c = CLDPanelTone(light);
        if (c) bg.backgroundColor = c;
    } else if (mode == CLDPanelGlass && [bg isKindOfClass:UIVisualEffectView.class]) {
        UIColor *ad = CLDAdaptiveColor();
        BOOL reduceTrans = UIAccessibilityIsReduceTransparencyEnabled();
        CGFloat r = -1, g0 = -1, b = -1, a = -1;
        if (ad) [ad getRed:&r green:&g0 blue:&b alpha:&a];
        NSString *sig = [NSString stringWithFormat:@"%ld:%d:%d:%d:%.2f,%.2f,%.2f", (long)mode, light, CLDTheme.hasNativeGlass, reduceTrans, r, g0, b];
        if ([sig isEqualToString:objc_getAssociatedObject(bg, kPaintSigKey)]) return;
        objc_setAssociatedObject(bg, kPaintSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
        UIVisualEffectView *g = (UIVisualEffectView *)bg;
        if (reduceTrans) {
            g.effect = nil;
            g.backgroundColor = ad ? CLDPanelTone(light) : (light ? [UIColor colorWithWhite:0.96 alpha:0.98] : [UIColor colorWithWhite:0.10 alpha:0.98]);
            return;
        }
        UIColor *tint = ad ? [ad colorWithAlphaComponent:light ? 0.22 : 0.3] : [UIColor colorWithWhite:light ? 1 : 0 alpha:light ? 0.35 : 0.28];
        if (CLDTheme.hasNativeGlass) g.effect = [CLDTheme glassEffectTint:tint clear:NO interactive:NO];
        else {
            g.effect = [UIBlurEffect effectWithStyle:light ? UIBlurEffectStyleSystemThinMaterialLight : UIBlurEffectStyleSystemThinMaterialDark];
            g.backgroundColor = ad ? [ad colorWithAlphaComponent:light ? 0.25 : 0.38] : [UIColor colorWithWhite:light ? 1 : 0 alpha:light ? 0.35 : 0.35];
        }
    }
}

// A plain fill of the panel: opaque and big (a page, a list, a row's plain background).
static BOOL CLDIsPanelFill(UIView *v, CGSize panel) {
    if (objc_getAssociatedObject(v, kGlassBGKey)) return NO;   // our own glass / tint view
    if ([v isKindOfClass:UILabel.class] || [v isKindOfClass:UIImageView.class] || [v isKindOfClass:UIControl.class] ||
        [v isKindOfClass:UIVisualEffectView.class] || [v isKindOfClass:UITextView.class]) return NO;
    UIColor *c = v.backgroundColor;
    if (!c) return NO;
    CGFloat a = CGColorGetAlpha(c.CGColor);
    if (a < 0.9) return NO;
    CGSize s = v.bounds.size;
    return s.width >= panel.width * 0.9 && s.height >= 40;
}

static void CLDClearFills(UIView *v, CGSize panel, int depth, BOOL on, NSHashTable<UIView *> *tracked) {
    if (!v || depth < 0) return;
    UIColor *was = objc_getAssociatedObject(v, kWasColorKey);
    if (on) {
        if (CLDIsPanelFill(v, panel)) {
            if (!was) objc_setAssociatedObject(v, kWasColorKey, v.backgroundColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            v.backgroundColor = UIColor.clearColor;
            if (tracked) [tracked addObject:v];
        }
    } else if (was) {
        v.backgroundColor = was;
        objc_setAssociatedObject(v, kWasColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *s in v.subviews) {
        if ([s isKindOfClass:UIVisualEffectView.class] && objc_getAssociatedObject(s, kGlassBGKey)) continue;
        CLDClearFills(s, panel, depth - 1, on, tracked);
    }
}

static void CLDRestoreTrackedFills(UIView *root) {
    NSHashTable<UIView *> *tracked = objc_getAssociatedObject(root, kClearedSetKey);
    for (UIView *v in tracked.allObjects) {
        UIColor *was = objc_getAssociatedObject(v, kWasColorKey);
        if (was) {
            v.backgroundColor = was;
            objc_setAssociatedObject(v, kWasColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    [tracked removeAllObjects];
}

// The sheet itself: the first opaque, panel-wide view from the top (the panel's view may also cover
// the video above the sheet — that part is never glassed).
static UIView *CLDPanelSheet(UIView *root) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 80; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (CLDIsPanelFill(v, root.bounds.size)) return v;
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}

static void CLDGlassPanel(UIViewController *vc) {
    if (!vc.isViewLoaded) return;
    UIView *root = vc.view;
    CLDPanelMode mode = root.window ? CLDPanelModeNow() : CLDPanelNone;
    UIView *g = objc_getAssociatedObject(root, kGlassBGKey);
    // The background view must match the mode (glass: a material; adaptive: a plain fill).
    if (g && (mode == CLDPanelNone || (mode == CLDPanelGlass) != [g isKindOfClass:UIVisualEffectView.class])) {
        [g removeFromSuperview];
        objc_setAssociatedObject(root, kGlassBGKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        g = nil;
    }
    if (mode == CLDPanelNone) {
        CLDRestoreTrackedFills(root);
        CLDClearFills(root, root.bounds.size, 9, NO, nil);
        [gPanels removeObject:vc];
        return;
    }
    UIView *sheet = (g && g.superview) ? g.superview : CLDPanelSheet(root);
    if (!sheet) return;
    BOOL light = root.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    if (!g) {
        if (mode == CLDPanelGlass) {
            UIVisualEffect *eff = CLDTheme.hasNativeGlass
                ? [CLDTheme glassEffectTint:[UIColor colorWithWhite:light ? 1 : 0 alpha:light ? 0.35 : 0.28] clear:NO interactive:NO]
                : [UIBlurEffect effectWithStyle:light ? UIBlurEffectStyleSystemThinMaterialLight : UIBlurEffectStyleSystemThinMaterialDark];
            g = [[UIVisualEffectView alloc] initWithEffect:eff];
        } else {
            g = [UIView new];
            g.layer.name = @"cld.commentTint";   // «cld.»: the accent tint leaves its colour alone
        }
        g.userInteractionEnabled = NO;
        g.clipsToBounds = YES;
        objc_setAssociatedObject(g, kGlassBGKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(root, kGlassBGKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDPanelPaint(g, mode, light);
    } else {
        CLDPanelPaint(g, mode, light);   // the theme or appearance may have changed
    }
    if (g.superview != sheet) [sheet insertSubview:g atIndex:0];
    else if (sheet.subviews.firstObject != g) [sheet sendSubviewToBack:g];
    g.frame = sheet.bounds;
    g.layer.cornerRadius = MAX(sheet.layer.cornerRadius, 14);
    g.layer.cornerCurve = kCACornerCurveContinuous;
    g.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    NSHashTable<UIView *> *tracked = objc_getAssociatedObject(root, kClearedSetKey);
    if (!tracked) {
        tracked = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(root, kClearedSetKey, tracked, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CLDClearFills(sheet, root.bounds.size, 9, YES, tracked);
    if (!gPanels) gPanels = [NSHashTable weakObjectsHashTable];
    [gPanels addObject:vc];
}

%hook TTKCommentPanelViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDGlassPanel((UIViewController *)self); } @catch (__unused NSException *e) {}
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDGlassPanel((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end

// Cells come and go while the list scrolls: a new one is cleared as it appears.
%hook UITableViewCell
- (void)didMoveToWindow {
    %orig;
    if (CLDPanelModeNow() == CLDPanelNone || !((UIView *)self).window) return;
    @try {
        for (UIResponder *r = ((UIView *)self).nextResponder; r; r = r.nextResponder) {
            if (![NSStringFromClass(r.class) isEqualToString:@"TTKCommentPanelViewController"]) continue;
            UIView *panel = ((UIViewController *)r).view;
            NSHashTable<UIView *> *tracked = objc_getAssociatedObject(panel, kClearedSetKey);
            if (!tracked) {
                tracked = [NSHashTable weakObjectsHashTable];
                objc_setAssociatedObject(panel, kClearedSetKey, tracked, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            CLDClearFills((UIView *)self, panel.bounds.size, 4, YES, tracked);
            break;
        }
    } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    %init;
    // The video's colour moved: open panels flow to it (from the colour on screen now). A panel
    // opened before the first colour, or after the feature was switched, gets it on its next layout.
    [NSNotificationCenter.defaultCenter addObserverForName:CLDAdaptiveDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        for (UIViewController *vc in gPanels.allObjects) {
            if (!vc.isViewLoaded || !vc.view.window) continue;
            UIView *root = vc.view;
            UIView *g = objc_getAssociatedObject(root, kGlassBGKey);
            CLDPanelMode mode = CLDPanelModeNow();
            if (!g || mode == CLDPanelNone || (mode == CLDPanelGlass) != [g isKindOfClass:UIVisualEffectView.class]) {
                [root setNeedsLayout];   // the mode changed: rebuilt on the next layout
                continue;
            }
            BOOL light = root.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
            [UIView animateWithDuration:CLDAdaptiveFlowDuration delay:0
                                options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                             animations:^{ CLDPanelPaint(g, mode, light); } completion:nil];
        }
    }];
    // A style / transparency change reaches open panels at once (including panels behind Settings).
    void (^refreshOpenPanels)(NSNotification *) = ^(__unused NSNotification *n) {
        for (UIViewController *vc in gPanels.allObjects) {
            if (vc.isViewLoaded) [vc.view setNeedsLayout];
        }
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                NSMutableArray<UIViewController *> *q = [NSMutableArray array];
                for (UIViewController *cur = w.rootViewController; cur; cur = cur.presentedViewController) {
                    [q addObject:cur];
                }
                for (NSUInteger i = 0; i < q.count && i < 120; i++) {
                    UIViewController *vc = q[i];
                    if ([NSStringFromClass(vc.class) isEqualToString:@"TTKCommentPanelViewController"] && vc.isViewLoaded) [vc.view setNeedsLayout];
                    [q addObjectsFromArray:vc.childViewControllers];
                }
            }
        }
    };
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:refreshOpenPanels];
    [nc addObserverForName:CLDDesignDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:refreshOpenPanels];
    [nc addObserverForName:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:refreshOpenPanels];
}
