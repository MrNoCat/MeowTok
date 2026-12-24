// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Описание по кнопке ⓘ» (feature.descInfo, owner 0.42): on every video the caption is hidden
// and a small ⓘ sits where it starts; a tap shows the caption (and hides the button). The
// next video — another caption text in the reused label — starts hidden again.
// TikTok's label keeps its place in the layout (alpha only), so nothing else moves.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"

static const void *kInfoBtnKey = &kInfoBtnKey;   // on the label: our button
static const void *kShownKey = &kShownKey;       // on the label: the caption the user opened
static NSHashTable<UIView *> *gDescLabels;       // weak set of tracked caption labels for live settings toggle

static BOOL CLDDescInfoOn(void) { return [CLDSettings.shared boolForKey:@"feature.descInfo"]; }

static NSString *CLDCaptionOf(UIView *l) {
    id t = nil;
    @try { t = [l valueForKey:@"text"]; } @catch (__unused NSException *e) {}
    if ([t isKindOfClass:NSAttributedString.class]) t = [(NSAttributedString *)t string];
    return [t isKindOfClass:NSString.class] ? t : @"";
}

@interface CLDDescInfoButton : UIButton
@property (nonatomic, weak) UIView *label;
@end
@implementation CLDDescInfoButton
- (void)tapped {
    UIView *l = self.label;
    if (!l) return;
    objc_setAssociatedObject(l, kShownKey, CLDCaptionOf(l), OBJC_ASSOCIATION_COPY_NONATOMIC);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [UIView animateWithDuration:0.25 animations:^{ l.alpha = 1; self.alpha = 0; } completion:^(BOOL f) {
        if (f && self.alpha < 0.1) self.hidden = YES;
    }];
}
@end

static void CLDDescInfoApply(UIView *l) {
    CLDDescInfoButton *b = objc_getAssociatedObject(l, kInfoBtnKey);
    if (!l.superview) {
        [b removeFromSuperview];
        return;
    }
    NSString *text = CLDCaptionOf(l);
    NSString *shown = objc_getAssociatedObject(l, kShownKey);
    // Another video in the reused label — not the same caption opened with «…ещё» (owner 0.46:
    // expanding it hid the caption again): the same video shares the caption's start.
    NSString *head = shown.length > 24 ? [shown substringToIndex:24] : shown;
    NSString *head2 = text.length > 24 ? [text substringToIndex:24] : text;
    if (shown && ![text hasPrefix:head] && ![shown hasPrefix:head2]) {
        shown = nil;
        objc_setAssociatedObject(l, kShownKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    BOOL hide = CLDDescInfoOn() && text.length && l.superview && l.window && !shown;
    if (!hide) {
        if (b && !b.hidden) { [b.layer removeAllAnimations]; b.hidden = YES; if (l.alpha < 0.99) l.alpha = 1; }
        return;
    }
    if (!b) {
        b = [CLDDescInfoButton buttonWithType:UIButtonTypeSystem];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
        [b setImage:[UIImage systemImageNamed:@"info.circle.fill" withConfiguration:cfg] forState:UIControlStateNormal];
        b.tintColor = [UIColor colorWithWhite:1 alpha:0.92];
        b.layer.shadowColor = UIColor.blackColor.CGColor;
        b.layer.shadowOpacity = 0.35;
        b.layer.shadowRadius = 3;
        b.layer.shadowOffset = CGSizeMake(0, 1);
        b.label = l;
        [b addTarget:b action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(l, kInfoBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!gDescLabels) gDescLabels = [NSHashTable weakObjectsHashTable];
    [gDescLabels addObject:l];
    if (b.superview != l.superview) [l.superview addSubview:b];
    if (l.superview.subviews.lastObject != b) [l.superview bringSubviewToFront:b];
    [b.layer removeAllAnimations];
    b.hidden = NO;
    b.alpha = 1;
    b.frame = CGRectMake(CGRectGetMinX(l.frame) - 4, CGRectGetMinY(l.frame) - 3, 26, 26);
    l.alpha = 0;
}

%hook AWEPlayInteractionDescriptionLabel
- (void)layoutSubviews {
    %orig;
    @try { CLDDescInfoApply((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    @try { CLDDescInfoApply((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setAlpha:(CGFloat)alpha {
    // TikTok fades its caption in on its own; while ours is closed it stays hidden.
    UIView *btn = objc_getAssociatedObject(self, kInfoBtnKey);
    NSString *shown = objc_getAssociatedObject(self, kShownKey);
    NSString *cap = CLDCaptionOf((UIView *)self);
    BOOL same = shown.length && ([cap hasPrefix:shown.length > 24 ? [shown substringToIndex:24] : shown] ||
                                 [shown hasPrefix:cap.length > 24 ? [cap substringToIndex:24] : cap]);
    if (CLDDescInfoOn() && alpha > 0 && btn && !btn.hidden && !same) alpha = 0;
    %orig(alpha);
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        for (UIView *l in gDescLabels.allObjects) CLDDescInfoApply(l);
    }];
}
