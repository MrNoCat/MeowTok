// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDFiles.h"
#import "CLDSettingsViewController.h"
#import "CLDColorPicker.h"
#import "CLDLoc.h"
#import "CLDVersion.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"
#import "CLDSurfaceView.h"
#import "CLDRowView.h"
#import "CLDBentoUI.h"
#import "CLDSheet.h"
#import "CLDAdminViewController.h"
#import "CLDTileGrid.h"
#import "CLDRegistry.h"
#import "CLDRegionHook.h"
#import "CLDStreak.h"
#import "CLDRuntimeScanner.h"
#import "CLDUpdate.h"
#import "CLDShapes.h"
#import "CLDDownloader.h"
#import "CLDDownloadHUD.h"
#import "CLDKonata.h"
#import "CLDPickerHost.h"
#import "CLDBadgeView.h"
#import "CLDSparkChip.h"
#import "CLDSectionArt.h"
#import "CLDCatAsset.h"
#import "CLDPreviewArt.h"
#import "CLDPreviewAvatar.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <stdatomic.h>
UIImage *CLDAvatarFramePreview(NSInteger kind);
NSString *CLDCrashReportText(NSUInteger maxFiles);
BOOL CLDTikTokGlassOn(void);   // CLDTikTokGlass.x
BOOL CLDStreakClosed(void);
NSData *CLDEmojiFixSpacing(NSData *font);
NSDictionary *CLDSocialMe(NSString *uid);
UIImage *CLDLiftSubject(UIImage *img);
NSDictionary *CLDSocialRec(NSString *uid);
NSArray<NSString *> *CLDSocialRecUIDs(void);
void CLDSocialPublishMe(NSDictionary *fields, void (^done)(BOOL ok, NSString *msg));
BOOL CLDSocialNeedsVerify(void);                                              // CLDSocial.m (2.1.40)
BOOL CLDVerifyIsVerified(void);                                               // CLDVerify.x (2.1.40)
void CLDVerifyProbe(void (^done)(BOOL available));                             // CLDVerify.x (2.1.40)
void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified));  // CLDVerify.x (2.1.40)
BOOL CLDSocialLastWasOtherDevice(void);
void CLDSocialRequestRebind(void (^done)(BOOL ok, NSString *msg));
void CLDSocialSetRec(NSString *uid, BOOL on, NSString *reason, void (^done)(BOOL ok, NSString *msg));
void CLDPickPhoto(UIViewController *host, void (^done)(UIImage *img));
void CLDShowBadgeOrder(UIViewController *host, NSArray<CLDBadgeDef *> *defs, void (^done)(NSArray<NSString *> *order));
NSURL *CLDEmojiDir(void);
NSURL *CLDEmojiFileFor(NSString *name);
BOOL CLDEmojiFileUsable(NSURL *url);
UIImage *CLDEmojiPreview(NSURL *url);
NSArray<NSString *> *CLDTopTabsKnown(void);
UIView *CLDTopTabsPreview(void);
UIView *CLDTakoPreview(void);
NSString *CLDCommentBGSet(NSURL *src);               // CLDCommentBackground.x (2.1.4)
NSArray<NSString *> *CLDSponsorIDs(void);             // CLDSponsorSkip.x (TikTokBlock / SponsorBlock Pro)
BOOL CLDSponsorEnabled(NSString *sid);
NSString *CLDSponsorStatsSummary(void);
NSString *CLDSponsorDetailedStatsText(void);
NSInteger CLDSponsorCachedCount(void);
void CLDSponsorClearCache(void);
void CLDSponsorResetStats(void);
NSString *CLDSponsorCurrentVideoID(void);
double CLDSponsorCurrentTime(void);
double CLDSponsorCurrentDuration(void);
double CLDSponsorMarkStartTime(void);
void CLDSponsorSetMarkStart(void);
void CLDSponsorClearMarkStart(void);
NSString *CLDSponsorLiveStatus(void);
NSString *CLDSponsorLearnedSummary(void);
void CLDSponsorRefreshLearned(void (^done)(BOOL ok));
void CLDSponsorSubmitManual(double start, double end, NSString *category, void (^done)(BOOL ok, NSString *msg));
BOOL CLDSponsorSpeechPossible(NSArray<NSString *> *phrases);   // CLDSponsorSpeech.m (RU/UK/EN)
NSString *CLDSponsorName(NSString *sid);
id CLDMusicModelFromAweme(id aweme);                           // CLDMusicSave.x (Yandex Music & Spotify)
NSString *CLDMusicDisplayTitleFromAweme(id aweme);
void CLDMusicOpenInYandex(id musicModel, NSArray *externalModels, NSString *fallbackQuery, void (^done)(void));
void CLDMusicOpenInSpotify(id musicModel, NSArray *externalModels, NSString *fallbackQuery, void (^done)(void));
void CLDShowFlagsEditor(UIViewController *from);      // CLDFlagsEditor.m (2.1.4)
BOOL CLDSafariExtensionInstalled(void);               // CLDSafariLinks.x (2.1.8)
NSString *CLDSocialTransferCode(void);                // CLDSocial.m (2.1.8)
BOOL CLDSocialAdoptCode(NSString *code);              // CLDSocial.m (2.1.8)
void CLDShowSafariGuide(UIViewController *from);      // CLDSafariLinks.x (2.1.8)
BOOL CLDLockIsSet(void);                              // CLDPrivacy.x (2.1.4)
void CLDLockSet(NSString *password, NSString *codeWord);
void CLDLockPrompt(void (^unlocked)(void));
NSString *CLDMoodName(NSInteger v);                 // CLDFeedButtons.x (0.98)
void CLDMoodPick(UIViewController *from);
void CLDMoodSearch(UIViewController *from);
UIView *CLDMotionFXPreview(NSInteger kind);
void CLDScreamerShowNow(void);
BOOL CLDScreamerHasImage(void);
BOOL CLDScreamerHasSound(void);
void CLDScreamerSaveImage(UIImage *img);
void CLDScreamerReset(void);
void CLDScreamerPickSound(UIViewController *host, void (^done)(NSString *));
UIImage *CLDScreamerPreviewImage(void);
void CLDAvariykaShowNow(void);
void CLDChatFolderCreate(UIViewController *host);
UIImage *CLDAvariykaPreviewImage(void);
UIImage *CLDEmojiSystemPreview(void);
BOOL CLDFontIsCBDT(NSData *font);
NSData *CLDConvertCBDTToSbix(NSData *font);
void CLDOfflineApply(long long n);
void CLDDeleteAllReposts(UIViewController *host);
#import <CoreText/CoreText.h>
#import <objc/message.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// Feature-flag keys (shared with hooks as those features land)
static NSString * const kFlagDownloads  = @"feature.downloads";
static NSString * const kFlagHideAds    = @"feature.hideAds";
static NSString * const kFlagOLED       = @"feature.oledShift";
static NSString * const kFlagGlobalFont = @"feature.globalFont";
static NSString * const kFlagAvatarShape = @"feature.avatarShape";

// Round gradient swatch for a badge's nickname gradient.
static UIImage *CLDGradSwatch(uint32_t a, uint32_t b) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(26, 26)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextAddEllipseInRect(c, CGRectMake(1, 1, 24, 24));
        CGContextClip(c);
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        NSArray *cols = @[ (id)[CLDTheme colorFromHex:a].CGColor, (id)[CLDTheme colorFromHex:b].CGColor ];
        CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)cols, NULL);
        CGContextDrawLinearGradient(c, g, CGPointMake(0, 0), CGPointMake(26, 26), 0);
        CGGradientRelease(g); CGColorSpaceRelease(sp);
    }];
}

static const NSInteger kGrantedPage = 25;

BOOL CLDDeviceHas120Hz(void);

@interface CLDSettingsScroll : UIScrollView
@end
@implementation CLDSettingsScroll
- (BOOL)touchesShouldCancelInContentView:(UIView *)view { return YES; }
@end

@interface CLDSettingsViewController () <UIDocumentPickerDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, copy) NSString *pickingColorKey;   // settings key the open colour picker writes
@property (nonatomic, copy) NSArray<NSString *> *pickingBadge;   // @[uid, cid] while picking a badge picture
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) CAGradientLayer *glow;
@property (nonatomic, strong) UISearchTextField *search;   // «Поиск функций», above the list (survives rebuilds)
// 0.38 menu: nil = the home screen (header, section tiles); a section's title = that section's page.
@property (nonatomic, copy) NSString *page;
@property (nonatomic, copy) NSString *subpage;   // 2.1.31: a group of the page, shown as a page of its own
@property (nonatomic, strong) UIButton *floatBack;   // 2.1.31: the back arrow pinned over the list
@property (nonatomic) NSInteger pageIndex, pageCount;
@property (nonatomic, strong) CLDBadgeDef *gradBadge;   // 2.1.4: the custom badge whose gradient is being picked
@property (nonatomic, copy) NSString *gradFirst;   // «3 / 7» on a section page
@end

static const NSInteger kSectionTag = 0x5EC7;   // a section title in the stack
static const NSInteger kPinsTag    = 0x51AA;   // pinned tiles container on home screen
static _Atomic uint64_t gSettingsUIGen = 1;
static NSString *CLDFold(NSString *s);

// A section tile on the home screen: a scalloped chip, the name, what is inside.
@interface CLDMenuTile : UIControl
@property (nonatomic, copy) NSString *section;
@property (nonatomic, strong) UIView *card;
@end
void CLDTelegramSetHidden(BOOL hidden, void (^done)(BOOL ok, NSString *msg));   // CLDPatcherAccount.m

@implementation CLDMenuTile
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    if (UIAccessibilityIsReduceMotionEnabled()) { self.transform = CGAffineTransformIdentity; return; }
    [UIView animateWithDuration:h ? 0.12 : 0.35 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ self.transform = h ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity; }
                     completion:nil];
}
@end

// 0.69: «Огонёк» is closed for repair — two planks nailed across its tile and a «На ремонте» sign.
static UIView *CLDPlank(CGFloat angle) {
    UIView *p = [UIView new];
    p.userInteractionEnabled = NO;
    p.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.colors = @[(id)[CLDTheme colorFromHex:0xB07A45].CGColor, (id)[CLDTheme colorFromHex:0x8A5A2E].CGColor];
    g.startPoint = CGPointMake(0, 0); g.endPoint = CGPointMake(0, 1);
    g.cornerRadius = 5;
    g.borderWidth = 1;
    g.borderColor = [CLDTheme colorFromHex:0x5E3B1C].CGColor;
    g.name = @"cld.wood";
    [p.layer addSublayer:g];
    for (int i = 0; i < 2; i++) {   // grain
        CALayer *line = [CALayer layer];
        line.backgroundColor = [CLDTheme colorFromHex:0x6E4724 alpha:0.45].CGColor;
        line.name = i ? @"cld.grain1" : @"cld.grain0";
        [p.layer addSublayer:line];
    }
    for (int i = 0; i < 2; i++) {   // nails
        CALayer *n = [CALayer layer];
        n.backgroundColor = [CLDTheme colorFromHex:0xD8D8DC].CGColor;
        n.borderColor = [CLDTheme colorFromHex:0x6B6B70].CGColor;
        n.borderWidth = 1;
        n.cornerRadius = 3;
        n.name = i ? @"cld.nail1" : @"cld.nail0";
        [p.layer addSublayer:n];
    }
    p.transform = CGAffineTransformMakeRotation(angle);
    p.layer.shadowColor = UIColor.blackColor.CGColor;
    p.layer.shadowOpacity = 0.35;
    p.layer.shadowRadius = 3;
    p.layer.shadowOffset = CGSizeMake(0, 2);
    return p;
}

@interface CLDPlankHost : UIView
@end
@implementation CLDPlankHost
- (void)layoutSubviews {
    [super layoutSubviews];
    for (UIView *p in self.subviews) {
        CGRect b = p.bounds;
        if (p.layer.shadowOpacity > 0 && b.size.width > 1 && b.size.height > 1) {
            p.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:5].CGPath;
        }
        for (CALayer *l in p.layer.sublayers) {
            if ([l.name isEqualToString:@"cld.wood"]) l.frame = b;
            else if ([l.name isEqualToString:@"cld.grain0"]) l.frame = CGRectMake(10, b.size.height * 0.35, b.size.width - 20, 1);
            else if ([l.name isEqualToString:@"cld.grain1"]) l.frame = CGRectMake(18, b.size.height * 0.68, b.size.width - 40, 1);
            else if ([l.name isEqualToString:@"cld.nail0"]) l.frame = CGRectMake(8, b.size.height / 2 - 3, 6, 6);
            else if ([l.name isEqualToString:@"cld.nail1"]) l.frame = CGRectMake(b.size.width - 14, b.size.height / 2 - 3, 6, 6);
        }
    }
}
@end



// 2.1.1: the streak time as an iOS wheel (UIDatePicker, wheels) in a half-height sheet, «Любое время» above it.
@interface CLDDeletedPreviewBubble : UIView
@property (nonatomic, assign) NSInteger delStyle;
@property (nonatomic, strong) UIColor *delTint;
@property (nonatomic, strong) CAShapeLayer *borderLayer;
@end

@implementation CLDDeletedPreviewBubble
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.delStyle <= 0 || self.bounds.size.width < 10) {
        [self.borderLayer removeFromSuperlayer];
        self.borderLayer = nil;
        return;
    }
    if (!self.borderLayer) {
        self.borderLayer = [CAShapeLayer layer];
        self.borderLayer.name = @"cld.deletedBorder";
        self.borderLayer.zPosition = 20;
        [self.layer addSublayer:self.borderLayer];
    }
    UIColor *tint = self.delTint ?: [CLDTheme colorFromHex:0xFF4D6D];
    CGRect br = CGRectInset(self.bounds, 0.75, 0.75);
    self.borderLayer.frame = self.bounds;
    self.borderLayer.path = [UIBezierPath bezierPathWithRoundedRect:br cornerRadius:self.layer.cornerRadius].CGPath;
    self.borderLayer.strokeColor = [tint colorWithAlphaComponent:(self.delStyle == 3 ? 0.95 : 0.82)].CGColor;
    self.borderLayer.lineWidth = (self.delStyle == 1) ? 1.5 : 1.4;
    self.borderLayer.lineDashPattern = (self.delStyle == 1) ? @[@5, @3.5] : nil;
    if (self.delStyle == 2) {
        self.borderLayer.fillColor = [tint colorWithAlphaComponent:0.14].CGColor;
        self.borderLayer.shadowOpacity = 0.0;
    } else if (self.delStyle == 3) {
        self.borderLayer.fillColor = [tint colorWithAlphaComponent:0.10].CGColor;
        self.borderLayer.shadowColor = tint.CGColor;
        self.borderLayer.shadowRadius = 6.0;
        self.borderLayer.shadowOpacity = 0.55;
        self.borderLayer.shadowOffset = CGSizeZero;
    } else {
        self.borderLayer.fillColor = UIColor.clearColor.CGColor;
        self.borderLayer.shadowOpacity = 0.0;
    }
}
@end

@interface CLDTimeWheel : UIViewController
@property (nonatomic, copy) void (^done)(void);
@property (nonatomic, strong) UIDatePicker *picker;
@property (nonatomic, strong) CLDSealToggle *any;
@property (nonatomic) BOOL closing;
+ (void)showFrom:(UIViewController *)from done:(void (^)(void))done;
@end

@implementation CLDTimeWheel
+ (void)showFrom:(UIViewController *)from done:(void (^)(void))done {
    CLDTimeWheel *w = [CLDTimeWheel new];
    w.done = done;
    w.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sp = w.sheetPresentationController;
        sp.detents = @[UISheetPresentationControllerDetent.mediumDetent];
        sp.prefersGrabberVisible = YES;
        sp.preferredCornerRadius = 28;
    }
    [CLDPickerHost present:w from:from];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.overrideUserInterfaceStyle = t.nothingLight ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    CLDStreak *st = CLDStreak.shared;
    self.view.backgroundColor = t.surface ?: UIColor.systemBackgroundColor;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Время продления");
    title.font = [t displayFontOfSize:22 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel *anyL = [UILabel new];
    anyL.text = CLDL(@"Любое время — сразу, как серия ждёт сообщения");
    anyL.numberOfLines = 2;
    anyL.font = [t bodyFontOfSize:15 weight:UIFontWeightMedium];
    anyL.textColor = t.textPrimary;
    self.any = [[CLDSealToggle alloc] initWithFrame:CGRectMake(0, 0, 52, 34)];
    self.any.accessibilityLabel = anyL.text;
    [self.any setOn:st.anyTime animated:NO];
    [self.any addTarget:self action:@selector(anyChanged) forControlEvents:UIControlEventValueChanged];
    self.picker = [UIDatePicker new];
    self.picker.datePickerMode = UIDatePickerModeTime;
    self.picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
    self.picker.locale = [NSLocale localeWithLocaleIdentifier:@"ru_RU"];   // 24 h
    self.picker.minuteInterval = 5;
    NSDateComponents *c = [NSDateComponents new];
    c.hour = st.scheduledHour; c.minute = st.scheduledMinute;
    self.picker.date = [[NSCalendar currentCalendar] dateFromComponents:c] ?: NSDate.date;
    self.picker.tintColor = t.accentBright;
    UIButton *ok = [UIButton buttonWithType:UIButtonTypeSystem];
    [ok setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    ok.titleLabel.font = [t bodyFontOfSize:17 weight:UIFontWeightSemibold];
    [ok setTitleColor:t.controlOnFg ?: UIColor.whiteColor forState:UIControlStateNormal];
    ok.backgroundColor = t.controlOn ?: t.accentBright;
    ok.layer.cornerRadius = t.design == CLDDesignNothing ? 12 : t.design == CLDDesignGlass ? 26 : 24;
    ok.layer.cornerCurve = kCACornerCurveContinuous;
    [ok addTarget:self action:@selector(okTapped) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[title, anyL, self.any, self.picker, ok]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v]; }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:g.topAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:22],
        [anyL.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:14],
        [anyL.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:22],
        [anyL.trailingAnchor constraintEqualToAnchor:self.any.leadingAnchor constant:-12],
        [self.any.centerYAnchor constraintEqualToAnchor:anyL.centerYAnchor],
        [self.any.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-22],
        [self.any.widthAnchor constraintEqualToConstant:52],
        [self.any.heightAnchor constraintEqualToConstant:34],
        [self.picker.topAnchor constraintEqualToAnchor:anyL.bottomAnchor constant:6],
        [self.picker.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [ok.topAnchor constraintGreaterThanOrEqualToAnchor:self.picker.bottomAnchor constant:6],
        [ok.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-14],
        [ok.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:22],
        [ok.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-22],
        [ok.heightAnchor constraintEqualToConstant:50],
    ]];
    self.picker.alpha = self.any.isOn ? 0.3 : 1;
    self.picker.userInteractionEnabled = !self.any.isOn;
}
- (void)anyChanged {
    BOOL anyOn = self.any.isOn;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        self.picker.alpha = anyOn ? 0.3 : 1;
    } else {
        [UIView animateWithDuration:0.25 animations:^{ self.picker.alpha = anyOn ? 0.3 : 1; }];
    }
    self.picker.userInteractionEnabled = !anyOn;
    [[UISelectionFeedbackGenerator new] selectionChanged];
}
- (void)okTapped {
    if (self.closing) return;
    self.closing = YES;
    CLDStreak *st = CLDStreak.shared;
    NSDateComponents *c = [[NSCalendar currentCalendar] components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:self.picker.date];
    if (!self.any.isOn) [st setScheduledHour:c.hour minute:c.minute];
    st.anyTime = self.any.isOn;
    void (^d)(void) = self.done;
    [self dismissViewControllerAnimated:YES completion:^{ if (d) d(); }];
}
@end

// The screen's own corner radius: 0 on a Home-button iPhone (SE, 8), ~39–55 pt on Face ID ones.
static CGFloat CLDScreenCornerRadius(void) {
    CGFloat r = -1;
    @try { id v = [UIScreen.mainScreen valueForKey:@"_displayCornerRadius"]; if ([v respondsToSelector:@selector(doubleValue)]) r = [v doubleValue]; }
    @catch (__unused NSException *e) {}
    if (r >= 0) return r;
    UIWindow *w = UIApplication.sharedApplication.windows.firstObject;
    return w.safeAreaInsets.bottom > 0 ? 39 : 0;
}

@implementation CLDSettingsViewController {
    BOOL _didAnimateEntrance;   // entrance stagger runs once per presentation
    CFTimeInterval _entranceAt;  // 2.1.34: when the stagger started
    BOOL _rebuildPending;       // 2.1.34: a rebuild waits for the stagger to finish
    BOOL _rebuildQueued;        // coalesces multiple rebuilds in one runloop tick
    uint64_t _builtGen;         // skips redundant rebuilds in viewWillAppear when nothing changed
    NSDictionary *_lastSocialMe;
    NSMutableArray<NSString *> *_tiles;   // home: the sections met during a build, in order
    NSMutableDictionary<NSString *, CLDRowView *> *_pinRows;      // 2.1.4: every row of this build by title
    NSMutableDictionary<NSString *, NSString *> *_pinSections;    // … and the section it is in
    BOOL _wasSearching;
    BOOL _animateRebuilds;      // crossfade value-change rebuilds, not the first build
    BOOL _pickingSettings;      // the open document picker is for «Импорт настроек», not a font
    BOOL _pickingEmoji;         // … or for «Шрифт эмодзи» → «Свой файл»
    CLDTileGrid *_grid;         // 0.70: the section tiles (drag to reorder, resize)
    UIBarButtonItem *_rightBeforeEditing;
    BOOL _menuPressAdded;
    CFTimeInterval _lastPushAt;
    UILabel *_searchCountLabel;
    CLDBentoSearchEmptyView *_searchEmptyView;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    static dispatch_once_t genOnce;
    dispatch_once(&genOnce, ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        for (NSString *n in @[CLDSettingsDidChangeNotification, CLDDesignDidChangeNotification, CLDNewYearDidChangeNotification, @"CLDSocialChanged"]) {
            [nc addObserverForName:n object:nil queue:nil usingBlock:^(__unused NSNotification *x) {
                atomic_fetch_add_explicit(&gSettingsUIGen, 1, memory_order_relaxed);
            }];
        }
    });
    if (!self.page) [CLDTileGrid resetEditing];
    self.title = self.page ? @"" : @"MeowTok";   // a page has its own big title
    self.view.layer.name = @"cld.settingsBg";
    self.navigationController.view.backgroundColor = CLDTheme.shared.bg;   // no white strip under the list
    NSDictionary *curMe = CLDSocialMe([CLDRegistry.shared currentUID]);
    _lastSocialMe = [curMe isKindOfClass:NSDictionary.class] ? [curMe copy] : @{};
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(cldSocialChanged) name:@"CLDSocialChanged" object:nil];
    [nc addObserver:self selector:@selector(keyboardFrameChanged:) name:UIKeyboardWillChangeFrameNotification object:nil];

    // Presented modally (two-finger tap / no host nav) → give it a Close button.
    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.leftBarButtonItem =
            [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                          target:self action:@selector(cldClose)];
    }

    self.glow = [CAGradientLayer layer];
    self.glow.name = @"cld.settingsGlow";
    self.glow.startPoint = CGPointMake(0.5, 0);
    self.glow.endPoint = CGPointMake(0.5, 0.55);
    [self.view.layer addSublayer:self.glow];

    self.search = [UISearchTextField new];
    self.search.placeholder = CLDL(@"Поиск по настройкам");
    self.search.accessibilityLabel = CLDL(@"Поиск по настройкам");
    self.search.accessibilityHint = CLDL(@"Введите название функции или настройки");
    self.search.translatesAutoresizingMaskIntoConstraints = NO;
    self.search.returnKeyType = UIReturnKeySearch;
    self.search.autocorrectionType = UITextAutocorrectionTypeNo;
    self.search.clearButtonMode = UITextFieldViewModeWhileEditing;
    [self.search addTarget:self action:@selector(searchChanged) forControlEvents:UIControlEventEditingChanged];
    [self.search addTarget:self action:@selector(searchDone) forControlEvents:UIControlEventEditingDidEndOnExit];
    [self.view addSubview:self.search];
    self.search.hidden = self.page != nil;   // the search lives on the home screen only

    self.scroll = [[CLDSettingsScroll alloc] init];
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.scroll.alwaysBounceVertical = YES;
    self.scroll.delaysContentTouches = NO;
    self.scroll.clipsToBounds = YES;
    self.scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:self.scroll];

    self.stack = [[UIStackView alloc] init];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 24;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.stack];

    UILayoutGuide *cg = self.scroll.contentLayoutGuide, *fg = self.scroll.frameLayoutGuide, *sa = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *scrollTop = self.page
        ? [self.scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor]
        : [self.scroll.topAnchor constraintEqualToAnchor:self.search.bottomAnchor constant:10];
    NSLayoutConstraint *searchFill = [self.search.widthAnchor constraintEqualToAnchor:sa.widthAnchor constant:-32];
    searchFill.priority = UILayoutPriorityDefaultHigh;
    NSLayoutConstraint *stackFill = [self.stack.widthAnchor constraintEqualToAnchor:sa.widthAnchor constant:-32];
    stackFill.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [self.search.topAnchor constraintEqualToAnchor:sa.topAnchor constant:8],
        [self.search.centerXAnchor constraintEqualToAnchor:sa.centerXAnchor],
        [self.search.leadingAnchor constraintGreaterThanOrEqualToAnchor:sa.leadingAnchor constant:16],
        [self.search.trailingAnchor constraintLessThanOrEqualToAnchor:sa.trailingAnchor constant:-16],
        [self.search.widthAnchor constraintLessThanOrEqualToConstant:680],
        searchFill,
        [self.search.heightAnchor constraintEqualToConstant:self.page ? 0 : 48],
        scrollTop,
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],

        [self.stack.topAnchor constraintEqualToAnchor:cg.topAnchor constant:self.page ? 8 : 16],
        [self.stack.bottomAnchor constraintEqualToAnchor:cg.bottomAnchor constant:-40],
        [self.stack.centerXAnchor constraintEqualToAnchor:fg.centerXAnchor],
        [self.stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:fg.leadingAnchor constant:16],
        [self.stack.trailingAnchor constraintLessThanOrEqualToAnchor:fg.trailingAnchor constant:-16],
        [self.stack.widthAnchor constraintLessThanOrEqualToConstant:680],
        stackFill,
    ]];

    [self rebuild];
    [self applyChrome];
}

- (void)pushSettingsVC:(UIViewController *)vc {
    if (!vc || !self.navigationController) return;
    if (self.navigationController.topViewController != self) return;
    if (self.navigationController.transitionCoordinator != nil) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastPushAt < 0.36) return;
    _lastPushAt = now;
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)keyboardFrameChanged:(NSNotification *)n {
    CGRect end = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect local = [self.view convertRect:end fromView:nil];
    CGFloat overlap = MAX(0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(local) - self.view.safeAreaInsets.bottom);
    UIEdgeInsets in = self.scroll.contentInset;
    if (fabs(in.bottom - overlap) < 1) return;
    in.bottom = overlap;
    double dur = [n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    NSUInteger curve = [n.userInfo[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue];
    void (^apply)(void) = ^{
        self.scroll.contentInset = in;
        self.scroll.verticalScrollIndicatorInsets = in;
    };
    if (dur > 0.01 && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:dur delay:0 options:(curve << 16) | UIViewAnimationOptionBeginFromCurrentState animations:apply completion:nil];
    } else {
        apply();
    }
}

- (void)setNeedsRebuild {
    if (_rebuildQueued) return;
    _rebuildQueued = YES;
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) s = ws;
        if (!s) return;
        s->_rebuildQueued = NO;
        if (s.isViewLoaded) [s rebuild];
    });
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.glow.frame = self.view.bounds;
}

- (void)rebuildAfterEntrance {
    CFTimeInterval left = _didAnimateEntrance ? 0.9 - (CACurrentMediaTime() - _entranceAt) : 0.9;
    if (left <= 0) { [self setNeedsRebuild]; return; }
    if (_rebuildPending) return;
    _rebuildPending = YES;
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(left * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) me = ws;
        if (!me) return;
        me->_rebuildPending = NO;
        if (me.view.window) [me setNeedsRebuild];
    });
}

// Entrance: cards fade + rise in a short stagger, once per presentation.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Back from a section page: only rebuild if settings / theme / social state actually changed while away.
    if (_didAnimateEntrance) {
        if (self.isMovingToParentViewController == NO && _builtGen != atomic_load_explicit(&gSettingsUIGen, memory_order_relaxed)) {
            [self applyChrome];
            [self rebuild];
        }
        return;
    }
    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    for (UIView *v in self.stack.arrangedSubviews) {
        v.alpha = reduceMotion ? 1 : 0;
        v.transform = reduceMotion ? CGAffineTransformIdentity
            : CGAffineTransformScale(CGAffineTransformMakeTranslation(0, 18), 0.96, 0.96);
    }
    // Opening the menu (0.42, owner: «красивее»): the whole sheet grows out of the screen's
    // middle with rounded corners and settles with a spring (the hook presents without UIKit's slide).
    UIView *nv = self.navigationController.view;
    if (!reduceMotion && self.navigationController.viewControllers.firstObject == self && self.navigationController.isBeingPresented) {
        nv.alpha = 0;
        nv.transform = CGAffineTransformMakeScale(0.86, 0.86);
        // 2.1.4 (owner: «на SE 2020 края какое-то время скруглены»): the corners went from 44 pt to 0 only when the
        // spring finished — on a square-cornered screen they stayed visibly round for a moment at full size. They
        // now shrink with the growth to the SCREEN's own corner radius (0 on a Home-button iPhone).
        CGFloat screenR = CLDScreenCornerRadius();
        nv.layer.cornerRadius = screenR;
        nv.layer.cornerCurve = kCACornerCurveContinuous;
        nv.layer.masksToBounds = YES;
        CABasicAnimation *corner = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
        corner.fromValue = @(MAX(screenR, 34));
        corner.toValue = @(screenR);
        corner.duration = 0.32;
        corner.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [nv.layer addAnimation:corner forKey:@"cld.corner"];
        [UIView animateWithDuration:0.55 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.5 options:0 animations:^{
            nv.alpha = 1;
            nv.transform = CGAffineTransformIdentity;
        } completion:^(__unused BOOL f) { nv.layer.cornerRadius = 0; nv.layer.masksToBounds = NO; }];
    }
}

// 2.1.19 (owner: «когда зажимаешь в меню мода для изменения порядка разделов, и потом выходишь из меню, этот режим
// остается включенным»): leaving the menu ends the tiles' editing; a menu opened anew starts without it.
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (_grid.editing) [_grid setEditing:NO animated:NO];
    else if (!self.page && [CLDTileGrid editingNow]) [CLDTileGrid resetEditing];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_didAnimateEntrance) return;
    _didAnimateEntrance = YES;
    _entranceAt = CACurrentMediaTime();
    if (UIAccessibilityIsReduceMotionEnabled()) {
        for (UIView *v in self.stack.arrangedSubviews) { v.alpha = 1; v.transform = CGAffineTransformIdentity; }
        _animateRebuilds = YES;
        return;
    }
    [self.stack.arrangedSubviews enumerateObjectsUsingBlock:^(UIView *v, NSUInteger i, __unused BOOL *stop) {
        [UIView animateWithDuration:0.48 delay:MIN(i * 0.032, 0.36)
             usingSpringWithDamping:0.78 initialSpringVelocity:0.45
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
            v.alpha = 1;
            v.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];
    _animateRebuilds = YES;   // from here, value changes crossfade instead of snapping
}

#pragma mark - Naming

// 2.1.4: «Графит» sits before «Свой цвет…» in the list; the list index → accent goes through this table.
static const CLDAccent kAccentOrder[] = { CLDAccentGreen, CLDAccentPurple, CLDAccentBlue, CLDAccentAmber, CLDAccentCloud, CLDAccentGraphite, CLDAccentCustom };
static NSInteger CLDAccentRow(CLDAccent a) {
    for (NSInteger i = 0; i < (NSInteger)(sizeof kAccentOrder / sizeof kAccentOrder[0]); i++) if (kAccentOrder[i] == a) return i;
    return -1;
}
- (NSArray<NSString *> *)accentNames {
    return @[CLDL(@"Зелёный"), CLDL(@"Фиолетовый"), CLDL(@"Синий"), CLDL(@"Янтарный"), CLDL(@"Облако"), CLDL(@"Графит"), CLDL(@"Свой цвет…")];
}
- (void)cldSocialChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.view.window) return;
        NSDictionary *cur = CLDSocialMe([CLDRegistry.shared currentUID]);
        NSDictionary *now = [cur isKindOfClass:NSDictionary.class] ? [cur copy] : @{};
        if ([now isEqualToDictionary:self->_lastSocialMe ?: @{}]) return;
        self->_lastSocialMe = now;
        [self rebuildAfterEntrance];
    });
}
- (NSArray<UIColor *> *)accentSwatches {
    UIColor *custom = [self colorForKey:@"accent.custom"] ?: [CLDTheme colorFromHex:0xFFFFFF];
    return @[[CLDTheme colorFromHex:0xA7E8B0], [CLDTheme colorFromHex:0xD9C2F0], [CLDTheme colorFromHex:0xA9D7F0],
             [CLDTheme colorFromHex:0xE8CE9A], [CLDTheme colorFromHex:0xA78BFA], [CLDTheme colorFromHex:0x5E6168], custom];
}
- (UIColor *)colorForKey:(NSString *)key {
    if ([key isEqualToString:@"_nickColor"]) {
        NSString *c = CLDSocialMe([CLDRegistry.shared currentUID])[@"color"];
        return [c isKindOfClass:NSString.class] && c.length == 7 ? [CLDTheme colorFromHex:(uint32_t)strtoul(c.UTF8String + 1, NULL, 16)] : nil;
    }
    if ([key isEqualToString:@"_ownerGrad"]) {
        NSArray *og = CLDSocialMe([CLDRegistry.shared currentUID])[@"ownerGrad"];
        NSUInteger idx = self.gradFirst ? 1 : 0;
        if ([og isKindOfClass:NSArray.class] && og.count == 2 &&
            [og[idx] isKindOfClass:NSString.class] && [og[idx] length] == 7) {
            return [CLDTheme colorFromHex:(uint32_t)strtoul([og[idx] UTF8String] + 1, NULL, 16)];
        }
        return [CLDTheme colorFromHex:(idx == 0 ? 0xFFD65A : 0xF0932B)];
    }
    if ([key isEqualToString:@"_badgeGrad"] && self.gradBadge) {
        return [CLDTheme colorFromHex:(self.gradFirst ? self.gradBadge.c2 : self.gradBadge.c1)];
    }
    id v = [CLDSettings.shared objectForKey:key];
    unsigned hex = 0;
    if (![v isKindOfClass:NSString.class] || [(NSString *)v length] != 6 || ![[NSScanner scannerWithString:v] scanHexInt:&hex]) return nil;
    return [CLDTheme colorFromHex:hex];
}
// Mod colour picker window; the pick is saved when the picker closes, so
// dragging through colours doesn't flood every module with change notifications.
- (void)pickColorForKey:(NSString *)key title:(NSString *)title {
    self.pickingColorKey = key;
    __weak typeof(self) ws = self;
    [CLDColorPicker showWithTitle:title initial:[self colorForKey:key] ?: CLDTheme.shared.accentBright onPick:^(UIColor *c) {
        typeof(self) me = ws;
        if (!me) return;
        [me savePickedColor:c];
    } onCancel:^{
        typeof(self) me = ws;
        if (!me) return;
        me.pickingColorKey = nil;
        me.gradFirst = nil;
        me.gradBadge = nil;
    }];
}
// The picker hands colours in Display P3 / extended sRGB; the hex is taken in plain sRGB, so the saved colour is the one
// that was seen (a P3 colour read as sRGB components could come out clamped into another one).
static NSString *CLDHexOfColor(UIColor *c) {
    if (!c) return nil;
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGColorRef m = srgb ? CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, c.CGColor, NULL) : NULL;
    if (srgb) CGColorSpaceRelease(srgb);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (m) {
        const CGFloat *p = CGColorGetComponents(m);
        size_t n = CGColorGetNumberOfComponents(m);
        r = p[0]; g = n >= 3 ? p[1] : p[0]; b = n >= 3 ? p[2] : p[0];
        CGColorRelease(m);
    } else if (![c getRed:&r green:&g blue:&b alpha:&a]) return nil;
    return [NSString stringWithFormat:@"%02lX%02lX%02lX", lround(MIN(MAX(r, 0), 1) * 255), lround(MIN(MAX(g, 0), 1) * 255), lround(MIN(MAX(b, 0), 1) * 255)];
}

// Our sheets close with their own animation after the pick callback; present once the
// previous one is really gone (bounded: ~2 s).
- (void)presentWhenFree:(UIViewController *)vc tries:(int)n {
    [CLDPickerHost present:vc from:self];
}
// What a colour window gave is saved under the key it was opened for.
- (void)savePickedColor:(UIColor *)picked {
    NSString *key = self.pickingColorKey;
    self.pickingColorKey = nil;
    NSString *hex = key ? CLDHexOfColor(picked) : nil;
    if (!hex) return;
    if ([key isEqualToString:@"_ownerGrad"]) {   // 2.1.29: the creator badge's two colours
        if (!self.gradFirst) {
            self.gradFirst = [@"#" stringByAppendingString:hex];
            __weak typeof(self) ws = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [ws pickColorForKey:@"_ownerGrad" title:CLDL(@"Второй цвет градиента")];
            });
            return;
        }
        NSArray *grad = @[self.gradFirst, [@"#" stringByAppendingString:hex]];
        self.gradFirst = nil;
        __weak typeof(self) ws = self;
        [CLDRegistry.shared setPickedGradient:@"owner"];
        [CLDRegistry.shared setNickGradientOn:YES];
        CLDSocialPublishMe(@{@"ownerGrad": grad, @"grad": @YES, @"gp": @"owner"}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        [self rebuild];
        return;
    }
    if ([key isEqualToString:@"_badgeGrad"] && self.gradBadge) {   // 2.1.4: the custom badge's own gradient
        if (!self.gradFirst) {
            self.gradFirst = [@"#" stringByAppendingString:hex];
            __weak typeof(self) ws = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [ws pickColorForKey:@"_badgeGrad" title:CLDL(@"Второй цвет градиента")];
            });
            return;
        }
        CLDBadgeDef *d = self.gradBadge;
        NSArray *grad = @[self.gradFirst, [@"#" stringByAppendingString:hex]];
        self.gradBadge = nil; self.gradFirst = nil;
        __weak typeof(self) ws = self;
        CLDSocialPublishMe(@{@"custom": @{d.bid: @{@"title": d.title ?: @"", @"desc": d.desc ?: @"", @"grad": grad}}},
                           ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        [self rebuild];
        return;
    }
    if ([key isEqualToString:@"_nickColor"]) {   // the nick colour lives on the badges server
        __weak typeof(self) ws = self;
        if ([CLDRegistry.shared nickGradientOn]) [CLDRegistry.shared setNickGradientOn:NO];
        CLDSocialPublishMe(@{@"color": [@"#" stringByAppendingString:hex], @"grad": @NO}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        [self rebuild];
        return;
    }
    [CLDSettings.shared setObject:hex forKey:key];
    if ([key isEqualToString:@"accent.custom"]) {
        if ([CLDSettings.shared boolForKey:@"feature.mood"]) {
            [CLDSettings.shared setBool:NO forKey:@"feature.mood"];
            CLDThemeSetLiveAccent(nil);
        }
        CLDSettings.shared.accent = CLDAccentCustom;
    }
    [CLDSettings.shared flush];
    CLDLog(@"colour %@ = %@", key, hex);
    [self applyChrome];
    [self rebuild];
    for (UIViewController *vc in self.navigationController.viewControllers) {
        if (vc != self && [vc isKindOfClass:CLDSettingsViewController.class]) {
            [(CLDSettingsViewController *)vc applyChrome];
        }
    }
}
- (NSArray<NSString *> *)fontFamilyNames {
    NSMutableArray *a = [@[CLDL(@"Системный"), CLDL(@"Скруглённый"), CLDL(@"С засечками"), CLDL(@"Моноширинный")] mutableCopy];
    NSString *custom = [self customFontName];
    if (custom) {
        NSString *n = [CLDL(@"Свой: ") stringByAppendingString:custom.stringByDeletingPathExtension];
        id cyr = [CLDSettings.shared objectForKey:@"font.customCyrillic"];
        if (cyr && ![cyr boolValue]) n = [n stringByAppendingString:CLDL(@" · без кириллицы")];
        [a addObject:n];
    }
    return a;
}
- (NSArray<NSString *> *)avatarShapeNames { return @[CLDL(@"Круг"), CLDL(@"Сквиркл"), CLDL(@"Печенье"), CLDL(@"Соты"), CLDL(@"Скруглённый квадрат"), CLDL(@"Цветок"), CLDL(@"Сердце"), CLDL(@"Звезда"), CLDL(@"Клевер"), CLDL(@"Ромб")]; }

- (NSString *)nameIn:(NSArray<NSString *> *)names at:(NSInteger)i {
    return (i >= 0 && i < (NSInteger)names.count) ? names[i] : names.firstObject;
}
- (NSInteger)fontScalePct {
    NSInteger pct = [CLDSettings.shared integerForKey:@"font.scalePct"];
    return (pct < 50 || pct > 200) ? 100 : pct;
}
- (NSInteger)oledLevel {   // 1..4 pt
    NSInteger i = [CLDSettings.shared integerForKey:@"oled.intensity"];
    return (i < 1 || i > 4) ? 2 : i;
}
void CLDShowScrollAnimPicker(UIViewController *host, NSInteger mode, void (^onPick)(NSInteger));
- (NSArray<NSString *> *)avatarSideNames { return @[CLDL(@"Как в TikTok"), CLDL(@"Слева"), CLDL(@"Справа")]; }
- (NSInteger)avatarSide {
    NSInteger i = [CLDSettings.shared integerForKey:@"profile.avatarSide"];
    return i >= 0 && i <= 2 ? i : 0;
}
- (NSArray<NSString *> *)typingDeleteNames { return @[CLDL(@"Как появление, наоборот"), CLDL(@"Рассыпается в пыль")]; }
- (NSInteger)typingDeleteMode {
    id v = [CLDSettings.shared objectForKey:@"typing.delete"];
    return v ? ([v boolValue] ? 1 : 0) : 1;
}
- (NSArray<NSString *> *)typingNames { return @[CLDL(@"Выкл"), CLDL(@"Подъём снизу"), CLDL(@"Размытие"), CLDL(@"Пружина"), CLDL(@"Падение"), CLDL(@"Вращение"), CLDL(@"Печатная машинка")]; }
- (float)typingSpeed {
    float v = [[CLDSettings.shared objectForKey:@"typing.speed"] floatValue];
    return v >= 0.5 ? v : 1.0f;
}

- (NSArray<NSString *> *)oledNames { return @[@"1 pt", @"2 pt", @"3 pt", @"4 pt"]; }
- (NSString *)customFontName {
    id n = [CLDSettings.shared objectForKey:@"font.custom"];
    return ([n isKindOfClass:NSString.class] && [(NSString *)n length]) ? n : nil;
}
- (NSString *)regionName {
    return CLDRegionNameAt((int)[CLDSettings.shared integerForKey:@"region.index"]);
}

#pragma mark - Build

- (UIView *)sectionLabel:(NSString *)text {
    CLDTheme *t = CLDTheme.shared;
    UIView *wrap = [UIView new];
    wrap.tag = kSectionTag;
    wrap.accessibilityLabel = text;
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [t bodyFontOfSize:13.5 weight:UIFontWeightSemibold];
    l.textColor = t.textMuted;
    if (t.design == CLDDesignNothing) {
        l.text = text.uppercaseString;
        l.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightMedium];
        l.attributedText = [[NSAttributedString alloc] initWithString:text.uppercaseString attributes:@{
            NSKernAttributeName: @1.4, NSFontAttributeName: l.font, NSForegroundColorAttributeName: t.textMuted }];
    }
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:6],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
    ]];
    return wrap;
}

// «Вышла версия»: Meow Patcher 1.0.4+ answers meowpatcher://; without it (or an older one)
// the patcher's post in the mod's Telegram channel is offered.
- (void)openPatcher {
    __weak typeof(self) ws = self;
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"meowpatcher://update"] options:@{} completionHandler:^(BOOL ok) {
        if (ok) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDSettingsViewController *s = ws;
            if (!s) return;
            [CLDSheet showConfirmFrom:s title:CLDL(@"Meow Patcher не найден")
                              message:CLDL(@"Открыть страницу релизов, где можно скачать патчер?")
                         confirmTitle:CLDL(@"Открыть") cancelTitle:CLDL(@"Отмена") onConfirm:^{
                [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://github.com/MrNoCat/MeowTok/releases/latest"] options:@{} completionHandler:nil];
            }];
        });
    }];
}

// The mod logo recoloured to the accent (cached per accent RGBA so rebuilds never re-render offscreen bitmaps).
static UIImage *CLDAccentLogo(UIImage *logo) {
    if (!logo) return nil;
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 16; });
    UIColor *accent = CLDTheme.shared.accentBright;
    CGFloat ar = 0, ag = 0, ab = 0, aa = 1;
    [accent getRed:&ar green:&ag blue:&ab alpha:&aa];
    NSString *key = [NSString stringWithFormat:@"%p|%.2f%.2f%.2f", logo, ar, ag, ab];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    CGRect r = CGRectMake(0, 0, logo.size.width, logo.size.height);
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.scale = logo.scale;
    UIImage *out = [[[UIGraphicsImageRenderer alloc] initWithSize:logo.size format:f] imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        [logo drawInRect:r];
        [accent setFill];
        UIRectFillUsingBlendMode(r, kCGBlendModeColor);
        [logo drawInRect:r blendMode:kCGBlendModeDestinationIn alpha:1];
    }];
    if (out) [cache setObject:out forKey:key];
    return out;
}

// Easter egg: «meowtok» in the header shows the owner's cat.
// The cat opens on the fifth quick tap (owner 0.42: a single tap was too easy to hit).
- (void)catTap {
    static CFAbsoluteTime first;
    static int taps;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - first > 2.0) { first = now; taps = 0; }
    if (++taps < 5) { [[[UISelectionFeedbackGenerator alloc] init] selectionChanged]; return; }
    taps = 0;
    first = 0;
    [self showCat];
}

// 2.1.4 (owner ТЗ 6.12: «окошко с фотографиями котов, их можно листать, внизу «Коты и кошки подписчиков ✅»; при
// открытии случайный короткий звук мяуканья»). Every cat on a page, the first one random. The meow is synthesised here
// (no sound files ship with the mod): a pitch that rises and falls like «мя-у», with harmonics, vibrato and a soft
// envelope — a little different each time.
static NSData *CLDMeowWAV(void) {
    const int rate = 22050;
    double dur = 0.45 + arc4random_uniform(30) / 100.0;           // 0.45–0.75 s
    double f0 = 520 + arc4random_uniform(220), peak = f0 * (1.35 + arc4random_uniform(30) / 100.0), end = f0 * 0.8;
    int n = (int)(dur * rate);
    NSMutableData *pcm = [NSMutableData dataWithLength:(NSUInteger)n * 2];
    int16_t *o = pcm.mutableBytes;
    double phase = 0;
    for (int i = 0; i < n; i++) {
        double t = (double)i / n;
        double f = t < 0.35 ? f0 + (peak - f0) * sin(t / 0.35 * M_PI_2) : peak + (end - peak) * ((t - 0.35) / 0.65);
        f *= 1 + 0.012 * sin(2 * M_PI * 6.5 * i / rate);           // vibrato
        phase += 2 * M_PI * f / rate;
        double vow = 0.5 + 0.5 * sin(M_PI * MIN(1.0, t * 1.4));      // «м» → «я» → «у»: brighter in the middle
        double v = sin(phase) + 0.55 * vow * sin(2 * phase) + 0.3 * vow * sin(3 * phase) + 0.12 * sin(4 * phase);
        double env = MIN(1.0, t / 0.08) * MIN(1.0, (1 - t) / 0.25);
        o[i] = (int16_t)(MAX(-1.0, MIN(1.0, v * env * 0.28)) * 32767);
    }
    NSMutableData *wav = [NSMutableData data];
    uint32_t dataLen = (uint32_t)pcm.length, riff = 36 + dataLen, sr = rate, br = rate * 2, fmtLen = 16;
    uint16_t fmt = 1, ch = 1, align = 2, bits = 16;
    [wav appendBytes:"RIFF" length:4]; [wav appendBytes:&riff length:4]; [wav appendBytes:"WAVEfmt " length:8];
    [wav appendBytes:&fmtLen length:4]; [wav appendBytes:&fmt length:2]; [wav appendBytes:&ch length:2];
    [wav appendBytes:&sr length:4]; [wav appendBytes:&br length:4]; [wav appendBytes:&align length:2]; [wav appendBytes:&bits length:2];
    [wav appendBytes:"data" length:4]; [wav appendBytes:&dataLen length:4]; [wav appendData:pcm];
    return wav;
}
static AVAudioPlayer *gMeow;

- (void)showCat {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.blackColor;
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    UIScrollView *pager = [UIScrollView new];
    pager.pagingEnabled = YES;
    pager.showsHorizontalScrollIndicator = NO;
    pager.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:pager];
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [pager addSubview:row];
    NSInteger first = arc4random_uniform(CLD_CAT_COUNT);
    for (int k = 0; k < CLD_CAT_COUNT; k++) {
        int i = (int)((first + k) % CLD_CAT_COUNT);
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)cld_cats[i].data length:cld_cats[i].len freeWhenDone:NO]]];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [row addArrangedSubview:iv];
        [iv.widthAnchor constraintEqualToAnchor:pager.frameLayoutGuide.widthAnchor].active = YES;
        [iv.heightAnchor constraintEqualToAnchor:pager.frameLayoutGuide.heightAnchor].active = YES;
    }
    UILabel *cap = [UILabel new];
    cap.text = CLDL(@"Коты и кошки подписчиков ✅");
    cap.textColor = UIColor.whiteColor;
    cap.font = [CLDTheme.shared displayFontOfSize:17 weight:UIFontWeightBold];
    cap.textAlignment = NSTextAlignmentCenter;
    cap.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:cap];
    UILabel *hint = [UILabel new];
    hint.text = [NSString stringWithFormat:CLDL(@"листай · %d"), CLD_CAT_COUNT];
    hint.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    hint.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:hint];
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage systemImageNamed:@"xmark.circle.fill" withConfiguration:
                     [UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    close.tintColor = [UIColor colorWithWhite:1 alpha:0.85];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:close];
    UILayoutGuide *g = vc.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [pager.topAnchor constraintEqualToAnchor:g.topAnchor constant:56],
        [pager.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor],
        [pager.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor],
        [pager.bottomAnchor constraintEqualToAnchor:cap.topAnchor constant:-14],
        [row.topAnchor constraintEqualToAnchor:pager.contentLayoutGuide.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:pager.contentLayoutGuide.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:pager.contentLayoutGuide.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:pager.contentLayoutGuide.trailingAnchor],
        [cap.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [cap.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [cap.bottomAnchor constraintEqualToAnchor:hint.topAnchor constant:-4],
        [hint.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [hint.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-16],
        [close.topAnchor constraintEqualToAnchor:g.topAnchor constant:8],
        [close.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor constant:-16],
        [close.widthAnchor constraintEqualToConstant:44],
        [close.heightAnchor constraintEqualToConstant:44],
    ]];
    __weak UIViewController *wvc = vc;
    [close addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        [gMeow stop]; gMeow = nil;
        [wvc dismissViewControllerAnimated:YES completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    UISwipeGestureRecognizer *down = [UISwipeGestureRecognizer new];
    down.direction = UISwipeGestureRecognizerDirectionDown;
    [down addTarget:self action:@selector(dismissCat:)];
    [vc.view addGestureRecognizer:down];
    [self presentWhenFree:vc tries:0];
    @try {
        gMeow = [[AVAudioPlayer alloc] initWithData:CLDMeowWAV() error:nil];
        gMeow.volume = 0.9;
        [gMeow play];
    } @catch (__unused NSException *e) {}
}

- (void)dismissCat:(UIGestureRecognizer *)g {
    [gMeow stop]; gMeow = nil;
    UIResponder *r = g.view.nextResponder;
    if ([r isKindOfClass:UIViewController.class]) {
        [(UIViewController *)r dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self.presentedViewController dismissViewControllerAnimated:YES completion:nil];
    }
}

- (CLDSurfaceView *)cardWithRows:(NSArray<CLDRowView *> *)rows {
    CLDTheme *t = CLDTheme.shared;
    // MeowTok signature floating card: unified rounded panel with subtle accent-tinted rim & crisp hairlines.
    BOOL meow = t.design == CLDDesignMaterial;
    CLDSurfaceView *card = [[CLDSurfaceView alloc] initWithRadius:meow ? 22 : t.groupRadius];
    card.elevated = NO;
    card.light = YES;   // 2.1.9: the menu's sections — Liquid Glass without a backdrop (see CLDSurfaceView)
    card.bare = NO;
    card.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *rowStack = [[UIStackView alloc] initWithArrangedSubviews:rows];
    rowStack.axis = UILayoutConstraintAxisVertical;
    rowStack.spacing = 0;
    rowStack.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:rowStack];
    [NSLayoutConstraint activateConstraints:@[
        [rowStack.topAnchor constraintEqualToAnchor:card.contentView.topAnchor],
        [rowStack.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor],
        [rowStack.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor],
        [rowStack.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor],
    ]];
    [rows enumerateObjectsUsingBlock:^(CLDRowView *row, NSUInteger i, BOOL *stop) {
        CGFloat h = [row respondsToSelector:@selector(preferredHeight)] ? [row preferredHeight] : t.rowHeight;
        [row.heightAnchor constraintEqualToConstant:h].active = YES;
        row.showSeparator = (i > 0);
        [row addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(rowLongPressed:)]];
    }];
    return card;
}

// Long press on a row: its full name and what it does (owner, 0.20).
// 2.1.4 (owner ТЗ §10: «зажми любую функцию — она с красивой анимацией закрепляется в самом верху меню»): a long press
// pins / unpins the row (at most 4); «Что это» shows its description as before.
- (NSArray<NSString *> *)pinnedTitles {
    id v = [CLDSettings.shared objectForKey:@"menu.pinned"];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
- (void)rowLongPressed:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || ![g.view isKindOfClass:CLDRowView.class]) return;
    CLDRowView *row = (CLDRowView *)g.view;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    NSString *t = row.titleText;
    if (!t.length) return;
    BOOL pinned = [[self pinnedTitles] containsObject:t];
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:t subtitle:nil
                      actions:@[pinned ? CLDL(@"Открепить") : CLDL(@"Закрепить наверху"), CLDL(@"Что это")]
                      symbols:@[pinned ? @"pin.slash" : @"pin.fill", @"info.circle"] destructive:-1 onPick:^(NSInteger i) {
        if (i == 1) { [ws showDetailOf:row]; return; }
        NSMutableArray *p = [[ws pinnedTitles] mutableCopy];
        if (pinned) [p removeObject:t];
        else {
            if (p.count >= 4) [p removeObjectAtIndex:0];   // at most 4: the oldest gives way
            [p addObject:t];
        }
        [CLDSettings.shared setObject:p forKey:@"menu.pinned"];
        [ws rebuild];
        // the pinned tile flies in at the top (only on home screen where pins are shown)
        if (!pinned && !ws.page) {
            UIView *pins = nil;
            for (UIView *sv in ws.stack.arrangedSubviews) if (sv.tag == kPinsTag) { pins = sv; break; }
            if (pins) {
                pins.transform = CGAffineTransformMakeScale(0.9, 0.9); pins.alpha = 0;
                [UIView animateWithDuration:0.45 delay:0.05 usingSpringWithDamping:0.7 initialSpringVelocity:0.5 options:0
                                 animations:^{ pins.transform = CGAffineTransformIdentity; pins.alpha = 1; } completion:nil];
                [ws.scroll setContentOffset:CGPointMake(0, -ws.scroll.adjustedContentInset.top) animated:YES];
            }
        }
    }];
}

// One pinned tile: the row's icon, name and state; a tap does what the row does (a switch flips), the pencil opens the
// section with the function's settings.
- (UIView *)pinTileFor:(CLDRowView *)row section:(NSString *)section big:(BOOL)big {
    CLDTheme *t = CLDTheme.shared;
    UIControl *tile = [UIControl new];
    tile.translatesAutoresizingMaskIntoConstraints = NO;
    BOOL toggle = row.trailingKind == CLDTrailingToggle;
    tile.backgroundColor = toggle && row.isOn ? [t.accentBright colorWithAlphaComponent:0.28] : (t.surface2 ?: t.surface);
    tile.layer.cornerRadius = 24;
    tile.layer.cornerCurve = kCACornerCurveContinuous;
    CLDSparkChip *chip = [[CLDSparkChip alloc] initWithSymbol:row.symbolName ?: @"star" soft:!(toggle && row.isOn)];
    chip.userInteractionEnabled = NO;
    chip.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *name = [UILabel new];
    name.text = row.titleText;
    name.font = [t displayFontOfSize:big ? 17 : 15 weight:UIFontWeightBold];
    name.textColor = t.textPrimary;
    name.numberOfLines = 2;
    name.adjustsFontSizeToFitWidth = YES;
    name.minimumScaleFactor = 0.75;
    name.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *state = [UILabel new];
    state.text = toggle ? (row.isOn ? CLDL(@"включено") : CLDL(@"выключено")) : (row.value.length ? row.value : @"");
    state.font = [t bodyFontOfSize:12 weight:UIFontWeightSemibold];
    state.textColor = toggle && row.isOn ? t.accentBright : t.textMuted;
    state.translatesAutoresizingMaskIntoConstraints = NO;
    for (UIView *v in @[chip, name, state]) [tile addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [tile.heightAnchor constraintEqualToConstant:big ? 84 : 118],
        [chip.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor constant:14],
        [chip.topAnchor constraintEqualToAnchor:tile.topAnchor constant:14],
        [chip.widthAnchor constraintEqualToConstant:36], [chip.heightAnchor constraintEqualToConstant:36],
        [name.leadingAnchor constraintEqualToAnchor:big ? chip.trailingAnchor : tile.leadingAnchor constant:big ? 12 : 14],
        [name.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:-40],
        big ? [name.topAnchor constraintEqualToAnchor:tile.topAnchor constant:18] : [name.topAnchor constraintEqualToAnchor:chip.bottomAnchor constant:10],
        [state.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [state.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:2],
    ]];
    __weak typeof(self) ws = self;
    __weak CLDRowView *wr = row;
    [tile addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        [[UISelectionFeedbackGenerator new] selectionChanged];
        CLDRowView *r = wr;
        if (!r) return;
        if (r.trailingKind == CLDTrailingToggle) { if (r.onToggle) r.onToggle(!r.isOn); [ws rebuild]; }
        else if (r.onTap) r.onTap();
    }] forControlEvents:UIControlEventTouchUpInside];
    if (section.length) {   // the pencil: the function's section
        UIButton *pen = [UIButton buttonWithType:UIButtonTypeSystem];
        [pen setImage:[UIImage systemImageNamed:@"pencil.circle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
        pen.tintColor = t.accentBright;
        pen.translatesAutoresizingMaskIntoConstraints = NO;
        [tile addSubview:pen];
        [NSLayoutConstraint activateConstraints:@[
            [pen.topAnchor constraintEqualToAnchor:tile.topAnchor constant:8],
            [pen.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:-8],
            [pen.widthAnchor constraintEqualToConstant:32], [pen.heightAnchor constraintEqualToConstant:32],
        ]];
        [pen addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CLDSettingsViewController *pg = [CLDSettingsViewController new];
            pg.page = section;
            pg.uiSnapshot = ws.uiSnapshot;
            pg.contextAweme = ws.contextAweme;
            [ws pushSettingsVC:pg];
        }] forControlEvents:UIControlEventTouchUpInside];
    }
    return tile;
}
- (UIView *)pinnedArea {
    NSMutableArray<UIView *> *tiles = [NSMutableArray array];
    NSArray *titles = [self pinnedTitles];
    NSMutableArray *live = [NSMutableArray array];
    for (NSString *t in titles) if (_pinRows[t]) [live addObject:t];
    if (!live.count) return nil;
    BOOL big = live.count == 1;
    for (NSString *t in live) [tiles addObject:[self pinTileFor:_pinRows[t] section:_pinSections[t] big:big]];
    UIStackView *v = [UIStackView new];
    v.tag = kPinsTag;
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 10;
    for (NSUInteger i = 0; i < tiles.count; i += 2) {
        UIStackView *h = [UIStackView new];
        h.axis = UILayoutConstraintAxisHorizontal;
        h.spacing = 10;
        h.distribution = UIStackViewDistributionFillEqually;
        [h addArrangedSubview:tiles[i]];
        if (i + 1 < tiles.count) [h addArrangedSubview:tiles[i + 1]];
        else if (!big) [h addArrangedSubview:[UIView new]];   // an odd one stays square
        [v addArrangedSubview:h];
    }
    return v;
}

- (void)showDetailOf:(CLDRowView *)row {
    if (!row) return;
    NSString *text = row.detail.length ? row.detail : row.subtitleText.length ? row.subtitleText : CLDL(@"Нажми, чтобы открыть или переключить.");
    [CLDSheet showActionsFrom:self title:row.titleText ?: @"" subtitle:text actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"]
                  destructive:-1 onPick:^(__unused NSInteger i) {}];
}

// Longer descriptions for the long press, by setting key (cached per language).
+ (NSDictionary<NSString *, NSString *> *)rowDetails {
    static NSString *cachedLang;
    static NSDictionary<NSString *, NSString *> *cached;
    NSString *lang = CLDLang();
    if (cached && [cachedLang isEqualToString:lang]) return cached;
    cachedLang = [lang copy];
    cached = @{
        @"feature.accentTint": CLDL(@"Перекрашивает элементы TikTok в цвет акцента мода: лайк, кнопку подписки, полосу перемотки (волной) и т. п."),
        @"feature.m3TabBar": CLDL(@"Нижняя панель в виде капсулы Material 3: активная вкладка раскрывается с подписью. Применяется после перезапуска TikTok."),
        @"feature.m3Profile": CLDL(@"Счётчики и описание профиля на плашках в тонах акцента, кнопки «Изменить» и «Поделиться» капсулами, аватарку можно поставить слева или справа. Применяется сразу."),
        @"feature.downloads": CLDL(@"«Поделиться» → «Скачать» открывает меню мода: видео или фото без водяного знака, аудио или скачивание как в TikTok. В историях появляется своя кнопка «Скачать»."),
        @"feature.hideAds": CLDL(@"Видео с пометкой «Реклама» не попадают в ленты."),
        @"feature.hideLive": CLDL(@"Прямые эфиры не попадают в ленту рекомендаций."),
        @"feature.hideAI": CLDL(@"Убирает из ленты видео, которые TikTok пометил как созданные ИИ."),
        @"comments.copyNoAt": CLDL(@"При копировании комментария берётся только его текст, без «@автор:» в начале."),
        @"mood.feed": CLDL(@"Пока выбрано настроение (не «Обычный»), мод смотрит хэштеги и описание видео в ленте «Для вас» и пролистывает ролики, где нет слов этого настроения — в любых формах и на русском, украинском и английском (например, для «Грустного»: #грусть, #грустное, #sad, #тоска, #одиночество…). Если подходящих долго нет, мод предложит открыть страницу хэштега. Профили, поиск и страницы хэштегов не трогаются."),
        @"comments.repost": CLDL(@"TikTok включает репост комментариев не всем. Мод отвечает экспериментам TikTok «включено», и в меню долгого нажатия на комментарий появляется «Репост». Если окно репостов начнёт вылетать — выключи. Применяется после перезапуска."),
        @"feature.profileBanner": CLDL(@"Включает функцию TikTok «фон профиля»: «Изменить профиль» → фон. Баннер видят все. После перезапуска."),
        @"feature.ghost": CLDL(@"Собеседник не видит, что ты прочитал сообщение, смотрел историю, заходил в профиль, печатаешь или в сети."),
        @"feature.keepDeleted": CLDL(@"Сообщения, которые собеседник удалил у всех, остаются у тебя в чате — можно настроить их прозрачность, рамку, цвет и метку."),
        @"feature.regionSpoof": CLDL(@"Выбранная страна применяется к запросам TikTok, данным оператора, локали и часовому поясу после перезапуска. Показ контента зависит от сервера. При выключенной подмене обработчики региона не устанавливаются."),
        @"feature.streak": CLDL(@"Когда огонёк ждёт твоего сообщения, мод сам отправляет текст огонька людям из списка «Кому продлевать» (по умолчанию включены все, выключить можно каждого). Отправка идёт, только пока TikTok открыт: в фоне iOS не даёт ему работать."),
        @"fun.zeroG": CLDL(@"Встряхни телефон — все элементы интерфейса разлетятся и будут плавать, следуя наклону телефона. Встряхни ещё раз — всё плавно вернётся на место."),
        kFlagAvatarShape: CLDL(@"Все аватарки в TikTok — в выбранной форме. Кольца историй тоже: в цвете акцента, если история не просмотрена, серые — если просмотрена."),
        @"avatar.banners": CLDL(@"Фон шапки профиля тоже обрезается по форме аватарки."),
        kFlagOLED: CLDL(@"Каждые 20 секунд весь экран незаметно сдвигается на пару точек и возвращается обратно, чтобы OLED-экран не выгорал."),
        @"feature.accentSurfaces": CLDL(@"Фоны, серые плашки, кнопки и чипы TikTok (профиль, комментарии, входящие) — в светлых или тёмных тонах акцента. Текст не меняется. Полностью — после перезапуска."),
        @"feature.videoMeta": CLDL(@"Рядом с ником автора на любом видео — сколько ему и флаг страны, откуда оно выложено. На видео из профиля заменяет надпись TikTok «· N назад»."),
        @"feature.roundCovers": CLDL(@"Обложки видео в профилях, поиске и других списках — со скруглёнными углами. Степень скругления — строкой ниже."),
        @"feature.readAll": CLDL(@"Зажми вкладку «Входящие» — мод предложит прочитать все уведомления и чаты на сервере, чтобы счётчик не висел. Работает и с режимом призрака: на время чтения он отступает."),
        @"feature.konata": CLDL(@"Над таббаром прыгают конаты на волне цвета акцента. Нажми — звук; зажми и перетащи — после броска она упадёт обратно. Всё остальное — в «Настройки конат»."),
        @"perf.mode": CLDL(@"Выключает всё, что сильно нагружает телефон: размытие в движении, эффекты листания ленты, переливание ников и их частицы, Ambient-свечение у видео, адаптивный интерфейс, невесомость, Конату и фейковые лаги, а у стеклянного таббара изгиб по краю и у капли. Твой выбор этих функций сохраняется и вернётся, когда режим выключишь. Лёгкие анимации остаются: меню, лайк, капля, нажатия."),
        @"fun.motionBlur": CLDL(@"Настоящее размытие в движении: пока лента, комментарии или длинный список (например, «Входящие») прокручиваются, картинка смазывается вдоль движения — чем быстрее, тем длиннее шлейф, как выдержка у камеры. Шапка и нижняя панель остаются чёткими. Не включается в режиме энергосбережения."),
        @"feature.accentText": CLDL(@"Тёмный и серый текст TikTok и значки (иконки вкладок, кнопок) — в тёмных и приглушённых тонах акцента. Белый текст на видео не меняется. Полностью — после перезапуска."),
    };
    return cached;
}

// 0.38 menu: the home screen shows a tile per section (a few short contextual sections stay as
// cards); a section page shows just its own card. While searching, home lists every section.
- (void)addSection:(NSString *)title rows:(NSArray<CLDRowView *> *)rows {
    if (!_pinRows) { _pinRows = [NSMutableDictionary dictionary]; _pinSections = [NSMutableDictionary dictionary]; }
    for (CLDRowView *r in rows) {
        if ([r isKindOfClass:CLDRowView.class] && r.tag != kGroupTag && r.titleText.length && !_pinRows[r.titleText]) {
            _pinRows[r.titleText] = r; _pinSections[r.titleText] = title;
        }
    }
    if (self.page) {
        if ([title isEqualToString:self.page]) [self addGroupedRows:rows];
        return;
    }
    BOOL searching = CLDFold(self.search.text ?: @"").length > 0;
    BOOL fnPage = [title hasPrefix:@"fn:"];   // 2.1.6: a function's own page — never a tile of the menu
    if (searching || [title isEqualToString:CLDL(@"Обновление")] || [title isEqualToString:CLDL(@"Это видео")]) {
        [self.stack addArrangedSubview:[self sectionLabel:fnPage ? [title substringFromIndex:3] : title]];
        [self.stack addArrangedSubview:[self cardWithRows:[self withoutGroups:rows]]];
        return;
    }
    if (fnPage) return;
    if (!_tiles) _tiles = [NSMutableArray array];
    // 2.1.5: several blocks may land in one section (small ones merged into a bigger one): one tile per section.
    if (![_tiles containsObject:title]) [_tiles addObject:title];
}

// Name, symbol and a short line for each section's tile.
- (NSString *)tileNameFor:(NSString *)section {
    if ([section hasPrefix:@"fn:"]) return [section substringFromIndex:3];
    if ([section isEqualToString:CLDL(@"Разделы")]) return CLDL(@"Дополнительно");
    if ([section isEqualToString:CLDL(@"Настройки мода")]) return CLDL(@"Экспорт и импорт");
    return section;
}

- (NSArray<NSString *> *)tileStyleFor:(NSString *)section {
    static NSString *cachedLang;
    static NSDictionary<NSString *, NSArray *> *m;
    NSString *lang = CLDLang();
    if (!m || ![cachedLang isEqualToString:lang]) {
        cachedLang = [lang copy];
        m = @{
            CLDL(@"Оформление"):        @[@"paintpalette.fill", CLDL(@"акцент, таббар, шрифт, движение")],
            CLDL(@"Профиль"):           @[@"person.crop.circle.fill", CLDL(@"вид профиля, аватар, репосты")],
            CLDL(@"Лента и видео"):     @[@"play.rectangle.fill", CLDL(@"загрузки, лента, обложки, регион")],
            CLDL(@"Чаты"):              @[@"bubble.left.and.bubble.right.fill", CLDL(@"входящие, папки, комментарии")],
            CLDL(@"Функции"):           @[@"square.grid.2x2.fill", CLDL(@"загрузки, реклама, обложки")],
            CLDL(@"Приватность"):       @[@"eye.slash.fill", CLDL(@"призрак, удалённые сообщения")],
            CLDL(@"Анимация печати"):   @[@"character.cursor.ibeam", CLDL(@"стиль и скорость")],
            CLDL(@"Регион"):            @[@"globe.europe.africa.fill", CLDL(@"страна ленты и поиска")],
            CLDL(@"Огонёк"):            @[@"flame.fill", CLDL(@"продление огоньков")],
            CLDL(@"Аватар"):            @[@"person.crop.circle.fill", CLDL(@"форма, обводка, кольца")],
            CLDL(@"Шрифт"):             @[@"textformat", CLDL(@"семейство и размер")],
            CLDL(@"Приколы"):           @[@"sparkles", CLDL(@"конаты, лаги, скримеры")],
            CLDL(@"Скрытие интерфейса"): @[@"eye.slash.circle.fill", CLDL(@"Tako, вкладки сверху")],
            CLDL(@"Мои бейджи"):        @[@"star.circle.fill", CLDL(@"бейджи и градиент ника")],
            CLDL(@"Мой ник"):           @[@"textformat.abc", CLDL(@"цвет ника — видят все")],
            CLDL(@"Разделы"):           @[@"ellipsis.circle.fill", CLDL(@"логи и отчёт для разработчика")],
            CLDL(@"Настройки мода"):    @[@"arrow.up.arrow.down.circle.fill", CLDL(@"все настройки в файл и обратно")],
        };
    }
    NSArray *s = m[section];
    if (!s && [section hasPrefix:CLDL(@"Админ-панель")]) s = @[@"shield.lefthalf.filled", CLDL(@"значки другим людям")];
    return s ?: @[@"circle.grid.2x2.fill", @""];
}

- (UIView *)tileFor:(NSString *)section { return [self tileFor:section size:1]; }

// 0.70: three sizes (CLDTileGrid): 0 small — picture and name; 1 medium — the old tile; 2 wide —
// picture on the left, name and what is inside on the right, the whole row.
static NSArray<NSString *> *CLDTileDefaultOrder(void);
- (UIView *)tileFor:(NSString *)section size:(NSInteger)size {
    CLDTheme *t = CLDTheme.shared;
    NSArray<NSString *> *style = [self tileStyleFor:section];
    CLDMenuTile *tile = [CLDMenuTile new];
    tile.section = section;
    tile.isAccessibilityElement = YES;
    tile.accessibilityLabel = [self tileNameFor:section];
    tile.accessibilityTraits = UIAccessibilityTraitButton;
    // MeowTok floating Bento tile with glowing accent rim & MeowTok squircle icon chip.
    CLDSurfaceView *card = [[CLDSurfaceView alloc] initWithRadius:t.design == CLDDesignGlass ? 28 : 22];
    card.elevated = NO;
    card.light = YES;
    card.userInteractionEnabled = NO;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [tile addSubview:card];
    CLDSparkChip *chip = [[CLDSparkChip alloc] initWithSymbol:style[0] soft:YES];
    chip.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *name = [UILabel new];
    name.text = [self tileNameFor:section];
    name.font = [t displayFontOfSize:size == 0 ? 14 : 16 weight:UIFontWeightBold];
    name.textColor = t.textPrimary;
    name.adjustsFontSizeToFitWidth = YES;
    name.minimumScaleFactor = 0.7;
    name.numberOfLines = size == 0 ? 2 : 1;
    name.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *sub = [UILabel new];
    sub.text = style[1];
    sub.font = [t bodyFontOfSize:12 weight:UIFontWeightRegular];
    sub.textColor = t.textMuted;
    sub.numberOfLines = 2;
    sub.lineBreakMode = NSLineBreakByTruncatingTail;
    [sub setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *c = card.contentView;
    [c addSubview:chip];
    [c addSubview:name];
    if (size != 0) [c addSubview:sub];
    NSMutableArray *cs = [@[
        [card.topAnchor constraintEqualToAnchor:tile.topAnchor],
        [card.bottomAnchor constraintEqualToAnchor:tile.bottomAnchor],
        [card.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor],
        [card.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor],
    ] mutableCopy];
    if (size == 0) {
        [cs addObjectsFromArray:@[
            [chip.topAnchor constraintEqualToAnchor:c.topAnchor constant:14],
            [chip.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:14],
            [chip.widthAnchor constraintEqualToConstant:36],
            [chip.heightAnchor constraintEqualToConstant:36],
            [name.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:14],
            [name.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-10],
            [name.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-12],
        ]];
    } else if (size == 2) {
        UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]]];
        chev.tintColor = t.textMuted;
        chev.contentMode = UIViewContentModeCenter;
        chev.translatesAutoresizingMaskIntoConstraints = NO;
        [c addSubview:chev];
        [cs addObjectsFromArray:@[
            [chip.centerYAnchor constraintEqualToAnchor:c.centerYAnchor],
            [chip.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:16],
            [chip.widthAnchor constraintEqualToConstant:46],
            [chip.heightAnchor constraintEqualToConstant:46],
            [chev.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-18],
            [chev.centerYAnchor constraintEqualToAnchor:c.centerYAnchor],
            [name.leadingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:16],
            [name.trailingAnchor constraintEqualToAnchor:chev.leadingAnchor constant:-12],
            [name.bottomAnchor constraintEqualToAnchor:c.centerYAnchor constant:-1],
            [sub.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
            [sub.trailingAnchor constraintEqualToAnchor:name.trailingAnchor],
            [sub.topAnchor constraintEqualToAnchor:c.centerYAnchor constant:3],
        ]];
    } else {
        UIImageView *miniChev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]]];
        miniChev.tintColor = [t.textMuted colorWithAlphaComponent:0.55];
        miniChev.translatesAutoresizingMaskIntoConstraints = NO;
        [c addSubview:miniChev];
        [cs addObjectsFromArray:@[
            [chip.topAnchor constraintEqualToAnchor:c.topAnchor constant:14],
            [chip.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:14],
            [chip.widthAnchor constraintEqualToConstant:42],
            [chip.heightAnchor constraintEqualToConstant:42],
            [miniChev.topAnchor constraintEqualToAnchor:c.topAnchor constant:18],
            [miniChev.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-14],
            [name.topAnchor constraintEqualToAnchor:chip.bottomAnchor constant:10],
            [name.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:14],
            [name.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-12],
            [sub.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:4],
            [sub.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
            [sub.trailingAnchor constraintEqualToAnchor:name.trailingAnchor],
            [sub.bottomAnchor constraintLessThanOrEqualToAnchor:c.bottomAnchor constant:-12],
        ]];
    }
    [NSLayoutConstraint activateConstraints:cs];
    [tile addTarget:self action:@selector(tileTapped:) forControlEvents:UIControlEventTouchUpInside];
    if ([section isEqualToString:CLDL(@"Огонёк")] && CLDStreakClosed()) [self boardUp:tile];
    return tile;
}

// The tiles' keys: the sections' Russian names (a language switch keeps the saved order / sizes).
static NSArray<NSString *> *CLDTileDefaultOrder(void) {
    // 2.1.5 (owner: «самое главное — сверху, менее востребованное — снизу»). The merged small sections (Мой ник, Анимация
    // печати, Иконка приложения, Регион, Скрытие интерфейса) are no longer tiles of their own.
    // 2.1.32: the reference's order of categories (Оформление, Профиль, Лента и видео, Чаты …)
    return @[@"Оформление", @"Профиль", @"Лента и видео", @"Чаты", @"Огонёк", @"Приватность", @"Мои бейджи", @"Приколы",
             @"Настройки мода"];
}
- (NSString *)tileKeyFor:(NSString *)section {
    for (NSString *k in CLDTileDefaultOrder()) if ([CLDL(k) isEqualToString:section]) return k;
    if ([CLDL(@"Разделы") isEqualToString:section]) return @"Разделы";
    if ([section hasPrefix:CLDL(@"Админ-панель")]) return @"Админ-панель";
    return section;
}

- (UIView *)bentoHeading:(NSString *)text {
    CLDTheme *t = CLDTheme.shared;
    UIView *wrap = [UIView new];
    wrap.tag = kSectionTag;
    wrap.accessibilityLabel = text;
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [t displayFontOfSize:22 weight:UIFontWeightHeavy];
    l.textColor = t.textPrimary;
    if (t.design == CLDDesignNothing) {
        l.attributedText = [[NSAttributedString alloc] initWithString:text.uppercaseString attributes:@{
            NSKernAttributeName: @1.8,
            NSFontAttributeName: [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: t.textPrimary }];
    }
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:4],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:2],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
    ]];
    return wrap;
}

- (void)addBentoHomeDashboard {
    __weak typeof(self) ws = self;
    CLDSettings *s = CLDSettings.shared;
    CLDStreak *st = CLDStreak.shared;

    // 1. Top 3-pill quick links strip (Канал · Патчер · GitHub)
    CLDBentoQuickLinksBar *links = [[CLDBentoQuickLinksBar alloc] initWithItems:@[
        @{ @"title": CLDL(@"Канал"),  @"symbol": @"paperplane.fill", @"primary": @NO },
        @{ @"title": CLDL(@"Патчер"), @"symbol": @"arrow.down.app.fill", @"primary": @NO },
        @{ @"title": @"GitHub",       @"symbol": @"chevron.left.forwardslash.chevron.right", @"primary": @YES },
    ] onTap:^(NSInteger idx) {
        if (idx == 0) {
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://t.me/m3owmeres"] options:@{} completionHandler:nil];
        } else if (idx == 1) {
            [ws openPatcher];
        } else {
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://github.com/MrNoCat/MeowTok"] options:@{} completionHandler:nil];
        }
    }];
    [self.stack addArrangedSubview:links];
    [self.stack setCustomSpacing:14 afterView:links];

    // 2. 2×2 Expressive Quick-Toggle Bento Grid
    BOOL ghostOn = [s storedBoolForKey:@"feature.ghost"];
    CLDBentoToggleTile *ghostTile = [[CLDBentoToggleTile alloc] initWithTitle:CLDL(@"Призрак")
                                                                     subtitle:(ghostOn ? CLDL(@"Не видно в онлайн") : CLDL(@"Выключен"))
                                                              watermarkSymbol:@"eye.slash.fill"
                                                                           on:ghostOn
                                                                   konataWave:NO
                                                              compactTrailing:NO];
    __weak CLDBentoToggleTile *wGhost = ghostTile;
    ghostTile.onToggle = ^(BOOL on) {
        [CLDSettings.shared setBool:on forKey:@"feature.ghost"];
        [wGhost updateSubtitle:(on ? CLDL(@"Не видно в онлайн") : CLDL(@"Выключен"))];
    };
    ghostTile.onTapCard = ^{ [ws openFunctionPage:[@"fn:" stringByAppendingString:CLDL(@"Призрак")]]; };

    BOOL streakOn = !CLDStreakClosed() && [s storedBoolForKey:@"feature.streak"];
    NSString *streakSub = CLDStreakClosed()
        ? CLDL(@"На ремонте")
        : (streakOn
            ? [NSString stringWithFormat:CLDL(@"%lu из %lu · %@"), (unsigned long)st.consentCount, (unsigned long)st.liveUIDs.count, [self streakContentName]]
            : CLDL(@"Выключен"));
    CLDBentoToggleTile *streakTile = [[CLDBentoToggleTile alloc] initWithTitle:CLDL(@"Автоогонёк")
                                                                      subtitle:streakSub
                                                               watermarkSymbol:@"flame.fill"
                                                                            on:streakOn
                                                                    konataWave:NO
                                                               compactTrailing:NO];
    __weak CLDBentoToggleTile *wStreak = streakTile;
    streakTile.onToggle = ^(BOOL on) {
        if (CLDStreakClosed()) { [wStreak setOn:NO animated:YES]; return; }
        [CLDSettings.shared setBool:on forKey:@"feature.streak"];
        CLDStreak *cur = CLDStreak.shared;
        [wStreak updateSubtitle:(on
            ? [NSString stringWithFormat:CLDL(@"%lu из %lu · %@"), (unsigned long)cur.consentCount, (unsigned long)cur.liveUIDs.count, [ws streakContentName]]
            : CLDL(@"Выключен"))];
    };
    streakTile.onTapCard = ^{ [ws openSection:CLDL(@"Огонёк") from:wStreak]; };
    if (CLDStreakClosed()) [self boardUp:streakTile];

    BOOL delOn = [s storedBoolForKey:@"feature.keepDeleted"];
    CLDBentoToggleTile *delTile = [[CLDBentoToggleTile alloc] initWithTitle:CLDL(@"Удалённые")
                                                                   subtitle:(delOn ? CLDL(@"Сохраняются в чате") : CLDL(@"Выключено"))
                                                            watermarkSymbol:@"trash.slash.fill"
                                                                         on:delOn
                                                                 konataWave:NO
                                                            compactTrailing:NO];
    __weak CLDBentoToggleTile *wDel = delTile;
    delTile.onToggle = ^(BOOL on) {
        [CLDSettings.shared setBool:on forKey:@"feature.keepDeleted"];
        [wDel updateSubtitle:(on ? CLDL(@"Сохраняются в чате") : CLDL(@"Выключено"))];
    };
    delTile.onTapCard = ^{ [ws openFunctionPage:[@"fn:" stringByAppendingString:CLDL(@"Удалённые сообщения")]]; };

    BOOL konataOn = [s storedBoolForKey:@"feature.konata"];
    CLDBentoToggleTile *konataTile = [[CLDBentoToggleTile alloc] initWithTitle:CLDL(@"Конаты")
                                                                      subtitle:(konataOn ? CLDL(@"Бегают по экрану") : CLDL(@"Выключено"))
                                                               watermarkSymbol:nil
                                                                            on:konataOn
                                                                    konataWave:YES
                                                               compactTrailing:NO];
    __weak CLDBentoToggleTile *wKonata = konataTile;
    konataTile.onToggle = ^(BOOL on) {
        [CLDSettings.shared setBool:on forKey:@"feature.konata"];
        [wKonata updateSubtitle:(on ? CLDL(@"Бегают по экрану") : CLDL(@"Выключено"))];
    };
    konataTile.onTapCard = ^{ [ws openSection:CLDL(@"Приколы") from:wKonata]; };

    UIStackView *qRow1 = [[UIStackView alloc] initWithArrangedSubviews:@[ghostTile, streakTile]];
    qRow1.axis = UILayoutConstraintAxisHorizontal; qRow1.distribution = UIStackViewDistributionFillEqually; qRow1.spacing = 10;
    UIStackView *qRow2 = [[UIStackView alloc] initWithArrangedSubviews:@[delTile, konataTile]];
    qRow2.axis = UILayoutConstraintAxisHorizontal; qRow2.distribution = UIStackViewDistributionFillEqually; qRow2.spacing = 10;
    UIStackView *qGrid = [[UIStackView alloc] initWithArrangedSubviews:@[qRow1, qRow2]];
    qGrid.axis = UILayoutConstraintAxisVertical; qGrid.spacing = 10;
    [self.stack addArrangedSubview:qGrid];
    [self.stack setCustomSpacing:14 afterView:qGrid];

    // 3. Expressive «Оформление» Studio Card (Aa font button, gear, gradient accent orbs, design-system pills)
    CLDBentoAppearanceCard *appCard = [[CLDBentoAppearanceCard alloc]
        initWithSelectedAccentIndex:CLDAccentRow(CLDSettings.shared.accent)
                     selectedDesign:CLDTheme.shared.design
                         onTapFonts:^{
                             CLDSettingsViewController *pg = [CLDSettingsViewController new];
                             pg.page = CLDL(@"Оформление");
                             pg.subpage = CLDL(@"Шрифт");
                             pg.uiSnapshot = ws.uiSnapshot;
                             pg.contextAweme = ws.contextAweme;
                             [ws pushSettingsVC:pg];
                         }
                      onTapSettings:^{ [ws openSection:CLDL(@"Оформление") from:nil]; }
                       onPickAccent:^(NSInteger row) { [ws chooseAccentRow:row]; }
                       onPickDesign:^(NSInteger idx) { [ws applyDesign:idx]; }];
    [self.stack addArrangedSubview:appCard];
    [self.stack setCustomSpacing:22 afterView:appCard];

    // 4. Asymmetric Bento «Разделы» Grid
    UIView *secHead = [self bentoHeading:CLDL(@"Разделы")];
    [self.stack addArrangedSubview:secHead];
    [self.stack setCustomSpacing:12 afterView:secHead];

    CLDBentoSectionCard *profileCard = [[CLDBentoSectionCard alloc] initWithTitle:CLDL(@"Профиль")
                                                                         subtitle:CLDL(@"Вид, аватар, рамка")
                                                                  watermarkSymbol:@"person.crop.circle"
                                                                             tone:CLDBentoToneDeepAccent
                                                                     scallopBadge:YES
                                                                       konataWave:NO
                                                                      alignBottom:YES];
    profileCard.onTap = ^{ [ws openSection:CLDL(@"Профиль") from:nil]; };

    CLDBentoSectionCard *feedCard = [[CLDBentoSectionCard alloc] initWithTitle:CLDL(@"Лента и видео")
                                                                      subtitle:CLDL(@"Загрузки, обложки")
                                                               watermarkSymbol:@"play.rectangle.fill"
                                                                          tone:CLDBentoToneBrightAccent
                                                                  scallopBadge:NO
                                                                    konataWave:NO
                                                                   alignBottom:YES];
    feedCard.onTap = ^{ [ws openSection:CLDL(@"Лента и видео") from:nil]; };

    CLDBentoSectionCard *chatsCard = [[CLDBentoSectionCard alloc] initWithTitle:CLDL(@"Чаты")
                                                                       subtitle:CLDL(@"Входящие, комменты")
                                                                watermarkSymbol:@"bubble.left.and.bubble.right.fill"
                                                                           tone:CLDBentoToneSecondary
                                                                   scallopBadge:NO
                                                                     konataWave:NO
                                                                    alignBottom:YES];
    chatsCard.onTap = ^{ [ws openSection:CLDL(@"Чаты") from:nil]; };

    UIStackView *rightCol = [[UIStackView alloc] initWithArrangedSubviews:@[feedCard, chatsCard]];
    rightCol.axis = UILayoutConstraintAxisVertical;
    rightCol.distribution = UIStackViewDistributionFillEqually;
    rightCol.spacing = 10;

    UIStackView *bentoTop = [[UIStackView alloc] initWithArrangedSubviews:@[profileCard, rightCol]];
    bentoTop.axis = UILayoutConstraintAxisHorizontal;
    bentoTop.distribution = UIStackViewDistributionFillEqually;
    bentoTop.spacing = 10;
    [bentoTop.heightAnchor constraintEqualToConstant:214].active = YES;

    CLDBentoSectionCard *funCard = [[CLDBentoSectionCard alloc] initWithTitle:CLDL(@"Приколы")
                                                                     subtitle:CLDL(@"Конаты, невесомость, скримеры, лаги")
                                                              watermarkSymbol:nil
                                                                         tone:CLDBentoTonePastelBanner
                                                                 scallopBadge:NO
                                                                   konataWave:YES
                                                                  alignBottom:NO];
    [funCard.heightAnchor constraintEqualToConstant:94].active = YES;
    funCard.onTap = ^{ [ws openSection:CLDL(@"Приколы") from:nil]; };

    CLDBentoSectionCard *privCard = [[CLDBentoSectionCard alloc] initWithTitle:CLDL(@"Приватность")
                                                                      subtitle:CLDL(@"Пароль, защита")
                                                               watermarkSymbol:@"lock.fill"
                                                                          tone:CLDBentoToneDark
                                                                  scallopBadge:NO
                                                                    konataWave:NO
                                                                   alignBottom:YES];
    privCard.onTap = ^{ [ws openSection:CLDL(@"Приватность") from:nil]; };

    CLDBentoSectionCard *badgesCard = [[CLDBentoSectionCard alloc] initWithTitle:CLDL(@"Мои бейджи")
                                                                        subtitle:CLDL(@"Градиент ника, значки")
                                                                 watermarkSymbol:@"checkmark.seal.fill"
                                                                            tone:CLDBentoToneDark
                                                                    scallopBadge:YES
                                                                      konataWave:NO
                                                                     alignBottom:YES];
    badgesCard.onTap = ^{ [ws openSection:CLDL(@"Мои бейджи") from:nil]; };

    UIStackView *bentoBot = [[UIStackView alloc] initWithArrangedSubviews:@[privCard, badgesCard]];
    bentoBot.axis = UILayoutConstraintAxisHorizontal;
    bentoBot.distribution = UIStackViewDistributionFillEqually;
    bentoBot.spacing = 10;
    [bentoBot.heightAnchor constraintEqualToConstant:106].active = YES;

    UIStackView *secGroup = [[UIStackView alloc] initWithArrangedSubviews:@[bentoTop, funCard, bentoBot]];
    secGroup.axis = UILayoutConstraintAxisVertical;
    secGroup.spacing = 10;

    // Include Admin Panel Bento card if user has Admin/Developer access
    for (NSString *sec in _tiles) {
        if ([sec hasPrefix:CLDL(@"Админ-панель")]) {
            CLDBentoSectionCard *adminCard = [[CLDBentoSectionCard alloc] initWithTitle:sec
                                                                               subtitle:CLDL(@"Бейджи, рамки и управление пользователями")
                                                                        watermarkSymbol:@"shield.lefthalf.filled"
                                                                                   tone:CLDBentoToneGold
                                                                           scallopBadge:YES
                                                                             konataWave:NO
                                                                            alignBottom:NO];
            [adminCard.heightAnchor constraintEqualToConstant:82].active = YES;
            NSString *adminSec = [sec copy];
            adminCard.onTap = ^{ [ws openSection:adminSec from:nil]; };
            [secGroup addArrangedSubview:adminCard];
            break;
        }
    }

    [self.stack addArrangedSubview:secGroup];
    [self.stack setCustomSpacing:22 afterView:secGroup];

    // 5. Bento «Другое» Row (Экспорт и импорт + Диагностика)
    UIView *otherHead = [self bentoHeading:CLDL(@"Другое")];
    [self.stack addArrangedSubview:otherHead];
    [self.stack setCustomSpacing:12 afterView:otherHead];

    CLDBentoSectionCard *backupCard = [[CLDBentoSectionCard alloc] initWithTitle:CLDL(@"Экспорт и импорт")
                                                                        subtitle:CLDL(@"Бэкап и обновления")
                                                                 watermarkSymbol:@"square.and.arrow.up.circle.fill"
                                                                            tone:CLDBentoToneDark
                                                                    scallopBadge:NO
                                                                      konataWave:NO
                                                                     alignBottom:YES];
    backupCard.onTap = ^{ [ws openSection:CLDL(@"Настройки мода") from:nil]; };

    CLDBentoSectionCard *diagCard = [[CLDBentoSectionCard alloc] initWithTitle:CLDL(@"Диагностика")
                                                                      subtitle:CLDL(@"Логи и отчёты")
                                                               watermarkSymbol:@"doc.text.fill"
                                                                          tone:CLDBentoToneDark
                                                                  scallopBadge:NO
                                                                    konataWave:NO
                                                                   alignBottom:YES];
    diagCard.onTap = ^{ [ws showMore]; };

    UIStackView *otherRow = [[UIStackView alloc] initWithArrangedSubviews:@[backupCard, diagCard]];
    otherRow.axis = UILayoutConstraintAxisHorizontal;
    otherRow.distribution = UIStackViewDistributionFillEqually;
    otherRow.spacing = 10;
    [otherRow.heightAnchor constraintEqualToConstant:102].active = YES;

    CLDBentoSectionCard *aboutCard = [[CLDBentoSectionCard alloc] initWithTitle:CLDL(@"О приложении")
                                                                       subtitle:[NSString stringWithFormat:@"MeowTok v%@ · TikTok %@ · @m3owmeres", CLDVersionString(), CLD_TIKTOK_VERSION]
                                                                watermarkSymbol:@"info.circle.fill"
                                                                           tone:CLDBentoToneDark
                                                                   scallopBadge:NO
                                                                     konataWave:NO
                                                                    alignBottom:NO];
    [aboutCard.heightAnchor constraintEqualToConstant:78].active = YES;
    aboutCard.onTap = ^{ [ws showAboutApp]; };

    UIStackView *otherGroup = [[UIStackView alloc] initWithArrangedSubviews:@[otherRow, aboutCard]];
    otherGroup.axis = UILayoutConstraintAxisVertical;
    otherGroup.spacing = 10;
    [self.stack addArrangedSubview:otherGroup];
}

- (void)showAboutApp {
    __weak typeof(self) ws = self;
    NSString *info = [NSString stringWithFormat:CLDL(@"MeowTok %@ (сборка %d) · %@\nЦелевой TikTok: %@ · Стиль: %@\nАвтор: @m3owmeres · Лицензия: GNU GPL v3"),
                      CLDVersionString(), CLD_BUILD, CLDUpdateName(), CLD_TIKTOK_VERSION, CLDTheme.shared.designName];
    [CLDSheet showActionsFrom:self
                        title:CLDL(@"О приложении")
                     subtitle:info
                      actions:@[CLDL(@"Telegram-канал @m3owmeres"), @"GitHub (MrNoCat/MeowTok)", CLDL(@"Открыть Meow Patcher"), CLDL(@"Скопировать отчёт для разработчика")]
                      symbols:@[@"paperplane.fill", @"chevron.left.forwardslash.chevron.right", @"arrow.down.app.fill", @"doc.on.clipboard"]
                  destructive:-1
                       onPick:^(NSInteger i) {
        if (i == 0) {
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://t.me/m3owmeres"] options:@{} completionHandler:nil];
        } else if (i == 1) {
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://github.com/MrNoCat/MeowTok"] options:@{} completionHandler:nil];
        } else if (i == 2) {
            [ws openPatcher];
        } else if (i == 3) {
            [ws copyDeveloperReport];
        }
    }];
}

// The section tiles (0.47: in the order people need them; 0.70: any order and size — CLDTileGrid).
- (void)addTiles {
    if (!_tiles.count) return;
    [self addBentoHomeDashboard];
}

// Long press on any free place of the menu (not a row, not a field): the tiles start editing.
- (void)addMenuLongPress {
    if (_menuPressAdded) return;
    _menuPressAdded = YES;
    UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(menuLongPressed:)];
    g.minimumPressDuration = 0.5;
    g.delegate = self;
    [self.view addGestureRecognizer:g];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    if (![g isKindOfClass:UILongPressGestureRecognizer.class] || g.view != self.view) return YES;
    if (self.page || !_grid) return NO;
    for (UIView *v = touch.view; v && v != self.view; v = v.superview)
        if ([v isKindOfClass:CLDRowView.class] || [v isKindOfClass:UITextField.class] || v == _grid) return NO;
    return YES;
}
- (void)menuLongPressed:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) [_grid setEditing:YES animated:YES];
}
- (void)gridEditing:(BOOL)on {
    if (on) {
        if (!_rightBeforeEditing) _rightBeforeEditing = self.navigationItem.rightBarButtonItem ?: (id)NSNull.null;
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Готово") style:UIBarButtonItemStyleDone
                                                                                 target:self action:@selector(endGridEditing)];
    } else if (_rightBeforeEditing) {
        self.navigationItem.rightBarButtonItem = [_rightBeforeEditing isKindOfClass:UIBarButtonItem.class] ? _rightBeforeEditing : nil;
        _rightBeforeEditing = nil;
    }
    self.search.enabled = !on;
}
- (void)endGridEditing { [_grid setEditing:NO animated:YES]; }

- (void)chooseAccentRow:(NSInteger)row {
    __weak typeof(self) ws = self; (void)ws;
    if (row < 0 || row >= (NSInteger)(sizeof kAccentOrder / sizeof kAccentOrder[0])) return;
    CLDAccent i = kAccentOrder[row];
    if (i == CLDAccentCustom) { [self pickColorForKey:@"accent.custom" title:CLDL(@"Свой акцент")]; return; }
    // 0.89 (owner: «ставлю фиолетовый, а ставится янтарный»): «Режим настроения» ведёт акцент —
    // пока он включён, выбранный акцент сразу перекрашивается. Ручной выбор акцента его выключает.
    if ([CLDSettings.shared boolForKey:@"feature.mood"]) {
        [CLDSettings.shared setBool:NO forKey:@"feature.mood"];
        CLDThemeSetLiveAccent(nil);
    }
    CLDSettings.shared.accent = (CLDAccent)i;
    [self applyChrome]; [self rebuild];
    for (UIViewController *vc in self.navigationController.viewControllers) {
        if (vc != self && [vc isKindOfClass:CLDSettingsViewController.class]) {
            [(CLDSettingsViewController *)vc applyChrome];
        }
    }
}

// 2.1.26: a preview tile at the top of a group (the reference's live pictures of a setting).
- (CLDRowView *)previewRow:(UIView *)content height:(CGFloat)h {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:nil title:nil subtitle:nil trailing:CLDTrailingNone];
    content.frame = CGRectMake(0, 0, 300, h);
    content.userInteractionEnabled = NO;
    r.below = content;
    return r;
}
// Typography Specimen Card: active family pill badge, bold display heading, pangram & mini chat sample.
- (CLDRowView *)fontPreviewRow {
    CLDTheme *t = CLDTheme.shared;
    NSArray *designs = @[UIFontDescriptorSystemDesignDefault, UIFontDescriptorSystemDesignRounded, UIFontDescriptorSystemDesignSerif, UIFontDescriptorSystemDesignMonospaced];
    NSInteger fam = [CLDSettings.shared integerForKey:@"font.family"];
    NSArray *names = [self fontFamilyNames];
    NSString *famName = (fam >= 0 && fam < (NSInteger)names.count) ? names[(NSUInteger)fam] : CLDL(@"Обычный");
    UIFont *(^face)(CGFloat, UIFontWeight) = ^UIFont *(CGFloat sz, UIFontWeight w) {
        UIFontDescriptor *d = [[UIFont systemFontOfSize:sz weight:w].fontDescriptor fontDescriptorWithDesign:fam >= 0 && fam < (NSInteger)designs.count ? designs[fam] : UIFontDescriptorSystemDesignDefault];
        return d ? [UIFont fontWithDescriptor:d size:sz] : [UIFont systemFontOfSize:sz weight:w];
    };
    UIView *box = [UIView new];
    box.clipsToBounds = YES;
    box.backgroundColor = [t.accentBright colorWithAlphaComponent:0.08];
    box.layer.cornerRadius = 16;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.borderWidth = 1.0;
    box.layer.borderColor = [t.accentBright colorWithAlphaComponent:0.20].CGColor;

    UILabel *tag = [UILabel new];
    tag.translatesAutoresizingMaskIntoConstraints = NO;
    tag.text = [NSString stringWithFormat:@"  %@  ", famName];
    tag.font = [t bodyFontOfSize:11 weight:UIFontWeightBold];
    tag.textColor = t.accentBright;
    tag.backgroundColor = [t.accentBright colorWithAlphaComponent:0.16];
    tag.layer.cornerRadius = 9.5;
    tag.layer.masksToBounds = YES;

    UILabel *big = [UILabel new];
    big.translatesAutoresizingMaskIntoConstraints = NO;
    big.text = @"MeowTok";
    big.font = face(26, UIFontWeightBold);
    big.textColor = t.textPrimary;

    UILabel *line = [UILabel new];
    line.translatesAutoresizingMaskIntoConstraints = NO;
    line.text = CLDL(@"Съешь же ещё этих мягких французских булок · 12:34");
    line.font = face(13.5, UIFontWeightRegular);
    line.textColor = t.textMuted;
    line.numberOfLines = 2;

    for (UIView *v in @[tag, big, line]) [box addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [tag.topAnchor constraintEqualToAnchor:box.topAnchor constant:12],
        [tag.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [tag.heightAnchor constraintEqualToConstant:19],
        [big.topAnchor constraintEqualToAnchor:tag.bottomAnchor constant:4],
        [big.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [big.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
        [line.topAnchor constraintEqualToAnchor:big.bottomAnchor constant:2],
        [line.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [line.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
    ]];
    return [self previewRow:box height:114];
}
// 2.1.30: the owner's cat stands in for the pictures of the previews (an author on the phone, the avatar); one cat for
// each opening of the menu.
// The design system chosen (from its tiles or its list): the whole menu in it at once.
- (void)applyDesign:(NSInteger)i {
    if (i == CLDTheme.shared.design) return;
    __weak typeof(self) ws = self;
    BOOL isNY = (i == CLDDesignNewYear);
    if (isNY && CLDTheme.shared.design != CLDDesignNewYear) {
        [CLDSettings.shared setInteger:CLDTheme.shared.design forKey:@"newYear.prevDesign"];
    }
    [CLDSettings.shared setBool:isNY forKey:@"theme.newYear"];
    [CLDSettings.shared setInteger:i forKey:@"design.style"];
    [NSNotificationCenter.defaultCenter postNotificationName:CLDDesignDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:CLDNewYearDidChangeNotification object:nil];
    CLDNewYearRefreshGlobalOverlay();
    // The whole menu in the new style at once (no relaunch); the bar follows by itself.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) s = ws;
        if (!s || !s.view.window) return;
        [UIView transitionWithView:s.view duration:0.3
                           options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{
            for (UIViewController *vc in s.navigationController.viewControllers) {
                if ([vc isKindOfClass:CLDSettingsViewController.class]) [(CLDSettingsViewController *)vc applyChrome];
            }
            [s rebuild];
        } completion:nil];
        // 0.102: TikTok's own glass tab bar and panels (CLDTikTokGlass.x) are decided at its launch.
        BOOL ios26 = [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){26, 0, 0}];
        if (ios26 && (i == 1 || CLDTikTokGlassOn()))
            [CLDSheet showActionsFrom:s title:CLDL(@"Перезапусти TikTok")
                             subtitle:CLDL(@"Стеклянные шторки и меню TikTok включаются при запуске. TikTok закроется — открой его снова.")
                              actions:@[CLDL(@"Перезагрузить"), CLDL(@"Позже")] symbols:@[@"arrow.clockwise", @"clock"] destructive:-1
                               onPick:^(NSInteger j) { if (j == 0) [ws relaunchApp]; }];
    });
}
// 2.1.31: the four design systems (MeowTok, Liquid Glass, Nothing UI, New Year) as tiles chosen with one tap.
- (CLDRowView *)designTilesRow {
    NSMutableArray *pics = [NSMutableArray array];
    for (NSInteger i = 0; i < 4; i++) { UIImage *p = [self designPreview:i]; [pics addObject:p ?: [UIImage new]]; }
    CLDTileChoice *tiles = [[CLDTileChoice alloc] initWithImages:pics labels:[self designNames] chosen:CLDTheme.shared.design tile:CGSizeMake(96, 132)];
    __weak typeof(self) ws = self;
    tiles.onPick = ^(NSInteger i) { dispatch_async(dispatch_get_main_queue(), ^{ [ws applyDesign:i]; }); };
    tiles.frame = CGRectMake(0, 0, 300, 132);
    return [self tilesRow:@"square.stack.3d.up" title:CLDL(@"Дизайн-система") choice:tiles];
}
// 2.1.31 (owner: «если нужна картинка-аватарка для предпросмотра, то возьми мою»): the owner's picture, not a cat.
- (UIImage *)menuCat {
    static UIImage *img;
    if (!img) img = [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)cld_preview_avatar_jpg length:sizeof cld_preview_avatar_jpg freeWhenDone:NO]];
    return img;
}
// 2.1.30 (the reference's phone): the feed as the switches below make it look; it follows them while the menu is open.
- (CLDRowView *)phonePreviewRow {
    CLDPhoneArt *a = [CLDPhoneArt art];
    a.avatar = [self menuCat];
    return [self previewRow:a height:250];
}
// 2.1.30 (the reference's frames card): the avatar large, in its shape and frame.
- (CLDRowView *)avatarPreviewRow {
    CLDAvatarArt *a = [CLDAvatarArt art];
    a.picture = [self menuCat];
    NSDictionary *fi = [CLDRegistry.shared frameInfoForUID:[CLDRegistry.shared currentUID]];
    NSString *fid = fi[@"frame"];
    BOOL isCustom = fid.length && ![fid isEqualToString:@"rays"];
    a.framed = [fid isEqualToString:@"rays"];
    if (isCustom) {
        UIView *wrap = [UIView new];
        a.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageView *fr = [[UIImageView alloc] initWithImage:CLDCustomFramePreview(fi[@"style"], fi[@"c1"], fi[@"c2"], 160)];
        fr.translatesAutoresizingMaskIntoConstraints = NO;
        fr.contentMode = UIViewContentModeScaleAspectFit;
        [wrap addSubview:fr];
        [wrap addSubview:a];
        [NSLayoutConstraint activateConstraints:@[
            [a.topAnchor constraintEqualToAnchor:wrap.topAnchor],
            [a.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
            [a.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
            [a.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
            [fr.centerXAnchor constraintEqualToAnchor:wrap.centerXAnchor],
            [fr.centerYAnchor constraintEqualToAnchor:wrap.centerYAnchor],
            [fr.widthAnchor constraintEqualToConstant:148],
            [fr.heightAnchor constraintEqualToConstant:148],
        ]];
        if ([fi[@"spin"] boolValue]) {
            CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            spin.fromValue = @0; spin.toValue = @(M_PI * 2); spin.duration = 14; spin.repeatCount = HUGE_VALF;
            if (@available(iOS 15.0, *)) spin.preferredFrameRateRange = CAFrameRateRangeMake(15, 24, 24);
            [fr.layer addAnimation:spin forKey:@"cld.prevSpin"];
        }
        return [self previewRow:wrap height:150];
    }
    return [self previewRow:a height:150];
}
// Live Accent UI Showcase Card: Follow button, tonal chip, liked heart, and mini seek progress preview (pure Auto Layout).
- (CLDRowView *)accentPreviewRow {
    CLDTheme *t = CLDTheme.shared;
    UIColor *acc = t.accentBright;
    UIView *box = [UIView new];
    box.clipsToBounds = YES;
    box.layer.name = @"cld.accentPreview";
    box.backgroundColor = [acc colorWithAlphaComponent:0.08];
    box.layer.cornerRadius = 16;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.borderWidth = 1.0;
    box.layer.borderColor = [acc colorWithAlphaComponent:0.22].CGColor;

    UILabel *btn = [UILabel new];
    btn.translatesAutoresizingMaskIntoConstraints = NO;
    btn.text = CLDL(@"  Подписаться  ");
    btn.font = [t bodyFontOfSize:13.5 weight:UIFontWeightSemibold];
    btn.textAlignment = NSTextAlignmentCenter;
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [acc getRed:&r green:&g blue:&b alpha:&a];
    btn.textColor = (r * 299 + g * 587 + b * 114) / 1000 > 0.59 ? [[UIColor alloc] initWithRed:0.11 green:0.17 blue:0.14 alpha:1] : UIColor.whiteColor;
    btn.backgroundColor = acc;
    btn.layer.cornerRadius = 17;
    btn.layer.masksToBounds = YES;

    UILabel *chip = [UILabel new];
    chip.translatesAutoresizingMaskIntoConstraints = NO;
    chip.text = CLDL(@"  Для вас  ");
    chip.font = [t bodyFontOfSize:12.5 weight:UIFontWeightSemibold];
    chip.textAlignment = NSTextAlignmentCenter;
    chip.textColor = t.textPrimary;
    chip.backgroundColor = [acc colorWithAlphaComponent:0.22];
    chip.layer.cornerRadius = 10;
    chip.layer.masksToBounds = YES;

    UIImageView *heart = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart.fill" withConfiguration:
                          [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightRegular]]];
    heart.translatesAutoresizingMaskIntoConstraints = NO;
    heart.tintColor = acc;
    heart.contentMode = UIViewContentModeCenter;

    UIView *trackBg = [UIView new];
    trackBg.translatesAutoresizingMaskIntoConstraints = NO;
    trackBg.clipsToBounds = YES;
    trackBg.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.12];
    trackBg.layer.cornerRadius = 3;
    UIView *trackFill = [UIView new];
    trackFill.translatesAutoresizingMaskIntoConstraints = NO;
    trackFill.backgroundColor = acc;
    trackFill.layer.cornerRadius = 3;
    [trackBg addSubview:trackFill];

    for (UIView *v in @[btn, chip, heart, trackBg]) [box addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [btn.topAnchor constraintEqualToAnchor:box.topAnchor constant:12],
        [btn.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [btn.heightAnchor constraintEqualToConstant:34],
        [btn.widthAnchor constraintGreaterThanOrEqualToConstant:118],
        [chip.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor],
        [chip.leadingAnchor constraintEqualToAnchor:btn.trailingAnchor constant:8],
        [chip.heightAnchor constraintEqualToConstant:28],
        [chip.widthAnchor constraintGreaterThanOrEqualToConstant:72],
        [heart.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor],
        [heart.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
        [heart.widthAnchor constraintEqualToConstant:30],
        [heart.heightAnchor constraintEqualToConstant:30],
        [trackBg.topAnchor constraintEqualToAnchor:btn.bottomAnchor constant:14],
        [trackBg.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [trackBg.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
        [trackBg.heightAnchor constraintEqualToConstant:6],
        [trackFill.topAnchor constraintEqualToAnchor:trackBg.topAnchor],
        [trackFill.bottomAnchor constraintEqualToAnchor:trackBg.bottomAnchor],
        [trackFill.leadingAnchor constraintEqualToAnchor:trackBg.leadingAnchor],
        [trackFill.widthAnchor constraintEqualToAnchor:trackBg.widthAnchor multiplier:0.62],
    ]];
    return [self previewRow:box height:80];
}

// --- Удалённые сообщения: хелперы и живой предпросмотр ---
- (float)deletedAlpha {
    id v = [CLDSettings.shared objectForKey:@"deleted.alpha"];
    float a = [v respondsToSelector:@selector(floatValue)] ? [v floatValue] : 0.55f;
    if (a < 0.25f) a = 0.25f;
    if (a > 1.0f) a = 1.0f;
    return a;
}
- (NSArray<NSString *> *)deletedStyleNames {
    return @[CLDL(@"Полупрозрачный"), CLDL(@"Пунктирная рамка"), CLDL(@"Рамка и оттенок"), CLDL(@"Неоновое свечение")];
}
- (NSArray<NSString *> *)deletedColorNames {
    return @[CLDL(@"Красный"), CLDL(@"Оранжевый"), CLDL(@"Фиолетовый"), CLDL(@"Голубой"), CLDL(@"Серый"), CLDL(@"Акцент темы")];
}
- (NSArray<UIColor *> *)deletedColorSwatches {
    UIColor *acc = CLDTheme.shared.accentBright ?: [CLDTheme colorFromHex:0xFF4D6D];
    return @[
        [CLDTheme colorFromHex:0xFF4D6D],
        [CLDTheme colorFromHex:0xFF9F1C],
        [CLDTheme colorFromHex:0xA78BFA],
        [CLDTheme colorFromHex:0x38BDF8],
        [CLDTheme colorFromHex:0x94A3B8],
        acc,
    ];
}
- (UIColor *)deletedColorAt:(NSInteger)idx {
    NSArray<UIColor *> *sw = [self deletedColorSwatches];
    return sw[(idx >= 0 && idx < (NSInteger)sw.count) ? (NSUInteger)idx : 0];
}
- (NSString *)deletedLabelText {
    id v = [CLDSettings.shared objectForKey:@"deleted.labelText"];
    return ([v isKindOfClass:NSString.class] && [(NSString *)v length]) ? (NSString *)v : CLDL(@"Удалено");
}
- (void)pickDeletedLabelText {
    __weak typeof(self) ws = self;
    NSArray<NSString *> *presets = @[
        CLDL(@"Удалено"),
        CLDL(@"Отменено"),
        CLDL(@"Удалено отправителем"),
        @"🗑",
        CLDL(@"Свой текст…"),
    ];
    NSString *cur = [self deletedLabelText];
    NSInteger sel = (NSInteger)[presets indexOfObject:cur];
    if (sel == NSNotFound) sel = (NSInteger)presets.count - 1;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Текст метки") options:presets swatches:nil selected:sel onPick:^(NSInteger i) {
        if (!ws || i < 0 || i >= (NSInteger)presets.count) return;
        if (i < (NSInteger)presets.count - 1) {
            [CLDSettings.shared setObject:(i == 0 ? @"" : presets[(NSUInteger)i]) forKey:@"deleted.labelText"];
            [ws setNeedsRebuild];
            return;
        }
        [CLDSheet showTextFieldFrom:ws title:CLDL(@"Текст метки") placeholder:CLDL(@"Удалено") text:[ws deletedLabelText] onDone:^(NSString *tx) {
            NSString *val = [tx stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (val.length > 24) {
                NSRange safe = [val rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 24)];
                val = [val substringWithRange:safe];
            }
            [CLDSettings.shared setObject:(val ?: @"") forKey:@"deleted.labelText"];
            [ws setNeedsRebuild];
        }];
    }];
}

- (CLDRowView *)deletedPreviewRow {
    CLDTheme *t = CLDTheme.shared;
    BOOL keepOn = [CLDSettings.shared storedBoolForKey:@"feature.keepDeleted"];
    float alpha = [self deletedAlpha];
    NSInteger style = [CLDSettings.shared integerForKey:@"deleted.style"];
    if (style < 0 || style > 3) style = 0;
    NSInteger colorIdx = [CLDSettings.shared integerForKey:@"deleted.color"];
    UIColor *tint = [self deletedColorAt:colorIdx];
    id badgeObj = [CLDSettings.shared objectForKey:@"deleted.badge"];
    BOOL showBadge = !badgeObj || [badgeObj boolValue];
    NSString *badgeText = [self deletedLabelText];

    UIView *box = [UIView new];
    box.clipsToBounds = YES;
    box.layer.name = @"cld.deletedPreviewBox";
    box.backgroundColor = [CLDTheme colorFromHex:0x0F121A alpha:0.94];
    box.layer.cornerRadius = 16;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.borderWidth = 1.0;
    box.layer.borderColor = [t.accentBright colorWithAlphaComponent:0.24].CGColor;

    // Tiny sender avatar
    UIView *av = [UIView new];
    av.translatesAutoresizingMaskIntoConstraints = NO;
    av.backgroundColor = [t.accentBright colorWithAlphaComponent:0.25];
    av.layer.cornerRadius = 15;
    UILabel *avL = [UILabel new];
    avL.translatesAutoresizingMaskIntoConstraints = NO;
    avL.text = @"M";
    avL.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    avL.textColor = UIColor.whiteColor;
    [av addSubview:avL];
    [box addSubview:av];

    // Preview message bubble
    CLDDeletedPreviewBubble *bubble = [CLDDeletedPreviewBubble new];
    bubble.layer.name = @"cld.deletedBubble";
    bubble.translatesAutoresizingMaskIntoConstraints = NO;
    bubble.backgroundColor = [CLDTheme colorFromHex:0x303034];
    bubble.layer.cornerRadius = 16;
    bubble.layer.cornerCurve = kCACornerCurveContinuous;
    bubble.delStyle = keepOn ? style : 0;
    bubble.delTint = tint;
    bubble.alpha = keepOn ? alpha : 0.35;

    UILabel *msg = [UILabel new];
    msg.translatesAutoresizingMaskIntoConstraints = NO;
    msg.text = keepOn ? CLDL(@"Привет, случайно отправил 😅") : CLDL(@"Собеседник отменил отправку");
    msg.font = [UIFont systemFontOfSize:13.5 weight:keepOn ? UIFontWeightRegular : UIFontWeightMedium];
    msg.textColor = keepOn ? UIColor.whiteColor : [UIColor colorWithWhite:0.65 alpha:1.0];
    msg.numberOfLines = 1;
    [bubble addSubview:msg];
    [box addSubview:bubble];

    // Optional «Удалено» pill badge
    UIView *pill = nil;
    if (keepOn && showBadge) {
        pill = [UIView new];
        pill.translatesAutoresizingMaskIntoConstraints = NO;
        pill.layer.name = @"cld.deletedBadge";
        pill.backgroundColor = [CLDTheme colorFromHex:0x14171F alpha:0.94];
        pill.layer.cornerRadius = 8.5;
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        pill.layer.borderWidth = 0.8;
        pill.layer.borderColor = [tint colorWithAlphaComponent:0.65].CGColor;
        UIImageSymbolConfiguration *icCfg = [UIImageSymbolConfiguration configurationWithPointSize:8.5 weight:UIImageSymbolWeightBold];
        UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"trash.slash.fill" withConfiguration:icCfg]];
        ic.translatesAutoresizingMaskIntoConstraints = NO;
        ic.layer.name = @"cld.deletedIcon";
        ic.tintColor = tint;
        ic.contentMode = UIViewContentModeScaleAspectFit;
        UILabel *pl = [UILabel new];
        pl.translatesAutoresizingMaskIntoConstraints = NO;
        pl.layer.name = @"cld.deletedLabel";
        pl.text = badgeText;
        pl.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightBold];
        pl.textColor = tint;
        [pill addSubview:ic];
        [pill addSubview:pl];
        [box addSubview:pill];
        [NSLayoutConstraint activateConstraints:@[
            [pill.heightAnchor constraintEqualToConstant:17],
            [ic.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:5.5],
            [ic.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
            [ic.widthAnchor constraintEqualToConstant:10],
            [ic.heightAnchor constraintEqualToConstant:10],
            [pl.leadingAnchor constraintEqualToAnchor:ic.trailingAnchor constant:3.5],
            [pl.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-6],
            [pl.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
            [pill.trailingAnchor constraintEqualToAnchor:bubble.trailingAnchor constant:4],
            [pill.topAnchor constraintEqualToAnchor:bubble.topAnchor constant:-8],
        ]];
    }

    UILabel *cap = [UILabel new];
    cap.translatesAutoresizingMaskIntoConstraints = NO;
    cap.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    cap.textColor = [UIColor colorWithWhite:0.66 alpha:1.0];
    cap.text = keepOn
        ? [NSString stringWithFormat:CLDL(@"Прозрачность %ld%% · %@"), (long)lroundf(alpha * 100.f), [self nameIn:[self deletedStyleNames] at:style]]
        : CLDL(@"Сохранение выключено — удалённые сообщения скрываются");
    [box addSubview:cap];

    [NSLayoutConstraint activateConstraints:@[
        [av.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [av.topAnchor constraintEqualToAnchor:box.topAnchor constant:24],
        [av.widthAnchor constraintEqualToConstant:30],
        [av.heightAnchor constraintEqualToConstant:30],
        [avL.centerXAnchor constraintEqualToAnchor:av.centerXAnchor],
        [avL.centerYAnchor constraintEqualToAnchor:av.centerYAnchor],

        [bubble.leadingAnchor constraintEqualToAnchor:av.trailingAnchor constant:10],
        [bubble.centerYAnchor constraintEqualToAnchor:av.centerYAnchor],
        [bubble.trailingAnchor constraintLessThanOrEqualToAnchor:box.trailingAnchor constant:-18],
        [msg.topAnchor constraintEqualToAnchor:bubble.topAnchor constant:9],
        [msg.bottomAnchor constraintEqualToAnchor:bubble.bottomAnchor constant:-9],
        [msg.leadingAnchor constraintEqualToAnchor:bubble.leadingAnchor constant:13],
        [msg.trailingAnchor constraintEqualToAnchor:bubble.trailingAnchor constant:-13],

        [cap.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [cap.trailingAnchor constraintLessThanOrEqualToAnchor:box.trailingAnchor constant:-14],
        [cap.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-10],
    ]];
    return [self previewRow:box height:98];
}

// Live YouTube-style SponsorBlock preview card: pure Auto Layout — never overflows on any iPhone width!
- (CLDRowView *)sponsorPreviewRow {
    CLDTheme *t = CLDTheme.shared;
    UIColor *acc = t.accentBright;
    UIView *box = [UIView new];
    box.clipsToBounds = YES;
    box.layer.name = @"cld.sponsorBox";
    box.backgroundColor = [CLDTheme colorFromHex:0x0F0F12 alpha:0.94];
    box.layer.cornerRadius = 16;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.borderWidth = 1.0;
    box.layer.borderColor = [acc colorWithAlphaComponent:0.26].CGColor;

    // Centered floating skip pill built with Auto Layout UIStackView
    UIView *pill = [UIView new];
    pill.layer.name = @"cld.sponsorPill";
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    pill.backgroundColor = [CLDTheme colorFromHex:0x212126 alpha:0.96];
    pill.layer.cornerRadius = 17;
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    pill.layer.borderWidth = 1.0;
    pill.layer.borderColor = [acc colorWithAlphaComponent:0.45].CGColor;

    UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"forward.end.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]]];
    ic.tintColor = acc;
    ic.contentMode = UIViewContentModeScaleAspectFit;
    [ic.widthAnchor constraintEqualToConstant:13].active = YES;
    [ic.heightAnchor constraintEqualToConstant:13].active = YES;

    UILabel *lbl = [UILabel new];
    lbl.text = CLDL(@"Пропущено 15 с");
    lbl.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    lbl.textColor = UIColor.whiteColor;
    [lbl setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];

    UILabel *act = [UILabel new];
    act.text = CLDL(@"Вернуться");
    act.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightBold];
    act.textColor = acc;
    [act setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIImageSymbolConfiguration *vc = [UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold];
    UIImageView *up = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"hand.thumbsup.fill" withConfiguration:vc]];
    up.tintColor = [UIColor colorWithWhite:0.82 alpha:1.0];
    up.contentMode = UIViewContentModeScaleAspectFit;
    [up.widthAnchor constraintEqualToConstant:14].active = YES;
    [up.heightAnchor constraintEqualToConstant:14].active = YES;

    UIImageView *dn = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"hand.thumbsdown.fill" withConfiguration:vc]];
    dn.tintColor = [UIColor colorWithWhite:0.82 alpha:1.0];
    dn.contentMode = UIViewContentModeScaleAspectFit;
    [dn.widthAnchor constraintEqualToConstant:14].active = YES;
    [dn.heightAnchor constraintEqualToConstant:14].active = YES;

    UIStackView *pRow = [[UIStackView alloc] initWithArrangedSubviews:@[ic, lbl, act, up, dn]];
    pRow.translatesAutoresizingMaskIntoConstraints = NO;
    pRow.axis = UILayoutConstraintAxisHorizontal;
    pRow.alignment = UIStackViewAlignmentCenter;
    pRow.spacing = 7;
    [pRow setCustomSpacing:10 afterView:lbl];
    [pRow setCustomSpacing:5 afterView:up];
    [pill addSubview:pRow];
    [box addSubview:pill];

    // Full-width timeline bar with proportional YouTube SponsorBlock color segments (pure Auto Layout!)
    UIView *bar = [UIView new];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.clipsToBounds = YES;
    bar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.20];
    bar.layer.cornerRadius = 3.5;

    UIView *sp1 = [UIView new], *sp2 = [UIView new], *sp3 = [UIView new], *sp4 = [UIView new];
    UIView *seg1 = [UIView new], *seg2 = [UIView new], *seg3 = [UIView new];
    seg1.layer.name = @"cld.sponsorSeg";
    seg2.layer.name = @"cld.sponsorSeg";
    seg3.layer.name = @"cld.sponsorSeg";
    seg1.backgroundColor = [CLDTheme colorFromHex:0x00D600];   // Green — sponsor
    seg2.backgroundColor = [CLDTheme colorFromHex:0x00E5FF];   // Cyan — VPN
    seg3.backgroundColor = [CLDTheme colorFromHex:0xFFEB00];   // Yellow — TG / selfpromo
    for (UIView *s in @[seg1, seg2, seg3]) { s.layer.cornerRadius = 3.5; }
    for (UIView *v in @[sp1, seg1, sp2, seg2, sp3, seg3, sp4]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [bar addSubview:v];
    }
    [box addSubview:bar];

    UILabel *cap = [UILabel new];
    cap.translatesAutoresizingMaskIntoConstraints = NO;
    cap.text = CLDL(@"Зелёный — спонсор · Бирюзовый — VPN · Жёлтый — ТГ");
    cap.font = [t bodyFontOfSize:10.5 weight:UIFontWeightMedium];
    cap.textColor = [UIColor colorWithWhite:0.74 alpha:1.0];
    cap.textAlignment = NSTextAlignmentCenter;
    cap.adjustsFontSizeToFitWidth = YES;
    cap.minimumScaleFactor = 0.78;
    [box addSubview:cap];

    [NSLayoutConstraint activateConstraints:@[
        [pill.topAnchor constraintEqualToAnchor:box.topAnchor constant:13],
        [pill.centerXAnchor constraintEqualToAnchor:box.centerXAnchor],
        [pill.leadingAnchor constraintGreaterThanOrEqualToAnchor:box.leadingAnchor constant:12],
        [pill.trailingAnchor constraintLessThanOrEqualToAnchor:box.trailingAnchor constant:-12],
        [pill.heightAnchor constraintEqualToConstant:34],

        [pRow.topAnchor constraintEqualToAnchor:pill.topAnchor],
        [pRow.bottomAnchor constraintEqualToAnchor:pill.bottomAnchor],
        [pRow.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:13],
        [pRow.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-13],

        [bar.topAnchor constraintEqualToAnchor:pill.bottomAnchor constant:14],
        [bar.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [bar.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
        [bar.heightAnchor constraintEqualToConstant:7],

        [sp1.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [sp1.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [sp1.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
        [sp1.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0.12],
        [seg1.leadingAnchor constraintEqualToAnchor:sp1.trailingAnchor],
        [seg1.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [seg1.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [seg1.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0.22],

        [sp2.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [sp2.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [sp2.leadingAnchor constraintEqualToAnchor:seg1.trailingAnchor],
        [sp2.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0.11],
        [seg2.leadingAnchor constraintEqualToAnchor:sp2.trailingAnchor],
        [seg2.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [seg2.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [seg2.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0.16],

        [sp3.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [sp3.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [sp3.leadingAnchor constraintEqualToAnchor:seg2.trailingAnchor],
        [sp3.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0.13],
        [seg3.leadingAnchor constraintEqualToAnchor:sp3.trailingAnchor],
        [seg3.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [seg3.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [seg3.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0.14],

        [sp4.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [sp4.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [sp4.leadingAnchor constraintEqualToAnchor:seg3.trailingAnchor],
        [sp4.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor],

        [cap.topAnchor constraintEqualToAnchor:bar.bottomAnchor constant:10],
        [cap.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:12],
        [cap.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-12],
    ]];
    return [self previewRow:box height:98];
}

// Live Inbox & Chat Preview Card: reflects ALL 6 Inbox toggles in real time (activity filters, groups, exact time).
- (CLDRowView *)chatPreviewRow {
    CLDTheme *t = CLDTheme.shared;
    UIColor *acc = t.accentBright;
    CLDSettings *s = CLDSettings.shared;
    BOOL hideLikes = [s boolForKey:@"notices.hideLikes"];
    BOOL hideComm  = [s boolForKey:@"notices.hideComments"];
    BOOL hideFol   = [s boolForKey:@"notices.hideFollows"];
    BOOL hideMent  = [s boolForKey:@"notices.hideMentions"];
    BOOL hideGrp   = [s boolForKey:@"inbox.hideGroups"];
    BOOL exact     = [s boolForKey:@"chat.exactTime"];

    UIView *box = [UIView new];
    box.clipsToBounds = YES;
    box.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.05];
    box.layer.cornerRadius = 16;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.borderWidth = 1.0;
    box.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.08].CGColor;

    // Top row: live activity & groups chips (dimmed + crossed when hidden)
    UIStackView *chips = [UIStackView new];
    chips.translatesAutoresizingMaskIntoConstraints = NO;
    chips.axis = UILayoutConstraintAxisHorizontal;
    chips.spacing = 6;
    chips.distribution = UIStackViewDistributionFillEqually;
    NSArray<NSArray *> *items = @[
        @[@"heart.fill",         @"heart.slash",     @(hideLikes)],
        @[@"text.bubble.fill",   @"text.bubble",     @(hideComm)],
        @[@"person.badge.plus",  @"person.slash",    @(hideFol)],
        @[@"at",                 @"at",              @(hideMent)],
        @[@"person.3.fill",      @"person.3",        @(hideGrp)],
    ];
    UIImageSymbolConfiguration *icCfg = [UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold];
    for (NSArray *it in items) {
        BOOL hid = [it[2] boolValue];
        UIView *ch = [UIView new];
        ch.layer.cornerRadius = 9;
        ch.layer.cornerCurve = kCACornerCurveContinuous;
        ch.backgroundColor = hid ? [t.textPrimary colorWithAlphaComponent:0.04] : [acc colorWithAlphaComponent:0.18];
        ch.layer.borderWidth = 0.8;
        ch.layer.borderColor = (hid ? [t.textPrimary colorWithAlphaComponent:0.08] : [acc colorWithAlphaComponent:0.42]).CGColor;
        ch.alpha = hid ? 0.38 : 1.0;
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(hid ? it[1] : it[0]) withConfiguration:icCfg]];
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.tintColor = hid ? t.textMuted : acc;
        [ch addSubview:iv];
        [NSLayoutConstraint activateConstraints:@[
            [iv.centerXAnchor constraintEqualToAnchor:ch.centerXAnchor],
            [iv.centerYAnchor constraintEqualToAnchor:ch.centerYAnchor],
        ]];
        [chips addArrangedSubview:ch];
    }
    [box addSubview:chips];

    UIView *div = [UIView new];
    div.translatesAutoresizingMaskIntoConstraints = NO;
    div.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.08];
    [box addSubview:div];

    UILabel *inB = [UILabel new];
    inB.translatesAutoresizingMaskIntoConstraints = NO;
    inB.text = CLDL(@"   Привет! Как MeowTok?   ");
    inB.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
    inB.textColor = t.textPrimary;
    inB.backgroundColor = t.surface2 ?: [t.textPrimary colorWithAlphaComponent:0.10];
    inB.layer.cornerRadius = 15;
    inB.layer.masksToBounds = YES;
    [box addSubview:inB];

    UILabel *outB = [UILabel new];
    outB.translatesAutoresizingMaskIntoConstraints = NO;
    outB.text = CLDL(@"   Топ, всё летает ✨   ");
    outB.font = [t bodyFontOfSize:13 weight:UIFontWeightMedium];
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [acc getRed:&r green:&g blue:&b alpha:&a];
    outB.textColor = (r * 299 + g * 587 + b * 114) / 1000 > 0.59 ? [UIColor colorWithWhite:0.1 alpha:1] : UIColor.whiteColor;
    outB.backgroundColor = acc;
    outB.layer.cornerRadius = 15;
    outB.layer.masksToBounds = YES;
    [box addSubview:outB];

    NSMutableArray<NSLayoutConstraint *> *cs = [NSMutableArray arrayWithArray:@[
        [chips.topAnchor constraintEqualToAnchor:box.topAnchor constant:10],
        [chips.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [chips.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
        [chips.heightAnchor constraintEqualToConstant:24],
        [div.topAnchor constraintEqualToAnchor:chips.bottomAnchor constant:8],
        [div.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [div.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
        [div.heightAnchor constraintEqualToConstant:0.5],
        [inB.topAnchor constraintEqualToAnchor:div.bottomAnchor constant:10],
        [inB.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [inB.heightAnchor constraintEqualToConstant:30],
        [outB.topAnchor constraintEqualToAnchor:inB.bottomAnchor constant:8],
        [outB.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
        [outB.heightAnchor constraintEqualToConstant:30],
    ]];

    if (exact) {
        UILabel *t1 = [UILabel new];
        t1.translatesAutoresizingMaskIntoConstraints = NO;
        t1.text = @"22:01:32";
        t1.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightRegular];
        t1.textColor = t.textMuted;
        [box addSubview:t1];

        UILabel *t2 = [UILabel new];
        t2.translatesAutoresizingMaskIntoConstraints = NO;
        t2.text = @"22:01:48";
        t2.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightRegular];
        t2.textColor = t.textMuted;
        t2.textAlignment = NSTextAlignmentRight;
        [box addSubview:t2];

        [cs addObjectsFromArray:@[
            [t1.leadingAnchor constraintEqualToAnchor:inB.trailingAnchor constant:6],
            [t1.bottomAnchor constraintEqualToAnchor:inB.bottomAnchor constant:-2],
            [t2.trailingAnchor constraintEqualToAnchor:outB.leadingAnchor constant:-6],
            [t2.bottomAnchor constraintEqualToAnchor:outB.bottomAnchor constant:-2],
        ]];
    }
    [NSLayoutConstraint activateConstraints:cs];
    return [self previewRow:box height:132];
}

// 2.1.26 (owner: «превью и выборы как у эталона»): a row whose choices are tiles under its name, chosen with one tap.
- (CLDRowView *)tilesRow:(NSString *)symbol title:(NSString *)title choice:(CLDTileChoice *)c {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:nil trailing:CLDTrailingNone];
    r.below = c;
    return r;
}
// 2.1.31 (owner: «кнопку выбора своего акцента замени на радужную, как кольцо со цветами»): the custom colour's swatch is a
// ring of every hue around its chosen colour (or around nothing, before one is chosen).
static UIImage *CLDSwatchImage(UIColor *c, BOOL rainbow) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 40; });
    CGFloat cr = 0, cg = 0, cb = 0, ca = 1;
    if (c) [c getRed:&cr green:&cg blue:&cb alpha:&ca];
    NSString *key = [NSString stringWithFormat:@"%d|%d|%.2f%.2f%.2f", (int)rainbow, c != nil, cr, cg, cb];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(40, 40)] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        if (!rainbow) { [c setFill]; UIRectFill(CGRectMake(0, 0, 40, 40)); return; }
        for (int k = 0; k < 48; k++) {   // the ring: hues all the way round
            UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:CGPointMake(20, 20) radius:16.5
                                                           startAngle:k * M_PI / 24 - M_PI_2 endAngle:(k + 1.08) * M_PI / 24 - M_PI_2 clockwise:YES];
            arc.lineWidth = 7;
            CGFloat h = k / 48.0 * 6, x = 1 - fabs(fmod(h, 2) - 1), r = 0, g = 0, b = 0;
            switch ((int)h) { case 0: r = 1; g = x; break; case 1: r = x; g = 1; break; case 2: g = 1; b = x; break;
                              case 3: g = x; b = 1; break; case 4: r = x; b = 1; break; default: r = 1; b = x; break; }
            CGContextSetRGBStrokeColor(ctx.CGContext, r, g, b, 1);
            [arc stroke];
        }
        if (c) { [c setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(10.5, 10.5, 19, 19)] fill]; }
    }];
    if (img) [cache setObject:img forKey:key];
    return img;
}
- (CLDRowView *)accentTilesRow {
    NSArray<UIColor *> *sw = [self accentSwatches];
    NSUInteger n = sizeof kAccentOrder / sizeof kAccentOrder[0];
    NSMutableArray *imgs = [NSMutableArray array];
    for (NSUInteger i = 0; i < n; i++) {
        BOOL custom = kAccentOrder[i] == CLDAccentCustom;
        UIColor *c = i < sw.count ? sw[i] : CLDTheme.shared.accentBright;
        [imgs addObject:CLDSwatchImage(custom && ![CLDSettings.shared objectForKey:@"accent.custom"] ? nil : c, custom)];
    }
    CLDTileChoice *dots = [[CLDTileChoice alloc] initWithImages:imgs labels:@[] chosen:CLDAccentRow(CLDSettings.shared.accent) tile:CGSizeMake(40, 40)];
    dots.dots = YES;
    __weak typeof(self) ws = self;
    dots.onPick = ^(NSInteger i) { dispatch_async(dispatch_get_main_queue(), ^{ [ws chooseAccentRow:i]; }); };
    return [self tilesRow:@"paintpalette" title:CLDL(@"Акцент") choice:dots];
}
static UIImage *CLDAaImage(UIFont *f) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 20; });
    NSString *key = f.fontName ?: @"sys";
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    UIImage *img = [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(56, 40)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        NSDictionary *a = @{NSFontAttributeName: f, NSForegroundColorAttributeName: UIColor.blackColor};
        CGSize sz = [@"Aa" sizeWithAttributes:a];
        [@"Aa" drawAtPoint:CGPointMake((56 - sz.width) / 2, (40 - sz.height) / 2) withAttributes:a];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (img) [cache setObject:img forKey:key];
    return img;
}
- (CLDRowView *)fontTilesRow {
    NSArray *names = [self fontFamilyNames];
    NSArray *designs = @[UIFontDescriptorSystemDesignDefault, UIFontDescriptorSystemDesignRounded, UIFontDescriptorSystemDesignSerif, UIFontDescriptorSystemDesignMonospaced];
    NSMutableArray *imgs = [NSMutableArray array];
    for (NSUInteger i = 0; i < names.count; i++) {
        UIFontDescriptor *d = [[UIFont systemFontOfSize:26 weight:UIFontWeightSemibold].fontDescriptor fontDescriptorWithDesign:i < designs.count ? designs[i] : UIFontDescriptorSystemDesignDefault];
        UIFont *f = d ? [UIFont fontWithDescriptor:d size:26] : [UIFont systemFontOfSize:26];
        if (i >= designs.count) f = [UIFont italicSystemFontOfSize:26];   // «Свой»: its own file
        [imgs addObject:CLDAaImage(f)];
    }
    CLDTileChoice *tiles = [[CLDTileChoice alloc] initWithImages:imgs labels:names chosen:[CLDSettings.shared integerForKey:@"font.family"] tile:CGSizeMake(84, 84)];
    __weak typeof(self) ws = self;
    __weak CLDTileChoice *wt = tiles;
    tiles.onPick = ^(NSInteger i) {
        [CLDSettings.shared setInteger:i forKey:@"font.family"];
        [CLDSettings.shared setBool:YES forKey:kFlagGlobalFont];
        [ws askFontRestartWhenFree:0];
        (void)wt;
    };
    for (UIView *t in tiles.subviews) for (UIView *iv in t.subviews) if ([iv isKindOfClass:UIImageView.class]) ((UIImageView *)iv).tintColor = CLDTheme.shared.textPrimary;
    return [self tilesRow:@"character" title:CLDL(@"Семейство") choice:tiles];
}
- (CLDRowView *)shapeTilesRow {
    UIColor *c = CLDTheme.shared.accentBright;
    NSMutableArray *imgs = [NSMutableArray array];
    for (NSUInteger i = 0; i < [self avatarShapeNames].count; i++) [imgs addObject:[CLDShapes avatarPreviewForShape:(NSInteger)i side:44 color:c]];
    CLDTileChoice *tiles = [[CLDTileChoice alloc] initWithImages:imgs labels:[self avatarShapeNames] chosen:[CLDSettings.shared integerForKey:@"avatar.shape"] tile:CGSizeMake(84, 90)];
    __weak typeof(self) ws = self;
    tiles.onPick = ^(NSInteger i) {
        [CLDSettings.shared setInteger:i forKey:@"avatar.shape"];
        [CLDSettings.shared setBool:YES forKey:kFlagAvatarShape];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws rebuild]; });
    };
    return [self tilesRow:@"square.on.circle" title:CLDL(@"Форма") choice:tiles];
}

// 2.1.24: a choice made right in its row (Material 3 segmented buttons under the name).
- (CLDRowView *)choiceRow:(NSString *)symbol title:(NSString *)title key:(NSString *)key labels:(NSArray<NSString *> *)labels {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:nil trailing:CLDTrailingNone];
    NSInteger cur = MAX(0, MIN((NSInteger)labels.count - 1, [CLDSettings.shared integerForKey:key]));
    CLDSegments *seg = [[CLDSegments alloc] initWithLabels:labels chosen:cur];
    seg.onPick = ^(NSInteger i) { [CLDSettings.shared setInteger:i forKey:key]; };
    r.below = seg;
    return r;
}

- (void)boardUp:(UIView *)tile {
    CLDPlankHost *host = [CLDPlankHost new];
    host.userInteractionEnabled = NO;
    host.translatesAutoresizingMaskIntoConstraints = NO;
    [tile addSubview:host];
    UIView *a = CLDPlank(-0.22), *b = CLDPlank(0.18);
    [host addSubview:a];
    [host addSubview:b];
    UILabel *sign = [UILabel new];
    sign.text = CLDL(@"На ремонте");
    sign.font = [CLDTheme.shared displayFontOfSize:13 weight:UIFontWeightHeavy];
    sign.textColor = [CLDTheme colorFromHex:0x3B2410];
    sign.textAlignment = NSTextAlignmentCenter;
    sign.backgroundColor = [CLDTheme colorFromHex:0xF2C94C];
    sign.layer.cornerRadius = 6;
    sign.layer.masksToBounds = YES;
    sign.translatesAutoresizingMaskIntoConstraints = NO;
    [host addSubview:sign];
    [NSLayoutConstraint activateConstraints:@[
        [host.topAnchor constraintEqualToAnchor:tile.topAnchor],
        [host.bottomAnchor constraintEqualToAnchor:tile.bottomAnchor],
        [host.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor],
        [host.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor],
        [a.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [a.centerYAnchor constraintEqualToAnchor:host.centerYAnchor constant:-14],
        [a.widthAnchor constraintEqualToAnchor:host.widthAnchor multiplier:1.08],
        [a.heightAnchor constraintEqualToConstant:24],
        [b.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [b.centerYAnchor constraintEqualToAnchor:host.centerYAnchor constant:22],
        [b.widthAnchor constraintEqualToAnchor:host.widthAnchor multiplier:1.08],
        [b.heightAnchor constraintEqualToConstant:24],
        [sign.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [sign.centerYAnchor constraintEqualToAnchor:host.centerYAnchor constant:4],
        [sign.widthAnchor constraintEqualToConstant:108],
        [sign.heightAnchor constraintEqualToConstant:26],
    ]];
    tile.clipsToBounds = YES;
    tile.layer.cornerRadius = 24;
    tile.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", CLDL(@"Огонёк"), CLDL(@"На ремонте")];
}

- (void)streakClosedTapped:(UIView *)tile {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    shake.values = @[@0, @-8, @8, @-5, @5, @0];
    shake.duration = 0.35;
    [tile.layer addAnimation:shake forKey:@"cld.shake"];
    [CLDSheet showActionsFrom:self title:CLDL(@"Огонёк на ремонте")
                     subtitle:CLDL(@"Раздел временно закрыт: продление огоньков переделывается. Пока он закрыт, мод ничего не отправляет.")
                      actions:@[CLDL(@"Понятно")] symbols:@[@"hammer.fill"] destructive:-1 onPick:^(__unused NSInteger i) {}];
}

- (void)tileTapped:(CLDMenuTile *)tile {
    if (_grid.editing) return;   // editing the tiles: a tap does not open the section
    [self openSection:tile.section from:tile];
}
- (void)openSection:(NSString *)section from:(UIView *)tile {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if ([section isEqualToString:CLDL(@"Разделы")]) { [self showMore]; return; }
    if ([section isEqualToString:CLDL(@"Огонёк")] && CLDStreakClosed()) { [self streakClosedTapped:tile]; return; }
    // 0.69: the admin panel is its own screen (search, filters, many people at once).
    if ([section hasPrefix:CLDL(@"Админ-панель")]) { [self pushSettingsVC:[CLDAdminViewController new]]; return; }
    CLDSettingsViewController *pg = [CLDSettingsViewController new];
    pg.page = section;
    pg.pageIndex = (NSInteger)[_tiles indexOfObject:section] + 1;
    pg.pageCount = (NSInteger)_tiles.count;
    pg.uiSnapshot = self.uiSnapshot;
    pg.contextAweme = self.contextAweme;
    [self pushSettingsVC:pg];
}

- (CLDRowView *)valueRow:(NSString *)symbol title:(NSString *)title value:(NSString *)value tap:(void(^)(void))tap {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:nil trailing:CLDTrailingValueChevron];
    r.value = value; r.onTap = tap;
    r.preview = [self previewForTitle:title];
    return r;
}

#pragma mark - Мини-превью (0.70)

// 0.70 (owner: «мини-превью функций, где это нужно — значком минималистично показать, как это будет
// выглядеть»): a tiny live drawing on the rows whose value is easier seen than read.
static UIColor *CLDHexColor(NSString *h) {
    if (![h isKindOfClass:NSString.class]) return nil;
    NSString *s = [h hasPrefix:@"#"] ? [h substringFromIndex:1] : h;
    unsigned v = 0;
    if (s.length != 6 || ![[NSScanner scannerWithString:s] scanHexInt:&v]) return nil;
    return [CLDTheme colorFromHex:v];
}

- (UIView *)previewForTitle:(NSString *)title {
    // Home tile screen doesn't render row mini-previews — skip creating offscreen bitmaps/views there.
    if (!self.page && !CLDFold(self.search.text ?: @"").length) return nil;
    CLDTheme *t = CLDTheme.shared;
    UIColor *acc = t.accentBright, *muted = [t.textMuted colorWithAlphaComponent:0.55], *plate = t.surface2;
    // 2.1.6: the page turn as a picture — two pages, flat / one over the other / meeting at a cube's edge.
    if ([title isEqualToString:CLDL(@"Анимация листания")]) {
        NSInteger mode = [CLDSettings.shared storedIntegerForKey:@"feed.scrollAnim"];
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            CGFloat w = 14, h = r.size.height - 4, cx = r.size.width / 2;
            if (mode == 1) {
                [[muted colorWithAlphaComponent:0.5] setFill];
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - w / 2 - 3, 2, w, h) cornerRadius:3] fill];
                [acc setFill];
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - w / 2 + 3, 2 + h * 0.35, w, h * 0.65) cornerRadius:3] fill];
            } else if (mode == 2) {
                UIBezierPath *a = [UIBezierPath bezierPath];
                [a moveToPoint:CGPointMake(cx - 13, 4)]; [a addLineToPoint:CGPointMake(cx, 2)];
                [a addLineToPoint:CGPointMake(cx, r.size.height - 2)]; [a addLineToPoint:CGPointMake(cx - 13, r.size.height - 4)]; [a closePath];
                [[muted colorWithAlphaComponent:0.6] setFill]; [a fill];
                UIBezierPath *b = [UIBezierPath bezierPath];
                [b moveToPoint:CGPointMake(cx, 2)]; [b addLineToPoint:CGPointMake(cx + 13, 4)];
                [b addLineToPoint:CGPointMake(cx + 13, r.size.height - 4)]; [b addLineToPoint:CGPointMake(cx, r.size.height - 2)]; [b closePath];
                [acc setFill]; [b fill];
            } else {
                [acc setFill];
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - w / 2, 2, w, h) cornerRadius:3] fill];
            }
        }];
    }
    if ([title isEqualToString:CLDL(@"Кнопка «+»")]) {
        NSInteger mode = [CLDSettings.shared integerForKey:@"tabbar.plus"];
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            // a phone-ish frame: the capsule at the bottom, «+» where it goes
            [[muted colorWithAlphaComponent:0.25] setStroke];
            UIBezierPath *ph = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(r, 6, 0.5) cornerRadius:5];
            ph.lineWidth = 1; [ph stroke];
            CGRect cap = CGRectMake(9, r.size.height - 8, r.size.width - 18, 5);
            [plate setFill]; [[UIBezierPath bezierPathWithRoundedRect:cap cornerRadius:2.5] fill];
            NSInteger dots = mode == 0 ? 4 : 4;
            CGFloat step = cap.size.width / (mode == 0 ? 5 : 4);
            [muted setFill];
            for (NSInteger i = 0, k = 0; i < (mode == 0 ? 5 : 4); i++) {
                CGFloat x = cap.origin.x + step * (i + 0.5);
                if (mode == 0 && i == 2) {
                    [acc setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x - 2.5, cap.origin.y - 0.5, 5, 6) cornerRadius:1.5] fill]; [muted setFill];
                    continue;
                }
                if (k++ >= dots) break;
                [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 1.2, cap.origin.y + 1.3, 2.4, 2.4)] fill];
            }
            if (mode >= 2) {
                CGFloat x = mode == 2 ? 10 : r.size.width - 15;
                [acc setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x, 6, 5, 5)] fill];
            }
        }];
    }
    if ([title isEqualToString:CLDL(@"Акцент")]) {
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            [t.accentPillBg setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(4, 6, r.size.width - 8, 14) cornerRadius:7] fill];
            [acc setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(6, 8, 10, 10)] fill];
            [t.accentPillFg setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(19, 11.5, r.size.width - 28, 3) cornerRadius:1.5] fill];
        }];
    }
    if ([title isEqualToString:CLDL(@"Форма")]) {
        NSInteger shape = [CLDSettings.shared integerForKey:@"avatar.shape"];
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            CGRect a = CGRectMake((r.size.width - 22) / 2, 2, 22, 22);
            [[acc colorWithAlphaComponent:0.35] setFill];
            UIBezierPath *p = [CLDShapes avatarPathForShape:shape inRect:a];
            [p fill];
            [acc setStroke]; p.lineWidth = 1.5; [p stroke];
        }];
    }
    if ([title isEqualToString:CLDL(@"Рамка")]) {
        NSDictionary *fi = [CLDRegistry.shared frameInfoForUID:[CLDRegistry.shared currentUID]];
        UIImage *img = fi ? CLDCustomFramePreview(fi[@"style"], fi[@"c1"], fi[@"c2"], 26) : nil;
        if (!img) return nil;
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            CGFloat s = MIN(r.size.width, r.size.height);
            [img drawInRect:CGRectMake((r.size.width - s) / 2, (r.size.height - s) / 2, s, s)];
        }];
    }
    if ([title isEqualToString:CLDL(@"Цвет ника")]) {
        UIColor *nick = CLDHexColor(CLDSocialMe([CLDRegistry.shared currentUID])[@"color"]) ?: t.textPrimary;
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            NSDictionary *a = @{ NSFontAttributeName: [UIFont systemFontOfSize:15 weight:UIFontWeightBold], NSForegroundColorAttributeName: nick };
            CGSize s = [@"Aa" sizeWithAttributes:a];
            [@"Aa" drawAtPoint:CGPointMake((r.size.width - s.width) / 2, (r.size.height - s.height) / 2) withAttributes:a];
        }];
    }
    if ([title isEqualToString:CLDL(@"Порядок значков")]) {
        NSArray<CLDBadgeDef *> *defs = [CLDRegistry.shared badgeDefsForUID:[CLDRegistry.shared currentUID]];
        NSArray *order = CLDSocialMe([CLDRegistry.shared currentUID])[@"order"];
        if ([order isKindOfClass:NSArray.class]) {
            defs = [defs sortedArrayUsingComparator:^NSComparisonResult(CLDBadgeDef *x, CLDBadgeDef *y) {
                NSUInteger ix = [order indexOfObject:x.bid], iy = [order indexOfObject:y.bid];
                return ix == iy ? NSOrderedSame : ix < iy ? NSOrderedAscending : NSOrderedDescending;
            }];
        }
        if (!defs.count) return nil;
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            NSUInteger n = MIN(defs.count, (NSUInteger)4);
            CGFloat d = 10, gap = 1.5, x = r.size.width - n * d - (n - 1) * gap;
            for (NSUInteger i = 0; i < n; i++) {
                [[CLDTheme colorFromHex:defs[i].c1] setFill];
                [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x + i * (d + gap), (r.size.height - d) / 2, d, d)] fill];
            }
        }];
    }
    return nil;
}
- (CLDRowView *)toggleRow:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)sub key:(NSString *)key {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:sub trailing:CLDTrailingToggle];
    r.on = [CLDSettings.shared storedBoolForKey:key];
    __weak typeof(self) ws = self;
    r.onToggle = ^(BOOL on){
        // 0.84: 120 Hz only where the screen can do it.
        if (on && [key isEqualToString:@"fun.proMotion"] && !CLDDeviceHas120Hz()) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [ws rebuild];
                [CLDSheet showActionsFrom:ws title:CLDL(@"Ваше устройство не поддерживает 120 Гц")
                                 subtitle:CLDL(@"ProMotion есть только у iPhone 13 Pro и новее Pro-моделей, iPhone 17 и iPad Pro / Air с ProMotion. На этом экране максимум 60 кадров в секунду.")
                                  actions:@[CLDL(@"Понятно")] symbols:@[@"speedometer"] destructive:-1 onPick:^(__unused NSInteger i) {}];
            });
            return;
        }
        [CLDSettings.shared setBool:on forKey:key];
        if ([key hasPrefix:@"newYear."]) {
            [NSNotificationCenter.defaultCenter postNotificationName:CLDNewYearDidChangeNotification object:nil];
            CLDNewYearRefreshGlobalOverlay();
            dispatch_async(dispatch_get_main_queue(), ^{ [ws applyChrome]; [ws rebuild]; });
        }
    };
    r.detail = [CLDTheme styled:[CLDSettingsViewController rowDetails][key]];
    __weak CLDRowView *wr = r;
    r.onInfo = ^{ [ws showDetailOf:wr]; };   // the ⓘ an ON row shows instead of its description
    return r;
}
// A group heading inside a section's list (0.42). Not a real row: on a section page the rows
// after it go to their own card under this small title; in search it is left out.
static const NSInteger kGroupTag = 7707;
- (CLDRowView *)groupRow:(NSString *)name {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:@"circle" title:name subtitle:nil trailing:CLDTrailingNone];
    r.tag = kGroupTag;
    return r;
}

- (UIView *)groupLabel:(NSString *)text {
    CLDTheme *t = CLDTheme.shared;
    UIView *wrap = [UIView new];
    UILabel *l = [UILabel new];
    l.text = text.uppercaseString;
    l.font = [t bodyFontOfSize:12 weight:UIFontWeightBold];
    l.textColor = [t.accentBright colorWithAlphaComponent:0.85];
    if (t.design == CLDDesignMaterial) {   // 2.1.24: the reference's titleSmall — as written, the accent lightened
        l.text = text;
        l.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
        CGFloat r = 0, g = 0, b = 0, a = 1, k = 0.45;
        [t.accentBright getRed:&r green:&g blue:&b alpha:&a];
        l.textColor = [[UIColor alloc] initWithRed:r + (1 - r) * k green:g + (1 - g) * k blue:b + (1 - b) * k alpha:1];
        l.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap addSubview:l];
        [NSLayoutConstraint activateConstraints:@[
            [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:16],
            [l.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:4],
            [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
        ]];
        return wrap;
    }
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:10],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:4],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-2],
    ]];
    return wrap;
}

// 2.1.31 (owner: «сделай больше разделов: меню мода → раздел → мелкие разделы, где подходящие друг другу функции, как в
// маргиТ»): a section's groups («Видео», «Лента», «Акцент» …) are subsections now. The section's page lists them —
// each a row with its own shape, its name and what is inside — and a tap opens the group as a page of its own. A
// section with a single group (or very few rows) stays one page.
- (void)openSub:(NSString *)name {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    CLDSettingsViewController *pg = [CLDSettingsViewController new];
    pg.page = self.page;
    pg.subpage = name;
    pg.uiSnapshot = self.uiSnapshot;
    pg.contextAweme = self.contextAweme;
    [self pushSettingsVC:pg];
}
- (BOOL)addSubsectionIndex:(NSArray<CLDRowView *> *)rows {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<CLDRowView *> *> *byName = [NSMutableDictionary dictionary];
    NSMutableArray<CLDRowView *> *lead = [NSMutableArray array];
    NSString *cur = nil;
    for (CLDRowView *r in rows) {
        if (r.tag == kGroupTag) { cur = r.titleText; if (cur && !byName[cur]) { byName[cur] = [NSMutableArray array]; [names addObject:cur]; } continue; }
        if (cur) [byName[cur] addObject:r]; else [lead addObject:r];
    }
    // 2.1.32 (owner: «для единственной функции «язык» не надо отдельный подраздел; не 1 раздел для одной функции»): only a
    // group of three functions or more is a subsection; a smaller group stays on the page, under its small title.
    NSUInteger total = rows.count, big = 0;
    for (NSString *n in names) if (byName[n].count >= 3) big++;
    if (!big || total < 7) return NO;
    if (lead.count) [self.stack addArrangedSubview:[self cardWithRows:lead]];
    NSMutableArray<CLDRowView *> *links = [NSMutableArray array];
    __weak typeof(self) ws = self;
    void (^flushLinks)(void) = ^{
        if (!links.count) return;
        [self.stack addArrangedSubview:[self cardWithRows:[links copy]]];
        [links removeAllObjects];
    };
    for (NSString *n in names) {
        NSArray<CLDRowView *> *its = byName[n];
        if (its.count < 3) {
            flushLinks();
            if (!its.count) continue;
            UIView *label = [self groupLabel:n];
            [self.stack addArrangedSubview:label];
            if (CLDTheme.shared.design == CLDDesignMaterial) [self.stack setCustomSpacing:8 afterView:label];
            [self.stack addArrangedSubview:[self cardWithRows:its]];
            continue;
        }
        NSMutableArray<NSString *> *what = [NSMutableArray array];
        for (CLDRowView *r in its) if (r.titleText.length && what.count < 3) [what addObject:r.titleText];
        CLDRowView *link = [[CLDRowView alloc] initWithSymbol:[self symbolForGroup:n] title:n
                                                     subtitle:[[what componentsJoinedByString:@", "] lowercaseString] trailing:CLDTrailingChevron];
        link.keepsIcon = YES;
        link.onTap = ^{ [ws openSub:n]; };
        [links addObject:link];
    }
    flushLinks();
    return YES;
}
// A symbol for a subsection, by its name (cached per language).
- (NSString *)symbolForGroup:(NSString *)n {
    static NSString *cachedLang;
    static NSDictionary<NSString *, NSString *> *m;
    NSString *lang = CLDLang();
    if (!m || ![cachedLang isEqualToString:lang]) {
        cachedLang = [lang copy];
        m = @{
            CLDL(@"Видео"): @"play.rectangle", CLDL(@"Лента"): @"rectangle.stack", CLDL(@"Акцент"): @"paintpalette",
            CLDL(@"Вид"): @"dock.rectangle", CLDL(@"Язык"): @"globe", CLDL(@"Дизайн-система"): @"square.stack.3d.up",
            CLDL(@"Движение"): @"wind", CLDL(@"Репосты"): @"arrow.2.squarepath", CLDL(@"Скрытие интерфейса"): @"eye.slash",
            CLDL(@"Ник"): @"textformat.abc", CLDL(@"Чаты"): @"bubble.left.and.bubble.right", CLDL(@"Комментарии"): @"text.bubble",
            CLDL(@"Входящие"): @"tray.full", CLDL(@"Шрифт"): @"textformat",
            CLDL(@"Профиль"): @"person.crop.square", CLDL(@"Аватарка"): @"person.crop.circle", CLDL(@"Аватар"): @"person.crop.circle",
            CLDL(@"Форма"): @"seal",
        };
    }
    return m[n] ?: @"square.grid.2x2";
}

// A section page: each group → its small title + its own card.
- (void)addGroupedRows:(NSArray<CLDRowView *> *)rows {
    // 2.1.31: a subsection's page shows only its own group; a section's page lists its subsections
    if (self.subpage) {
        NSMutableArray<CLDRowView *> *mine = [NSMutableArray array];
        NSString *cur = nil;
        for (CLDRowView *r in rows) {
            if (r.tag == kGroupTag) { cur = r.titleText; continue; }
            if ([cur isEqualToString:self.subpage]) [mine addObject:r];
        }
        if (mine.count) [self.stack addArrangedSubview:[self cardWithRows:mine]];
        return;
    }
    if (![self.page hasPrefix:@"fn:"] && [self addSubsectionIndex:rows]) return;
    NSMutableArray<CLDRowView *> *chunk = [NSMutableArray array];
    NSString *name = nil;
    void (^flush)(void) = ^{
        if (!chunk.count) return;
        if (name.length) {
            UIView *label = [self groupLabel:name];
            [self.stack addArrangedSubview:label];
            if (CLDTheme.shared.design == CLDDesignMaterial) [self.stack setCustomSpacing:8 afterView:label];
        }
        [self.stack addArrangedSubview:[self cardWithRows:[chunk copy]]];
        [chunk removeAllObjects];
    };
    for (CLDRowView *r in rows) {
        if (r.tag == kGroupTag) { flush(); name = r.titleText; continue; }
        [chunk addObject:r];
    }
    flush();
}

- (NSArray<CLDRowView *> *)withoutGroups:(NSArray<CLDRowView *> *)rows {
    return [rows filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(CLDRowView *r, __unused id b) { return r.tag != kGroupTag; }]];
}

// The page's own header (owner's reference, photo 13): «3 / 7» in a pill, the big title.
// 2.1.24: Material 3 pages open as the reference's do — a round back button, the page's name large on the left, what is
// inside it under the name.
- (void)pinBackLike:(UIButton *)model {
    CLDTheme *t = CLDTheme.shared;
    if (!self.floatBack) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b addTarget:self action:@selector(donePage) forControlEvents:UIControlEventTouchUpInside];
        b.accessibilityLabel = CLDL(@"Назад");
        b.layer.cornerRadius = 22;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.layer.borderWidth = 1.0;
        b.layer.shadowColor = UIColor.blackColor.CGColor;
        b.layer.shadowOpacity = 0.18;
        b.layer.shadowRadius = 6;
        b.layer.shadowOffset = CGSizeMake(0, 2);
        b.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 44, 44)].CGPath;
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:b];
        [NSLayoutConstraint activateConstraints:@[
            [b.widthAnchor constraintEqualToConstant:44], [b.heightAnchor constraintEqualToConstant:44],
            [b.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:16],
            [b.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        ]];
        self.floatBack = b;
    }
    [self.floatBack setImage:[model imageForState:UIControlStateNormal] forState:UIControlStateNormal];
    self.floatBack.tintColor = model.tintColor;
    self.floatBack.backgroundColor = model.backgroundColor;
    self.floatBack.layer.borderColor = (t.design == CLDDesignNothing ? t.hairline
                                      : t.design == CLDDesignGlass ? [UIColor colorWithWhite:1 alpha:0.24]
                                      : [t.accentBright colorWithAlphaComponent:0.28]).CGColor;
    self.floatBack.hidden = NO;
    [self.view bringSubviewToFront:self.floatBack];
}

- (UIView *)m3PageHeader {
    CLDTheme *t = CLDTheme.shared;
    self.navigationItem.hidesBackButton = YES;
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 10;
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12;
    UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem];
    [back setImage:[UIImage systemImageNamed:@"arrow.left" withConfiguration:
                    [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    back.tintColor = t.textPrimary;
    back.backgroundColor = t.design == CLDDesignGlass ? [UIColor colorWithWhite:1 alpha:0.14] : t.surface;
    back.layer.cornerRadius = 22;
    back.accessibilityLabel = CLDL(@"Назад");
    [back.widthAnchor constraintEqualToConstant:44].active = YES;
    [back.heightAnchor constraintEqualToConstant:44].active = YES;
    [back addTarget:self action:@selector(donePage) forControlEvents:UIControlEventTouchUpInside];
    // Keep the back button pinned cleanly over scroll in EVERY design system so navigation is 100% consistent.
    [self pinBackLike:back];
    back.alpha = 0;
    back.userInteractionEnabled = NO;
    NSString *headerTitle = self.subpage.length ? self.subpage : ([self.page hasPrefix:@"fn:"] ? [self.page substringFromIndex:3] : [self tileNameFor:self.page]);
    if (t.design == CLDDesignNothing) {
        UIImage *dots = [CLDTheme dotMatrixText:[headerTitle uppercaseString] height:26 color:t.textPrimary];
        if (dots) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:dots];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.isAccessibilityElement = YES;
            iv.accessibilityLabel = headerTitle;
            iv.accessibilityTraits = UIAccessibilityTraitHeader;
            [iv.heightAnchor constraintEqualToConstant:26].active = YES;
            [row addArrangedSubview:back];
            [row addArrangedSubview:iv];
            [row addArrangedSubview:[UIView new]];
            [col addArrangedSubview:row];
            return col;
        }
    }
    UILabel *title = [UILabel new];
    title.text = headerTitle;
    title.font = [t displayFontOfSize:24 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    title.numberOfLines = 2;
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.72;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    [row addArrangedSubview:back];
    [row addArrangedSubview:title];
    [col addArrangedSubview:row];
    NSString *what = self.subpage ? [self tileNameFor:self.page] : [self tileStyleFor:self.page].lastObject;
    if (what.length && ![self.page hasPrefix:@"fn:"]) {
        UILabel *sub = [UILabel new];
        sub.text = [what substringToIndex:1].uppercaseString.length ? [[what substringToIndex:1].uppercaseString stringByAppendingString:[what substringFromIndex:1]] : what;
        sub.font = [t bodyFontOfSize:13.5 weight:UIFontWeightRegular];
        sub.textColor = t.textMuted;
        sub.numberOfLines = 0;
        UIView *pad = [UIView new];
        sub.translatesAutoresizingMaskIntoConstraints = NO;
        [pad addSubview:sub];
        [NSLayoutConstraint activateConstraints:@[
            [sub.leadingAnchor constraintEqualToAnchor:pad.leadingAnchor constant:8],
            [sub.trailingAnchor constraintEqualToAnchor:pad.trailingAnchor constant:-8],
            [sub.topAnchor constraintEqualToAnchor:pad.topAnchor],
            [sub.bottomAnchor constraintEqualToAnchor:pad.bottomAnchor],
        ]];
        [col addArrangedSubview:pad];
    }
    return col;
}

- (UIView *)pageHeader {
    return [self m3PageHeader];
}

- (UIView *)doneButton {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:17 weight:UIFontWeightSemibold];
    b.backgroundColor = [t.accentBright colorWithAlphaComponent:0.35];
    b.layer.cornerRadius = 26;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintEqualToConstant:52].active = YES;
    [b addTarget:self action:@selector(donePage) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)donePage {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.navigationController.viewControllers.count > 1) [self.navigationController popViewControllerAnimated:YES];
    else [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - a function's own page (2.1.6)

// 2.1.6 (owner: «меню мода — разделы — разделы для функций: у каждой функции свой раздел, если у неё есть хоть одна доп.
// настройка, и он подстроен под функцию»). A function with options keeps its switch in the section's list; a tap on the
// row opens the function's own page: its main switch as the page's largest element, then only its options.
static NSMutableDictionary<NSString *, NSString *> *gFnKeys;   // page → the function's switch key
- (CLDRowView *)fn:(CLDRowView *)row key:(NSString *)key options:(NSArray<CLDRowView *> *)opts {
    NSString *page = [@"fn:" stringByAppendingString:row.titleText ?: @""];
    if (!gFnKeys) gFnKeys = [NSMutableDictionary dictionary];
    if (key) gFnKeys[page] = key;
    [self addSection:page rows:opts];
    __weak typeof(self) ws = self;
    // 2.1.8 (owner: «убери переключатели у функций с доп. настройками, их ты включаешь при заходе в раздел»): in the list
    // such a function is a plain row with its state in the subtitle; the switch is the big one on its own page.
    NSString *state = key ? ([CLDSettings.shared storedBoolForKey:key] ? CLDL(@"включено") : CLDL(@"выключено")) : nil;
    NSString *sub = state ? (row.subtitleText.length ? [NSString stringWithFormat:@"%@ · %@", state, row.subtitleText] : state) : row.subtitleText;
    CLDRowView *link = [[CLDRowView alloc] initWithSymbol:row.symbolName ?: @"circle" title:row.titleText subtitle:sub trailing:CLDTrailingChevron];
    link.preview = row.preview;
    link.detail = row.detail;
    link.onInfo = row.onInfo;
    link.onTap = ^{ [ws openFunctionPage:page]; };
    return link;
}
- (void)openFunctionPage:(NSString *)page {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    CLDSettingsViewController *pg = [CLDSettingsViewController new];
    pg.page = page;
    pg.uiSnapshot = self.uiSnapshot;
    pg.contextAweme = self.contextAweme;
    [self pushSettingsVC:pg];
}
// The page's main switch: unified CLDBentoMasterToggleCard (CLDSealToggle, shadowPath, 4 themes, Reduce Motion, VoiceOver).
- (UIView *)mainSwitchFor:(NSString *)page {
    NSString *key = gFnKeys[page];
    if (!key) return nil;
    BOOL on = [CLDSettings.shared storedBoolForKey:key];
    BOOL keepDel = [key isEqualToString:@"feature.keepDeleted"];
    NSString *titleOn = keepDel ? CLDL(@"Сохранять удалённые") : CLDL(@"Включено");
    NSString *titleOff = keepDel ? CLDL(@"Сохранять удалённые") : CLDL(@"Выключено");
    CLDBentoMasterToggleCard *card = [[CLDBentoMasterToggleCard alloc] initWithTitleOn:titleOn
                                                                              titleOff:titleOff
                                                                              subtitle:nil
                                                                                    on:on];
    __weak typeof(self) ws = self;
    card.onToggle = ^(BOOL isOn) {
        if ([key isEqualToString:@"theme.newYear"]) {
            if (isOn && CLDTheme.shared.design != CLDDesignNewYear) {
                [CLDSettings.shared setInteger:CLDTheme.shared.design forKey:@"newYear.prevDesign"];
            }
            NSInteger prev = [CLDSettings.shared integerForKey:@"newYear.prevDesign"];
            if (prev < 0 || prev > 2) prev = 0;
            [CLDSettings.shared setBool:isOn forKey:@"theme.newYear"];
            [CLDSettings.shared setInteger:(isOn ? CLDDesignNewYear : prev) forKey:@"design.style"];
            [NSNotificationCenter.defaultCenter postNotificationName:CLDDesignDidChangeNotification object:nil];
            [NSNotificationCenter.defaultCenter postNotificationName:CLDNewYearDidChangeNotification object:nil];
            CLDNewYearRefreshGlobalOverlay();
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) me = ws;
                if (!me || !me.view.window) return;
                void (^refresh)(void) = ^{
                    for (UIViewController *vc in me.navigationController.viewControllers) {
                        if ([vc isKindOfClass:CLDSettingsViewController.class]) [(CLDSettingsViewController *)vc applyChrome];
                    }
                    [me rebuild];
                };
                if (UIAccessibilityIsReduceMotionEnabled()) refresh();
                else [UIView transitionWithView:me.view duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve animations:refresh completion:nil];
            });
            return;
        }
        [CLDSettings.shared setBool:isOn forKey:key];
        if ([key isEqualToString:@"feature.keepDeleted"]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [ws setNeedsRebuild];
            });
        }
    };
    return card;
}

- (CLDRowView *)linkRow:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)sub tap:(void(^)(void))tap {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:sub trailing:CLDTrailingChevron];
    r.onTap = tap;
    r.preview = [self previewForTitle:title];
    return r;
}

- (CLDRowView *)lazyPreview:(BOOL)needed make:(CLDRowView *(^)(void))make {
    if (needed) return make();
    return [[CLDRowView alloc] initWithSymbol:nil title:nil subtitle:nil trailing:CLDTrailingNone];
}
- (CLDRowView *)lazyTiles:(BOOL)needed title:(NSString *)title make:(CLDRowView *(^)(void))make {
    if (needed) return make();
    return [[CLDRowView alloc] initWithSymbol:@"circle" title:title subtitle:nil trailing:CLDTrailingNone];
}

- (void)rebuild {
    _builtGen = atomic_load_explicit(&gSettingsUIGen, memory_order_relaxed);
    CGPoint savedOffset = self.scroll.contentOffset;
    BOOL hasSavedOffset = _didAnimateEntrance && self.scroll.bounds.size.height > 10 && !self.search.isFirstResponder;
    // Crossfade the stack in place. (The old full-screen snapshot overlay got stuck
    // over the scroll view during rubber-band overscroll and blurred everything.)
    if (_animateRebuilds && self.stack.window && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView transitionWithView:self.stack duration:0.22
                           options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                        animations:nil completion:nil];
    }
    for (UIView *v in self.stack.arrangedSubviews) { [self.stack removeArrangedSubview:v]; [v removeFromSuperview]; }
    _searchCountLabel = nil;
    _searchEmptyView = nil;

    __weak typeof(self) ws = self;
    __unused CLDSettings *s = CLDSettings.shared;
    BOOL onHomeSearch = (!self.page && CLDFold(self.search.text ?: @"").length > 0);
    BOOL (^liveSub)(NSString *, NSString *) = ^BOOL(NSString *sec, NSString *sub) {
        return [self.page isEqualToString:sec] && [self.subpage isEqualToString:sub];
    };
    BOOL (^liveFn)(NSString *) = ^BOOL(NSString *title) {
        return [self.page isEqualToString:[@"fn:" stringByAppendingString:title]];
    };
    _tiles = [NSMutableArray array];
    [_pinRows removeAllObjects]; [_pinSections removeAllObjects];

    UIView *brand = self.page ? [self pageHeader] : nil;
    if (brand) [self.stack addArrangedSubview:brand];
    UIView *mainSwitch = [self.page hasPrefix:@"fn:"] ? [self mainSwitchFor:self.page] : nil;
    if (mainSwitch) [self.stack addArrangedSubview:mainSwitch];

    NSString *newer = CLDUpdateAvailable();
    if (newer) {
        [self addSection:CLDL(@"Обновление") rows:@[
            [self linkRow:@"arrow.down.circle" title:[NSString stringWithFormat:CLDL(@"Вышла версия %@"), newer]
                 subtitle:[NSString stringWithFormat:CLDL(@"у тебя %@ — нажми, чтобы открыть Meow Patcher"), CLDVersionString()]
                      tap:^{ [ws openPatcher]; }],
        ]];
    }

    // Это видео — download the video behind the menu, independent of TikTok's own
    // (possibly disabled) Share / Download buttons.
    id aweme = self.contextAweme;
    if (aweme) {
        double ms = CLDSponsorMarkStartTime();
        double ct = CLDSponsorCurrentTime();
        NSString *markTitle = ms >= 0
            ? [NSString stringWithFormat:CLDL(@"Завершить рекламу (%ld:%02ld → %ld:%02ld)"), (long)((NSInteger)ms / 60), (long)((NSInteger)ms % 60), (long)((NSInteger)ct / 60), (long)((NSInteger)ct % 60)]
            : [NSString stringWithFormat:CLDL(@"Отметить начало рекламы (%ld:%02ld)"), (long)((NSInteger)ct / 60), (long)((NSInteger)ct % 60)];
        NSString *markSub = ms >= 0
            ? CLDL(@"сохранит отрезок и отправит в облако")
            : CLDL(@"2 касания как в YouTube SponsorBlock");
        NSString *trackTitle = CLDMusicDisplayTitleFromAweme(aweme);
        id musicModel = CLDMusicModelFromAweme(aweme);
        NSString *musicSub = trackTitle.length ? trackTitle : CLDL(@"открыть трек из видео");
        [self addSection:CLDL(@"Это видео") rows:@[
            [self linkRow:@"film" title:CLDL(@"Скачать видео") subtitle:CLDL(@"без водяного знака") tap:^{
                [ws dismissViewControllerAnimated:YES completion:^{ [CLDDownloader.shared downloadVideoFromAweme:aweme]; }];
            }],
            [self linkRow:@"music.note" title:CLDL(@"Скачать аудио") subtitle:CLDL(@"звук из видео") tap:^{
                [ws dismissViewControllerAnimated:YES completion:^{ [CLDDownloader.shared downloadAudioFromAweme:aweme]; }];
            }],
            [self linkRow:@"music.note.list" title:CLDL(@"Сохранить в Яндекс Музыке") subtitle:musicSub tap:^{
                [ws dismissViewControllerAnimated:YES completion:^{ CLDMusicOpenInYandex(musicModel, nil, trackTitle, nil); }];
            }],
            [self linkRow:@"waveform" title:CLDL(@"Сохранить в Spotify") subtitle:musicSub tap:^{
                [ws dismissViewControllerAnimated:YES completion:^{ CLDMusicOpenInSpotify(musicModel, nil, trackTitle, nil); }];
            }],
            [self linkRow:(ms >= 0 ? @"flag.checkered" : @"flag.fill") title:markTitle subtitle:markSub tap:^{
                [ws tapLiveSponsorMarker];
            }],
            [self linkRow:@"slider.horizontal.3" title:CLDL(@"Указать рекламу вручную") subtitle:CLDSponsorLiveStatus() tap:^{
                [ws submitSponsorSegment];
            }],
        ]];
    }

    // Админ-панель — owner, or a holder of the developer badge (who may grant ordinary badges).
    // Read on every build, so it follows an account switch the next time the menu opens.
    BOOL isOwner = [CLDRegistry.shared isOwnerCurrent];
    BOOL isDev = !isOwner && [CLDRegistry.shared isDeveloperCurrent];
    CLDLog(@"settings: current account @%@ owner=%d developer=%d", [CLDRegistry.shared currentUsername] ?: @"?", isOwner, isDev);
    if (isOwner || isDev) {
        NSMutableArray *rows = [NSMutableArray array];
        NSDictionary *seen = CLDRegistry.shared.lastViewed;   // the last profile opened in TikTok
        if (seen[@"uid"]) {
            NSString *who = seen[@"name"] ? [@"@" stringByAppendingString:seen[@"name"]] : seen[@"uid"];
            [rows addObject:[self linkRow:@"person.crop.circle.badge.plus" title:[CLDL(@"Выдать: ") stringByAppendingString:who]
                                 subtitle:CLDL(@"последний открытый профиль") tap:^{ [ws ownerEditUID:seen[@"uid"] name:seen[@"name"]]; }]];
        }
        if (seen[@"uid"]) {
            BOOL rec = CLDSocialRec(seen[@"uid"]) != nil;
            NSString *who = seen[@"name"] ? [@"@" stringByAppendingString:seen[@"name"]] : seen[@"uid"];
            [rows addObject:[self linkRow:@"checkmark.seal" title:[NSString stringWithFormat:(rec ? CLDL(@"Убрать рекомендацию: %@") : CLDL(@"Рекомендовать: %@")), who]
                                 subtitle:CLDL(@"плашка «Рекомендуемый» у этого аккаунта") tap:^{ [ws ownerRecommend:seen[@"uid"] name:seen[@"name"]]; }]];
        }
        // 0.61 (owner: «самому себе её выдать не можешь»): the own account, not only the last opened one.
        NSString *me = [CLDRegistry.shared currentUID];
        if (me.length) {
            BOOL recMe = CLDSocialRec(me) != nil;
            [rows addObject:[self linkRow:@"person.crop.circle.badge.checkmark" title:recMe ? CLDL(@"Убрать рекомендацию у себя") : CLDL(@"Рекомендовать себя")
                                 subtitle:CLDL(@"плашка «Рекомендуемый» в твоём профиле") tap:^{ [ws ownerRecommend:me name:[CLDRegistry.shared currentUsername]]; }]];
        }
        [rows addObject:[self valueRow:@"checkmark.seal.fill" title:CLDL(@"Рекомендованные")
                                 value:[NSString stringWithFormat:@"%lu", (unsigned long)CLDSocialRecUIDs().count] tap:^{ [ws ownerShowRecs]; }]];
        [rows addObject:[self linkRow:@"number" title:CLDL(@"Выдать по UID") subtitle:CLDL(@"или открой профиль человека и вернись сюда")
                                  tap:^{ [ws ownerAskUID]; }]];
        [rows addObject:[self valueRow:@"person.2" title:CLDL(@"Выданные")
                                 value:[NSString stringWithFormat:@"%lu", (unsigned long)CLDRegistry.shared.allUIDs.count]
                                   tap:^{ [ws ownerShowGrantedPage:0]; }]];
        [rows addObject:[self linkRow:@"server.rack" title:CLDL(@"Сервер значков")
                             subtitle:(CLDRegistry.shared.serverURL.length ? CLDRegistry.shared.serverURL : CLDL(@"не задан — значки только локально"))
                                  tap:^{ [ws ownerAskServer]; }]];
        [rows addObject:[self linkRow:@"key" title:CLDL(@"Токен сервера")
                             subtitle:(CLDRegistry.shared.hasPublishToken
                                       ? [CLDL(@"автопубликация: ") stringByAppendingString:CLDRegistry.shared.publishStatus ?: CLDL(@"включена")]
                                       : CLDL(@"без него изменения видны только тебе"))
                                  tap:^{ [ws ownerAskToken]; }]];
        [rows addObject:[self linkRow:@"square.and.arrow.up" title:CLDL(@"Экспорт для всех") subtitle:CLDL(@"JSON общего списка в буфер")
                                  tap:^{ [ws ownerExport]; }]];
        [self addSection:(isOwner ? CLDL(@"Админ-панель") : CLDL(@"Админ-панель · developer")) rows:rows];
    }

    // Ник (0.45, owner: «у всех людей по умолчанию обычные цвета ника, можно выбрать свой
    // цвет; градиенты — только за бейджи»): visible to every meowtok user via me.json.
    // 2.1.5 (owner: «не надо отдельных разделов под одну функцию, например смена цвета ника»): «Цвет ника» is the
    // first row of «Мои бейджи», or a «Ник» group at the end of «Оформление» for someone with no badges.
    CLDRowView *nickRow = [CLDRegistry.shared currentUID]
        ? [self valueRow:@"paintpalette" title:CLDL(@"Цвет ника") value:[self myColorName] tap:^{ [ws pickMyColor]; }] : nil;

    // 2.1.21 (owner 24.11: «если к патчеру привязан телеграм + тик ток аккаунт, в твоём тик ток профиле есть кнопка
    // телеграма … в настройках мода эту кнопку можно скрыть для всех»): shown once this account signed in to Meow Patcher.
    CLDRowView *tgToggle = nil;   // 2.1.32 (owner: «скрытие привязки тг перенеси в приватность»): added to «Приватность» below
    NSString *patcherUID = [CLDSettings.shared objectForKey:@"patcher.accountUID"];
    if ([patcherUID isKindOfClass:NSString.class] && [patcherUID isEqualToString:[CLDRegistry.shared currentUID] ?: @""]) {
        tgToggle = [[CLDRowView alloc] initWithSymbol:@"paperplane" title:CLDL(@"Кнопка Telegram в профиле")
                                                         subtitle:CLDL(@"видят все; Telegram привязывается в Meow Patcher") trailing:CLDTrailingToggle];
        tgToggle.on = ![CLDSettings.shared boolForKey:@"tg.hidden"];
        __weak CLDRowView *wt = tgToggle;
        tgToggle.onToggle = ^(BOOL on) {
            CLDTelegramSetHidden(!on, ^(BOOL ok, NSString *msg) {
                if (ok) return;
                wt.on = !on;
                [CLDSheet showActionsFrom:ws title:CLDL(@"Не получилось") subtitle:msg actions:@[CLDL(@"Понятно")]
                                  symbols:@[@"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
            });
        };
    }

    // Мои значки — live preview + clean grouped customization for EVERY user (with or without badges!).
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *myDefs = me ? [CLDRegistry.shared badgeDefsForUID:me] : @[];
    NSDictionary *myFrame = me ? [CLDRegistry.shared frameInfoForUID:me] : nil;
    BOOL onBadgesPage = [self.page isEqualToString:CLDL(@"Мои бейджи")];
    if (onBadgesPage && me.length) {
        [self.stack addArrangedSubview:[self sectionLabel:CLDL(@"Предпросмотр")]];
        [self.stack addArrangedSubview:[self buildMyBadgesPreviewCard]];
    }
    if (myDefs.count || (onBadgesPage && me.length)) {
        NSMutableArray *nickRows = [NSMutableArray array];
        if (nickRow) { [nickRows addObject:nickRow]; nickRow = nil; }
        if (myDefs.count) {
            BOOL gradOn = CLDRegistry.shared.nickGradientOn;
            CLDRowView *gradToggle = [[CLDRowView alloc] initWithSymbol:@"wand.and.stars" title:CLDL(@"Градиент ника")
                                                               subtitle:CLDL(@"перелив цвета ника от бейджа") trailing:CLDTrailingToggle];
            gradToggle.on = gradOn;
            gradToggle.onToggle = ^(BOOL on) {
                [CLDRegistry.shared setNickGradientOn:on];
                CLDSocialPublishMe(@{@"grad": @(on)}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
                [ws setNeedsRebuild];
            };
            [nickRows addObject:gradToggle];
            if (gradOn) {
                [nickRows addObject:[self valueRow:@"paintbrush" title:CLDL(@"Стиль градиента") value:[self myGradientName] tap:^{ [ws pickMyGradient]; }]];
            }
            BOOL hasOwner = NO;
            for (CLDBadgeDef *d in myDefs) if ([d.bid isEqualToString:@"owner"] && !d.external) hasOwner = YES;
            if (hasOwner) {
                NSArray *og = CLDSocialMe(me)[@"ownerGrad"];
                NSString *ogSub = ([og isKindOfClass:NSArray.class] && og.count == 2 &&
                                   [og[0] isKindOfClass:NSString.class] && [og[1] isKindOfClass:NSString.class])
                    ? [NSString stringWithFormat:@"%@ → %@ · %@", og[0], og[1], CLDL(@"видят все")]
                    : CLDL(@"два своих цвета, видят все");
                [nickRows addObject:[self linkRow:@"crown" title:CLDL(@"Свои цвета градиента") subtitle:ogSub
                                              tap:^{ [ws editOwnerGradient]; }]];
            }
        }
        if (nickRows.count) {
            if (onBadgesPage) [self.stack addArrangedSubview:[self sectionLabel:CLDL(@"Ник и цвет")]];
            [self addSection:CLDL(@"Мои бейджи") rows:nickRows];
        }

        NSMutableArray *badgeRows = [NSMutableArray array];
        NSArray<NSDictionary *> *availFrames = me ? [CLDRegistry.shared availableFramesForUID:me] : @[];
        if (myFrame || availFrames.count) {
            NSString *fTitle = myFrame ? (myFrame[@"title"] ?: myFrame[@"frame"]) : CLDL(@"выключена");
            [badgeRows addObject:[self valueRow:@"sparkles" title:CLDL(@"Рамка") value:fTitle tap:^{ [ws pickMyFrame]; }]];
        }
        if (me && [CLDRegistry.shared canCreateOwnFrameForUID:me]) {
            NSDictionary *own = [CLDRegistry.shared ownFrameForUID:me];
            NSString *sub = own ? [NSString stringWithFormat:@"%@ · %@ → %@", own[@"title"] ?: CLDL(@"Своя рамка"), own[@"c1"] ?: @"", own[@"c2"] ?: @""]
                                : CLDL(@"создай свою рамку — видят все");
            [badgeRows addObject:[self linkRow:@"paintbrush.pointed.fill" title:CLDL(@"Моя рамка (конструктор)") subtitle:sub tap:^{ [ws openOwnFrameBuilder]; }]];
        }
        if (myDefs.count) {
            NSUInteger shown = 0;
            for (CLDBadgeDef *d in myDefs) if (![CLDRegistry.shared isBadgeHidden:d.bid]) shown++;
            BOOL hasCustom = NO;
            for (CLDBadgeDef *d in myDefs) if (d.custom && !d.external) hasCustom = YES;
            [badgeRows addObjectsFromArray:@[
                [self valueRow:@"star.circle" title:CLDL(@"Значки")
                         value:[NSString stringWithFormat:CLDL(@"%lu из %lu"), (unsigned long)shown, (unsigned long)myDefs.count]
                           tap:^{ [ws pickMyBadges]; }],
                [self linkRow:@"arrow.up.arrow.down" title:CLDL(@"Порядок значков") subtitle:CLDL(@"перетащи значки в нужном порядке — видят все")
                          tap:^{ [ws pickMyOrder]; }],
            ]];
            if (hasCustom) {
                [badgeRows addObject:[self linkRow:@"seal" title:CLDL(@"Свой бейдж") subtitle:CLDL(@"название, описание и картинка — видят все")
                                               tap:^{ [ws editMyCustom]; }]];
            }
        }
        if (onBadgesPage && me.length) {
            [badgeRows addObject:[self linkRow:@"key.fill" title:CLDL(@"Код для другого устройства")
                                      subtitle:CLDL(@"перенос прав на бейджи и цвет ника на другой iPhone")
                                           tap:^{ [ws showTransferCode]; }]];
        }
        if (badgeRows.count) {
            if (onBadgesPage) [self.stack addArrangedSubview:[self sectionLabel:CLDL(@"Рамка и значки")]];
            [self addSection:CLDL(@"Мои бейджи") rows:badgeRows];
        }
    }
    if (!myDefs.count && !self.page)
        [self addSection:CLDL(@"Мои бейджи") rows:@[[self linkRow:@"star.circle" title:CLDL(@"Цвет ника и значки")
                                                         subtitle:CLDL(@"цвет ника для всех и как получить значки") tap:^{ [ws openSection:CLDL(@"Мои бейджи") from:nil]; }]]];
    if (onBadgesPage) {   // the page only (the menu's tile stays one)
        NSSet *mine = [NSSet setWithArray:me ? [CLDRegistry.shared badgesForUID:me] : @[]];
        NSDictionary *how = @{
            @"owner": CLDL(@"Только у создателя MeowTok."),
            @"developer": CLDL(@"Выдаётся разработчикам MeowTok."),
            @"supporter": CLDL(@"За поддержку проекта. Вместе с ним рамка «Ангельское свечение»."),
            @"old": CLDL(@"Тем, кто с MeowTok с самых первых версий."),
            @"bughunter": CLDL(@"Найди баг и пришли его через «Отчёт для разработчика»."),
            @"helper": CLDL(@"За помощь в разработке мода."),
            @"idea": CLDL(@"Предложи идею: если её сделают в MeowTok, бейдж твой."),
            @"friend": CLDL(@"Выдаёт только m3owmeres."),
            @"sweet": CLDL(@"Выдаёт только m3owmeres."),
            @"zhyrny": CLDL(@"Шуточный, выдаёт только m3owmeres."),
        };
        NSMutableArray *get = [NSMutableArray array];
        for (NSString *bid in [CLDRegistry.shared catalogIDs]) {
            CLDBadgeDef *d = [CLDRegistry.shared badgeForID:bid];
            if (!d) continue;
            BOOL has = [mine containsObject:bid];
            NSString *sym = [d.symbol hasPrefix:@"cld:"] ? @"star.fill" : (d.symbol ?: @"star.fill");
            NSString *sub = has ? [CLDL(@"✓ уже есть · ") stringByAppendingString:how[bid] ?: d.desc ?: @""] : (how[bid] ?: d.desc ?: @"");
            [get addObject:[self linkRow:sym title:d.title subtitle:sub tap:^{ [CLDBadgeCard showBadges:@[d] startingAt:0]; }]];
        }
        if (get.count) {
            [self.stack addArrangedSubview:[self sectionLabel:myDefs.count ? CLDL(@"Получить") : CLDL(@"У тебя пока нет значков. Как их получить")]];
            [self addSection:CLDL(@"Мои бейджи") rows:get];
        }
    }

    // Оформление
    [self addSection:CLDL(@"Оформление") rows:@[
        [self groupRow:CLDL(@"Язык")],
        [self valueRow:@"globe" title:CLDL(@"Язык") value:[self languageName] tap:^{
            NSArray *codes = @[@"auto", @"en", @"ru", @"uk", @"be"];
            NSString *cur = [CLDSettings.shared objectForKey:@"app.language"];
            NSUInteger at = [cur isKindOfClass:NSString.class] ? [codes indexOfObject:cur] : NSNotFound;
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Язык") options:@[CLDL(@"Как в TikTok"), @"English", @"Русский", @"Українська", @"Беларуская"] swatches:nil
                             selected:at == NSNotFound ? 0 : (NSInteger)at onPick:^(NSInteger i) {
                typeof(self) meVC = ws;
                if (!meVC || i < 0 || i >= (NSInteger)codes.count) return;
                [CLDSettings.shared setObject:codes[(NSUInteger)i] forKey:@"app.language"];
                meVC.search.text = @"";
                meVC->_wasSearching = NO;
                if (meVC.page) meVC.page = CLDL(@"Оформление");
                meVC.title = meVC.page ? @"" : @"MeowTok";
                meVC.search.placeholder = CLDL(@"Поиск по настройкам");
                [meVC applyChrome];
                [meVC rebuild];
            }];
        }],
        [self groupRow:CLDL(@"Дизайн-система")],
        // 2.1.31 (owner: «у выбора дизайн-системы как в маргиТ: дизайн-системы, мелкие их превью, нажатием выбираешь»)
        [self lazyTiles:(([self.page isEqualToString:CLDL(@"Оформление")] && !self.subpage) || onHomeSearch)
                  title:CLDL(@"Дизайн-система") make:^{ return [self designTilesRow]; }],
        [self groupRow:CLDL(@"Новогодняя тема")],
        [self fn:[self toggleRow:@"snowflake" title:CLDL(@"Новогодняя тема")
                        subtitle:CLDL(@"снег, гирлянда, сугробы, зимняя палитра и эффекты") key:@"theme.newYear"]
             key:@"theme.newYear" options:@[
            [self lazyPreview:liveFn(CLDL(@"Новогодняя тема")) make:^{ return [self previewRow:CLDNewYearMakeLivePreviewView() height:138]; }],
            [self valueRow:@"paintpalette.fill" title:CLDL(@"Новогодняя палитра")
                     value:@[CLDL(@"Ёлка и золото"), CLDL(@"Морозная сказка"), CLDL(@"Рождественский бархат")][CLDNewYearPaletteIndex()]
                       tap:^{
                NSArray<UIColor *> *sw = @[
                    [CLDTheme colorFromHex:0xFFD670],
                    [CLDTheme colorFromHex:0x7DD3FC],
                    [CLDTheme colorFromHex:0xF43F5E],
                ];
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Новогодняя палитра")
                                  options:@[CLDL(@"Ёлка и золото"), CLDL(@"Морозная сказка"), CLDL(@"Рождественский бархат")]
                                 swatches:sw
                                 selected:CLDNewYearPaletteIndex()
                                   onPick:^(NSInteger i) {
                    [CLDSettings.shared setInteger:i forKey:@"newYear.palette"];
                    [NSNotificationCenter.defaultCenter postNotificationName:CLDDesignDidChangeNotification object:nil];
                    [NSNotificationCenter.defaultCenter postNotificationName:CLDNewYearDidChangeNotification object:nil];
                    CLDNewYearRefreshGlobalOverlay();
                    for (UIViewController *vc in ws.navigationController.viewControllers) {
                        if ([vc isKindOfClass:CLDSettingsViewController.class]) [(CLDSettingsViewController *)vc applyChrome];
                    }
                    [ws rebuild];
                }];
            }],
            [self toggleRow:@"cloud.snow.fill" title:CLDL(@"Снегопад")
                   subtitle:CLDL(@"3-слойный плавный GPU-снегопад по всему TikTok") key:@"newYear.snow"],
            [self valueRow:@"wind.snow" title:CLDL(@"Интенсивность снега")
                     value:@[CLDL(@"Лёгкий"), CLDL(@"Средний"), CLDL(@"Метель")][CLDNewYearSnowDensity()]
                       tap:^{
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Интенсивность снега")
                                  options:@[CLDL(@"Лёгкий"), CLDL(@"Средний"), CLDL(@"Метель")]
                                 swatches:nil
                                 selected:CLDNewYearSnowDensity()
                                   onPick:^(NSInteger i) {
                    [CLDSettings.shared setInteger:i forKey:@"newYear.snowDensity"];
                    [NSNotificationCenter.defaultCenter postNotificationName:CLDNewYearDidChangeNotification object:nil];
                    CLDNewYearRefreshGlobalOverlay();
                    [ws rebuild];
                }];
            }],
            [self toggleRow:@"sparkles" title:CLDL(@"Мерцающая гирлянда")
                   subtitle:CLDL(@"разноцветные лампочки на проводе сверху экрана") key:@"newYear.garland"],
            [self toggleRow:@"mountain.2.fill" title:CLDL(@"Сугробы и иней на UI")
                   subtitle:CLDL(@"снежные шапки на карточках, шторках и таббаре") key:@"newYear.frost"],
            [self toggleRow:@"wand.and.stars" title:CLDL(@"Новогодние эффекты")
                   subtitle:CLDL(@"взрыв снежинок при лайке, звезда на ползунке и новогодний запуск") key:@"newYear.fx"],
        ]],
        [self groupRow:CLDL(@"Акцент")],
        [self lazyPreview:liveSub(CLDL(@"Оформление"), CLDL(@"Акцент")) make:^{ return [self accentPreviewRow]; }],
        [self lazyTiles:(liveSub(CLDL(@"Оформление"), CLDL(@"Акцент")) || onHomeSearch)
                  title:CLDL(@"Акцент") make:^{ return [self accentTilesRow]; }],   // 2.1.26: the colours right in the list (the reference's palette)
        [self valueRow:@"dial.medium" title:CLDL(@"Насыщенность") value:[NSString stringWithFormat:@"%ld%%", (long)lround([CLDTheme accentSaturation] * 100)] tap:^{
            [CLDSheet showSliderFrom:ws title:CLDL(@"Насыщенность акцента") min:0 max:200 step:10 value:[CLDTheme accentSaturation] * 100
                              format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f%%", v]; }
                            onChange:^(float v) {
                [CLDSettings.shared setObject:@(v / 100.0) forKey:@"accent.saturation"];
                [ws applyChrome]; [ws setNeedsRebuild];
            }];
        }],
        // 2.1.19 (owner: «если вырублен акцент к лайку — то и к этой анимации он должен быть вырублен»)
        [self toggleRow:@"heart" title:CLDL(@"Лайк в цвет акцента") subtitle:CLDL(@"кнопка лайка и его анимации в тонах акцента") key:@"like.accent"],
        // 2.1.19 (owner: «верни переключатель «цвет акцента на все фоны»»)
        [self toggleRow:@"square.on.square" title:CLDL(@"Цвет акцента на все фоны")
               subtitle:CLDL(@"фоны, плашки, кнопки и чипы TikTok в тонах акцента") key:@"feature.accentSurfaces"],
        [self fn:[self toggleRow:@"pawprint.fill" title:CLDL(@"Логотип у выреза / Dynamic Island")
                        subtitle:([CLDSettings.shared integerForKey:@"ui.notchLogoMode"] == 1
                                  ? CLDL(@"под вырезом: всегда виден на экране, автоскрытие над заголовками")
                                  : CLDL(@"за вырезом: не перекрывает часы и UI, виден на скриншотах"))
                             key:@"ui.notchLogo"]
             key:@"ui.notchLogo" options:@[
            [self groupRow:CLDL(@"Расположение")],
            ({
                CLDRowView *mr = [[CLDRowView alloc] initWithSymbol:@"rectangle.topthird.inset.filled"
                                                              title:CLDL(@"Режим отображения")
                                                           subtitle:CLDL(@"За вырезом — внутри Dynamic Island / Notch; Под вырезом — виден на экране с учётом Safe Area")
                                                           trailing:CLDTrailingNone];
                NSInteger curMode = MAX(0, MIN(1, [CLDSettings.shared integerForKey:@"ui.notchLogoMode"]));
                CLDSegments *seg = [[CLDSegments alloc] initWithLabels:@[CLDL(@"За вырезом"), CLDL(@"Под вырезом")] chosen:curMode];
                seg.onPick = ^(NSInteger i) {
                    [CLDSettings.shared setInteger:i forKey:@"ui.notchLogoMode"];
                    [ws setNeedsRebuild];
                };
                mr.below = seg;
                mr;
            }),
        ]],
        [self groupRow:CLDL(@"Вид")],
        [self lazyPreview:liveSub(CLDL(@"Оформление"), CLDL(@"Вид")) make:^{ return [self phonePreviewRow]; }],
        [self toggleRow:@"dock.rectangle" title:CLDL(@"Новый таббар")
               subtitle:CLDL(@"капсула Material 3, вкладка раскрывается с подписью · после перезапуска") key:@"feature.m3TabBar"],
        [self valueRow:@"plus.app" title:CLDL(@"Кнопка «+»") value:[self plusModeName] tap:^{
            NSMutableArray *pics = [NSMutableArray array];
            for (NSInteger m = 0; m < 4; m++) [pics addObject:[ws plusPreviewImage:m]];
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Кнопка «+»") options:[ws plusModeNames] images:pics
                             selected:[CLDSettings.shared integerForKey:@"tabbar.plus"] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"tabbar.plus"];
                [ws rebuild];
            }];
        }],
        // 2.1.10 (owner: «переливающийся градиент ников» and «частицы по бейджам»): how everyone else's nicknames look here.
    ]];

    // 2.1.32 (owner: «расположи разделы и функции грамотно, в маргиТ подсмотри»): the reference's categories — Оформление,
    // Профиль, Лента и видео, Чаты, Приватность, Огонёк, Смифно; small groups stay inside them, big ones are subsections.
    [self addSection:CLDL(@"Профиль") rows:@[
        [self groupRow:CLDL(@"Вид профиля")],
        // 2.1.10 (owner, photo 2): plates under the counters and the bio, capsule buttons, the avatar's side.
        [self fn:[self toggleRow:@"person.crop.rectangle" title:CLDL(@"Новый вид профиля")
                        subtitle:CLDL(@"плашки, кнопки-капсулы, сторона аватарки") key:@"feature.m3Profile"]
             key:@"feature.m3Profile" options:@[
            [self groupRow:CLDL(@"Аватарка")],
            [self valueRow:@"rectangle.lefthalf.inset.filled" title:CLDL(@"Сторона аватарки") value:[self nameIn:[self avatarSideNames] at:[self avatarSide]] tap:^{
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Сторона аватарки") options:[ws avatarSideNames] swatches:nil
                                 selected:[ws avatarSide] onPick:^(NSInteger i) {
                    [CLDSettings.shared setInteger:i forKey:@"profile.avatarSide"];
                    [ws rebuild];
                }];
            }],
        ]],
    ]];

    // Лента и видео
    BOOL onFeedHome = [self.page isEqualToString:CLDL(@"Лента и видео")] && !self.subpage;
    if (onFeedHome) {
        CLDBentoFeedHeroCard *feedHero = [[CLDBentoFeedHeroCard alloc]
            initWithAmbient:[s storedBoolForKey:@"video.ambient"]
                    hideAds:[s storedBoolForKey:kFlagHideAds]
               sponsorBlock:[s storedBoolForKey:@"sponsor.skip"]
                  downloads:[s storedBoolForKey:kFlagDownloads]];
        [self.stack addArrangedSubview:feedHero];
        [self.stack setCustomSpacing:14 afterView:feedHero];

        // Expressive inline «Анимация листания» segmented control + interactive 3D preview link + 2-column Bento quick toggles
        UIView *animHeader = [UIView new];
        animHeader.translatesAutoresizingMaskIntoConstraints = NO;
        UIView *animLabel = [self groupLabel:CLDL(@"Анимация листания")];
        animLabel.translatesAutoresizingMaskIntoConstraints = NO;
        UIButton *previewBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        previewBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [previewBtn setTitle:CLDL(@"3D-превью ›") forState:UIControlStateNormal];
        previewBtn.titleLabel.font = [CLDTheme.shared displayFontOfSize:12.5 weight:UIFontWeightBold];
        [previewBtn setTitleColor:(CLDTheme.shared.design == CLDDesignNothing ? CLDTheme.shared.textPrimary : CLDTheme.shared.accentBright) forState:UIControlStateNormal];
        [animHeader addSubview:animLabel];
        [animHeader addSubview:previewBtn];
        [NSLayoutConstraint activateConstraints:@[
            [animLabel.leadingAnchor constraintEqualToAnchor:animHeader.leadingAnchor],
            [animLabel.topAnchor constraintEqualToAnchor:animHeader.topAnchor],
            [animLabel.bottomAnchor constraintEqualToAnchor:animHeader.bottomAnchor],
            [previewBtn.trailingAnchor constraintEqualToAnchor:animHeader.trailingAnchor constant:-4],
            [previewBtn.centerYAnchor constraintEqualToAnchor:animLabel.centerYAnchor],
            [animLabel.trailingAnchor constraintLessThanOrEqualToAnchor:previewBtn.leadingAnchor constant:-8],
        ]];
        [self.stack addArrangedSubview:animHeader];
        [self.stack setCustomSpacing:8 afterView:animHeader];

        NSInteger curAnim = [s storedIntegerForKey:@"feed.scrollAnim"];
        if (curAnim < 0 || curAnim > 2) curAnim = 0;
        CLDSegments *animSeg = [[CLDSegments alloc] initWithLabels:@[CLDL(@"Обычная"), CLDL(@"Стопка"), CLDL(@"Куб")] chosen:curAnim];
        animSeg.translatesAutoresizingMaskIntoConstraints = NO;
        [animSeg.heightAnchor constraintEqualToConstant:44].active = YES;
        animSeg.onPick = ^(NSInteger i) {
            [CLDSettings.shared setInteger:i forKey:@"feed.scrollAnim"];
        };
        [previewBtn addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CLDShowScrollAnimPicker(ws, [CLDSettings.shared storedIntegerForKey:@"feed.scrollAnim"], ^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"feed.scrollAnim"];
                [ws setNeedsRebuild];
            });
        }] forControlEvents:UIControlEventTouchUpInside];
        [self.stack addArrangedSubview:animSeg];
        [self.stack setCustomSpacing:12 afterView:animSeg];

        __weak CLDBentoFeedHeroCard *wHero = feedHero;
        BOOL hideAdsOn = [s storedBoolForKey:kFlagHideAds];
        CLDBentoToggleTile *adsTile = [[CLDBentoToggleTile alloc] initWithTitle:CLDL(@"Без рекламы")
                                                                       subtitle:(hideAdsOn ? CLDL(@"Скрыта в ленте") : CLDL(@"Выключено"))
                                                                watermarkSymbol:@"nosign"
                                                                             on:hideAdsOn
                                                                     konataWave:NO
                                                                compactTrailing:YES];
        __weak CLDBentoToggleTile *wAds = adsTile;
        adsTile.onToggle = ^(BOOL on) {
            [CLDSettings.shared setBool:on forKey:kFlagHideAds];
            [wAds updateSubtitle:(on ? CLDL(@"Скрыта в ленте") : CLDL(@"Выключено"))];
            CLDSettings *cs = CLDSettings.shared;
            [wHero updateAmbient:[cs storedBoolForKey:@"video.ambient"] hideAds:on sponsorBlock:[cs storedBoolForKey:@"sponsor.skip"] downloads:[cs storedBoolForKey:kFlagDownloads]];
        };

        BOOL antiHDROn = [s storedBoolForKey:@"video.antiHDR"];
        CLDBentoToggleTile *hdrTile = [[CLDBentoToggleTile alloc] initWithTitle:CLDL(@"Анти-HDR")
                                                                       subtitle:(antiHDROn ? CLDL(@"Без вспышки") : CLDL(@"Выключено"))
                                                                watermarkSymbol:@"sun.max.fill"
                                                                             on:antiHDROn
                                                                     konataWave:NO
                                                                compactTrailing:YES];
        __weak CLDBentoToggleTile *wHdr = hdrTile;
        hdrTile.onToggle = ^(BOOL on) {
            [CLDSettings.shared setBool:on forKey:@"video.antiHDR"];
            [wHdr updateSubtitle:(on ? CLDL(@"Без вспышки") : CLDL(@"Выключено"))];
        };

        UIStackView *feedSplit = [[UIStackView alloc] initWithArrangedSubviews:@[adsTile, hdrTile]];
        feedSplit.axis = UILayoutConstraintAxisHorizontal;
        feedSplit.distribution = UIStackViewDistributionFillEqually;
        feedSplit.spacing = 10;
        [self.stack addArrangedSubview:feedSplit];
        [self.stack setCustomSpacing:18 afterView:feedSplit];
    }
    BOOL onSponsor = liveFn(CLDL(@"SponsorBlock"));
    double sbMark = onSponsor ? CLDSponsorMarkStartTime() : -1;
    double sbCur  = onSponsor ? CLDSponsorCurrentTime() : 0;
    NSMutableArray<CLDRowView *> *feedRows = [NSMutableArray arrayWithArray:@[
        [self groupRow:CLDL(@"Видео")],
        [self lazyPreview:liveSub(CLDL(@"Лента и видео"), CLDL(@"Видео")) make:^{ return [self phonePreviewRow]; }],
        // 2.1.19 (owner: «в настройках скачивания видео без водяного знака можно выбрать битрейт, фпс, разрешение»).
        [self fn:[self toggleRow:@"arrow.down.circle" title:CLDL(@"Загрузки") subtitle:CLDL(@"Поделиться → Скачать: видео или аудио") key:kFlagDownloads]
             key:kFlagDownloads options:@[
            [self groupRow:CLDL(@"Качество видео")],
            // 2.1.24 (owner: «например, битрейт выбор прямо без отдельного окна»): chosen right in the list
            [self choiceRow:@"rectangle.expand.vertical" title:CLDL(@"Разрешение") key:@"download.res" labels:@[CLDL(@"Макс."), @"1080p", @"720p", @"540p"]],
            [self choiceRow:@"speedometer" title:CLDL(@"Частота кадров") key:@"download.fps" labels:@[CLDL(@"Как в видео"), @"60", @"30"]],
            [self choiceRow:@"gauge.with.dots.needle.50percent" title:CLDL(@"Битрейт") key:@"download.bitrate" labels:@[CLDL(@"Макс."), CLDL(@"Средний"), CLDL(@"Экономный")]],
        ]],
        [self toggleRow:@"rays" title:CLDL(@"Ambient-режим") subtitle:CLDL(@"чёрные поля вокруг видео светятся его цветами, как в YouTube") key:@"video.ambient"],
    ]];
    if (!onFeedHome) {
        // On Feed Home these live in the top Bento quick-toggle grid; keep rows here for Home Search & Pinning!
        [feedRows addObject:[self toggleRow:@"nosign" title:CLDL(@"Без рекламы") subtitle:CLDL(@"рекламные ролики не попадают в ленту") key:kFlagHideAds]];
        [feedRows addObject:[self toggleRow:@"sun.max.trianglebadge.exclamationmark" title:CLDL(@"Анти-HDR") subtitle:CLDL(@"HDR-видео как обычные, без слепящей яркости") key:@"video.antiHDR"]];
    }
    [feedRows addObjectsFromArray:@[
        [self fn:[self toggleRow:@"forward.end.alt" title:CLDL(@"SponsorBlock") subtitle:CLDL(@"YouTube SponsorBlock для TikTok: облако, 8 категорий, речь") key:@"sponsor.skip"]
             key:@"sponsor.skip" options:@[
            [self groupRow:CLDL(@"Предпросмотр и режим")],
            [self lazyPreview:onSponsor make:^{ return [self sponsorPreviewRow]; }],
            [self choiceRow:@"bolt.fill" title:CLDL(@"Режим работы") key:@"sponsor.mode" labels:@[CLDL(@"Автопропуск"), CLDL(@"Кнопка «Пропустить»")]],
            [self toggleRow:@"rectangle.split.3x1" title:CLDL(@"Жёлтые маркеры")
                   subtitle:CLDL(@"показывает рекламные отрезки на шкале воспроизведения") key:@"sponsor.markers"],
            [self toggleRow:@"bell.badge" title:CLDL(@"Уведомления о пропуске")
                   subtitle:CLDL(@"плашка «Пропущено N с · Вернуться» после пропуска") key:@"sponsor.notify"],
            [self groupRow:CLDL(@"Категории рекламы")],
            [self valueRow:@"list.bullet.rectangle" title:CLDL(@"8 категорий") value:(onSponsor ? [self sponsorsSummary] : @"") tap:^{ [ws pickSponsors]; }],
            [self linkRow:@"text.badge.plus" title:CLDL(@"Свои спонсоры") subtitle:CLDL(@"названия других рекламных вставок") tap:^{ [ws editSponsorWords]; }],
            [self groupRow:CLDL(@"Распознавание (RU / UK / EN)")],
            [self toggleRow:@"captions.bubble" title:CLDL(@"Распознавание субтитров")
                   subtitle:CLDL(@"анализирует доступные текстовые дорожки TikTok") key:@"sponsor.subtitles"],
            [self toggleRow:@"waveform" title:CLDL(@"Слушать речь")
                   subtitle:((!onSponsor || CLDSponsorSpeechPossible([self sponsorPhrases])) ? CLDL(@"офлайн-распознавание аудио видео (RU/UK/EN), без микрофона")
                                                                                            : CLDL(@"на этом телефоне нет офлайн-распознавания речи"))
                        key:@"sponsor.speech"],
            [self linkRow:@"text.quote" title:CLDL(@"Фразы для пропуска") subtitle:(onSponsor ? [self sponsorPhrasesSummary] : @"") tap:^{ [ws editSponsorPhrases]; }],
            [self valueRow:@"goforward" title:CLDL(@"Шаг пропуска по фразе") value:[NSString stringWithFormat:CLDL(@"%ld с"), (long)[self sponsorPhraseStep]] tap:^{
                NSArray<NSNumber *> *steps = @[@5, @10, @15, @20, @30];
                NSMutableArray *names = [NSMutableArray array];
                for (NSNumber *n in steps) [names addObject:[NSString stringWithFormat:CLDL(@"%ld с"), (long)n.integerValue]];
                NSUInteger sel = [steps indexOfObject:@([ws sponsorPhraseStep])];
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Шаг пропуска по фразе") options:names swatches:nil selected:sel == NSNotFound ? 2 : (NSInteger)sel onPick:^(NSInteger i) {
                    if (i < 0 || i >= (NSInteger)steps.count) return;
                    [CLDSettings.shared setInteger:steps[(NSUInteger)i].integerValue forKey:@"sponsor.phraseSkip"];
                    [ws setNeedsRebuild];
                }];
            }],
            [self groupRow:CLDL(@"Объединение и точность")],
            [self toggleRow:@"arrow.triangle.merge" title:CLDL(@"Объединение сегментов")
                   subtitle:CLDL(@"склеивает близкие рекламные вставки, не задевая контент") key:@"sponsor.merge"],
            [self valueRow:@"checkmark.shield" title:CLDL(@"Порог уверенности")
                     value:[NSString stringWithFormat:@"%ld%%", (long)([CLDSettings.shared integerForKey:@"sponsor.confidence"] >= 50 ? [CLDSettings.shared integerForKey:@"sponsor.confidence"] : 80)] tap:^{
                NSArray<NSNumber *> *vals = @[@70, @80, @85, @90];
                NSArray<NSString *> *names = @[CLDL(@"70% (агрессивно)"), CLDL(@"80% (рекомендуется)"), CLDL(@"85% (точный)"), CLDL(@"90% (строго)")];
                NSInteger cur = [CLDSettings.shared integerForKey:@"sponsor.confidence"];
                NSUInteger sel = [vals indexOfObject:@(cur >= 50 ? cur : 80)];
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Порог уверенности автопропуска") options:names swatches:nil selected:sel == NSNotFound ? 1 : (NSInteger)sel onPick:^(NSInteger i) {
                    if (i < 0 || i >= (NSInteger)vals.count) return;
                    [CLDSettings.shared setInteger:vals[(NSUInteger)i].integerValue forKey:@"sponsor.confidence"];
                    [ws setNeedsRebuild];
                }];
            }],
            [self valueRow:@"timer" title:CLDL(@"Макс. длина объединения")
                     value:[NSString stringWithFormat:CLDL(@"%ld с"), (long)([CLDSettings.shared integerForKey:@"sponsor.maxMergeSec"] >= 20 ? [CLDSettings.shared integerForKey:@"sponsor.maxMergeSec"] : 55)] tap:^{
                NSArray<NSNumber *> *vals = @[@35, @45, @55, @60];
                NSMutableArray *names = [NSMutableArray array];
                for (NSNumber *n in vals) [names addObject:[NSString stringWithFormat:CLDL(@"%ld с"), (long)n.integerValue]];
                NSInteger cur = [CLDSettings.shared integerForKey:@"sponsor.maxMergeSec"];
                NSUInteger sel = [vals indexOfObject:@(cur >= 20 ? cur : 55)];
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Макс. длина объединённого сегмента") options:names swatches:nil selected:sel == NSNotFound ? 2 : (NSInteger)sel onPick:^(NSInteger i) {
                    if (i < 0 || i >= (NSInteger)vals.count) return;
                    [CLDSettings.shared setInteger:vals[(NSUInteger)i].integerValue forKey:@"sponsor.maxMergeSec"];
                    [ws setNeedsRebuild];
                }];
            }],
            [self valueRow:@"arrow.left.and.right" title:CLDL(@"Макс. промежуток")
                     value:[NSString stringWithFormat:CLDL(@"%ld с"), (long)([CLDSettings.shared integerForKey:@"sponsor.maxGapSec"] >= 1 ? [CLDSettings.shared integerForKey:@"sponsor.maxGapSec"] : 2)] tap:^{
                NSArray<NSNumber *> *vals = @[@1, @2, @3, @4];
                NSMutableArray *names = [NSMutableArray array];
                for (NSNumber *n in vals) [names addObject:[NSString stringWithFormat:CLDL(@"%ld с"), (long)n.integerValue]];
                NSInteger cur = [CLDSettings.shared integerForKey:@"sponsor.maxGapSec"];
                NSUInteger sel = [vals indexOfObject:@(cur >= 1 ? cur : 2)];
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Макс. промежуток между сегментами") options:names swatches:nil selected:sel == NSNotFound ? 1 : (NSInteger)sel onPick:^(NSInteger i) {
                    if (i < 0 || i >= (NSInteger)vals.count) return;
                    [CLDSettings.shared setInteger:vals[(NSUInteger)i].integerValue forKey:@"sponsor.maxGapSec"];
                    [ws setNeedsRebuild];
                }];
            }],
            [self groupRow:CLDL(@"Облако и самообучение")],
            [self toggleRow:@"icloud.fill" title:CLDL(@"Сервер Cloudflare Workers")
                   subtitle:CLDL(@"автоматически подгружает рекламу, отмеченную пользователями") key:@"sponsor.cloudSync"],
            [self toggleRow:@"brain.head.profile" title:CLDL(@"Самообучение SponsorBlock")
                   subtitle:CLDL(@"запоминает звук и фразы отмеченной рекламы и скипает её в других видео") key:@"sponsor.autoLearn"],
            [self valueRow:@"sparkles.rectangle.stack" title:CLDL(@"Обученная база") value:(onSponsor ? CLDSponsorLearnedSummary() : @"") tap:^{
                CLDSponsorRefreshLearned(^(BOOL ok) {
                    [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeWarning];
                    [ws setNeedsRebuild];
                });
            }],
            [self linkRow:(sbMark >= 0 ? @"flag.checkered" : @"flag.fill")
                    title:(sbMark >= 0
                           ? [NSString stringWithFormat:CLDL(@"Завершить отрезок (%.0f → %.0f с)"), sbMark, sbCur]
                           : [NSString stringWithFormat:CLDL(@"Отметить начало рекламы (%.0f с)"), sbCur])
                 subtitle:(sbMark >= 0 ? CLDL(@"сохранит сегмент и обучит SponsorBlock") : CLDL(@"2 касания: начало → конец рекламы"))
                      tap:^{ [ws tapLiveSponsorMarker]; }],
            [self linkRow:@"slider.horizontal.3" title:CLDL(@"Указать секунды вручную")
                 subtitle:(onSponsor ? CLDSponsorLiveStatus() : @"") tap:^{ [ws submitSponsorSegment]; }],
            [self groupRow:CLDL(@"Статистика и кэш")],
            [self toggleRow:@"chart.line.uptrend.xyaxis" title:CLDL(@"Собирать статистику")
                   subtitle:CLDL(@"локальный учёт без дублей (SQLite)") key:@"sponsor.stats"],
            [self valueRow:@"chart.bar.fill" title:CLDL(@"Статистика") value:(onSponsor ? CLDSponsorStatsSummary() : @"") tap:^{
                [CLDSheet showActionsFrom:ws title:CLDL(@"Статистика SponsorBlock")
                                 subtitle:CLDSponsorDetailedStatsText()
                                  actions:@[CLDL(@"Сбросить статистику")] symbols:@[@"trash"] destructive:0 onPick:^(__unused NSInteger i) {
                    CLDSponsorResetStats();
                    [ws setNeedsRebuild];
                }];
            }],
            [self valueRow:@"internaldrive" title:CLDL(@"Локальный кэш сегментов")
                     value:(onSponsor ? [NSString stringWithFormat:CLDL(@"%ld зап."), (long)CLDSponsorCachedCount()] : @"") tap:^{
                [CLDSheet showActionsFrom:ws title:CLDL(@"Кэш TikTokBlock (SQLite)")
                                 subtitle:[NSString stringWithFormat:CLDL(@"База триггеров v2.0 (RU/UK/EN) · сохранено сегментов: %ld"), (long)CLDSponsorCachedCount()]
                                  actions:@[CLDL(@"Очистить локальный кэш")] symbols:@[@"trash"] destructive:0 onPick:^(__unused NSInteger i) {
                    CLDSponsorClearCache();
                    [ws setNeedsRebuild];
                }];
            }],
        ]],
        [self fn:[self toggleRow:@"clock.badge" title:CLDL(@"Дата и регион") subtitle:CLDL(@"у ника автора: «21 час 🇫🇮»") key:@"feature.videoMeta"]
             key:@"feature.videoMeta" options:@[
            // 2.1.1 (owner): the date itself, «дд.мм.гг», instead of «сколько назад».
            [self groupRow:CLDL(@"Формат даты")],
            [self valueRow:@"calendar.badge.clock" title:CLDL(@"Формат даты")
                     value:[CLDSettings.shared integerForKey:@"videoMeta.format"] == 1 ? CLDL(@"дд.мм.гг") : CLDL(@"сколько назад") tap:^{
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Формат даты") options:@[CLDL(@"Сколько назад · «21 час»"), CLDL(@"Дата · «21.11.26»")]
                                 swatches:nil selected:[CLDSettings.shared integerForKey:@"videoMeta.format"] == 1 ? 1 : 0 onPick:^(NSInteger i) {
                    [CLDSettings.shared setInteger:i forKey:@"videoMeta.format"];
                    [CLDSettings.shared setBool:YES forKey:@"feature.videoMeta"];
                    [ws rebuild];
                }];
            }],
        ]],
        [self toggleRow:@"calendar" title:CLDL(@"Точные даты") subtitle:CLDL(@"истории и репосты: «12 нояб., 14:35» вместо «2 дня назад»") key:@"feature.exactDates"],
        // 2.1.4 (owner's list 22.11).
        [self toggleRow:@"gauge.with.dots.needle.33percent" title:CLDL(@"Запоминать скорость") subtitle:CLDL(@"выбранная скорость остаётся на следующих видео") key:@"speed.remember"],
        [self toggleRow:@"waveform.path" title:CLDL(@"Вибрация в такт") subtitle:CLDL(@"телефон отбивает бит звука видео") key:@"vibe.beat"],
        [self toggleRow:@"info.circle" title:CLDL(@"Описание по ⓘ") subtitle:CLDL(@"описание видео скрыто, открывается по ⓘ") key:@"feature.descInfo"],
        // «Офлайн-видео» убран из меню (0.54): выбор теперь в самом экране TikTok «Видео офлайн»
        // (прокрути ниже вариантов TikTok — там карточка MeowTok).
        [self groupRow:CLDL(@"Лента")],
    ]];
    if (!onFeedHome) {
        // Inline segmented control + 3D preview button already live at the top of Feed Home; keep row for Search & Pinning.
        [feedRows addObject:[self valueRow:@"square.stack.3d.down.right" title:CLDL(@"Анимация листания")
                 value:[self nameIn:@[CLDL(@"обычная"), CLDL(@"стопка"), CLDL(@"куб")] at:[CLDSettings.shared storedIntegerForKey:@"feed.scrollAnim"]] tap:^{
            CLDShowScrollAnimPicker(ws, [CLDSettings.shared storedIntegerForKey:@"feed.scrollAnim"], ^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"feed.scrollAnim"];
                [ws setNeedsRebuild];
            });
        }]];
    }
    [feedRows addObjectsFromArray:@[
        [self toggleRow:@"dot.radiowaves.left.and.right" title:CLDL(@"Без LIVE") subtitle:CLDL(@"прямые эфиры не попадают в ленту") key:@"feature.hideLive"],
        [self toggleRow:@"sparkles" title:CLDL(@"Без ИИ-видео") subtitle:CLDL(@"созданные ИИ — по метке TikTok") key:@"feature.hideAI"],
        [self fn:[self toggleRow:@"number" title:CLDL(@"Фильтр хэштегов") subtitle:CLDL(@"видео с этими хэштегами не попадают в ленту") key:@"feature.hashtagFilter"]
             key:@"feature.hashtagFilter" options:@[
            [self groupRow:CLDL(@"Хэштеги")],
            [self valueRow:@"list.bullet" title:CLDL(@"Хэштеги") value:[self hashtagsSummary] tap:^{ [ws editHashtags]; }],
        ]],
        // 2.1.4 (owner: «чёрный список и фильтры»; «без повторов в ленте»).
        [self valueRow:@"person.crop.circle.badge.xmark" title:CLDL(@"Скрытые авторы") value:[self handlesSummary:@"feed.blockedAuthors"]
                   tap:^{ [ws editHandles:@"feed.blockedAuthors" title:CLDL(@"Скрытые авторы через пробел")]; }],
        [self toggleRow:@"square.stack" title:CLDL(@"Без подборок") subtitle:CLDL(@"видео из подборок не попадают в ленту") key:@"feed.hideMixes"],
    ]];
    [self addSection:CLDL(@"Лента и видео") rows:feedRows];
    id commentsBgVal = [CLDSettings.shared objectForKey:@"comments.bg"];
    BOOL hasCommentsBg = [commentsBgVal isKindOfClass:NSString.class] && [(NSString *)commentsBgVal length] > 0;
    CLDRowView *(^liveInboxToggle)(NSString *, NSString *, NSString *, NSString *) = ^(NSString *sym, NSString *ttl, NSString *sub, NSString *k) {
        CLDRowView *row = [ws toggleRow:sym title:ttl subtitle:sub key:k];
        void (^orig)(BOOL) = row.onToggle;
        row.onToggle = ^(BOOL on) {
            if (orig) orig(on);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [ws setNeedsRebuild];
            });
        };
        return row;
    };
    [self addSection:CLDL(@"Чаты") rows:@[
        [self groupRow:CLDL(@"Комментарии")],
        [self toggleRow:@"text.alignleft" title:CLDL(@"Полные комменты") subtitle:CLDL(@"комментарии сразу целиком, без «…ещё»") key:@"comments.expandAll"],
        [self valueRow:@"photo.on.rectangle.angled" title:CLDL(@"Фон комментариев")
                 value:hasCommentsBg ? CLDL(@"свой") : CLDL(@"нет") tap:^{ [ws pickCommentBackground]; }],
        [self toggleRow:@"face.smiling" title:CLDL(@"Круглые стикеры") subtitle:CLDL(@"стикеры и картинки в комментариях и чатах") key:@"stickers.round"],
        [self groupRow:CLDL(@"Входящие")],
        [self lazyPreview:liveSub(CLDL(@"Чаты"), CLDL(@"Входящие")) make:^{ return [self chatPreviewRow]; }],
        liveInboxToggle(@"heart.slash", CLDL(@"Без лайков"), CLDL(@"в «Активности» не видно лайков"), @"notices.hideLikes"),
        liveInboxToggle(@"text.bubble", CLDL(@"Без комментариев"), CLDL(@"в «Активности» не видно комментариев"), @"notices.hideComments"),
        liveInboxToggle(@"person.badge.plus", CLDL(@"Без подписчиков"), CLDL(@"в «Активности» не видно новых подписчиков"), @"notices.hideFollows"),
        liveInboxToggle(@"at", CLDL(@"Без упоминаний"), CLDL(@"в «Активности» не видно упоминаний"), @"notices.hideMentions"),
        liveInboxToggle(@"person.3", CLDL(@"Без групп"), CLDL(@"групповые чаты не показываются во «Входящих»"), @"inbox.hideGroups"),
        liveInboxToggle(@"clock", CLDL(@"Точное время сообщений"), CLDL(@"под каждым сообщением в чате время до секунды"), @"chat.exactTime"),
        [self linkRow:@"folder.badge.plus" title:CLDL(@"Новая папка чатов") subtitle:CLDL(@"чипом рядом с фильтрами «Входящих»")
                  tap:^{ CLDChatFolderCreate(ws); }],
        // 0.104 (owner): «Автопролистывание» removed for now (CLDFeedButtons.x, kAutoScrollRemoved).
    ]];
    [self addSection:CLDL(@"Лента и видео") rows:@[
        [self groupRow:CLDL(@"Обложки")],
        [self fn:[self toggleRow:@"rectangle.roundedtop" title:CLDL(@"Обложки") subtitle:CLDL(@"обложки видео в профилях и списках") key:@"feature.roundCovers"]
             key:@"feature.roundCovers" options:@[
            [self groupRow:CLDL(@"Скругление")],
            [self valueRow:@"square.dashed" title:CLDL(@"Скругление") value:[NSString stringWithFormat:@"%ld pt", (long)lround([self coverRadius])] tap:^{
                [CLDSheet showSliderFrom:ws title:CLDL(@"Скругление обложек") min:4 max:24 step:1 value:[ws coverRadius]
                                  format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f pt", v]; }
                                onChange:^(float v) {
                    [CLDSettings.shared setObject:@(v) forKey:@"covers.radius"];
                    [CLDSettings.shared setBool:YES forKey:@"feature.roundCovers"];
                    [ws rebuild];
                }];
            }],
        ]],
        [self groupRow:CLDL(@"Экран")],
        [self toggleRow:@"circle.lefthalf.filled" title:CLDL(@"Антивыгорание") subtitle:CLDL(@"сдвиг на пару точек и обратно каждые 20 с") key:kFlagOLED],
    ]];

    // Приватность (2.1.5: one section — the ghost first, then the passwords, data protection, unsent messages)
    BOOL lockSet = CLDLockIsSet();
    [self addSection:CLDL(@"Приватность") rows:@[
        [self fn:[self toggleRow:@"eye.slash" title:CLDL(@"Призрак") subtitle:CLDL(@"не видно: прочтение, просмотр истории и видео, заход в профиль, «печатает», «в сети»") key:@"feature.ghost"]
             key:@"feature.ghost" options:@[
            // 0.83 (owner: «режим призрака расширенней — выбирать, на что он действует»): each kind apart.
            [self groupRow:CLDL(@"Что скрыть")],
            [self valueRow:@"slider.horizontal.3" title:CLDL(@"Что скрыть") value:[self ghostSummary] tap:^{ [ws pickGhostKinds]; }],
        ]],
        [self valueRow:@"lock.fill" title:CLDL(@"Пароль на TikTok") value:lockSet ? CLDL(@"включён") : CLDL(@"нет") tap:^{ [ws editAppLock]; }],
        // 2.1.45 (owner): a chat's password is set from its long-press menu in «Входящие», no longer here
        [self toggleRow:@"hand.raised.fill" title:CLDL(@"Защита данных") subtitle:CLDL(@"TikTok не видит контакты, геопозицию и список приложений") key:@"privacy.protect"],
        [self fn:[self toggleRow:@"trash.slash" title:CLDL(@"Удалённые сообщения")
                        subtitle:[NSString stringWithFormat:CLDL(@"прозрачность %ld%% · %@"),
                                  (long)lroundf([self deletedAlpha] * 100.f),
                                  [self nameIn:[self deletedStyleNames] at:[CLDSettings.shared integerForKey:@"deleted.style"]]]
                             key:@"feature.keepDeleted"]
             key:@"feature.keepDeleted" options:@[
            [self groupRow:CLDL(@"Предпросмотр")],
            [self lazyPreview:liveFn(CLDL(@"Удалённые сообщения")) make:^{ return [self deletedPreviewRow]; }],
            [self groupRow:CLDL(@"Внешний вид")],
            [self valueRow:@"circle.lefthalf.filled" title:CLDL(@"Прозрачность")
                     value:[NSString stringWithFormat:@"%ld%%", (long)lroundf([self deletedAlpha] * 100.f)] tap:^{
                [CLDSheet showSliderFrom:ws title:CLDL(@"Прозрачность удалённых") min:25 max:100 step:5
                                   value:roundf([ws deletedAlpha] * 100.f)
                                  format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f%%", v]; }
                                onChange:^(float v) {
                    [CLDSettings.shared setObject:@(v / 100.f) forKey:@"deleted.alpha"];
                    [ws setNeedsRebuild];
                }];
            }],
            [self valueRow:@"paintbrush.pointed" title:CLDL(@"Стиль")
                     value:[self nameIn:[self deletedStyleNames] at:[CLDSettings.shared integerForKey:@"deleted.style"]] tap:^{
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Стиль удалённых сообщений") options:[ws deletedStyleNames] swatches:nil
                                 selected:[CLDSettings.shared integerForKey:@"deleted.style"] onPick:^(NSInteger i) {
                    [CLDSettings.shared setInteger:i forKey:@"deleted.style"];
                    [ws rebuild];
                }];
            }],
            [self valueRow:@"paintpalette" title:CLDL(@"Цвет выделения")
                     value:[self nameIn:[self deletedColorNames] at:[CLDSettings.shared integerForKey:@"deleted.color"]] tap:^{
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Цвет выделения") options:[ws deletedColorNames]
                                 swatches:[ws deletedColorSwatches]
                                 selected:[CLDSettings.shared integerForKey:@"deleted.color"] onPick:^(NSInteger i) {
                    [CLDSettings.shared setInteger:i forKey:@"deleted.color"];
                    [ws rebuild];
                }];
            }],
            [self groupRow:CLDL(@"Метка")],
            ({
                CLDRowView *br = [self toggleRow:@"tag.fill" title:CLDL(@"Метка «Удалено»")
                                        subtitle:CLDL(@"небольшая плашка у угла удалённого сообщения") key:@"deleted.badge"];
                void (^origToggle)(BOOL) = br.onToggle;
                br.onToggle = ^(BOOL on) {
                    if (origToggle) origToggle(on);
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        [ws rebuild];
                    });
                };
                br;
            }),
            [self valueRow:@"text.bubble" title:CLDL(@"Текст метки") value:[self deletedLabelText] tap:^{
                [ws pickDeletedLabelText];
            }],
            [self groupRow:CLDL(@"Сброс")],
            [self linkRow:@"arrow.counterclockwise" title:CLDL(@"Сбросить вид по умолчанию")
                 subtitle:CLDL(@"55% прозрачность · классический вид · красный") tap:^{
                [CLDSettings.shared setObject:@(0.55f) forKey:@"deleted.alpha"];
                [CLDSettings.shared setInteger:0 forKey:@"deleted.style"];
                [CLDSettings.shared setInteger:0 forKey:@"deleted.color"];
                [CLDSettings.shared setBool:YES forKey:@"deleted.badge"];
                [CLDSettings.shared setObject:@"" forKey:@"deleted.labelText"];
                [ws rebuild];
            }],
        ]],
    ]];
    if (tgToggle) [self addSection:CLDL(@"Приватность") rows:@[ [self groupRow:CLDL(@"Telegram")], tgToggle ]];

    if (nickRow) [self addSection:CLDL(@"Оформление") rows:@[ [self groupRow:CLDL(@"Ник")], nickRow ]];   // no badges: here

    // Анимация печати — 2.1.8 (owner: «анимация печати и скорость печати одна функция: нажимаешь «Анимация печати» и там
    // настраиваешь всё»): one row, its style and speed on its own page.
    [self addSection:CLDL(@"Оформление") rows:@[
        [self fn:[self linkRow:@"character.cursor.ibeam" title:CLDL(@"Анимация печати")
                      subtitle:[NSString stringWithFormat:@"%@ · %.2g×", [self nameIn:[self typingNames] at:[CLDSettings.shared integerForKey:@"typing.style"]], [self typingSpeed]] tap:nil]
             key:nil options:@[
        [self valueRow:@"character.cursor.ibeam" title:CLDL(@"Стиль") value:[self nameIn:[self typingNames] at:[CLDSettings.shared integerForKey:@"typing.style"]] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Анимация печати") options:[ws typingNames] swatches:nil
                             selected:[CLDSettings.shared integerForKey:@"typing.style"] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"typing.style"];
                [ws rebuild];
            }];
        }],
        [self valueRow:@"speedometer" title:CLDL(@"Скорость") value:[NSString stringWithFormat:@"%.2g×", [ws typingSpeed]] tap:^{
            [CLDSheet showSliderFrom:ws title:CLDL(@"Скорость анимации") min:0.5 max:2.0 step:0.25 value:[ws typingSpeed]
                              format:^NSString *(float v) { return [NSString stringWithFormat:@"%.2g×", v]; }
                            onChange:^(float v) { [CLDSettings.shared setObject:@(v) forKey:@"typing.speed"]; [ws rebuild]; }];
        }],
        // 2.1.9 (owner, video 3): the thick drop-like caret and the dust when text is deleted.
        [self valueRow:@"trash" title:CLDL(@"Удаление") value:[self nameIn:[self typingDeleteNames] at:[self typingDeleteMode]] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Удаление текста") options:[ws typingDeleteNames] swatches:nil
                             selected:[ws typingDeleteMode] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"typing.delete"];
                [ws rebuild];
            }];
        }],
        [self toggleRow:@"character.cursor.ibeam" title:CLDL(@"Толстая каретка") subtitle:CLDL(@"широкая, плавно перетекает при наборе и мягко мигает") key:@"typing.caret"],
        ]],
    ]];

    // Регион
    [self addSection:CLDL(@"Лента и видео") rows:@[
        [self groupRow:CLDL(@"Регион")],
        [self toggleRow:@"antenna.radiowaves.left.and.right" title:CLDL(@"Регион") subtitle:CLDL(@"регион TikTok, оператор и часовой пояс · после перезапуска") key:@"feature.regionSpoof"],
        [self valueRow:@"globe" title:CLDL(@"Страна") value:[self regionName] tap:^{
            NSMutableArray *names = [NSMutableArray array];
            for (int i = 0; i < CLDRegionCount(); i++) [names addObject:CLDRegionNameAt(i)];
            if (!names.count) return;
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Страна") options:names swatches:nil
                             selected:[CLDSettings.shared integerForKey:@"region.index"] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"region.index"];
                [ws rebuild];
            }];
        }],
    ]];

    // Огонёк (Streak 2, Expressive Bento Dashboard)
    CLDStreak *streak = CLDStreak.shared;
    if (CLDStreakClosed()) {
        if (!CLDFold(self.search.text ?: @"").length && !self.page) {
            if (!_tiles) _tiles = [NSMutableArray array];
            [_tiles addObject:CLDL(@"Огонёк")];
        }
    } else {
        BOOL onStreakPage = [self.page isEqualToString:CLDL(@"Огонёк")];
        if (onStreakPage) {
            [self.stack addArrangedSubview:[self buildStreakStatusCard]];
        }
        NSMutableArray *sRows = [NSMutableArray array];
        if (!onStreakPage) {
            [sRows addObjectsFromArray:@[
                [self groupRow:CLDL(@"Основное")],
                [self toggleRow:@"flame" title:CLDL(@"Автоогонёк") subtitle:CLDL(@"сразу, как огонёк ждёт твоё сообщение") key:@"feature.streak"],
                [self valueRow:@"person.2.wave.2" title:CLDL(@"Кому продлевать")
                         value:[NSString stringWithFormat:CLDL(@"%lu из %lu"), (unsigned long)streak.consentCount, (unsigned long)streak.liveUIDs.count]
                           tap:^{ [ws showStreakPeople]; }],
                [self valueRow:@"clock" title:CLDL(@"Время продления")
                         value:streak.anyTime ? CLDL(@"любое время") : [NSString stringWithFormat:@"%02ld:%02ld", (long)streak.scheduledHour, (long)streak.scheduledMinute] tap:^{
                    [CLDTimeWheel showFrom:ws done:^{ [ws rebuild]; }];
                }],
                [self groupRow:CLDL(@"Сообщение")],
                [self valueRow:@"face.smiling.inverse" title:CLDL(@"Что отправлять") value:[self streakContentName] tap:^{ [ws pickStreakContent]; }],
            ]];
        }
        if (streak.contentType != CLDStreakContentTypeSticker) {
            id rawStreakTxt = [CLDSettings.shared objectForKey:@"streak.text"];
            NSString *streakTxt = ([rawStreakTxt isKindOfClass:NSString.class] && [(NSString *)rawStreakTxt length]) ? rawStreakTxt : @"🔥";
            if (onStreakPage) [sRows addObject:[self groupRow:CLDL(@"Текст сообщения")]];
            [sRows addObject:[self valueRow:@"text.bubble" title:CLDL(@"Текст") value:streakTxt tap:^{
                [ws pickStreakText];
            }]];
        } else if (onStreakPage) {
            [sRows addObject:[self groupRow:CLDL(@"Стикер")]];
            [sRows addObject:[self valueRow:@"face.smiling.inverse" title:CLDL(@"Выбрать стикер") value:[self streakContentName] tap:^{
                [ws pickStreakContent];
            }]];
        }
        [sRows addObjectsFromArray:@[
            [self groupRow:CLDL(@"Проверка")],
            [self linkRow:@"paperplane.fill" title:CLDL(@"Тест отправки") subtitle:CLDL(@"Всем, с кем огонёк")
                      tap:^{ [CLDStreak.shared sendTestMessageFrom:ws]; }],
            [self valueRow:@"list.bullet.rectangle" title:CLDL(@"Журнал и логи")
                     value:[NSString stringWithFormat:@"%lu", (unsigned long)streak.journalLines.count]
                       tap:^{ [ws showStreakJournal]; }],
        ]];
        [self addSection:CLDL(@"Огонёк") rows:sRows];
    }

    // Аватар
    // 2.1.6: «Форма аватара» is a function with its own page (the shape, banners, the spin); the frame stays a row of
    // the section. The outline colour row is gone with the outline itself (removed in 2.1.4).
    [self addSection:CLDL(@"Профиль") rows:@[
        [self groupRow:CLDL(@"Аватар")],
        [self lazyPreview:[self.page isEqualToString:CLDL(@"Профиль")] make:^{ return [self avatarPreviewRow]; }],
        [self fn:[self toggleRow:@"person.crop.circle" title:CLDL(@"Форма аватара") subtitle:CLDL(@"у всех аватарок — только на этом устройстве") key:kFlagAvatarShape]
             key:kFlagAvatarShape options:@[
            [self groupRow:CLDL(@"Форма")],
            [self lazyTiles:(liveFn(CLDL(@"Форма аватара")) || onHomeSearch)
                      title:CLDL(@"Форма") make:^{ return [self shapeTilesRow]; }],
            [self toggleRow:@"photo.artframe" title:CLDL(@"Форма у баннеров") subtitle:CLDL(@"фон шапки профиля тоже в форме аватара") key:@"avatar.banners"],
            [self groupRow:CLDL(@"Вращение")],
            [self toggleRow:@"arrow.triangle.2.circlepath" title:CLDL(@"Вращение формы") subtitle:CLDL(@"крутится форма и кольцо истории, не сама картинка") key:@"avatar.spin"],
            [self valueRow:@"speedometer" title:CLDL(@"Скорость вращения") value:[NSString stringWithFormat:CLDL(@"%.0f с на оборот"), [self spinSeconds]] tap:^{
                [CLDSheet showSliderFrom:ws title:CLDL(@"Секунд на оборот") min:2 max:30 step:1 value:(float)[ws spinSeconds]
                                  format:^NSString *(float v) { return [NSString stringWithFormat:CLDL(@"%.0f с"), v]; }
                                onChange:^(float v) { [CLDSettings.shared setObject:@(v) forKey:@"avatar.spinSpeed"]; [ws rebuild]; }];
            }],
        ]],
        // 2.1.4 / 1.3.41 / 1.3.46: switch between multiple granted frames + personal custom frame builder (if access granted).
        ({
            NSString *meUID = [CLDRegistry.shared currentUID];
            NSDictionary *fi = meUID ? [CLDRegistry.shared frameInfoForUID:meUID] : nil;
            NSArray<NSDictionary *> *avail = meUID ? [CLDRegistry.shared availableFramesForUID:meUID] : @[];
            NSString *fTitle = [fi[@"title"] isKindOfClass:NSString.class] && [fi[@"title"] length] ? fi[@"title"] : nil;
            if (!fTitle.length && [fi[@"frame"] isKindOfClass:NSString.class] && ![(NSString *)fi[@"frame"] hasPrefix:@"_"]) {
                fTitle = fi[@"frame"];
            }
            NSString *val = fTitle.length ? fTitle : (fi ? CLDL(@"Своя рамка") : (avail.count ? CLDL(@"выключена") : CLDL(@"нет")));
            [self valueRow:@"sparkles" title:CLDL(@"Рамка") value:val tap:^{ [ws pickMyFrame]; }];
        }),
    ]];
    if ([CLDRegistry.shared currentUID] && [CLDRegistry.shared canCreateOwnFrameForUID:[CLDRegistry.shared currentUID]]) {
        NSDictionary *own = [CLDRegistry.shared ownFrameForUID:[CLDRegistry.shared currentUID]];
        NSString *sub = own ? [NSString stringWithFormat:@"%@ · %@ → %@", own[@"title"] ?: CLDL(@"Своя рамка"), own[@"c1"] ?: @"", own[@"c2"] ?: @""]
                            : CLDL(@"доступ открыт: выбери стиль, цвета и вращение");
        [self addSection:CLDL(@"Профиль") rows:@[
            [self linkRow:@"paintbrush.pointed.fill" title:CLDL(@"Моя рамка (конструктор)") subtitle:sub tap:^{ [ws openOwnFrameBuilder]; }],
        ]];
    }

    // Шрифт — выбор семейства/размера сам включает глобальный шрифт.
    BOOL onFontSub = liveSub(CLDL(@"Оформление"), CLDL(@"Шрифт"));
    [self addSection:CLDL(@"Оформление") rows:@[
        [self groupRow:CLDL(@"Шрифт")],
        [self fontToggleRow],
        [self lazyPreview:onFontSub make:^{ return [self fontPreviewRow]; }],
        [self lazyTiles:(onFontSub || onHomeSearch) title:CLDL(@"Семейство") make:^{ return [self fontTilesRow]; }],
        [self valueRow:@"textformat.size" title:CLDL(@"Размер") value:[NSString stringWithFormat:@"%ld%%", (long)[self fontScalePct]] tap:^{
            [CLDSheet showSliderFrom:ws title:CLDL(@"Размер шрифта") min:80 max:150 step:5 value:[ws fontScalePct]
                              format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f%%", v]; }
                            onChange:^(float v) {
                // Only save: a restart prompt presented from this closing sheet raced its
                // dismissal. The «Перезагрузить» row applies it.
                [CLDSettings.shared setInteger:lroundf(v) forKey:@"font.scalePct"];
                [CLDSettings.shared setBool:YES forKey:kFlagGlobalFont];
                [ws setNeedsRebuild];
            }];
        }],
        [self valueRow:@"face.smiling" title:CLDL(@"Шрифт эмодзи") value:[self emojiName] tap:^{ [ws pickEmojiFont]; }],
        [self linkRow:@"square.and.arrow.down" title:CLDL(@"Импорт шрифта") subtitle:CLDL(@".ttf / .otf из Файлов")
                  tap:^{ [ws importFont]; }],
        [self linkRow:@"arrow.clockwise" title:CLDL(@"Перезагрузить") subtitle:CLDL(@"закрыть TikTok, чтобы применить шрифт")
                  tap:^{ [ws relaunchApp]; }],
    ]];

    CLDRowView *pro = [self toggleRow:@"speedometer" title:CLDL(@"ProMotion · 120 Гц") subtitle:CLDL(@"принудительно 120 кадров в секунду · после перезапуска") key:@"fun.proMotion"];
    CLDRowView *dots = [self toggleRow:@"car.fill" title:CLDL(@"Против укачивания") subtitle:CLDL(@"точки по краям двигаются вместе с машиной, как на iPhone") key:@"fun.motionCues"];
    // 0.93 (owner: «скрытие интерфейса: Tako, разделы верхнего таббара, не ломая интерфейс; превью с анимацией»).
    BOOL onHideSub = liveSub(CLDL(@"Оформление"), CLDL(@"Скрытие интерфейса")) || onHomeSearch;
    CLDRowView *takoRow = [self toggleRow:@"sparkle.magnifyingglass" title:CLDL(@"Скрыть Tako") subtitle:CLDL(@"кнопка ИИ-помощника в ленте") key:@"hide.tako"];
    if (onHideSub) takoRow.preview = CLDTakoPreview();
    NSArray *hiddenTabs = [CLDSettings.shared objectForKey:@"hide.topTabs"];
    NSUInteger nHidden = [hiddenTabs isKindOfClass:NSArray.class] ? hiddenTabs.count : 0;
    CLDRowView *tabsRow = [self valueRow:@"rectangle.split.3x1" title:CLDL(@"Вкладки сверху")
                                   value:nHidden ? [NSString stringWithFormat:CLDL(@"скрыто %lu"), (unsigned long)nHidden] : CLDL(@"все")
                                     tap:^{ [ws showTopTabsPicker]; }];
    if (onHideSub) tabsRow.preview = CLDTopTabsPreview();
    CLDRowView *newTabs = [self toggleRow:@"capsule" title:CLDL(@"Новые вкладки сверху") subtitle:CLDL(@"вкладки ленты на капсуле с бегущей подсветкой") key:@"topTabs.new"];
    [self addSection:CLDL(@"Оформление") rows:@[ [self groupRow:CLDL(@"Скрытие интерфейса")], takoRow, tabsRow, newTabs ]];

    // 2.1.1 (owner): the «Анимации» section is gone; one switch is left — «Желейные кнопки» (in «Развлечения»).
    CLDRowView *fxPress = [self toggleRow:@"hand.tap" title:CLDL(@"Желейные кнопки") subtitle:CLDL(@"любая кнопка мягко пружинит, как желе") key:@"fx.press"];
    if (liveSub(CLDL(@"Оформление"), CLDL(@"Движение")) || onHomeSearch) fxPress.preview = CLDMotionFXPreview(0);

    NSArray *screamOften = @[CLDL(@"Редко, раз в 15–40 мин"), CLDL(@"Иногда, раз в 4–12 мин"), CLDL(@"Часто, раз в 1–2 мин")];
    NSInteger screamAt = MAX(0, MIN(2, [CLDSettings.shared integerForKey:@"screamer.often"]));
    CLDRowView *screamToggle = [self toggleRow:@"exclamationmark.triangle.fill" title:CLDL(@"Скримеры")
                                      subtitle:CLDL(@"в случайный момент на весь экран выскакивает коната с громким звуком") key:@"fun.screamer"];
    // 2.1.22 (owner: «там фотки скримера и аварийки убери»): no picture in the row.
    CLDRowView *screamRow = [self fn:screamToggle key:@"fun.screamer" options:@[
        [self groupRow:CLDL(@"Скримеры")],
        [self valueRow:@"clock" title:CLDL(@"Как часто") value:screamOften[(NSUInteger)screamAt] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Как часто") options:screamOften swatches:nil selected:screamAt onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"screamer.often"];
                [ws rebuild];
            }];
        }],
        [self linkRow:@"play.circle" title:CLDL(@"Показать сейчас") subtitle:CLDL(@"предпросмотр: так он и выскочит") tap:^{ CLDScreamerShowNow(); }],
        [self linkRow:@"photo" title:CLDL(@"Своя картинка") subtitle:CLDScreamerHasImage() ? CLDL(@"своя") : CLDL(@"коната")
                  tap:^{ CLDPickPhoto(ws, ^(UIImage *img) { if (img) CLDScreamerSaveImage(img); [ws rebuild]; }); }],
        [self linkRow:@"speaker.wave.3" title:CLDL(@"Свой звук") subtitle:CLDScreamerHasSound() ? CLDL(@"свой") : CLDL(@"звук конаты")
                  tap:^{ CLDScreamerPickSound(ws, ^(__unused NSString *st) { [ws rebuild]; }); }],
        [self linkRow:@"arrow.counterclockwise" title:CLDL(@"Вернуть конату") subtitle:CLDL(@"картинка и звук по умолчанию")
                  tap:^{ CLDScreamerReset(); [ws rebuild]; }],
    ]];

    // 2.1.22 (owner: «переименуй его в Смифно, убери смайлики; какого хуя антиукачивание в смехуятинке, моушен блюр тоже не
    // там должен быть, удалить репосты, анимация лайка, про моушен, желейные кнопки»): only the jokes stay in «Смифно»; the
    // motion settings go to «Оформление → Движение», deleting reposts to «Функции → Репосты».
    NSArray *swStyles = @[CLDL(@"Волна"), CLDL(@"Зигзаг"), CLDL(@"Пунктир"), CLDL(@"Прямая")];
    NSArray *swAmps   = @[CLDL(@"Низкая"), CLDL(@"Обычная"), CLDL(@"Высокая")];
    NSArray *swThicks = @[CLDL(@"Тонкая"), CLDL(@"Обычная"), CLDL(@"Толстая")];
    NSArray *swSpeeds = @[CLDL(@"Стоит"), CLDL(@"Медленная"), CLDL(@"Обычная"), CLDL(@"Быстрая")];
    NSArray *swKnobs  = @[CLDL(@"Полоска"), CLDL(@"Кружок"), CLDL(@"Скрыть")];
    NSInteger swStyle = [CLDSettings.shared integerForKey:@"seekWave.style"];
    NSInteger swAmp   = [CLDSettings.shared objectForKey:@"seekWave.amp"] ? [CLDSettings.shared integerForKey:@"seekWave.amp"] : 1;
    NSInteger swThick = [CLDSettings.shared objectForKey:@"seekWave.thick"] ? [CLDSettings.shared integerForKey:@"seekWave.thick"] : 1;
    NSInteger swSpeed = [CLDSettings.shared objectForKey:@"seekWave.speed"] ? [CLDSettings.shared integerForKey:@"seekWave.speed"] : 2;
    NSInteger swKnob  = [CLDSettings.shared integerForKey:@"seekWave.knob"];
    NSString *swColor = [CLDSettings.shared objectForKey:@"seekWave.color"];
    extern UIView *CLDSeekWavePreviewView(void);
    CLDRowView *seekWaveToggle = [self toggleRow:@"waveform.path" title:CLDL(@"Волнистая линия")
                                        subtitle:CLDL(@"стиль, высота, толщина, скорость, бегунок и цвет") key:@"feature.seekWave"];
    CLDRowView *seekWaveRow = [self fn:seekWaveToggle key:@"feature.seekWave" options:@[
        [self lazyPreview:liveFn(CLDL(@"Волнистая линия")) make:^{ return [self previewRow:CLDSeekWavePreviewView() height:74]; }],
        [self groupRow:CLDL(@"Волнистая линия")],
        [self valueRow:@"waveform.path" title:CLDL(@"Стиль линии") value:[self nameIn:swStyles at:swStyle] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Стиль линии") options:swStyles swatches:nil selected:swStyle onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"seekWave.style"];
                [ws rebuild];
            }];
        }],
        [self valueRow:@"arrow.up.and.down" title:CLDL(@"Высота волны") value:[self nameIn:swAmps at:swAmp] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Высота волны") options:swAmps swatches:nil selected:swAmp onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"seekWave.amp"];
                [ws rebuild];
            }];
        }],
        [self valueRow:@"lineweight" title:CLDL(@"Толщина") value:[self nameIn:swThicks at:swThick] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Толщина") options:swThicks swatches:nil selected:swThick onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"seekWave.thick"];
                [ws rebuild];
            }];
        }],
        [self valueRow:@"speedometer" title:CLDL(@"Скорость") value:[self nameIn:swSpeeds at:swSpeed] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Скорость") options:swSpeeds swatches:nil selected:swSpeed onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"seekWave.speed"];
                [ws rebuild];
            }];
        }],
        [self valueRow:@"circle.inset.filled" title:CLDL(@"Бегунок") value:[self nameIn:swKnobs at:swKnob] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Бегунок") options:swKnobs swatches:nil selected:swKnob onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"seekWave.knob"];
                [ws rebuild];
            }];
        }],
        [self valueRow:@"paintpalette.fill" title:CLDL(@"Цвет линии") value:([swColor isKindOfClass:NSString.class] && swColor.length) ? [@"#" stringByAppendingString:swColor] : CLDL(@"Как акцент") tap:^{
            [ws pickColorForKey:@"seekWave.color" title:CLDL(@"Цвет линии")];
        }],
        [self linkRow:@"arrow.counterclockwise" title:CLDL(@"Сбросить цвет") subtitle:CLDL(@"вернуть цвет акцента") tap:^{
            [CLDSettings.shared setObject:nil forKey:@"seekWave.color"];
            [ws rebuild];
        }],
    ]];

    [self addSection:CLDL(@"Оформление") rows:@[
        [self groupRow:CLDL(@"Движение")],
        seekWaveRow,
        [self toggleRow:@"speedometer" title:CLDL(@"Режим производительности") subtitle:CLDL(@"выключает тяжёлые эффекты, лёгкие анимации остаются") key:@"perf.mode"],
        fxPress,
        [self valueRow:@"heart.fill" title:CLDL(@"Анимация лайка") value:[self nameIn:@[CLDL(@"Печенье"), CLDL(@"Летит в кнопку")] at:[CLDSettings.shared integerForKey:@"like.anim"]] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Анимация лайка") options:@[CLDL(@"Печенье — сердце в кнопке становится печеньем"), CLDL(@"Летит в кнопку — двойной тап, сердце летит к лайку")] swatches:nil
                             selected:[CLDSettings.shared integerForKey:@"like.anim"] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"like.anim"];
                [ws rebuild];
            }];
        }],
        [self toggleRow:@"wind" title:CLDL(@"Моушен блюр") subtitle:CLDL(@"размытие в движении при быстрой прокрутке") key:@"fun.motionBlur"],
        pro, dots,
    ]];
    [self addSection:CLDL(@"Профиль") rows:@[
        [self groupRow:CLDL(@"Репосты")],
        [self linkRow:@"arrow.2.squarepath" title:CLDL(@"Удалить репосты") subtitle:CLDL(@"по очереди, с двойным подтверждением; можно остановить")
                  tap:^{ CLDDeleteAllReposts(ws); }],
    ]];
    [self addSection:CLDL(@"Приколы") rows:@[
        [self toggleRow:@"sparkles" title:CLDL(@"Невесомость") subtitle:CLDL(@"встряхни — интерфейс поплывёт, ещё раз — вернётся") key:@"fun.zeroG"],
        [self toggleRow:@"hare" title:CLDL(@"Конаты") subtitle:CLDL(@"прыгают по экрану, прячутся, когда печатаешь") key:@"feature.konata"],
        [self linkRow:@"slider.horizontal.3" title:CLDL(@"Настройки конат") subtitle:CLDL(@"сколько, где ходят, касания, размер, звук, картинка")
                  tap:^{ CLDKonataShowSettings(ws); }],
        [self toggleRow:@"tortoise" title:CLDL(@"Лаги") subtitle:CLDL(@"бешеные лаги, только в «Рекомендациях»") key:@"fun.lags"],
        screamRow,
    ]];

    [self addSection:CLDL(@"Разделы") rows:@[
        // 2.1.7 (owner: «добавь встроенный редактор A/B-флагов»): its own row (it was only inside «Дополнительно»).
        [self linkRow:@"flag.2.crossed" title:CLDL(@"Флаги TikTok") subtitle:CLDL(@"редактор A/B-флагов: скрытые функции TikTok") tap:^{ CLDShowFlagsEditor(ws); }],
        // 2.1.11 (owner: «убери из меню мода переключатели ссылок в Safari, сделай это просто рабочим всегда»): no row any
        // more; the links always work once iOS has the extension switched on (the one-time guide says how).
        [self linkRow:@"ellipsis.circle" title:CLDL(@"Дополнительно") subtitle:CLDL(@"логи для разработчика") tap:^{ [ws showMore]; }],
    ]];

    CLDRowView *exp = [self linkRow:@"square.and.arrow.up" title:CLDL(@"Экспорт") subtitle:CLDL(@"все настройки мода в файл JSON") tap:^{ [ws exportSettings]; }];
    exp.detail = CLDL(@"Сохраняет все настройки мода в файл meowtok-settings.json — его можно отправить себе или другу и загрузить через «Импорт настроек».");
    CLDRowView *imp = [self linkRow:@"square.and.arrow.down" title:CLDL(@"Импорт") subtitle:CLDL(@"загрузить из файла JSON") tap:^{ [ws importSettings]; }];
    imp.detail = CLDL(@"Загружает настройки из файла meowtok-settings.json. Текущие настройки с теми же названиями заменятся. Шрифт и таббар — после перезапуска.");
    // 0.66 (owner): the «Вышла meowtok X» pop-up can be switched off; the update row in this menu stays.
    CLDRowView *upd = [self toggleRow:@"bell.badge" title:CLDL(@"Об обновлениях") subtitle:CLDL(@"окно при выходе обновления; в меню строка остаётся всегда") key:@"update.notify"];
    [self addSection:CLDL(@"Настройки мода") rows:@[ upd, exp, imp ]];
    BOOL searching = !self.page && CLDFold(self.search.text ?: @"").length > 0;
    if (!self.page && !searching) {
        [self addTiles];
        UIView *pins = [self pinnedArea];
        if (pins) {
            [self.stack insertArrangedSubview:pins atIndex:0];
            [self.stack setCustomSpacing:12 afterView:pins];
        }
        UIView *hero = [self meowHeroBanner];
        [self.stack insertArrangedSubview:hero atIndex:0];
        [self.stack setCustomSpacing:12 afterView:hero];
    } else if (searching) {
        CLDTheme *t = CLDTheme.shared;
        UILabel *cnt = [UILabel new];
        cnt.accessibilityIdentifier = @"cld.settingsSearchCount";
        cnt.font = [t bodyFontOfSize:12.5 weight:UIFontWeightSemibold];
        cnt.textColor = t.textMuted;
        _searchCountLabel = cnt;
        [self.stack insertArrangedSubview:cnt atIndex:0];
        [self.stack setCustomSpacing:10 afterView:cnt];

        CLDBentoSearchEmptyView *empty = [[CLDBentoSearchEmptyView alloc] initWithOnReset:^{
            ws.search.text = @"";
            [ws.search resignFirstResponder];
            [ws searchChanged];
        }];
        empty.hidden = YES;
        _searchEmptyView = empty;
        [self.stack addArrangedSubview:empty];
    }
    if (!searching) [self.stack addArrangedSubview:[self signatureFooter]];
    [self applySearch];   // a rebuild while searching keeps the filter
    if (hasSavedOffset && !searching) {
        [self.view layoutIfNeeded];
        CGFloat minY = -self.scroll.adjustedContentInset.top;
        CGFloat maxY = MAX(minY, self.scroll.contentSize.height - self.scroll.bounds.size.height + self.scroll.adjustedContentInset.bottom);
        CGFloat targetY = MAX(minY, MIN(savedOffset.y, maxY));
        if (fabs(self.scroll.contentOffset.y - targetY) > 1.0) {
            self.scroll.contentOffset = CGPointMake(0, targetY);
        }
    }
}

- (UIView *)meowHeroBanner {
    CLDTheme *t = CLDTheme.shared;
    CLDSettings *s = CLDSettings.shared;
    BOOL ny = CLDNewYearEnabled();
    BOOL nothing = (t.design == CLDDesignNothing);
    BOOL glass = (t.design == CLDDesignGlass);
    UIView *card = [UIView new];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.layer.name = @"cld.heroBanner";
    card.backgroundColor = nothing
        ? t.surface
        : (glass ? [UIColor colorWithWhite:1 alpha:0.09] : [t.accentBright colorWithAlphaComponent:ny ? 0.18 : 0.14]);
    card.layer.cornerRadius = 24;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 1.2;
    card.layer.borderColor = (nothing
        ? t.hairline
        : (glass ? [UIColor colorWithWhite:1 alpha:0.22] : [t.accentBright colorWithAlphaComponent:ny ? 0.48 : 0.35])).CGColor;
    card.isAccessibilityElement = YES;
    card.accessibilityLabel = [NSString stringWithFormat:@"MeowTok v%@, TikTok %@, @m3owmeres", CLDVersionString(), CLD_TIKTOK_VERSION];
    card.accessibilityTraits = UIAccessibilityTraitButton;
    [card addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(catTap)]];
    [card.heightAnchor constraintEqualToConstant:104].active = YES;

    UIImage *rawLogo = [UIImage imageNamed:@"cld_logo"];
    UIImageView *logo = [[UIImageView alloc] initWithImage:(rawLogo ? (nothing ? rawLogo : CLDAccentLogo(rawLogo)) : nil)];
    logo.translatesAutoresizingMaskIntoConstraints = NO;
    logo.contentMode = UIViewContentModeScaleAspectFill;
    logo.clipsToBounds = YES;
    logo.layer.cornerRadius = 16;
    logo.layer.cornerCurve = kCACornerCurveContinuous;
    logo.layer.borderWidth = 1.5;
    logo.layer.borderColor = (nothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.65]).CGColor;
    [card addSubview:logo];

    if (ny) {
        UIImage *hatImg = CLDNewYearSantaHatImage(28);
        if (hatImg) {
            UIImageView *hat = [[UIImageView alloc] initWithImage:hatImg];
            hat.translatesAutoresizingMaskIntoConstraints = NO;
            hat.userInteractionEnabled = NO;
            hat.transform = CGAffineTransformMakeRotation(0.24);
            [card addSubview:hat];
            [NSLayoutConstraint activateConstraints:@[
                [hat.trailingAnchor constraintEqualToAnchor:logo.trailingAnchor constant:9],
                [hat.topAnchor constraintEqualToAnchor:logo.topAnchor constant:-10],
                [hat.widthAnchor constraintEqualToConstant:28],
                [hat.heightAnchor constraintEqualToConstant:28],
            ]];
        }
    }

    UIImageView *paw = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(ny ? @"snowflake" : @"pawprint.fill")
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold]]];
    paw.tintColor = nothing ? t.textPrimary : t.accentBright;
    paw.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *title = [UILabel new];
    title.text = ny ? @"❄️ MeowTok" : @"MeowTok";
    title.font = [t displayFontOfSize:21 weight:UIFontWeightHeavy];
    title.textColor = t.textPrimary;

    UIStackView *topRow = [[UIStackView alloc] initWithArrangedSubviews:@[title, paw]];
    topRow.axis = UILayoutConstraintAxisHorizontal;
    topRow.alignment = UIStackViewAlignmentCenter;
    topRow.spacing = 6;
    topRow.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *sub = [UILabel new];
    sub.text = [NSString stringWithFormat:@"@m3owmeres · TikTok %@", CLD_TIKTOK_VERSION];
    sub.font = [t bodyFontOfSize:12.5 weight:UIFontWeightMedium];
    sub.textColor = t.textMuted;
    sub.translatesAutoresizingMaskIntoConstraints = NO;

    // Live status summary line: active mod indicator + active style + quick count of enabled features
    NSUInteger activeCount = 0;
    for (NSString *fk in @[@"feature.downloads", @"feature.hideAds", @"sponsor.skip", @"feature.ghost",
                           @"feature.keepDeleted", @"video.ambient", @"feature.m3TabBar", @"feature.m3Profile",
                           @"feature.regionSpoof", @"feature.streak", @"ui.notchLogo"]) {
        if ([s storedBoolForKey:fk]) activeCount++;
    }
    UIView *dot = [UIView new];
    dot.translatesAutoresizingMaskIntoConstraints = NO;
    dot.backgroundColor = [CLDTheme colorFromHex:0x34D399];
    dot.layer.cornerRadius = 3.5;
    [dot.widthAnchor constraintEqualToConstant:7].active = YES;
    [dot.heightAnchor constraintEqualToConstant:7].active = YES;

    UILabel *statusLbl = [UILabel new];
    statusLbl.text = [NSString stringWithFormat:CLDL(@"Активен · %@ · %lu функц."), t.designName, (unsigned long)activeCount];
    statusLbl.font = [t bodyFontOfSize:11.5 weight:UIFontWeightSemibold];
    statusLbl.textColor = nothing ? t.textMuted : [t.textPrimary colorWithAlphaComponent:0.80];

    UIStackView *statusRow = [[UIStackView alloc] initWithArrangedSubviews:@[dot, statusLbl]];
    statusRow.axis = UILayoutConstraintAxisHorizontal;
    statusRow.alignment = UIStackViewAlignmentCenter;
    statusRow.spacing = 5;
    statusRow.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:@[topRow, sub, statusRow]];
    col.axis = UILayoutConstraintAxisVertical;
    col.alignment = UIStackViewAlignmentLeading;
    col.spacing = 3;
    col.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:col];

    UILabel *pill = [UILabel new];
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    pill.text = [NSString stringWithFormat:@"  v%@  ", CLDVersionString()];
    pill.font = [t displayFontOfSize:12 weight:UIFontWeightBold];
    pill.textColor = nothing ? t.bg : t.accentPillFg;
    pill.backgroundColor = nothing ? t.textPrimary : t.accentBright;
    pill.layer.cornerRadius = 12;
    pill.clipsToBounds = YES;
    [card addSubview:pill];

    [NSLayoutConstraint activateConstraints:@[
        [logo.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [logo.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [logo.widthAnchor constraintEqualToConstant:58],
        [logo.heightAnchor constraintEqualToConstant:58],

        [col.leadingAnchor constraintEqualToAnchor:logo.trailingAnchor constant:14],
        [col.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [col.trailingAnchor constraintLessThanOrEqualToAnchor:pill.leadingAnchor constant:-8],

        [pill.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [pill.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [pill.heightAnchor constraintEqualToConstant:24],
    ]];
    return card;
}

// Signature at the bottom of the menu (ТЗ §3): «Название (версия) · TikTok · сделал @m3owmeres · GPL-3 с доп. условиями».
- (UIView *)signatureFooter {
    CLDTheme *t = CLDTheme.shared;
    UILabel *l = [UILabel new];
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    l.font = [t bodyFontOfSize:11 weight:UIFontWeightMedium];
    l.textColor = t.textMuted;
    l.text = [NSString stringWithFormat:@"MeowTok %@ · TikTok %@ · @m3owmeres",
              CLDVersionString(), CLD_TIKTOK_VERSION];
    l.alpha = 0.9;
    if (t.design == CLDDesignMaterial) {
        l.font = [t bodyFontOfSize:12 weight:UIFontWeightRegular];
        l.text = [NSString stringWithFormat:CLDL(@"MeowTok %@ · TikTok %@\nСделал @m3owmeres"), CLDVersionString(), CLD_TIKTOK_VERSION];
    }
    return l;
}

#pragma mark - Поиск функций

// Typing the first letter swaps the tiles for every section's rows (and back when cleared).
- (void)searchChanged {
    BOOL now = CLDFold(self.search.text ?: @"").length > 0;
    if (now != _wasSearching) {
        _wasSearching = now;
        [self rebuild];
        [self.scroll setContentOffset:CGPointMake(0, -self.scroll.adjustedContentInset.top) animated:NO];
        return;
    }
    [self applySearch];
}
- (void)searchDone { [self.search resignFirstResponder]; }

static NSString *CLDFold(NSString *s) {
    return [[s.lowercaseString stringByReplacingOccurrencesOfString:@"ё" withString:@"е"]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

// Multi-word matching across title, subtitle, long detail description, and section name.
static BOOL CLDQueryMatches(NSArray<NSString *> *words, NSString *haystack) {
    if (!words.count) return YES;
    NSString *h = CLDFold(haystack ?: @"");
    for (NSString *w in words) {
        if (w.length && ![h containsString:w]) return NO;
    }
    return YES;
}

- (void)applySearch {
    NSString *rawQ = [self.search.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *q = CLDFold(rawQ);
    NSArray<NSString *> *words = q.length
        ? [[q componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
           filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *s, __unused id b) { return s.length > 0; }]]
        : @[];
    UIView *sectionView = nil;
    NSString *sectionName = @"";
    BOOL sectionHit = NO;
    NSUInteger found = 0;
    for (UIView *v in self.stack.arrangedSubviews) {
        if ([v.accessibilityIdentifier isEqualToString:@"cld.settingsSearchCount"] ||
            [v.accessibilityIdentifier isEqualToString:@"cld.settingsSearchEmpty"]) {
            continue;
        }
        if (v.tag == kSectionTag) {
            sectionView = v;
            sectionName = v.accessibilityLabel ?: @"";
            sectionHit = q.length && CLDQueryMatches(words, sectionName);
            continue;
        }
        if (![v isKindOfClass:CLDSurfaceView.class]) { v.hidden = q.length > 0; continue; }
        UIStackView *rows = nil;
        for (UIView *s in ((CLDSurfaceView *)v).contentView.subviews) if ([s isKindOfClass:UIStackView.class]) { rows = (UIStackView *)s; break; }
        NSUInteger shown = 0;
        for (UIView *r in rows.arrangedSubviews) {
            BOOL hit = !q.length || sectionHit;
            if (!hit && [r isKindOfClass:CLDRowView.class]) {
                CLDRowView *row = (CLDRowView *)r;
                NSString *combined = [NSString stringWithFormat:@"%@ %@ %@ %@",
                                      sectionName, row.titleText ?: @"", row.subtitleText ?: @"", row.detail ?: @""];
                hit = CLDQueryMatches(words, combined);
            }
            r.hidden = !hit;
            if ([r isKindOfClass:CLDRowView.class]) ((CLDRowView *)r).showSeparator = hit && shown > 0;
            if (hit) shown++;
        }
        v.hidden = shown == 0;
        if (sectionView) sectionView.hidden = shown == 0;
        sectionView = nil;
        sectionName = @"";
        found += shown;
    }
    if (_searchCountLabel) {
        _searchCountLabel.hidden = !(q.length && found > 0);
        if (found > 0) {
            _searchCountLabel.text = [NSString stringWithFormat:CLDL(@"  Найдено настроек: %lu"), (unsigned long)found];
        }
    }
    if (_searchEmptyView) {
        BOOL showEmpty = (q.length > 0 && found == 0);
        _searchEmptyView.hidden = !showEmpty;
        if (showEmpty) [_searchEmptyView updateQuery:rawQ];
    }
    if (q.length && !found) CLDLog(@"menu search: nothing for «%@»", q);
}

#pragma mark - Режим призрака: что скрывать (0.83)

- (NSArray<NSString *> *)ghostKinds { return @[@"read", @"typing", @"online", @"story", @"profile", @"views"]; }
- (NSArray<NSString *> *)ghostKindNames {
    return @[CLDL(@"Прочтение сообщений"), CLDL(@"«Печатает…»"), CLDL(@"«В сети»"), CLDL(@"Просмотр историй"), CLDL(@"Заход в профиль"),
             CLDL(@"Просмотр видео")];   // 2.1.4 (owner ТЗ 6.6: «скрытие просмотра видео»)
}
- (BOOL)ghostKindOn:(NSString *)k {
    id v = [CLDSettings.shared objectForKey:[@"ghost." stringByAppendingString:k]];
    return !v || [v boolValue];
}
- (NSString *)ghostSummary {
    NSUInteger on = 0;
    for (NSString *k in [self ghostKinds]) if ([self ghostKindOn:k]) on++;
    if (on == [self ghostKinds].count) return CLDL(@"всё");
    if (on == 0) return CLDL(@"ничего");
    return [NSString stringWithFormat:CLDL(@"%lu из %lu"), (unsigned long)on, (unsigned long)[self ghostKinds].count];
}
- (void)pickGhostKinds {
    NSArray<NSString *> *kinds = [self ghostKinds];
    NSMutableArray *states = [NSMutableArray array];
    for (NSString *k in kinds) [states addObject:@([self ghostKindOn:k])];
    __weak typeof(self) ws = self;
    [CLDSheet showSwitchListFrom:self title:CLDL(@"Что скрыть")
                        subtitle:CLDL(@"вкл — собеседник этого не увидит, пока включён «Режим призрака»")
                           items:[self ghostKindNames] states:states emptyText:nil onToggle:^(NSInteger i, BOOL on) {
        if (i < 0 || i >= (NSInteger)kinds.count) return;
        [CLDSettings.shared setBool:on forKey:[@"ghost." stringByAppendingString:kinds[(NSUInteger)i]]];
        [ws setNeedsRebuild];
    }];
}

#pragma mark - После закрытия листа

// Run `block` once this screen presents nothing (a closing sheet is gone): every 0.1 s, up to 3 s.
- (void)whenNoSheet:(void (^)(void))block tries:(int)n {
    UIViewController *p = self.presentedViewController;
    if (!p || n >= 30) {
        if (p && n >= 30) CLDLog(@"theme: a sheet stayed up (%@) — opening anyway", NSStringFromClass(p.class));
        block();
        return;
    }
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [ws whenNoSheet:block tries:n + 1];
    });
}

#pragma mark - Импорт / экспорт настроек

- (void)exportSettings {
    NSDictionary *all = [CLDSettings.shared exportAll];
    NSData *json = [NSJSONSerialization dataWithJSONObject:@{ @"meowtok": CLDVersionString(), @"settings": all }
                                                   options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
    if (!json) return;
    [self saveDiagnostic:[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] name:@"meowtok-settings.json"];
    CLDLog(@"settings export: %lu keys", (unsigned long)all.count);
}

// 2.1 (ТЗ §12: «Импорт настроек: открывается проводник, выбираешь JSON-файл, а не кладёшь в папку»): the system
// Files window opens at once, any JSON file can be chosen; the pick lands in -documentPicker:didPickDocumentsAtURLs:.
- (void)importSettings {
    _pickingEmoji = NO;
    _pickingSettings = YES;
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
    p.delegate = self;
    p.allowsMultipleSelection = NO;
    [CLDPickerHost present:p from:self];
}

- (void)importSettingsFrom:(NSURL *)url {
    unsigned long long fsize = [[NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil] fileSize];
    NSData *data = (fsize > 0 && fsize <= 256ULL * 1024) ? [NSData dataWithContentsOfURL:url] : nil;
    id obj = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSDictionary *settings = nil;
    if ([obj isKindOfClass:NSDictionary.class]) settings = [obj[@"settings"] isKindOfClass:NSDictionary.class] ? obj[@"settings"] : obj;
    NSUInteger n = settings ? [CLDSettings.shared importAll:settings] : 0;
    CLDLog(@"settings import: %lu keys from %@", (unsigned long)n, url.lastPathComponent);
    [self rebuild];
    [self applyChrome];
    [CLDSheet showActionsFrom:self title:(n ? CLDL(@"Настройки загружены") : CLDL(@"Не получилось"))
                     subtitle:(n ? [NSString stringWithFormat:CLDL(@"применено настроек: %lu. Шрифт и таббар — после перезапуска."), (unsigned long)n]
                                 : CLDL(@"это не файл настроек meowtok"))
                      actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
}

- (void)applyChrome {
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;
    self.navigationController.view.backgroundColor = t.bg;
    self.glow.colors = (t.design == CLDDesignNewYear)
        ? @[ (id)[t.accentBright colorWithAlphaComponent:0.16].CGColor, (id)[t.surface2 colorWithAlphaComponent:0.42].CGColor, (id)t.bg.CGColor ]
        : @[ (id)[t.glow colorWithAlphaComponent:0.28].CGColor, (id)t.bg.CGColor ];
    UINavigationBar *bar = self.navigationController.navigationBar;
    bar.tintColor = t.accentBright;
    // Without an explicit appearance iOS swaps in its default (light) bar once content
    // scrolls under it — the white strip at the top of the menu.
    // 0.83 (owner: «в меню слишком резкий переход сверху — сделай плавный переход из цвета в цвет»): the
    // bar was an opaque block of the page colour and the menu's glow began only BELOW it — a hard
    // edge. At the top the bar is now see-through and the page (glow included) runs up under it to the
    // screen's top; scrolled content passes under a soft blur in the page's tone, not a line.
    NSDictionary *titleAttrs = @{
        NSForegroundColorAttributeName: t.textPrimary,
        NSFontAttributeName: [t displayFontOfSize:17 weight:UIFontWeightHeavy],
    };
    UINavigationBarAppearance *top = [UINavigationBarAppearance new];
    [top configureWithTransparentBackground];
    top.titleTextAttributes = titleAttrs;
    UINavigationBarAppearance *a = [UINavigationBarAppearance new];
    [a configureWithDefaultBackground];
    BOOL light = t.nothingLight;
    a.backgroundEffect = [UIBlurEffect effectWithStyle:light ? UIBlurEffectStyleSystemChromeMaterialLight : UIBlurEffectStyleSystemChromeMaterialDark];
    a.backgroundColor = [t.bg colorWithAlphaComponent:t.design == CLDDesignGlass ? 0.25 : 0.55];
    bar.tintColor = t.design == CLDDesignNothing ? t.textPrimary : t.accentBright;
    self.overrideUserInterfaceStyle = light ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    a.shadowColor = UIColor.clearColor;
    a.titleTextAttributes = titleAttrs;
    bar.standardAppearance = a;
    bar.scrollEdgeAppearance = top;
    bar.compactAppearance = a;
    bar.compactScrollEdgeAppearance = top;
    self.extendedLayoutIncludesOpaqueBars = YES;
    self.edgesForExtendedLayout = UIRectEdgeAll;
    if (@available(iOS 15.0, *)) [self setContentScrollView:self.scroll forEdge:NSDirectionalRectEdgeTop];
    self.scroll.backgroundColor = UIColor.clearColor;
    self.search.backgroundColor = t.usesBlur ? [UIColor colorWithWhite:1 alpha:0.08] : t.surface2;
    self.search.textColor = t.textPrimary;
    self.search.tintColor = t.accentBright;
    self.search.keyboardAppearance = t.nothingLight ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
    self.search.tintColor = t.design == CLDDesignNothing ? t.textPrimary : t.accentBright;
    self.search.layer.borderWidth = 1.0;
    self.search.layer.borderColor = (t.design == CLDDesignNewYear ? [t.accentBright colorWithAlphaComponent:0.42]
                                   : t.design == CLDDesignMaterial ? [t.accentBright colorWithAlphaComponent:0.24] : t.hairline).CGColor;
    self.search.font = [t bodyFontOfSize:16 weight:UIFontWeightRegular];
    self.search.layer.cornerRadius = (t.design == CLDDesignMaterial || t.design == CLDDesignNewYear) ? 18 : 24;
    self.search.layer.cornerCurve = kCACornerCurveContinuous;
    self.search.clipsToBounds = YES;
    self.search.attributedPlaceholder = [[NSAttributedString alloc] initWithString:CLDL(@"Поиск по настройкам")
        attributes:@{NSForegroundColorAttributeName: t.textMuted}];
    if (self.search.rightView.tag == 4242) self.search.rightView = nil;
    self.search.rightViewMode = UITextFieldViewModeNever;
    self.search.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.search.leftView.tintColor = t.textMuted;
}

#pragma mark - Панель владельца

- (void)ownerAskUID {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"UID аккаунта TikTok") placeholder:CLDL(@"например 6912345678901234567") text:nil onDone:^(NSString *text) {
        NSString *uid = [CLDRegistry normalizeUID:text];
        if (uid) [ws ownerEditUID:uid name:nil];
    }];
}

- (void)ownerAskServer {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Сервер значков")
                    placeholder:@"https://meowtok-badges.egorillarionov69.workers.dev/badges.json" text:CLDRegistry.shared.serverURL onDone:^(NSString *text) {
        [CLDRegistry.shared setServerURL:text];
        [ws rebuild];
    }];
}

- (void)ownerAskToken {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Токен записи сервера")
                    placeholder:CLDL(@"токен из WRITE_TOKENS — пусто, чтобы удалить") text:nil onDone:^(NSString *text) {
        [CLDRegistry.shared setPublishToken:text];
        [ws rebuild];
    }];
}

- (NSString *)labelForUID:(NSString *)uid {
    NSString *n = [CLDRegistry.shared nameForUID:uid];
    return n ? [NSString stringWithFormat:@"@%@ · %@", n, uid] : uid;
}

// The granted list, a page at a time; each row says who granted.
- (void)ownerShowGrantedPage:(NSInteger)page {
    NSArray<NSString *> *uids = CLDRegistry.shared.allUIDs;
    NSInteger pages = MAX(1, ((NSInteger)uids.count + kGrantedPage - 1) / kGrantedPage);
    page = MIN(MAX(page, 0), pages - 1);
    NSRange r = NSMakeRange((NSUInteger)(page * kGrantedPage), MIN((NSUInteger)kGrantedPage, uids.count - (NSUInteger)(page * kGrantedPage)));
    NSArray<NSString *> *slice = uids.count ? [uids subarrayWithRange:r] : @[];
    NSMutableArray *titles = [NSMutableArray array], *symbols = [NSMutableArray array];
    for (NSString *u in slice) {
        NSString *by = [CLDRegistry.shared granterSummaryForUID:u];
        // User and granter only — the uid is in the row's own sheet.
        NSString *n = [CLDRegistry.shared nameForUID:u];
        NSString *who = n ? [@"@" stringByAppendingString:n] : u;
        [titles addObject:by ? [NSString stringWithFormat:@"%@ — %@", who, by] : who];
        [symbols addObject:@"person.crop.circle"];
    }
    BOOL prev = page > 0, next = page < pages - 1;
    if (next) { [titles addObject:CLDL(@"Следующая страница")]; [symbols addObject:@"chevron.right"]; }
    if (prev) { [titles addObject:CLDL(@"Предыдущая страница")]; [symbols addObject:@"chevron.left"]; }
    __weak typeof(self) ws = self;
    NSString *sub = uids.count ? [NSString stringWithFormat:CLDL(@"Страница %ld из %ld · всего %lu"), (long)page + 1, (long)pages, (unsigned long)uids.count]
                               : CLDL(@"Пока никому не выдано.");
    [CLDSheet showActionsFrom:self title:CLDL(@"Выданные") subtitle:sub actions:titles symbols:symbols destructive:-1 onPick:^(NSInteger i) {
        if (i >= 0 && i < (NSInteger)slice.count) [ws ownerEditUID:slice[i] name:nil];
        else if (next && i == (NSInteger)slice.count) [ws ownerShowGrantedPage:page + 1];
        else if (prev) [ws ownerShowGrantedPage:page - 1];
    }];
}

- (NSString *)nickForUID:(NSString *)u {
    NSDictionary *seen = CLDRegistry.shared.lastViewed;
    return [seen[@"uid"] isEqualToString:u] ? seen[@"nick"] : nil;
}

- (void)ownerEditUID:(NSString *)u name:(NSString *)name {
    if (!u.length) return;
    NSMutableArray *titles = [NSMutableArray array];
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:u]) {
        NSString *dt = d.title ?: d.bid ?: @"";
        [titles addObject:d.grantedBy ? [NSString stringWithFormat:CLDL(@"%@ (выдал @%@)"), dt, d.grantedBy] : dt];
    }
    NSString *summary = [CLDL(@"Бейджи: ") stringByAppendingString:titles.count ? [titles componentsJoinedByString:@", "] : CLDL(@"нет")];
    BOOL owner = CLDRegistry.shared.canCreateCustom;
    NSMutableArray *actions = [@[CLDL(@"Бейджи")] mutableCopy], *symbols = [@[@"star.circle"] mutableCopy];
    NSArray<CLDBadgeDef *> *customs = owner ? [CLDRegistry.shared customDefsForUID:u] : @[];
    if (owner) {
        [actions addObjectsFromArray:@[CLDL(@"Создать кастомный бейдж"), CLDL(@"Удалить всё")]];
        [symbols addObjectsFromArray:@[@"seal", @"trash"]];
        if (customs.count) { [actions addObject:CLDL(@"Картинка кастомного бейджа")]; [symbols addObject:@"photo"]; }
    }
    __weak typeof(self) ws = self;
    NSString *title = name ? [NSString stringWithFormat:@"@%@ · %@", name, u] : [self labelForUID:u];
    [CLDSheet showActionsFrom:self title:title subtitle:summary actions:actions symbols:symbols
                  destructive:(owner ? 2 : -1) onPick:^(NSInteger i) {
        if (i == 0) [ws ownerPickBadges:u name:name];
        else if (i == 1) [ws ownerCreateCustomFor:u name:name];
        else if (i == 2) { [CLDRegistry.shared removeUID:u]; [ws rebuild]; }
        else if (i == 3) [ws ownerPickPictureFor:u among:customs];
    }];
}

- (void)ownerPickPictureFor:(NSString *)u among:(NSArray<CLDBadgeDef *> *)customs {
    if (!u.length || !customs.count) return;
    if (customs.count == 1) { [self pickBadgePicture:customs.firstObject.bid uid:u]; return; }
    NSMutableArray *names = [NSMutableArray array], *syms = [NSMutableArray array];
    for (CLDBadgeDef *d in customs) { [names addObject:d.title ?: d.bid ?: @""]; [syms addObject:@"seal"]; }
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Какой бейдж") subtitle:nil actions:names symbols:syms destructive:-1 onPick:^(NSInteger i) {
        if (i >= 0 && i < (NSInteger)customs.count) [ws pickBadgePicture:customs[(NSUInteger)i].bid uid:u];
    }];
}

- (void)pickBadgePicture:(NSString *)cid uid:(NSString *)u {
    if (!u.length || !cid.length) return;
    self.pickingBadge = @[u, cid];
    __weak typeof(self) ws = self;
    CLDPickPhoto(self, ^(UIImage *img) { [ws uploadBadgePicture:img]; });
}

- (void)uploadBadgePicture:(UIImage *)img {
    NSArray<NSString *> *pb = self.pickingBadge;
    self.pickingBadge = nil;
    if (pb.count != 2) return;
    __weak typeof(self) ws = self;
    [CLDRegistry.shared setImage:img forCustomBadge:pb[1] uid:pb[0] done:^(BOOL ok, NSString *msg) {
        [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
        [CLDSheet showActionsFrom:ws title:(ok ? CLDL(@"Готово") : CLDL(@"Не получилось")) subtitle:msg actions:@[CLDL(@"Ок")] symbols:@[@"checkmark"]
                      destructive:-1 onPick:^(__unused NSInteger i) {}];
        [ws rebuild];
    }];
}

// Owner only: a one-off badge with its own name and description (the icon is shared).
- (void)ownerCreateCustomFor:(NSString *)u name:(NSString *)name {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Название бейджа") placeholder:CLDL(@"до 32 символов") text:nil onDone:^(NSString *title) {
        NSString *t = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!t.length || !ws) return;
        [CLDSheet showTextFieldFrom:ws title:CLDL(@"Описание") placeholder:CLDL(@"за что выдан") text:nil onDone:^(NSString *desc) {
            NSString *cid = [CLDRegistry.shared createCustomBadgeTitled:t desc:desc forUID:u name:name nick:[ws nickForUID:u]];
            [ws rebuild];
            if (!cid) return;
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            [CLDSheet showActionsFrom:ws title:CLDL(@"Картинка бейджа") subtitle:CLDL(@"своя картинка вместо значка-печати (квадрат, 96 px)")
                              actions:@[CLDL(@"Выбрать картинку"), CLDL(@"Без картинки")] symbols:@[@"photo", @"xmark"]
                          destructive:-1 onPick:^(NSInteger i) {
                if (i == 0) [ws pickBadgePicture:cid uid:u];
            }];
        }];
    }];
}

- (void)ownerExport {
    UIPasteboard.generalPasteboard.string = [CLDRegistry.shared exportJSON];
    NSString *sub = CLDRegistry.shared.hasPublishToken
        ? CLDL(@"JSON скопирован. Автопубликация включена — вручную ничего делать не нужно.")
        : CLDL(@"JSON скопирован. Загрузи его на сервер значков — у всех обновится при следующем запуске.");
    [CLDSheet showActionsFrom:self title:CLDL(@"Экспорт") subtitle:sub actions:@[CLDL(@"Готово")] symbols:@[@"checkmark"]
                  destructive:-1 onPick:^(__unused NSInteger i) {}];
}

// What this account may toggle for `u`: catalog badges it can grant, plus `u`'s custom
// badges for the owner (to take them back).
- (void)ownerPickBadges:(NSString *)u name:(NSString *)name {
    NSMutableArray<NSString *> *ids = [NSMutableArray array];
    NSMutableArray *names = [NSMutableArray array], *states = [NSMutableArray array];
    NSArray<NSString *> *cur = [CLDRegistry.shared badgesForUID:u];
    for (NSString *bid in CLDRegistry.shared.catalogIDs) {
        if (![CLDRegistry.shared canGrant:bid]) continue;
        [ids addObject:bid];
        [names addObject:[CLDRegistry.shared badgeForID:bid].title ?: bid];
        [states addObject:@([cur containsObject:bid])];
    }
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:u]) {
        if (!d.custom || ![CLDRegistry.shared canGrant:d.bid]) continue;
        [ids addObject:d.bid];
        [names addObject:[(d.title ?: d.bid ?: @"") stringByAppendingString:CLDL(@" (кастомный)")]];
        [states addObject:@YES];
    }
    __weak typeof(self) ws = self;
    NSString *sub = CLDRegistry.shared.canCreateCustom ? CLDL(@"градиент ника приходит вместе с бейджем")
                                                       : CLDL(@"developer не выдаёт Owner, Developer и кастомные");
    [CLDSheet showSwitchListFrom:self title:[CLDL(@"Бейджи ") stringByAppendingString:[self labelForUID:u]] subtitle:sub
                           items:names states:states emptyText:CLDL(@"Нечего выдавать.") onToggle:^(NSInteger i, BOOL on) {
        if (i < 0 || i >= (NSInteger)ids.count) return;
        [CLDRegistry.shared setBadge:ids[(NSUInteger)i] granted:on forUID:u name:name nick:[ws nickForUID:u]];
        [ws setNeedsRebuild];
    }];
}

#pragma mark - Мои значки

- (void)pickMyBadges {
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *defs = me ? [CLDRegistry.shared badgeDefsForUID:me] : @[];
    NSMutableArray *names = [NSMutableArray array], *states = [NSMutableArray array], *leads = [NSMutableArray array];
    for (CLDBadgeDef *d in defs) {
        [names addObject:d.title ?: d.bid ?: @""];
        [states addObject:@(![CLDRegistry.shared isBadgeHidden:d.bid])];
        // 0.73 (owner: «добавь в этом меню превью каждого значка»): the chip itself, as it is drawn.
        CLDBadgeView *bv = [[CLDBadgeView alloc] initWithFrame:CGRectZero];
        [bv applyBadges:@[d]];
        CGFloat bw = MAX(24, [bv widthForHeight:24]);
        bv.frame = CGRectMake(0, 0, bw, 24);
        bv.userInteractionEnabled = NO;
        bv.translatesAutoresizingMaskIntoConstraints = NO;
        [bv.widthAnchor constraintEqualToConstant:bw].active = YES;
        [bv.heightAnchor constraintEqualToConstant:24].active = YES;
        [leads addObject:bv];
    }
    __weak typeof(self) ws = self;
    [CLDSheet showSwitchListFrom:self title:CLDL(@"Мои бейджи") subtitle:CLDL(@"вкл — значок видят все у твоего ника")
                           items:names leads:leads states:states emptyText:CLDL(@"Тебе пока не выдано значков.") onToggle:^(NSInteger i, BOOL on) {
        if (i < 0 || i >= (NSInteger)defs.count) return;
        [CLDRegistry.shared setBadge:defs[(NSUInteger)i].bid hidden:!on];
        [ws publishVisibleBadges];
        [ws setNeedsRebuild];
    }];
}

- (NSString *)myGradientName {
    if (!CLDRegistry.shared.nickGradientOn) return CLDL(@"выключен");
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *defs = [CLDRegistry.shared badgeDefsForUID:me];
    NSString *pick = [CLDRegistry.shared pickedGradient];
    for (CLDBadgeDef *d in defs)
        if (pick.length && [d.bid isEqualToString:pick]) return d.title;
    CLDUserStyle *st = [CLDRegistry.shared styleForUID:me];
    for (CLDBadgeDef *d in st.badges)
        if (st.hasNickColor && d.c1 == st.nickHex && d.c2 == st.nickHex2) return d.title;
    return defs.firstObject.title ?: @"—";
}

- (void)pickMyGradient {
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *defs = [CLDRegistry.shared badgeDefsForUID:me];
    if (!defs.count) return;
    NSDictionary *meSocial = CLDSocialMe(me);
    NSArray *og = [meSocial[@"ownerGrad"] isKindOfClass:NSArray.class] ? meSocial[@"ownerGrad"] : nil;
    NSDictionary *ownCustom = [meSocial[@"custom"] isKindOfClass:NSDictionary.class] ? meSocial[@"custom"] : nil;
    NSMutableArray *options = [NSMutableArray array], *images = [NSMutableArray array];
    NSString *cur = [self myGradientName];
    NSInteger sel = -1;
    for (CLDBadgeDef *d in defs) {
        if ([d.title isEqualToString:cur]) sel = (NSInteger)options.count;
        uint32_t c1 = d.c1, c2 = d.c2;
        if ([d.bid isEqualToString:@"owner"] && !d.external && og.count == 2 &&
            [og[0] isKindOfClass:NSString.class] && [og[1] isKindOfClass:NSString.class] && [og[0] length] == 7 && [og[1] length] == 7) {
            c1 = (uint32_t)strtoul([og[0] UTF8String] + 1, NULL, 16);
            c2 = (uint32_t)strtoul([og[1] UTF8String] + 1, NULL, 16);
        } else if (d.custom && [ownCustom[d.bid] isKindOfClass:NSDictionary.class]) {
            NSArray *cg = ownCustom[d.bid][@"grad"];
            if ([cg isKindOfClass:NSArray.class] && cg.count == 2 &&
                [cg[0] isKindOfClass:NSString.class] && [cg[1] isKindOfClass:NSString.class] && [cg[0] length] == 7 && [cg[1] length] == 7) {
                c1 = (uint32_t)strtoul([cg[0] UTF8String] + 1, NULL, 16);
                c2 = (uint32_t)strtoul([cg[1] UTF8String] + 1, NULL, 16);
            }
        }
        [options addObject:d.title ?: d.bid ?: @""];
        [images addObject:CLDGradSwatch(c1, c2)];
    }
    __weak typeof(self) ws = self;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Градиент ника") options:options images:images selected:sel onPick:^(NSInteger i) {
        if (i < 0 || i >= (NSInteger)defs.count) return;
        NSString *bid = defs[(NSUInteger)i].bid;
        [CLDRegistry.shared setPickedGradient:bid];
        [CLDRegistry.shared setNickGradientOn:YES];
        CLDSocialPublishMe(@{@"grad": @YES, @"gp": bid ?: @""}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        [ws setNeedsRebuild];
    }];
}

#pragma mark - Огонёк

// 0.91: the people list reads TikTok afresh (nickname + days); stored contacts fill in the rest.
- (void)showStreakPeople {
    __weak typeof(self) ws = self;
    [CLDStreak.shared reloadAllStreaksWithPagination:NO completion:^(NSArray<CLDStreakContactEntry *> *entries, __unused BOOL ok) {
        CLDStreak *streak = CLDStreak.shared;
        NSMutableArray<NSString *> *uids = [NSMutableArray array];
        NSMutableArray *names = [NSMutableArray array], *states = [NSMutableArray array];
        for (CLDStreakContactEntry *e in entries) {
            if (!e.uid.length || [uids containsObject:e.uid]) continue;
            // 0.93 (owner: «огоньки, которых уже нет, не показывай»): an ended streak is not listed.
            if (e.status == CLDStreakDialogStatusExpired || e.days <= 0) continue;
            [uids addObject:e.uid];
            // 0.93 (owner: «вместо айди — юзернейм»): @handle first, then the name, never a bare id when TikTok knows more.
            NSString *who = e.username.length ? [@"@" stringByAppendingString:e.username]
                          : (e.nickname.length && ![e.nickname isEqualToString:e.uid] ? e.nickname : e.uid);
            [names addObject:[NSString stringWithFormat:@"%@ · 🔥 %ld", who, (long)e.days]];
            [states addObject:@([streak isConsented:e.uid])];
        }
        for (NSString *uid in (entries.count ? @[] : streak.knownUIDs)) {
            if ([uids containsObject:uid]) continue;
            id rec = [streak respondsToSelector:NSSelectorFromString(@"contacts")] ? [[streak valueForKey:@"contacts"] objectForKey:uid] : nil;
            if ([rec isKindOfClass:NSDictionary.class] && [rec[@"days"] integerValue] <= 0) continue;
            [uids addObject:uid];
            // 0.100: the stored @handle and days, never a bare id.
            NSString *un = [rec isKindOfClass:NSDictionary.class] && [rec[@"username"] isKindOfClass:NSString.class] ? rec[@"username"] : nil;
            NSString *who = un.length ? [@"@" stringByAppendingString:un] : [streak nameForUID:uid];
            NSInteger d = [rec isKindOfClass:NSDictionary.class] ? [rec[@"days"] integerValue] : 0;
            [names addObject:d > 0 ? [NSString stringWithFormat:@"%@ · 🔥 %ld", who, (long)d] : who];
            [states addObject:@([streak isConsented:uid])];
        }
        typeof(self) ss = ws;
        if (!ss) return;
        [CLDSheet showSwitchListFrom:ss title:CLDL(@"Кому продлевать") subtitle:CLDL(@"вкл — продлевать огонёк этому человеку")
                               items:names states:states
                           emptyText:CLDL(@"Пусто. Человек появится здесь, когда TikTok покажет огонёк с ним в чате.")
                            onToggle:^(NSInteger i, BOOL on) {
            if (i < 0 || i >= (NSInteger)uids.count) return;
            [CLDStreak.shared setConsented:on forUID:uids[(NSUInteger)i]];
            [ws setNeedsRebuild];
        }];
    }];
}

- (NSString *)streakContentName {
    CLDStreak *st = CLDStreak.shared;
    if (st.contentType != CLDStreakContentTypeSticker) return CLDL(@"текст");
    for (CLDStreakStickerCandidate *c in st.ownStickers)
        if ([c.stickerID isEqualToString:st.selectedStickerID] && c.displayName.length) return c.displayName;
    return CLDL(@"стикер");
}
// 2.1.6: one sticker from the favourites, chosen on a grid of their pictures with the chosen one large on top.
void CLDShowStickerPicker(UIViewController *host, void (^done)(void));
- (void)pickStreakContent {
    __weak typeof(self) ws = self;
    CLDShowStickerPicker(self, ^{ [ws rebuild]; });
}

- (void)showStreakJournal {
    NSArray<NSString *> *lines = CLDStreak.shared.journalLines;
    NSString *preview = lines.count ? [[lines subarrayWithRange:NSMakeRange(0, MIN(lines.count, (NSUInteger)6))]
                                       componentsJoinedByString:@"\n"]
                                    : CLDL(@"Пока пусто.");
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Журнал огонька") subtitle:preview
                      actions:@[CLDL(@"Собрать логи огонька"), CLDL(@"Скопировать журнал"), CLDL(@"Очистить журнал")]
                      symbols:@[@"ladybug", @"doc.on.doc", @"trash"] destructive:2 onPick:^(NSInteger i) {
        if (i == 0) {
            // One file that shows where detection breaks — the owner sends it to the developer.
            [CLDStreak.shared reloadAllStreaksWithPagination:NO completion:^(__unused NSArray *e, __unused BOOL ok) {
                [ws saveDiagnostic:[CLDStreak.shared diagnosticReport] name:@"meowtok-streak.txt"];
            }];
        } else if (i == 1) UIPasteboard.generalPasteboard.string = [lines componentsJoinedByString:@"\n"];
        else if (i == 2) { [CLDStreak.shared clearJournal]; [ws rebuild]; }
    }];
}

// 0.93: the top feed tabs — a switch per tab TikTok has shown (on = shown). «Рекомендации» is never listed.
- (void)showTopTabsPicker {
    NSArray<NSString *> *keys = CLDTopTabsKnown();
    id h = [CLDSettings.shared objectForKey:@"hide.topTabs"];
    NSMutableSet *hidden = [NSMutableSet setWithArray:[h isKindOfClass:NSArray.class] ? h : @[]];
    NSMutableArray *names = [NSMutableArray array], *states = [NSMutableArray array];
    for (NSString *k in keys) {
        NSString *n = !k.length ? @"?" : [k isEqualToString:@"live"] ? @"LIVE" : [k isEqualToString:@"search"] ? CLDL(@"Поиск")
                    : [[k substringToIndex:1].uppercaseString stringByAppendingString:[k substringFromIndex:1]];
        [names addObject:n];
        [states addObject:@(![hidden containsObject:k])];
    }
    __weak typeof(self) ws = self;
    [CLDSheet showSwitchListFrom:self title:CLDL(@"Вкладки сверху") subtitle:CLDL(@"выключи — вкладка уберётся из таббара TikTok; если не пропала — перезапусти")
                           items:names states:states
                       emptyText:CLDL(@"Открой ленту — вкладки появятся здесь.")
                        onToggle:^(NSInteger i, BOOL on) {
        if (i < 0 || i >= (NSInteger)keys.count) return;
        id cur = [CLDSettings.shared objectForKey:@"hide.topTabs"];
        NSMutableSet *set = [NSMutableSet setWithArray:[cur isKindOfClass:NSArray.class] ? cur : @[]];
        if (on) [set removeObject:keys[(NSUInteger)i]]; else [set addObject:keys[(NSUInteger)i]];
        [CLDSettings.shared setObject:set.allObjects forKey:@"hide.topTabs"];
        [ws rebuild];
    }];
}

#pragma mark - Дополнительно

- (void)showMore {
    NSString *custom = [self customFontName];
    NSMutableArray *actions = [@[CLDL(@"Скопировать логи"), CLDL(@"Поделиться логами"), CLDL(@"Очистить логи"), CLDL(@"Снимок интерфейса"),
                                 CLDL(@"Сканер IM-классов"), CLDL(@"Отчёт для разработчика"), CLDL(@"Скопировать отчёт текстом")] mutableCopy];
    NSMutableArray *symbols = [@[@"doc.on.doc", @"square.and.arrow.up", @"trash", @"rectangle.dashed",
                                 @"magnifyingglass", @"ladybug", @"doc.on.clipboard"] mutableCopy];
    // 2.0 (owner): «Флекс» — the element inspector and logs (CLDFlex.x). Always at index 7.
    BOOL flex = [CLDSettings.shared boolForKey:@"debug.flex"];
    [actions addObject:flex ? CLDL(@"Флекс: выключить") : CLDL(@"Флекс: включить")];
    [symbols addObject:@"scope"];
    [actions addObject:CLDL(@"Редактор флагов TikTok")];   // 2.1.4: index 8
    [symbols addObject:@"flag.2.crossed"];
    if (custom) { [actions addObject:CLDL(@"Удалить свой шрифт")]; [symbols addObject:@"xmark.circle"]; }
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Дополнительно")
                     subtitle:CLDL(@"Отчёт для разработчика: открой экран с багом, открой мод двумя пальцами и нажми — получится один файл, пришли его")
                      actions:actions symbols:symbols destructive:2 onPick:^(NSInteger i) {
        if (i == 0) UIPasteboard.generalPasteboard.string = [ws logReport];
        else if (i == 1) [ws shareLogs];
        else if (i == 2) [CLDLogger clear];
        else if (i == 3) [ws shareUISnapshot];
        else if (i == 4) CLDRuntimeScan(^(NSURL *file) { if (file) [ws shareFile:file]; });
        else if (i == 5) [ws shareDeveloperReport];
        else if (i == 6) [ws copyDeveloperReport];
        else if (i == 7) {
            [CLDSettings.shared setBool:!flex forKey:@"debug.flex"];
            if (!flex) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [CLDSheet showActionsFrom:ws title:CLDL(@"Флекс включён")
                                 subtitle:CLDL(@"Нажми кружок, потом любой элемент — появится его адрес, «Копировать» — и пришли его. Удержи кружок — журнал мода и сеть. Кружок можно перетаскивать.")
                                  actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger j) {}];
            });
        }
        else if (i == 8) [ws whenNoSheet:^{ CLDShowFlagsEditor(ws); } tries:0];
        else if (i == 9) [ws removeCustomFont];
    }];
}

// 0.60 (owner: the Files window hangs, so nothing could be sent): the same report and the freeze
// records go to the clipboard instead — paste into Telegram / Notes, no system window at all.
- (NSString *)developerReportText {
    NSMutableString *r = [NSMutableString stringWithString:[self logReport]];
    [r appendString:CLDL(@"\n==== журнал огонька ====\n")];
    [r appendString:[CLDStreak.shared.journalLines componentsJoinedByString:@"\n"]];
    [r appendString:CLDL(@"\n==== снимок экрана под меню ====\n")];
    [r appendString:self.uiSnapshot ?: CLDUIDump()];
    return r;
}
- (void)copyDeveloperReport {
    UIPasteboard.generalPasteboard.string = [self developerReportText];
    [CLDSheet showActionsFrom:self title:CLDL(@"Скопировано") subtitle:CLDL(@"Отчёт в буфере обмена — вставь его в сообщение или в «Заметки».")
                      actions:@[CLDL(@"Готово")] symbols:nil destructive:-1 onPick:^(__unused NSInteger i) {}];
}
// TikTok's view tree under the mod menu (whole screen), for the user to paste back.
static BOOL CLDIsOurs(UIView *v) {
    // Our small pieces inside TikTok's screens (the like heart, seek wave, story tile) stay in
    // the dump — 0.26 hid our heart from it; only our menu / sheets are left out.
    // 2.1.14: wide but low pieces (the tab bar capsule, the profile's buttons and chips) are in it too; the menu and
    // sheets are tall.
    if ([NSStringFromClass(v.class) hasPrefix:@"CLD"]) return v.bounds.size.height > 150;
    UIResponder *r = v.nextResponder;   // a view controller's root view
    if ([r isKindOfClass:UINavigationController.class]) r = ((UINavigationController *)r).viewControllers.firstObject;
    return [r isKindOfClass:UIViewController.class] && [NSStringFromClass(r.class) hasPrefix:@"CLD"];
}

static NSString *CLDHexCG(CGColorRef c) {
    if (!c) return @"-";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![[UIColor colorWithCGColor:c] getRed:&r green:&g blue:&b alpha:&a]) return @"?";
    return [NSString stringWithFormat:@"%02X%02X%02X/%.2f", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255), a];
}

// Every layer of an avatar (the story ring and outlines are layers, not views — 0.19–0.23 could
// not see what draws a ring). Ours are named cld.*.
static void CLDDumpLayer(CALayer *l, int depth, NSMutableString *out, NSUInteger *lines) {
    if (*lines > 1900 || depth > 70) return;   // depth is absolute (the avatar sits ~20 deep)
    CGRect w = [l convertRect:l.bounds toLayer:nil];
    NSString *who = [l.delegate isKindOfClass:UIView.class] ? NSStringFromClass([(id)l.delegate class]) : NSStringFromClass(l.class);
    NSMutableString *line = [NSMutableString stringWithFormat:@"%*sL %@%@ (%.0f,%.0f %.0fx%.0f)", depth, "", who,
                             l.name.length ? [NSString stringWithFormat:@" [%@]", l.name] : @"", w.origin.x, w.origin.y, w.size.width, w.size.height];
    if (l.hidden) [line appendString:@" HIDDEN"];
    if (l.opacity < 1) [line appendFormat:@" op=%.2f", l.opacity];
    if (l.backgroundColor && CGColorGetAlpha(l.backgroundColor) > 0) [line appendFormat:@" bg=%@", CLDHexCG(l.backgroundColor)];
    if (l.borderWidth > 0) [line appendFormat:@" border=%.1f/%@", l.borderWidth, CLDHexCG(l.borderColor)];
    if (l.cornerRadius > 0) [line appendFormat:@" r=%.0f%@", l.cornerRadius, l.masksToBounds ? @"c" : @""];
    if (l.contents) [line appendString:@" CONTENTS"];
    if ([l isKindOfClass:CAShapeLayer.class]) {
        CAShapeLayer *sh = (CAShapeLayer *)l;
        CGRect pb = sh.path ? CGPathGetBoundingBox(sh.path) : CGRectZero;
        [line appendFormat:@" path=%.0fx%.0f fill=%@ stroke=%@ lw=%.1f end=%.2f", pb.size.width, pb.size.height,
            CLDHexCG(sh.fillColor), CLDHexCG(sh.strokeColor), sh.lineWidth, sh.strokeEnd];
    }
    if ([l isKindOfClass:CAGradientLayer.class]) {
        NSMutableArray *cs = [NSMutableArray array];
        for (id c in ((CAGradientLayer *)l).colors) [cs addObject:CLDHexCG((__bridge CGColorRef)c)];
        [line appendFormat:@" colors=%@", [cs componentsJoinedByString:@","]];
    }
    if (l.mask) {
        CALayer *m = l.mask;
        CGRect pb = [m isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)m).path ? CGPathGetBoundingBox(((CAShapeLayer *)m).path) : CGRectZero;
        [line appendFormat:@" MASK=%@%@ path=%.0fx%.0f", NSStringFromClass(m.class), m.name.length ? [NSString stringWithFormat:@"[%@]", m.name] : @"",
            pb.size.width, pb.size.height];
    }
    [out appendFormat:@"%@\n", line];
    (*lines)++;
    for (CALayer *sub in l.sublayers) CLDDumpLayer(sub, depth + 1, out, lines);
}

static int gLayerDumps;   // avatars dumped layer by layer in this dump

static void CLDDumpView(UIView *v, int depth, CGFloat top, NSMutableString *out, NSUInteger *lines) {
    {
        if (*lines > 1500 || depth > 45 || CLDIsOurs(v)) return;   // skip our own menu / sheets
        CGRect w = [v convertRect:v.bounds toView:nil];
        if (CGRectGetMaxY(w) < top || w.size.width < 1 || w.size.height < 1) return;
        CGFloat r = 0, g = 0, b = 0, a = 0;
        NSString *bg = [v.backgroundColor getRed:&r green:&g blue:&b alpha:&a]
            ? [NSString stringWithFormat:@" bg=%02X%02X%02X/%.2f", (int)(r * 255), (int)(g * 255), (int)(b * 255), a] : @"";
        NSString *text = [v respondsToSelector:@selector(text)] ? [(id)v text] : nil;
        if (![text isKindOfClass:NSString.class]) text = nil;
        // The font that really draws the text (YYLabel: the first run of its layout) — what a
        // "font not applied" report needs.
        NSString *fontNote = @"";
        @try {
            id font = nil;
            id layout = [v respondsToSelector:NSSelectorFromString(@"textLayout")] ? [v valueForKey:@"textLayout"] : nil;
            NSAttributedString *at = [layout respondsToSelector:@selector(text)] ? [layout valueForKey:@"text"] : nil;
            if ([at isKindOfClass:NSAttributedString.class] && at.length) {
                font = [at attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
                if (!text) text = at.string;
            }
            if (!font && text && [v respondsToSelector:@selector(font)]) font = [(id)v font];
            if ([font isKindOfClass:UIFont.class])
                fontNote = [NSString stringWithFormat:@" font=%@/%.0f", ((UIFont *)font).fontName, ((UIFont *)font).pointSize];
        } @catch (__unused NSException *e) {}
        [out appendFormat:@"%*s%@ (%.0f,%.0f %.0fx%.0f)%@%@%@%@%@%@\n", depth, "", NSStringFromClass(v.class),
            w.origin.x, w.origin.y, w.size.width, w.size.height,
            v.hidden ? @" HIDDEN" : @"", v.alpha < 1 ? [NSString stringWithFormat:@" a=%.2f", v.alpha] : @"", bg,
            v.layer.mask ? @" MASK" : @"",
            v.layer.cornerRadius > 0 ? [NSString stringWithFormat:@" r=%.0f%@", v.layer.cornerRadius, v.layer.masksToBounds ? @"c" : @""] : @"", [NSString stringWithFormat:@"%@%@", text.length ? [NSString stringWithFormat:@" '%@'", [text substringToIndex:MIN(30u, text.length)]] : @"", fontNote]];
        (*lines)++;
        if (v.hidden) return;
        NSString *cls = NSStringFromClass(v.class);
        if (gLayerDumps < 6 && ([cls isEqualToString:@"TTKStoryAvatarView"] || [cls containsString:@"AvatarRingView"])) {
            gLayerDumps++;
            CLDDumpLayer(v.layer, depth + 1, out, lines);
            return;   // its views are in the layer tree
        }
        for (UIView *s in v.subviews) CLDDumpView(s, depth + 1, top, out, lines);
    }
}

NSString *CLDUIDump(void) {
    NSMutableString *out = [NSMutableString stringWithString:@"meowtok UI dump (whole screen)\n"];
    CGFloat top = 0;
    NSUInteger lines = 0;
    gLayerDumps = 0;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *win in ((UIWindowScene *)s).windows) {
            [out appendFormat:@"== %@ level=%.0f%@\n", NSStringFromClass(win.class), win.windowLevel, win.hidden ? @" HIDDEN" : @""];
            if (!win.hidden) CLDDumpView(win, 0, top, out, &lines);
        }
    }
    return out;
}

// Header (versions + feature flags) + the log ring; this is what the user pastes back.
- (NSString *)logReport {
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    NSMutableString *r = [NSMutableString stringWithFormat:@"meowtok log · TikTok %@ (%@) · iOS %@ · %@\n",
        info[@"CFBundleShortVersionString"], info[@"CFBundleVersion"],
        UIDevice.currentDevice.systemVersion, UIDevice.currentDevice.model];
    NSDictionary *all = [[NSUserDefaults alloc] initWithSuiteName:@"com.claudetok.ios.settings"].dictionaryRepresentation;
    // Never include social.secret.* or write tokens in diagnostic logs.
    NSArray *prefixes = @[@"feature.", @"font.", @"avatar.", @"motionBlur.", @"oled.", @"region.", @"streak.", @"fun.", @"mood.", @"autoScroll.", @"like.", @"ui.", @"newYear.", @"sponsor."];
    for (NSString *k in [all.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if ([k hasPrefix:@"sponsor.deviceID"] || [k hasPrefix:@"sponsor.learned"] ||
            [k hasPrefix:@"streak.contacts"] || [k hasPrefix:@"streak.journal"] || [k hasPrefix:@"streak.ledger"] ||
            [k hasPrefix:@"streak.auth."] || [k hasPrefix:@"streak.server."] || [k hasPrefix:@"streak.sent"] ||
            [k hasPrefix:@"streak.convSent"] || [k hasPrefix:@"streak.known"]) continue;
        for (NSString *p in prefixes) if ([k hasPrefix:p]) { [r appendFormat:@"%@=%@\n", k, all[k]]; break; }
    }
    [r appendString:@"----\n"];
    [r appendString:[CLDLogger dump]];
    // 2.1.30: what the last crashes wrote (CLDCrashCatch.m), newest first.
    NSString *crashes = CLDCrashReportText(3);
    if (crashes) { [r appendString:CLDL(@"\n==== прошлые вылеты ====\n")]; [r appendString:crashes]; }
    return r;
}

- (void)shareLogs {
    [self saveDiagnostic:[self logReport] name:@"meowtok-log.txt"];   // Files window, pick a folder
}

// Everything a bug report needs in one file: versions + settings + the log, the streak
// journal, and the screen under the menu (with the fonts that draw each text).
- (void)shareDeveloperReport {
    NSMutableString *r = [NSMutableString stringWithString:[self logReport]];
    [r appendString:CLDL(@"\n==== журнал огонька ====\n")];
    [r appendString:[CLDStreak.shared.journalLines componentsJoinedByString:@"\n"]];
    [r appendString:CLDL(@"\n==== снимок экрана под меню ====\n")];
    [r appendString:self.uiSnapshot ?: CLDUIDump()];
    [self saveDiagnostic:r name:@"meowtok-report.txt"];
}

- (void)shareUISnapshot {
    [self saveDiagnostic:self.uiSnapshot ?: CLDUIDump() name:@"meowtok-ui.txt"];
}

// Saved to the app's own Documents/meowtok (0.42): with UIFileSharingEnabled the folder is in
// the Files app (На iPhone → TikTok → meowtok) — a way to get the report out with no system
// file window inside TikTok at all (those hang on the owner's phone; the cause is not known).
// 0.57 (owner: «нужно, чтобы открывался проводник и ты выбирал, куда сохранить»): the file is
// written to a temporary folder and the system Files window opens at once in export mode — pick
// any folder, «Сохранить». 0.58: no silent copy anywhere (owner) — only where you choose.
- (void)saveDiagnostic:(NSString *)text name:(NSString *)name {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *err = nil;
    NSURL *tmpDir = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"meowtok-export"] isDirectory:YES];
    [fm createDirectoryAtURL:tmpDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *file = [tmpDir URLByAppendingPathComponent:name];
    [fm removeItemAtURL:file error:nil];
    BOOL saved = [text writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:&err];
    if (!saved) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Ошибка сохранения") subtitle:err.localizedDescription
                          actions:@[CLDL(@"Скопировать текст"), CLDL(@"Закрыть")] symbols:nil destructive:-1 onPick:^(NSInteger i) {
            if (i == 0) UIPasteboard.generalPasteboard.string = text;
        }];
        return;
    }
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForExportingURLs:@[file] asCopy:YES];
    picker.shouldShowFileExtensions = YES;
    CLDLog(@"export: opening Files to save %@", name);
    [CLDPickerHost present:picker from:self];
}
- (void)shareFile:(NSURL *)url {
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    vc.popoverPresentationController.sourceView = self.view;
    vc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMaxY(self.view.bounds) - 40, 1, 1);
    [self presentWhenFree:vc tries:0];   // a closing sheet made it silently fail now and then
}

#pragma mark - Обложки и конаты

- (NSString *)languageName {
    NSDictionary *n = @{@"en": @"English", @"ru": @"Русский", @"uk": @"Українська", @"be": @"Беларуская"};
    NSString *set = [CLDSettings.shared objectForKey:@"app.language"];
    NSString *name = n[CLDLang()] ?: @"English";
    if (![set isKindOfClass:NSString.class] || !n[set]) return [NSString stringWithFormat:@"%@ · %@", CLDL(@"как в TikTok"), name];
    return name;
}

// «Офлайн-видео» убрано из меню (0.54) — выбор теперь в самом экране TikTok «Видео офлайн»
// (CLDExtras.x, карточка-футер под списком TikTok).

// 0.70: where the new tab bar's «+» goes (tabbar.plus; CLDM3Hook.x).
- (NSArray<NSString *> *)plusModeNames {
    return @[CLDL(@"В таббаре"), CLDL(@"Скрыть"), CLDL(@"Сверху слева"), CLDL(@"Сверху справа")];
}
- (NSString *)plusModeName { return [self nameIn:[self plusModeNames] at:[CLDSettings.shared integerForKey:@"tabbar.plus"]]; }

// 0.71 (owner: «в настройках кнопки «+» сделай превью, где она будет»): a little phone for each
// choice — the top row (LIVE · tabs · search), the capsule tab bar, and the «+» where it goes.
- (UIImage *)plusPreviewImage:(NSInteger)mode {
    CLDTheme *t = CLDTheme.shared;
    CGSize sz = CGSizeMake(40, 56);
    return [[[UIGraphicsImageRenderer alloc] initWithSize:sz] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        UIColor *acc = t.accentBright, *muted = [t.textMuted colorWithAlphaComponent:0.6];
        CGRect phone = CGRectMake(2, 1, sz.width - 4, sz.height - 2);
        [[UIColor colorWithWhite:0 alpha:0.35] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:phone cornerRadius:7] fill];
        [[t.textMuted colorWithAlphaComponent:0.45] setStroke];
        UIBezierPath *edge = [UIBezierPath bezierPathWithRoundedRect:phone cornerRadius:7];
        edge.lineWidth = 1; [edge stroke];
        // top row: LIVE, two tab titles, search
        [muted setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(6, 6, 3.5, 3.5)] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(12, 6.5, 6, 2.5) cornerRadius:1.2] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(20, 6.5, 8, 2.5) cornerRadius:1.2] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(sz.width - 9.5, 6, 3.5, 3.5)] fill];
        // the capsule tab bar
        CGRect cap = CGRectMake(5, sz.height - 11, sz.width - 10, 7);
        [t.surface2 setFill];
        [[UIBezierPath bezierPathWithRoundedRect:cap cornerRadius:3.5] fill];
        NSInteger n = mode == 0 ? 5 : 4;
        CGFloat step = cap.size.width / n;
        for (NSInteger i = 0; i < n; i++) {
            CGFloat x = cap.origin.x + step * (i + 0.5);
            if (mode == 0 && i == 2) {
                [acc setFill];
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x - 3, cap.origin.y + 0.5, 6, 6) cornerRadius:2] fill];
                continue;
            }
            [muted setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 1.4, cap.origin.y + 2.1, 2.8, 2.8)] fill];
        }
        if (mode >= 2) {   // under LIVE (left) or search (right)
            CGFloat x = mode == 2 ? 5 : sz.width - 13;
            [acc setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x, 12.5, 8, 8)] fill];
            [t.bg setFill];
            [[UIBezierPath bezierPathWithRect:CGRectMake(x + 3.4, 14, 1.2, 5)] fill];
            [[UIBezierPath bezierPathWithRect:CGRectMake(x + 1.5, 15.9, 5, 1.2)] fill];
        }
    }];
}

- (NSArray<NSString *> *)designNames { return @[@"MeowTok", @"Liquid Glass", @"Nothing UI", CLDL(@"Новый год")]; }
// 0.85: a small preview of each design system for the picker.
- (UIImage *)designPreview:(NSInteger)i {
    if (i == CLDDesignNewYear) return CLDNewYearDesignTilePreview(CGSizeMake(30, 30));
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(30, 30)];
    UIColor *acc = CLDTheme.shared.accentBright;
    return [r imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        if (i == 1) {
            UIBezierPath *bg = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1, 7, 28, 16) cornerRadius:8];
            [[acc colorWithAlphaComponent:0.35] setFill]; [bg fill];
            [[UIColor colorWithWhite:1 alpha:0.75] setStroke]; bg.lineWidth = 1; [bg stroke];
            [[UIColor colorWithWhite:1 alpha:0.9] setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(4, 10, 12, 10) cornerRadius:5] fill];
        } else if (i == 2) {
            [UIColor.blackColor setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(1, 1, 28, 28) cornerRadius:7] fill];
            [UIColor.whiteColor setFill];
            for (int y = 0; y < 3; y++) for (int x = 0; x < 3; x++) [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(7 + x * 6, 7 + y * 6, 3.5, 3.5)] fill];
            [[CLDTheme colorFromHex:0xD71921] setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(21, 4, 5, 5)] fill];
        } else {
            [acc setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(1, 7, 28, 16) cornerRadius:8] fill];
            [[acc colorWithAlphaComponent:0.45] setFill];
            [UIColor.whiteColor setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(4, 10, 12, 10) cornerRadius:5] fill];
        }
    }];
}

extern UIImage *CLDCustomFramePreview(NSString *style, NSString *c1Hex, NSString *c2Hex, CGFloat size);
extern UIViewController *CLDMakePersonalFrameEditor(NSDictionary *existing, void (^onSaved)(NSDictionary *def));

- (void)pickMyFrame {
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<NSDictionary *> *avail = me ? [CLDRegistry.shared availableFramesForUID:me] : @[];
    BOOL canBuild = me && [CLDRegistry.shared canCreateOwnFrameForUID:me];
    if (!avail.count) {
        if (canBuild) {
            [self openOwnFrameBuilder];
            return;
        }
        [CLDSheet showActionsFrom:self title:CLDL(@"У вас нет рамок") subtitle:CLDL(@"Рамки выдаются через бота @m3owmeres и админ-панель.")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"sparkles"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    NSString *curFID = [CLDRegistry.shared frameIDForUID:me];
    NSMutableArray<NSString *> *opts = [NSMutableArray arrayWithObject:CLDL(@"Без рамки")];
    UIImage *offImg = [UIImage systemImageNamed:@"circle.dashed"] ?: [UIImage new];
    NSMutableArray<UIImage *> *imgs = [NSMutableArray arrayWithObject:offImg];
    NSInteger sel = curFID ? -1 : 0;
    for (NSUInteger i = 0; i < avail.count; i++) {
        NSDictionary *f = avail[i];
        NSString *fid = [f[@"id"] isKindOfClass:NSString.class] ? f[@"id"] : ([f[@"frame"] isKindOfClass:NSString.class] ? f[@"frame"] : @"");
        NSString *title = ([f[@"title"] isKindOfClass:NSString.class] && [f[@"title"] length]) ? f[@"title"] : (fid.length ? fid : CLDL(@"Рамка"));
        if ([f[@"own"] boolValue]) title = [NSString stringWithFormat:@"✦ %@", title];
        [opts addObject:title];
        UIImage *prev = CLDCustomFramePreview(f[@"style"], f[@"c1"], f[@"c2"], 34);
        [imgs addObject:prev ?: offImg];
        if (fid.length && [curFID isEqualToString:fid]) sel = (NSInteger)i + 1;
    }
    __weak typeof(self) ws = self;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Ваши рамки") options:opts images:imgs selected:sel onPick:^(NSInteger idx) {
        if (!ws || idx < 0 || (idx > 0 && idx - 1 >= (NSInteger)avail.count)) return;
        NSString *pick = idx == 0 ? @"_none" : (avail[(NSUInteger)(idx - 1)][@"id"] ?: avail[(NSUInteger)(idx - 1)][@"frame"]);
        [CLDRegistry.shared setLocalFramePick:pick];
        CLDSocialPublishMe(@{@"framePick": pick ?: @"_none"}, ^(BOOL ok, NSString *msg) {
            if (!ok && ![msg isEqualToString:@"bad framePick"]) [ws socialDone:ok msg:msg];
        });
        [ws rebuild];
    }];
}

- (void)openOwnFrameBuilder {
    NSString *me = [CLDRegistry.shared currentUID];
    if (!me || ![CLDRegistry.shared canCreateOwnFrameForUID:me]) return;
    NSDictionary *cur = [CLDRegistry.shared ownFrameForUID:me];
    __weak typeof(self) ws = self;
    UIViewController *ed = CLDMakePersonalFrameEditor(cur, ^(NSDictionary *def) {
        if (!ws) return;
        [CLDRegistry.shared setLocalOwnFrame:def];
        NSDictionary *payload = def.count
            ? @{@"ownFrame": def, @"framePick": @"_own"}
            : @{@"ownFrame": NSNull.null, @"framePick": NSNull.null};
        CLDSocialPublishMe(payload, ^(BOOL ok, NSString *msg) {
            if (!ok && ![msg isEqualToString:@"bad ownFrame"] && ![msg isEqualToString:@"no frame access"]) {
                [ws socialDone:ok msg:msg];
            }
        });
        [ws rebuild];
    });
    [self.navigationController pushViewController:ed animated:YES];
}

static UIView *CLDStyledNickView(NSString *text, UIFont *font, CLDUserStyle *st, UIColor *fallback) {
    UILabel *lbl = [UILabel new];
    lbl.text = text;
    lbl.font = font;
    lbl.numberOfLines = 1;
    lbl.lineBreakMode = NSLineBreakByTruncatingTail;
    [lbl sizeToFit];
    if (!st || !st.hasNickColor) {
        lbl.textColor = fallback;
        return lbl;
    }
    if (!st.nickGradient || st.nickHex == st.nickHex2) {
        lbl.textColor = [CLDTheme colorFromHex:st.nickHex];
        return lbl;
    }
    CGSize sz = CGSizeMake(ceil(lbl.bounds.size.width) + 2, ceil(lbl.bounds.size.height) + 2);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = UIScreen.mainScreen.scale;
    UIImage *gradText = [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        // Draw opaque white text glyphs first, then apply SourceIn so the gradient paints ONLY inside the letters.
        [text drawInRect:CGRectMake(0, 1, sz.width, sz.height) withAttributes:@{ NSFontAttributeName: font, NSForegroundColorAttributeName: UIColor.whiteColor }];
        CGContextSetBlendMode(ctx.CGContext, kCGBlendModeSourceIn);
        UIColor *c1 = [CLDTheme colorFromHex:st.nickHex], *c2 = [CLDTheme colorFromHex:st.nickHex2];
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        NSArray *cols = @[ (id)c1.CGColor, (id)c2.CGColor ];
        CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)cols, NULL);
        CGContextDrawLinearGradient(ctx.CGContext, g, CGPointMake(0, sz.height * 0.5), CGPointMake(sz.width, sz.height * 0.5), 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(sp);
    }];
    UIImageView *iv = [[UIImageView alloc] initWithImage:gradText];
    iv.contentMode = UIViewContentModeLeft;
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [iv.widthAnchor constraintEqualToConstant:sz.width],
        [iv.heightAnchor constraintEqualToConstant:sz.height],
    ]];
    return iv;
}

- (UIView *)buildMyBadgesPreviewCard {
    CLDTheme *t = CLDTheme.shared;
    CLDRegistry *r = CLDRegistry.shared;
    NSString *me = [r currentUID];
    NSString *handle = [r currentUsername] ?: @"meowtok";
    NSString *nick = nil;
    @try { id m = [r currentUserModel]; id n = [m respondsToSelector:@selector(nickname)] ? [m valueForKey:@"nickname"] : nil; if ([n isKindOfClass:NSString.class] && [(NSString *)n length]) nick = n; } @catch (__unused NSException *e) {}
    if (!nick.length) nick = handle;

    CLDUserStyle *st = me ? [r styleForUID:me] : nil;
    NSDictionary *frameInfo = me ? [r frameInfoForUID:me] : nil;
    NSArray<CLDBadgeDef *> *visBadges = st.badges ?: @[];

    CLDSurfaceView *card = [[CLDSurfaceView alloc] initWithRadius:22];
    card.elevated = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;

    // --- Profile preview row ---
    UIView *avBox = [UIView new];
    avBox.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *av = [UIView new];
    av.translatesAutoresizingMaskIntoConstraints = NO;
    av.backgroundColor = [t.accentBright colorWithAlphaComponent:0.20];
    av.layer.cornerRadius = 25;
    av.clipsToBounds = YES;
    UILabel *ini = [UILabel new];
    ini.translatesAutoresizingMaskIntoConstraints = NO;
    ini.text = nick.length ? [[nick substringToIndex:[nick rangeOfComposedCharacterSequenceAtIndex:0].length] uppercaseString] : @"M";
    ini.font = [t displayFontOfSize:20 weight:UIFontWeightHeavy];
    ini.textColor = t.accentBright;
    [av addSubview:ini];
    [NSLayoutConstraint activateConstraints:@[
        [ini.centerXAnchor constraintEqualToAnchor:av.centerXAnchor],
        [ini.centerYAnchor constraintEqualToAnchor:av.centerYAnchor],
    ]];

    if (frameInfo) {
        UIImageView *fr = [[UIImageView alloc] initWithImage:CLDCustomFramePreview(frameInfo[@"style"], frameInfo[@"c1"], frameInfo[@"c2"], 94)];
        fr.translatesAutoresizingMaskIntoConstraints = NO;
        fr.contentMode = UIViewContentModeScaleAspectFit;
        [avBox addSubview:fr];
        [NSLayoutConstraint activateConstraints:@[
            [fr.centerXAnchor constraintEqualToAnchor:avBox.centerXAnchor],
            [fr.centerYAnchor constraintEqualToAnchor:avBox.centerYAnchor],
            [fr.widthAnchor constraintEqualToConstant:90],
            [fr.heightAnchor constraintEqualToConstant:90],
        ]];
        if ([frameInfo[@"spin"] boolValue]) {
            CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            a.fromValue = @0; a.toValue = @(M_PI * 2); a.duration = 14; a.repeatCount = HUGE_VALF;
            if (@available(iOS 15.0, *)) a.preferredFrameRateRange = CAFrameRateRangeMake(15, 24, 24);
            [fr.layer addAnimation:a forKey:@"cld.prevSpin"];
        }
    }
    [avBox addSubview:av];
    [NSLayoutConstraint activateConstraints:@[
        [avBox.widthAnchor constraintEqualToConstant:58],
        [avBox.heightAnchor constraintEqualToConstant:58],
        [av.centerXAnchor constraintEqualToAnchor:avBox.centerXAnchor],
        [av.centerYAnchor constraintEqualToAnchor:avBox.centerYAnchor],
        [av.widthAnchor constraintEqualToConstant:50],
        [av.heightAnchor constraintEqualToConstant:50],
    ]];

    UIView *nickV = CLDStyledNickView(nick, [t displayFontOfSize:17 weight:UIFontWeightBold], st, t.textPrimary);
    nickV.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *nameLine = [[UIStackView alloc] initWithArrangedSubviews:@[nickV]];
    nameLine.translatesAutoresizingMaskIntoConstraints = NO;
    nameLine.axis = UILayoutConstraintAxisHorizontal;
    nameLine.alignment = UIStackViewAlignmentCenter;
    nameLine.spacing = 6;
    if (visBadges.count) {
        CLDBadgeView *bv = [CLDBadgeView new];
        [bv applyBadges:visBadges];
        CGFloat bw = [bv widthForHeight:19 maxWidth:130];
        bv.translatesAutoresizingMaskIntoConstraints = NO;
        [NSLayoutConstraint activateConstraints:@[
            [bv.widthAnchor constraintEqualToConstant:bw],
            [bv.heightAnchor constraintEqualToConstant:19],
        ]];
        [nameLine addArrangedSubview:bv];
    }

    UILabel *sub = [UILabel new];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.text = frameInfo ? [NSString stringWithFormat:@"@%@ · ✦ %@", handle, frameInfo[@"title"] ?: frameInfo[@"frame"]]
                         : [NSString stringWithFormat:@"@%@", handle];
    sub.font = [t bodyFontOfSize:12.5 weight:UIFontWeightMedium];
    sub.textColor = t.textMuted;

    // --- Divider ---
    UIView *div = [UIView new];
    div.translatesAutoresizingMaskIntoConstraints = NO;
    div.backgroundColor = [t.hairline colorWithAlphaComponent:0.55];

    // --- Comment preview row ---
    UIView *cAv = [UIView new];
    cAv.translatesAutoresizingMaskIntoConstraints = NO;
    cAv.backgroundColor = [t.accentBright colorWithAlphaComponent:0.18];
    cAv.layer.cornerRadius = 14;
    UILabel *cIni = [UILabel new];
    cIni.translatesAutoresizingMaskIntoConstraints = NO;
    cIni.text = ini.text;
    cIni.font = [t displayFontOfSize:12 weight:UIFontWeightBold];
    cIni.textColor = t.accentBright;
    [cAv addSubview:cIni];
    [NSLayoutConstraint activateConstraints:@[
        [cIni.centerXAnchor constraintEqualToAnchor:cAv.centerXAnchor],
        [cIni.centerYAnchor constraintEqualToAnchor:cAv.centerYAnchor],
    ]];

    UIView *cNick = CLDStyledNickView(nick, [t bodyFontOfSize:13.5 weight:UIFontWeightSemibold], st, t.textPrimary);
    cNick.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *cLine = [[UIStackView alloc] initWithArrangedSubviews:@[cNick]];
    cLine.translatesAutoresizingMaskIntoConstraints = NO;
    cLine.axis = UILayoutConstraintAxisHorizontal;
    cLine.alignment = UIStackViewAlignmentCenter;
    cLine.spacing = 5;
    if (visBadges.count) {
        CLDBadgeView *cbv = [CLDBadgeView new];
        [cbv applyBadges:visBadges];
        CGFloat cbw = [cbv widthForHeight:15 maxWidth:110];
        cbv.translatesAutoresizingMaskIntoConstraints = NO;
        [NSLayoutConstraint activateConstraints:@[
            [cbv.widthAnchor constraintEqualToConstant:cbw],
            [cbv.heightAnchor constraintEqualToConstant:15],
        ]];
        [cLine addArrangedSubview:cbv];
    }
    UILabel *cText = [UILabel new];
    cText.translatesAutoresizingMaskIntoConstraints = NO;
    cText.text = CLDL(@"Классное видео! Вот так тебя видят в комментариях ✨");
    cText.font = [t bodyFontOfSize:12.5 weight:UIFontWeightRegular];
    cText.textColor = [t.textPrimary colorWithAlphaComponent:0.86];
    cText.numberOfLines = 2;

    // --- Integrated 1-tap quick nick color strip right inside the preview card ---
    UIView *div2 = [UIView new];
    div2.translatesAutoresizingMaskIntoConstraints = NO;
    div2.backgroundColor = [t.hairline colorWithAlphaComponent:0.55];

    UIView *strip = [self buildQuickNickColorStrip];
    strip.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *cv = card.contentView;
    for (UIView *v in @[avBox, nameLine, sub, div, cAv, cLine, cText, div2, strip]) [cv addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [avBox.leadingAnchor constraintEqualToAnchor:cv.leadingAnchor constant:16],
        [avBox.topAnchor constraintEqualToAnchor:cv.topAnchor constant:18],

        [nameLine.leadingAnchor constraintEqualToAnchor:avBox.trailingAnchor constant:12],
        [nameLine.topAnchor constraintEqualToAnchor:avBox.topAnchor constant:8],
        [nameLine.trailingAnchor constraintLessThanOrEqualToAnchor:cv.trailingAnchor constant:-16],

        [sub.leadingAnchor constraintEqualToAnchor:nameLine.leadingAnchor],
        [sub.topAnchor constraintEqualToAnchor:nameLine.bottomAnchor constant:3],
        [sub.trailingAnchor constraintLessThanOrEqualToAnchor:cv.trailingAnchor constant:-16],

        [div.topAnchor constraintEqualToAnchor:avBox.bottomAnchor constant:14],
        [div.leadingAnchor constraintEqualToAnchor:cv.leadingAnchor constant:16],
        [div.trailingAnchor constraintEqualToAnchor:cv.trailingAnchor constant:-16],
        [div.heightAnchor constraintEqualToConstant:0.5],

        [cAv.leadingAnchor constraintEqualToAnchor:cv.leadingAnchor constant:18],
        [cAv.topAnchor constraintEqualToAnchor:div.bottomAnchor constant:12],
        [cAv.widthAnchor constraintEqualToConstant:28],
        [cAv.heightAnchor constraintEqualToConstant:28],

        [cLine.leadingAnchor constraintEqualToAnchor:cAv.trailingAnchor constant:10],
        [cLine.topAnchor constraintEqualToAnchor:cAv.topAnchor constant:-1],
        [cLine.trailingAnchor constraintLessThanOrEqualToAnchor:cv.trailingAnchor constant:-16],

        [cText.leadingAnchor constraintEqualToAnchor:cLine.leadingAnchor],
        [cText.topAnchor constraintEqualToAnchor:cLine.bottomAnchor constant:2],
        [cText.trailingAnchor constraintEqualToAnchor:cv.trailingAnchor constant:-16],

        [div2.topAnchor constraintEqualToAnchor:cText.bottomAnchor constant:12],
        [div2.leadingAnchor constraintEqualToAnchor:cv.leadingAnchor constant:16],
        [div2.trailingAnchor constraintEqualToAnchor:cv.trailingAnchor constant:-16],
        [div2.heightAnchor constraintEqualToConstant:0.5],

        [strip.topAnchor constraintEqualToAnchor:div2.bottomAnchor constant:6],
        [strip.leadingAnchor constraintEqualToAnchor:cv.leadingAnchor],
        [strip.trailingAnchor constraintEqualToAnchor:cv.trailingAnchor],
        [strip.bottomAnchor constraintEqualToAnchor:cv.bottomAnchor constant:-6],
    ]];
    return card;
}

- (UIView *)buildQuickNickColorStrip {
    CLDTheme *t = CLDTheme.shared;
    NSString *cur = CLDSocialMe([CLDRegistry.shared currentUID])[@"color"];
    if (![cur isKindOfClass:NSString.class]) cur = @"";

    UIView *wrap = [UIView new];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    UIScrollView *sv = [UIScrollView new];
    sv.translatesAutoresizingMaskIntoConstraints = NO;
    sv.showsHorizontalScrollIndicator = NO;
    [wrap addSubview:sv];
    [NSLayoutConstraint activateConstraints:@[
        [sv.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:6],
        [sv.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-6],
        [sv.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
        [sv.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        [sv.heightAnchor constraintEqualToConstant:34],
    ]];

    UIStackView *row = [UIStackView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10;
    row.alignment = UIStackViewAlignmentCenter;
    [sv addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:sv.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:sv.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:sv.leadingAnchor constant:14],
        [row.trailingAnchor constraintEqualToAnchor:sv.trailingAnchor constant:-14],
        [row.heightAnchor constraintEqualToAnchor:sv.heightAnchor],
    ]];

    NSArray<NSString *> *hexes = [self paletteHex];
    BOOL gradOn = [CLDRegistry.shared nickGradientOn] && [CLDRegistry.shared badgeDefsForUID:[CLDRegistry.shared currentUID]].count > 0;
    for (NSUInteger i = 0; i < hexes.count; i++) {
        NSString *h = hexes[i];
        BOOL sel = !gradOn && [cur.uppercaseString isEqualToString:h.uppercaseString];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.translatesAutoresizingMaskIntoConstraints = NO;
        b.tag = (NSInteger)i;
        b.layer.name = @"cld.swatch";
        b.layer.cornerRadius = 15;
        b.layer.borderWidth = sel ? 2.4 : 1.0;
        b.layer.borderColor = (sel ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.22]).CGColor;
        if (h.length) {
            b.backgroundColor = [CLDTheme colorFromHex:(uint32_t)strtoul(h.UTF8String + 1, NULL, 16)];
        } else {
            b.backgroundColor = t.surface2;
            [b setImage:[UIImage systemImageNamed:@"nosign" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
            b.tintColor = t.textMuted;
        }
        [b addTarget:self action:@selector(quickNickColorTapped:) forControlEvents:UIControlEventTouchUpInside];
        [NSLayoutConstraint activateConstraints:@[
            [b.widthAnchor constraintEqualToConstant:30],
            [b.heightAnchor constraintEqualToConstant:30],
        ]];
        [row addArrangedSubview:b];
    }
    // Custom color picker button at end
    UIButton *more = [UIButton buttonWithType:UIButtonTypeCustom];
    more.translatesAutoresizingMaskIntoConstraints = NO;
    more.tag = 999;
    more.backgroundColor = t.surface2;
    more.layer.cornerRadius = 15;
    more.layer.borderWidth = 1.0;
    more.layer.borderColor = [t.accentBright colorWithAlphaComponent:0.45].CGColor;
    [more setImage:[UIImage systemImageNamed:@"eyedropper" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    more.tintColor = t.accentBright;
    [more addTarget:self action:@selector(quickNickColorTapped:) forControlEvents:UIControlEventTouchUpInside];
    [NSLayoutConstraint activateConstraints:@[
        [more.widthAnchor constraintEqualToConstant:30],
        [more.heightAnchor constraintEqualToConstant:30],
    ]];
    [row addArrangedSubview:more];
    return wrap;
}

- (void)quickNickColorTapped:(UIButton *)b {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (b.tag == 999) {
        [self pickColorForKey:@"_nickColor" title:CLDL(@"Цвет ника")];
        return;
    }
    NSArray<NSString *> *hexes = [self paletteHex];
    if (b.tag < 0 || b.tag >= (NSInteger)hexes.count) return;
    NSString *h = hexes[(NSUInteger)b.tag];
    if (h.length && [CLDRegistry.shared nickGradientOn]) {
        [CLDRegistry.shared setNickGradientOn:NO];
    }
    __weak typeof(self) ws = self;
    CLDSocialPublishMe(@{@"color": h.length ? h : NSNull.null, @"grad": @([CLDRegistry.shared nickGradientOn])},
                       ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
    [self rebuild];
}

- (UIView *)buildStreakStatusCard {
    CLDTheme *t = CLDTheme.shared;
    CLDStreak *st = CLDStreak.shared;
    __weak typeof(self) ws = self;
    NSArray<CLDStreakContactEntry *> *entries = st.currentEntries ?: @[];
    NSUInteger needMe = 0, doneToday = 0;
    NSInteger maxDays = 0;
    for (CLDStreakContactEntry *e in entries) {
        if (e.days > maxDays) maxDays = e.days;
        if (e.status == CLDStreakDialogStatusNeedsMyMessage) needMe++;
        else if (e.status == CLDStreakDialogStatusActiveToday || e.status == CLDStreakDialogStatusConfirmedExtended || e.status == CLDStreakDialogStatusSentToday || e.status == CLDStreakDialogStatusAlreadyWroteToday) doneToday++;
    }

    UIStackView *root = [UIStackView new];
    root.axis = UILayoutConstraintAxisVertical;
    root.spacing = 14;
    root.translatesAutoresizingMaskIntoConstraints = NO;

    // 1. Top live status badges bar (left: max streak pill; right: schedule mode pill)
    BOOL nothing = (t.design == CLDDesignNothing);
    UIColor *tone = nothing ? t.textPrimary : t.accentBright;
    UIView *badgeRow = [UIView new];
    badgeRow.translatesAutoresizingMaskIntoConstraints = NO;
    [badgeRow.heightAnchor constraintEqualToConstant:30].active = YES;

    UIView *leftPill = [UIView new];
    leftPill.translatesAutoresizingMaskIntoConstraints = NO;
    leftPill.backgroundColor = [tone colorWithAlphaComponent:(nothing ? 0.08 : 0.16)];
    leftPill.layer.cornerRadius = 15;
    leftPill.layer.cornerCurve = kCACornerCurveContinuous;
    leftPill.layer.borderWidth = 1.0;
    leftPill.layer.borderColor = (nothing ? t.hairline : [t.accentBright colorWithAlphaComponent:0.32]).CGColor;

    UIImageView *flameIc = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"flame.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]]];
    flameIc.tintColor = tone;
    flameIc.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *daysLbl = [UILabel new];
    daysLbl.translatesAutoresizingMaskIntoConstraints = NO;
    daysLbl.text = maxDays > 0
        ? [NSString stringWithFormat:CLDL(@"%ld дн. макс."), (long)maxDays]
        : [NSString stringWithFormat:CLDL(@"%lu активных"), (unsigned long)st.liveUIDs.count];
    daysLbl.font = [t displayFontOfSize:12.5 weight:UIFontWeightBold];
    daysLbl.textColor = t.textPrimary;
    [leftPill addSubview:flameIc]; [leftPill addSubview:daysLbl];
    [NSLayoutConstraint activateConstraints:@[
        [flameIc.leadingAnchor constraintEqualToAnchor:leftPill.leadingAnchor constant:10],
        [flameIc.centerYAnchor constraintEqualToAnchor:leftPill.centerYAnchor],
        [daysLbl.leadingAnchor constraintEqualToAnchor:flameIc.trailingAnchor constant:5],
        [daysLbl.trailingAnchor constraintEqualToAnchor:leftPill.trailingAnchor constant:-12],
        [daysLbl.centerYAnchor constraintEqualToAnchor:leftPill.centerYAnchor],
    ]];

    UILabel *rightPill = [UILabel new];
    rightPill.translatesAutoresizingMaskIntoConstraints = NO;
    NSString *modeWord = (st.contentType == CLDStreakContentTypeSticker) ? CLDL(@"стикер") : CLDL(@"текст");
    NSString *timeWord = st.anyTime ? CLDL(@"любое") : [NSString stringWithFormat:@"%02ld:%02ld", (long)st.scheduledHour, (long)st.scheduledMinute];
    rightPill.text = [NSString stringWithFormat:@"  %@ · %@  ", modeWord, timeWord];
    rightPill.font = [t displayFontOfSize:12 weight:UIFontWeightBold];
    rightPill.textColor = nothing ? t.bg : (t.accentPillFg ?: t.bg);
    rightPill.backgroundColor = nothing ? t.textPrimary : (t.accentPillBg ?: t.accentBright);
    rightPill.layer.cornerRadius = 14;
    rightPill.layer.cornerCurve = kCACornerCurveContinuous;
    rightPill.clipsToBounds = YES;

    [badgeRow addSubview:leftPill]; [badgeRow addSubview:rightPill];
    [NSLayoutConstraint activateConstraints:@[
        [leftPill.leadingAnchor constraintEqualToAnchor:badgeRow.leadingAnchor],
        [leftPill.topAnchor constraintEqualToAnchor:badgeRow.topAnchor],
        [leftPill.bottomAnchor constraintEqualToAnchor:badgeRow.bottomAnchor],
        [rightPill.trailingAnchor constraintEqualToAnchor:badgeRow.trailingAnchor],
        [rightPill.centerYAnchor constraintEqualToAnchor:badgeRow.centerYAnchor],
        [rightPill.heightAnchor constraintEqualToConstant:28],
        [leftPill.trailingAnchor constraintLessThanOrEqualToAnchor:rightPill.leadingAnchor constant:-8],
    ]];
    [root addArrangedSubview:badgeRow];

    // 2. Hero Master Toggle Card
    CLDSurfaceView *masterCard = [[CLDSurfaceView alloc] initWithRadius:24];
    masterCard.elevated = YES;
    masterCard.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *mc = masterCard.contentView;

    CLDSparkChip *chip = [[CLDSparkChip alloc] initWithSymbol:@"flame.fill" soft:NO];
    chip.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *mTitle = [UILabel new];
    mTitle.text = CLDL(@"Автоогонёк");
    mTitle.font = [t displayFontOfSize:17 weight:UIFontWeightBold];
    mTitle.textColor = t.textPrimary;
    mTitle.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *mSub = [UILabel new];
    mSub.text = CLDL(@"Продлевает за вас каждый день");
    mSub.font = [t bodyFontOfSize:12.5 weight:UIFontWeightRegular];
    mSub.textColor = t.textMuted;
    mSub.translatesAutoresizingMaskIntoConstraints = NO;

    CLDSealToggle *sw = [CLDSealToggle new];
    sw.on = st.isEnabled;
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    __weak CLDSealToggle *wsw = sw;
    [sw addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        [CLDSettings.shared setBool:wsw.isOn forKey:@"feature.streak"];
    }] forControlEvents:UIControlEventValueChanged];

    for (UIView *v in @[chip, mTitle, mSub, sw]) [mc addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [mc.heightAnchor constraintEqualToConstant:72],
        [chip.leadingAnchor constraintEqualToAnchor:mc.leadingAnchor constant:16],
        [chip.centerYAnchor constraintEqualToAnchor:mc.centerYAnchor],
        [chip.widthAnchor constraintEqualToConstant:42],
        [chip.heightAnchor constraintEqualToConstant:42],

        [sw.trailingAnchor constraintEqualToAnchor:mc.trailingAnchor constant:-16],
        [sw.centerYAnchor constraintEqualToAnchor:mc.centerYAnchor],
        [sw.widthAnchor constraintEqualToConstant:54],
        [sw.heightAnchor constraintEqualToConstant:34],

        [mTitle.leadingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:12],
        [mTitle.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-8],
        [mTitle.bottomAnchor constraintEqualToAnchor:mc.centerYAnchor constant:-1],

        [mSub.leadingAnchor constraintEqualToAnchor:mTitle.leadingAnchor],
        [mSub.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-8],
        [mSub.topAnchor constraintEqualToAnchor:mc.centerYAnchor constant:2],
    ]];
    [root addArrangedSubview:masterCard];

    // 3. «Как продлевать?» Split 2-column Bento action cards (Кому? | Время)
    UIView *howLbl = [self groupLabel:CLDL(@"Как продлевать?")];
    [root addArrangedSubview:howLbl];
    [root setCustomSpacing:8 afterView:howLbl];

    CLDBentoActionCard *whoCard = [[CLDBentoActionCard alloc]
        initWithSymbol:@"person.2.fill"
                 title:CLDL(@"Кому?")
                 value:[NSString stringWithFormat:CLDL(@"%lu из %lu"), (unsigned long)st.consentCount, (unsigned long)st.liveUIDs.count]];
    whoCard.onTap = ^{ [ws showStreakPeople]; };

    CLDBentoActionCard *timeCard = [[CLDBentoActionCard alloc]
        initWithSymbol:@"clock.fill"
                 title:CLDL(@"Время")
                 value:(st.anyTime ? CLDL(@"Любое") : [NSString stringWithFormat:@"%02ld:%02ld", (long)st.scheduledHour, (long)st.scheduledMinute])];
    timeCard.onTap = ^{ [CLDTimeWheel showFrom:ws done:^{ [ws rebuild]; }]; };

    UIStackView *splitRow = [[UIStackView alloc] initWithArrangedSubviews:@[whoCard, timeCard]];
    splitRow.axis = UILayoutConstraintAxisHorizontal;
    splitRow.distribution = UIStackViewDistributionFillEqually;
    splitRow.spacing = 10;
    [root addArrangedSubview:splitRow];

    // 4. «Что отправлять?» Inline sliding segmented pill (Стикер | Текст)
    UIView *whatLbl = [self groupLabel:CLDL(@"Что отправлять?")];
    [root addArrangedSubview:whatLbl];
    [root setCustomSpacing:8 afterView:whatLbl];

    NSInteger curType = (st.contentType == CLDStreakContentTypeSticker) ? 0 : 1;
    CLDSegments *typeSeg = [[CLDSegments alloc] initWithLabels:@[CLDL(@"Стикер"), CLDL(@"Текст")] chosen:curType];
    typeSeg.translatesAutoresizingMaskIntoConstraints = NO;
    [typeSeg.heightAnchor constraintEqualToConstant:44].active = YES;
    typeSeg.onPick = ^(NSInteger idx) {
        CLDStreak.shared.contentType = (idx == 0) ? CLDStreakContentTypeSticker : CLDStreakContentTypeText;
        [ws setNeedsRebuild];
    };
    [root addArrangedSubview:typeSeg];

    // 5. Compact 3-stat strip + 1-tap instant check button
    CLDSurfaceView *statsCard = [[CLDSurfaceView alloc] initWithRadius:22];
    statsCard.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *sc = statsCard.contentView;

    UIStackView *stats = [UIStackView new];
    stats.translatesAutoresizingMaskIntoConstraints = NO;
    stats.axis = UILayoutConstraintAxisHorizontal;
    stats.distribution = UIStackViewDistributionFillEqually;
    stats.spacing = 8;

    UIView *(^mkStat)(NSString *, NSString *, UIColor *) = ^UIView *(NSString *val, NSString *cap, UIColor *col) {
        UIView *box = [UIView new];
        box.backgroundColor = [t.surface2 ?: t.bg colorWithAlphaComponent:0.85];
        box.layer.cornerRadius = 14;
        box.layer.cornerCurve = kCACornerCurveContinuous;
        UILabel *v = [UILabel new];
        v.translatesAutoresizingMaskIntoConstraints = NO;
        v.text = val;
        v.font = [t displayFontOfSize:17 weight:UIFontWeightHeavy];
        v.textColor = col;
        v.textAlignment = NSTextAlignmentCenter;
        UILabel *c = [UILabel new];
        c.translatesAutoresizingMaskIntoConstraints = NO;
        c.text = cap;
        c.font = [t bodyFontOfSize:11 weight:UIFontWeightMedium];
        c.textColor = t.textMuted;
        c.textAlignment = NSTextAlignmentCenter;
        [box addSubview:v]; [box addSubview:c];
        [NSLayoutConstraint activateConstraints:@[
            [v.topAnchor constraintEqualToAnchor:box.topAnchor constant:8],
            [v.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:4],
            [v.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-4],
            [c.topAnchor constraintEqualToAnchor:v.bottomAnchor constant:2],
            [c.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:4],
            [c.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-4],
            [c.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-8],
        ]];
        return box;
    };
    [stats addArrangedSubview:mkStat([NSString stringWithFormat:@"%lu", (unsigned long)needMe], CLDL(@"Ждут меня"), needMe > 0 ? UIColor.systemOrangeColor : t.textPrimary)];
    [stats addArrangedSubview:mkStat([NSString stringWithFormat:@"%lu", (unsigned long)doneToday], CLDL(@"Продлено"), [CLDTheme colorFromHex:0x34D399])];
    [stats addArrangedSubview:mkStat([NSString stringWithFormat:@"%lu/%lu", (unsigned long)st.consentCount, (unsigned long)st.liveUIDs.count], CLDL(@"Выбрано"), t.accentBright)];

    UIButton *runBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    runBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [runBtn setTitle:CLDL(@"Проверить и продлить сейчас") forState:UIControlStateNormal];
    [runBtn setImage:[UIImage systemImageNamed:@"flame.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
    runBtn.titleLabel.font = [t displayFontOfSize:14.5 weight:UIFontWeightBold];
    runBtn.tintColor = nothing ? t.bg : t.accentPillFg;
    [runBtn setTitleColor:(nothing ? t.bg : t.accentPillFg) forState:UIControlStateNormal];
    runBtn.backgroundColor = nothing ? t.textPrimary : t.accentPillBg;
    runBtn.layer.cornerRadius = 16;
    runBtn.layer.cornerCurve = kCACornerCurveContinuous;
    runBtn.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 6);
    [runBtn addTarget:self action:@selector(runStreakCheckNow:) forControlEvents:UIControlEventTouchUpInside];

    [sc addSubview:stats]; [sc addSubview:runBtn];
    [NSLayoutConstraint activateConstraints:@[
        [stats.topAnchor constraintEqualToAnchor:sc.topAnchor constant:12],
        [stats.leadingAnchor constraintEqualToAnchor:sc.leadingAnchor constant:12],
        [stats.trailingAnchor constraintEqualToAnchor:sc.trailingAnchor constant:-12],
        [runBtn.topAnchor constraintEqualToAnchor:stats.bottomAnchor constant:10],
        [runBtn.leadingAnchor constraintEqualToAnchor:sc.leadingAnchor constant:12],
        [runBtn.trailingAnchor constraintEqualToAnchor:sc.trailingAnchor constant:-12],
        [runBtn.heightAnchor constraintEqualToConstant:42],
        [runBtn.bottomAnchor constraintEqualToAnchor:sc.bottomAnchor constant:-12],
    ]];
    [root addArrangedSubview:statsCard];

    return root;
}

- (void)runStreakCheckNow:(UIButton *)btn {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    btn.enabled = NO;
    [btn setTitle:CLDL(@"Проверяю огоньки…") forState:UIControlStateNormal];
    __weak typeof(self) ws = self;
    [CLDStreak.shared runScheduledPassIsManual:YES dryRun:NO completion:^(NSDictionary *summary) {
        CLDSettingsViewController *s = ws;
        if (!s) return;
        NSUInteger el = [summary[@"eligible"] unsignedIntegerValue];
        NSUInteger ac = [summary[@"active"] unsignedIntegerValue];
        NSUInteger tot = [summary[@"total"] unsignedIntegerValue];
        NSString *msg = el > 0
            ? [NSString stringWithFormat:CLDL(@"В очередь на продление: %lu · уже активны: %lu (всего серий: %lu)"), (unsigned long)el, (unsigned long)ac, (unsigned long)tot]
            : [NSString stringWithFormat:CLDL(@"Все выбранные огоньки уже продлены или ждут ответа (всего серий: %lu)"), (unsigned long)tot];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        [CLDSheet showActionsFrom:s title:CLDL(@"Проверка завершена") subtitle:msg actions:@[CLDL(@"Понятно")]
                          symbols:@[@"flame.fill"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        [s rebuild];
    }];
}

- (void)pickStreakText {
    __weak typeof(self) ws = self;
    NSArray<NSString *> *presets = @[@"🔥", @"привет 🔥", @"огонёк 🔥", @"❤️ | 🔥 | ✨", CLDL(@"Свой текст…")];
    id rawCur = [CLDSettings.shared objectForKey:@"streak.text"];
    NSString *cur = ([rawCur isKindOfClass:NSString.class] && [(NSString *)rawCur length]) ? rawCur : @"🔥";
    NSUInteger selIdx = [presets indexOfObject:cur];
    [CLDSheet showOptionsFrom:self title:CLDL(@"Текст огонька") options:presets swatches:nil selected:(selIdx == NSNotFound ? -1 : (NSInteger)selIdx) onPick:^(NSInteger i) {
        if (!ws || i < 0 || i >= (NSInteger)presets.count) return;
        if (i == (NSInteger)presets.count - 1) {
            [CLDSheet showTextFieldFrom:ws title:CLDL(@"Текст огонька") placeholder:CLDL(@"варианты через | — выбирается случайный")
                                   text:cur onDone:^(NSString *text) {
                NSString *t = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                [CLDSettings.shared setObject:(t.length ? t : @"🔥") forKey:@"streak.text"];
                [ws setNeedsRebuild];
            }];
            return;
        }
        [CLDSettings.shared setObject:presets[(NSUInteger)i] forKey:@"streak.text"];
        [ws setNeedsRebuild];
    }];
}

#pragma mark - Мой ник и мои значки (me.json)

- (NSArray<NSString *> *)paletteHex { return @[@"", @"#FF453A", @"#FF9F0A", @"#FFD60A", @"#30D158", @"#64D2FF", @"#0A84FF", @"#BF5AF2", @"#FF6FB5"]; }
- (NSArray<NSString *> *)paletteNames {
    return @[CLDL(@"Обычный"), CLDL(@"Красный"), CLDL(@"Оранжевый"), CLDL(@"Жёлтый"), CLDL(@"Зелёный"), CLDL(@"Голубой"), CLDL(@"Синий"), CLDL(@"Фиолетовый"), CLDL(@"Розовый")];
}

- (NSString *)myColorName {
    NSString *c = CLDSocialMe([CLDRegistry.shared currentUID])[@"color"];
    if (![c isKindOfClass:NSString.class] || !c.length) return CLDL(@"Обычный");
    NSUInteger i = [[self paletteHex] indexOfObject:c.uppercaseString];
    return i == NSNotFound ? c : [self paletteNames][i];
}

- (void)socialDone:(BOOL)ok msg:(NSString *)msg {
    __weak typeof(self) ws = self;
    [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
    if (!ok && CLDSocialLastWasOtherDevice()) {
        // 2.1.9: the account is held by another device (or another install): ask for the binding, or take the code.
        [CLDSheet showActionsFrom:self title:CLDL(@"Аккаунт на другом устройстве") subtitle:msg
                          actions:@[CLDL(@"Попросить перепривязку"), CLDL(@"Ввести код с другого устройства"), CLDL(@"Закрыть")]
                          symbols:@[@"arrow.triangle.2.circlepath", @"keyboard", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
            if (i == 1) { [ws enterTransferCode]; return; }
            if (i != 0) return;
            CLDSocialRequestRebind(^(BOOL sent, NSString *m) {
                [CLDSheet showActionsFrom:ws title:sent ? CLDL(@"Запрос отправлен") : CLDL(@"Не получилось")
                                 subtitle:sent ? CLDL(@"Админы MeowTok увидят его в Telegram-боте. Когда привяжут, просто повтори изменение. Если ждать не хочется, напиши в бот @m3owmeres.") : m
                                  actions:@[CLDL(@"Понятно")] symbols:@[sent ? @"paperplane" : @"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger k) {}];
            });
        }];
    } else if (!ok) {
        static CFAbsoluteTime lastErrAt = 0;
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        // Throttle & avoid stacking error sheets on top of an already visible sheet or picker.
        if (now - lastErrAt >= 3.0 && !self.presentedViewController) {
            lastErrAt = now;
            [CLDSheet showActionsFrom:self title:CLDL(@"Не получилось") subtitle:msg actions:@[CLDL(@"Ок")] symbols:@[@"exclamationmark.triangle"]
                          destructive:-1 onPick:^(__unused NSInteger i) {}];
        }
    }
    [self rebuild];
}

- (void)pickMyColor {
    NSMutableArray *sw = [NSMutableArray arrayWithObject:UIColor.clearColor];
    for (NSString *h in [[self paletteHex] subarrayWithRange:NSMakeRange(1, [self paletteHex].count - 1)]) [sw addObject:[CLDTheme colorFromHex:(uint32_t)strtoul(h.UTF8String + 1, NULL, 16)]];
    NSMutableArray *names = [[self paletteNames] mutableCopy];
    [names addObject:CLDL(@"Свой (#RRGGBB)…")];
    [sw addObject:UIColor.grayColor];
    __weak typeof(self) ws = self;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Цвет ника") options:names swatches:sw selected:-1 onPick:^(NSInteger i) {
        if (i < 0 || i >= (NSInteger)names.count) return;
        if (i == (NSInteger)names.count - 1) {
            // 0.84 (owner: «при выборе своего цвета ника — палитра, а то сейчас всё зависает»).
            [ws pickColorForKey:@"_nickColor" title:CLDL(@"Цвет ника")];
            return;
        }
        NSString *h = [ws paletteHex][(NSUInteger)i];
        if (h.length && [CLDRegistry.shared nickGradientOn]) {
            [CLDRegistry.shared setNickGradientOn:NO];
        }
        CLDSocialPublishMe(@{@"color": h.length ? h : NSNull.null, @"grad": @([CLDRegistry.shared nickGradientOn])},
                           ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        [ws rebuild];
    }];
}

// 0.73 (owner: «я отключаю значки, но остальные всё равно их видят»): the hidden ones were hidden on
// this phone only. The badges shown go to me.json as the order, marked "_v" = «exactly these» — every
// meowtok (0.73+) then shows only those, in that order. (The badges server takes "order" as it is.)
- (NSArray<NSString *> *)visibleBadgeOrder {
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *defs = me ? [CLDRegistry.shared badgeDefsForUID:me] : @[];
    NSArray *have = CLDSocialMe(me)[@"order"];
    if ([have isKindOfClass:NSArray.class])
        defs = [defs sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(CLDBadgeDef *a, CLDBadgeDef *b) {
            NSUInteger ia = [have indexOfObject:a.bid], ib = [have indexOfObject:b.bid];
            return ia == ib ? NSOrderedSame : ia < ib ? NSOrderedAscending : NSOrderedDescending;
        }];
    NSMutableArray *out = [NSMutableArray array];
    for (CLDBadgeDef *d in defs) if (![CLDRegistry.shared isBadgeHidden:d.bid] && out.count < 29) [out addObject:d.bid];
    [out addObject:@"_v"];
    return out;
}
- (void)publishVisibleBadges {
    __weak typeof(self) ws = self;
    CLDSocialPublishMe(@{@"order": [self visibleBadgeOrder]}, ^(BOOL ok, NSString *msg) { if (!ok) [ws socialDone:ok msg:msg]; });
}

- (void)pickMyOrder {
    NSArray<CLDBadgeDef *> *defs = [CLDRegistry.shared badgeDefsForUID:[CLDRegistry.shared currentUID]];
    if (defs.count < 2) return;
    // The order the server already has first, then the rest.
    NSArray *have = CLDSocialMe([CLDRegistry.shared currentUID])[@"order"];
    if ([have isKindOfClass:NSArray.class])
        defs = [defs sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(CLDBadgeDef *a, CLDBadgeDef *b) {
            NSUInteger ia = [have indexOfObject:a.bid], ib = [have indexOfObject:b.bid];
            return ia == ib ? NSOrderedSame : ia < ib ? NSOrderedAscending : NSOrderedDescending;
        }];
    __weak typeof(self) ws = self;
    CLDShowBadgeOrder(self, defs, ^(NSArray<NSString *> *order) {
        NSMutableArray *vis = [NSMutableArray array];   // the hidden ones stay hidden for everyone (0.73)
        for (NSString *b in order) if (![CLDRegistry.shared isBadgeHidden:b] && vis.count < 29) [vis addObject:b];
        [vis addObject:@"_v"];
        CLDSocialPublishMe(@{@"order": vis}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
    });
}

// 2.1.29: the creator badge's gradient — two colours one after the other, or the catalog's back.
- (void)editOwnerGradient {
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Градиент бейджа создателя") subtitle:CLDL(@"Облачко, ник и частицы бейджа создателя в двух твоих цветах. Видят все.")
                      actions:@[CLDL(@"Выбрать два цвета"), CLDL(@"Как было"), CLDL(@"Закрыть")]
                      symbols:@[@"paintpalette", @"arrow.uturn.backward", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
        if (i == 0) {
            ws.gradFirst = nil;
            [ws whenNoSheet:^{ [ws pickColorForKey:@"_ownerGrad" title:CLDL(@"Первый цвет градиента")]; } tries:0];
        } else if (i == 1) {
            [CLDRegistry.shared setPickedGradient:@"owner"];
            [CLDRegistry.shared setNickGradientOn:YES];
            CLDSocialPublishMe(@{@"ownerGrad": NSNull.null, @"grad": @YES, @"gp": @"owner"}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
            [ws rebuild];
        }
    }];
}

// The holder edits their own custom badge: name (never a catalog badge's), description, picture.
- (void)editMyCustom {
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *customs = me ? [CLDRegistry.shared customDefsForUID:me] : @[];
    if (!customs.count) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Мой кастомный бейдж") subtitle:CLDL(@"Кастомный бейдж выдаёт создатель meowtok. Когда он у тебя появится, здесь можно будет поменять его название, описание и картинку.")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"info.circle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    CLDBadgeDef *d = customs.firstObject;
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:d.title subtitle:CLDL(@"Кастомный бейдж: видят все. Нельзя назвать его как обычные бейджи.")
                      actions:@[CLDL(@"Название и описание"), CLDL(@"Картинка"), CLDL(@"Градиент из двух цветов"), CLDL(@"Закрыть")]
                      symbols:@[@"pencil", @"photo", @"paintpalette", @"xmark"]
                  destructive:-1 onPick:^(NSInteger i) {
        if (i == 2) {   // 2.1.4 (owner): two colours, picked one after the other
            ws.gradBadge = d;
            ws.gradFirst = nil;
            [ws whenNoSheet:^{ [ws pickColorForKey:@"_badgeGrad" title:CLDL(@"Первый цвет градиента")]; } tries:0];
            return;
        }
        if (i == 0) {
            [CLDSheet showTextFieldFrom:ws title:CLDL(@"Название бейджа") placeholder:CLDL(@"до 32 символов") text:d.title onDone:^(NSString *title) {
                [CLDSheet showTextFieldFrom:ws title:CLDL(@"Описание") placeholder:CLDL(@"за что выдан") text:d.desc onDone:^(NSString *desc) {
                    CLDSocialPublishMe(@{@"custom": @{d.bid: @{@"title": title ?: @"", @"desc": desc ?: @""}}},
                                       ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
                }];
            }];
        } else if (i == 1) {
            [ws whenNoSheet:^{ [ws pickCustomBadgePicture:d]; } tries:0];
        }
    }];
}

// 0.77 (owner: «добавь возможность к кастом бейджам добавлять картинку с прозрачным фоном»): the
// picture keeps its alpha all the way — from the gallery the ORIGINAL file is read (a PNG / HEIC with
// transparency stays so; the old thumbnail came flattened), a PNG can come from «Файлы», or the
// background is cut away on the phone (Vision, iOS 17+). A transparent picture is fitted, not cropped.
- (void)pickCustomBadgePicture:(CLDBadgeDef *)d {
    __weak typeof(self) ws = self;
    BOOL lift = NSClassFromString(@"VNGenerateForegroundInstanceMaskRequest") != nil;
    NSMutableArray *acts = [NSMutableArray arrayWithArray:@[CLDL(@"Из галереи"), CLDL(@"PNG из «Файлов»")]];
    NSMutableArray *syms = [NSMutableArray arrayWithArray:@[@"photo", @"doc"]];
    if (lift) { [acts addObject:CLDL(@"Из галереи без фона")]; [syms addObject:@"person.crop.square.filled.and.at.rectangle"]; }
    [CLDSheet showActionsFrom:self title:CLDL(@"Картинка бейджа")
                     subtitle:CLDL(@"Прозрачный фон сохраняется (PNG). «Без фона» вырезает главный объект с фото прямо на телефоне.")
                      actions:acts symbols:syms destructive:-1 onPick:^(NSInteger k) {
        void (^publish)(UIImage *) = ^(UIImage *img) { [ws publishCustomBadge:d image:img]; };
        if (k == 0) CLDPickPhoto(ws, publish);
        else if (k == 1) [ws whenNoSheet:^{
            CLDPickLocalFile(ws, CLDL(@"Картинка бейджа"), @[@"png", @"webp", @"heic", @"jpg", @"jpeg"], ^(NSURL *u) {
                UIImage *img = [UIImage imageWithData:[NSData dataWithContentsOfURL:u]];
                if (img) publish(img);
            }, nil);
        } tries:0];
        else if (k == 2) CLDPickPhoto(ws, ^(UIImage *img) {
            CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
            [hud setTitle:CLDL(@"Картинка бейджа") subtitle:CLDL(@"убираю фон…")];
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                UIImage *cut = CLDLiftSubject(img);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!cut) { [hud failWithTitle:CLDL(@"Не нашёл объект на фото")]; return; }
                    [hud finishWithTitle:CLDL(@"Картинка бейджа") subtitle:CLDL(@"фон убран")];
                    publish(cut);
                });
            });
        });
    }];
}

static BOOL CLDHasAlpha(UIImage *img) {
    CGImageAlphaInfo a = CGImageGetAlphaInfo(img.CGImage);
    return a != kCGImageAlphaNone && a != kCGImageAlphaNoneSkipFirst && a != kCGImageAlphaNoneSkipLast;
}

- (void)publishCustomBadge:(CLDBadgeDef *)d image:(UIImage *)img {
    if (!d.bid.length || !img || img.size.width < 1 || img.size.height < 1) return;
    __weak typeof(self) ws = self;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
    f.scale = 1;
    f.opaque = NO;   // transparent canvas: the PNG keeps its alpha
    BOOL alpha = CLDHasAlpha(img);
    CGFloat S = 96;
    UIImage *sq = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:f] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        CGFloat w = img.size.width, h = img.size.height;
        if (alpha) {   // fitted whole, centred — a cut-out is never cropped
            CGFloat k = S / MAX(w, h);
            [img drawInRect:CGRectMake((S - w * k) / 2, (S - h * k) / 2, w * k, h * k)];
        } else {       // a photo fills the square, as before
            CGFloat side = MIN(w, h), k = S / side;
            [img drawInRect:CGRectMake(-(w - side) / 2.0 * k, -(h - side) / 2.0 * k, w * k, h * k)];
        }
    }];
    NSString *png = [UIImagePNGRepresentation(sq) base64EncodedStringWithOptions:0];
    if (!png) return;
    CLDLog(@"badge picture: %@ %.0fx%.0f → 96 px PNG (%lu B)", alpha ? @"transparent" : @"opaque", img.size.width, img.size.height, (unsigned long)png.length * 3 / 4);
    CLDSocialPublishMe(@{@"custom": @{d.bid: @{@"title": d.title ?: @"", @"desc": d.desc ?: @"", @"png": png}}},
                       ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
}

// Admin: recommend the last opened profile (or take it back).
- (void)ownerRecommend:(NSString *)uid name:(NSString *)name {
    __weak typeof(self) ws = self;
    if (CLDSocialRec(uid)) {
        [CLDSheet showConfirmFrom:self title:[NSString stringWithFormat:CLDL(@"Убрать рекомендацию у @%@?"), name ?: uid] message:nil
                     confirmTitle:CLDL(@"Убрать") cancelTitle:CLDL(@"Отмена") onConfirm:^{
            CLDSocialSetRec(uid, NO, nil, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        }];
        return;
    }
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Причина рекомендации") placeholder:CLDL(@"например: делает классные видео") text:nil onDone:^(NSString *reason) {
        CLDSocialSetRec(uid, YES, reason, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
    }];
}

- (void)ownerShowRecs {
    NSArray<NSString *> *uids = CLDSocialRecUIDs();
    if (!uids.count) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Рекомендованные") subtitle:CLDL(@"Пока никого.") actions:@[CLDL(@"Ок")] symbols:@[@"checkmark"]
                      destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *u in uids) {
        NSString *n = [CLDRegistry.shared nameForUID:u];
        NSDictionary *r = CLDSocialRec(u);
        [names addObject:[NSString stringWithFormat:@"%@ — %@", n ? [@"@" stringByAppendingString:n] : u, r[@"byName"] ? [@"@" stringByAppendingString:r[@"byName"]] : @"?"]];
    }
    __weak typeof(self) ws = self;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Рекомендованные · нажми, чтобы убрать") options:names swatches:nil selected:-1 onPick:^(NSInteger i) {
        if (i < 0 || i >= (NSInteger)uids.count) return;
        NSString *u = uids[(NSUInteger)i];
        [ws ownerRecommend:u name:[CLDRegistry.shared nameForUID:u]];
    }];
}

- (double)spinSeconds {
    double v = [[CLDSettings.shared objectForKey:@"avatar.spinSpeed"] doubleValue];
    return v >= 1 && v <= 30 ? v : 8;
}

- (NSArray<NSString *> *)hashtags {
    id v = [CLDSettings.shared objectForKey:@"feed.hashtags"];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}

// 2.1.4: «Пропуск спонсоров» — which sponsors are skipped (each on by default) and the user's own words.
- (NSString *)sponsorsSummary {
    NSUInteger on = 0;
    for (NSString *sid in CLDSponsorIDs()) if (CLDSponsorEnabled(sid)) on++;
    id extra = [CLDSettings.shared objectForKey:@"sponsor.extra"];
    NSUInteger ex = [extra isKindOfClass:NSArray.class] ? [extra count] : 0;
    return ex ? [NSString stringWithFormat:CLDL(@"%lu + %lu своих"), (unsigned long)on, (unsigned long)ex] : [NSString stringWithFormat:@"%lu/%lu", (unsigned long)on, (unsigned long)CLDSponsorIDs().count];
}
- (void)submitSponsorRangeFrom:(double)st to:(double)en {
    __weak typeof(self) ws = self;
    NSArray<NSString *> *ids = CLDSponsorIDs();
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *sid in ids) [names addObject:CLDSponsorName(sid)];
    [CLDSheet showOptionsFrom:self title:CLDL(@"Категория рекламы") options:names swatches:nil selected:6 onPick:^(NSInteger idx) {
        if (idx < 0 || idx >= (NSInteger)ids.count) return;
        NSString *cat = ids[(NSUInteger)idx];
        CLDSponsorClearMarkStart();
        CLDSponsorSubmitManual(st, en, cat, ^(BOOL ok, NSString *msg) {
            [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeWarning];
            [CLDSheet showActionsFrom:ws title:(ok ? CLDL(@"Сегмент добавлен") : CLDL(@"Сохранено локально"))
                             subtitle:msg actions:@[CLDL(@"Готово")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger k) {}];
            [ws rebuild];
        });
    }];
}
- (void)tapLiveSponsorMarker {
    if (!CLDSponsorCurrentVideoID().length) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Нет активного видео")
                         subtitle:CLDL(@"Сначала открой видео в ленте и снова вызови меню MeowTok (двойной тап двумя пальцами).")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    double st = CLDSponsorMarkStartTime();
    if (st < 0) {
        CLDSponsorSetMarkStart();
        [[UIImpactFeedbackGenerator new] impactOccurred];
        [self dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    double en = CLDSponsorCurrentTime();
    if (en > st + 1.0) {
        [self submitSponsorRangeFrom:st to:en];
        return;
    }
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Начало уже отмечено")
                     subtitle:[NSString stringWithFormat:CLDL(@"Отмечено начало на %.0f с. Досмотри рекламу до конца или введи секунды вручную."), st]
                      actions:@[CLDL(@"Ввести секунды вручную"), CLDL(@"Сбросить отметку")]
                      symbols:@[@"slider.horizontal.3", @"xmark.circle"] destructive:1 onPick:^(NSInteger i) {
        if (i == 0) [ws submitSponsorSegment];
        else { CLDSponsorClearMarkStart(); [ws rebuild]; }
    }];
}
- (void)submitSponsorSegment {
    if (!CLDSponsorCurrentVideoID().length) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Нет активного видео")
                         subtitle:CLDL(@"Сначала открой видео в ленте и снова вызови меню MeowTok (двойной тап двумя пальцами).")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    double cur = CLDSponsorCurrentTime();
    double dur = CLDSponsorCurrentDuration();
    double ms = CLDSponsorMarkStartTime();
    NSInteger sDef = ms >= 0 ? (NSInteger)floor(ms) : MAX(0, (NSInteger)floor(cur));
    NSInteger eDef = dur > 0 ? MIN((NSInteger)ceil(dur), sDef + 15) : (sDef + 15);
    if (ms >= 0 && cur > ms + 1.0) eDef = (NSInteger)ceil(cur);
    NSString *prefill = [NSString stringWithFormat:@"%ld-%ld", (long)sDef, (long)eDef];
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Отрезок рекламы (секунды)")
                    placeholder:CLDL(@"например: 12-28")
                           text:prefill onDone:^(NSString *txt) {
        NSArray<NSString *> *parts = [[txt stringByReplacingOccurrencesOfString:@" " withString:@""] componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-–—:;/"]];
        if (parts.count < 2) {
            [CLDSheet showActionsFrom:ws title:CLDL(@"Неверный формат") subtitle:CLDL(@"Укажи начало и конец в секундах через дефис, например 12-28.")
                              actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
            return;
        }
        double st = [parts[0] doubleValue], en = [parts[1] doubleValue];
        if (en <= st + 0.5) {
            [CLDSheet showActionsFrom:ws title:CLDL(@"Неверный отрезок") subtitle:CLDL(@"Конец рекламы должен быть больше начала минимум на 1 секунду.")
                              actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [ws submitSponsorRangeFrom:st to:en];
        });
    }];
}

- (void)pickSponsors {
    NSArray<NSString *> *ids = CLDSponsorIDs();
    NSMutableArray *names = [NSMutableArray array], *states = [NSMutableArray array];
    for (NSString *sid in ids) {
        [names addObject:CLDSponsorName(sid)];
        [states addObject:@(CLDSponsorEnabled(sid))];
    }
    __weak typeof(self) ws = self;
    [CLDSheet showSwitchListFrom:self title:CLDL(@"Категории рекламы") subtitle:CLDL(@"работают по субтитрам, звуку вставки и распознаванию речи")
                           items:names states:states emptyText:@"" onToggle:^(NSInteger i, BOOL on) {
        if (i < 0 || i >= (NSInteger)ids.count) return;
        [CLDSettings.shared setBool:!on forKey:[@"sponsor.off." stringByAppendingString:ids[(NSUInteger)i]]];
        [ws setNeedsRebuild];
    }];
}
// 2.1.8: the badge server binds an account to the device that wrote first.
- (void)showTransferCode {
    NSString *code = CLDSocialTransferCode();
    if (!code.length) { [CLDSheet showActionsFrom:self title:CLDL(@"Код для другого устройства") subtitle:CLDL(@"Сначала войди в аккаунт TikTok.") actions:@[CLDL(@"Понятно")] symbols:@[@"person.crop.circle.badge.exclamationmark"] destructive:-1 onPick:^(__unused NSInteger i) {}]; return; }
    [CLDSheet showActionsFrom:self title:CLDL(@"Код для другого устройства")
                     subtitle:[NSString stringWithFormat:CLDL(@"Введи его в MeowTok на другом устройстве с этим же аккаунтом. Никому больше не показывай: с ним можно менять твои бейджи. Код: %@"), code]
                      actions:@[CLDL(@"Скопировать"), CLDL(@"Закрыть")] symbols:@[@"doc.on.doc", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
        if (i == 0) {
            [UIPasteboard.generalPasteboard setItems:@[@{ @"public.utf8-plain-text": code }]
                                             options:@{ UIPasteboardOptionLocalOnly: @YES,
                                                        UIPasteboardOptionExpirationDate: [NSDate dateWithTimeIntervalSinceNow:120] }];
        }
    }];
}
- (void)enterTransferCode {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Код с другого устройства") placeholder:CLDL(@"вставь код") text:@"" onDone:^(NSString *text) {
        BOOL ok = CLDSocialAdoptCode(text);
        [CLDSheet showActionsFrom:ws title:ok ? CLDL(@"Готово") : CLDL(@"Код не подошёл")
                         subtitle:ok ? CLDL(@"Теперь бейджи можно менять и отсюда.") : CLDL(@"Скопируй код целиком: только цифры и буквы a–f.")
                          actions:@[CLDL(@"Понятно")] symbols:@[ok ? @"checkmark.circle" : @"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
    }];
}

// 2.1.7: the phrases («переходи по ссылке», «промокод») — found in captions, and in speech with «Слушать речь».
- (NSArray<NSString *> *)sponsorPhrases {
    id v = [CLDSettings.shared objectForKey:@"sponsor.phrases"];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
- (NSInteger)sponsorPhraseStep {
    NSInteger st = [CLDSettings.shared integerForKey:@"sponsor.phraseSkip"];
    return st >= 5 && st <= 60 ? st : 15;
}
- (NSString *)sponsorPhrasesSummary {
    NSArray *p = [self sponsorPhrases];
    if (!p.count) return CLDL(@"не заданы: видео с вашей фразой пропускается дальше");
    return [NSString stringWithFormat:CLDL(@"%lu: %@"), (unsigned long)p.count, [p componentsJoinedByString:@", "]];
}
- (void)editSponsorPhrases {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Фразы через запятую") placeholder:CLDL(@"например: переходи по ссылке, мой промокод")
                           text:[[self sponsorPhrases] componentsJoinedByString:@", "] onDone:^(NSString *text) {
        NSMutableOrderedSet *out = [NSMutableOrderedSet orderedSet];
        for (NSString *w in [text.lowercaseString componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@",;\n"]]) {
            NSString *x = [w stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (x.length >= 3) [out addObject:x];
        }
        [CLDSettings.shared setObject:out.array forKey:@"sponsor.phrases"];
        [ws rebuild];
    }];
}
- (void)editSponsorWords {
    id v = [CLDSettings.shared objectForKey:@"sponsor.extra"];
    NSArray *t = [v isKindOfClass:NSArray.class] ? v : @[];
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Свои спонсоры через запятую") placeholder:CLDL(@"например: хайп дроп, мега впн")
                           text:[t componentsJoinedByString:@", "] onDone:^(NSString *text) {
        NSMutableOrderedSet *out = [NSMutableOrderedSet orderedSet];
        for (NSString *w in [text.lowercaseString componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@",;\n"]]) {
            NSString *x = [w stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (x.length >= 3) [out addObject:x];
        }
        [CLDSettings.shared setObject:out.array forKey:@"sponsor.extra"];
        [ws rebuild];
    }];
}

// 2.1.4: «Фон комментариев» — a photo, a GIF or a video from Files (Documents/meowtok first, as everywhere in the menu).
- (void)pickCommentBackground {
    __weak typeof(self) ws = self;
    id bgVal = [CLDSettings.shared objectForKey:@"comments.bg"];
    BOOL has = [bgVal isKindOfClass:NSString.class] && [(NSString *)bgVal length] > 0;
    NSArray *acts = has ? @[CLDL(@"Фото из галереи"), CLDL(@"Файл: фото, GIF или видео"), CLDL(@"Убрать фон")]
                        : @[CLDL(@"Фото из галереи"), CLDL(@"Файл: фото, GIF или видео")];
    [CLDSheet showActionsFrom:self title:CLDL(@"Фон комментариев") subtitle:CLDL(@"под комментариями; видео — без звука, по кругу")
                      actions:acts symbols:has ? @[@"photo", @"folder", @"trash"] : @[@"photo", @"folder"] destructive:has ? 2 : -1 onPick:^(NSInteger i) {
        if (i == 2) { CLDCommentBGSet(nil); [ws rebuild]; return; }
        if (i == 0) {
            CLDPickPhoto(ws, ^(UIImage *img) {
                NSData *jpg = UIImageJPEGRepresentation(img, 0.9);
                NSURL *tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"cld-comments-bg.jpg"]];
                if ([jpg writeToURL:tmp atomically:YES]) CLDCommentBGSet(tmp);
                [ws rebuild];
            });
            return;
        }
        [ws whenNoSheet:^{
            CLDPickLocalFile(ws, CLDL(@"Фон комментариев"), @[@"jpg", @"jpeg", @"png", @"heic", @"gif", @"webp", @"mp4", @"mov", @"m4v"], ^(NSURL *url) {
                if (url) CLDCommentBGSet(url);
                [ws rebuild];
            }, nil);
        } tries:0];
    }];
}

// 2.1.4: a list of @handles kept lowercase without «@» (blocked authors, chats under the password).
- (NSArray<NSString *> *)handlesFor:(NSString *)key {
    id v = [CLDSettings.shared objectForKey:key];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
- (NSString *)handlesSummary:(NSString *)key {
    NSArray *t = [self handlesFor:key];
    if (!t.count) return CLDL(@"нет");
    return t.count <= 2 ? [@"@" stringByAppendingString:[t componentsJoinedByString:@" @"]] : [NSString stringWithFormat:CLDL(@"%lu шт."), (unsigned long)t.count];
}
- (void)editHandles:(NSString *)key title:(NSString *)title {
    NSArray *t = [self handlesFor:key];
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:title placeholder:@"@user1 @user2"
                           text:t.count ? [@"@" stringByAppendingString:[t componentsJoinedByString:@" @"]] : nil onDone:^(NSString *text) {
        NSMutableOrderedSet *out = [NSMutableOrderedSet orderedSet];
        NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@" ,;\n\t@"];
        for (NSString *w in [text.lowercaseString componentsSeparatedByCharactersInSet:sep]) if (w.length) [out addObject:w];
        [CLDSettings.shared setObject:out.array forKey:key];
        [ws rebuild];
    }];
}
// «Пароль на TikTok»: set (password + code word), change, or switch off — the current password first.
// 2.1.6: the code is made on the lock's own passcode screen (keypad and dots, or a letters password), then the code
// word that can reset it.
void CLDLockCreateCode(void (^done)(NSString *code));
- (void)editAppLock {
    __weak typeof(self) ws = self;
    void (^setNew)(void) = ^{
        CLDLockCreateCode(^(NSString *pass) {
            if (pass.length < 4) return;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [CLDSheet showTextFieldFrom:ws title:CLDL(@"Кодовое слово для сброса") placeholder:CLDL(@"запомни его") text:nil onDone:^(NSString *word) {
                    CLDLockSet(pass, word);
                    [ws rebuild];
                }];
            });
        });
    };
    if (!CLDLockIsSet()) { setNew(); return; }
    [CLDSheet showActionsFrom:self title:CLDL(@"Пароль на TikTok") subtitle:CLDL(@"сначала введи текущий пароль")
                      actions:@[CLDL(@"Сменить пароль"), CLDL(@"Убрать пароль")] symbols:@[@"key", @"lock.open"] destructive:1 onPick:^(NSInteger i) {
        CLDLockPrompt(^{
            if (i == 0) setNew(); else { CLDLockSet(nil, nil); [ws rebuild]; }
        });
    }];
}

- (NSString *)hashtagsSummary {
    NSArray *t = [self hashtags];
    if (!t.count) return CLDL(@"нет");
    return t.count <= 2 ? [@"#" stringByAppendingString:[t componentsJoinedByString:@" #"]] : [NSString stringWithFormat:CLDL(@"%lu шт."), (unsigned long)t.count];
}

// The list as text: «#tag1 #tag2 …» (spaces / commas / new lines), saved lowercase, no «#».
- (void)editHashtags {
    NSArray *t = [self hashtags];
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Хэштеги через пробел") placeholder:CLDL(@"#спойлер #хоррор")
                           text:t.count ? [@"#" stringByAppendingString:[t componentsJoinedByString:@" #"]] : nil onDone:^(NSString *text) {
        NSMutableOrderedSet *out = [NSMutableOrderedSet orderedSet];
        NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@" ,;\n\t#"];
        for (NSString *w in [text.lowercaseString componentsSeparatedByCharactersInSet:sep]) if (w.length) [out addObject:w];
        [CLDSettings.shared setObject:out.array forKey:@"feed.hashtags"];
        if (out.count) [CLDSettings.shared setBool:YES forKey:@"feature.hashtagFilter"];
        [ws rebuild];
    }];
}

- (CGFloat)coverRadius {
    id r = [CLDSettings.shared objectForKey:@"covers.radius"];
    return [r respondsToSelector:@selector(doubleValue)] ? MIN(24, MAX(4, [r doubleValue])) : 12;
}

#pragma mark - Свой шрифт

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    _pickingSettings = NO;
    _pickingEmoji = NO;
    CLDLog(@"picker: cancelled");
}

- (NSURL *)fontsDir {
    return CLDFilesDir(@"fonts");
}

// 0.61 (owner: «шрифт импортируешь — выбираешь файл из проводника»): the system Files window
// opens at once (any font file: .ttf / .otf / .ttc / .otc). It takes ~1 s to appear — that is the
// Files service itself (owner's picker traces 0.59–0.60: the app never stalled).
- (void)presentFontPicker {
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFont] asCopy:YES];
    p.delegate = self;
    p.allowsMultipleSelection = NO;
    [CLDPickerHost present:p from:self];
}
- (void)importFont {
    _pickingEmoji = NO;
    _pickingSettings = NO;
    [self presentFontPicker];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (controller && (controller.documentPickerMode == UIDocumentPickerModeExportToService ||
        controller.documentPickerMode == UIDocumentPickerModeMoveToService)) {
        CLDLog(@"picker: report exported (%lu)", (unsigned long)urls.count);
        return;
    }
    NSURL *src = urls.firstObject;
    if (_pickingSettings) { _pickingSettings = NO; if (src) [self importSettingsFrom:src]; return; }
    if (_pickingEmoji) { _pickingEmoji = NO; if (src) [self installEmojiFrom:src name:@"custom" downloaded:NO]; return; }
    if (!src) return;
    // Reject anything CoreText can't read before it becomes the global font.
    CFArrayRef descs = CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)src);
    BOOL ok = descs && CFArrayGetCount(descs) > 0;
    if (descs) CFRelease(descs);
    if (!ok) { CLDLog(@"font import: not a font: %@", src.lastPathComponent); return; }

    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *dir = [self fontsDir];
    [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *dst = [dir URLByAppendingPathComponent:src.lastPathComponent];
    [fm removeItemAtURL:dst error:nil];
    NSError *err = nil;
    if (![fm copyItemAtURL:src toURL:dst error:&err]) { CLDLog(@"font import: copy failed %@", err); return; }

    [self removeOldFontExcept:dst.lastPathComponent];
    CFArrayRef d2 = CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)dst);
    NSCharacterSet *cs = d2 && CFArrayGetCount(d2) ? CFBridgingRelease(CTFontDescriptorCopyAttribute(
        (CTFontDescriptorRef)CFArrayGetValueAtIndex(d2, 0), kCTFontCharacterSetAttribute)) : nil;
    if (d2) CFRelease(d2);
    BOOL cyr = [cs isKindOfClass:NSCharacterSet.class] && [cs characterIsMember:0x0430] && [cs characterIsMember:0x044F];
    [CLDSettings.shared setBool:cyr forKey:@"font.customCyrillic"];
    [CLDSettings.shared setObject:dst.lastPathComponent forKey:@"font.custom"];
    [CLDSettings.shared setInteger:4 forKey:@"font.family"];
    [CLDSettings.shared setBool:YES forKey:kFlagGlobalFont];
    CLDLog(@"font import: %@ (Cyrillic: %d)", dst.lastPathComponent, cyr);
    [self rebuild];
    if (!cyr) {
        __weak typeof(self) ws = self;
        [CLDSheet showActionsFrom:self title:CLDL(@"В шрифте нет кириллицы")
                         subtitle:CLDL(@"Латиница и цифры будут этим шрифтом, а русский текст iOS нарисует системным — в комментариях, подписях и меню. Нужен файл шрифта с кириллицей (Cyrillic).")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"exclamationmark.triangle"] destructive:-1
                           onPick:^(__unused NSInteger i) { [ws askFontRestart]; }];
        return;
    }
    [self askFontRestart];
}

// TikTok builds most of its fonts once at launch (and the CoreText path is only wired
// at launch), so a font change is applied by restarting.
- (CLDRowView *)fontToggleRow {
    CLDRowView *r = [self toggleRow:@"textformat" title:CLDL(@"Шрифт везде") subtitle:CLDL(@"весь TikTok и меню мода; после перезапуска") key:kFlagGlobalFont];
    __weak typeof(self) ws = self;
    r.onToggle = ^(BOOL on) {
        [CLDSettings.shared setBool:on forKey:kFlagGlobalFont];
        [ws rebuild];
        [ws askFontRestart];
    };
    return r;
}

// Leaves to the Home screen first (looks like a normal close), then ends the process.
// 0.105 (owner: «после кнопки «перезагрузить» приложение не перезагружается»): the exit was a main-queue timer 0.45 s
// after going to the Home screen — iOS freezes a backgrounded app almost at once, the timer never fired, and the next
// open simply resumed the same process. A background task now keeps the process running until the exit is done, and
// the exit runs off the main queue (not held up by the suspend animation). iOS cannot open an app by itself: the
// next tap on the icon starts TikTok fresh.
- (void)relaunchApp {
    UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [h impactOccurred];
    UIApplication *app = UIApplication.sharedApplication;
    __block UIBackgroundTaskIdentifier task = [app beginBackgroundTaskWithName:@"cld.relaunch" expirationHandler:^{ exit(0); }];
    (void)task;
    [CLDSettings.shared flush];
    CLDLog(@"relaunch: leaving to the Home screen, then exit");
    SEL suspend = NSSelectorFromString(@"suspend");
    if ([app respondsToSelector:suspend]) ((void (*)(id, SEL))objc_msgSend)(app, suspend);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ exit(0); });
}

// After the sheet that triggered it is gone (up to ~3 s), then the restart prompt.
- (void)askFontRestartWhenFree:(int)tries {
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) s = ws;
        if (!s.view.window) return;
        if (s.presentedViewController && tries < 12) { [s askFontRestartWhenFree:tries + 1]; return; }
        [s rebuild];
        [s askFontRestart];
    });
}

#pragma mark - Шрифт эмодзи

- (NSArray<NSString *> *)emojiIDs { return @[@"", @"twemoji", @"noto", @"blobmoji", @"custom"]; }
- (NSArray<NSString *> *)emojiNames { return @[CLDL(@"Как в TikTok"), @"Twemoji", @"Noto", @"Blobmoji", CLDL(@"Свой файл…")]; }
- (NSString *)emojiName {
    NSString *cur = [CLDSettings.shared objectForKey:@"emoji.font"] ?: @"";
    NSUInteger i = [[self emojiIDs] indexOfObject:cur];
    NSString *n = i == NSNotFound ? [self emojiNames][0] : [self emojiNames][i];
    extern BOOL CLDEmojiChosenButNotLoaded(void);
    // 0.71: chosen, but not loaded (before a restart, or the file failed — the log says why).
    if (cur.length && CLDEmojiChosenButNotLoaded()) n = [n stringByAppendingString:CLDL(@" · после перезапуска")];
    return n;
}

// 0.61: the presets come from MeowTok's own release server, re-made for iOS (Noto and Blobmoji were
// Android-only CBDT bitmaps — iOS draws none of it: converted to Apple's sbix; all three set to
// the same clip-safe size). Faster than GitHub. Twemoji keeps its original as a fallback (iOS
// draws its COLR as is). The server answer is checked: a 404 page is never taken for a font.
// 0.62 (owner: «пусть шрифты качаются с GitHub-страниц проектов»): each preset straight from its
// own project on GitHub — Twemoji (Mozilla's COLR build), Noto Color Emoji (Google Fonts repo,
// its last CBDT build v2.051), Blobmoji (its releases). 0.65: the Android ones are rebuilt for iOS on the device.
- (NSArray<NSString *> *)emojiURLsFor:(NSString *)name {
    NSDictionary *gh = @{
        @"twemoji":  @"https://github.com/mozilla/twemoji-colr/releases/download/v0.7.0/Twemoji.Mozilla.ttf",
        @"noto":     @"https://raw.githubusercontent.com/googlefonts/noto-emoji/v2.051/fonts/NotoColorEmoji.ttf",
        @"blobmoji": @"https://github.com/C1710/blobmoji/releases/latest/download/Blobmoji.ttf",
    };
    NSString *u = gh[name];
    return u ? @[u] : @[];
}

- (void)pickEmojiFont {
    __weak typeof(self) ws = self;
    NSString *cur = [CLDSettings.shared objectForKey:@"emoji.font"] ?: @"";
    // 0.67: each row shows 😀 painted by THAT font (iOS's own for «Как в TikTok»); not downloaded
    // yet → a download sign. A font iOS can't paint shows no picture — you see it before choosing.
    NSMutableArray<UIImage *> *previews = [NSMutableArray array];
    UIImage *dl = [UIImage systemImageNamed:@"arrow.down.circle"];
    for (NSString *id_ in [self emojiIDs]) {
        UIImage *p = nil;
        if (!id_.length) {
            p = CLDEmojiSystemPreview();
        } else {
            NSURL *u = CLDEmojiFileFor(id_);
            p = u ? CLDEmojiPreview(u) : nil;
        }
        [previews addObject:p ?: dl];
    }
    NSArray<NSString *> *eids = [self emojiIDs];
    NSUInteger selIdx = [eids indexOfObject:cur];
    [CLDSheet showOptionsFrom:self title:CLDL(@"Шрифт эмодзи") options:[self emojiNames] images:previews
                     selected:(selIdx == NSNotFound ? -1 : (NSInteger)selIdx) onPick:^(NSInteger i) {
        if (!ws || i < 0 || i >= (NSInteger)eids.count) return;
        NSString *name = eids[(NSUInteger)i];
        if (!name.length) {
            [CLDSettings.shared setObject:@"" forKey:@"emoji.font"];
            [ws rebuild]; [ws askFontRestart];
            return;
        }
        NSURL *have = CLDEmojiFileFor(name);
        if (have && CLDEmojiFileUsable(have)) { [ws useEmoji:name]; return; }
        if (have) [NSFileManager.defaultManager removeItemAtURL:have error:nil];   // an old unusable download (0.60: 404 page / CBDT)
        if ([name isEqualToString:@"custom"]) {
            // 0.73 (owner: «при импорте своего шрифта эмодзи либо не открывается проводник, либо всё
            // зависает»): opened once this list is really gone (not after a fixed 0.4 s), and first the
            // font files in Files → meowtok → import — the system Files window only on request.
            [ws whenNoSheet:^{
                typeof(self) s0 = ws;
                if (!s0) return;
                CLDPickLocalFile(s0, CLDL(@"Свой шрифт эмодзи"), @[@"ttf", @"otf", @"ttc"],
                                 ^(NSURL *u) { [CLDSettingsViewController installEmojiFrom:u name:@"custom" host:ws]; },
                                 ^{
                    typeof(self) s1 = ws;
                    if (!s1) return;
                    s1->_pickingSettings = NO;
                    s1->_pickingEmoji = YES;   // the delegate installs it as the emoji font
                    [s1 presentFontPicker];
                });
            } tries:0];
            return;
        }
        [ws downloadEmoji:name];
    }];
}

- (void)downloadEmoji:(NSString *)name {
    NSArray<NSString *> *urls = [self emojiURLsFor:name];
    CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
    [hud setTitle:CLDL(@"Шрифт эмодзи") subtitle:CLDL(@"скачиваю…")];
    [CLDSettingsViewController downloadEmoji:name urls:urls index:0 hud:hud host:self];
}

// Class-level helpers so closing Settings mid-download still finishes/dismisses the HUD and persists the font.
+ (void)downloadEmoji:(NSString *)name urls:(NSArray<NSString *> *)urls index:(NSUInteger)i hud:(CLDDownloadHUD *)hud host:(CLDSettingsViewController *)host {
    if (i >= urls.count) { [hud failWithTitle:CLDL(@"Не удалось скачать шрифт")]; return; }
    NSURL *url = [NSURL URLWithString:urls[i]];
    if (!url) { [self downloadEmoji:name urls:urls index:i + 1 hud:hud host:host]; return; }
    __weak CLDSettingsViewController *ws = host;
    [[NSURLSession.sharedSession downloadTaskWithURL:url completionHandler:^(NSURL *loc, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        NSURL *tmp = nil;
        if (loc && !e && code == 200) {
            tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"emoji-dl.ttf"]];
            [NSFileManager.defaultManager removeItemAtURL:tmp error:nil];
            if (![NSFileManager.defaultManager moveItemAtURL:loc toURL:tmp error:nil]) tmp = nil;
        }
        CLDLog(@"emoji font: %@ → HTTP %ld%@", url.host, (long)code, tmp ? @"" : @" (next source)");
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!tmp) { [CLDSettingsViewController downloadEmoji:name urls:urls index:i + 1 hud:hud host:ws]; return; }
            [hud finishWithTitle:CLDL(@"Шрифт эмодзи") subtitle:CLDL(@"скачан")];
            [CLDSettingsViewController installEmojiFrom:tmp name:name host:ws];
        });
    }] resume];
}

// 0.65: Android-only colour fonts (CBDT — Noto, Blobmoji, any imported one) are rebuilt for iOS on
// the device (CLDConvertCBDTToSbix, in the background), then checked like any other font.
- (void)installEmojiFrom:(NSURL *)src name:(NSString *)name downloaded:(__unused BOOL)downloaded {
    [CLDSettingsViewController installEmojiFrom:src name:name host:self];
}

+ (void)installEmojiFrom:(NSURL *)src name:(NSString *)name host:(CLDSettingsViewController *)host {
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtURL:CLDEmojiDir() withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *pe = src.pathExtension.lowercaseString;
    NSString *ext = [@[@"otf", @"ttc", @"otc"] containsObject:pe] ? pe : @"ttf";
    for (NSString *e in @[@"ttf", @"otf", @"ttc", @"otc"])
        [fm removeItemAtURL:[CLDEmojiDir() URLByAppendingPathComponent:[NSString stringWithFormat:@"emoji-%@.%@", name, e]] error:nil];
    NSURL *dst = [CLDEmojiDir() URLByAppendingPathComponent:[NSString stringWithFormat:@"emoji-%@.%@", name, ext]];
    NSData *raw = [NSData dataWithContentsOfURL:src options:NSDataReadingMappedIfSafe error:nil];
    if (!raw) return;
    BOOL android = CLDFontIsCBDT(raw);
    CLDDownloadHUD *hud = nil;
    if (android) {
        hud = [CLDDownloadHUD showInKeyWindow];
        [hud setTitle:CLDL(@"Шрифт эмодзи") subtitle:CLDL(@"переделываю для iOS…")];
    }
    __weak CLDSettingsViewController *ws = host;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *conv = android ? CLDConvertCBDTToSbix(raw) : nil;
        // 0.69: no gaps after ❤️ / between emoji — joiner / selector / space widths fixed (any font).
        NSData *spaced = CLDEmojiFixSpacing(conv ?: raw);
        if (spaced) conv = spaced;
        BOOL ok = conv ? [conv writeToURL:dst atomically:YES] : [fm copyItemAtURL:src toURL:dst error:nil];
        BOOL usable = ok && CLDEmojiFileUsable(dst);
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDSettingsViewController *s = ws;
            if (android) { if (usable) [hud finishWithTitle:CLDL(@"Шрифт эмодзи") subtitle:CLDL(@"готов")]; else [hud failWithTitle:CLDL(@"Шрифт не подходит")]; }
            if (!ok) return;
            if (!usable) {
                [fm removeItemAtURL:dst error:nil];
                if (s) {
                    [CLDSheet showActionsFrom:s title:CLDL(@"Шрифт не подходит")
                                     subtitle:CLDL(@"В этом файле iOS не нашла эмодзи, которые умеет рисовать. Нужен цветной шрифт формата sbix или COLR.")
                                      actions:@[CLDL(@"Понятно")] symbols:@[@"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
                }
                return;
            }
            if (s) {
                [s useEmoji:name];
            } else {
                [CLDSettings.shared setObject:name forKey:@"emoji.font"];
            }
        });
    });
}

- (void)useEmoji:(NSString *)name {
    [CLDSettings.shared setObject:name forKey:@"emoji.font"];
    [self rebuild];
    [self askFontRestart];
}

// 0.75 (owner: «окно о перезагрузке мгновенно закрывается, и мод зависает»): it was shown from inside
// the emoji list's pick callback, while that list was still closing — the new sheet went with it and
// the screen stayed blocked. Now only after the list is really gone (as «Своя тема», 0.72).
- (void)askFontRestart {
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{ [ws whenNoSheet:^{ [ws showFontRestartSheet]; } tries:0]; });
}
- (void)showFontRestartSheet {
    __weak typeof(self) ws = self;
    if (!self.view.window) return;
    [CLDSheet showActionsFrom:self title:CLDL(@"Нужен перезапуск")
                     subtitle:CLDL(@"Шрифт применится ко всему TikTok и меню мода после перезапуска. Закрой TikTok и открой снова.")
                      actions:@[CLDL(@"Перезагрузить"), CLDL(@"Позже")] symbols:@[@"arrow.clockwise", @"clock"]
                  destructive:-1 onPick:^(NSInteger i) {
        if (i == 0) [ws relaunchApp];
    }];
}

- (void)removeOldFontExcept:(NSString *)keep {
    NSString *old = [self customFontName];
    if (old && ![old isEqualToString:keep])
        [NSFileManager.defaultManager removeItemAtURL:[[self fontsDir] URLByAppendingPathComponent:old] error:nil];
}

- (void)removeCustomFont {
    [self removeOldFontExcept:nil];
    [CLDSettings.shared setObject:nil forKey:@"font.custom"];
    if ([CLDSettings.shared integerForKey:@"font.family"] == 4) [CLDSettings.shared setInteger:0 forKey:@"font.family"];
    [self rebuild];
}

// Closing plays the opening backwards.
- (void)cldClose {
    UIView *nv = self.navigationController.view;
    nv.layer.cornerRadius = MAX(CLDScreenCornerRadius(), 34);
    nv.layer.cornerCurve = kCACornerCurveContinuous;
    nv.layer.masksToBounds = YES;
    [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        nv.alpha = 0;
        nv.transform = CGAffineTransformMakeScale(0.88, 0.88);
    } completion:^(__unused BOOL f) { [self dismissViewControllerAnimated:NO completion:nil]; }];
}

@end
