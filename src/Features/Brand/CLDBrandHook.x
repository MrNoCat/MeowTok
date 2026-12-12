// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// MeowTok dynamic accent splash screen: shows the MeowTok icon, title, and a vibrant gradient
// background matching the user's selected accent color from the very first frame, while cleanly
// holding video playback until the splash finishes fading out.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"
#import "CLDVersion.h"
#import "CLDLoc.h"

BOOL CLDModDisabled(void);

static UIWindow *gSplashWindow = nil;
static BOOL gSplashShown = NO;
static os_unfair_lock gSplashLock = OS_UNFAIR_LOCK_INIT;
static BOOL gSplashActive = YES;
static NSHashTable *gDeferredEngines = nil;
static NSHashTable<AVPlayer *> *gDeferredAVPlayers = nil;

static void CLDReleaseSplashPlayback(void) {
    os_unfair_lock_lock(&gSplashLock);
    if (!gSplashActive) { os_unfair_lock_unlock(&gSplashLock); return; }
    gSplashActive = NO;
    NSArray *engines = gDeferredEngines.allObjects;
    gDeferredEngines = nil;
    NSArray<AVPlayer *> *players = gDeferredAVPlayers.allObjects;
    gDeferredAVPlayers = nil;
    os_unfair_lock_unlock(&gSplashLock);

    for (id eng in engines) {
        @try {
            if ([eng respondsToSelector:@selector(play)]) {
                ((void (*)(id, SEL))objc_msgSend)(eng, @selector(play));
            }
        } @catch (__unused NSException *e) {}
    }
    for (AVPlayer *p in players) {
        @try { [p play]; } @catch (__unused NSException *e) {}
    }
}

static UIColor *CLDSplashTone(UIColor *accent, CGFloat satMul, CGFloat bright) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    if (![accent getHue:&h saturation:&s brightness:&b alpha:&a]) {
        return CLDTheme.shared.bg;
    }
    if (s < 0.08) {
        CGFloat mono = b > 0.5 ? MIN(0.96, bright * 0.95) : MAX(0.06, bright * 0.25);
        return [UIColor colorWithWhite:mono alpha:1];
    }
    return [UIColor colorWithHue:h saturation:MIN(1.0, MAX(0.35, s * satMul)) brightness:bright alpha:1];
}

static BOOL CLDSplashIsBright(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if ([c getRed:&r green:&g blue:&b alpha:&a]) {
        return (0.299 * r + 0.587 * g + 0.114 * b) > 0.72;
    }
    return NO;
}

static void CLDShowMeowSplashInScene(UIWindowScene *preferredScene) {
    if (gSplashShown || CLDModDisabled()) return;
    UIWindowScene *scene = preferredScene;
    if (!scene) {
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if ([s isKindOfClass:UIWindowScene.class]) {
                scene = (UIWindowScene *)s;
                if (s.activationState == UISceneActivationStateForegroundActive) break;
            }
        }
    }
    if (!scene) return;
    gSplashShown = YES;

    CLDTheme *t = CLDTheme.shared;
    BOOL nySplash = CLDNewYearEnabled() && CLDNewYearFXEnabled();
    UIColor *acc = t.accentBright ?: [UIColor colorWithRed:0.65 green:0.55 blue:0.98 alpha:1];
    UIColor *topBg = CLDSplashTone(acc, 0.95, 0.86);
    UIColor *midBg = CLDSplashTone(acc, 0.92, 0.64);
    UIColor *botBg = CLDSplashTone(acc, 0.88, 0.36);
    if (nySplash) {
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        topBg = [CLDTheme colorFromHex:pal.surface2];
        midBg = [CLDTheme colorFromHex:pal.surface];
        botBg = [CLDTheme colorFromHex:pal.bg0];
    }

    BOOL brightBg = !nySplash && CLDSplashIsBright(midBg);
    UIColor *fgMain = brightBg ? [UIColor colorWithWhite:0.08 alpha:1] : (nySplash ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().textPrimary] : UIColor.whiteColor);
    UIColor *fgSub  = brightBg ? [UIColor colorWithWhite:0.12 alpha:0.72] : (nySplash ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent] : [UIColor colorWithWhite:1 alpha:0.82]);

    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 500;
    w.backgroundColor = midBg;
    w.userInteractionEnabled = NO;

    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = midBg;
    w.rootViewController = vc;

    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = vc.view.bounds.size.width > 0 ? vc.view.bounds : UIScreen.mainScreen.bounds;
    grad.colors = @[ (id)topBg.CGColor, (id)midBg.CGColor, (id)botBg.CGColor ];
    grad.locations = @[ @0.0, @0.50, @1.0 ];
    grad.startPoint = CGPointMake(0.35, 0.0);
    grad.endPoint = CGPointMake(0.65, 1.0);
    [vc.view.layer insertSublayer:grad atIndex:0];

    if (nySplash) {
        CAEmitterLayer *snow = CLDNewYearMakeSnowLayer(grad.frame, 1);
        [vc.view.layer addSublayer:snow];
        CGFloat topY = scene.statusBarManager.statusBarFrame.size.height;
        CGFloat garY = topY >= 44.0 ? (topY - 6.0) : MAX(12.0, topY);
        UIView *gar = CLDNewYearMakeGarlandView(CGRectMake(0, garY, grad.frame.size.width, 36), 11, NO);
        [vc.view addSubview:gar];
    }

    UIView *glow = [UIView new];
    glow.translatesAutoresizingMaskIntoConstraints = NO;
    glow.backgroundColor = nySplash ? [acc colorWithAlphaComponent:0.24] : [UIColor colorWithWhite:brightBg ? 0.0 : 1.0 alpha:0.18];
    glow.layer.cornerRadius = 86;
    [vc.view addSubview:glow];

    UIView *logoWrap = [UIView new];
    logoWrap.translatesAutoresizingMaskIntoConstraints = NO;
    logoWrap.layer.shadowColor = UIColor.blackColor.CGColor;
    logoWrap.layer.shadowOpacity = 0.34;
    logoWrap.layer.shadowRadius = 24;
    logoWrap.layer.shadowOffset = CGSizeMake(0, 12);
    [vc.view addSubview:logoWrap];

    id iconId = [CLDSettings.shared objectForKey:@"app.icon"];
    UIImage *iconImg = ([iconId isKindOfClass:NSString.class] && [(NSString *)iconId length])
        ? [UIImage imageNamed:[@"cld_icon_" stringByAppendingString:(NSString *)iconId]]
        : nil;
    UIImageView *logo = [[UIImageView alloc] initWithImage:iconImg ?: [UIImage imageNamed:@"cld_logo"]];
    logo.translatesAutoresizingMaskIntoConstraints = NO;
    logo.contentMode = UIViewContentModeScaleAspectFill;
    logo.clipsToBounds = YES;
    logo.layer.cornerRadius = 30;
    logo.layer.cornerCurve = kCACornerCurveContinuous;
    logo.layer.borderWidth = 2.5;
    logo.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.55].CGColor;
    logo.backgroundColor = botBg;
    [logoWrap addSubview:logo];

    UIImageView *paw = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(nySplash ? @"snowflake" : @"pawprint.fill")
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:25 weight:UIImageSymbolWeightBold]]];
    paw.tintColor = nySplash ? acc : fgMain;
    paw.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *title = [UILabel new];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"MeowTok";
    title.textColor = fgMain;
    title.font = [t displayFontOfSize:36 weight:UIFontWeightHeavy];
    if (!brightBg) {
        title.layer.shadowColor = UIColor.blackColor.CGColor;
        title.layer.shadowOpacity = 0.25;
        title.layer.shadowRadius = 8;
        title.layer.shadowOffset = CGSizeMake(0, 3);
    }

    UIStackView *titleRow = [[UIStackView alloc] initWithArrangedSubviews:@[paw, title]];
    titleRow.axis = UILayoutConstraintAxisHorizontal;
    titleRow.alignment = UIStackViewAlignmentCenter;
    titleRow.spacing = 10;
    titleRow.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:titleRow];

    UILabel *sub = [UILabel new];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.text = nySplash
        ? [NSString stringWithFormat:CLDL(@"С Новым годом · v%@ · @m3owmeres"), CLDVersionString()]
        : [NSString stringWithFormat:@"v%@ · @m3owmeres", CLDVersionString()];
    sub.textColor = fgSub;
    sub.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
    [vc.view addSubview:sub];

    [NSLayoutConstraint activateConstraints:@[
        [glow.centerXAnchor constraintEqualToAnchor:logoWrap.centerXAnchor],
        [glow.centerYAnchor constraintEqualToAnchor:logoWrap.centerYAnchor],
        [glow.widthAnchor constraintEqualToConstant:172],
        [glow.heightAnchor constraintEqualToConstant:172],

        [logoWrap.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [logoWrap.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor constant:-42],
        [logoWrap.widthAnchor constraintEqualToConstant:120],
        [logoWrap.heightAnchor constraintEqualToConstant:120],

        [logo.topAnchor constraintEqualToAnchor:logoWrap.topAnchor],
        [logo.bottomAnchor constraintEqualToAnchor:logoWrap.bottomAnchor],
        [logo.leadingAnchor constraintEqualToAnchor:logoWrap.leadingAnchor],
        [logo.trailingAnchor constraintEqualToAnchor:logoWrap.trailingAnchor],

        [titleRow.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [titleRow.topAnchor constraintEqualToAnchor:logoWrap.bottomAnchor constant:24],

        [sub.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [sub.topAnchor constraintEqualToAnchor:titleRow.bottomAnchor constant:6],
    ]];

    logoWrap.transform = CGAffineTransformIdentity;
    titleRow.alpha = 1;
    sub.alpha = 1;
    w.alpha = 1;
    w.hidden = NO;
    gSplashWindow = w;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.40 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDReleaseSplashPlayback();
        [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            w.alpha = 0;
            vc.view.transform = CGAffineTransformMakeScale(1.04, 1.04);
        } completion:^(__unused BOOL f) {
            w.hidden = YES;
            w.rootViewController = nil;
            w.windowScene = nil;
            if (gSplashWindow == w) gSplashWindow = nil;
        }];
    });
}

static void CLDShowMeowSplash(void) {
    CLDShowMeowSplashInScene(nil);
}

%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    UIWindow *selfWin = (UIWindow *)self;
    if (!gSplashShown && selfWin != gSplashWindow && selfWin.windowScene) {
        CLDShowMeowSplashInScene(selfWin.windowScene);
    }
}
%end

%hook AWESplashFakeLaunchScreenView
- (UIImage *)logoImage {
    return nil;
}
- (void)didMoveToWindow {
    %orig;
    UIView *v = (UIView *)self;
    if (v.window) {
        UIColor *acc = CLDTheme.shared.accentBright;
        if (acc) v.backgroundColor = CLDSplashTone(acc, 0.92, 0.64);
        for (UIView *sub in v.subviews) sub.hidden = YES;
        CLDShowMeowSplashInScene(v.window.windowScene);
    }
}
%end

%group SplashPlayer
%hook TTVideoEngine
- (void)play {
    os_unfair_lock_lock(&gSplashLock);
    BOOL active = gSplashActive;
    if (active) {
        if (!gDeferredEngines) gDeferredEngines = [NSHashTable weakObjectsHashTable];
        [gDeferredEngines addObject:(id)self];
    }
    os_unfair_lock_unlock(&gSplashLock);
    if (active) {
        id me = (id)self;
        SEL prepSel = NSSelectorFromString(@"prepareToPlay");
        if ([me respondsToSelector:prepSel]) {
            @try { ((void (*)(id, SEL))objc_msgSend)(me, prepSel); } @catch (__unused NSException *e) {}
        }
        return;
    }
    %orig;
}
- (void)pause {
    os_unfair_lock_lock(&gSplashLock);
    if (gSplashActive && gDeferredEngines) [gDeferredEngines removeObject:(id)self];
    os_unfair_lock_unlock(&gSplashLock);
    %orig;
}
- (void)stop {
    os_unfair_lock_lock(&gSplashLock);
    if (gSplashActive && gDeferredEngines) [gDeferredEngines removeObject:(id)self];
    os_unfair_lock_unlock(&gSplashLock);
    %orig;
}
%end
%end

%hook AVPlayer
- (void)play {
    os_unfair_lock_lock(&gSplashLock);
    BOOL active = gSplashActive;
    if (active) {
        if (!gDeferredAVPlayers) gDeferredAVPlayers = [NSHashTable weakObjectsHashTable];
        [gDeferredAVPlayers addObject:(AVPlayer *)self];
    }
    os_unfair_lock_unlock(&gSplashLock);
    if (active) return;
    %orig;
}
- (void)pause {
    os_unfair_lock_lock(&gSplashLock);
    if (gSplashActive && gDeferredAVPlayers) [gDeferredAVPlayers removeObject:(AVPlayer *)self];
    os_unfair_lock_unlock(&gSplashLock);
    %orig;
}
%end

#pragma mark - Logo hidden behind the notch / Dynamic Island (all iPhones)

@interface CLDNotchLogoWindow : UIWindow
@property (nonatomic, strong) UIView *pill;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
- (void)layoutCutoutLogo;
- (void)applyAccentStyle;
@end

@implementation CLDNotchLogoWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil; // Never intercept status-bar, scroll-to-top, or Dynamic Island touches
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self layoutCutoutLogo];
}

- (void)applyAccentStyle {
    UIColor *acc = CLDTheme.shared.accentBright ?: [UIColor colorWithRed:0.48 green:0.82 blue:0.99 alpha:1];
    self.pill.backgroundColor = [UIColor colorWithWhite:0.04 alpha:0.94];
    self.pill.layer.borderColor = [acc colorWithAlphaComponent:0.42].CGColor;
    self.titleLabel.textColor = UIColor.whiteColor;
}

- (void)layoutCutoutLogo {
    CGRect b = self.bounds;
    if (b.size.width <= 0 || b.size.height <= 0) return;
    // Hide in landscape so it never floats over fullscreen horizontal video.
    BOOL landscape = b.size.width > b.size.height;
    BOOL enabled = [CLDSettings.shared boolForKey:@"ui.notchLogo"] && !CLDModDisabled();
    self.pill.hidden = landscape || !enabled;
    if (self.pill.hidden) return;

    CGFloat safeTop = self.safeAreaInsets.top;
    if (safeTop < 1.0 && self.windowScene) {
        safeTop = self.windowScene.statusBarManager.statusBarFrame.size.height;
    }

    CGFloat pillW = 114.0, pillH = 33.0, pillY = 11.0, iconSz = 19.0, fontSz = 12.5;
    if (safeTop >= 51.0) {
        // Dynamic Island iPhones (14 Pro / 15 / 15 Pro / 16 / 16 Pro / 17):
        // Hardware island is 126x37 pt at y=11 (59pt safeTop) or y=14 (62pt safeTop on 16 Pro).
        // Inset strictly inside the island bounds so zero pixels bleed around the cutout.
        pillY = (safeTop >= 61.0) ? 15.0 : 12.0;
        pillW = 114.0;
        pillH = 33.0;
        iconSz = 19.0;
        fontSz = 12.5;
    } else if (safeTop >= 40.0) {
        // Notched iPhones (X / XS / XR / 11 / 12 / 12 mini / 13 / 13 mini / 14 / 14 Plus):
        // Narrowest notch (13/14) is ~162x31 pt at y=0; 122x26 pt fits cleanly behind every notch.
        pillY = 1.5;
        pillW = 122.0;
        pillH = 26.0;
        iconSz = 17.0;
        fontSz = 12.0;
    } else {
        // Classic Home-button iPhones (SE / 8 / 7): compact top-center badge.
        pillY = 1.0;
        pillW = 96.0;
        pillH = 18.0;
        iconSz = 13.0;
        fontSz = 10.5;
    }

    self.pill.frame = CGRectMake(round((b.size.width - pillW) * 0.5), pillY, pillW, pillH);
    self.pill.layer.cornerRadius = pillH * 0.5;

    self.titleLabel.font = [CLDTheme.shared displayFontOfSize:fontSz weight:UIFontWeightBold];
    CGSize textSz = [self.titleLabel sizeThatFits:CGSizeMake(pillW - iconSz - 16.0, pillH)];
    CGFloat gap = 5.0;
    CGFloat contentW = iconSz + gap + textSz.width;
    CGFloat startX = round((pillW - contentW) * 0.5);
    self.iconView.frame = CGRectMake(startX, round((pillH - iconSz) * 0.5), iconSz, iconSz);
    self.iconView.layer.cornerRadius = iconSz * 0.28;
    self.titleLabel.frame = CGRectMake(startX + iconSz + gap, round((pillH - textSz.height) * 0.5), textSz.width, textSz.height);
}

@end

static CLDNotchLogoWindow *gNotchWindow = nil;

static void CLDRefreshNotchLogo(void) {
    if (CLDModDisabled()) {
        gNotchWindow.hidden = YES;
        gNotchWindow = nil;
        return;
    }
    BOOL enabled = [CLDSettings.shared boolForKey:@"ui.notchLogo"];
    if (!enabled) {
        gNotchWindow.hidden = YES;
        return;
    }
    if (!gNotchWindow) {
        UIWindowScene *scene = nil;
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if ([s isKindOfClass:UIWindowScene.class]) {
                scene = (UIWindowScene *)s;
                if (s.activationState == UISceneActivationStateForegroundActive) break;
            }
        }
        if (!scene) return;
        CLDNotchLogoWindow *w = [[CLDNotchLogoWindow alloc] initWithWindowScene:scene];
        w.windowLevel = UIWindowLevelStatusBar + 1;
        w.backgroundColor = UIColor.clearColor;
        w.userInteractionEnabled = NO;

        UIViewController *vc = [UIViewController new];
        vc.view.backgroundColor = UIColor.clearColor;
        vc.view.userInteractionEnabled = NO;
        w.rootViewController = vc;

        UIView *pill = [UIView new];
        pill.userInteractionEnabled = NO;
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        pill.layer.borderWidth = 0.8;
        pill.clipsToBounds = YES;

        UIImage *img = [UIImage imageNamed:@"cld_logo"];
        UIImageView *iv = [[UIImageView alloc] initWithImage:img ?: [UIImage systemImageNamed:@"pawprint.fill"]];
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        iv.tintColor = UIColor.whiteColor;
        [pill addSubview:iv];

        UILabel *lbl = [UILabel new];
        lbl.text = @"MeowTok";
        lbl.textAlignment = NSTextAlignmentLeft;
        [pill addSubview:lbl];

        [vc.view addSubview:pill];
        w.pill = pill;
        w.iconView = iv;
        w.titleLabel = lbl;
        gNotchWindow = w;
    }
    gNotchWindow.hidden = NO;
    [gNotchWindow applyAccentStyle];
    [gNotchWindow layoutCutoutLogo];
}

%ctor {
    if (CLDModDisabled()) {
        gSplashActive = NO;
        return;
    }
    %init;
    if (objc_getClass("TTVideoEngine")) %init(SplashPlayer);
    void (^trigger)(NSNotification *) = ^(__unused NSNotification *n) {
        CLDShowMeowSplash();
        CLDRefreshNotchLogo();
    };
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:trigger];
    [NSNotificationCenter.defaultCenter addObserverForName:UISceneWillConnectNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:trigger];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:trigger];
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        CLDRefreshNotchLogo();
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDAdaptiveDidChangeNotification" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        CLDRefreshNotchLogo();
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIDeviceOrientationDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        dispatch_async(dispatch_get_main_queue(), ^{ CLDRefreshNotchLogo(); });
    }];
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDShowMeowSplash();
        CLDRefreshNotchLogo();
    });
    // Hard safety guard so video playback can never remain paused even if scene activation is delayed.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDReleaseSplashPlayback();
        CLDRefreshNotchLogo();
    });
}
