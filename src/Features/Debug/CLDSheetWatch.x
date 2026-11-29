// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Is a system sheet (Files / share / photo or colour picker) on screen? Used by the always-running
// effects (konatas, burn-in shift, background re-sync) to stand still meanwhile.
// 0.62 (owner: «весь хлам с проводником убрать»): no hooks any more — no presentation hook, no
// touch watching. Just a cheap look at what the key window currently presents.
#import <UIKit/UIKit.h>
#import "CLDBurnInGuard.h"

static BOOL CLDIsSystemSheet(UIViewController *vc) {
    if ([vc isKindOfClass:UIDocumentPickerViewController.class] || [vc isKindOfClass:UIActivityViewController.class] ||
        [vc isKindOfClass:UIColorPickerViewController.class] || [vc isKindOfClass:UIImagePickerController.class]) return YES;
    NSString *n = NSStringFromClass(vc.class);
    return [n hasPrefix:@"PH"] || [n containsString:@"Remote"] || [n containsString:@"ShareSheet"] || [n hasPrefix:@"SF"] || [n hasPrefix:@"MF"];
}

// 0.69: the one presentation hook — a system window about to show makes the burn-in shift let go of
// the window first (see CLDBurnInGuard -holdForSheet). One class check per presentation, nothing else.
%hook UIViewController
- (void)presentViewController:(UIViewController *)vc animated:(BOOL)animated completion:(void (^)(void))completion {
    @try { if (vc && CLDIsSystemSheet(vc)) [CLDBurnInGuard.shared holdForSheet]; } @catch (__unused NSException *e) {}
    %orig;
}
%end

BOOL CLDSystemSheetUp(void) {
    if (!NSThread.isMainThread) return NO;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (!w.isKeyWindow) continue;
            for (UIViewController *vc = w.rootViewController.presentedViewController; vc; vc = vc.presentedViewController)
                if (!vc.isBeingDismissed && CLDIsSystemSheet(vc)) return YES;
        }
    }
    return NO;
}

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
