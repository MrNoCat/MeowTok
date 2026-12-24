// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Конаты» (feature.konata, owner 0.34; photos 5 / 6, «пример анимки.mp4»).
//
// While a video is on screen (feed or a video page; not under comments, share sheets or the
// mod menu) three konatas of different sizes hop left and right along an animated, slightly
// transparent accent-coloured wave just above the tab bar — each with its own speed, hop
// height and run length. Tap one: a sound (konata.volume; own sound up to 4 s), a «мур» bubble
// and hearts. Hold and drag one anywhere; let go and it falls back down (thrown with the
// finger's speed), bounces, and goes on hopping.
//
// The stage is a full-window view whose hit test only answers for the konatas, so every other
// touch goes to TikTok. Physics run on a display link only while the stage is shown. Video
// screens are found through TikTok's own views (TTKFeedInteractionRootView, the bottom progress
// bar) as they enter a window — no view-tree scans.
#import "CLDRate.h"
#import <UIKit/UIKit.h>
#import "CLDFiles.h"
#import "CLDLoc.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import "CLDKonata.h"
#import "CLDKonataAssets.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDPickerHost.h"
#import "CLDSheet.h"

static BOOL CLDKonataOn(void) { return [CLDSettings.shared boolForKey:@"feature.konata"]; }

// «Ещё о конатах»: how many (konata.count, 1–5) and where they walk (konata.offset, pt below
// the default line; negative = higher).
static NSInteger CLDKonataCount(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.count"];
    return [v respondsToSelector:@selector(integerValue)] ? MIN(5, MAX(1, [v integerValue])) : 3;
}
// konata.touch: 0 everything, 1 tap only, 2 drag only, 3 hands off (touches pass through).
static NSInteger CLDKonataTouch(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.touch"];
    return [v respondsToSelector:@selector(integerValue)] ? MIN(3, MAX(0, [v integerValue])) : 0;
}
// konata.size: a scale for all of them (owner 0.42: «размер ползунком»), 0.6 … 1.8.
static CGFloat CLDKonataSize(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.size"];
    return [v respondsToSelector:@selector(doubleValue)] ? MIN(1.8, MAX(0.6, [v doubleValue])) : 1.0;
}
// 0.69 (owner): the wave's colour — konata.waveColor «#RRGGBB», empty = the accent. A plain
// CoreGraphics colour on a «cld.» layer: the accent tint leaves both alone (a red wave stays red).
static NSString *CLDKonataWaveHex(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.waveColor"];
    return [v isKindOfClass:NSString.class] && [v length] == 7 && [v hasPrefix:@"#"] ? v : nil;
}
static void CLDKonataPaintWave(CAShapeLayer *w, CGFloat alpha) {
    NSString *hex = CLDKonataWaveHex();
    if (!hex) { w.strokeColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:alpha].CGColor; return; }
    unsigned v = 0;
    [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    CGFloat comps[4] = { ((v >> 16) & 0xFF) / 255.0, ((v >> 8) & 0xFF) / 255.0, (v & 0xFF) / 255.0, MIN(1, alpha + 0.15) };
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGColorRef c = CGColorCreate(sp, comps);
    w.strokeColor = c;
    CGColorRelease(c);
    CGColorSpaceRelease(sp);
}
// Height of the wave at x: crests of different heights (0.69, owner: «каждая волна может чуть выше,
// ниже другой быть»), repeating every 4 wavelengths so the endless slide stays seamless.
static CGFloat CLDKonataWaveY(CGFloat x, CGFloat lambda, CGFloat A) {
    CGFloat L = lambda * 4;
    // 0.70 (owner: «более динамичная, больше волны, но не переборщи»): crests 0.3–1.7 × A.
    // 0.75 (owner: «волны больше, но чуть разных размеров, а сами волны выше»): crests 0.3–1.8 × A of a
    // taller A, and each wave a little wider or narrower (±20 %) — the phase wobbles once per 4-wave
    // pattern and still gains exactly 4 turns over it, so the endless slide stays seamless.
    // 0.76 (owner: «верни, чтобы волны были просто волны, всегда на одном уровне, только волна на
    // несколько пикселей больше/меньше»): one plain sine at a fixed level; each crest only ±1.5 pt.
    CGFloat amp = A + 1.5 * sin(2 * M_PI * x / L) * (A > 0 ? 1 : 0);
    return amp * sin(x / lambda * 2 * M_PI);
}

static CGFloat CLDKonataOffset(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.offset"];
    return [v respondsToSelector:@selector(doubleValue)] ? MIN(40, MAX(-220, [v doubleValue])) : 0;
}

extern BOOL CLDZeroGFloating(void);
extern CGPoint CLDZeroGPull(void);

#pragma mark - TikTok's video screens

static NSHashTable<UIView *> *gVideoViews, *gBars;
static __weak UIView *gTabBar;

static void CLDNote(NSHashTable * __strong *table, UIView *v) {
    if (!*table) *table = [NSHashTable weakObjectsHashTable];
    [*table addObject:v];
}

%hook TTKFeedInteractionRootView
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) CLDNote(&gVideoViews, (UIView *)self);
}
%end

%hook AWEFeedPlayerBottomProgressBar
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) CLDNote(&gBars, (UIView *)self);
}
%end

%hook TTKTabBar
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) gTabBar = (UIView *)self;
}
%end

static BOOL CLDShows(UIView *v) {
    for (UIView *a = v; a; a = a.superview) if (a.hidden || a.alpha < 0.01) return NO;
    return v.window != nil;
}

static UIWindow *CLDKeyWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) {
            if (w.isKeyWindow) return w;
            if (!fallback && w.windowLevel == UIWindowLevelNormal) fallback = w;
        }
    }
    return fallback;
}

// A video is the main thing on screen and nothing (comments, share, the mod menu) is presented
// over it. Returns the view whose frame tells where the video ends, or nil.
static UIView *CLDActiveVideo(UIWindow *key) {
    if (!key) return nil;
    UIViewController *top = key.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    CGRect screen = key.bounds;
    CGPoint mid = CGPointMake(CGRectGetMidX(screen), CGRectGetMidY(screen));
    for (UIView *v in gVideoViews.allObjects) {
        if (v.window != key || !CLDShows(v)) continue;
        if (!CGRectContainsPoint([v convertRect:v.bounds toView:nil], mid)) continue;
        if (top.view && ![v isDescendantOfView:top.view]) continue;
        return v;
    }
    for (UIView *b in gBars.allObjects) {
        if (b.window != key || !CLDShows(b)) continue;
        CGRect r = [b convertRect:b.bounds toView:nil];
        if (CGRectGetMinY(r) < screen.size.height * 0.5 || CGRectGetMinX(r) < -1 || CGRectGetMaxX(r) > screen.size.width + 1) continue;
        if (top.view && ![b isDescendantOfView:top.view]) continue;
        return b;
    }
    return nil;
}

// Typing: the konatas step aside while the keyboard is up (owner 0.42: «везде, только при
// печатанье скрываются»).
static BOOL gKeyboardUp = NO;

// Where the konatas stand: the tab bar's top edge (a little into it, photo 6), else the bottom of
// the video (video pages have no tab bar, the comment field sits there).
static CGFloat CLDGround(UIWindow *key, __unused UIView *video) {
    // 0.61 (owner: «в разных разделах у конат меняется уровень»): ONE line on every screen — the
    // standard tab bar top + 20 pt, from the window and its safe area only. Neither TikTok's
    // bar (floating / see-through / hidden per tab) nor a video page's frame moves it any more.
    CGFloat H = key.bounds.size.height;
    return H - key.safeAreaInsets.bottom - 49 + 20;
}

#pragma mark - files: picture and sound

static NSURL *CLDKonataDir(void) {
    return CLDFilesDir(@"konata");
}

static NSURL *CLDKonataFile(NSString *key) {
    NSString *name = [CLDSettings.shared objectForKey:key];
    if (![name isKindOfClass:NSString.class] || !name.length) return nil;
    NSURL *u = [CLDKonataDir() URLByAppendingPathComponent:name];
    return [NSFileManager.defaultManager fileExistsAtPath:u.path] ? u : nil;
}

BOOL CLDKonataHasCustomSound(void) { return CLDKonataFile(@"konata.sound") != nil; }
BOOL CLDKonataHasCustomImage(void) { return CLDKonataFile(@"konata.image") != nil; }

static UIImage *gImage;
static UIImage *CLDKonataImage(void) {
    if (gImage) return gImage;
    NSURL *u = CLDKonataFile(@"konata.image");
    UIImage *img = u ? [UIImage imageWithContentsOfFile:u.path] : nil;
    if (!img) img = [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)konata_png length:konata_png_len freeWhenDone:NO] scale:3];
    gImage = img;
    return img;
}

static NSData *CLDKonataSound(void) {
    NSURL *u = CLDKonataFile(@"konata.sound");
    NSData *d = u ? [NSData dataWithContentsOfURL:u] : nil;
    return d ?: [NSData dataWithBytesNoCopy:(void *)konata_mp3 length:konata_mp3_len freeWhenDone:NO];
}

// 2.1.19: the built-in picture and sound, for the screamers (CLDPranks.x).
UIImage *CLDKonataBuiltinImage(void) { return [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)konata_png length:konata_png_len freeWhenDone:NO] scale:3]; }
NSData *CLDKonataBuiltinSound(void) { return [NSData dataWithBytesNoCopy:(void *)konata_mp3 length:konata_mp3_len freeWhenDone:NO]; }

static float CLDKonataVolume(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.volume"];
    return [v respondsToSelector:@selector(floatValue)] ? MIN(1, MAX(0, [v floatValue])) : 0.8f;
}

static NSMutableArray<AVAudioPlayer *> *gPlayers;

void CLDKonataPlaySound(void) {
    float vol = CLDKonataVolume();
    if (vol <= 0.001) return;
    NSError *err = nil;
    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithData:CLDKonataSound() error:&err];
    if (!p) { CLDLog(@"konata: sound not playable (%@)", err.localizedDescription); return; }
    p.volume = vol;
    [p prepareToPlay];
    [p play];
    if (!gPlayers) gPlayers = [NSMutableArray array];
    [gPlayers addObject:p];
    if (gPlayers.count > 6) {
        [gPlayers[0] stop];
        [gPlayers removeObjectAtIndex:0];
    }
    __weak AVAudioPlayer *wp = p;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((p.duration + 0.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        AVAudioPlayer *sp = wp;
        if (sp) [gPlayers removeObject:sp];
    });
}

// 2.1.47 (owner: «в зависимости от их размера сделай звук при нажатии выше/ниже»): a tap plays the sound faster and
// higher for a small konata, slower and lower for a big one (a varispeed, the way a smaller voice sounds). The sound is
// decoded once; the audio engine runs only while a sound plays and stops two seconds after the last one.
static AVAudioEngine *gKEngine;
static AVAudioPCMBuffer *gKBuffer;
static NSString *gKBufferKey;
static NSInteger gKLive;
static NSURL *CLDKonataSoundURL(void) {
    NSURL *u = CLDKonataFile(@"konata.sound");
    if (u) return u;
    NSURL *dir = CLDKonataDir();
    NSURL *b = [dir URLByAppendingPathComponent:@"builtin.mp3"];
    if (![NSFileManager.defaultManager fileExistsAtPath:b.path]) {
        [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
        [[NSData dataWithBytesNoCopy:(void *)konata_mp3 length:konata_mp3_len freeWhenDone:NO] writeToURL:b atomically:YES];
    }
    return [NSFileManager.defaultManager fileExistsAtPath:b.path] ? b : nil;
}
static AVAudioPCMBuffer *CLDKonataBuffer(void) {
    NSURL *u = CLDKonataSoundURL();
    if (!u) return nil;
    NSDate *m = [[NSFileManager.defaultManager attributesOfItemAtPath:u.path error:nil] fileModificationDate];
    NSString *key = [NSString stringWithFormat:@"%@|%f", u.path, m.timeIntervalSince1970];
    if (gKBuffer && [gKBufferKey isEqualToString:key]) return gKBuffer;
    NSError *err = nil;
    AVAudioFile *f = [[AVAudioFile alloc] initForReading:u error:&err];
    if (!f || f.length <= 0 || f.length > (AVAudioFramePosition)(f.processingFormat.sampleRate * 8)) return nil;
    AVAudioPCMBuffer *b = [[AVAudioPCMBuffer alloc] initWithPCMFormat:f.processingFormat frameCapacity:(AVAudioFrameCount)f.length];
    if (!b || ![f readIntoBuffer:b error:&err]) { CLDLog(@"konata: sound not decoded (%@)", err.localizedDescription); return nil; }
    gKBuffer = b;
    gKBufferKey = key;
    return b;
}
static void CLDKonataEngineRest(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gKLive <= 0 && gKEngine.isRunning) [gKEngine stop];
    });
}
static BOOL CLDKonataPlayPitched(float vol, float rate) {
    AVAudioPCMBuffer *buf = CLDKonataBuffer();
    if (!buf) return NO;
    if (!gKEngine) {
        gKEngine = [AVAudioEngine new];
        AVAudioEngine *created = gKEngine;
        [NSNotificationCenter.defaultCenter addObserverForName:AVAudioEngineConfigurationChangeNotification
                                                        object:created
                                                         queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            if (gKEngine == created) {
                [created stop];
                gKEngine = nil;
                gKLive = 0;
            }
        }];
    }
    AVAudioEngine *eng = gKEngine;
    AVAudioPlayerNode *pn = [AVAudioPlayerNode new];
    AVAudioUnitVarispeed *vs = [AVAudioUnitVarispeed new];
    vs.rate = rate;
    BOOL counted = NO;
    @try {
        [eng attachNode:pn];
        [eng attachNode:vs];
        [eng connect:pn to:vs format:buf.format];
        [eng connect:vs to:eng.mainMixerNode format:buf.format];
        if (!eng.isRunning) {
            NSError *err = nil;
            [eng prepare];
            if (![eng startAndReturnError:&err]) {
                CLDLog(@"konata: audio engine did not start (%@)", err.localizedDescription);
                [eng detachNode:pn]; [eng detachNode:vs];
                return NO;
            }
        }
        pn.volume = vol;
        gKLive++;
        counted = YES;
        [pn scheduleBuffer:buf atTime:nil options:0 completionCallbackType:AVAudioPlayerNodeCompletionDataPlayedBack
         completionHandler:^(__unused AVAudioPlayerNodeCompletionCallbackType t) {
            dispatch_async(dispatch_get_main_queue(), ^{
                @try { [pn stop]; [eng detachNode:pn]; [eng detachNode:vs]; } @catch (__unused NSException *e) {}
                gKLive = MAX(0, gKLive - 1);
                if (!gKLive) CLDKonataEngineRest();
            });
        }];
        [pn play];
    } @catch (NSException *e) {
        CLDLog(@"konata: audio engine %@", e.reason);
        @try { [pn stop]; [eng detachNode:pn]; [eng detachNode:vs]; } @catch (__unused NSException *e2) {}
        if (counted) gKLive = MAX(0, gKLive - 1);
        return NO;
    }
    return YES;
}
// The tap's sound for a konata `side` points tall: 62 pt (the middle one) is the sound as recorded.
static void CLDKonataPlaySoundFor(CGFloat side) {
    float vol = CLDKonataVolume();
    if (vol <= 0.001) return;
    float rate = (float)MIN(1.9, MAX(0.55, 62.0 / MAX(1.0, side)));
    if (fabsf(rate - 1) < 0.02 || !CLDKonataPlayPitched(vol, rate)) CLDKonataPlaySound();
}

#pragma mark - konata view

typedef NS_ENUM(NSInteger, CLDKState) { CLDKIdle, CLDKHop, CLDKDrag, CLDKFall, CLDKFloat };

@interface CLDKonataView : UIImageView
@property (nonatomic) CGFloat side, speed, x, y, vx, vy, q, tilt, face;
@property (nonatomic) CGFloat hopMin, hopMax, runMin, runMax;
@property (nonatomic) CLDKState state;
@property (nonatomic) CFTimeInterval wakeAt;
@property (nonatomic) CGPoint grab;
@property (nonatomic) CGFloat spin, lean;          // zero-g spin; lean from the finger while held
@property (nonatomic) CFTimeInterval grabAt;
@property (nonatomic) CGFloat flipLeft, flipRate;   // 0.69: a somersault in the air (radians to go, rad/s)
@end
@implementation CLDKonataView
@end

@interface CLDKonataStage : UIView
@property (nonatomic, strong) NSArray<CLDKonataView *> *konatas;
@property (nonatomic, strong) CAShapeLayer *wave;
@property (nonatomic) CGFloat ground;
@property (nonatomic) CGFloat scale;   // konata.size it was built with
@end

@implementation CLDKonataStage
// Only the konatas take touches; everything else falls through to TikTok.
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    if (self.hidden || self.alpha < 0.05 || CLDKonataTouch() == 3) return nil;
    for (CLDKonataView *k in self.konatas.reverseObjectEnumerator) {
        if (CGRectContainsPoint(CGRectInset(k.frame, 4, 4), p)) return k;
    }
    return nil;
}
@end

static CGFloat CLDRand(CGFloat a, CGFloat b) { return a + (b - a) * (arc4random_uniform(10001) / 10000.0); }

#pragma mark - director

@interface CLDKonataDirector : NSObject
@property (nonatomic, strong) CLDKonataStage *stage;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, strong) NSTimer *watch;
@property (nonatomic) CFTimeInterval last;
@property (nonatomic) BOOL shown, placed, floating;
@property (nonatomic) CGFloat waveWidth;
@property (nonatomic) CFTimeInterval lastVideo;   // last moment a video was under the konatas
@end

@implementation CLDKonataDirector

+ (instancetype)shared {
    static CLDKonataDirector *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [CLDKonataDirector new]; });
    return d;
}

- (void)pauseForBackground {
    [self.watch invalidate];
    self.watch = nil;
    [self show:NO];
    for (AVAudioPlayer *p in gPlayers) [p stop];
    [gPlayers removeAllObjects];
    if (gKEngine.isRunning) [gKEngine stop];
}

- (void)refresh {
    if (CLDKonataOn() && UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
        if (!self.watch) {
            self.watch = [NSTimer scheduledTimerWithTimeInterval:0.6 target:self selector:@selector(look) userInfo:nil repeats:YES];
            self.watch.tolerance = 0.2;   // 0.38: a lazier look is plenty (and lets iOS batch wake-ups)
            CLDLog(@"konata: on");
        }
        [self paintWave];
        if (self.stage && ((NSInteger)self.stage.konatas.count != CLDKonataCount() || fabs(self.stage.scale - CLDKonataSize()) > 0.01)) {
            // A new number of konatas: the stage is built again on the next look.
            [self show:NO];
            [self.stage removeFromSuperview];
            self.stage = nil;
            self.placed = NO;
            self.waveWidth = 0;
        }
    } else if (self.watch) {
        [self.watch invalidate];
        self.watch = nil;
        [self show:NO];
        [self.stage removeFromSuperview];
        self.stage = nil;
        self.placed = NO;
        CLDLog(@"konata: off");
    }
}

- (CLDKonataStage *)makeStage {
    CLDKonataStage *st = [CLDKonataStage new];
    st.alpha = 0;
    st.layer.zPosition = 900;
    CAShapeLayer *w = [CAShapeLayer layer];
    w.name = @"cld.wave";
    w.fillColor = UIColor.clearColor.CGColor;
    w.lineWidth = 2.2;
    w.lineCap = kCALineCapRound;
    [st.layer addSublayer:w];
    st.wave = w;
    // Up to five different konatas: small and quick, medium with high arcs, big and lazy, …
    CGFloat sides[5] = {52, 62, 72, 57, 67}, speeds[5] = {1.18, 1.0, 0.84, 1.08, 0.92};
    CGFloat hops[5][2] = {{12, 28}, {24, 50}, {10, 22}, {16, 36}, {20, 42}};
    CGFloat runs[5][2] = {{28, 70}, {50, 115}, {36, 85}, {40, 90}, {30, 100}};
    NSMutableArray *ks = [NSMutableArray array];
    NSInteger n = CLDKonataCount();
    for (int i = 0; i < n; i++) {
        CLDKonataView *k = [[CLDKonataView alloc] initWithImage:CLDKonataImage()];
        k.contentMode = UIViewContentModeScaleAspectFit;
        k.userInteractionEnabled = YES;
        CGFloat sc = CLDKonataSize();
        k.side = sides[i] * sc; k.speed = speeds[i]; k.face = 1;
        k.hopMin = hops[i][0] * sc; k.hopMax = hops[i][1] * sc; k.runMin = runs[i][0] * sc; k.runMax = runs[i][1] * sc;
        k.bounds = CGRectMake(0, 0, k.side, k.side);
        k.layer.anchorPoint = CGPointMake(0.5, 1.0);   // squash from the feet
        [k addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap:)]];
        [k addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)]];
        [st addSubview:k];
        [ks addObject:k];
    }
    st.konatas = ks;
    st.scale = CLDKonataSize();
    return st;
}

- (void)paintWave {
    CAShapeLayer *w = self.stage.wave;
    if (!w) return;
    CLDKonataPaintWave(w, 0.45);
}

// The wave: one sine a wavelength longer than the screen, slid left by a wavelength forever.
- (void)buildWave:(CGFloat)width {
    CAShapeLayer *w = self.stage.wave;
    if (!w || fabs(width - self.waveWidth) < 0.5) return;
    self.waveWidth = width;
    // 0.69: crests of different heights, slid by their whole 4-wave pattern, and the whole wave
    // slowly breathing taller and flatter — livelier, same cost (one path, two animations).
    const CGFloat lambda = 60, A = 5.0, L = lambda * 4, H = A * 1.6;   // 0.76: plain again
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(0, H)];
    for (CGFloat x = 0; x <= width + L; x += 2) [p addLineToPoint:CGPointMake(x, H + CLDKonataWaveY(x, lambda, A))];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    w.bounds = CGRectMake(0, 0, width + L, H * 2);
    w.anchorPoint = CGPointMake(0, 0.5);
    w.path = p.CGPath;
    [w removeAnimationForKey:@"cld.flow"];
    [w removeAnimationForKey:@"cld.breath"];
    w.position = CGPointMake(0, self.stage.ground);
    CABasicAnimation *flow = [CABasicAnimation animationWithKeyPath:@"position.x"];
    flow.fromValue = @0;
    flow.toValue = @(-L);
    flow.duration = 2.2 * 4;
    flow.repeatCount = HUGE_VALF;
    flow.removedOnCompletion = NO;
    CLDCapRate(flow, 60);
    [w addAnimation:flow forKey:@"cld.flow"];
    CABasicAnimation *breath = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
    breath.fromValue = @0.75;   // 0.75: never as flat as before
    breath.toValue = @1.3;
    breath.duration = 2.8;
    breath.autoreverses = YES;
    breath.repeatCount = HUGE_VALF;
    breath.removedOnCompletion = NO;
    breath.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    (void)breath;   // 0.76: no breathing — the wave keeps one level (owner)
    [CATransaction commit];
    [self paintWave];
}

- (void)look {
    if (!CLDKonataOn()) return;
    UIWindow *key = CLDKeyWindow();
    // Everywhere since 0.42 (was: only over a video); never while typing.
    UIView *video = CLDActiveVideo(key);
    extern BOOL CLDSystemSheetUp(void);
    if (!key || gKeyboardUp || CLDSystemSheetUp() || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        [self show:NO];
        if (CLDSystemSheetUp()) self.stage.hidden = YES;   // 0.68: not even an invisible layer over Files
        return;
    }
    if (!self.stage) self.stage = [self makeStage];
    CLDKonataStage *st = self.stage;
    st.hidden = NO;
    if (st.superview != key) { [key addSubview:st]; }
    if (!CGRectEqualToRect(st.frame, key.bounds)) st.frame = key.bounds;
    if (key.subviews.lastObject != st) [key bringSubviewToFront:st];
    CGFloat H = key.bounds.size.height;
    CGFloat ground = MIN(H - 6, MAX(H * 0.35, CLDGround(key, video) + CLDKonataOffset()));
    if (fabs(ground - st.ground) > 0.5) {
        st.ground = ground;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        st.wave.position = CGPointMake(st.wave.position.x, ground);
        [CATransaction commit];
    }
    [self buildWave:st.bounds.size.width];
    // The wave rides under a video. Video detection can blink for a frame while the feed scrolls,
    // so keep the wave through a short grace window instead of flashing it off (owner 0.54: «иногда
    // пропадает волна»). Also re-arm the endless flow animation if iOS stripped it (e.g. after the
    // app returned from the background) so the wave never freezes or vanishes.
    // 0.55 (owner): konatas on screen = the wave under them, on every tab (it vanished in the
    // inbox and friends, where no video is under the konatas).
    CFTimeInterval tnow = CACurrentMediaTime();
    if (video) self.lastVideo = tnow;
    BOOL wantWave = YES;
    st.wave.hidden = NO;
    if (wantWave && ![st.wave animationForKey:@"cld.flow"]) { self.waveWidth = 0; [self buildWave:st.bounds.size.width]; }
    NSInteger touch = CLDKonataTouch();
    for (CLDKonataView *k in st.konatas)
        for (UIGestureRecognizer *g in k.gestureRecognizers)
            g.enabled = [g isKindOfClass:UITapGestureRecognizer.class] ? (touch == 0 || touch == 1) : (touch == 0 || touch == 2);
    if (!self.placed) {
        self.placed = YES;
        CGFloat W = st.bounds.size.width;
        CFTimeInterval now = CACurrentMediaTime();
        NSUInteger n = st.konatas.count;
        for (NSUInteger i = 0; i < n; i++) {
            CLDKonataView *k = st.konatas[i];
            k.x = W * (0.14 + 0.72 * (i + 0.5) / n); k.y = ground; k.state = CLDKIdle;
            k.wakeAt = now + 0.4 + 0.5 * i;
        }
        CLDLog(@"konata: shown, ground y=%.0f", ground);
    }
    [self show:YES];
}

- (void)show:(BOOL)on {
    if (self.shown == on) return;
    self.shown = on;
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    if (self.stage.wave) self.stage.wave.speed = (on && !reduce) ? 1.0f : 0.0f;
    if (on) {
        if (!self.link) {
            self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
            // 0.71 (owner: «сделай анимации плавными»): up to 120 Hz on ProMotion (TikTok's Info.plist
            // already allows it), 60 elsewhere; the physics step uses the real frame time.
            if (@available(iOS 15.0, *)) self.link.preferredFrameRateRange = CAFrameRateRangeMake(40, 60, 60);   // 2.1.47: hops are smooth at 60
            else self.link.preferredFramesPerSecond = 60;
            [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        }
        self.last = 0;
        [UIView animateWithDuration:0.3 animations:^{ self.stage.alpha = 1; }];
    } else {
        [self.link invalidate];
        self.link = nil;
        [UIView animateWithDuration:0.2 animations:^{ self.stage.alpha = 0; }];
    }
}

// 0.75 (owner: «при падении конат сделай под ними как будто пыль»): a few soft puffs roll out to
// both sides along the ground and fade — more and further the harder the landing. Plain layers
// behind the konatas (named «cld.», so the accent tint leaves their colour alone), gone in 0.8 s.
- (void)dustAt:(CGFloat)x ground:(CGFloat)y power:(CGFloat)p side:(CGFloat)side {
    CLDKonataStage *st = self.stage;
    if (!st || st.hidden || st.alpha < 0.05) return;
    p = MIN(1, MAX(0, p));
    static CGColorRef dust;
    if (!dust) { CGFloat c[4] = {0.9, 0.88, 0.85, 1}; CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB(); dust = CGColorCreate(sp, c); CGColorSpaceRelease(sp); }
    CALayer *below = st.konatas.firstObject.layer;
    int n = 6 + (int)lround(p * 6);
    NSMutableArray<CALayer *> *puffs = [NSMutableArray array];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (int i = 0; i < n; i++) {
        CGFloat r = side * CLDRand(0.05, 0.1) * (0.85 + p * 0.6);
        CALayer *puff = [CALayer layer];
        puff.name = @"cld.dust";
        puff.backgroundColor = dust;
        puff.bounds = CGRectMake(0, 0, r * 2, r * 2);
        puff.cornerRadius = r;
        puff.opacity = 0;
        CGPoint from = CGPointMake(x + CLDRand(-side * 0.18, side * 0.18), y - r * 0.6);
        puff.position = from;
        if (below.superlayer == st.layer) [st.layer insertSublayer:puff below:below]; else [st.layer addSublayer:puff];
        CGFloat dir = (i % 2) ? 1 : -1;
        CGPoint to = CGPointMake(from.x + dir * side * CLDRand(0.3, 0.85) * (0.6 + p),
                                 from.y - side * CLDRand(0.04, 0.28) * (0.6 + p));
        CABasicAnimation *pos = [CABasicAnimation animationWithKeyPath:@"position"];
        pos.fromValue = [NSValue valueWithCGPoint:from];
        pos.toValue = [NSValue valueWithCGPoint:to];
        pos.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.15 :0.7 :0.3 :1];
        CABasicAnimation *sc = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        sc.fromValue = @0.5;
        sc.toValue = @(1.6 + p * 0.6);
        CAKeyframeAnimation *op = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        op.values = @[@0, @(0.55 + 0.25 * p), @0];
        op.keyTimes = @[@0, @0.12, @1];
        CAAnimationGroup *g = [CAAnimationGroup animation];
        g.animations = @[pos, sc, op];
        g.duration = CLDRand(0.45, 0.7);
        g.fillMode = kCAFillModeForwards;
        g.removedOnCompletion = NO;
        [puff addAnimation:g forKey:@"cld.dust"];
        [puffs addObject:puff];
    }
    [CATransaction commit];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        for (CALayer *l in puffs) [l removeFromSuperlayer];
    });
}

- (void)hop:(CLDKonataView *)k height:(CGFloat)h run:(CGFloat)dist {
    CGFloat W = self.stage.bounds.size.width;
    CGFloat dir = k.face;
    if (k.x < W * 0.18) dir = 1;
    else if (k.x > W * 0.82) dir = -1;
    else if (arc4random_uniform(10) < 3) dir = -dir;
    CGFloat g = 2200 * k.speed;
    CGFloat vy0 = sqrt(2 * g * h), T = 2 * vy0 / g;
    k.vy = -vy0;
    k.vx = dir * dist / MAX(T, 0.05);
    k.face = dir;
    k.state = CLDKHop;
}

- (void)step:(CADisplayLink *)link {
    CFTimeInterval now = CACurrentMediaTime();
    CGFloat dt = self.last > 0 ? MIN(now - self.last, 1.0 / 20) : 1.0 / 60;
    self.last = now;
    CLDKonataStage *st = self.stage;
    CGFloat W = st.bounds.size.width, H = st.bounds.size.height, G = st.ground;
    // Zero-g (Развлечения → Невесомость): the konatas float with the rest of the screen and
    // drop back down when it lands.
    BOOL zeroG = CLDZeroGFloating();
    if (zeroG != self.floating) {
        self.floating = zeroG;
        for (CLDKonataView *k in st.konatas) {
            if (k.state == CLDKDrag) continue;
            if (zeroG) {
                double dir = CLDRand(0, 2 * M_PI), speed = CLDRand(250, 600);
                k.vx = cos(dir) * speed; k.vy = sin(dir) * speed;
                k.spin = CLDRand(-3, 3);
                k.state = CLDKFloat;
            } else if (k.state == CLDKFloat) {
                k.state = CLDKFall;
            }
        }
    }
    CGPoint pull = zeroG ? CLDZeroGPull() : CGPointZero;
    for (CLDKonataView *k in st.konatas) {
        CGFloat half = k.side / 2, g = 2200 * k.speed;
        CGFloat stretch = 0;
        switch (k.state) {
            case CLDKIdle:
                k.y = G;
                if (now >= k.wakeAt) {
                    // 0.69 (owner: «чтобы конаты иногда высоко подпрыгивали и сальто крутили быстренько»):
                    // about one hop in ten is a high one with a full flip that lands right side up.
                    if (arc4random_uniform(100) < 10) {
                        CGFloat hh = MIN(k.hopMax * CLDRand(2.4, 3.2), MAX(k.hopMax, G - k.side - 40));
                        [self hop:k height:hh run:CLDRand(k.runMin, k.runMax) * 0.6];
                        CGFloat gg = 2200 * k.speed, T = 2 * sqrt(2 * gg * hh) / gg;
                        k.flipLeft = 2 * M_PI;
                        k.flipRate = 2 * M_PI / MAX(0.25, T * 0.8);   // done a little before landing
                    } else {
                        [self hop:k height:CLDRand(k.hopMin, k.hopMax) run:CLDRand(k.runMin, k.runMax)];
                    }
                }
                break;
            case CLDKHop:
            case CLDKFall: {
                k.vy += g * dt;
                k.x += k.vx * dt;
                k.y += k.vy * dt;
                stretch = -0.05;
                if (k.flipLeft > 0) {   // the somersault: forwards, the way it runs
                    CGFloat d = MIN(k.flipLeft, k.flipRate * dt);
                    k.flipLeft -= d;
                    k.tilt += (k.face >= 0 ? d : -d);
                    if (k.flipLeft <= 0) k.tilt = 0;
                    stretch = -0.1;
                }
                if (k.x < half + 2) { k.x = half + 2; k.vx = fabs(k.vx) * (k.state == CLDKFall ? 0.5 : 1); k.face = 1; }
                if (k.x > W - half - 2) { k.x = W - half - 2; k.vx = -fabs(k.vx) * (k.state == CLDKFall ? 0.5 : 1); k.face = -1; }
                if (k.y < k.side + 8 && k.vy < 0) { k.y = k.side + 8; k.vy = 0; }
                if (k.y >= G && k.vy > 0) {
                    CGFloat impact = k.vy;
                    k.y = G;
                    // 0.75: dust under a real landing — a throw / drop, a high hop (not every small hop).
                    if (k.state == CLDKFall ? impact > 250 : impact > 650)
                        [self dustAt:k.x ground:G power:(impact - 250) / 1600 side:k.side];
                    if (k.flipLeft > 0) { k.flipLeft = 0; k.tilt = 0; }
                    k.q = MIN(0.24, 0.06 + impact / 5000);
                    if (k.state == CLDKFall && impact > 420) {
                        k.vy = -impact * 0.32;   // a bounce after being thrown
                        k.vx *= 0.6;
                    } else {
                        k.vy = 0; k.vx = 0;
                        k.state = CLDKIdle;
                        // Bouncy runs: often a quick next hop, sometimes a rest.
                        CGFloat wait = arc4random_uniform(10) < 6 ? CLDRand(0.06, 0.22) : CLDRand(0.6, 2.2);
                        k.wakeAt = now + wait / k.speed;
                    }
                }
                break;
            }
            case CLDKFloat: {
                CGFloat drag = pow(0.55, dt);
                k.vx = (k.vx + pull.x * dt) * drag;
                k.vy = (k.vy + pull.y * dt) * drag;
                k.x += k.vx * dt;
                k.y += k.vy * dt;
                if (k.x < half) { k.x = half; k.vx = fabs(k.vx) * 0.7; k.spin = -k.spin * 0.8; }
                if (k.x > W - half) { k.x = W - half; k.vx = -fabs(k.vx) * 0.7; k.spin = -k.spin * 0.8; }
                if (k.y < k.side) { k.y = k.side; k.vy = fabs(k.vy) * 0.7; }
                if (k.y > H) { k.y = H; k.vy = -fabs(k.vy) * 0.7; }
                k.spin *= pow(0.8, dt);
                k.tilt += k.spin * dt;
                break;
            }
            case CLDKDrag:
                stretch = -0.08;
                // Held by the head: a gentle sway from side to side, plus a lean with the finger.
                k.lean *= 1 - MIN(1, dt * 4);
                k.tilt = k.lean + 0.15 * sin((now - k.grabAt) * 5.5);
                break;
        }
        k.q += (stretch - k.q) * MIN(1, dt * (k.q > stretch ? 9 : 14));
        if (k.state != CLDKDrag && k.state != CLDKFloat && k.flipLeft <= 0) k.tilt *= 1 - MIN(1, dt * 6);
        CGAffineTransform t = CGAffineTransformMakeRotation(k.tilt);
        t = CGAffineTransformScale(t, k.face * (1 + k.q * 0.7), 1 - k.q);
        k.transform = t;
        k.layer.position = CGPointMake(k.x, k.y);
    }
}

#pragma mark gestures

- (void)tap:(UITapGestureRecognizer *)g {
    CLDKonataView *k = (CLDKonataView *)g.view;
    if (![k isKindOfClass:CLDKonataView.class]) return;
    CLDKonataPlaySoundFor(k.side);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft] impactOccurred];
    [self bubbleOver:k];
    [self heartsOver:k];
    if (k.state == CLDKIdle) [self hop:k height:20 run:0];
}

- (void)pan:(UIPanGestureRecognizer *)g {
    CLDKonataView *k = (CLDKonataView *)g.view;
    CLDKonataStage *st = self.stage;
    if (![k isKindOfClass:CLDKonataView.class] || !st) return;
    CGPoint p = [g locationInView:st];
    switch (g.state) {
        case UIGestureRecognizerStateBegan:
            k.state = CLDKDrag;
            k.grabAt = CACurrentMediaTime();
            k.lean = 0;
            k.grab = CGPointMake(k.x - p.x, k.y - p.y);
            [st bringSubviewToFront:k];
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
            break;
        case UIGestureRecognizerStateChanged: {
            CGFloat half = k.side / 2;
            k.x = MIN(st.bounds.size.width - half, MAX(half, p.x + k.grab.x));
            k.y = MIN(self.floating ? st.bounds.size.height : st.ground, MAX(k.side + 8, p.y + k.grab.y));
            CGPoint v = [g velocityInView:st];
            k.lean = MIN(0.35, MAX(-0.35, v.x / 2500));
            if (fabs(v.x) > 60) k.face = v.x < 0 ? -1 : 1;
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            CGPoint v = [g velocityInView:st];
            // 0.73 (owner: «верни старую гравитацию конатам, как они раньше подкидывались»): the
            // pre-0.69 throw again.
            k.vx = MIN(1400, MAX(-1400, v.x)) * 0.6;
            k.vy = MIN(1600, MAX(-1600, v.y)) * 0.6;
            k.state = self.floating ? CLDKFloat : CLDKFall;
            break;
        }
        default: break;
    }
}

#pragma mark reactions

// 0.84 (owner: «конатам можно менять список фраз при нажатии, но с лимитом по символам»): the
// phrases live in konata.phrases (up to 12, each up to 16 characters); empty → the standard ones.
static const NSUInteger kPhraseMax = 16, kPhraseCount = 12;
static NSArray<NSString *> *CLDKonataDefaultPhrases(void) { return @[CLDL(@"мур"), CLDL(@"ням!"), CLDL(@"ня~"), CLDL(@"мур-мур")]; }
static NSArray<NSString *> *CLDKonataPhrases(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.phrases"];
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:NSArray.class])
        for (id p in v) if ([p isKindOfClass:NSString.class] && [(NSString *)p length]) [out addObject:p];
    return out.count ? out : CLDKonataDefaultPhrases();
}
static NSArray<NSString *> *CLDKonataParsePhrases(NSString *text) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *raw in [text componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@",\n;"]]) {
        NSString *p = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!p.length) continue;
        if (p.length > kPhraseMax) p = [p substringToIndex:[p rangeOfComposedCharacterSequenceAtIndex:kPhraseMax - 1].location +
                                                          [p rangeOfComposedCharacterSequenceAtIndex:kPhraseMax - 1].length];
        [out addObject:p];
        if (out.count >= kPhraseCount) break;
    }
    return out;
}

- (void)bubbleOver:(CLDKonataView *)k {
    NSArray *words = CLDKonataPhrases();
    UILabel *b = [UILabel new];
    b.text = words[arc4random_uniform((uint32_t)words.count)];
    b.font = [CLDTheme.shared displayFontOfSize:13 weight:UIFontWeightBold];
    b.textColor = [UIColor colorWithWhite:0.12 alpha:1];
    b.backgroundColor = UIColor.whiteColor;
    b.textAlignment = NSTextAlignmentCenter;
    b.layer.cornerRadius = 11;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.clipsToBounds = YES;
    CGSize s = [b sizeThatFits:CGSizeMake(200, 40)];
    b.bounds = CGRectMake(0, 0, s.width + 18, 22);
    b.center = CGPointMake(k.x, k.y - k.side - 16);
    b.transform = CGAffineTransformMakeScale(0.3, 0.3);
    b.alpha = 0;
    [self.stage addSubview:b];
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:0
                     animations:^{ b.transform = CGAffineTransformIdentity; b.alpha = 1; } completion:nil];
    [UIView animateWithDuration:0.35 delay:1.1 options:UIViewAnimationOptionCurveEaseIn
                     animations:^{ b.alpha = 0; b.transform = CGAffineTransformMakeTranslation(0, -10); }
                     completion:^(__unused BOOL f) { [b removeFromSuperview]; }];
}

- (void)heartsOver:(CLDKonataView *)k {
    for (int i = 0; i < 3; i++) {
        UILabel *h = [UILabel new];
        h.text = @"♥";
        h.font = [UIFont systemFontOfSize:CLDRand(12, 19) weight:UIFontWeightBold];
        h.textColor = [UIColor colorWithRed:1.0 green:0.42 blue:0.62 alpha:1];
        [h sizeToFit];
        h.center = CGPointMake(k.x + CLDRand(-k.side * 0.3, k.side * 0.3), k.y - k.side * 0.8);
        h.alpha = 0;
        [self.stage addSubview:h];
        CGFloat dx = CLDRand(-22, 22), dy = CLDRand(40, 72);
        [UIView animateWithDuration:0.2 delay:0.08 * i options:0 animations:^{ h.alpha = 1; } completion:nil];
        [UIView animateWithDuration:1.2 delay:0.08 * i options:UIViewAnimationOptionCurveEaseOut animations:^{
            h.center = CGPointMake(h.center.x + dx, h.center.y - dy);
            h.transform = CGAffineTransformMakeScale(1.2, 1.2);
        } completion:nil];
        [UIView animateWithDuration:0.45 delay:0.85 + 0.08 * i options:0 animations:^{ h.alpha = 0; }
                         completion:^(__unused BOOL f) { [h removeFromSuperview]; }];
    }
}

- (void)reloadImages {
    gImage = nil;
    for (CLDKonataView *k in self.stage.konatas) k.image = CLDKonataImage();
}

@end

#pragma mark - menu: own sound / picture

@interface CLDKonataImporter : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) void (^done)(NSString *status);
@property (nonatomic, weak) UIViewController *host;
@end

static CLDKonataImporter *gImporter;   // alive while a picker is open
void CLDKonataPickSoundSystem(UIViewController *host, void (^done)(NSString *));

static void CLDPresentWhenFree(UIViewController *host, UIViewController *vc, int tries) {
    if (!host.presentedViewController) { [host presentViewController:vc animated:YES completion:nil]; return; }
    if (tries > 20) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDPresentWhenFree(host, vc, tries + 1);
    });
}

static void CLDRemoveFiles(NSString *prefix) {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *n in [fm contentsOfDirectoryAtPath:CLDKonataDir().path error:nil] ?: @[])
        if ([n hasPrefix:prefix]) [fm removeItemAtURL:[CLDKonataDir() URLByAppendingPathComponent:n] error:nil];
}

#pragma mark - sound: trim to 4 s, or take it from a video in Photos

// Any audio (a picked file, a video's track) → konata's sound.m4a, the part in `range`.
static void CLDKonataExportSound(AVAsset *asset, CMTimeRange range, void (^done)(BOOL ok, double seconds)) {
    AVAssetExportSession *ex = [[AVAssetExportSession alloc] initWithAsset:asset presetName:AVAssetExportPresetAppleM4A];
    if (!ex) { done(NO, 0); return; }
    NSURL *tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"konata-%u.m4a", arc4random()]]];
    ex.outputURL = tmp;
    ex.outputFileType = AVFileTypeAppleM4A;
    ex.timeRange = range;
    [ex exportAsynchronouslyWithCompletionHandler:^{
        BOOL ok = ex.status == AVAssetExportSessionStatusCompleted;
        if (ok) {
            NSFileManager *fm = NSFileManager.defaultManager;
            [fm createDirectoryAtURL:CLDKonataDir() withIntermediateDirectories:YES attributes:nil error:nil];
            CLDRemoveFiles(@"sound.");
            ok = [fm moveItemAtURL:tmp toURL:[CLDKonataDir() URLByAppendingPathComponent:@"sound.m4a"] error:nil];
        }
        if (!ok) CLDLog(@"konata: sound export failed %@", ex.error);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ok) [CLDSettings.shared setObject:@"sound.m4a" forKey:@"konata.sound"];
            done(ok, CMTimeGetSeconds(range.duration));
        });
    }];
}

// «Обрезать звук» (owner 0.42): a longer sound is not refused — pick its start and length
// (≤ 4 s), listen, save.
@interface CLDKonataTrimVC : UIViewController
@property (nonatomic, strong) AVAsset *asset;
@property (nonatomic) double total;
@property (nonatomic, copy) void (^done)(NSString *status);
@end

@implementation CLDKonataTrimVC {
    UISlider *_start, *_length;
    UILabel *_info;
    AVPlayer *_player;
    BOOL _saving;
}

- (UILabel *)caption:(NSString *)text {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [CLDTheme.shared bodyFontOfSize:13 weight:UIFontWeightMedium];
    l.textColor = CLDTheme.shared.textMuted;
    l.numberOfLines = 0;
    return l;
}

- (UIButton *)button:(NSString *)title filled:(BOOL)filled action:(SEL)action {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:filled ? t.controlOnFg : t.textPrimary forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    b.backgroundColor = filled ? t.controlOn : [t.textMuted colorWithAlphaComponent:0.14];
    b.layer.cornerRadius = 16;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintEqualToConstant:50].active = YES;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_player pause];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Обрезать звук");
    title.font = [t displayFontOfSize:22 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    _start = [UISlider new];
    _start.minimumValue = 0;
    _start.maximumValue = MAX(0, self.total - 0.5);
    _length = [UISlider new];
    _length.minimumValue = 0.5;
    _length.maximumValue = MIN(4.0, self.total);
    _length.value = _length.maximumValue;
    for (UISlider *s in @[_start, _length]) {
        s.minimumTrackTintColor = t.controlOn;
        [s addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
    }
    _info = [UILabel new];
    _info.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
    _info.textColor = t.textPrimary;
    _info.textAlignment = NSTextAlignmentCenter;
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[
        title, [self caption:CLDL(@"Звук длиннее 4 секунд — выберите кусочек")],
        [self caption:CLDL(@"Начало")], _start, [self caption:CLDL(@"Длина (до 4 с)")], _length, _info,
        [self button:CLDL(@"Послушать") filled:NO action:@selector(listen)],
        [self button:CLDL(@"Сохранить") filled:YES action:@selector(save)] ]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12;
    [st setCustomSpacing:20 afterView:title];
    [st setCustomSpacing:20 afterView:_info];
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:24],
        [st.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [st.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20] ]];
    [self changed];
}

- (CMTimeRange)range {
    double start = MIN(_start.value, MAX(0, self.total - _length.value));
    return CMTimeRangeMake(CMTimeMakeWithSeconds(start, 600), CMTimeMakeWithSeconds(_length.value, 600));
}

- (void)changed {
    CMTimeRange r = [self range];
    double a = CMTimeGetSeconds(r.start), b = a + CMTimeGetSeconds(r.duration);
    _info.text = [NSString stringWithFormat:CLDL(@"%.1f – %.1f с из %.1f"), a, b, self.total];
}

- (void)listen {
    CMTimeRange r = [self range];
    if (!_player) _player = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:self.asset]];
    [_player pause];
    [_player seekToTime:r.start toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
    _player.currentItem.forwardPlaybackEndTime = CMTimeAdd(r.start, r.duration);
    [_player play];
}

- (void)save {
    if (_saving) return;
    _saving = YES;
    [_player pause];
    __weak typeof(self) ws = self;
    CLDKonataExportSound(self.asset, [self range], ^(BOOL ok, double seconds) {
        CLDKonataTrimVC *vc = ws;
        void (^d)(NSString *) = vc.done;
        [vc dismissViewControllerAnimated:YES completion:^{
            if (d) d(ok ? [NSString stringWithFormat:CLDL(@"Свой звук: %.1f с"), seconds] : CLDL(@"Не удалось сохранить звук"));
        }];
    });
}
@end

// A sound to use: short enough → straight in, longer → the trim screen over `host`.
static void CLDKonataUseSound(UIViewController *host, AVAsset *asset, void (^done)(NSString *)) {
    [asset loadValuesAsynchronouslyForKeys:@[@"duration", @"tracks"] completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            double d = CMTimeGetSeconds(asset.duration);
            BOOL audio = [asset tracksWithMediaType:AVMediaTypeAudio].count > 0;
            if (!audio || !(d > 0.05)) { if (done) done(@"Не удалось прочитать этот звук"); return; }
            if (d <= 4.05) {
                CLDKonataExportSound(asset, CMTimeRangeMake(kCMTimeZero, asset.duration), ^(BOOL ok, double s) {
                    if (done) done(ok ? [NSString stringWithFormat:CLDL(@"Свой звук: %.1f с"), s] : CLDL(@"Не удалось сохранить звук"));
                });
                return;
            }
            if (!host.view.window) return;
            CLDKonataTrimVC *vc = [CLDKonataTrimVC new];
            vc.asset = asset;
            vc.total = d;
            vc.done = done;
            vc.modalPresentationStyle = UIModalPresentationPageSheet;
            CLDPresentWhenFree(host, vc, 0);
        });
    }];
}

@implementation CLDKonataImporter
- (void)finish:(NSString *)status {
    void (^d)(NSString *) = self.done;
    self.done = nil;
    gImporter = nil;
    dispatch_async(dispatch_get_main_queue(), ^{ if (d) d(status); });
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *src = urls.firstObject;
    if (!src) { [self finish:nil]; return; }
    NSError *err = nil;
    AVAudioPlayer *probe = [[AVAudioPlayer alloc] initWithContentsOfURL:src error:&err];
    if (!probe) { [self finish:CLDL(@"Не удалось прочитать этот звук")]; return; }
    NSTimeInterval d = probe.duration;
    if (d > 4.05) {
        // Longer: keep a copy (the picker's file goes away) and offer the trim screen.
        NSURL *keep = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
                       [@"konata-src." stringByAppendingString:src.pathExtension.length ? src.pathExtension : @"m4a"]]];
        [NSFileManager.defaultManager removeItemAtURL:keep error:nil];
        if (![NSFileManager.defaultManager copyItemAtURL:src toURL:keep error:nil]) { [self finish:CLDL(@"Не удалось прочитать этот звук")]; return; }
        void (^d2)(NSString *) = self.done;
        UIViewController *host = self.host;
        self.done = nil;
        gImporter = nil;
        dispatch_async(dispatch_get_main_queue(), ^{ CLDKonataUseSound(host, [AVURLAsset URLAssetWithURL:keep options:nil], d2); });
        return;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtURL:CLDKonataDir() withIntermediateDirectories:YES attributes:nil error:nil];
    CLDRemoveFiles(@"sound.");
    NSString *ext = src.pathExtension.length ? src.pathExtension.lowercaseString : @"m4a";
    NSString *name = [@"sound." stringByAppendingString:ext];
    NSURL *dst = [CLDKonataDir() URLByAppendingPathComponent:name];
    if (![fm copyItemAtURL:src toURL:dst error:&err]) { [self finish:CLDL(@"Не удалось сохранить звук")]; return; }
    [CLDSettings.shared setObject:name forKey:@"konata.sound"];
    CLDLog(@"konata: own sound %@ (%.1f s)", name, d);
    [self finish:[NSString stringWithFormat:CLDL(@"Свой звук: %.1f с"), d]];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller { [self finish:nil]; }

@end

void CLDKonataPickSoundSystem(UIViewController *host, void (^done)(NSString *));

// 0.61 (owner: «со звуком конат то же самое — выбираешь файл из проводника»): straight to the
// system Files window (the picker traces showed the app responsive; Files itself takes ~1 s).
void CLDKonataPickSound(UIViewController *host, void (^done)(NSString *)) {
    CLDKonataPickSoundSystem(host, done);
}

void CLDKonataPickSoundSystem(UIViewController *host, void (^done)(NSString *)) {
    gImporter = [CLDKonataImporter new];
    gImporter.done = done;
    gImporter.host = host;
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeAudio] asCopy:YES];
    p.delegate = gImporter;
    p.allowsMultipleSelection = NO;
    [CLDPickerHost present:p from:host];
}

@interface CLDKPhotoGrid : UICollectionViewController
@property(nonatomic,strong) PHFetchResult<PHAsset *> *photos;
@property(nonatomic) BOOL videos;                 // pick a video: its sound
@property(nonatomic,copy) void (^onImage)(UIImage *img);   // any other caller: the picked picture
@property(nonatomic,weak) UIViewController *host;
@property(nonatomic,copy) void (^done)(NSString *);
@property(nonatomic) BOOL loading;
@end

@implementation CLDKPhotoGrid
- (void)viewDidLoad {
    [super viewDidLoad];
    if (!self.title) self.title = CLDL(@"Фото конаты");
    self.collectionView.backgroundColor = UIColor.systemBackgroundColor;
    [self.collectionView registerClass:UICollectionViewCell.class forCellWithReuseIdentifier:@"photo"];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
}
- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)section { return self.photos.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    UICollectionViewCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"photo" forIndexPath:ip];
    UIImageView *iv = (UIImageView *)[cell.contentView viewWithTag:71];
    if (!iv) {
        iv = [[UIImageView alloc] initWithFrame:cell.contentView.bounds];
        iv.tag = 71;
        iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        [cell.contentView addSubview:iv];
    }
    iv.image = nil;
    PHAsset *asset = self.photos[ip.item];
    cell.tag = ip.item;
    [PHImageManager.defaultManager requestImageForAsset:asset targetSize:CGSizeMake(180,180) contentMode:PHImageContentModeAspectFill options:nil resultHandler:^(UIImage *img, NSDictionary *info) {
        if (!img) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (cell.tag == ip.item) iv.image = img;
        });
    }];
    return cell;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    if (self.loading) return;
    self.loading = YES;
    if (self.videos) {
        self.title = CLDL(@"Загрузка видео…");
        PHVideoRequestOptions *vo = [PHVideoRequestOptions new];
        vo.networkAccessAllowed = YES;
        vo.deliveryMode = PHVideoRequestOptionsDeliveryModeHighQualityFormat;
        __weak typeof(self) wg = self;
        [PHImageManager.defaultManager requestAVAssetForVideo:self.photos[ip.item] options:vo resultHandler:^(AVAsset *asset, AVAudioMix *mix, NSDictionary *info) {
            dispatch_async(dispatch_get_main_queue(), ^{
                CLDKPhotoGrid *grid = wg;
                if (!grid) return;
                grid.loading = NO;
                UIViewController *host = grid.host;
                void (^d)(NSString *) = grid.done;
                [grid dismissViewControllerAnimated:YES completion:^{
                    if (asset) CLDKonataUseSound(host, asset, d);
                    else if (d) d(@"Не удалось загрузить видео");
                }];
            });
        }];
        return;
    }
    self.title = CLDL(@"Загрузка фото…");
    if (self.onImage) {
        // 0.77: the original file, so a PNG / HEIC with a transparent background stays transparent
        // (the sized request below hands back a flattened copy). Large photos are scaled to ≤ 1024 px.
        PHImageRequestOptions *o = [PHImageRequestOptions new];
        o.deliveryMode = PHImageRequestOptionsDeliveryModeHighQualityFormat;
        o.networkAccessAllowed = YES;
        o.version = PHImageRequestOptionsVersionCurrent;
        __weak typeof(self) ws0 = self;
        [PHImageManager.defaultManager requestImageDataAndOrientationForAsset:self.photos[ip.item] options:o
                                                                resultHandler:^(NSData *data, __unused NSString *uti, __unused CGImagePropertyOrientation orient, __unused NSDictionary *info) {
            UIImage *img = data ? [UIImage imageWithData:data] : nil;
            if (img && MAX(img.size.width, img.size.height) > 1024) {
                CGFloat k = 1024 / MAX(img.size.width, img.size.height);
                UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
                f.scale = 1;
                f.opaque = NO;
                img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(img.size.width * k, img.size.height * k) format:f]
                       imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [img drawInRect:CGRectMake(0, 0, img.size.width * k, img.size.height * k)]; }];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                CLDKPhotoGrid *grid = ws0;
                if (!grid || !grid.view.window || grid.navigationController.isBeingDismissed) return;
                grid.loading = NO;
                void (^cb)(UIImage *) = grid.onImage;
                [grid dismissViewControllerAnimated:YES completion:^{ if (img) cb(img); }];
            });
        }];
        return;
    }
    // 2.1.8 (owner: «если загружаешь картинку для конаты без фона, то она без фона и используется»): the sized request
    // gave back a flattened copy (a white / black fill behind the picture). The file's own data keeps its transparency;
    // it is scaled down to ≤ 600 px with a transparent canvas.
    PHImageRequestOptions *opts = [PHImageRequestOptions new];
    opts.deliveryMode = PHImageRequestOptionsDeliveryModeHighQualityFormat;
    opts.networkAccessAllowed = YES;
    opts.version = PHImageRequestOptionsVersionCurrent;
    __weak typeof(self) weakSelf = self;
    [PHImageManager.defaultManager requestImageDataAndOrientationForAsset:self.photos[ip.item] options:opts
                                                            resultHandler:^(NSData *data, __unused NSString *uti, __unused CGImagePropertyOrientation orient, __unused NSDictionary *info) {
        UIImage *img = data ? [UIImage imageWithData:data] : nil;
        if (img && MAX(img.size.width, img.size.height) > 600) {
            CGFloat k = 600 / MAX(img.size.width, img.size.height);
            UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
            f.scale = 1;
            f.opaque = NO;
            UIImage *src = img;
            img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(src.size.width * k, src.size.height * k) format:f]
                   imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [src drawInRect:CGRectMake(0, 0, src.size.width * k, src.size.height * k)]; }];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDKPhotoGrid *grid = weakSelf;
            if (!grid || !grid.view.window || grid.navigationController.isBeingDismissed) return;
            grid.loading = NO;
            if (grid.onImage) {
                void (^cb)(UIImage *) = grid.onImage;
                [grid dismissViewControllerAnimated:YES completion:^{ cb(img); }];
                return;
            }
            NSURL *dir = CLDKonataDir();
            NSData *png = img ? UIImagePNGRepresentation(img) : nil;
            BOOL ok = png.length && [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil] &&
                [png writeToURL:[dir URLByAppendingPathComponent:@"image.png"] atomically:YES];
            if (ok) {
                [CLDSettings.shared setObject:@"image.png" forKey:@"konata.image"];
                [CLDKonataDirector.shared reloadImages];
            }
            [grid dismissViewControllerAnimated:YES completion:^{ if (grid.done) grid.done(ok ? CLDL(@"Своя картинка") : CLDL(@"Не удалось загрузить фото")); }];
        });
    }];
}
@end

static void CLDKonataPickMedia(UIViewController *host, BOOL videos, void (^done)(NSString *));
void CLDKonataPickImage(UIViewController *host, void (^done)(NSString *)) { CLDKonataPickMedia(host, NO, done); }
void CLDKonataPickVideoSound(UIViewController *host, void (^done)(NSString *)) { CLDKonataPickMedia(host, YES, done); }
static void CLDKonataPickMediaEx(UIViewController *host, BOOL videos, void (^done)(NSString *), void (^onImage)(UIImage *));
static void CLDKonataPickMedia(UIViewController *host, BOOL videos, void (^done)(NSString *)) { CLDKonataPickMediaEx(host, videos, done, nil); }
void CLDPickPhoto(UIViewController *host, void (^done)(UIImage *img)) { CLDKonataPickMediaEx(host, NO, nil, done); }
static void CLDKonataPickMediaEx(UIViewController *host, BOOL videos, void (^done)(NSString *), void (^onImage)(UIImage *)) {
    if (host.presentedViewController) return;
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelReadWrite handler:^(PHAuthorizationStatus status) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!host.view.window || host.presentedViewController) return;
            if (status != PHAuthorizationStatusAuthorized && status != PHAuthorizationStatusLimited) {
                if (done) done(@"Разрешите доступ к выбранным фото в настройках iOS");
                return;
            }
            PHFetchOptions *opts = [PHFetchOptions new];
            opts.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:@"creationDate" ascending:NO]];
            UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
            CGFloat side = floor((host.view.bounds.size.width - 8) / 3);
            layout.itemSize = CGSizeMake(side, side);
            layout.minimumInteritemSpacing = layout.minimumLineSpacing = 2;
            CLDKPhotoGrid *grid = [[CLDKPhotoGrid alloc] initWithCollectionViewLayout:layout];
            grid.videos = videos;
            grid.host = host;
            grid.onImage = onImage;
            grid.title = videos ? CLDL(@"Звук из видео") : CLDL(@"Фото конаты");
            grid.photos = [PHAsset fetchAssetsWithMediaType:videos ? PHAssetMediaTypeVideo : PHAssetMediaTypeImage options:opts];
            if (!grid.photos.count) { if (done) done(videos ? CLDL(@"Нет доступных видео") : CLDL(@"Нет доступных фото")); return; }
            grid.done = done;
            [host presentViewController:[[UINavigationController alloc] initWithRootViewController:grid] animated:YES completion:nil];
        });
    }];
}
void CLDKonataResetSound(void) {
    CLDRemoveFiles(@"sound.");
    [CLDSettings.shared setObject:@"" forKey:@"konata.sound"];
}

void CLDKonataResetImage(void) {
    CLDRemoveFiles(@"image.");
    [CLDSettings.shared setObject:@"" forKey:@"konata.image"];
    [CLDKonataDirector.shared reloadImages];
}

void CLDKonataInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [CLDKonataDirector.shared refresh];
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { [CLDKonataDirector.shared refresh]; }];
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIKeyboardWillShowNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) { gKeyboardUp = YES; [CLDKonataDirector.shared look]; }];
        [nc addObserverForName:UIKeyboardWillHideNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) { gKeyboardUp = NO; }];
    });
}

#pragma mark - «Ещё о конатах»: count and walking height

// A small mock of the bottom of the phone (video, caption, the capsule tab bar) with the wave
// and the konatas on it; drag up / down to move their line, double tap for the default.
static const CGFloat kRealH = 300;   // the preview shows the bottom 300 pt of the screen

@interface CLDKonataPreview : UIView
@property (nonatomic) NSInteger count;
@property (nonatomic) CGFloat offset;
@property (nonatomic, copy) void (^onOffset)(CGFloat offset, BOOL done);
@end

@implementation CLDKonataPreview {
    CAGradientLayer *_bg;
    UIView *_cap1, *_cap2, *_bar;
    NSArray<UIView *> *_dots;
    CAShapeLayer *_wave;
    NSMutableArray<UIImageView *> *_ks;
    CGFloat _panStart;
}

- (UIView *)plate:(CGFloat)alpha {
    UIView *v = [UIView new];
    v.backgroundColor = [UIColor colorWithWhite:1 alpha:alpha];
    v.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:v];
    return v;
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.layer.cornerRadius = 22;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        _bg = [CAGradientLayer layer];
        _bg.colors = @[ (id)[UIColor colorWithRed:0.20 green:0.16 blue:0.30 alpha:1].CGColor,
                        (id)[UIColor colorWithRed:0.05 green:0.04 blue:0.08 alpha:1].CGColor ];
        [self.layer addSublayer:_bg];
        _cap1 = [self plate:0.55];
        _cap2 = [self plate:0.3];
        _dots = @[ [self plate:0.25], [self plate:0.25], [self plate:0.25] ];
        _bar = [self plate:0];
        _bar.backgroundColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:0.28];
        _bar.layer.borderWidth = 1;
        _bar.layer.borderColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:0.4].CGColor;
        _wave = [CAShapeLayer layer];
        _wave.name = @"cld.wave";
        _wave.fillColor = UIColor.clearColor.CGColor;
        CLDKonataPaintWave(_wave, 0.6);
        _wave.lineWidth = 2;
        [self.layer addSublayer:_wave];
        _ks = [NSMutableArray array];
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)]];
        UITapGestureRecognizer *dbl = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(reset)];
        dbl.numberOfTapsRequired = 2;
        [self addGestureRecognizer:dbl];
    }
    return self;
}

- (void)setCount:(NSInteger)count { _count = count; [self setNeedsLayout]; }
- (void)setOffset:(CGFloat)offset { _offset = MIN(40, MAX(-220, offset)); [self setNeedsLayout]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, s = h / kRealH;
    CGFloat barTop = kRealH - 83;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _bg.frame = self.bounds;
    _cap1.frame = CGRectMake(14 * s, (barTop - 70) * s, w * 0.5, 9 * s);
    _cap2.frame = CGRectMake(14 * s, (barTop - 52) * s, w * 0.36, 9 * s);
    for (UIView *v in @[_cap1, _cap2]) v.layer.cornerRadius = v.bounds.size.height / 2;
    for (NSUInteger i = 0; i < _dots.count; i++) {
        _dots[i].frame = CGRectMake(w - 44 * s, (barTop - 210 + 56 * i) * s, 32 * s, 32 * s);
        _dots[i].layer.cornerRadius = 16 * s;
    }
    _bar.frame = CGRectMake(12 * s, (barTop + 5) * s, w - 24 * s, 54 * s);
    _bar.layer.cornerRadius = 27 * s;
    CGFloat ground = (barTop + 20 + _offset) * s;
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat A = 4.2, lambda = 48;   // the menu preview, scaled like the real wave
    [p moveToPoint:CGPointMake(0, ground)];
    for (CGFloat x = 0; x <= w; x += 2) [p addLineToPoint:CGPointMake(x, ground + CLDKonataWaveY(x, lambda, A))];
    CLDKonataPaintWave(_wave, 0.6);
    _wave.frame = self.bounds;
    _wave.path = p.CGPath;
    [CATransaction commit];
    while ((NSInteger)_ks.count < _count) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:CLDKonataImage()];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:iv];
        [_ks addObject:iv];
    }
    while ((NSInteger)_ks.count > _count) { [_ks.lastObject removeFromSuperview]; [_ks removeLastObject]; }
    CGFloat sides[5] = {52, 62, 72, 57, 67};
    for (NSUInteger i = 0; i < _ks.count; i++) {
        CGFloat side = sides[i] * s, x = w * (0.14 + 0.72 * (i + 0.5) / _ks.count);
        _ks[i].frame = CGRectMake(x - side / 2, ground - side, side, side);
    }
}

- (void)pan:(UIPanGestureRecognizer *)g {
    CGFloat s = self.bounds.size.height / kRealH;
    if (g.state == UIGestureRecognizerStateBegan) _panStart = _offset;
    self.offset = _panStart + [g translationInView:self].y / MAX(s, 0.1);
    BOOL done = g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled;
    if (self.onOffset) self.onOffset(_offset, done);
}

- (void)reset {
    self.offset = 0;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onOffset) self.onOffset(0, YES);
}
@end

@interface CLDKonataSettingsController : UIViewController
@end

// 2.1.47 (owner: «добавь возможность сохранять пресеты конат (фото+звук)»): the picture and the sound in use are copied
// into a preset of their own (konata/presets/<id>/); a tap on it puts both back on, holding it offers to delete it.
static NSString * const kPresetsKey = @"konata.presets";   // [{id, name, image, sound}], paths inside the konata folder
static const NSUInteger kPresetMax = 12;
static NSArray<NSDictionary *> *CLDKonataPresets(void) {
    id v = [CLDSettings.shared objectForKey:kPresetsKey];
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:NSArray.class]) for (id e in (NSArray *)v) if ([e isKindOfClass:NSDictionary.class] && [e[@"id"] isKindOfClass:NSString.class]) [out addObject:e];
    return out;
}
static NSString *CLDKonataCopyIn(NSString *key, NSString *dirRel, NSString *base) {
    NSURL *src = CLDKonataFile(key);
    if (!src) return @"";
    NSString *ext = src.pathExtension.length ? src.pathExtension : @"bin";
    NSString *rel = [NSString stringWithFormat:@"%@/%@.%@", dirRel, base, ext];
    NSURL *dst = [CLDKonataDir() URLByAppendingPathComponent:rel];
    [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
    return [NSFileManager.defaultManager copyItemAtURL:src toURL:dst error:nil] ? rel : @"";
}
static BOOL CLDKonataPresetActive(NSDictionary *p) {
    id i = [CLDSettings.shared objectForKey:@"konata.image"], so = [CLDSettings.shared objectForKey:@"konata.sound"];
    NSString *ci = [i isKindOfClass:NSString.class] ? i : @"", *cs = [so isKindOfClass:NSString.class] ? so : @"";
    return [ci isEqualToString:p[@"image"] ?: @""] && [cs isEqualToString:p[@"sound"] ?: @""];
}

@implementation CLDKonataSettingsController {
    CLDKonataPreview *_preview;
    UILabel *_level, *_status;
    NSArray<UIButton *> *_swatches;
    UIStackView *_presetStack;
}

- (UIView *)presetRow {
    UIScrollView *sc = [UIScrollView new];
    sc.showsHorizontalScrollIndicator = NO;
    sc.alwaysBounceHorizontal = YES;
    sc.clipsToBounds = NO;
    [sc.heightAnchor constraintEqualToConstant:96].active = YES;
    _presetStack = [UIStackView new];
    _presetStack.axis = UILayoutConstraintAxisHorizontal;
    _presetStack.spacing = 10;
    _presetStack.translatesAutoresizingMaskIntoConstraints = NO;
    [sc addSubview:_presetStack];
    [NSLayoutConstraint activateConstraints:@[
        [_presetStack.topAnchor constraintEqualToAnchor:sc.contentLayoutGuide.topAnchor],
        [_presetStack.bottomAnchor constraintEqualToAnchor:sc.contentLayoutGuide.bottomAnchor],
        [_presetStack.leadingAnchor constraintEqualToAnchor:sc.contentLayoutGuide.leadingAnchor],
        [_presetStack.trailingAnchor constraintEqualToAnchor:sc.contentLayoutGuide.trailingAnchor],
        [_presetStack.heightAnchor constraintEqualToAnchor:sc.frameLayoutGuide.heightAnchor],
    ]];
    [self reloadPresets];
    return sc;
}

- (UIButton *)presetTile:(NSString *)name image:(UIImage *)img symbol:(NSString *)sym active:(BOOL)active tag:(NSInteger)tag {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = tag;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b.widthAnchor constraintEqualToConstant:76].active = YES;
    UIView *plate = [UIView new];
    plate.userInteractionEnabled = NO;
    plate.translatesAutoresizingMaskIntoConstraints = NO;
    plate.backgroundColor = t.surface2;
    plate.layer.cornerRadius = 18;
    plate.layer.cornerCurve = kCACornerCurveContinuous;
    plate.layer.borderWidth = active ? 2 : 0;
    plate.layer.borderColor = t.accentBright.CGColor;
    [b addSubview:plate];
    UIImageView *iv = [UIImageView new];
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.image = img ?: [UIImage systemImageNamed:sym];
    iv.tintColor = t.textPrimary;
    [plate addSubview:iv];
    UILabel *l = [UILabel new];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    l.text = name;
    l.font = [t bodyFontOfSize:12 weight:UIFontWeightSemibold];
    l.textColor = active ? t.accentBright : t.textPrimary;
    l.textAlignment = NSTextAlignmentCenter;
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    [b addSubview:l];
    CGFloat inset = img ? 7 : 22;
    [NSLayoutConstraint activateConstraints:@[
        [plate.topAnchor constraintEqualToAnchor:b.topAnchor],
        [plate.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
        [plate.widthAnchor constraintEqualToConstant:68],
        [plate.heightAnchor constraintEqualToConstant:68],
        [iv.topAnchor constraintEqualToAnchor:plate.topAnchor constant:inset],
        [iv.bottomAnchor constraintEqualToAnchor:plate.bottomAnchor constant:-inset],
        [iv.leadingAnchor constraintEqualToAnchor:plate.leadingAnchor constant:inset],
        [iv.trailingAnchor constraintEqualToAnchor:plate.trailingAnchor constant:-inset],
        [l.topAnchor constraintEqualToAnchor:plate.bottomAnchor constant:6],
        [l.leadingAnchor constraintEqualToAnchor:b.leadingAnchor],
        [l.trailingAnchor constraintEqualToAnchor:b.trailingAnchor],
    ]];
    return b;
}

- (void)reloadPresets {
    for (UIView *v in _presetStack.arrangedSubviews.copy) { [_presetStack removeArrangedSubview:v]; [v removeFromSuperview]; }
    UIButton *add = [self presetTile:CLDL(@"Сохранить") image:nil symbol:@"plus" active:NO tag:-1];
    [add addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_presetStack addArrangedSubview:add];
    NSArray *ps = CLDKonataPresets();
    [ps enumerateObjectsUsingBlock:^(NSDictionary *p, NSUInteger i, __unused BOOL *stop) {
        NSString *img = p[@"image"];
        UIImage *pic = [img isKindOfClass:NSString.class] && img.length
            ? [UIImage imageWithContentsOfFile:[CLDKonataDir() URLByAppendingPathComponent:img].path] : nil;
        if (!pic) pic = CLDKonataBuiltinImage();
        NSString *name = [p[@"name"] isKindOfClass:NSString.class] && [p[@"name"] length] ? p[@"name"] : CLDL(@"Пресет");
        UIButton *b = [self presetTile:name image:pic symbol:@"photo" active:CLDKonataPresetActive(p) tag:(NSInteger)i];
        [b addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(presetHeld:)]];
        [self->_presetStack addArrangedSubview:b];
    }];
}

- (void)presetTapped:(UIButton *)b {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (b.tag < 0) { [self savePreset]; return; }
    NSArray *ps = CLDKonataPresets();
    if (b.tag >= (NSInteger)ps.count) return;
    NSDictionary *p = ps[(NSUInteger)b.tag];
    [CLDSettings.shared setObject:[p[@"image"] isKindOfClass:NSString.class] ? p[@"image"] : @"" forKey:@"konata.image"];
    [CLDSettings.shared setObject:[p[@"sound"] isKindOfClass:NSString.class] ? p[@"sound"] : @"" forKey:@"konata.sound"];
    [CLDKonataDirector.shared reloadImages];
    [self showStatus:[NSString stringWithFormat:CLDL(@"Включил пресет «%@»"), p[@"name"] ?: @""]];
    [self refreshPreview];
    [self reloadPresets];
    CLDKonataPlaySound();
}

- (void)savePreset {
    NSArray *ps = CLDKonataPresets();
    if (ps.count >= kPresetMax) { [self showStatus:[NSString stringWithFormat:CLDL(@"Пресетов уже %lu: удали лишний (зажми его)"), (unsigned long)kPresetMax]]; return; }
    if (!CLDKonataHasCustomImage() && !CLDKonataHasCustomSound()) { [self showStatus:CLDL(@"Сейчас стандартные картинка и звук: поставь свои, потом сохрани")]; return; }
    __weak typeof(self) ws = self;
    NSString *def = [NSString stringWithFormat:CLDL(@"Пресет %lu"), (unsigned long)ps.count + 1];
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Название пресета") placeholder:def text:nil onDone:^(NSString *text) {
        NSString *name = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!name.length) name = def;
        if (name.length > 20) {
            NSRange r = [name rangeOfComposedCharacterSequenceAtIndex:20];
            name = [name substringToIndex:r.location];
        }
        NSString *pid = [NSString stringWithFormat:@"%lld", (long long)(NSDate.date.timeIntervalSince1970 * 1000)];
        NSString *rel = [@"presets" stringByAppendingPathComponent:pid];
        [NSFileManager.defaultManager createDirectoryAtURL:[CLDKonataDir() URLByAppendingPathComponent:rel] withIntermediateDirectories:YES attributes:nil error:nil];
        NSDictionary *p = @{ @"id": pid, @"name": name,
                             @"image": CLDKonataCopyIn(@"konata.image", rel, @"image"),
                             @"sound": CLDKonataCopyIn(@"konata.sound", rel, @"sound") };
        [CLDSettings.shared setObject:[CLDKonataPresets() arrayByAddingObject:p] forKey:kPresetsKey];
        [ws showStatus:[NSString stringWithFormat:CLDL(@"Сохранил пресет «%@»"), name]];
        [ws reloadPresets];
    }];
}

- (void)presetHeld:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSInteger i = g.view.tag;
    NSArray *ps = CLDKonataPresets();
    if (i < 0 || i >= (NSInteger)ps.count) return;
    NSDictionary *p = ps[(NSUInteger)i];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    __weak typeof(self) ws = self;
    [CLDSheet showConfirmFrom:self title:[NSString stringWithFormat:CLDL(@"Удалить пресет «%@»?"), p[@"name"] ?: @""] message:nil
                 confirmTitle:CLDL(@"Удалить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
        BOOL wasOn = CLDKonataPresetActive(p);
        [NSFileManager.defaultManager removeItemAtURL:[CLDKonataDir() URLByAppendingPathComponent:[@"presets" stringByAppendingPathComponent:p[@"id"]]] error:nil];
        NSMutableArray *rest = [NSMutableArray array];
        for (NSDictionary *e in CLDKonataPresets()) if (![e[@"id"] isEqual:p[@"id"]]) [rest addObject:e];
        [CLDSettings.shared setObject:rest forKey:kPresetsKey];
        if (wasOn) {
            [CLDSettings.shared setObject:@"" forKey:@"konata.image"];
            [CLDSettings.shared setObject:@"" forKey:@"konata.sound"];
            [CLDKonataDirector.shared reloadImages];
        }
        [ws showStatus:CLDL(@"Пресет удалён")];
        [ws refreshPreview];
        [ws reloadPresets];
    }];
}

// 0.69 (owner: «в доп. настройках конат — цвет волны»): the accent (first) or one of these.
static NSArray<NSString *> *CLDWaveHexes(void) {
    return @[@"", @"#FFFFFF", @"#FF6FB5", @"#FF453A", @"#FF9F0A", @"#FFD60A", @"#30D158", @"#64D2FF", @"#BF5AF2"];
}

- (UIView *)waveColorRow {
    NSMutableArray *bs = [NSMutableArray array];
    NSArray *hexes = CLDWaveHexes();
    for (NSUInteger i = 0; i < hexes.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        NSString *h = hexes[i];
        unsigned v = 0;
        if (h.length) [[NSScanner scannerWithString:[h substringFromIndex:1]] scanHexInt:&v];
        b.layer.name = @"cld.swatch";
        b.backgroundColor = h.length ? [CLDTheme colorFromHex:v] : CLDTheme.shared.accentBright;
        if (!h.length) {
            [b setImage:[UIImage systemImageNamed:@"paintpalette.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
            b.tintColor = CLDTheme.shared.bg;
        }
        b.layer.cornerRadius = 15;
        b.tag = (NSInteger)i;
        b.accessibilityLabel = h.length ? h : CLDL(@"Цвет акцента");
        [b.widthAnchor constraintEqualToConstant:30].active = YES;
        [b.heightAnchor constraintEqualToConstant:30].active = YES;
        [b addTarget:self action:@selector(waveColorTapped:) forControlEvents:UIControlEventTouchUpInside];
        [bs addObject:b];
    }
    _swatches = bs;
    [self markWaveColor];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:bs];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionEqualSpacing;
    row.alignment = UIStackViewAlignmentCenter;
    [row.heightAnchor constraintEqualToConstant:38].active = YES;
    return row;
}

- (void)markWaveColor {
    NSString *cur = CLDKonataWaveHex() ?: @"";
    NSArray *hexes = CLDWaveHexes();
    for (UIButton *b in _swatches) {
        BOOL on = [hexes[(NSUInteger)b.tag] isEqualToString:cur];
        b.layer.borderWidth = on ? 3 : 1;
        b.layer.borderColor = on ? CLDTheme.shared.textPrimary.CGColor : [CLDTheme.shared.textMuted colorWithAlphaComponent:0.4].CGColor;
    }
}

- (void)waveColorTapped:(UIButton *)b {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSettings.shared setObject:CLDWaveHexes()[(NSUInteger)b.tag] forKey:@"konata.waveColor"];
    [self markWaveColor];
    [_preview setNeedsLayout];
}

- (UILabel *)caption:(NSString *)text {
    CLDTheme *t = CLDTheme.shared;
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
    l.textColor = t.textMuted;
    l.numberOfLines = 0;
    return l;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;

    UILabel *title = [UILabel new];
    title.text = CLDL(@"Ещё о конатах");
    title.font = [t displayFontOfSize:22 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;

    UISegmentedControl *count = [[UISegmentedControl alloc] initWithItems:@[@"1", @"2", @"3", @"4", @"5"]];
    count.selectedSegmentIndex = CLDKonataCount() - 1;
    count.selectedSegmentTintColor = t.controlOn;
    [count setTitleTextAttributes:@{NSForegroundColorAttributeName: t.textPrimary,
                                    NSFontAttributeName: [t bodyFontOfSize:16 weight:UIFontWeightSemibold]} forState:UIControlStateNormal];
    [count setTitleTextAttributes:@{NSForegroundColorAttributeName: t.controlOnFg,
                                    NSFontAttributeName: [t bodyFontOfSize:16 weight:UIFontWeightBold]} forState:UIControlStateSelected];
    [count addTarget:self action:@selector(countChanged:) forControlEvents:UIControlEventValueChanged];
    [count.heightAnchor constraintEqualToConstant:40].active = YES;

    // What a touch does (owner 0.35): everything / tap only / drag only / nothing.
    UISegmentedControl *touch = [[UISegmentedControl alloc] initWithItems:@[CLDL(@"Всё"), CLDL(@"Нажатие"), CLDL(@"Перенос"), CLDL(@"Нет")]];
    touch.selectedSegmentIndex = CLDKonataTouch();
    touch.selectedSegmentTintColor = t.controlOn;
    [touch setTitleTextAttributes:@{NSForegroundColorAttributeName: t.textPrimary,
                                    NSFontAttributeName: [t bodyFontOfSize:14 weight:UIFontWeightSemibold]} forState:UIControlStateNormal];
    [touch setTitleTextAttributes:@{NSForegroundColorAttributeName: t.controlOnFg,
                                    NSFontAttributeName: [t bodyFontOfSize:14 weight:UIFontWeightBold]} forState:UIControlStateSelected];
    [touch addTarget:self action:@selector(touchChanged:) forControlEvents:UIControlEventValueChanged];
    [touch.heightAnchor constraintEqualToConstant:40].active = YES;

    // Sound and picture (owner 0.38: every konata setting lives here now).
    UISlider *volume = [UISlider new];
    volume.minimumValue = 0;
    volume.maximumValue = 1;
    volume.value = CLDKonataVolume();
    volume.minimumTrackTintColor = t.controlOn;
    volume.minimumValueImage = [UIImage systemImageNamed:@"speaker.fill"];
    volume.maximumValueImage = [UIImage systemImageNamed:@"speaker.wave.3.fill"];
    volume.tintColor = t.textMuted;
    [volume addTarget:self action:@selector(volumeDone:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    UISlider *size = [UISlider new];
    size.minimumValue = 0.6;
    size.maximumValue = 1.8;
    size.value = CLDKonataSize();
    size.minimumTrackTintColor = t.controlOn;
    size.minimumValueImage = [UIImage systemImageNamed:@"minus.magnifyingglass"];
    size.maximumValueImage = [UIImage systemImageNamed:@"plus.magnifyingglass"];
    size.tintColor = t.textMuted;
    [size addTarget:self action:@selector(sizeDone:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    UIStackView *soundRow = [self pills:@[CLDL(@"Файл"), CLDL(@"Из видео"), CLDL(@"Послушать"), CLDL(@"Сброс")] action:@selector(soundPill:)];
    UIStackView *imageRow = [self pills:@[CLDL(@"Своя картинка"), CLDL(@"Стандартная")] action:@selector(imagePill:)];
    UIStackView *phraseRow = [self pills:@[CLDL(@"Изменить фразы"), CLDL(@"Стандартные")] action:@selector(phrasePill:)];
    _status = [UILabel new];
    _status.font = [t bodyFontOfSize:13 weight:UIFontWeightMedium];
    _status.textColor = t.textMuted;
    _status.numberOfLines = 0;
    [self showStatus:nil];

    _preview = [CLDKonataPreview new];
    _preview.count = CLDKonataCount();
    _preview.offset = CLDKonataOffset();
    [_preview.heightAnchor constraintEqualToConstant:250].active = YES;
    __weak typeof(self) ws = self;
    _preview.onOffset = ^(CGFloat offset, BOOL done) {
        [ws showLevel:offset];
        if (done) [CLDSettings.shared setObject:@(round(offset)) forKey:@"konata.offset"];
    };

    _level = [UILabel new];
    _level.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
    _level.textColor = t.textMuted;
    _level.textAlignment = NSTextAlignmentCenter;
    [self showLevel:CLDKonataOffset()];

    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    [done setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    [done setTitleColor:t.controlOnFg forState:UIControlStateNormal];
    done.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    done.backgroundColor = t.controlOn;
    done.layer.cornerRadius = 16;
    done.layer.cornerCurve = kCACornerCurveContinuous;
    [done.heightAnchor constraintEqualToConstant:52].active = YES;
    [done addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[
        title, [self caption:CLDL(@"Сколько конат")], count,
        [self caption:CLDL(@"Взаимодействие: нажатие — звук, перенос — поднять и бросить, «Нет» — касания проходят насквозь")], touch,
        [self caption:CLDL(@"Где они ходят: потяни картинку вверх или вниз, двойное касание вернёт как было")],
        _preview, _level,
        [self caption:CLDL(@"Цвет волны")], [self waveColorRow],
        [self caption:CLDL(@"Размер")], size,
        [self caption:CLDL(@"Громкость звука")], volume,
        [self caption:CLDL(@"Звук при нажатии: файл или звук из видео в «Фото»; длиннее 4 с — обрежешь")], soundRow,
        [self caption:CLDL(@"Картинка (лучше PNG без фона)")], imageRow, _status,
        [self caption:CLDL(@"Пресеты: картинка и звук вместе. Нажми, чтобы включить, зажми, чтобы удалить")], [self presetRow],
        [self caption:[NSString stringWithFormat:CLDL(@"Фразы при нажатии — через запятую, до %lu штук, каждая до %lu символов. Сейчас: %@"),
                       (unsigned long)kPhraseCount, (unsigned long)kPhraseMax, [CLDKonataPhrases() componentsJoinedByString:@", "]]], phraseRow,
        done ]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12;
    [st setCustomSpacing:20 afterView:title];
    [st setCustomSpacing:22 afterView:count];
    [st setCustomSpacing:22 afterView:touch];
    [st setCustomSpacing:22 afterView:_level];
    st.translatesAutoresizingMaskIntoConstraints = NO;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [self.view addSubview:scroll];
    [scroll addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [st.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:28],
        [st.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [st.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:20],
        [st.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-20],
    ]];
}

- (void)showLevel:(CGFloat)offset {
    long n = lround(fabs(offset));
    _level.text = n < 2 ? CLDL(@"по умолчанию: чуть выше таббара")
                        : [NSString stringWithFormat:CLDL(@"%@ на %ld pt"), offset < 0 ? CLDL(@"выше") : CLDL(@"ниже"), n];
}

- (UIStackView *)pills:(NSArray<NSString *> *)titles action:(SEL)action {
    CLDTheme *t = CLDTheme.shared;
    NSMutableArray *bs = [NSMutableArray array];
    [titles enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:title forState:UIControlStateNormal];
        [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
        b.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
        b.titleLabel.adjustsFontSizeToFitWidth = YES;
        b.titleLabel.minimumScaleFactor = 0.75;
        b.backgroundColor = t.surface2;
        b.layer.cornerRadius = 14;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.tag = (NSInteger)i;
        [b.heightAnchor constraintEqualToConstant:44].active = YES;
        [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
        [bs addObject:b];
    }];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:bs];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.distribution = UIStackViewDistributionFillEqually;
    return row;
}

- (void)showStatus:(NSString *)note {
    NSString *sound = CLDKonataHasCustomSound() ? CLDL(@"свой") : CLDL(@"стандартный");
    NSString *image = CLDKonataHasCustomImage() ? CLDL(@"своя") : CLDL(@"стандартная");
    _status.text = [NSString stringWithFormat:CLDL(@"Сейчас: звук %@, картинка %@%@"), sound, image, note.length ? [@"\n" stringByAppendingString:note] : @""];
}

- (void)sizeDone:(UISlider *)s {
    [CLDSettings.shared setObject:@(round(s.value * 20) / 20) forKey:@"konata.size"];
}

- (void)volumeDone:(UISlider *)s {
    [CLDSettings.shared setObject:@(s.value) forKey:@"konata.volume"];
    CLDKonataPlaySound();
}

- (void)soundPill:(UIButton *)b {
    __weak typeof(self) ws = self;
    if (b.tag == 0) CLDKonataPickSound(self, ^(NSString *status) { [ws showStatus:status]; });
    else if (b.tag == 1) CLDKonataPickVideoSound(self, ^(NSString *status) { [ws showStatus:status]; });
    else if (b.tag == 2) CLDKonataPlaySound();
    else { CLDKonataResetSound(); [self showStatus:CLDL(@"Вернул стандартный звук")]; }
}

- (void)imagePill:(UIButton *)b {
    __weak typeof(self) ws = self;
    if (b.tag == 0) CLDKonataPickImage(self, ^(NSString *status) { [ws showStatus:status]; [ws refreshPreview]; });
    else { CLDKonataResetImage(); [self showStatus:CLDL(@"Вернул стандартную картинку")]; [self refreshPreview]; }
}

- (void)phrasePill:(UIButton *)b {
    if (b.tag == 1) {
        [CLDSettings.shared setObject:@[] forKey:@"konata.phrases"];
        [self showStatus:CLDL(@"Вернул стандартные фразы")];
        return;
    }
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Фразы конат") placeholder:CLDL(@"мур, ня~, привет!")
                           text:[CLDKonataPhrases() componentsJoinedByString:@", "] onDone:^(NSString *text) {
        NSArray *ps = CLDKonataParsePhrases(text ?: @"");
        [CLDSettings.shared setObject:ps forKey:@"konata.phrases"];
        [ws showStatus:ps.count ? [NSString stringWithFormat:CLDL(@"Фраз: %lu (длинные обрезаны до %lu символов)"), (unsigned long)ps.count, (unsigned long)kPhraseMax]
                                : CLDL(@"Пусто — будут стандартные фразы")];
    }];
}

- (void)refreshPreview {
    NSInteger n = _preview.count;
    _preview.count = 0;
    [_preview layoutIfNeeded];
    _preview.count = n;
}

- (void)touchChanged:(UISegmentedControl *)c {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSettings.shared setObject:@(c.selectedSegmentIndex) forKey:@"konata.touch"];
}

- (void)countChanged:(UISegmentedControl *)c {
    NSInteger n = c.selectedSegmentIndex + 1;
    _preview.count = n;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSettings.shared setObject:@(n) forKey:@"konata.count"];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

void CLDKonataShowSettings(UIViewController *host) {
    CLDKonataSettingsController *vc = [CLDKonataSettingsController new];
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    vc.sheetPresentationController.prefersGrabberVisible = YES;
    CLDPresentWhenFree(host, vc, 0);
}

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            [[CLDKonataDirector shared] pauseForBackground];
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            [[CLDKonataDirector shared] refresh];
        }];
    });
}
