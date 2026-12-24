// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// MeowTok dynamic accent splash screen: shows the MeowTok icon, title, and a vibrant gradient
// background matching the user's selected accent color from the very first frame, while cleanly
// holding video playback until the splash finishes fading out.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import <sys/utsname.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"
#import "CLDVersion.h"
#import "CLDLoc.h"

BOOL CLDModDisabled(void);

static UIWindow *gSplashWindow = nil;
static BOOL gSplashShown = NO;
static BOOL gSplashDone = NO;
static CFAbsoluteTime gLaunchAt = 0;
static os_unfair_lock gSplashLock = OS_UNFAIR_LOCK_INIT;
static BOOL gSplashActive = YES;
static NSHashTable *gDeferredEngines = nil;
static NSHashTable<AVPlayer *> *gDeferredAVPlayers = nil;
static void CLDRefreshNotchLogo(void);

@interface CLDSplashRootView : UIView
@property (nonatomic, strong) CAGradientLayer *gradientLayer;
@property (nonatomic, weak) CAEmitterLayer *snowLayer;
@property (nonatomic, weak) UIView *garlandView;
@end

@implementation CLDSplashRootView
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.width <= 0 || self.bounds.size.height <= 0) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.gradientLayer.frame = self.bounds;
    if (self.snowLayer) {
        self.snowLayer.frame = self.bounds;
        self.snowLayer.emitterPosition = CGPointMake(self.bounds.size.width * 0.5, -14.0);
        self.snowLayer.emitterSize = CGSizeMake(self.bounds.size.width + 40.0, 1.0);
    }
    [CATransaction commit];
    if (self.garlandView) {
        CGRect gf = self.garlandView.frame;
        gf.size.width = self.bounds.size.width;
        self.garlandView.frame = gf;
    }
}
@end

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
    w.layer.name = @"cld.splash.win";
    w.backgroundColor = midBg;
    w.userInteractionEnabled = NO;

    UIViewController *vc = [UIViewController new];
    CLDSplashRootView *rootView = [[CLDSplashRootView alloc] initWithFrame:scene.coordinateSpace.bounds];
    rootView.layer.name = @"cld.splash.root";
    rootView.backgroundColor = midBg;
    vc.view = rootView;
    w.rootViewController = vc;

    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.name = @"cld.splash.grad";
    grad.frame = rootView.bounds.size.width > 0 ? rootView.bounds : UIScreen.mainScreen.bounds;
    grad.colors = @[ (id)topBg.CGColor, (id)midBg.CGColor, (id)botBg.CGColor ];
    grad.locations = @[ @0.0, @0.50, @1.0 ];
    grad.startPoint = CGPointMake(0.35, 0.0);
    grad.endPoint = CGPointMake(0.65, 1.0);
    [rootView.layer insertSublayer:grad atIndex:0];
    rootView.gradientLayer = grad;

    if (nySplash) {
        CAEmitterLayer *snow = CLDNewYearMakeSnowLayer(grad.frame, 1);
        [rootView.layer addSublayer:snow];
        rootView.snowLayer = snow;
        CGFloat topY = scene.statusBarManager.statusBarFrame.size.height;
        CGFloat garY = topY >= 44.0 ? (topY - 6.0) : MAX(12.0, topY);
        UIView *gar = CLDNewYearMakeGarlandView(CGRectMake(0, garY, grad.frame.size.width, 36), 11, NO);
        [rootView addSubview:gar];
        rootView.garlandView = gar;
    }

    UIView *glow = [UIView new];
    glow.translatesAutoresizingMaskIntoConstraints = NO;
    glow.layer.name = @"cld.splash.glow";
    glow.backgroundColor = nySplash ? [acc colorWithAlphaComponent:0.24] : [UIColor colorWithWhite:brightBg ? 0.0 : 1.0 alpha:0.18];
    glow.layer.cornerRadius = 86;
    [vc.view addSubview:glow];

    UIView *logoWrap = [UIView new];
    logoWrap.translatesAutoresizingMaskIntoConstraints = NO;
    logoWrap.layer.name = @"cld.splash.logoWrap";
    logoWrap.layer.shadowColor = UIColor.blackColor.CGColor;
    logoWrap.layer.shadowOpacity = 0.34;
    logoWrap.layer.shadowRadius = 24;
    logoWrap.layer.shadowOffset = CGSizeMake(0, 12);
    logoWrap.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 120, 120) cornerRadius:30].CGPath;
    [vc.view addSubview:logoWrap];

    id iconId = [CLDSettings.shared objectForKey:@"app.icon"];
    UIImage *iconImg = ([iconId isKindOfClass:NSString.class] && [(NSString *)iconId length])
        ? [UIImage imageNamed:[@"cld_icon_" stringByAppendingString:(NSString *)iconId]]
        : nil;
    UIImageView *logo = [[UIImageView alloc] initWithImage:iconImg ?: [UIImage imageNamed:@"cld_logo"]];
    logo.translatesAutoresizingMaskIntoConstraints = NO;
    logo.layer.name = @"cld.splash.logo";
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
    title.layer.name = @"cld.splash.title";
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
    sub.layer.name = @"cld.splash.sub";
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

    logoWrap.transform = CGAffineTransformMakeScale(0.92, 0.92);
    glow.transform = CGAffineTransformMakeScale(0.85, 0.85);
    titleRow.alpha = 0;
    sub.alpha = 0;
    w.alpha = 1;
    w.hidden = NO;
    gSplashWindow = w;
    [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        logoWrap.transform = CGAffineTransformIdentity;
        glow.transform = CGAffineTransformIdentity;
        titleRow.alpha = 1;
        sub.alpha = 1;
    } completion:nil];

    // Cold first launch after install takes longer for TikTok to build its initial UI & language packs;
    // hold the MeowTok splash slightly longer on first boot so raw TikTok boot/slogan frames never flash through.
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    BOOL firstBoot = ![ud boolForKey:@"cld.didFirstLaunch"];
    if (firstBoot) [ud setBool:YES forKey:@"cld.didFirstLaunch"];
    double holdSec = firstBoot ? 1.35 : 0.72;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(holdSec * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDReleaseSplashPlayback();
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            w.alpha = 0;
            vc.view.transform = CGAffineTransformMakeScale(1.04, 1.04);
        } completion:^(__unused BOOL f) {
            w.hidden = YES;
            w.rootViewController = nil;
            w.windowScene = nil;
            if (gSplashWindow == w) gSplashWindow = nil;
            gSplashDone = YES;
            CLDRefreshNotchLogo();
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

static void CLDSuppressFakeSplash(UIView *v) {
    if (!v) return;
    v.layer.name = @"cld.splash.fake";
    UIColor *acc = CLDTheme.shared.accentBright;
    if (acc) v.backgroundColor = CLDSplashTone(acc, 0.92, 0.64);
    for (UIView *sub in v.subviews) {
        sub.hidden = YES;
        sub.alpha = 0;
    }
    if (v.window) CLDShowMeowSplashInScene(v.window.windowScene);
}

%hook AWESplashFakeLaunchScreenView
- (UIImage *)logoImage {
    return nil;
}
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) CLDSuppressFakeSplash((UIView *)self);
}
- (void)didAddSubview:(UIView *)subview {
    %orig;
    subview.hidden = YES;
    subview.alpha = 0;
}
- (void)layoutSubviews {
    %orig;
    CLDSuppressFakeSplash((UIView *)self);
}
%end

// TikTok's native launch / first-run slogan («Начни день с позитива» / «Make Your Day») can still
// appear right after cold install on launch/onboarding views. Suppress it on splash views and replace
// it with MeowTok branding on first-run welcome views — never touching feed, chat, comments, or settings.
static BOOL CLDIsTikTokSlogan(NSString *text) {
    if (![text isKindOfClass:NSString.class] || text.length < 10 || text.length > 48) return NO;
    NSString *norm = [[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
    return [norm isEqualToString:@"начни день с позитива"]
        || [norm isEqualToString:@"начни день с позитива!"]
        || [norm isEqualToString:@"make your day"]
        || [norm isEqualToString:@"make your day!"];
}

// 0 = normal app UI (leave alone), 1 = splash/launch view (blank), 2 = first-run welcome/onboarding (MeowTok greeting)
static NSInteger CLDLaunchSloganContext(UIView *v) {
    BOOL welcome = NO;
    for (UIView *u = v; u; u = u.superview) {
        NSString *n = NSStringFromClass(u.class);
        if ([n containsString:@"Feed"] || [n containsString:@"Aweme"] || [n containsString:@"Comment"] ||
            [n containsString:@"Chat"] || [n containsString:@"Inbox"] || [n containsString:@"Message"] ||
            [n containsString:@"Profile"] || [n containsString:@"Setting"] || [n hasPrefix:@"CLD"]) {
            return 0;
        }
        if ([n containsString:@"Splash"] || [n containsString:@"LaunchScreen"] || [n containsString:@"Boot"]) {
            return 1;
        }
        if ([n containsString:@"Onboarding"] || [n containsString:@"NewUserJourney"] ||
            [n containsString:@"Welcome"] || [n containsString:@"Guide"] || [n containsString:@"NUJ"]) {
            welcome = YES;
        }
    }
    if (welcome) return 2;
    // During the very first 4 seconds of cold boot, a detached slogan label is TikTok's launch screen.
    if (!v.window && (CFAbsoluteTimeGetCurrent() - gLaunchAt) < 4.0) return 1;
    return 0;
}

%hook UILabel
- (void)setText:(NSString *)text {
    if (gLaunchAt > 0 && (CFAbsoluteTimeGetCurrent() - gLaunchAt) < 12.0 && CLDIsTikTokSlogan(text)) {
        NSInteger ctx = CLDLaunchSloganContext((UIView *)self);
        if (ctx == 1) { %orig(@""); ((UIView *)self).hidden = YES; return; }
        if (ctx == 2) { %orig(CLDL(@"Добро пожаловать в MeowTok")); return; }
    }
    %orig;
}
- (void)setAttributedText:(NSAttributedString *)attributedText {
    if (gLaunchAt > 0 && (CFAbsoluteTimeGetCurrent() - gLaunchAt) < 12.0 && CLDIsTikTokSlogan(attributedText.string)) {
        NSInteger ctx = CLDLaunchSloganContext((UIView *)self);
        if (ctx == 1) { %orig(nil); ((UIView *)self).hidden = YES; return; }
        if (ctx == 2) {
            NSDictionary *attrs = attributedText.length ? [attributedText attributesAtIndex:0 effectiveRange:NULL] : nil;
            NSAttributedString *rep = [[NSAttributedString alloc] initWithString:CLDL(@"Добро пожаловать в MeowTok") attributes:attrs];
            %orig(rep);
            return;
        }
    }
    %orig;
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

typedef NS_ENUM(NSInteger, CLDCutoutKind) {
    CLDCutoutNone = 0,          // Home-button iPhone (SE / 8), iPad, or flat/punch-hole display without central iOS cutout
    CLDCutoutNotch = 1,         // Classic or narrow Notch (X..14 Plus, incl. 12 mini / 13 mini safeTop=50, and 16e)
    CLDCutoutDynamicIsland = 2, // Dynamic Island (14 Pro+, 15 series, 16 series except 16e, 17 series+)
};

typedef struct {
    CLDCutoutKind kind;
    BOOL narrowNotch; // iPhone 13 / 14 / 16e narrower & slightly deeper 162x32 pt notch
} CLDHardwareCutoutInfo;

static CLDHardwareCutoutInfo CLDDetectHardwareCutout(CGFloat safeTop) {
    static dispatch_once_t once;
    static int sKnown = -1; // -1 = unknown/simulator, 0 = none, 1 = wide notch, 2 = narrow notch, 3 = dynamic island
    dispatch_once(&once, ^{
        const char *sim = getenv("SIMULATOR_MODEL_IDENTIFIER");
        struct utsname u;
        memset(&u, 0, sizeof(u));
        const char *mach = (sim && sim[0]) ? sim : (uname(&u) == 0 ? u.machine : "");
        if (mach && strncmp(mach, "iPad", 4) == 0) {
            sKnown = 0;
            return;
        }
        int major = 0, minor = 0;
        if (mach && sscanf(mach, "iPhone%d,%d", &major, &minor) == 2) {
            if (major <= 9) {
                sKnown = 0;
            } else if (major == 10) {
                // iPhone10,3 & iPhone10,6 = iPhone X (Notch); 10,1/2/4/5 = iPhone 8 / 8 Plus
                sKnown = (minor == 3 || minor == 6) ? 1 : 0;
            } else if (major == 11) {
                // XS / XS Max / XR
                sKnown = 1;
            } else if (major == 12) {
                // 12,8 = iPhone SE (2nd gen); 12,1/3/5 = iPhone 11 / 11 Pro / 11 Pro Max
                sKnown = (minor == 8) ? 0 : 1;
            } else if (major == 13) {
                // 13,1 = iPhone 12 mini (safeTop=50, classic Notch!), 13,2..4 = 12 / 12 Pro / 12 Pro Max
                sKnown = 1;
            } else if (major == 14) {
                // 14,6 = iPhone SE (3rd gen); 14,4 = 13 mini (safeTop=50, narrow Notch!), 14,2/3/5/7/8 = 13/14 series
                sKnown = (minor == 6) ? 0 : 2;
            } else if (major == 15 || major == 16) {
                // 15,2/3 = 14 Pro/Max; 15,4/5 = 15/Plus; 16,1/2 = 15 Pro/Max -> all Dynamic Island
                sKnown = 3;
            } else if (major == 17) {
                // 17,1..4 = iPhone 16 / Plus / Pro / Pro Max (DI); 17,5 = iPhone 16e (narrow Notch!)
                sKnown = (minor == 5) ? 2 : 3;
            } else if (major >= 18) {
                // iPhone 17 / 17 Air / 17 Pro / 17 Pro Max & newer; defer to runtime check only if safeTop looks non-DI
                sKnown = -2;
            }
        }
    });

    CLDHardwareCutoutInfo info = { CLDCutoutNone, NO };
    if (sKnown == 0) {
        info.kind = CLDCutoutNone;
    } else if (sKnown == 1) {
        info.kind = CLDCutoutNotch;
        info.narrowNotch = NO;
    } else if (sKnown == 2) {
        info.kind = CLDCutoutNotch;
        info.narrowNotch = YES;
    } else if (sKnown == 3) {
        info.kind = CLDCutoutDynamicIsland;
    } else if (sKnown == -2) {
        // Future iPhone18+ family: Dynamic Island unless a flat/SE-like or classic-47pt budget notch appears
        if (safeTop < 36.0) {
            info.kind = CLDCutoutNone;
        } else if (safeTop < 49.0 && fabs(UIScreen.mainScreen.scale - UIScreen.mainScreen.nativeScale) < 0.05) {
            info.kind = CLDCutoutNotch;
            info.narrowNotch = YES;
        } else {
            info.kind = CLDCutoutDynamicIsland;
        }
    } else {
        // Unknown / Simulator without SIMULATOR_MODEL_IDENTIFIER
        if (safeTop >= 54.0) {
            info.kind = CLDCutoutDynamicIsland;
        } else if (safeTop >= 43.0) {
            info.kind = CLDCutoutNotch;
            info.narrowNotch = YES;
        } else {
            info.kind = CLDCutoutNone;
        }
    }
    return info;
}

// Compute Display Zoom scale factor:
// Standard mode: nativeScale <= scale (e.g. 3.0 == 3.0, or 2.88 < 3.0 on 12/13 mini) -> 1.0.
// Display Zoom:  UIKit sets nativeScale = nativeBounds.width / zoomedLogicalWidth > scale
//                (e.g. iPhone 15 Pro zoomed 320pt: scale=3.0, nativeScale=3.684 -> ratio 0.8142).
static CGFloat CLDDisplayZoomScale(UIScreen *scr) {
    UIScreen *s = scr ?: UIScreen.mainScreen;
    CGFloat scale = s.scale;
    CGFloat nativeScale = s.nativeScale;
    if (scale > 0.5 && nativeScale > scale + 0.05) {
        return MAX(0.75, MIN(1.0, scale / nativeScale));
    }
    return 1.0;
}

// Lightweight check used ONLY in "Visible Below Cutout" mode (ui.notchLogoMode == 1):
// detects whether TikTok's active top navigation bar, search field, feed top tabs, or modal header
// currently occupies `rectInScreen`, so the visible badge never collides with app controls or text.
static BOOL CLDTopAreaHasConflictingUI(UIWindowScene *scene, UIWindow *ignoreWin, CGRect rectInScreen) {
    if (!scene) return NO;
    CGRect probe = CGRectInset(rectInScreen, -6.0, -3.0);
    for (UIWindow *w in scene.windows) {
        if (w == ignoreWin || w.hidden || w.alpha < 0.05) continue;
        NSString *wCls = NSStringFromClass(w.class);
        if ([wCls containsString:@"StatusBar"] || [wCls containsString:@"TextEffects"] ||
            [wCls containsString:@"CLDNewYear"] || [wCls containsString:@"Keyboard"]) continue;
        if ([w.layer.name hasPrefix:@"cld."]) continue;

        // Fast check on the active navigation bar before walking subviews.
        UIViewController *topVC = w.rootViewController;
        while (topVC.presentedViewController && !topVC.presentedViewController.isBeingDismissed) {
            topVC = topVC.presentedViewController;
        }
        UINavigationBar *nb = [topVC isKindOfClass:UINavigationController.class]
            ? ((UINavigationController *)topVC).navigationBar
            : topVC.navigationController.navigationBar;
        if (nb && nb.window == w && !nb.hidden && nb.alpha >= 0.05) {
            CGRect nf = [nb convertRect:nb.bounds toCoordinateSpace:scene.coordinateSpace];
            if (CGRectIntersectsRect(nf, probe)) return YES;
        }

        NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:w];
        NSUInteger head = 0;
        while (head < queue.count && head < 110) {
            UIView *v = queue[head++];
            if (v.hidden || v.alpha < 0.05) continue;
            CGRect vf = [v convertRect:v.bounds toCoordinateSpace:scene.coordinateSpace];
            if (vf.origin.y > CGRectGetMaxY(probe) + 12.0 || CGRectGetMaxY(vf) < probe.origin.y - 4.0) continue;
            if (!CGRectIntersectsRect(vf, probe) && v != w) {
                if (CGRectGetMaxX(vf) < probe.origin.x || vf.origin.x > CGRectGetMaxX(probe)) continue;
            }
            if ([v isKindOfClass:UILabel.class]) {
                UILabel *lbl = (UILabel *)v;
                if (lbl.text.length > 0 && CGRectIntersectsRect(vf, probe) && vf.size.width > 12.0 && vf.size.height > 8.0) {
                    return YES;
                }
            } else if ([v isKindOfClass:UITextField.class] || [v isKindOfClass:UISearchBar.class] || [v isKindOfClass:UISegmentedControl.class]) {
                if (CGRectIntersectsRect(vf, probe)) return YES;
            } else if ([v isKindOfClass:UIControl.class] && vf.size.width < 220.0 && vf.size.height < 64.0) {
                if (CGRectIntersectsRect(vf, probe)) return YES;
            }
            for (UIView *sub in v.subviews) {
                if (queue.count >= 220) break;
                [queue addObject:sub];
            }
        }
    }
    return NO;
}

@interface CLDNotchLogoRootVC : UIViewController
@end
@implementation CLDNotchLogoRootVC
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    for (UIWindow *w in self.view.window.windowScene.windows) {
        if (w != self.view.window && w.isKeyWindow && w.rootViewController) {
            return w.rootViewController.supportedInterfaceOrientations;
        }
    }
    return UIInterfaceOrientationMaskAll;
}
- (BOOL)prefersStatusBarHidden {
    for (UIWindow *w in self.view.window.windowScene.windows) {
        if (w != self.view.window && w.isKeyWindow && w.rootViewController) {
            return w.rootViewController.prefersStatusBarHidden;
        }
    }
    return NO;
}
@end

@interface CLDNotchLogoWindow : UIWindow
@property (nonatomic, strong) UIView *pill;
@property (nonatomic, strong) CAGradientLayer *sheenLayer;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIImageView *sparkView;
@property (nonatomic, strong) NSTimer *conflictTimer;
- (void)layoutCutoutLogo;
- (void)applyAccentStyle;
- (void)syncConflictMonitor;
@end

@implementation CLDNotchLogoWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil; // Never intercept status-bar, scroll-to-top, or Dynamic Island touches
}

- (void)dealloc {
    [_conflictTimer invalidate];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self layoutCutoutLogo];
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self layoutCutoutLogo];
}

- (void)syncConflictMonitor {
    BOOL enabled = [CLDSettings.shared boolForKey:@"ui.notchLogo"] && !CLDModDisabled();
    NSInteger mode = [CLDSettings.shared integerForKey:@"ui.notchLogoMode"];
    BOOL active = UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    BOOL needMonitor = enabled && (mode == 1) && active && !self.hidden && !self.pill.hidden;
    if (needMonitor && !self.conflictTimer) {
        __weak typeof(self) ws = self;
        self.conflictTimer = [NSTimer scheduledTimerWithTimeInterval:0.45 repeats:YES block:^(__unused NSTimer *t) {
            [ws updateBelowModeVisibility];
        }];
        self.conflictTimer.tolerance = 0.12;
    } else if (!needMonitor && self.conflictTimer) {
        [self.conflictTimer invalidate];
        self.conflictTimer = nil;
    }
}

- (void)updateBelowModeVisibility {
    if (self.pill.hidden) return;
    NSInteger mode = [CLDSettings.shared integerForKey:@"ui.notchLogoMode"];
    if (mode != 1) {
        if (self.pill.alpha < 0.99) self.pill.alpha = 1.0;
        return;
    }
    CGRect screenRect = [self convertRect:self.pill.frame toCoordinateSpace:self.windowScene.coordinateSpace];
    BOOL conflict = CLDTopAreaHasConflictingUI(self.windowScene, self, screenRect);
    CGFloat targetAlpha = conflict ? 0.0 : 1.0;
    if (fabs(self.pill.alpha - targetAlpha) > 0.05) {
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
            self.pill.alpha = targetAlpha;
        } completion:nil];
    }
}

- (void)applyAccentStyle {
    BOOL ny = CLDNewYearEnabled();
    NSInteger mode = [CLDSettings.shared integerForKey:@"ui.notchLogoMode"];
    CLDTheme *th = CLDTheme.shared;
    UIColor *acc = ny ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent]
                      : (th.accentBright ?: [UIColor colorWithRed:0.65 green:0.55 blue:0.98 alpha:1]);
    if (th.design == CLDDesignNothing && !ny) {
        acc = [UIColor colorWithWhite:0.88 alpha:1.0];
    }
    // Mode 0: pure OLED black blends invisibly with hardware cutout while rendering crisp in screenshots/recordings.
    // Mode 1: deep frosted charcoal capsule with subtle drop shadow so it looks refined on-screen below the cutout.
    self.pill.backgroundColor = (mode == 1) ? [UIColor colorWithWhite:0.06 alpha:0.92] : UIColor.blackColor;
    self.pill.layer.borderColor = [acc colorWithAlphaComponent:(mode == 1 ? 0.62 : (ny ? 0.56 : 0.46))].CGColor;
    self.titleLabel.textColor = UIColor.whiteColor;
    self.sparkView.tintColor = acc;
    NSString *sym = ny ? @"snowflake" : @"pawprint.fill";
    self.sparkView.image = [UIImage systemImageNamed:sym withConfiguration:
                            [UIImageSymbolConfiguration configurationWithPointSize:9.5 weight:UIImageSymbolWeightBold]];

    id iconId = [CLDSettings.shared objectForKey:@"app.icon"];
    UIImage *iconImg = ([iconId isKindOfClass:NSString.class] && [(NSString *)iconId length])
        ? [UIImage imageNamed:[@"cld_icon_" stringByAppendingString:(NSString *)iconId]]
        : nil;
    UIImage *img = iconImg ?: [UIImage imageNamed:@"cld_logo"];
    if (img) self.iconView.image = img;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.sheenLayer.colors = @[
        (id)[acc colorWithAlphaComponent:(mode == 1 ? 0.24 : 0.18)].CGColor,
        (id)[UIColor colorWithWhite:0 alpha:0].CGColor,
        (id)[acc colorWithAlphaComponent:(mode == 1 ? 0.14 : 0.10)].CGColor,
    ];
    [CATransaction commit];
}

- (void)layoutCutoutLogo {
    UIView *hostView = self.rootViewController.view ?: self;
    CGRect b = hostView.bounds.size.width > 0 ? hostView.bounds : self.bounds;
    if (b.size.width <= 0 || b.size.height <= 0) return;
    // Hide in landscape so it never floats over fullscreen horizontal video or side cutouts.
    BOOL landscape = (b.size.width > b.size.height) || UIInterfaceOrientationIsLandscape(self.windowScene.interfaceOrientation);
    BOOL enabled = [CLDSettings.shared boolForKey:@"ui.notchLogo"] && !CLDModDisabled();
    CGFloat safeTop = MAX(hostView.safeAreaInsets.top, self.safeAreaInsets.top);
    UIStatusBarManager *sbm = self.windowScene.statusBarManager;
    CGFloat sbHeight = sbm ? sbm.statusBarFrame.size.height : 0.0;
    BOOL sbHidden = sbm ? sbm.isStatusBarHidden : NO;
    if (safeTop < 1.0) safeTop = sbHeight;

    CLDHardwareCutoutInfo hw = CLDDetectHardwareCutout(safeTop);
    NSInteger mode = [CLDSettings.shared integerForKey:@"ui.notchLogoMode"];
    BOOL isPad = (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad);
    // Mode 0 («За вырезом») ONLY renders inside a physical Notch or Dynamic Island: on flat-top phones
    // (iPhone SE / 8) and iPads, top-center holds the system clock or Multitasking "..." pill, so Mode 0 hides.
    // Mode 1 («Под вырезом») still renders cleanly below the status bar when status bar is visible.
    BOOL hideForSystemUI = ((isPad || hw.kind == CLDCutoutNone) && mode == 0) || (sbHidden && (mode == 1 || hw.kind == CLDCutoutNone));
    self.pill.hidden = landscape || !enabled || hideForSystemUI;
    [self syncConflictMonitor];
    if (self.pill.hidden) return;

    CGFloat zoom = CLDDisplayZoomScale(self.screen);

    // Safe horizontal corridor between left status-bar clock/pill (~94 pt) and right signal/Wi-Fi/battery (~94 pt).
    CGFloat safeCenterCorridor = MAX(76.0, b.size.width - 190.0);
    CGFloat pillW = 118.0, pillH = 32.0, pillY = 13.0, iconSz = 18.5, fontSz = 11.5;

    if (mode == 1) {
        // Mode 1: «Под вырезом (всегда виден)» — visible below the physical cutout / Safe Area top.
        CGFloat topBase = MAX(safeTop, sbHeight);
        if (topBase < 20.0) topBase = 20.0;
        pillW = MIN(112.0, safeCenterCorridor);
        pillH = 24.0;
        pillY = round(topBase + 3.0);
        iconSz = 15.5;
        fontSz = 11.0;
    } else if (hw.kind == CLDCutoutDynamicIsland) {
        // True Dynamic Island hardware (14 Pro+, 15/16/17 series, excl. 16e & excl. 12/13 mini!).
        // Native island is 126x37 pt and its bottom edge sits 11 pt above normal safeTop (59/62/68 pt).
        // Scale proportionally when Display Zoom is active so the pill always stays 2 pt inside the island.
        CGFloat normalTop = (sbHeight > 0.0 && safeTop > sbHeight + 14.0) ? sbHeight : safeTop;
        CGFloat islandH = round(37.0 * zoom);
        CGFloat islandW = round(126.0 * zoom);
        CGFloat bottomGap = round(11.0 * zoom);
        CGFloat islandY = MAX(round(9.0 * zoom), normalTop - bottomGap - islandH);

        pillW = MIN(islandW - 6.0, safeCenterCorridor + 14.0);
        pillH = MAX(24.0, islandH - 4.0);
        pillY = islandY + round((islandH - pillH) * 0.5);
        iconSz = round(18.5 * zoom * 2.0) * 0.5;
        fontSz = MAX(10.5, round(12.0 * zoom * 2.0) * 0.5);
    } else if (hw.kind == CLDCutoutNotch) {
        // Classic Notch (X/XS/XR/11/12/12 mini) & Narrow Notch (13/13 mini/14/14 Plus/16e).
        // Physical notch depth is ~30 pt (classic) or ~32 pt (narrow), regardless of safeTop (44/47/48/50 pt)
        // or double-height In-Call status bar! Keeping pillY + pillH <= notchDepth - 2 pt ensures 0 pt protrusion!
        CGFloat notchDepth = (hw.narrowNotch ? 31.5 : 29.5) * zoom;
        CGFloat maxNotchW  = (hw.narrowNotch ? 148.0 : 186.0) * zoom;
        pillH = MAX(20.0, round(23.5 * zoom));
        pillW = MIN(round(118.0 * zoom), MIN(maxNotchW, safeCenterCorridor));
        pillY = MAX(2.0, round((notchDepth - pillH) * 0.5));
        iconSz = MAX(14.0, round(15.5 * zoom * 2.0) * 0.5);
        fontSz = MAX(10.0, round(11.0 * zoom * 2.0) * 0.5);
    } else {
        // Home-button iPhones (SE 2/3, 8), iPads, and non-notched screens:
        // Fit cleanly inside the empty top-center status bar corridor (20..24 pt), even if an In-Call bar doubles safeTop.
        CGFloat barH = (sbHeight >= 18.0 && sbHeight <= 26.0) ? sbHeight : 20.0;
        pillH = MIN(18.0, MAX(16.0, barH - 2.0));
        pillW = MIN(98.0, safeCenterCorridor);
        pillY = MAX(1.0, round((barH - pillH) * 0.5));
        iconSz = 12.5;
        fontSz = 10.0;
    }

    CGRect pillFrame = CGRectMake(round((b.size.width - pillW) * 0.5), pillY, pillW, pillH);
    self.pill.frame = pillFrame;
    self.pill.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    self.pill.layer.cornerRadius = pillH * 0.5;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.sheenLayer.frame = self.pill.bounds;
    [CATransaction commit];

    UIFont *baseFont = [UIFont systemFontOfSize:fontSz weight:UIFontWeightBold];
    UIFontDescriptor *rd = [baseFont.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    self.titleLabel.font = rd ? [UIFont fontWithDescriptor:rd size:fontSz] : baseFont;
    self.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.titleLabel.minimumScaleFactor = 0.72;
    BOOL showSpark = (pillW >= 110.0);
    CGFloat sparkSz = showSpark ? (pillH >= 28.0 ? 10.0 : 9.0) : 0.0;
    CGFloat gap1 = 4.5, gap2 = showSpark ? 3.5 : 0.0;
    CGFloat maxTextW = pillW - iconSz - sparkSz - gap1 - gap2 - 12.0;
    CGSize textSz = [self.titleLabel sizeThatFits:CGSizeMake(MAX(20.0, maxTextW), pillH)];
    textSz.width = MIN(textSz.width, MAX(20.0, maxTextW));
    CGFloat contentW = iconSz + gap1 + textSz.width + (showSpark ? (gap2 + sparkSz) : 0.0);
    CGFloat startX = round((pillW - contentW) * 0.5);

    self.iconView.frame = CGRectMake(startX, round((pillH - iconSz) * 0.5), iconSz, iconSz);
    self.iconView.layer.cornerRadius = iconSz * 0.30;
    self.titleLabel.frame = CGRectMake(startX + iconSz + gap1, round((pillH - textSz.height) * 0.5), textSz.width, textSz.height);
    self.sparkView.hidden = !showSpark;
    if (showSpark) {
        self.sparkView.frame = CGRectMake(CGRectGetMaxX(self.titleLabel.frame) + gap2, round((pillH - sparkSz) * 0.5), sparkSz, sparkSz);
    }
    [self updateBelowModeVisibility];
}

@end

static CLDNotchLogoWindow *gNotchWindow = nil;

static void CLDRefreshNotchLogo(void) {
    if (CLDModDisabled()) {
        [gNotchWindow.conflictTimer invalidate];
        gNotchWindow.hidden = YES;
        gNotchWindow = nil;
        return;
    }
    BOOL enabled = [CLDSettings.shared boolForKey:@"ui.notchLogo"];
    if (!enabled) {
        gNotchWindow.hidden = YES;
        [gNotchWindow syncConflictMonitor];
        return;
    }
    if (gSplashWindow && !gSplashWindow.hidden) {
        gNotchWindow.hidden = YES;
        [gNotchWindow syncConflictMonitor];
        return;
    }
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:UIWindowScene.class]) {
            if (!scene || s.activationState == UISceneActivationStateForegroundActive) {
                scene = (UIWindowScene *)s;
            }
            if (s.activationState == UISceneActivationStateForegroundActive) break;
        }
    }
    if (!scene) return;
    if (gNotchWindow && gNotchWindow.windowScene != scene) {
        [gNotchWindow.conflictTimer invalidate];
        gNotchWindow.hidden = YES;
        gNotchWindow.windowScene = nil;
        gNotchWindow = nil;
    }
    if (!gNotchWindow) {
        CLDNotchLogoWindow *w = [[CLDNotchLogoWindow alloc] initWithWindowScene:scene];
        w.windowLevel = UIWindowLevelStatusBar + 1;
        w.layer.name = @"cld.notch.win";
        w.backgroundColor = UIColor.clearColor;
        w.userInteractionEnabled = NO;

        CLDNotchLogoRootVC *vc = [CLDNotchLogoRootVC new];
        vc.view.layer.name = @"cld.notch.root";
        vc.view.backgroundColor = UIColor.clearColor;
        vc.view.userInteractionEnabled = NO;
        w.rootViewController = vc;

        UIView *pill = [UIView new];
        pill.userInteractionEnabled = NO;
        pill.layer.name = @"cld.notch.pill";
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        pill.layer.borderWidth = 0.85;
        pill.clipsToBounds = YES;

        CAGradientLayer *sheen = [CAGradientLayer layer];
        sheen.name = @"cld.notch.sheen";
        sheen.startPoint = CGPointMake(0.0, 0.0);
        sheen.endPoint = CGPointMake(1.0, 1.0);
        [pill.layer insertSublayer:sheen atIndex:0];

        UIImage *img = [UIImage imageNamed:@"cld_logo"];
        UIImageView *iv = [[UIImageView alloc] initWithImage:img ?: [UIImage systemImageNamed:@"pawprint.fill"]];
        iv.layer.name = @"cld.notch.icon";
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        iv.layer.borderWidth = 0.5;
        iv.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
        iv.tintColor = UIColor.whiteColor;
        [pill addSubview:iv];

        UILabel *lbl = [UILabel new];
        lbl.layer.name = @"cld.notch.title";
        lbl.text = @"MeowTok";
        lbl.textAlignment = NSTextAlignmentLeft;
        [pill addSubview:lbl];

        UIImageView *spark = [UIImageView new];
        spark.layer.name = @"cld.notch.spark";
        spark.contentMode = UIViewContentModeScaleAspectFit;
        [pill addSubview:spark];

        [vc.view addSubview:pill];
        w.pill = pill;
        w.sheenLayer = sheen;
        w.iconView = iv;
        w.titleLabel = lbl;
        w.sparkView = spark;
        gNotchWindow = w;
    }
    BOOL wasHidden = gNotchWindow.hidden;
    gNotchWindow.hidden = NO;
    [gNotchWindow applyAccentStyle];
    [gNotchWindow layoutCutoutLogo];
    if (wasHidden && gSplashDone) {
        gNotchWindow.alpha = 0;
        [UIView animateWithDuration:0.22 animations:^{ gNotchWindow.alpha = 1; }];
    }
}

%ctor {
    gLaunchAt = CFAbsoluteTimeGetCurrent();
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
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        [gNotchWindow syncConflictMonitor];
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        [gNotchWindow.conflictTimer invalidate];
        gNotchWindow.conflictTimer = nil;
    }];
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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDReleaseSplashPlayback();
        if (gSplashWindow) {
            gSplashWindow.hidden = YES;
            gSplashWindow.rootViewController = nil;
            gSplashWindow.windowScene = nil;
            gSplashWindow = nil;
        }
        gSplashDone = YES;
        CLDRefreshNotchLogo();
    });
}
