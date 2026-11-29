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

static const void *kCountKey = &kCountKey, *kLastKey = &kLastKey, *kLabelKey = &kLabelKey;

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
    objc_setAssociatedObject(btn, kCountKey, @(n), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(btn, kLastKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UILabel *l = objc_getAssociatedObject(btn, kLabelKey);
    if (!l || l.superview != host) {
        l = [UILabel new];
        l.userInteractionEnabled = NO;
        l.textAlignment = NSTextAlignmentCenter;
        l.font = [UIFont systemFontOfSize:20 weight:UIFontWeightHeavy];
        l.textColor = CLDTheme.shared.accentBright;
        l.layer.shadowColor = UIColor.blackColor.CGColor;
        l.layer.shadowOpacity = 0.35;
        l.layer.shadowRadius = 3;
        l.layer.shadowOffset = CGSizeMake(0, 1);
        [host addSubview:l];
        objc_setAssociatedObject(btn, kLabelKey, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    l.text = [NSString stringWithFormat:@"%ld", (long)n];
    [l sizeToFit];
    CGRect b = btn.frame;
    l.center = CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b) - l.bounds.size.height / 2.0 - 6);
    [host bringSubviewToFront:l];
    [l.layer removeAllAnimations];
    l.alpha = 1;
    l.transform = CGAffineTransformMakeScale(0.6, 0.6);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{ l.transform = CGAffineTransformIdentity; } completion:nil];
    [UIView animateWithDuration:0.45 delay:1.2 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseIn
                     animations:^{ l.alpha = 0; l.transform = CGAffineTransformMakeTranslation(0, -10); } completion:nil];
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
