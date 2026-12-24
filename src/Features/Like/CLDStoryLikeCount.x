// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Счётчик лайков истории» (story.likeCount, on by default; 2.1.4, owner: «когда лайкаешь чью-то историю, над кнопкой
// лайка появляется число — сколько раз лайков поставили, потом оно плавно пропадает»). Every tap of TikTok's story
// like button (TTKStoryLikeButton -buttonClicked:) counts; the number pops up above the button in the accent and
// fades out 1.2 s after the last tap. A pause of 2 s starts the count again from 1.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"

static const void *kCountKey = &kCountKey, *kLastKey = &kLastKey, *kLabelKey = &kLabelKey, *kGenKey = &kGenKey;

static BOOL CLDStoryCountOn(void) {
    id v = [CLDSettings.shared objectForKey:@"story.likeCount"];
    return !v || [v boolValue];
}

static void CLDStoryLikePop(UIView *btn) {
    UIView *host = btn.superview;
    if (!host || !btn.window) return;
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *last = objc_getAssociatedObject(btn, kLastKey);
    NSInteger n = (last && now - last.doubleValue < 2.0) ? [objc_getAssociatedObject(btn, kCountKey) integerValue] + 1 : 1;
    NSUInteger gen = [objc_getAssociatedObject(btn, kGenKey) unsignedIntegerValue] + 1;
    objc_setAssociatedObject(btn, kCountKey, @(n), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(btn, kLastKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(btn, kGenKey, @(gen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UILabel *l = objc_getAssociatedObject(btn, kLabelKey);
    if (!l || l.superview != host) {
        [l removeFromSuperview];
        l = [UILabel new];
        l.userInteractionEnabled = NO;
        l.textAlignment = NSTextAlignmentCenter;
        l.font = [UIFont systemFontOfSize:20 weight:UIFontWeightHeavy];
        l.layer.shadowColor = UIColor.blackColor.CGColor;
        l.layer.shadowOpacity = 0.35;
        l.layer.shadowRadius = 3;
        l.layer.shadowOffset = CGSizeMake(0, 1);
        [host addSubview:l];
        objc_setAssociatedObject(btn, kLabelKey, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    l.textColor = CLDTheme.shared.accentBright;
    [l.layer removeAllAnimations];
    l.transform = CGAffineTransformIdentity;
    l.text = [NSString stringWithFormat:@"%ld", (long)n];
    [l sizeToFit];
    CGRect b = btn.frame;
    l.center = CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b) - l.bounds.size.height / 2.0 - 6);
    if (host.subviews.lastObject != l) [host bringSubviewToFront:l];
    l.alpha = 1;
    l.transform = CGAffineTransformMakeScale(0.6, 0.6);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ l.transform = CGAffineTransformIdentity; } completion:nil];
    __weak UIView *wbtn = btn;
    __weak UILabel *wl = l;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *sb = wbtn;
        UILabel *sl = wl;
        if (!sb || !sl || [objc_getAssociatedObject(sb, kGenKey) unsignedIntegerValue] != gen) return;
        [UIView animateWithDuration:0.45 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ sl.alpha = 0; sl.transform = CGAffineTransformMakeTranslation(0, -10); } completion:nil];
    });
}

%hook TTKStoryLikeButton
- (void)buttonClicked:(id)sender {
    %orig;
    @try { if (CLDStoryCountOn()) CLDStoryLikePop((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("TTKStoryLikeButton")) %init;
}
