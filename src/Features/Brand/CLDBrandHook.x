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
static BOOL gSplashDone = NO;
static CFAbsoluteTime gLaunchAt = 0;
static os_unfair_lock gSplashLock = OS_UNFAIR_LOCK_INIT;
static BOOL gSplashActive = YES;
static NSHashTable *gDeferredEngines = nil;
static NSHashTable<AVPlayer *> *gDeferredAVPlayers = nil;
static void CLDRefreshNotchLogo(void);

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
    vc.view.layer.name = @"cld.splash.root";
    vc.view.backgroundColor = midBg;
    w.rootViewController = vc;

    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.name = @"cld.splash.grad";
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

@interface CLDNotchLogoWindow : UIWindow
@property (nonatomic, strong) UIView *pill;
@property (nonatomic, strong) CAGradientLayer *sheenLayer;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIImageView *sparkView;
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

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self layoutCutoutLogo];
}

- (void)applyAccentStyle {
    BOOL ny = CLDNewYearEnabled();
    UIColor *acc = ny ? [CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent]
                      : (CLDTheme.shared.accentBright ?: [UIColor colorWithRed:0.65 green:0.55 blue:0.98 alpha:1]);
    // Pure OLED black blends invisibly with the hardware cutout while looking crisp in screenshots/recordings.
    self.pill.backgroundColor = UIColor.blackColor;
    self.pill.layer.borderColor = [acc colorWithAlphaComponent:ny ? 0.56 : 0.46].CGColor;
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
        (id)[acc colorWithAlphaComponent:0.18].CGColor,
        (id)[UIColor colorWithWhite:0 alpha:0].CGColor,
        (id)[acc colorWithAlphaComponent:0.10].CGColor,
    ];
    [CATransaction commit];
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

    CGFloat pillW = 120.0, pillH = 33.0, pillY = 13.0, iconSz = 19.0, fontSz = 12.0;
    BOOL isDynamicIsland = (safeTop >= 50.0);
    BOOL isNotch = (!isDynamicIsland && safeTop >= 40.0);

    if (isDynamicIsland) {
        // Dynamic Island iPhones (14 Pro / 15 / 15 Plus / 15 Pro / 15 Pro Max / 16 / 16 Plus /
        // 16 Pro / 16 Pro Max / 17 / 17 Air / 17 Pro / 17 Pro Max & future models):
        // Hardware island is 126x37 pt and its bottom sits 11 pt above safeTop:
        //   safeTop=59 (14 Pro / 15 / 15 Pro / 16) -> island y=11..48 -> pill y=13, h=33 (2pt inset)
        //   safeTop=62 (16 Pro / 17 / 17 Pro)      -> island y=14..51 -> pill y=16, h=33 (2pt inset)
        //   safeTop=68 (17 Air)                    -> island y=20..57 -> pill y=22, h=33 (2pt inset)
        //   safeTop=50..57 (Display Zoom mode)     -> zoomed island   -> compact 106x29 pill
        if (safeTop >= 58.0) {
            CGFloat islandY = MAX(11.0, safeTop - 48.0);
            pillY = islandY + 2.0;
            pillW = 120.0;
            pillH = 33.0;
            iconSz = 19.0;
            fontSz = 12.0;
        } else {
            pillY = MAX(9.0, round((safeTop - 29.0) * 0.5) - 2.0);
            pillW = 106.0;
            pillH = 29.0;
            iconSz = 16.5;
            fontSz = 11.0;
        }
    } else if (isNotch) {
        // Notched iPhones (X / XS / XR / 11 / 12 / 12 mini / 13 / 13 mini / 14 / 14 Plus / 16e):
        // Narrowest notch (13/14/16e) is ~162x31 pt flush at y=0; 132x27 pt hugs the top edge cleanly.
        pillY = 0.0;
        pillW = 132.0;
        pillH = 27.0;
        iconSz = 17.0;
        fontSz = 11.5;
    } else {
        // Classic Home-button iPhones (SE / 8 / 7): compact top-center badge.
        pillY = 1.0;
        pillW = 98.0;
        pillH = 18.0;
        iconSz = 13.0;
        fontSz = 10.5;
    }

    self.pill.frame = CGRectMake(round((b.size.width - pillW) * 0.5), pillY, pillW, pillH);
    if (isNotch) {
        self.pill.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        self.pill.layer.cornerRadius = 13.5;
    } else {
        self.pill.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        self.pill.layer.cornerRadius = pillH * 0.5;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.sheenLayer.frame = self.pill.bounds;
    [CATransaction commit];

    self.titleLabel.font = [CLDTheme.shared displayFontOfSize:fontSz weight:UIFontWeightBold];
    BOOL showSpark = (pillW >= 116.0);
    CGFloat sparkSz = showSpark ? 10.0 : 0.0;
    CGFloat gap1 = 4.5, gap2 = showSpark ? 3.5 : 0.0;
    CGFloat maxTextW = pillW - iconSz - sparkSz - gap1 - gap2 - 14.0;
    CGSize textSz = [self.titleLabel sizeThatFits:CGSizeMake(MAX(20.0, maxTextW), pillH)];
    textSz.width = MIN(textSz.width, MAX(20.0, maxTextW));
    CGFloat contentW = iconSz + gap1 + textSz.width + (showSpark ? (gap2 + sparkSz) : 0.0);
    CGFloat startX = round((pillW - contentW) * 0.5);
    CGFloat yBias = isNotch ? 1.0 : 0.0;

    self.iconView.frame = CGRectMake(startX, round((pillH - iconSz) * 0.5 + yBias), iconSz, iconSz);
    self.iconView.layer.cornerRadius = iconSz * 0.30;
    self.titleLabel.frame = CGRectMake(startX + iconSz + gap1, round((pillH - textSz.height) * 0.5 + yBias), textSz.width, textSz.height);
    self.sparkView.hidden = !showSpark;
    if (showSpark) {
        self.sparkView.frame = CGRectMake(CGRectGetMaxX(self.titleLabel.frame) + gap2, round((pillH - sparkSz) * 0.5 + yBias), sparkSz, sparkSz);
    }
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
    if (gSplashWindow && !gSplashWindow.hidden) {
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
        w.layer.name = @"cld.notch.win";
        w.backgroundColor = UIColor.clearColor;
        w.userInteractionEnabled = NO;

        UIViewController *vc = [UIViewController new];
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
