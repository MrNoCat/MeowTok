// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Fill screen — tall (≈9:16) feed videos are aspect-FILLED instead of letterboxed,
// so TikTok's black bands above/below the picture go away.
//
// TTKFeedInteractionPlayerContainerElement -p_effectivePlayerScalingMode picks the
// player's mode per video. Only "aspect fit" (1, MPMovieScalingMode/TTVideoEngine
// numbering) is turned into "aspect fill" (2), and only when the video is at least
// 1.6× taller than wide — landscape / square videos keep their letterbox (filling
// them would crop most of the picture).
//
// Letterboxed videos get their bands painted by TikTok with blurred, mirrored crops of
// the cover (topImageGaussianBlurView / bottomImageGaussianBlurView). Once the video is
// filled those crops sit over / under the zoomed picture and read as a second copy of
// the video (the "doubled" feed frame, and the blurred patch under the comment / sticker
// panel), so they are hidden while this element fills — and shown again if it stops.
//
// Always on since 0.3 (feature.fillVideo, no longer in the menu).
// VERIFY ON DEVICE: the enum numbering (an unexpected value is passed through
// untouched), and the band right under the status bar — if TikTok places the
// player container below it, that band is layout, not scaling, and stays.
#import <UIKit/UIKit.h>
#import "CLDSettings.h"

#import <objc/runtime.h>
#import "CLDSafeKV.h"

static const NSInteger kAspectFit = 1, kAspectFill = 2;
static const void *kFillingKey = &kFillingKey;   // on the element: we turned fit into fill

static void CLDBandViews(id el, BOOL filling) {
    for (NSString *k in @[@"topImageGaussianBlurView", @"bottomImageGaussianBlurView"]) {
        UIView *v = nil;
        @try { v = CLDSafeKV(el, k); } @catch (__unused NSException *e) {}
        if (![v isKindOfClass:UIView.class]) continue;
        if (filling) v.hidden = YES;
        else if (objc_getAssociatedObject(el, kFillingKey)) v.hidden = NO;   // only undo our own hiding
    }
    objc_setAssociatedObject(el, kFillingKey, filling ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%hook TTKFeedInteractionPlayerContainerElement
- (NSInteger)p_effectivePlayerScalingMode {
    NSInteger mode = %orig;
    BOOL fill = NO;
    if (mode == kAspectFit && [CLDSettings.shared boolForKey:@"feature.fillVideo"]) {
        @try {
            id v = [(id)self valueForKey:@"videoSize"];
            CGSize s = [v isKindOfClass:NSValue.class] ? [v CGSizeValue] : CGSizeZero;
            fill = s.width > 1 && s.height / s.width >= 1.6;
        } @catch (__unused NSException *e) {}
    }
    CLDBandViews(self, fill);
    return fill ? kAspectFill : mode;
}
// The band views are (re)built and laid out here; hide them again after TikTok does.
- (void)p_updateCoverImageFrameForDynamicLayout {
    %orig;
    if (objc_getAssociatedObject(self, kFillingKey)) CLDBandViews(self, YES);
}
%end

// On the widest phones (14/15/16 Pro Max, Plus: 428–440 pt) the right-hand buttons sat flush
// with the screen edge (owner, 0.19). They move in a little; the touch areas move with them.
// VERIFY ON DEVICE: owner's 14 Pro Max — no dump of it yet.
%hook TTKFeedRightInteractionStackView
- (void)layoutSubviews {
    %orig;
    UIView *v = (UIView *)self;
    CGFloat w = v.window ? v.window.bounds.size.width : UIScreen.mainScreen.bounds.size.width;
    CGAffineTransform want = w >= 428 ? CGAffineTransformMakeTranslation(-8, 0) : CGAffineTransformIdentity;
    if (!CGAffineTransformEqualToTransform(v.transform, want) && (CGAffineTransformIsIdentity(v.transform) || v.transform.tx == -8))
        v.transform = want;
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
