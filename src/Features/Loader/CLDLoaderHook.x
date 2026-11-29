// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Loader — TikTok's loading indicators are replaced by CLDMorphLoader.
//
// Surfaces (class-dump 47.5.0), both TUXLoadingView (-startLoading / -stopLoading):
//   TUXDualBallLoadingIndicator  the red/blue two-ball loader (lists, comments, profile…)
//                                — its ball layers are hidden, ours sits on top.
//   TUXSpinner                   the icon spinner — its subviews/sublayers are hidden.
// Our view lives as the indicator's subview, so it shows, hides and moves exactly when
// TikTok's own one does. Gated by feature.loader (ON by default); turning it off
// restores the original look on the next layout.
// VERIFY ON DEVICE: other loaders (Lottie-based pull-to-refresh, feed bottom line) are
// separate classes and keep TikTok's look.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDMorphLoader.h"

static const void *kLoaderKey = &kLoaderKey;

static CLDMorphLoader *CLDLoaderFor(UIView *host, BOOL create) {
    CLDMorphLoader *l = objc_getAssociatedObject(host, kLoaderKey);
    if (!l && create) {
        l = [[CLDMorphLoader alloc] initWithFrame:host.bounds];
        objc_setAssociatedObject(host, kLoaderKey, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return l;
}

// Hide (or restore) everything TikTok draws in the host except our loader. `hidden`,
// not opacity: TikTok's own ball animations may animate opacity and would show through.
// Only layers we hid are restored.
static const void *kHiddenKey = &kHiddenKey;
static void CLDHideOriginal(UIView *host, BOOL hide, CLDMorphLoader *mine) {
    NSHashTable *ours = objc_getAssociatedObject(host, kHiddenKey);
    if (hide) {
        if (!ours) {
            ours = [NSHashTable weakObjectsHashTable];
            objc_setAssociatedObject(host, kHiddenKey, ours, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        for (CALayer *sub in host.layer.sublayers) {
            if (sub == mine.layer || sub.hidden) continue;
            sub.hidden = YES;
            [ours addObject:sub];
        }
    } else {
        for (CALayer *sub in ours.allObjects) sub.hidden = NO;
        [ours removeAllObjects];
    }
}

static void CLDLoaderLayout(UIView *host, BOOL animating) {
    BOOL on = [CLDSettings.shared boolForKey:@"feature.loader"];
    CLDMorphLoader *l = CLDLoaderFor(host, on);
    if (!on) {
        if (l) { [l stopAnimating]; [l removeFromSuperview]; CLDHideOriginal(host, NO, l); }
        return;
    }
    if (l.superview != host) [host addSubview:l];
    // Some hosts (search results) span the whole page; the shape keeps a loader's size,
    // centred, instead of growing with them.
    CGFloat side = MIN(MIN(host.bounds.size.width, host.bounds.size.height), 44.0);
    l.frame = CGRectMake((host.bounds.size.width - side) / 2.0, (host.bounds.size.height - side) / 2.0, side, side);
    CLDHideOriginal(host, YES, l);
    if (animating) [l startAnimating];
}

static void CLDLoaderStart(UIView *host) {
    if (![CLDSettings.shared boolForKey:@"feature.loader"]) return;
    CLDLoaderLayout(host, YES);
}

static void CLDLoaderStop(UIView *host) {
    [CLDLoaderFor(host, NO) stopAnimating];
}

%hook TUXDualBallLoadingIndicator
- (void)layoutSubviews {
    %orig;
    @try { CLDLoaderLayout((UIView *)self, [[(id)self valueForKey:@"animating"] boolValue]); } @catch (__unused NSException *e) {}
}
- (void)startLoading {
    %orig;
    @try { CLDLoaderStart((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)stopLoading {
    %orig;
    @try { CLDLoaderStop((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

%hook TUXSpinner
- (void)layoutSubviews {
    %orig;
    @try { CLDLoaderLayout((UIView *)self, NO); } @catch (__unused NSException *e) {}
}
- (void)startLoading {
    %orig;
    @try { CLDLoaderStart((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)stopLoading {
    %orig;
    @try { CLDLoaderStop((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
