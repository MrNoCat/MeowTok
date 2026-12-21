// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Video banners in profiles play at once (0.90, owner: «сделай, что видео-баннеры прямо в профиле сразу
// анимированные»). TikTok's profile background (TTKProfileBackGroundComponent, Swift on an ObjC base) keeps a
// video banner as a still until its render state says autoPlay; the video itself is a TTKMediaPlayerViewController
// in the component's `mediaPlayerVC`. Whenever the component updates or its player's load state changes, TikTok's
// own «play when ready» flag is raised and the player is started — muted, as a banner should be. Leaving the
// profile / the app pauses it through TikTok's own handlers (handleAppWillResignActive, componentUnmount).
#import "CLDSafeKV.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <malloc/malloc.h>
#import <AVFoundation/AVFoundation.h>
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDDownloader.h"

static id CLDIvarObject(id obj, const char *name) {
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (!iv) return nil;
    const char *type = ivar_getTypeEncoding(iv);
    if (!type || type[0] != '@') {
        // Swift reference ivars often carry no ObjC type: read the pointer slot, keep it only if it is an object.
        void *p = *(void **)((uint8_t *)(__bridge void *)obj + ivar_getOffset(iv));
        if ((uintptr_t)p < 0x100000 || ((uintptr_t)p & 7) || !malloc_zone_from_ptr(p)) return nil;
        return [(__bridge id)p isKindOfClass:NSObject.class] ? (__bridge id)p : nil;
    }
    return object_getIvar(obj, iv);
}

static void CLDIvarSetBool(id obj, const char *name, BOOL v) {
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (iv) *((uint8_t *)(__bridge void *)obj + ivar_getOffset(iv)) = v ? 1 : 0;
}

__attribute__((unused)) static void CLDBannerPlay(id comp) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    @try {
        CLDIvarSetBool(comp, "shouldPlayWhenVideoReady", YES);
        id vc = CLDIvarObject(comp, "mediaPlayerVC");
        if (!vc) return;
        UIView *v = [vc respondsToSelector:@selector(view)] ? [vc view] : nil;
        if (v && !v.window) return;   // not on screen: nothing to animate
        if ([vc respondsToSelector:@selector(setMuted:)]) ((void (*)(id, SEL, BOOL))objc_msgSend)(vc, @selector(setMuted:), YES);
        SEL play = @selector(play);
        if ([vc respondsToSelector:play]) {
            ((void (*)(id, SEL))objc_msgSend)(vc, play);
            static int n; if (n++ < 3) CLDLog(@"profile banner: video started");
        }
    } @catch (__unused NSException *e) {}
}

// 2.1.1 (owner: «в профиле при заходе не нажимается на баннер, а он прям в профиле проигрывается без звука»): in
// 47.8 TikTok often builds no player for the banner until it is tapped (mediaPlayerVC stays nil, the banner is a
// still) — then nothing above can start. Our own muted, looping player is laid over the still, inside TikTok's
// banner view: backgroundInfo.videoInfo.awemeInfo → the post's video URL. It takes no touches (a tap still opens
// TikTok's banner screen), pauses off screen / in the background, and goes away with the component.
@interface CLDBannerPlayerView : UIView
@property (nonatomic, strong) AVQueuePlayer *player;
@property (nonatomic, strong) AVPlayerLooper *looper;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, copy) NSString *aid;   // 2.1.40: the post this player is for
@end
@implementation CLDBannerPlayerView
+ (Class)layerClass { return AVPlayerLayer.class; }
static NSString *CLDBannerUA(void) {
    // TikTok's CDN answers its own app: the same user agent as TikTok's player.
    return [NSString stringWithFormat:@"com.zhiliaoapp.musically/%@ (iPhone; iOS %@; Scale/3.00)",
            NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"48.1.0", UIDevice.currentDevice.systemVersion];
}
// `u` is the stream's address, or (2.1.40) the path of the banner's file in the mod's cache.
- (void)playURL:(NSString *)u {
    if (!u.length) return;
    if ([u isEqualToString:self.url] && self.player) { [self resume]; return; }
    BOOL local = [u hasPrefix:@"/"];
    NSURL *addr = local ? [NSURL fileURLWithPath:u] : [NSURL URLWithString:u];
    if (!addr) return;
    [self.player pause];
    [self.looper disableLooping];
    self.looper = nil;
    self.player = nil;
    self.url = u;
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:addr options:local ? nil : @{ @"AVURLAssetHTTPHeaderFieldsKey": @{ @"User-Agent": CLDBannerUA() } }];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    self.player = [AVQueuePlayer queuePlayerWithItems:@[]];
    self.player.muted = YES;
    self.player.preventsDisplaySleepDuringVideoPlayback = NO;
    self.looper = [AVPlayerLooper playerLooperWithPlayer:self.player templateItem:item];
    AVPlayerLayer *pl = (AVPlayerLayer *)self.layer;
    pl.videoGravity = AVLayerVideoGravityResizeAspectFill;
    pl.player = self.player;
    self.alpha = 0;
    [self.player play];
    // Shown once the first frame is there — never a black box over the still.
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((local ? 0.05 : 0.35) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws revealWhenReady:0]; });
}
- (void)revealWhenReady:(int)n {
    AVPlayerLayer *pl = (AVPlayerLayer *)self.layer;
    if (pl.isReadyForDisplay) {
        [UIView animateWithDuration:0.2 animations:^{ self.alpha = 1; }];
        static int ok; if (ok++ < 3) CLDLog(@"profile banner: preview playing");
        return;
    }
    AVPlayerItem *it = self.player.currentItem;
    if (it.status == AVPlayerItemStatusFailed || n > 100) {
        static int bad; if (bad++ < 4) CLDLog(@"profile banner: preview failed (%@)", it.error.localizedDescription ?: @"timeout");
        return;
    }
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws revealWhenReady:n + 1]; });
}
- (void)resume { if (self.window && UIApplication.sharedApplication.applicationState == UIApplicationStateActive) [self.player play]; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self resume]; else [self.player pause];
}
- (void)stop {
    [self.player pause];
    [self.looper disableLooping];
    ((AVPlayerLayer *)self.layer).player = nil;
    self.player = nil;
    self.looper = nil;
    [self removeFromSuperview];
}
@end

static const void *kBannerPlayerKey = &kBannerPlayerKey;
static const void *kBannerCompKey = &kBannerCompKey;   // on TikTok's banner view: its component, weakly
@interface CLDBannerCompBox : NSObject
@property (nonatomic, weak) id comp;
+ (instancetype)boxWith:(id)comp;
@end
@implementation CLDBannerCompBox
+ (instancetype)boxWith:(id)comp { CLDBannerCompBox *b = [self new]; b.comp = comp; return b; }
@end

// 2.1.17 (owner: «видео-баннеры анимируются в профиле без нажатия на них, сразу после захода в профиль»): in TikTok 47.8
// the banner's video info often carries only the post's id (awemeId) and no post (awemeInfo) — TikTok loads the post
// when the banner is tapped, and so did nothing play before that. The post is now loaded by its id right away
// (+[AWEAwemeManager requestAwemeItemWithID:completion:]) and kept, and the muted preview starts as soon as it is here.
// 2.1.40 (owner: «видео-баннеры всё так же не анимируются, пока не нажмёшь; сделай, что при заходе на профиль они скачиваются
// во временный кэш, очень быстро, для показа»): the banner's video is downloaded into the mod's cache (Caches/meowtok-banners,
// the 16 newest kept) and played from there: it starts at once and loops without the network. The file is named after
// the post, so the next visit plays it before TikTok has even loaded the post.
static NSString *CLDBannerCacheDir(void) {
    static NSString *dir;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"meowtok-banners"];
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    });
    return dir;
}
static NSString *CLDBannerFile(NSString *aid) {
    if (![aid isKindOfClass:NSString.class] || !aid.length || aid.length > 30) return nil;
    if ([aid rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location != NSNotFound) return nil;
    return [CLDBannerCacheDir() stringByAppendingPathComponent:[aid stringByAppendingPathExtension:@"mp4"]];
}
static NSString *CLDBannerCached(NSString *aid) {
    NSString *f = CLDBannerFile(aid);
    NSDictionary *at = f ? [NSFileManager.defaultManager attributesOfItemAtPath:f error:nil] : nil;
    return at && [at fileSize] > 4096 ? f : nil;
}
static void CLDBannerTrimCache(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *dir = CLDBannerCacheDir();
    NSMutableArray<NSArray *> *files = [NSMutableArray array];
    for (NSString *n in [fm contentsOfDirectoryAtPath:dir error:nil] ?: @[]) {
        NSString *p = [dir stringByAppendingPathComponent:n];
        NSDate *d = [[fm attributesOfItemAtPath:p error:nil] fileModificationDate] ?: NSDate.distantPast;
        [files addObject:@[d, p]];
    }
    if (files.count <= 16) return;
    [files sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[0] compare:a[0]]; }];
    for (NSUInteger i = 16; i < files.count; i++) [fm removeItemAtPath:files[i][1] error:nil];
}
static NSMutableDictionary<NSString *, NSMutableArray *> *gBannerLoads;   // aid → waiting completions
static void CLDBannerFetch(NSString *aid, NSString *url, void (^done)(NSString *path)) {
    NSString *dest = CLDBannerFile(aid);
    NSURL *reqURL = [url hasPrefix:@"http"] ? [NSURL URLWithString:url] : nil;
    if (reqURL && [reqURL.scheme.lowercaseString isEqualToString:@"http"]) {
        NSURLComponents *cc = [NSURLComponents componentsWithURL:reqURL resolvingAgainstBaseURL:NO];
        cc.scheme = @"https";
        if (cc.URL) reqURL = cc.URL;
    }
    if (!dest || !CLDIsSafeHTTPSURL(reqURL)) { if (done) done(nil); return; }
    if (!gBannerLoads) gBannerLoads = [NSMutableDictionary dictionary];
    NSMutableArray *waiting = gBannerLoads[aid];
    if (waiting) { if (done) [waiting addObject:[done copy]]; return; }
    gBannerLoads[aid] = done ? [NSMutableArray arrayWithObject:[done copy]] : [NSMutableArray array];
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
        c.HTTPAdditionalHeaders = @{ @"User-Agent": CLDBannerUA() };
        c.timeoutIntervalForRequest = 20;
        c.HTTPMaximumConnectionsPerHost = 4;
        session = [NSURLSession sessionWithConfiguration:c];
    });
    CFTimeInterval started = CACurrentMediaTime();
    NSURLSessionDownloadTask *t = [session downloadTaskWithURL:reqURL completionHandler:^(NSURL *tmp, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        unsigned long long sz = tmp ? [[NSFileManager.defaultManager attributesOfItemAtPath:tmp.path error:nil] fileSize] : 0;
        NSString *got = nil;
        if (tmp && !e && code >= 200 && code < 300 && sz > 0 && sz <= 25ULL * 1024ULL * 1024ULL &&
            (r.expectedContentLength < 0 || r.expectedContentLength <= 25LL * 1024LL * 1024LL)) {
            NSString *part = [dest stringByAppendingString:@".part"];
            NSFileManager *fm = NSFileManager.defaultManager;
            [fm removeItemAtPath:part error:nil];
            if ([fm moveItemAtURL:tmp toURL:[NSURL fileURLWithPath:part] error:nil]) {
                [fm removeItemAtPath:dest error:nil];
                if ([fm moveItemAtPath:part toPath:dest error:nil]) got = dest;
            }
            CLDBannerTrimCache();
        }
        static int said;
        if (said++ < 6) CLDLog(@"profile banner: video %@ in %.1f s (%ld)", got ? @"cached" : @"not cached", CACurrentMediaTime() - started, (long)code);
        dispatch_async(dispatch_get_main_queue(), ^{
            NSArray *cbs = gBannerLoads[aid];
            [gBannerLoads removeObjectForKey:aid];
            for (void (^cb)(NSString *) in cbs) cb(got);
        });
    }];
    t.priority = NSURLSessionTaskPriorityDefault;
    [t resume];
}

static NSMutableDictionary<NSString *, id> *gBannerPosts;
static NSMutableSet<NSString *> *gBannerAsked;
static void CLDBannerInline(id comp);
static id CLDBannerPostFor(NSString *aid, id comp) {
    if (!aid.length) return nil;
    id have = gBannerPosts[aid];
    if (have) return have;
    if (!gBannerAsked) gBannerAsked = [NSMutableSet set];
    if ([gBannerAsked containsObject:aid]) return nil;
    [gBannerAsked addObject:aid];
    Class mgr = NSClassFromString(@"AWEAwemeManager");
    SEL req = NSSelectorFromString(@"requestAwemeItemWithID:completion:");
    if (![mgr respondsToSelector:req]) return nil;
    __weak id wc = comp;
    void (^done)(id, id) = ^(id a, __unused id b) {
        // only an object pointer is looked at (the first argument is the post in this build)
        if (!a || ((uintptr_t)(__bridge void *)a >> 32) == 0) return;
        Class am = NSClassFromString(@"AWEAwemeModel");
        if (![a isKindOfClass:am]) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!gBannerPosts) gBannerPosts = [NSMutableDictionary dictionary];
            gBannerPosts[aid] = a;
            id c = wc;
            if (c) CLDBannerInline(c);
        });
    };
    @try { ((void (*)(id, SEL, id, id))objc_msgSend)(mgr, req, aid, done); } @catch (__unused NSException *e) {}
    return nil;
}

static void CLDBannerInline(id comp) {
    @try {
        UIView *bg = CLDIvarObject(comp, "backgroundView");
        if (![bg isKindOfClass:UIView.class] || !bg.window) return;
        CLDBannerPlayerView *mine = objc_getAssociatedObject(comp, kBannerPlayerKey);
        id info = CLDIvarObject(comp, "backgroundInfo");
        id vinfo = info ? CLDIvarObject(info, "videoInfo") : nil;
        id aweme = vinfo ? CLDIvarObject(vinfo, "awemeInfo") : nil;
        id aidObj = vinfo ? CLDSafeKV(vinfo, @"awemeId") : nil;   // a Swift String: only through a real getter, never as an ivar
        NSString *aid = [aidObj isKindOfClass:NSString.class] ? aidObj : nil;
        Class awemeCls = NSClassFromString(@"AWEAwemeModel");
        if (!aid.length && aweme && [aweme isKindOfClass:awemeCls]) {
            id a2 = CLDSafeKV(aweme, @"awemeId");
            if ([a2 isKindOfClass:NSString.class]) aid = a2;
        }
        NSString *cached = CLDBannerCached(aid);   // 2.1.40: seen before: plays from the cache, no post needed
        if (!cached && !aweme && aid.length) {
            aweme = CLDBannerPostFor(aid, comp);
            if (!aweme) return;   // a video banner whose post is on its way: it plays once it is here
        }
        if (!cached && (!aweme || !awemeCls || ![aweme isKindOfClass:awemeCls])) {   // a photo banner, or none: nothing of ours
            if (mine) { [mine stop]; objc_setAssociatedObject(comp, kBannerPlayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            return;
        }
        // 2.1.6 (owner: «анимированные баннеры… после обновления профиля баннер снова статичный»; the preview did not
        // show): the stream TikTok itself plays (video.playURL / its bit-rate list), the download address only after it.
        NSString *u = cached;
        if (!u) @try {
            id video = [aweme valueForKey:@"video"];
            for (NSString *k in @[@"playLowBitURL", @"h264URL", @"playURL"]) {
                id m = [video respondsToSelector:NSSelectorFromString(k)] ? [video valueForKey:k] : nil;
                for (NSString *lk in @[@"originURLList", @"URLList"]) {
                    id l = [m respondsToSelector:NSSelectorFromString(lk)] ? [m valueForKey:lk] : nil;
                    if ([l isKindOfClass:NSArray.class]) for (id x in l) if ([x isKindOfClass:NSString.class] && [x hasPrefix:@"http"]) { u = x; break; }
                    if (u) break;
                }
                if (u) break;
            }
        } @catch (__unused NSException *e) {}
        if (!u) u = [CLDDownloader noWatermarkURLForAweme:aweme];
        if (![u hasPrefix:@"http"] && ![u hasPrefix:@"/"]) return;
        // TikTok's own animated banner is up (after its full-screen preview): ours is not needed then.
        Class tikTokVideo = NSClassFromString(@"_TtC21TikTokUserProfileImpl43TTKProfileBackgroundVideoPreviewContentView");
        for (UIView *sv in bg.subviews) {
            if (tikTokVideo && [sv isKindOfClass:tikTokVideo] && !sv.hidden && sv.alpha > 0.05) {
                if (mine) { [mine stop]; objc_setAssociatedObject(comp, kBannerPlayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
                return;
            }
        }
        if (!mine) {
            mine = [[CLDBannerPlayerView alloc] initWithFrame:bg.bounds];
            mine.userInteractionEnabled = NO;
            objc_setAssociatedObject(comp, kBannerPlayerKey, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // 2.1.7 (owner: «аним-баннеры по размеру должны быть как обычные, а не на всю верхнюю плашку»; «градиент перехода
        // к баннеру так и не пофикшен»): the preview takes the place of TikTok's banner picture, not the whole background.
        // It sits right above the still (TTKProfileBackgroundView.imageView), with its frame, so TikTok's dim layers, its
        // fade into the page and the mod's accent fade stay on top of the video exactly as over a photo banner.
        UIView *still = CLDIvarObject(bg, "$__lazy_storage_$_imageView");
        if (![still isKindOfClass:UIView.class] || still.superview == nil || still.bounds.size.width < 40 || still.bounds.size.height < 20) {
            still = nil;
            for (UIView *sv in bg.subviews)
                if ([sv isKindOfClass:UIImageView.class] && ((UIImageView *)sv).image && sv.bounds.size.width >= bg.bounds.size.width * 0.8) { still = sv; break; }
        }
        UIView *host = still.superview ?: bg;
        if (mine.superview != host) [host addSubview:mine];
        // 2.1.10 (owner: «баннер растягивается на весь экран»): TikTok's background view can be as tall as the screen
        // (it carries the whole header in the new layout); the preview never goes past the banner strip.
        CGFloat stripH = MIN(bg.bounds.size.height, round(bg.bounds.size.width * 0.62));
        if (still && still.superview == host && still.bounds.size.height <= stripH * 1.15) {
            if ([host.subviews indexOfObject:mine] != [host.subviews indexOfObject:still] + 1) [host insertSubview:mine aboveSubview:still];
            mine.frame = still.frame;
            mine.transform = still.transform;
            mine.layer.mask = nil;
            mine.layer.cornerRadius = still.layer.cornerRadius;
            mine.clipsToBounds = YES;
            mine.autoresizingMask = still.autoresizingMask;
        } else {
            if (mine.superview != bg) [bg addSubview:mine];
            mine.transform = CGAffineTransformIdentity;
            mine.frame = CGRectMake(0, 0, bg.bounds.size.width, stripH);
            mine.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleBottomMargin;
            mine.clipsToBounds = YES;
            if (still && still.superview == bg) [bg insertSubview:mine aboveSubview:still]; else [bg sendSubviewToBack:mine];
        }
        objc_setAssociatedObject(bg, kBannerCompKey, [CLDBannerCompBox boxWith:comp], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if ([u hasPrefix:@"/"] || !aid.length) { mine.aid = aid; [mine playURL:u]; }
        else if (![mine.aid isEqualToString:aid] || !mine.player) {
            // first visit: the file is fetched whole (a banner is a few seconds), then played from the cache; if it cannot
            // be fetched, it is streamed as before
            mine.aid = aid;
            __weak CLDBannerPlayerView *wm = mine;
            NSString *stream = u, *want = aid;
            CLDBannerFetch(aid, u, ^(NSString *path) {
                CLDBannerPlayerView *m = wm;
                if (m && [m.aid isEqualToString:want]) [m playURL:path ?: stream];
            });
        }
        static int n; if (n++ < 3) CLDLog(@"profile banner: inline muted player");
    } @catch (__unused NSException *e) {}
}

%group Banner
%hook TTKProfileBackGroundComponent
// 2.1.5 (owner: «не делай, чтобы они сразу нажимались при заходе; сделай, чтобы у видео-баннеров при заходе на
// профиль вместо фото-превью было видео-превью»): TikTok's own banner player is no longer started (that played the
// banner as if it had been tapped). The still is simply covered by our muted looping preview; a tap still opens
// TikTok's banner screen as usual.
- (void)updateUI {
    %orig;
    // 2.1.7 (owner: «сразу анимированные прям в профиле, но это не всегда работает»): the banner view is often not in
    // the window yet at the first try, and nothing asked again. Now: a few tries while the profile settles, and again
    // whenever the banner view itself joins a window or lays out with a new size (hooks below).
    __weak id ws = self;
    for (NSNumber *t in @[@0.15, @0.5, @1.2, @2.5]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ id s = ws; if (s) CLDBannerInline(s); });
    }
}
- (void)componentUnmount {
    CLDBannerPlayerView *mine = objc_getAssociatedObject(self, kBannerPlayerKey);
    [mine stop];
    objc_setAssociatedObject(self, kBannerPlayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig;
}
- (void)handleAppWillResignActive {
    %orig;
    [((CLDBannerPlayerView *)objc_getAssociatedObject(self, kBannerPlayerKey)).player pause];
}
- (void)handleAppDidBecomeActive {
    %orig;
    [(CLDBannerPlayerView *)objc_getAssociatedObject(self, kBannerPlayerKey) resume];
}
%end

%hook TTKProfileBackgroundView
- (void)didMoveToWindow {
    %orig;
    UIView *v = (UIView *)self;
    if (!v.window) return;
    id comp = ((CLDBannerCompBox *)objc_getAssociatedObject(v, kBannerCompKey)).comp;
    if (!comp) return;
    __weak id wc = comp;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ id c = wc; if (c) CLDBannerInline(c); });
}
- (void)layoutSubviews {
    %orig;
    UIView *v = (UIView *)self;
    id comp = ((CLDBannerCompBox *)objc_getAssociatedObject(v, kBannerCompKey)).comp;
    CLDBannerPlayerView *mine = comp ? objc_getAssociatedObject(comp, kBannerPlayerKey) : nil;
    if (!mine) return;
    // 2.1.10 (owner: «анимированные баннеры иногда пропадают»): TikTok rebuilt its banner views and took ours out with
    // them; it is put back on the next pass.
    if (!mine.superview || ![mine isDescendantOfView:v]) {
        static CFTimeInterval lastRetry;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - lastRetry < 1.0) return;   // once a second at most
        lastRetry = now;
        __weak id wc = comp;
        dispatch_async(dispatch_get_main_queue(), ^{ id c = wc; if (c) CLDBannerInline(c); });
        return;
    }
    UIView *still = CLDIvarObject(v, "$__lazy_storage_$_imageView");
    CGFloat stripH = MIN(v.bounds.size.height, round(v.bounds.size.width * 0.62));
    if ([still isKindOfClass:UIView.class] && still.superview == mine.superview && still.bounds.size.height <= stripH * 1.15 && !CGRectEqualToRect(still.frame, mine.frame)) {
        mine.frame = still.frame;
        mine.transform = still.transform;
    }
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    Class c = objc_getClass("TTKProfileBackGroundComponent") ?: objc_getClass("_TtC25TikTokProfilePlatformImpl29TTKProfileBackGroundComponent");
    Class v = objc_getClass("_TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView");
    if (c && v) %init(Banner, TTKProfileBackGroundComponent = c, TTKProfileBackgroundView = v);
}
