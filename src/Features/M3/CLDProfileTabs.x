// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Profile tabs with «Новый вид профиля» (feature.m3Profile; owner 0.42, photo 1): TikTok's row
// of tab icons sits on one rounded capsule, and the selected tab gets a tonal pill behind it
// that flows to the next tab with a spring when you switch. TikTok's 2 pt underline is hidden;
// its position still tells which tab is selected (TikTok moves it), so nothing of TikTok's
// tab logic is touched.
// Layout from the owner's dump (0.41): TTKProfileTabBarView → UIScrollView → tab buttons
// (TTKProfileTab*Button, 58–64 × 40) + the underline UIView (48 × 2).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"

static const void *kCapsuleKey = &kCapsuleKey;
static const void *kPillKey = &kPillKey;
static const void *kPillTargetKey = &kPillTargetKey;
static NSHashTable<UIView *> *gTabBars;
static BOOL gStylingTabs = NO;

static BOOL CLDRectsClose(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.5 && fabs(a.origin.y - b.origin.y) < 0.5
        && fabs(a.size.width - b.size.width) < 0.5 && fabs(a.size.height - b.size.height) < 0.5;
}

static BOOL CLDProfileTabsOn(void) { return [CLDSettings.shared boolForKey:@"feature.m3Profile"]; }

static UIColor *CLDTabTone(CGFloat alpha) {
    return [CLDTheme.shared.accentBright colorWithAlphaComponent:alpha];
}

static void CLDStyleProfileTabs(UIView *bar) {
    if (gStylingTabs) return;
    gStylingTabs = YES;
    @try {
        UIScrollView *sv = nil;
        for (UIView *v in bar.subviews) if ([v isKindOfClass:UIScrollView.class]) { sv = (UIScrollView *)v; break; }
        UIView *capsule = objc_getAssociatedObject(bar, kCapsuleKey), *pill = objc_getAssociatedObject(bar, kPillKey);
        // 0.61 (owner's photo: the tab capsule sat right on the grid): the whole bar a few points up.
        CGAffineTransform lift = sv && CLDProfileTabsOn() ? CGAffineTransformMakeTranslation(0, -4) : CGAffineTransformIdentity;
        if (!CGAffineTransformEqualToTransform(bar.transform, lift)) bar.transform = lift;
        if (!sv || !CLDProfileTabsOn()) {
            [capsule removeFromSuperview];
            [pill removeFromSuperview];
            objc_setAssociatedObject(bar, kCapsuleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(bar, kPillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            for (UIView *v in sv.subviews) {
                if ([NSStringFromClass(v.class) containsString:@"ScrollIndicator"]) continue;
                if (v.bounds.size.height <= 3 && v.bounds.size.width >= 20 && v.bounds.size.width < sv.bounds.size.width * 0.6) v.alpha = 1;
            }
            objc_setAssociatedObject(bar, kPillTargetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
        if (!gTabBars) gTabBars = [NSHashTable weakObjectsHashTable];
        [gTabBars addObject:bar];
        NSMutableArray<UIView *> *buttons = [NSMutableArray array];
        UIView *underline = nil;
        for (UIView *v in sv.subviews) {
            if (v == capsule || v == pill) continue;
            NSString *n = NSStringFromClass(v.class);
            if ([n containsString:@"ScrollIndicator"]) continue;
            if ([n hasPrefix:@"TTKProfileTab"] && [n hasSuffix:@"Button"]) [buttons addObject:v];
            else if (v.bounds.size.height <= 3 && v.bounds.size.width >= 20 && v.bounds.size.width < sv.bounds.size.width * 0.6) underline = v;
        }
        if (buttons.count < 2) return;
        CGRect all = CGRectNull;
        for (UIView *b in buttons) all = CGRectUnion(all, b.frame);
        if (!capsule) {
            capsule = [UIView new];
            capsule.userInteractionEnabled = NO;
            capsule.layer.name = @"cld.tabCapsule";
            capsule.layer.cornerCurve = kCACornerCurveContinuous;
            objc_setAssociatedObject(bar, kCapsuleKey, capsule, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            pill = [UIView new];
            pill.userInteractionEnabled = NO;
            pill.layer.name = @"cld.tabPill";
            pill.layer.cornerCurve = kCACornerCurveContinuous;
            objc_setAssociatedObject(bar, kPillKey, pill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (capsule.superview != sv) [sv insertSubview:capsule atIndex:0];
        if (pill.superview != sv) [sv insertSubview:pill aboveSubview:capsule];
        CGFloat h = MIN(all.size.height, 40);
        CGRect capFrame = CGRectMake(CGRectGetMinX(all) - 6, CGRectGetMidY(all) - h / 2, all.size.width + 12, h);
        if (!CLDRectsClose(capsule.frame, capFrame)) {
            capsule.frame = capFrame;
            capsule.layer.cornerRadius = h / 2;
        }
        capsule.backgroundColor = CLDTabTone(0.10);
        pill.backgroundColor = CLDTabTone(0.26);
        if (underline && underline.alpha > 0.001) underline.alpha = 0;
        // The selected tab: the button under TikTok's (now invisible) underline.
        UIView *sel = buttons.firstObject;
        if (underline) {
            CGFloat best = CGFLOAT_MAX;
            for (UIView *b in buttons) {
                CGFloat d = fabs(CGRectGetMidX(b.frame) - CGRectGetMidX(underline.frame));
                if (d < best) { best = d; sel = b; }
            }
        }
        CGRect target = CGRectInset(CGRectMake(sel.frame.origin.x, CGRectGetMinY(capFrame), sel.frame.size.width, h), -2, 3);
        pill.layer.cornerRadius = target.size.height / 2;
        if (CGRectIsEmpty(pill.frame)) {
            pill.frame = target;
            objc_setAssociatedObject(bar, kPillTargetKey, [NSValue valueWithCGRect:target], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
        // Deduplicate against last committed animation target (0.5 pt tolerance): prevents restarting
        // the pill animation on every pixel TikTok slides underline during Reposts <-> Videos swipes!
        NSValue *lastTarget = objc_getAssociatedObject(bar, kPillTargetKey);
        if (lastTarget && CLDRectsClose(lastTarget.CGRectValue, target)) return;
        objc_setAssociatedObject(bar, kPillTargetKey, [NSValue valueWithCGRect:target], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (CLDRectsClose(pill.frame, target)) return;
        [UIView animateWithDuration:0.34 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.25
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ pill.frame = target; } completion:nil];
    } @finally {
        gStylingTabs = NO;
    }
}

%hook TTKProfileTabBarView
- (void)layoutSubviews {
    %orig;
    @try { CLDStyleProfileTabs((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// The underline moves on a tab switch without a layout pass of the bar: follow its moves.
%hook UIView
- (void)setFrame:(CGRect)frame {
    %orig;
    if (frame.size.height > 3 || frame.size.height <= 0) return;
    UIView *sv = ((UIView *)self).superview;
    UIView *bar = sv.superview;
    if (![sv isKindOfClass:UIScrollView.class] || !objc_getAssociatedObject(bar, kPillKey)) return;
    @try { CLDStyleProfileTabs(bar); } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        for (UIView *bar in gTabBars.allObjects) CLDStyleProfileTabs(bar);
    }];
}
