// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «смехуятинка🤝🤣🥶» (2.1.19, owner): three jokes, on the reference mod's mechanisms in the mod's own code.
//
// «Лаги» (fun.lags): «бешеные лаги, которые работают только в разделе рекомендации». Not a real hang: while the For You
// feed is on screen, a still picture of the screen is laid over it for 0.35–1.2 s (taps go nowhere), then it lives for
// 0.09–0.26 s, then freezes again. After 4.5–7 s a system-like alert asks what to do: «Закрыть» closes TikTok and
// switches the joke off, «Подождать» goes on for another 5.5–9 s, «Исправить» switches it off. Anywhere else than For You
// (other feeds, profiles, chats, the mod's menu) nothing happens. Which feed TikTok shows is read from its feed container
// (AWEFeedContainerViewController: the current tab's name / channel; failing that, the brightest title of its top tabs).
//
// «Скримеры» (fun.screamer): at a random moment (how often: «редко» 15–40 min, «иногда» 4–12 min, «часто» 1–2 min) a
// picture stretched to the screen's edges jumps out (0.3 → 1.25 in 0.16 s, then settles to 1.1) with a loud sound, for
// 1.3 s or until a tap. The konata and its sound by default, your own photo or sound if picked. «Показать сейчас» in the
// menu is the preview.
//
// «Аварийка» (fun.avariyka): a fake «emergency update» card, the owner's own picture (the dark one on TikTok's dark theme,
// the light one on the light), comes up in the middle of the screen a minute or two after TikTok is opened and then
// every 1.25–3 min. Its cross counts down five seconds and only then closes it; the card's button does nothing.
//
// None of them runs while the keyboard is up or TikTok is in the background; the screamer and the card wait for the mod's
// menu to close.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDFiles.h"
#import "CLDLoc.h"
#import "CLDPickerHost.h"

UIImage *CLDKonataBuiltinImage(void);
NSData *CLDKonataBuiltinSound(void);
BOOL CLDModDisabled(void);

static BOOL gKeyboard;

#pragma mark - lags

static __weak UIViewController *gFeedContainer;

static NSSet<NSString *> *CLDForYouNames(void) {
    static NSSet *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        s = [NSSet setWithArray:@[@"рекомендации", @"для вас", @"for you", @"для тебе", @"рекомендації", @"для цябе", @"рэкамендацыі"]];
    });
    return s;
}

// The top tab TikTok shows as chosen: the most opaque of its tab titles near the top of the feed.
static NSString *CLDBrightestTopTab(UIView *root) {
    if (!root) return nil;
    NSString *best = nil; CGFloat bestA = -1;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 600; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05) continue;
        if ([v isKindOfClass:UILabel.class]) {
            CGRect w = [v convertRect:v.bounds toView:nil];
            NSString *t = [((UILabel *)v).text.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (t.length && t.length < 24 && CGRectGetMinY(w) >= 0 && CGRectGetMinY(w) < 150) {
                CGFloat a = ((UILabel *)v).textColor ? CGColorGetAlpha(((UILabel *)v).textColor.CGColor) : 1.0;
                for (UIView *p = v; p && p != root; p = p.superview) a *= p.alpha;
                if (a > bestA + 0.05) { bestA = a; best = t; }
            }
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return best;
}

static BOOL CLDOnForYouNow(void);
// Asked many times a second while the lags run: the answer is kept for half a second.
static BOOL CLDOnForYou(void) {
    static CFTimeInterval at;
    static BOOL last;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - at < 0.5) return last;
    at = now;
    last = CLDOnForYouNow();
    return last;
}
static BOOL CLDOnForYouNow(void) {
    UIViewController *c = gFeedContainer;
    if (!c || !c.isViewLoaded || !c.view.window || c.view.hidden) return NO;
    CGRect onScreen = [c.view convertRect:c.view.bounds toView:nil];
    if (!CGRectIntersectsRect(onScreen, c.view.window.bounds) || onScreen.size.width < c.view.window.bounds.size.width * 0.8) return NO;
    if (c.presentedViewController) return NO;   // comments, share panel, a profile over it
    // Pure UIKit tab detection — avoids private TikTok 48.0.0 selectors that can crash under objc_msgSend.
    NSString *tab = CLDBrightestTopTab(c.view.window);
    if (!tab) tab = CLDBrightestTopTab(c.view);
    return tab && [CLDForYouNames() containsObject:tab];
}

static UIViewController *CLDPrankTop(void);
static BOOL CLDPrankMenuOpen(void);

// One session of lags: a still of the screen over it, on and off, and the alert now and then.
static UIView *gLagCover;
static __weak UIAlertController *gLagAlert;
static __weak UIView *gLagShiftedView;
static CFTimeInterval gLagNext, gLagAlertAt, gLagIdleCheckAt;
static BOOL gLagFrozen;

static double CLDPrankBetween(double lo, double hi) { return lo + (hi - lo) * (arc4random_uniform(10000) / 10000.0); }

static void CLDLagKillScrollMomentum(UIView *root) {
    if (!root) return;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 240; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if ([v isKindOfClass:UIScrollView.class]) {
            UIScrollView *sv = (UIScrollView *)v;
            if (sv.isDecelerating || sv.isDragging) {
                [sv setContentOffset:sv.contentOffset animated:NO];
            }
        }
        if (v.subviews.count) [q addObjectsFromArray:v.subviews];
    }
}

static void CLDLagThaw(void) {
    [gLagCover removeFromSuperview];
    gLagCover = nil;
    UIView *sv = gLagShiftedView;
    gLagShiftedView = nil;
    if (sv && !CGAffineTransformIsIdentity(sv.transform)) {
        sv.transform = CGAffineTransformIdentity;
    }
    UIViewController *c = gFeedContainer;
    if (c && c.isViewLoaded && c.view != sv && !CGAffineTransformIsIdentity(c.view.transform)) {
        c.view.transform = CGAffineTransformIdentity;
    }
    gLagFrozen = NO;
}
static void CLDLagStop(void) {
    CLDLagThaw();
    gLagNext = gLagAlertAt = 0;
    UIAlertController *al = gLagAlert;
    if (al.presentingViewController) [al dismissViewControllerAnimated:NO completion:nil];
    gLagAlert = nil;
}

static UIWindow *CLDPrankKeyWindow(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) return w;
    }
    return nil;
}

static void CLDLagAsk(void) {
    UIViewController *top = CLDPrankTop();
    if (!top || gLagAlert || top.presentedViewController || !top.view.window) { CLDLagThaw(); return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:CLDL(@"TikTok не отвечает")
                                                               message:CLDL(@"Подождать, пока приложение очнётся, или закрыть его?")
                                                        preferredStyle:UIAlertControllerStyleAlert];
    // Lift the lag touch-blocking cover before presenting the alert so the dialog buttons remain tappable.
    CLDLagThaw();
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Закрыть") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x) {
        [CLDSettings.shared setBool:NO forKey:@"fun.lags"];   // saved before TikTok goes, so it does not come back on
        CLDLagStop();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ exit(0); });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Подождать") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
        gLagAlert = nil;
        CLDLagThaw();
        CFTimeInterval now = CACurrentMediaTime();
        gLagNext = now + 0.4;
        gLagAlertAt = now + CLDPrankBetween(5.5, 9.0);
    }]];
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Исправить") style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *x) {
        [CLDSettings.shared setBool:NO forKey:@"fun.lags"];
        CLDLagStop();
    }]];
    gLagAlert = a;
    [top presentViewController:a animated:YES completion:nil];
}

static void CLDLagTick(void) {
    if (![CLDSettings.shared boolForKey:@"fun.lags"]) { if (gLagCover || gLagAlert || gLagNext) CLDLagStop(); return; }
    UIAlertController *activeAlert = gLagAlert;
    if (activeAlert && activeAlert.presentingViewController) return;   // the question is up
    if (activeAlert && !activeAlert.presentingViewController) gLagAlert = nil;
    CFTimeInterval now = CACurrentMediaTime();
    if (!gLagFrozen && !gLagNext && now - gLagIdleCheckAt < 1.0) return;
    if (!gLagFrozen && !gLagNext) gLagIdleCheckAt = now;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || gKeyboard || CLDPrankMenuOpen() || !CLDOnForYou()) {
        if (gLagCover || gLagNext) CLDLagStop();
        return;
    }
    if (!gLagNext) { gLagNext = now + 0.6; gLagAlertAt = now + CLDPrankBetween(4.5, 7.0); return; }
    if (now >= gLagAlertAt) { if (!gLagCover) gLagNext = now; else { CLDLagAsk(); return; } }
    if (now < gLagNext) return;
    if (gLagFrozen) {
        CLDLagThaw();
        gLagNext = now + CLDPrankBetween(0.09, 0.26);
        return;
    }
    UIWindow *w = CLDPrankKeyWindow();
    if (!w) { gLagNext = now + 0.3; return; }
    // Safe touch-blocking lag overlay (never calls snapshotViewAfterScreenUpdates: on a live Metal video window).
    UIView *still = [[UIView alloc] initWithFrame:w.bounds];
    still.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    still.backgroundColor = [UIColor colorWithWhite:0 alpha:0.08];
    still.userInteractionEnabled = YES;   // a frozen screen takes no taps or swipes
    UIActivityIndicatorView *spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    spin.color = [UIColor colorWithWhite:1 alpha:0.85];
    spin.center = CGPointMake(CGRectGetMidX(still.bounds), CGRectGetMidY(still.bounds));
    spin.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [spin startAnimating];
    [still addSubview:spin];
    [w addSubview:still];
    UIViewController *c = gFeedContainer;
    if (c && c.isViewLoaded) {
        CLDLagKillScrollMomentum(c.view);
        CGFloat dx = (arc4random_uniform(2) ? 1.5 : -1.5);
        c.view.transform = CGAffineTransformMakeTranslation(dx, 0);
        gLagShiftedView = c.view;
    }
    gLagCover = still;
    gLagFrozen = YES;
    gLagNext = now + CLDPrankBetween(0.35, 1.2);
    static int told;
    if (told++ < 2) CLDLog(@"lags: frozen over For You");
}

%hook AWEFeedContainerViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    gFeedContainer = (UIViewController *)self;
}
- (void)viewDidLayoutSubviews {
    %orig;
    if (!gFeedContainer) gFeedContainer = (UIViewController *)self;
}
%end

#pragma mark - screamers

static NSURL *CLDScreamerFile(NSString *key) {
    NSString *name = [CLDSettings.shared objectForKey:key];
    if (![name isKindOfClass:NSString.class] || !name.length) return nil;
    NSURL *u = [CLDFilesDir(@"screamer") URLByAppendingPathComponent:name];
    return [NSFileManager.defaultManager fileExistsAtPath:u.path] ? u : nil;
}
BOOL CLDScreamerHasImage(void) { return CLDScreamerFile(@"screamer.image") != nil; }
UIImage *CLDScreamerPreviewImage(void) {
    NSURL *u = CLDScreamerFile(@"screamer.image");
    UIImage *img = u ? [UIImage imageWithContentsOfFile:u.path] : nil;
    return img ?: CLDKonataBuiltinImage();
}
BOOL CLDScreamerHasSound(void) { return CLDScreamerFile(@"screamer.sound") != nil; }

static UIWindow *gScreamWindow;
static AVAudioPlayer *gScreamPlayer;
static CFAbsoluteTime gNextScream;

static void CLDScreamClose(void) {
    UIWindow *w = gScreamWindow;
    if (!w) return;
    gScreamWindow = nil;
    [UIView animateWithDuration:0.18 animations:^{ w.alpha = 0; } completion:^(__unused BOOL f) {
        w.hidden = YES;
        w.rootViewController = nil;
        w.windowScene = nil;
    }];
    [gScreamPlayer stop];
    gScreamPlayer = nil;
}

@interface CLDScreamTarget : NSObject
@end
@implementation CLDScreamTarget
+ (void)tap { CLDScreamClose(); }
@end

void CLDScreamerShowNow(void) {
    if (gScreamWindow) return;
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) { scene = (UIWindowScene *)s; break; }
    if (!scene) return;
    NSURL *iu = CLDScreamerFile(@"screamer.image");
    UIImage *img = iu ? [UIImage imageWithContentsOfFile:iu.path] : nil;
    if (!img) img = CLDKonataBuiltinImage();
    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.accessibilityIdentifier = @"cld.prank.win";
    w.windowLevel = UIWindowLevelAlert + 950;
    w.backgroundColor = UIColor.blackColor;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.blackColor;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.frame = vc.view.bounds;
    iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    iv.contentMode = UIViewContentModeScaleToFill;   // stretched to the edges: that is the whole look of it
    iv.clipsToBounds = YES;
    [vc.view addSubview:iv];
    [vc.view addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:CLDScreamTarget.class action:@selector(tap)]];
    w.rootViewController = vc;
    w.hidden = NO;
    gScreamWindow = w;
    // it jumps at you: 0.3 → 1.25 in 0.16 s, then settles to 1.1 for the rest of its 1.3 s
    iv.transform = CGAffineTransformMakeScale(0.3, 0.3);
    [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        iv.transform = CGAffineTransformMakeScale(1.25, 1.25);
    } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:1.14 delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
            iv.transform = CGAffineTransformMakeScale(1.1, 1.1);
        } completion:nil];
    }];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy] impactOccurred];
    NSURL *su = CLDScreamerFile(@"screamer.sound");
    NSData *snd = (su ? [NSData dataWithContentsOfURL:su] : nil) ?: CLDKonataBuiltinSound();
    NSError *err = nil;
    if (snd.length) {
        gScreamPlayer = [[AVAudioPlayer alloc] initWithData:snd error:&err];
        gScreamPlayer.volume = 1.0;
        [gScreamPlayer prepareToPlay];
        [gScreamPlayer play];
    }
    if (!gScreamPlayer) CLDLog(@"screamer: no sound (%@)", err.localizedDescription);
    CLDLog(@"screamer: shown (%@, %@)", iu ? @"own picture" : @"konata", su ? @"own sound" : @"konata sound");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gScreamWindow == w) CLDScreamClose();
    });
}

static NSTimeInterval CLDScreamGap(void) {
    NSInteger often = [CLDSettings.shared integerForKey:@"screamer.often"];
    double lo = often == 2 ? 60 : often == 1 ? 240 : 900, hi = often == 2 ? 120 : often == 1 ? 720 : 2400;
    return lo + (hi - lo) * (arc4random_uniform(10000) / 10000.0);
}

static void CLDScreamTick(void) {
    if (![CLDSettings.shared boolForKey:@"fun.screamer"]) { gNextScream = 0; return; }
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || gKeyboard || CLDPrankMenuOpen()) return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!gNextScream) { gNextScream = now + CLDScreamGap(); return; }
    if (now < gNextScream) return;
    gNextScream = now + CLDScreamGap();
    CLDScreamerShowNow();
}

#pragma mark - avariyka

static UIViewController *CLDPrankTop(void) {
    UIViewController *top = CLDPrankKeyWindow().rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}
// The mod's own menu (or a sheet of it) is up: the jokes wait, the menu stays usable — its switches included.
static BOOL CLDPrankMenuOpen(void) {
    for (UIViewController *v = CLDPrankKeyWindow().rootViewController; v; v = v.presentedViewController) {
        UIViewController *x = [v isKindOfClass:UINavigationController.class] ? ((UINavigationController *)v).viewControllers.firstObject : v;
        if ([NSStringFromClass(x.class) hasPrefix:@"CLD"] || [NSStringFromClass(v.class) hasPrefix:@"CLD"]) return YES;
    }
    return NO;
}

static UIWindow *gAlarmWindow;
static CFAbsoluteTime gNextAlarm;

static UIImage *CLDAlarmImage(BOOL dark) {
    NSString *name = dark ? @"cld_alarm_dark" : @"cld_alarm_light";
    NSString *path = [NSBundle.mainBundle pathForResource:name ofType:@"jpg"];
    UIImage *img = path ? [UIImage imageWithContentsOfFile:path] : nil;
    if (!img) {   // the mod package keeps the mod's files next to the dylib on some installs
        NSString *alt = [[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks"] stringByAppendingPathComponent:[name stringByAppendingString:@".jpg"]];
        img = [UIImage imageWithContentsOfFile:alt];
    }
    return img;
}

static void CLDAlarmCloseNow(void) {
    UIWindow *w = gAlarmWindow;
    if (!w) return;
    gAlarmWindow = nil;
    [UIView animateWithDuration:0.2 animations:^{ w.alpha = 0; } completion:^(__unused BOOL f) {
        w.hidden = YES;
        w.rootViewController = nil;
        w.windowScene = nil;
    }];
}

@interface CLDAlarmTarget : NSObject
@end
@implementation CLDAlarmTarget
+ (void)close:(UIButton *)b {
    if (!b.enabled) return;
    CLDAlarmCloseNow();
}
+ (void)press {   // the card's own button: the joke too, it goes nowhere
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleRigid] impactOccurred];
}
@end

UIImage *CLDAvariykaPreviewImage(void) {
    BOOL dark = CLDPrankKeyWindow().traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    return CLDAlarmImage(dark) ?: CLDAlarmImage(!dark);
}

void CLDAvariykaShowNow(void) {
    if (gAlarmWindow) return;
    UIWindow *key = CLDPrankKeyWindow();
    UIWindowScene *scene = key.windowScene;
    if (!scene) return;
    BOOL dark = key.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    UIImage *img = CLDAlarmImage(dark) ?: CLDAlarmImage(!dark);
    if (!img.size.width) { CLDLog(@"avariyka: picture not in this build"); return; }
    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.accessibilityIdentifier = @"cld.prank.win";
    w.windowLevel = UIWindowLevelAlert + 940;
    w.backgroundColor = UIColor.clearColor;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    UIEdgeInsets sa = key.safeAreaInsets;
    CGFloat W = MIN(360, key.bounds.size.width - 32);
    CGFloat maxH = MAX(160, key.bounds.size.height - sa.top - sa.bottom - 64);
    CGFloat H = MIN(maxH, W * img.size.height / MAX(1.0, img.size.width));
    if (img.size.height > 0 && H == maxH) W = MIN(W, H * img.size.width / img.size.height);
    CGFloat safeMidY = sa.top + (key.bounds.size.height - sa.top - sa.bottom) * 0.5;
    UIImageView *card = [[UIImageView alloc] initWithImage:img];
    card.bounds = CGRectMake(0, 0, W, H);
    card.center = CGPointMake(CGRectGetMidX(key.bounds), safeMidY);
    card.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    card.layer.cornerRadius = 14;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    card.userInteractionEnabled = YES;
    [card addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:CLDAlarmTarget.class action:@selector(press)]];
    [vc.view addSubview:card];
    // the cross: grey and counting down for five seconds, only then of any use
    UIButton *cross = [UIButton buttonWithType:UIButtonTypeCustom];
    cross.bounds = CGRectMake(0, 0, 34, 34);
    cross.center = CGPointMake(CGRectGetMaxX(card.frame) - 4, MAX(sa.top + 19.0, CGRectGetMinY(card.frame) + 4));
    cross.autoresizingMask = card.autoresizingMask;
    cross.layer.cornerRadius = 17;
    cross.backgroundColor = [UIColor colorWithWhite:0.54 alpha:1];
    cross.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    [cross setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [cross setTitle:@"5" forState:UIControlStateNormal];
    cross.enabled = NO;
    [cross setTitleColor:UIColor.whiteColor forState:UIControlStateDisabled];
    [cross addTarget:CLDAlarmTarget.class action:@selector(close:) forControlEvents:UIControlEventTouchUpInside];
    [vc.view addSubview:cross];
    w.rootViewController = vc;
    w.alpha = 0;
    w.hidden = NO;
    gAlarmWindow = w;
    card.transform = CGAffineTransformMakeScale(0.9, 0.9);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0.5 options:0 animations:^{
        w.alpha = 1;
        card.transform = CGAffineTransformIdentity;
    } completion:nil];
    __weak UIButton *wc = cross;
    for (int left = 4; left >= 0; left--) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((5 - left) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIButton *c = wc;
            if (!c) return;
            if (left > 0) { [c setTitle:[NSString stringWithFormat:@"%d", left] forState:UIControlStateNormal]; return; }
            [c setTitle:@"✕" forState:UIControlStateNormal];
            c.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1];
            c.enabled = YES;
        });
    }
    CLDLog(@"avariyka: shown (%@)", dark ? @"dark" : @"light");
}

static void CLDAlarmTick(void) {
    if (![CLDSettings.shared boolForKey:@"fun.avariyka"]) { gNextAlarm = 0; return; }
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || gKeyboard || CLDPrankMenuOpen()) {
        if (gNextAlarm && gNextAlarm - CFAbsoluteTimeGetCurrent() < 20) gNextAlarm = CFAbsoluteTimeGetCurrent() + 20;   // later, when someone looks
        return;
    }
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!gNextAlarm) { gNextAlarm = now + CLDPrankBetween(25, 60); return; }   // 2.1.22 (owner: «аварийки сделай чаще»)
    if (now < gNextAlarm || gAlarmWindow || gScreamWindow) return;
    gNextAlarm = now + CLDPrankBetween(35, 90);
    CLDAvariykaShowNow();
}

// Own picture / sound for the screamer (the menu's rows).
void CLDScreamerSaveImage(UIImage *img) {
    NSData *png = img ? UIImagePNGRepresentation(img) : nil;
    NSURL *dir = CLDFilesDir(@"screamer");
    if (!png.length || ![NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil]) return;
    if ([png writeToURL:[dir URLByAppendingPathComponent:@"image.png"] atomically:YES]) [CLDSettings.shared setObject:@"image.png" forKey:@"screamer.image"];
}
void CLDScreamerReset(void) {
    [CLDSettings.shared setObject:@"" forKey:@"screamer.image"];
    [CLDSettings.shared setObject:@"" forKey:@"screamer.sound"];
    [NSFileManager.defaultManager removeItemAtURL:CLDFilesDir(@"screamer") error:nil];
}

@interface CLDScreamSoundPicker : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) void (^done)(NSString *);
@end
static CLDScreamSoundPicker *gSoundPicker;
@implementation CLDScreamSoundPicker
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *src = urls.firstObject;
    void (^d)(NSString *) = self.done;
    gSoundPicker = nil;
    NSString *status = CLDL(@"Не удалось прочитать этот звук");
    AVAudioPlayer *probe = src ? [[AVAudioPlayer alloc] initWithContentsOfURL:src error:nil] : nil;
    if (probe) {
        NSURL *dir = CLDFilesDir(@"screamer");
        [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *name = [@"sound." stringByAppendingString:src.pathExtension.length ? src.pathExtension.lowercaseString : @"m4a"];
        NSURL *dst = [dir URLByAppendingPathComponent:name];
        [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
        if ([NSFileManager.defaultManager copyItemAtURL:src toURL:dst error:nil]) {
            [CLDSettings.shared setObject:name forKey:@"screamer.sound"];
            status = [NSString stringWithFormat:CLDL(@"Свой звук: %.1f с"), MIN(probe.duration, 99.0)];
        }
    }
    dispatch_async(dispatch_get_main_queue(), ^{ if (d) d(status); });
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)c { gSoundPicker = nil; }
@end
void CLDScreamerPickSound(UIViewController *host, void (^done)(NSString *)) {
    gSoundPicker = [CLDScreamSoundPicker new];
    gSoundPicker.done = done;
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeAudio] asCopy:YES];
    p.delegate = gSoundPicker;
    [CLDPickerHost present:p from:host];
}

static NSTimer *gLagTimer;
static NSTimer *gScreamTimer;

@interface CLDPrankClock : NSObject
@end
@implementation CLDPrankClock
+ (void)lag:(__unused NSTimer *)t { @try { CLDLagTick(); } @catch (__unused NSException *e) {} }
+ (void)scream:(__unused NSTimer *)t {
    @try { CLDScreamTick(); } @catch (__unused NSException *e) {}
    @try { CLDAlarmTick(); } @catch (__unused NSException *e) {}
}
@end

static void CLDPranksSyncTimers(BOOL foreground) {
    BOOL wantLag = foreground && [CLDSettings.shared boolForKey:@"fun.lags"];
    BOOL wantScream = foreground && ([CLDSettings.shared boolForKey:@"fun.screamer"] || [CLDSettings.shared boolForKey:@"fun.avariyka"]);

    if (wantLag && !gLagTimer) {
        gLagTimer = [NSTimer timerWithTimeInterval:0.12 target:CLDPrankClock.class selector:@selector(lag:) userInfo:nil repeats:YES];
        gLagTimer.tolerance = 0.03;
        [NSRunLoop.mainRunLoop addTimer:gLagTimer forMode:NSRunLoopCommonModes];
    } else if (!wantLag && gLagTimer) {
        [gLagTimer invalidate];
        gLagTimer = nil;
        CLDLagStop();
    }
    if (![CLDSettings.shared boolForKey:@"fun.avariyka"]) CLDAlarmCloseNow();

    if (wantScream && !gScreamTimer) {
        gScreamTimer = [NSTimer timerWithTimeInterval:5.0 target:CLDPrankClock.class selector:@selector(scream:) userInfo:nil repeats:YES];
        gScreamTimer.tolerance = 1.0;
        [NSRunLoop.mainRunLoop addTimer:gScreamTimer forMode:NSRunLoopCommonModes];
    } else if (!wantScream && gScreamTimer) {
        [gScreamTimer invalidate];
        gScreamTimer = nil;
    }
}

%ctor {
    if (CLDModDisabled()) return;
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIKeyboardWillShowNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) { gKeyboard = YES; }];
        [nc addObserverForName:UIKeyboardWillHideNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) { gKeyboard = NO; }];
        [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            CLDPranksSyncTimers(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
        }];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            CLDPranksSyncTimers(YES);
        }];
        [nc addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            CLDLagThaw();
        }];
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            CLDPranksSyncTimers(NO);
            CLDScreamClose();
            CLDAlarmCloseNow();
        }];
        CLDPranksSyncTimers(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
    });
}
