// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Ambient-режим» (video.ambient, on by default; 2.1.5, owner: «как в YouTube: в зависимости от того, что происходит на
// видео, перекрашивает чёрный фон при просмотре», photo 1). A video that does not fill the screen (a landscape clip with
// bars above and below, a 4:3 one with bars at the sides) gets those bars lit with the picture's own colours: a soft,
// blurred glow that follows the scene.
//
// 2.1.6 (owner: «эмбиент режим не работает»). 2.1.5 drew the player into a bitmap and looked for black rows: the video
// itself is not in such a drawing (it comes out black), and TikTok draws the bars inside its own video view, so a glow
// put BEHIND the player could never show. Now:
//   • the colours come from the playing video engine itself (-[TTVideoEngine copyPixelBuffer], scaled down on the GPU),
//     a drawing of the player only when the engine gives no frame;
//   • where the picture is comes from the video's own size (aspect-fit into TikTok's video view), not from guessing rows;
//   • the glow lies ABOVE the video view, masked to the bars only, so it shows whatever TikTok paints there and never
//     covers the picture; a vignette darkens it towards the screen's edges.
//   • 2.1.9: one deep colour per scene, flowing slowly into the next scene's (CLDAmbientGlow -offer:).
// Nothing runs while the feed scrolls, while another screen / sheet covers it, in the background, or with the switch off.
#import <UIKit/UIKit.h>
#import <CoreImage/CoreImage.h>
#import <CoreVideo/CoreVideo.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL CLDAmbientOn(void) {
    id v = [CLDSettings.shared objectForKey:@"video.ambient"];
    return !v || [v boolValue];
}

static os_unfair_lock gEnginesLock = OS_UNFAIR_LOCK_INIT;
static NSHashTable *gEngines;                  // TTVideoEngine instances that started playing (weak)
static const void *kGlowKey = &kGlowKey;       // on the host view: our glow

static void CLDAmbientAddEngine(id eng) {
    if (!eng) return;
    os_unfair_lock_lock(&gEnginesLock);
    if (!gEngines) gEngines = [NSHashTable weakObjectsHashTable];
    [gEngines addObject:eng];
    os_unfair_lock_unlock(&gEnginesLock);
}
static NSArray *CLDAmbientEnginesSnapshot(void) {
    os_unfair_lock_lock(&gEnginesLock);
    NSArray *snap = gEngines ? gEngines.allObjects : @[];
    os_unfair_lock_unlock(&gEnginesLock);
    return snap;
}
static BOOL CLDAmbientHasEngines(void) {
    os_unfair_lock_lock(&gEnginesLock);
    BOOL any = gEngines.count > 0;
    os_unfair_lock_unlock(&gEnginesLock);
    return any;
}

// 2.1.9 (owner: «эмбиент не должен переливаться, один цвет под сцену на видео, только плавные густые переходы»): the bars
// take ONE deep colour of the scene (no picture of the frame any more, which shimmered with every sample). Small changes
// in the frame leave it alone; a new colour that holds for about a second is a new scene, and the bars flow into it
// slowly. A new video starts from its own colour.
@interface CLDAmbientGlow : UIView
@property (nonatomic, strong) UIView *fill;
@property (nonatomic, strong) CAGradientLayer *vignette;
@property (nonatomic, strong) CAShapeLayer *hole;
@property (nonatomic, strong) UIColor *current, *candidate;
@property (nonatomic) int candidateHits;
@property (nonatomic, weak) id engine;
@end
@implementation CLDAmbientGlow
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.blackColor;
        self.clipsToBounds = YES;
        _fill = [[UIView alloc] initWithFrame:self.bounds];
        _fill.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _fill.backgroundColor = UIColor.blackColor;
        _fill.alpha = 0;
        [self addSubview:_fill];
        // Calm in the middle of each bar, dark towards the screen's edges, as on YouTube.
        _vignette = [CAGradientLayer layer];
        _vignette.type = kCAGradientLayerRadial;
        _vignette.startPoint = CGPointMake(0.5, 0.5);
        _vignette.endPoint = CGPointMake(1.15, 1.15);
        _vignette.colors = @[ (id)[UIColor colorWithWhite:0 alpha:0.12].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.62].CGColor ];
        [self.layer addSublayer:_vignette];
        _hole = [CAShapeLayer layer];
        _hole.fillRule = kCAFillRuleEvenOdd;
        self.layer.mask = _hole;
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _vignette.frame = self.bounds;
    _hole.frame = self.bounds;
    [CATransaction commit];
}
// The picture's rect (own coordinates): the glow is everything around it.
- (void)setBand:(CGRect)band {
    UIBezierPath *p = [UIBezierPath bezierPathWithRect:self.bounds];
    [p appendPath:[UIBezierPath bezierPathWithRect:CGRectInset(band, 0.5, 0.5)]];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _hole.path = p.CGPath;
    [CATransaction commit];
}
static CGFloat CLDColorDistance(UIColor *a, UIColor *b) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, r2 = 0, g2 = 0, b2 = 0;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:NULL];
    [b getRed:&r2 green:&g2 blue:&b2 alpha:NULL];
    // Weighted like the eye (green counts most), 0…~1.
    return sqrt(0.30 * (r1 - r2) * (r1 - r2) + 0.59 * (g1 - g2) * (g1 - g2) + 0.11 * (b1 - b2) * (b1 - b2));
}
- (void)flowTo:(UIColor *)c duration:(NSTimeInterval)d {
    self.current = c;
    self.candidate = nil;
    self.candidateHits = 0;
    [UIView animateWithDuration:d delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState |
                                                   UIViewAnimationOptionCurveEaseInOut
                     animations:^{ self.fill.backgroundColor = c; self.fill.alpha = 1; } completion:nil];
}
// One sample of the scene's colour (every 0.5 s).
- (void)offer:(UIColor *)c engine:(id)e {
    if (!c) return;
    if (!self.current || e != self.engine) {   // the first colour of a video: straight in, softly
        self.engine = e;
        [self flowTo:c duration:self.current ? 0.9 : 0.7];
        return;
    }
    if (CLDColorDistance(c, self.current) < 0.10) { self.candidate = nil; self.candidateHits = 0; return; }   // the same scene
    if (self.candidate && CLDColorDistance(c, self.candidate) < 0.08) self.candidateHits++;
    else { self.candidate = c; self.candidateHits = 1; }
    if (self.candidateHits >= 2) [self flowTo:self.candidate duration:1.6];   // held ~1 s: a new scene
}
@end

// The scene's one colour from the small frame: an average that favours coloured parts over grey and black ones, then
// deepened (richer, never bright) so the bars stay calm around the picture.
static UIColor *CLDSceneColor(UIImage *img) {
    CGImageRef cg = img.CGImage;
    if (!cg) return nil;
    const size_t W = 16, H = 16;
    uint8_t px[W * H * 4];
    memset(px, 0, sizeof px);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, W, H, 8, W * 4, cs, kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;
    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
    CGContextDrawImage(ctx, CGRectMake(0, 0, W, H), cg);
    CGContextRelease(ctx);
    double r = 0, g = 0, b = 0, wsum = 0;
    for (size_t i = 0; i < W * H; i++) {
        double pr = px[i * 4] / 255.0, pg = px[i * 4 + 1] / 255.0, pb = px[i * 4 + 2] / 255.0;
        double mx = MAX(pr, MAX(pg, pb)), mn = MIN(pr, MIN(pg, pb));
        double sat = mx > 0.001 ? (mx - mn) / mx : 0;
        double w = 0.2 + 1.6 * sat * (mx > 0.08 ? 1 : 0.2);
        r += pr * w; g += pg * w; b += pb * w; wsum += w;
    }
    if (wsum <= 0) return nil;
    UIColor *avg = [UIColor colorWithRed:r / wsum green:g / wsum blue:b / wsum alpha:1];
    CGFloat h = 0, sa = 0, br = 0;
    if (![avg getHue:&h saturation:&sa brightness:&br alpha:NULL]) return avg;
    sa = MIN(1.0, sa * 1.25 + 0.06);
    br = MAX(0.10, MIN(0.58, br * 0.9 + 0.04));
    return [UIColor colorWithHue:h saturation:sa brightness:br alpha:1];
}

// A number a method returns, whatever its C type (TikTok's engine answers ints, longs or doubles depending on the build).
static double CLDNumberFrom(id o, SEL s) {
    if (![o respondsToSelector:s]) return -1;
    Method m = class_getInstanceMethod([o class], s);
    const char *t = m ? method_getTypeEncoding(m) : NULL;
    switch (t ? t[0] : 'q') {
        case 'i': return ((int (*)(id, SEL))objc_msgSend)(o, s);
        case 'I': return ((unsigned (*)(id, SEL))objc_msgSend)(o, s);
        case 'f': return ((float (*)(id, SEL))objc_msgSend)(o, s);
        case 'd': return ((double (*)(id, SEL))objc_msgSend)(o, s);
        case 'B': case 'c': return ((BOOL (*)(id, SEL))objc_msgSend)(o, s);
        case 'q': case 'l': case 'Q': case 'L': return (double)((long long (*)(id, SEL))objc_msgSend)(o, s);
        default: return -1;
    }
}

static BOOL CLDInMotion(UIView *v) {
    for (UIView *s = v.superview; s; s = s.superview)
        if ([s isKindOfClass:UIScrollView.class] && (((UIScrollView *)s).isDragging || ((UIScrollView *)s).isDecelerating)) return YES;
    return NO;
}

// The full-screen block the video view sits in (the feed page's player area).
// 2.1.41 (owner: «эмбиент не везде работает: должен везде, где чёрный фон у видео: в рекомендациях, когда тебе скинули
// и т. д.»): it had to start within 60 pt of the screen's top, and a probe 12 % down had to land in the same feed cell.
// A video opened from a chat or a link lies under its page's own top bar (the back button): the probe hit that bar and the
// video was taken for covered. Now: the block covers most of the screen's height, at full width, wherever it starts.
static UIView *CLDAmbientHost(UIView *pv) {
    UIWindow *w = pv.window;
    for (UIView *v = pv; v && v != (UIView *)w; v = v.superview) {
        CGRect r = [v convertRect:v.bounds toView:nil];
        CGRect on = CGRectIntersection(r, w.bounds);
        if (fabs(r.size.width - w.bounds.size.width) < 4 && fabs(r.origin.x) < 4 && on.size.height >= w.bounds.size.height * 0.55) return v;
    }
    return nil;
}

// The screen shown on top of everything in a window.
static UIViewController *CLDTopVCOf(UIWindow *w) {
    UIViewController *top = w.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}

static const void *kHostRectKey = &kHostRectKey;   // on the host: where it was at the last look
static CFTimeInterval gWhyAt;
static void CLDAmbientWhy(NSString *why) {   // once a minute: why a playing video got no glow (for the developer report)
    CFTimeInterval now = CACurrentMediaTime();
    if (now - gWhyAt < 60) return;
    gWhyAt = now;
    CLDLog(@"ambient: no glow (%@)", why);
}

// The video view resting full-screen and visible (no sheet / page over it), playing (or paused with existing glow).
static id CLDRestingEngine(UIView **viewOut, UIView **hostOut, BOOL *pausedOut) {
    NSString *why = nil;
    UIView *pausedPV = nil, *pausedHost = nil;
    for (id e in CLDAmbientEnginesSnapshot()) {
        UIView *pv = CLDSafeKV(e, @"playerView");
        if (![pv isKindOfClass:UIView.class] || !pv.window || pv.hidden || !pv.window.isKeyWindow) continue;
        double st = CLDNumberFrom(e, NSSelectorFromString(@"playbackState"));
        if (st != 1 && st != 2) continue;   // 1 = playing, 2 = paused
        UIView *host = CLDAmbientHost(pv);
        if (!host) { why = @"no full-screen block around the video"; continue; }
        // on the screen shown on top (a sheet or a page presented over it hides it)
        UIViewController *top = CLDTopVCOf(host.window);
        if (top.view && ![host isDescendantOfView:top.view]) { why = [@"covered by " stringByAppendingString:NSStringFromClass(top.class)]; continue; }
        // 2.1.45 (owner: «когда ставишь видео на ×2, эмбиент пропадает»): the probe in the middle of the picture hit the
        // speed's own label there and the video was taken for covered. A screen shown on top is the only cover now.
        // (owner's video 1: black boxes flew about while a video opened from search zoomed in and out): a video whose block
        // is moving (TikTok's zoom from a grid, a swipe back) gets no glow; only a block resting where it was 0.5 s ago.
        CGRect where = [host convertRect:host.bounds toView:nil];
        BOOL moving = host.layer.animationKeys.count > 0;
        for (UIView *up = host.superview; up && !moving; up = up.superview) if (up.layer.animationKeys.count) moving = YES;
        NSValue *last = objc_getAssociatedObject(host, kHostRectKey);
        objc_setAssociatedObject(host, kHostRectKey, [NSValue valueWithCGRect:where], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (moving || !last || !CGRectEqualToRect(last.CGRectValue, where)) { why = @"the video is moving"; continue; }
        if (st == 2) {
            if (!pausedHost && objc_getAssociatedObject(host, kGlowKey)) { pausedPV = pv; pausedHost = host; }
            continue;
        }
        *viewOut = pv;
        *hostOut = host;
        if (pausedOut) *pausedOut = NO;
        return e;
    }
    if (pausedHost) {
        *viewOut = pausedPV;
        *hostOut = pausedHost;
        if (pausedOut) *pausedOut = YES;
        return nil;
    }
    if (why) CLDAmbientWhy(why);
    return nil;
}

static CIContext *CLDAmbientCI(void) {
    static CIContext *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [CIContext contextWithOptions:@{ kCIContextCacheIntermediates: @NO }]; });
    return c;
}

// The engine's current frame, 24 px wide; `size` gets the video's own size.
// 2.1.47 (owner: «мод нагревает телефон»): the frame was scaled down by Core Image (a Lanczos pass over the whole
// 1080p picture on the GPU) twice a second. Now 24×N points are read straight from the decoded frame (BGRA, or the
// video's own Y + CbCr planes), with no copy and no GPU work; Core Image stays for any other pixel format.
static UIImage *CLDSampledFrame(CVPixelBufferRef pb, size_t W, size_t H) {
    OSType fmt = CVPixelBufferGetPixelFormatType(pb);
    BOOL bgra = fmt == kCVPixelFormatType_32BGRA;
    BOOL yuv = fmt == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange || fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
    if (!bgra && !yuv) return nil;
    BOOL full = fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
    const size_t ow = 24, oh = MAX((size_t)6, (size_t)llround(24.0 * H / W));
    if (oh > 96) return nil;
    uint8_t *px = calloc(ow * oh * 4, 1);
    if (!px) return nil;
    if (CVPixelBufferLockBaseAddress(pb, kCVPixelBufferLock_ReadOnly) != kCVReturnSuccess) { free(px); return nil; }
    BOOL ok = YES;
    if (bgra) {
        const uint8_t *base = CVPixelBufferGetBaseAddress(pb);
        size_t row = CVPixelBufferGetBytesPerRow(pb);
        if (!base) ok = NO;
        for (size_t y = 0; ok && y < oh; y++) for (size_t x = 0; x < ow; x++) {
            const uint8_t *s = base + ((y * 2 + 1) * H / (oh * 2)) * row + ((x * 2 + 1) * W / (ow * 2)) * 4;
            uint8_t *d = px + (y * ow + x) * 4;
            d[0] = s[2]; d[1] = s[1]; d[2] = s[0]; d[3] = 255;
        }
    } else {
        const uint8_t *Y = CVPixelBufferGetBaseAddressOfPlane(pb, 0), *C = CVPixelBufferGetBaseAddressOfPlane(pb, 1);
        size_t yr = CVPixelBufferGetBytesPerRowOfPlane(pb, 0), cr = CVPixelBufferGetBytesPerRowOfPlane(pb, 1);
        size_t cw = CVPixelBufferGetWidthOfPlane(pb, 1), ch = CVPixelBufferGetHeightOfPlane(pb, 1);
        if (!Y || !C || cw < 2 || ch < 2) ok = NO;
        for (size_t y = 0; ok && y < oh; y++) for (size_t x = 0; x < ow; x++) {
            size_t sx = (x * 2 + 1) * W / (ow * 2), sy = (y * 2 + 1) * H / (oh * 2);
            double l = Y[sy * yr + sx];
            size_t cx = MIN(cw - 1, sx / 2), cy = MIN(ch - 1, sy / 2);
            double cb = C[cy * cr + cx * 2] - 128.0, crr = C[cy * cr + cx * 2 + 1] - 128.0;
            if (!full) { l = (l - 16) * (255.0 / 219.0); cb *= 255.0 / 224.0; crr *= 255.0 / 224.0; }
            double r = l + 1.5748 * crr, g = l - 0.1873 * cb - 0.4681 * crr, b = l + 1.8556 * cb;   // BT.709
            uint8_t *d = px + (y * ow + x) * 4;
            d[0] = (uint8_t)MAX(0, MIN(255, r)); d[1] = (uint8_t)MAX(0, MIN(255, g)); d[2] = (uint8_t)MAX(0, MIN(255, b)); d[3] = 255;
        }
    }
    CVPixelBufferUnlockBaseAddress(pb, kCVPixelBufferLock_ReadOnly);
    UIImage *out = nil;
    if (ok) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(px, ow, oh, 8, ow * 4, cs, kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(cs);
        CGImageRef cg = ctx ? CGBitmapContextCreateImage(ctx) : NULL;
        if (ctx) CGContextRelease(ctx);
        if (cg) { out = [UIImage imageWithCGImage:cg]; CGImageRelease(cg); }
    }
    free(px);
    return out;
}

static UIImage *CLDEngineFrame(id e, CGSize *size) {
    SEL s = NSSelectorFromString(@"copyPixelBuffer");
    if (![e respondsToSelector:s]) return nil;
    CVPixelBufferRef pb = ((CVPixelBufferRef (*)(id, SEL))objc_msgSend)(e, s);
    if (!pb) return nil;
    size_t W = CVPixelBufferGetWidth(pb), H = CVPixelBufferGetHeight(pb);
    UIImage *out = nil;
    if (W > 8 && H > 8) {
        *size = CGSizeMake(W, H);
        out = CLDSampledFrame(pb, W, H);
    }
    if (!out && W > 8 && H > 8) {
        *size = CGSizeMake(W, H);
        CGFloat ow = 24, oh = MAX(6, round(24.0 * H / W));
        CIImage *ci = [CIImage imageWithCVPixelBuffer:pb];
        CIFilter *f = [CIFilter filterWithName:@"CILanczosScaleTransform"];
        [f setValue:ci forKey:kCIInputImageKey];
        [f setValue:@(ow / W) forKey:kCIInputScaleKey];
        [f setValue:@((oh / H) / (ow / W)) forKey:kCIInputAspectRatioKey];
        CIImage *small = f.outputImage;
        CGImageRef cg = small ? [CLDAmbientCI() createCGImage:small fromRect:CGRectMake(0, 0, ow, oh)] : NULL;
        if (cg) { out = [UIImage imageWithCGImage:cg]; CGImageRelease(cg); }
    }
    CVPixelBufferRelease(pb);
    return out;
}

// No frame from the engine: the video view as drawn on screen, inside the picture's rect.
static UIImage *CLDDrawnFrame(UIView *pv, CGRect band) {
    if (band.size.width < 8 || band.size.height < 8) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = 1;
    fmt.opaque = YES;
    CGSize o = CGSizeMake(24, MAX(6, round(24 * band.size.height / band.size.width)));
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:o format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGFloat k = o.width / band.size.width;
        CGRect r = CGRectMake(-band.origin.x * k, -band.origin.y * k, pv.bounds.size.width * k, pv.bounds.size.height * k);
        [pv drawViewHierarchyInRect:r afterScreenUpdates:NO];
    }];
    // An all-black drawing (the video is not in it): no colours to show.
    CGImageRef cg = img.CGImage;
    uint8_t px[4] = {0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef probe = CGBitmapContextCreate(px, 1, 1, 8, 4, cs, kCGImageAlphaNoneSkipLast);
    CGColorSpaceRelease(cs);
    if (probe && cg) CGContextDrawImage(probe, CGRectMake(0, 0, 1, 1), cg);
    if (probe) CGContextRelease(probe);
    return (px[0] + px[1] + px[2]) > 9 ? img : nil;
}

static void CLDAmbientOff(UIView *host) {
    CLDAmbientGlow *g = objc_getAssociatedObject(host, kGlowKey);
    if (!g) return;
    [g removeFromSuperview];
    objc_setAssociatedObject(host, kGlowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static NSHashTable<UIView *> *gHosts;
static void CLDAmbientTick(void) {
    BOOL active = CLDAmbientOn() && UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    UIView *pv = nil, *host = nil;
    BOOL paused = NO;
    id e = active ? CLDRestingEngine(&pv, &host, &paused) : nil;
    for (UIView *h in gHosts.allObjects) if (h != host) CLDAmbientOff(h);
    if (!e || paused || CLDInMotion(host)) return;
    // Fast-path before ANY GPU pixel readback: filled videos (scaleMode >= 2) have no bars at all!
    double mode = CLDNumberFrom(e, NSSelectorFromString(@"scaleMode"));
    if (mode >= 2) { CLDAmbientOff(host); return; }

    // Check video dimensions first so standard 9:16 vertical videos NEVER trigger copyPixelBuffer / CIContext!
    CGSize vs = CGSizeZero;
    double vw = CLDNumberFrom(e, NSSelectorFromString(@"getVideoWidth"));
    double vh = CLDNumberFrom(e, NSSelectorFromString(@"getVideoHeight"));
    if (vw > 8 && vh > 8) vs = CGSizeMake(vw, vh);

    UIImage *img = nil;
    if (vs.width < 8 || vs.height < 8) {
        img = CLDEngineFrame(e, &vs);
    }
    if (vs.width < 8 || vs.height < 8) { CLDAmbientOff(host); return; }

    CGRect pb = pv.bounds;
    if (pb.size.width < 8 || pb.size.height < 8) { CLDAmbientOff(host); return; }
    CGFloat k = MIN(pb.size.width / vs.width, pb.size.height / vs.height);
    CGRect fit = CGRectMake((pb.size.width - vs.width * k) / 2, (pb.size.height - vs.height * k) / 2, vs.width * k, vs.height * k);
    CGRect band = [pv convertRect:fit toView:host];
    CGRect hb = host.bounds;
    BOOL bars = band.size.height < hb.size.height - 48 || band.size.width < hb.size.width - 48;
    if (!bars) { CLDAmbientOff(host); return; }

    // Only now that we know letterbox/pillarbox bars are actually visible, sample the scene color on GPU.
    if (!img) img = CLDEngineFrame(e, &vs);
    if (!img) img = CLDDrawnFrame(pv, fit);
    if (!img) { CLDAmbientOff(host); CLDAmbientWhy(@"no frame of the video to take the colour from"); return; }
    CLDAmbientGlow *g = objc_getAssociatedObject(host, kGlowKey);
    if (!g) {
        g = [[CLDAmbientGlow alloc] initWithFrame:hb];
        objc_setAssociatedObject(host, kGlowKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gHosts) gHosts = [NSHashTable weakObjectsHashTable];
        [gHosts addObject:host];
    }
    // Right above the branch that holds the video view: under everything else TikTok draws on the page.
    if (pv == host) {
        if (g.superview != host) [host insertSubview:g atIndex:0];
    } else {
        UIView *branch = pv;
        while (branch.superview && branch.superview != host) branch = branch.superview;
        if (branch.superview == host) {
            NSUInteger bIdx = [host.subviews indexOfObject:branch];
            if (g.superview != host || [host.subviews indexOfObject:g] != bIdx + 1)
                [host insertSubview:g aboveSubview:branch];
        } else if (g.superview != host) {
            [host insertSubview:g atIndex:0];
        }
    }
    if (!CGRectEqualToRect(g.frame, hb)) g.frame = hb;
    [g setBand:band];
    [g offer:CLDSceneColor(img) engine:e];
    static int n;
    if (n++ < 3) CLDLog(@"ambient: glow around %@ in %@ (frame from %@)", NSStringFromCGRect(band), NSStringFromCGRect(hb), vs.width > 0 ? @"engine" : @"drawing");
}

// The engine playing on screen right now (also used by «Пропуск спонсоров» for the time and the seek).
id CLDPlayingEngine(void) {
    id best = nil;
    for (id e in CLDAmbientEnginesSnapshot()) {
        if (CLDNumberFrom(e, NSSelectorFromString(@"playbackState")) != 1) continue;
        UIView *pv = CLDSafeKV(e, @"playerView");
        if ([pv isKindOfClass:UIView.class] && pv.window && pv.window.isKeyWindow) return e;
        if (!best) best = e;
    }
    return best;
}

%hook TTVideoEngine
- (void)play {
    %orig;
    CLDAmbientAddEngine(self);
}
%end

static NSTimer *gAmbientTimer;
static void CLDAmbientSyncTimer(BOOL foreground) {
    BOOL want = foreground && CLDAmbientOn();
    if (want && !gAmbientTimer) {
        gAmbientTimer = [NSTimer scheduledTimerWithTimeInterval:0.55 repeats:YES block:^(__unused NSTimer *t) {
            if (!CLDAmbientHasEngines() && !gHosts.count) return;
            @try { CLDAmbientTick(); } @catch (__unused NSException *e) {}
        }];
        gAmbientTimer.tolerance = 0.15;
    } else if (!want && gAmbientTimer) {
        [gAmbientTimer invalidate];
        gAmbientTimer = nil;
        if (!CLDAmbientOn()) {
            for (UIView *h in gHosts.allObjects) CLDAmbientOff(h);
        }
    }
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (!objc_getClass("TTVideoEngine")) return;
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            CLDAmbientSyncTimer(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
        }];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            CLDAmbientSyncTimer(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
        }];
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            CLDAmbientSyncTimer(NO);
        }];
        CLDAmbientSyncTimer(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
    });
}
