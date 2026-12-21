// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Like morph — tapping like on the feed's side button: the heart pops, flows into the
// «Печенье» (cookie) shape while turning a fifth of a turn, and flows back into the
// heart. One continuous path animation: both outlines are sampled at the same 160
// parameter points (heart: the classic 16·sin³t curve; cookie: 9-lobe
// r = R(1 + a·cos 9θ)), so every frame in between is a real blend, not a crossfade.
//
// The morph happens IN the like button: its heart icon (AWEFeedVideoButton.aweImageView,
// a TUX HDR image view) is hidden and the morphing shape takes its exact place, and
// TikTok's own burst animation is made invisible meanwhile, so it reads as the button's
// heart changing shape, not as something laid over it. When no like button is found next
// to TikTok's animation view, the morph falls back to an overlay on the window.
// Fill = accent → neighbour-hue gradient (the story ring's pair) when «Цвета TikTok под
// акцент» is on, TikTok red otherwise. The liked heart itself is a coloured image TikTok
// hands to -[AWEFeedVideoButton setImage:(skipTemplate:)] — drawn by the HDR view, so the
// generic icon tint never reached it; it is replaced there with the gradient heart.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"

static const int kPts = 160;

// A closed smooth outline through kPts points: quadratic curves between midpoints, so the
// traced heart has no polygon facets and every shape has the same element list (morphable).
static CGPathRef CLDSmoothPath(const CGPoint *pt) {
    CGMutablePathRef p = CGPathCreateMutable();
    CGPoint m0 = CGPointMake((pt[kPts - 1].x + pt[0].x) / 2, (pt[kPts - 1].y + pt[0].y) / 2);
    CGPathMoveToPoint(p, NULL, m0.x, m0.y);
    for (int i = 0; i < kPts; i++) {
        CGPoint a = pt[i], b = pt[(i + 1) % kPts];
        CGPathAddQuadCurveToPoint(p, NULL, a.x, a.y, (a.x + b.x) / 2, (a.y + b.y) / 2);
    }
    CGPathCloseSubpath(p);
    return p;
}

static CGPathRef CLDHeartPath(CGRect r) {
    CGPoint pt[kPts];
    CGFloat k = MIN(r.size.width, r.size.height) / 34.0, cx = CGRectGetMidX(r), cy = CGRectGetMidY(r) - 2.0 * k;
    for (int i = 0; i < kPts; i++) {
        CGFloat t = (CGFloat)i / kPts * 2 * M_PI, s = sin(t);
        CGFloat x = 16 * s * s * s, y = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t);
        pt[i] = CGPointMake(cx + x * k, cy - y * k);
    }
    return CLDSmoothPath(pt);
}

static CGPathRef CLDCookieAround(CGPoint c, CGFloat side);
static CGPathRef CLDCookiePath(CGRect r) {
    return CLDCookieAround(CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r)), MIN(r.size.width, r.size.height));
}

// TikTok's own heart, as a shape: the icon image (aspect-fit into `size`) is sampled
// along kPts rays from its centroid — the farthest opaque pixel on each ray. A heart is
// star-shaped around that point, so this is its exact outline (filled or outlined icon
// alike), and it uses the same angles as the cookie below, so the two morph point for
// point. NULL when the image has too little ink. `center` gets the centroid (points).
static CGPathRef CLDTracedPath(UIImage *img, CGSize size, CGPoint *center) {
    if (!img.CGImage || size.width < 8 || size.height < 8 || img.size.width < 1) return NULL;
    const CGFloat sc = 2;
    size_t W = (size_t)ceil(size.width * sc), H = (size_t)ceil(size.height * sc);
    uint8_t *a = calloc(W * H, 1);
    CGContextRef ctx = a ? CGBitmapContextCreate(a, W, H, 8, W, NULL, (CGBitmapInfo)kCGImageAlphaOnly) : NULL;
    if (!ctx) { free(a); return NULL; }
    CGFloat k = MIN(W / img.size.width, H / img.size.height);
    CGContextDrawImage(ctx, CGRectMake((W - img.size.width * k) / 2.0, (H - img.size.height * k) / 2.0,
                                       img.size.width * k, img.size.height * k), img.CGImage);
    CGContextRelease(ctx);
    double sx = 0, sy = 0;
    long n = 0;
    for (size_t y = 0; y < H; y++)           // row 0 of the buffer is the top of the image
        for (size_t x = 0; x < W; x++)
            if (a[y * W + x] > 128) { sx += x; sy += y; n++; }
    if (n < 40) { free(a); return NULL; }
    double cx = sx / n, cy = sy / n, maxR = hypot(W, H);
    CGPoint pts[kPts];
    for (int i = 0; i < kPts; i++) {
        double th = (double)i / kPts * 2 * M_PI - M_PI_2, dx = cos(th), dy = sin(th), last = 0;
        int lastA = 0;
        for (double r = 0; r < maxR; r += 0.25) {
            long x = lround(cx + dx * r), y = lround(cy + dy * r);
            if (x < 0 || y < 0 || x >= (long)W || y >= (long)H) break;
            int v = a[y * W + x];
            if (v > 128) { last = r; lastA = v; }
            else if (lastA && r - last <= 0.26) {
                last += 0.25 * (lastA - 128.0) / MAX(1.0, lastA - v);   // sub-pixel: where alpha crosses 50 %
                lastA = 0;
            }
        }
        pts[i] = CGPointMake((cx + dx * last) / sc, (cy + dy * last) / sc);
    }
    CGPathRef p = CLDSmoothPath(pts);
    free(a);
    if (center) *center = CGPointMake(cx / sc, cy / sc);
    return p;
}

// Where an image view actually draws its image: TikTok's side-bar icons sit centred at
// their natural size rather than filling the view, so a heart traced into the whole view
// came out bigger than the static one.
static CGRect CLDImageRect(UIImageView *iv) {
    CGRect b = iv.bounds;
    CGSize s = iv.image.size;
    if (s.width < 1 || s.height < 1) return b;
    switch (iv.contentMode) {
        case UIViewContentModeScaleToFill:
        case UIViewContentModeRedraw: return b;
        case UIViewContentModeScaleAspectFit:
        case UIViewContentModeScaleAspectFill: {
            CGFloat kx = b.size.width / s.width, ky = b.size.height / s.height;
            CGFloat k = iv.contentMode == UIViewContentModeScaleAspectFit ? MIN(kx, ky) : MAX(kx, ky);
            s = CGSizeMake(s.width * k, s.height * k);
            break;
        }
        default: break;   // centre and the edge modes: natural size (edge modes approximated as centred)
    }
    return CGRectMake(CGRectGetMidX(b) - s.width / 2.0, CGRectGetMidY(b) - s.height / 2.0, s.width, s.height);
}

// The cookie around a given centre (same angle order as the traced heart).
static CGPathRef CLDCookieAround(CGPoint c, CGFloat side) {
    CGPoint pt[kPts];
    const CGFloat amp = 0.07;
    CGFloat R = side / 2.0 / (1 + amp) * 0.92;
    for (int i = 0; i < kPts; i++) {
        CGFloat th = (CGFloat)i / kPts * 2 * M_PI - M_PI_2;   // start at the top, clockwise — like the heart
        CGFloat rr = R * (1 + amp * cos(9 * th));
        pt[i] = CGPointMake(c.x + rr * cos(th), c.y + rr * sin(th));
    }
    return CLDSmoothPath(pt);
}

// 2.1.19 (owner: «если вырублен акцент к лайку — то и к этой анимации он должен быть вырублен»): «Лайк в цвет акцента»
// (like.accent, on by default) switches the like's accent off everywhere: the button, the cookie morph, the fly.
static BOOL CLDTintOn(void) {
    id on = [CLDSettings.shared objectForKey:@"feature.accentTint"];
    id like = [CLDSettings.shared objectForKey:@"like.accent"];
    return (!on || [on boolValue]) && (!like || [like boolValue]);
}

// Gradient stops: accent → accent + 40° (as the story ring), or TikTok's red pair.
static NSArray *CLDLikeColors(void) {
    if (!CLDTintOn()) return @[ (id)[CLDTheme colorFromHex:0xFE2C55].CGColor, (id)[CLDTheme colorFromHex:0xFF5C8A].CGColor ];
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [CLDTheme.shared.accentBright getHue:&h saturation:&s brightness:&b alpha:&a];
    // Grey accent: darker than the white unliked heart. RGB, not white-space colours: the
    // gradients are built in DeviceRGB and the tint hooks read RGB components.
    if (s < 0.08) return @[ (id)[UIColor colorWithRed:0.78 green:0.78 blue:0.78 alpha:1].CGColor, (id)[UIColor colorWithRed:0.5 green:0.5 blue:0.5 alpha:1].CGColor ];
    CGFloat sat = MIN(0.9, MAX(0.55, s));
    UIColor *c1 = [UIColor colorWithHue:h saturation:sat brightness:0.95 alpha:1];
    UIColor *c2 = [UIColor colorWithHue:fmod(h + 40.0 / 360.0, 1.0) saturation:sat brightness:0.95 alpha:1];
    return @[ (id)c1.CGColor, (id)c2.CGColor ];
}

#pragma mark - the liked heart on the button

// A small single-colour icon in TikTok's red band (the filled like heart)?
static BOOL CLDIsRedIconUncached(CGImageRef img);
static BOOL CLDIsRedIcon(CGImageRef img) {
    if (!img) return NO;
    // Bounded NSCache keyed by CGImage pointer/size (NSMapTable weak keys don't support CFType CGImageRef safely).
    static NSCache<NSString *, NSNumber *> *seen;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        seen = [NSCache new];
        seen.countLimit = 256;
    });
    NSString *key = [NSString stringWithFormat:@"%p:%zux%zu", (void *)img, CGImageGetWidth(img), CGImageGetHeight(img)];
    NSNumber *hit = [seen objectForKey:key];
    if (hit) return hit.boolValue;
    BOOL red = CLDIsRedIconUncached(img);
    [seen setObject:@(red) forKey:key];
    return red;
}

static BOOL CLDIsRedIconUncached(CGImageRef img) {
    size_t w = CGImageGetWidth(img), h = CGImageGetHeight(img);
    if (w < 8 || h < 8 || w > 400 || h > 400) return NO;
    uint8_t px[12 * 12 * 4] = {0};
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, 12, 12, 8, 48, sp, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(sp);
    if (!ctx) return NO;
    CGContextDrawImage(ctx, CGRectMake(0, 0, 12, 12), img);
    CGContextRelease(ctx);
    int opaque = 0, red = 0;
    for (int i = 0; i < 144; i++) {
        uint8_t *p = px + i * 4;
        if (p[3] < 128) continue;
        opaque++;
        CGFloat r = p[0] / (CGFloat)p[3], g = p[1] / (CGFloat)p[3], b = p[2] / (CGFloat)p[3];
        CGFloat h = 0, s = 0, v = 0;
        UIColor *c = [UIColor colorWithRed:r green:g blue:b alpha:1];
        [c getHue:&h saturation:&s brightness:&v alpha:NULL];
        if (s >= 0.45 && v >= 0.45 && (h >= 0.9 || h <= 0.04)) red++;
    }
    return opaque >= 12 && red >= opaque * 0.7;   // 0.7: a shaded / highlighted heart still counts
}

static const void *kFilledKey = &kFilledKey;   // on a layer: the CGImage we put there

// The icon's shape filled with the gradient (top-left → bottom-right).
static CGImageRef CLDGradientIcon(CGImageRef img) {
    size_t w = CGImageGetWidth(img), h = CGImageGetHeight(img);
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, w, h, 8, 0, sp, kCGImageAlphaPremultipliedLast);
    if (!ctx) { CGColorSpaceRelease(sp); return NULL; }
    CGRect r = CGRectMake(0, 0, w, h);
    CGContextClipToMask(ctx, r, img);
    CGFloat locs[2] = {0, 1};
    CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)CLDLikeColors(), locs);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0, h), CGPointMake(w, 0), 0);
    CGGradientRelease(g);
    CGColorSpaceRelease(sp);
    CGImageRef out = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    return out;
}

static BOOL CLDIsRedColor(UIColor *c);
static UIColor *CLDAccentSolid(void);

// Recolour TikTok's red like heart wherever it is in this layer tree: an image view's
// image (→ gradient heart) or its tint (template image → accent), a vector layer's
// fill / stroke (Lottie / shape heart → accent), or a layer's bitmap contents
// (→ gradient heart). Every check is cached, so running it on each layout is cheap.
static void CLDFillLikedHeart(CALayer *layer, int depth) {
    if (!layer || depth < 0) return;
    if ([layer.delegate isKindOfClass:UIImageView.class]) {
        UIImageView *iv = (UIImageView *)layer.delegate;
        UIImage *img = iv.image;
        CGSize sz = iv.bounds.size;
        if (img.renderingMode == UIImageRenderingModeAlwaysTemplate || img.isSymbolImage) {
            if (CLDIsRedColor(iv.tintColor)) iv.tintColor = CLDAccentSolid();
        } else if (img.CGImage && sz.width >= 12 && sz.width <= 90 && objc_getAssociatedObject(iv, kFilledKey) != img &&
                   CLDIsRedIcon(img.CGImage)) {
            CGImageRef f = CLDGradientIcon(img.CGImage);
            if (f) {
                UIImage *out = [[UIImage imageWithCGImage:f scale:img.scale orientation:img.imageOrientation]
                                imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
                CGImageRelease(f);
                iv.image = out;
                objc_setAssociatedObject(iv, kFilledKey, out, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
    }
    if ([layer isKindOfClass:CAShapeLayer.class]) {
        CAShapeLayer *sl = (CAShapeLayer *)layer;
        if (sl.fillColor && CLDIsRedColor([UIColor colorWithCGColor:sl.fillColor])) sl.fillColor = CLDAccentSolid().CGColor;
        if (sl.strokeColor && CLDIsRedColor([UIColor colorWithCGColor:sl.strokeColor])) sl.strokeColor = CLDAccentSolid().CGColor;
    }
    id c = layer.contents;
    CGSize sz = layer.bounds.size;
    if (c && ![layer.delegate isKindOfClass:UIImageView.class] && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID() &&
        sz.width >= 12 && sz.width <= 90 && objc_getAssociatedObject(layer, kFilledKey) != c && CLDIsRedIcon((__bridge CGImageRef)c)) {
        CGImageRef f = CLDGradientIcon((__bridge CGImageRef)c);
        if (f) {
            id fo = (__bridge_transfer id)f;
            layer.contents = fo;
            objc_setAssociatedObject(layer, kFilledKey, fo, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    for (CALayer *sub in layer.sublayers.copy) CLDFillLikedHeart(sub, depth - 1);
}

// TikTok's red liked heart → the same shape filled with the gradient (cached per image).
static BOOL CLDLikeFilterOn(void);
static UIImage *CLDLikedImage(UIImage *img) {
    if (!CLDTintOn() || CLDLikeFilterOn() || ![img isKindOfClass:UIImage.class] || !img.CGImage) return img;
    static NSMapTable<UIImage *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMapTable weakToStrongObjectsMapTable]; });
    UIImage *hit = [cache objectForKey:img];
    if (hit) return hit;
    if (!CLDIsRedIcon(img.CGImage)) return img;
    CGImageRef f = CLDGradientIcon(img.CGImage);
    if (!f) return img;
    UIImage *out = [[UIImage imageWithCGImage:f scale:img.scale orientation:img.imageOrientation]
                    imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    CGImageRelease(f);
    // 0.90 (owner: «при лайке интерфейс кнопки лайка съезжает»): the liked heart TikTok hands over carries
    // alignment insets (and a baseline) that Auto Layout lines the icon up by; a heart rebuilt from the bare
    // CGImage had none, so on the like the icon (and the count under it) jumped. They are copied over.
    if (!UIEdgeInsetsEqualToEdgeInsets(img.alignmentRectInsets, UIEdgeInsetsZero))
        out = [out imageWithAlignmentRectInsets:img.alignmentRectInsets];
    if (img.hasBaseline) out = [out imageWithBaselineOffsetFromBottom:img.baselineOffsetFromBottom];
    [cache setObject:out forKey:img];
    return out;
}

// TikTok red as a colour (tint of a white template heart, possibly an extended-range /
// P3 HDR red): matched in sRGB, clamped.
static BOOL CLDIsRedColor(UIColor *c) {
    if (![c isKindOfClass:UIColor.class]) return NO;
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGColorRef m = CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, c.CGColor, NULL);
    CGColorSpaceRelease(srgb);
    if (!m) return NO;
    const CGFloat *k = CGColorGetComponents(m);
    size_t n = CGColorGetNumberOfComponents(m);
    BOOL red = NO;
    if (n >= 3) {
        CGFloat h = 0, sa = 0, v = 0;
        [[UIColor colorWithRed:MIN(MAX(k[0], 0), 1) green:MIN(MAX(k[1], 0), 1) blue:MIN(MAX(k[2], 0), 1) alpha:1]
            getHue:&h saturation:&sa brightness:&v alpha:NULL];
        red = sa >= 0.45 && v >= 0.45 && (h >= 0.9 || h <= 0.04);
    }
    CGColorRelease(m);
    return red;
}

// A chromatic (non-grey) colour: the liked heart's tint is coloured, the unliked heart's is
// white / grey. Matched to sRGB and clamped (an HDR red reads as plain red here).
static BOOL CLDIsChromatic(UIColor *c) {
    if (![c isKindOfClass:UIColor.class]) return NO;
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGColorRef m = CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, c.CGColor, NULL);
    CGColorSpaceRelease(srgb);
    if (!m) return NO;
    const CGFloat *k = CGColorGetComponents(m);
    size_t n = CGColorGetNumberOfComponents(m);
    CGFloat a = CGColorGetAlpha(m);
    BOOL chroma = NO;
    if (n >= 3 && a >= 0.1) {
        CGFloat h = 0, sa = 0, v = 0;
        [[UIColor colorWithRed:MIN(MAX(k[0], 0), 1) green:MIN(MAX(k[1], 0), 1) blue:MIN(MAX(k[2], 0), 1) alpha:1]
            getHue:&h saturation:&sa brightness:&v alpha:NULL];
        chroma = sa >= 0.15 && v >= 0.25;   // red, pink… anything but white/grey/black
    }
    CGColorRelease(m);
    return chroma;
}

static UIColor *CLDAccentSolid(void) { return [UIColor colorWithCGColor:(__bridge CGColorRef)CLDLikeColors().firstObject]; }

// "Overlay mode" (0.11): with the accent tint on, the liked heart is our own view over
// TikTok's (below), so every recolouring path (image / tint swaps, colour filter) stays off.
static BOOL CLDLikeFilterOn(void) { return CLDTintOn(); }


// 0.55 (owner: with a grey accent the likes stayed red): the overlay alone missed hearts it
// could not place (an HDR icon beside the hidden 48 pt view, video page), and only the TUX
// token remap — not this tint — then made them accent. A red tint on the like icon now always
// becomes the accent (grey for a grey accent), whether or not our heart covers it.
static UIColor *CLDLikeTint(UIColor *c) {
    return CLDTintOn() && CLDIsRedColor(c) ? CLDAccentSolid() : c;
}

static BOOL CLDInLikeArea(UIView *v);
static void CLDFilterLikeButton(UIView *b);
static BOOL CLDIsLikeButton(UIView *b);
static void CLDLikeWatchdog(UIView *button);
static BOOL CLDLikeMayHide(UIView *button, UIView *icon);

// The side-bar button an HDR icon belongs to (icon → containerView → AWEFeedVideoButton).
static UIView *CLDButtonOfIcon(UIView *icon) {
    static Class btnCls;
    if (!btnCls) btnCls = NSClassFromString(@"AWEFeedVideoButton");
    UIView *b = icon.superview.superview;
    return btnCls && [b isKindOfClass:btnCls] ? b : nil;
}

// The HDR image view TUX uses for the side-bar icons: TikTok hands it the liked heart
// directly, past the button's setters — each new picture re-checks the like state.
%hook _TtC8TUXSwift14HDRUIImageView
- (void)setImage:(UIImage *)image {
    UIImage *use = image;
    @try { use = CLDLikedImage(image); } @catch (__unused NSException *e) {}
    %orig(use);
    @try { UIView *b = CLDButtonOfIcon((UIView *)self); if (b) CLDFilterLikeButton(b); } @catch (__unused NSException *e) {}
}
- (void)setTintColor:(UIColor *)c {
    UIColor *use = c;
    @try { use = CLDLikeTint(c); } @catch (__unused NSException *e) {}
    %orig(use);
    @try { UIView *b = CLDButtonOfIcon((UIView *)self); if (b) CLDFilterLikeButton(b); } @catch (__unused NSException *e) {}
}
// Its size changed (the video page sizes it after configuring it): our heart follows.
- (void)layoutSubviews {
    %orig;
    @try { UIView *b = CLDButtonOfIcon((UIView *)self); if (b) CLDFilterLikeButton(b); } @catch (__unused NSException *e) {}
}
// Whoever hides the heart (TikTok's own animation in the video page opened from a profile,
// report 0.19: icon at alpha 0, nothing over it): the watchdog checks back and restores it.
// 0.20–0.21 only checked back later and the heart stayed gone in the video page (owner): now
// the like heart may go to alpha 0 only under our own heart or while our morph plays.
- (void)setAlpha:(CGFloat)alpha {
    CGFloat use = alpha;
    @try {
        UIView *b = alpha < 0.01 ? CLDButtonOfIcon((UIView *)self) : nil;
        if (b && CLDIsLikeButton(b) && !CLDLikeMayHide(b, (UIView *)self)) {
            use = 1;
            static int n;
            if (n++ < 3) CLDLog(@"like: TikTok hid the heart (alpha 0) — kept visible");
        }
    } @catch (__unused NSException *e) {}
    %orig(use);
}
%end

// The feed's like button: the one inside PlayInteractionLikeView (UI dump 47.5), or named
// icon_home_like_* / icon_modern_feed_like_*, or found by the morph next to TikTok's like
// animation.
static const void *kLikeBtnKey = &kLikeBtnKey;
static BOOL CLDIsLikeButton(UIView *b) {
    if (objc_getAssociatedObject(b, kLikeBtnKey)) return YES;
    NSString *n = nil;
    @try { n = [[b valueForKey:@"imageNameString"] lowercaseString]; } @catch (__unused NSException *e) {}
    BOOL named = [n isKindOfClass:NSString.class] && [n containsString:@"like"] && ![n containsString:@"dislike"];
    if (!named && !CLDInLikeArea(b)) return NO;
    objc_setAssociatedObject(b, kLikeBtnKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}

#pragma mark - liked heart: our own view over TikTok's

// TikTok 47.5 draws the liked heart in TUXSwift.HDRUIImageView (UI dump from the owner's
// phone): neither image / tint swaps nor a colour filter on the button reached it. So it is
// not recoloured at all: TikTok's heart is hidden and an accent heart with the very same
// outline (TikTok's own picture, filled with the gradient through its alpha) sits exactly
// in its place.
static const void *kOverlayKey = &kOverlayKey;
static const void *kIconHiddenKey = &kIconHiddenKey;
static const void *kMorphingKey = &kMorphingKey;   // on a like button: our morph is playing

// The like heart may be at alpha 0 only while our morph plays or our heart covers it.
// Our heart must really be there: in the icon's own container, shown, with a picture. 0.23
// trusted the "hidden by us" flag alone — on the video page TikTok rebuilds the button, our
// heart went away while the flag stayed, and TikTok's heart was kept invisible (owner: fine
// with «Цвета под акцент» off).
static BOOL CLDLikeMayHide(UIView *button, UIView *icon) {
    if (objc_getAssociatedObject(button, kMorphingKey)) return YES;
    UIView *ov = objc_getAssociatedObject(button, kOverlayKey);
    return ov && ov.superview && ov.superview == icon.superview && !ov.hidden && ov.alpha > 0.01 && ov.layer.contents &&
           ov.bounds.size.width >= 8 && fabs(ov.bounds.size.width - icon.bounds.size.width) < 4 &&
           objc_getAssociatedObject(icon, kIconHiddenKey);
}

// Our heart never leaves TikTok's hidden: when TikTok takes it off the button (cell reuse /
// re-config of an already-liked video), the heart under it comes back. The owner's dump 0.13
// had the icon at alpha 0 with no heart over it — the like button gone.
@interface CLDLikeOverlayView : UIView
@property (nonatomic, weak) UIView *icon;
@end
@implementation CLDLikeOverlayView
- (void)willMoveToSuperview:(UIView *)s {
    [super willMoveToSuperview:s];
    UIView *icon = self.icon;
    if (s || !icon || !objc_getAssociatedObject(icon, kIconHiddenKey)) return;
    icon.alpha = 1;
    objc_setAssociatedObject(icon, kIconHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

// The HDR image view keeps the colour it was asked to show in `originalTintColor` (it then
// renders an HDR-boosted copy, which is what `.tintColor` reports — so the red never read as
// red there, device log 0.12 `tintRed=0`). The real tint is read from there.
static UIColor *CLDIconTint(UIImageView *icon, UIView *button) {
    UIColor *orig = nil;
    @try { id o = [icon valueForKey:@"originalTintColor"]; if ([o isKindOfClass:UIColor.class]) orig = o; } @catch (__unused NSException *e) {}
    if (CLDIsChromatic(orig)) return orig;
    if (CLDIsChromatic(icon.tintColor)) return icon.tintColor;
    @try { id t = [button valueForKey:@"iconTintColor"]; if ([t isKindOfClass:UIColor.class] && CLDIsChromatic(t)) return t; } @catch (__unused NSException *e) {}
    return orig ?: icon.tintColor;
}

// Liked = the heart TikTok shows is coloured (red / pink), not the white-grey unliked heart.
// (0.11 waited for the icon name to end in _after — TikTok 47.5 never renames it; 0.12 looked
// for a red tint, but the colour lives HDR-boosted in originalTintColor, device log 0.12.)
static BOOL CLDLikeIsLiked(UIView *b, UIImageView *icon) {
    NSString *n = nil;
    @try { n = [[b valueForKey:@"imageNameString"] lowercaseString]; } @catch (__unused NSException *e) {}
    if ([n isKindOfClass:NSString.class] && [n containsString:@"after"] && ![n containsString:@"dislike"]) return YES;
    UIImage *img = icon.image;
    if ((img.renderingMode == UIImageRenderingModeAlwaysTemplate || img.isSymbolImage) && CLDIsChromatic(CLDIconTint(icon, b)))
        return YES;
    return img.CGImage && CLDIsRedIcon(img.CGImage);
}

// What decided the heart's colour, logged on each change (the first 12 per launch).
static void CLDLikeStateNote(UIView *b, UIImageView *icon, BOOL liked) {
    static int n = 0;
    if (n >= 12) return;
    NSNumber *was = objc_getAssociatedObject(b, &n);
    if (was && was.boolValue == liked) return;
    objc_setAssociatedObject(b, &n, @(liked), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    n++;
    NSString *name = nil;
    @try { name = [b valueForKey:@"imageNameString"]; } @catch (__unused NSException *e) {}
    UIColor *orig = nil;
    @try { id o = [icon valueForKey:@"originalTintColor"]; if ([o isKindOfClass:UIColor.class]) orig = o; } @catch (__unused NSException *e) {}
    UIImage *img = icon.image;
    CLDLog(@"like state: liked=%d name=%@ mode=%ld imgRed=%d tint=%@ orig=%@ chroma=%d", liked, name,
           (long)img.renderingMode, img.CGImage ? CLDIsRedIcon(img.CGImage) : -1,
           icon.tintColor, orig, CLDIsChromatic(CLDIconTint(icon, b)));
}

// CALayer gravity for the icon's content mode (the overlay draws through layer contents,
// past every UIImageView hook — the accent tint must not touch our heart).
static NSString *CLDGravityFor(UIViewContentMode m) {
    switch (m) {
        case UIViewContentModeScaleToFill:
        case UIViewContentModeRedraw: return kCAGravityResize;
        case UIViewContentModeScaleAspectFit: return kCAGravityResizeAspect;
        case UIViewContentModeScaleAspectFill: return kCAGravityResizeAspectFill;
        default: return kCAGravityCenter;
    }
}

// `src`'s shape (its alpha) filled with the like gradient, top-left to bottom-right; no
// picture: the drawn heart. Cached per picture + colours.
static UIImage *CLDAccentHeart(UIImage *src, CGSize size) {
    NSArray *cols = CLDLikeColors();
    static NSMapTable<UIImage *, UIImage *> *cache;
    static NSString *cacheFor;
    NSString *key = [cols description];
    if (!cache || ![cacheFor isEqualToString:key]) { cache = [NSMapTable weakToStrongObjectsMapTable]; cacheFor = key; }
    if (src) { UIImage *hit = [cache objectForKey:src]; if (hit) return hit; }
    CGSize sz = src.size.width > 1 ? src.size : size;
    if (sz.width < 2 || sz.height < 2) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    if (src) fmt.scale = src.scale;
    UIImage *out = [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef ctx = rc.CGContext;
        if (src) [src drawInRect:CGRectMake(0, 0, sz.width, sz.height)];
        else {
            CGPathRef h = CLDHeartPath(CGRectMake(0, 0, sz.width, sz.height));
            CGContextAddPath(ctx, h);
            CGContextSetFillColorWithColor(ctx, UIColor.blackColor.CGColor);
            CGContextFillPath(ctx);
            CGPathRelease(h);
        }
        CGContextSetBlendMode(ctx, kCGBlendModeSourceIn);   // the gradient only where the heart is
        CGFloat locs[2] = {0, 1};
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)cols, locs);
        CGContextDrawLinearGradient(ctx, g, CGPointZero, CGPointMake(sz.width, sz.height), 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(sp);
    }];
    out = [out imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    if (src && out) [cache setObject:out forKey:src];
    return out;
}

// Show / move / drop the accent heart for this like button; returns it when shown.
static UIView *CLDLikeOverlayUpdate(UIView *button) {
    UIImageView *icon = nil;
    @try { icon = [button valueForKey:@"aweImageView"]; } @catch (__unused NSException *e) {}
    CLDLikeOverlayView *ov = objc_getAssociatedObject(button, kOverlayKey);
    BOOL on = CLDTintOn() && [icon isKindOfClass:UIImageView.class] && icon.superview && CLDIsLikeButton(button)
              && CLDLikeIsLiked(button, icon);
    if ([icon isKindOfClass:UIImageView.class]) CLDLikeStateNote(button, icon, on);
    // No size yet (the video page lays the icon out after configuring it): our heart would be
    // 0×0 over a hidden TikTok heart until the next touch (report 0.26). Wait for the size —
    // the icon's own -layoutSubviews calls back here.
    if (on && (icon.bounds.size.width < 8 || icon.bounds.size.height < 8)) on = NO;
    UIImage *heart = on ? CLDAccentHeart(icon.image, icon.bounds.size) : nil;
    if (!heart.CGImage) on = NO;   // nothing to draw: never hide TikTok's heart for an empty one
    if (ov.icon && ov.icon != icon && objc_getAssociatedObject(ov.icon, kIconHiddenKey)) {   // the button got a new icon view
        ov.icon.alpha = 1;
        objc_setAssociatedObject(ov.icon, kIconHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // A colour filter left by 0.10 on this button would tint our heart too.
    @try { if ([button.layer valueForKey:@"filters"]) [button.layer setValue:nil forKey:@"filters"]; } @catch (__unused NSException *e) {}
    if (!on) {
        [ov removeFromSuperview];
        objc_setAssociatedObject(button, kOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if ([icon isKindOfClass:UIView.class] && objc_getAssociatedObject(icon, kIconHiddenKey)) {
            icon.alpha = 1;
            objc_setAssociatedObject(icon, kIconHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return nil;
    }
    if (!ov) {
        ov = [CLDLikeOverlayView new];
        ov.userInteractionEnabled = NO;
        objc_setAssociatedObject(button, kOverlayKey, ov, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    ov.icon = icon;
    if (ov.superview != icon.superview) [icon.superview insertSubview:ov aboveSubview:icon];
    ov.transform = icon.transform;
    ov.bounds = icon.bounds;
    ov.center = icon.center;
    ov.layer.contentsGravity = CLDGravityFor(icon.contentMode);
    ov.layer.contentsScale = heart.scale ?: UIScreen.mainScreen.scale;
    ov.layer.contents = (__bridge id)heart.CGImage;
    // While our like morph plays, the static heart waits: it used to pop up over the shape
    // before the animation was done (owner, 0.14). The morph fades it in at its end.
    ov.alpha = objc_getAssociatedObject(button, kMorphingKey) ? 0 : 1;
    objc_setAssociatedObject(icon, kIconHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // before: setAlpha checks it
    icon.alpha = 0;
    return ov;
}

// Never an invisible like button: shortly after any change, an icon left at alpha 0 with no
// heart of ours showing over it (owner, liked video opened again, 0.13–0.14) gets TikTok's
// heart back and our overlay re-decided.
static const void *kWatchKey = &kWatchKey;
static void CLDLikeWatchdog(UIView *button) {
    if (!button || objc_getAssociatedObject(button, kWatchKey)) return;
    objc_setAssociatedObject(button, kWatchKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *wb = button;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *b = wb;
        if (!b) return;
        objc_setAssociatedObject(b, kWatchKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try {
            if (!b.window || objc_getAssociatedObject(b, kMorphingKey)) return;
            CLDLikeOverlayView *ov = objc_getAssociatedObject(b, kOverlayKey);
            if (ov.superview && ov.alpha > 0.01 && !ov.hidden && ov.layer.contents) return;
            // Any picture of the button on screen? `aweImageView` is not always the heart that is
            // drawn: in the video page it is the hidden 48 pt view while the HDR icon beside it
            // sat at alpha 0 (reports 0.19–0.20), and 0.20 checked only the hidden one.
            NSMutableArray<UIImageView *> *faded = [NSMutableArray array];
            NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:b];
            for (int d = 0; d < 3 && level.count; d++) {
                NSMutableArray *next = [NSMutableArray array];
                for (UIView *v in level) {
                    if ([v isKindOfClass:UIImageView.class] && !v.hidden && ((UIImageView *)v).image && v.bounds.size.width >= 12) {
                        if (v.alpha > 0.01) return;   // a heart is visible
                        [faded addObject:(UIImageView *)v];
                    }
                    [next addObjectsFromArray:v.subviews];
                }
                level = next;
            }
            if (!faded.count) return;
            static int n;
            if (n++ < 4) CLDLog(@"like: heart was invisible (%@) — restored", NSStringFromClass(faded.firstObject.class));
            for (UIImageView *iv in faded) {
                iv.alpha = 1;
                objc_setAssociatedObject(iv, kIconHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            CLDLikeOverlayUpdate(b);
        } @catch (__unused NSException *e) {}
    });
}

// The like button's own pictures may never sit invisible unless our heart covers them or our
// morph plays. Report 0.22 (video page opened from a profile): the HDR icon at alpha 0 and NO
// -setAlpha: call seen — TikTok fades it through the layer — so the state is checked here, on
// every layout and when the button reaches the screen, whatever path hid it.
static void CLDLikeEnforce(UIView *b) {
    if (!b.window || !CLDIsLikeButton(b) || objc_getAssociatedObject(b, kMorphingKey)) return;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:b];
    for (int d = 0; d < 3 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if ([v isKindOfClass:UIImageView.class] && !v.hidden && v.bounds.size.width >= 12 &&
                (v.alpha < 0.01 || v.layer.opacity < 0.01) && !CLDLikeMayHide(b, v)) {
                static int n;
                if (n++ < 4) CLDLog(@"like: %@ %.0fpt at alpha %.2f/%.2f, image %d — restored", NSStringFromClass(v.class),
                                    v.bounds.size.width, v.alpha, v.layer.opacity, ((UIImageView *)v).image != nil);
                [v.layer removeAnimationForKey:@"opacity"];
                v.layer.opacity = 1;
                v.alpha = 1;
                objc_setAssociatedObject(v, kIconHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
}

static void CLDFilterLikeButton(UIView *b) {
    if (CLDIsLikeButton(b)) { CLDLikeOverlayUpdate(b); CLDLikeEnforce(b); CLDLikeWatchdog(b); }
}

%hook AWEFeedVideoButton
// HDR draws the liked heart past normal compositing (and past the colour filter): off for
// the like button while the accent tint is on.
- (BOOL)enableHDR {
    return CLDTintOn() && CLDIsLikeButton((UIView *)self) ? NO : %orig;
}
- (void)setEnableHDR:(BOOL)on {
    BOOL use = on;
    @try { if (CLDTintOn() && CLDIsLikeButton((UIView *)self)) use = NO; } @catch (__unused NSException *e) {}
    %orig(use);
}
- (void)setImageNameString:(NSString *)name {
    %orig;
    @try { CLDFilterLikeButton((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    @try { if (((UIView *)self).window) CLDFilterLikeButton((UIView *)self); } @catch (__unused NSException *e) {}
    // The video page sets its like state a moment after it appears: check twice more.
    __weak UIView *wb = (UIView *)self;
    for (NSNumber *t in @[@0.4, @1.2])
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            @try { if (wb) CLDLikeEnforce(wb); } @catch (__unused NSException *e) {}
        });
}
- (void)setIconTintColor:(UIColor *)c {
    UIColor *use = c;
    @try { use = CLDLikeTint(c); } @catch (__unused NSException *e) {}
    %orig(use);
}
- (void)layoutSubviews {
    %orig;
    @try {
        CLDFilterLikeButton((UIView *)self);
        UIImageView *iv = [(id)self valueForKey:@"aweImageView"];
        if (![iv isKindOfClass:UIImageView.class] || !CLDTintOn()) return;
        UIImage *img = CLDLikedImage(iv.image);
        if (img != iv.image) iv.image = img;
        UIColor *t = CLDLikeTint(iv.tintColor);
        if (t != iv.tintColor) iv.tintColor = t;
    } @catch (__unused NSException *e) {}
}
- (void)setImage:(UIImage *)image {
    UIImage *use = image;
    @try { use = CLDLikedImage(image); } @catch (__unused NSException *e) {}
    %orig(use);
}
- (void)setImage:(UIImage *)image skipTemplate:(BOOL)skip {
    UIImage *use = image;
    @try { use = CLDLikedImage(image); } @catch (__unused NSException *e) {}
    %orig(use, skip);
    @try { CLDFilterLikeButton((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// Once per launch, after the first like: what the like area is made of (class, image size,
// red or not, tint) — if the heart still shows red, the log says what draws it.
static void CLDLikeDump(UIView *area) {
    static BOOL done;
    if (done || !area) return;
    done = YES;
    NSMutableString *s = [NSMutableString stringWithString:@"like area:"];
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:area];
    for (int d = 0; d < 6 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            UIImage *img = [v isKindOfClass:UIImageView.class] ? ((UIImageView *)v).image : nil;
            [s appendFormat:@" | %d:%@ %.0fx%.0f a=%.2f", d, NSStringFromClass(v.class), v.bounds.size.width, v.bounds.size.height, v.alpha];
            if (img) [s appendFormat:@" img=%.0fx%.0f red=%d mode=%ld tintRed=%d", img.size.width, img.size.height,
                      img.CGImage ? CLDIsRedIcon(img.CGImage) : -1, (long)img.renderingMode, CLDIsRedColor(v.tintColor)];
            for (CALayer *l in v.layer.sublayers)
                if (!l.delegate) [s appendFormat:@" [%@%@]", NSStringFromClass(l.class),
                                  l.contents ? @" contents" : @""];
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    CLDLog(@"%@", s);
}

// Any picture set inside the like area (the liked heart may come through plain UIImageView
// -setImage:, past the button's and the HDR view's setters).
static BOOL CLDInLikeArea(UIView *v) {
    static Class likeViewCls;
    if (!likeViewCls) likeViewCls = NSClassFromString(@"_TtC24TikTokFeedInteractionBiz23PlayInteractionLikeView");
    for (int i = 0; v && i < 4; i++, v = v.superview) if (likeViewCls && [v isKindOfClass:likeViewCls]) return YES;
    return NO;
}

%hook UIImageView
- (void)setImage:(UIImage *)image {
    UIImage *use = image;
    @try {
        CGSize sz = ((UIView *)self).bounds.size;
        if (image && CLDTintOn() && sz.width <= 90 && CLDInLikeArea((UIView *)self)) use = CLDLikedImage(image);
    } @catch (__unused NSException *e) {}
    %orig(use);
}
%end

#pragma mark - morph

// The feed's like button next to TikTok's like animation view (same cell, nearest).
static UIView *CLDLikeButtonNear(UIView *anim) {
    static Class btnCls, likeViewCls;
    if (!btnCls) btnCls = NSClassFromString(@"AWEFeedVideoButton");
    if (!likeViewCls) likeViewCls = NSClassFromString(@"_TtC24TikTokFeedInteractionBiz23PlayInteractionLikeView");
    if (!btnCls || !anim.window) return nil;
    CGPoint c = [anim convertPoint:CGPointMake(CGRectGetMidX(anim.bounds), CGRectGetMidY(anim.bounds)) toView:nil];
    UIView *scope = anim.superview;
    for (int up = 0; scope.superview && up < 6; up++) scope = scope.superview;
    UIView *best = nil;
    CGFloat bestD = 120;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:scope];
    for (int d = 0; d < 14 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden) continue;
            if ([v isKindOfClass:btnCls]) {
                CGRect f = [v convertRect:v.bounds toView:nil];
                CGFloat dist = hypot(CGRectGetMidX(f) - c.x, CGRectGetMidY(f) - c.y);
                if (dist < bestD) { bestD = dist; best = v; }
                continue;
            }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return best;
}

// 2.1.19 (owner: «на конец анимации акцентный цвет к нему не врубается»): when the morph hands over, TikTok has often
// just put its red liked icon in without a layout pass of the button: it is recoloured right then, under the shape.
static void CLDRefilterLike(UIView *button) {
    if (!button || !CLDTintOn()) return;
    @try {
        CLDFilterLikeButton(button);
        UIImageView *iv = [button respondsToSelector:NSSelectorFromString(@"aweImageView")] ? [(id)button valueForKey:@"aweImageView"] : nil;
        if (![iv isKindOfClass:UIImageView.class]) return;
        UIImage *img = CLDLikedImage(iv.image);
        if (img != iv.image) iv.image = img;
        UIColor *t = CLDLikeTint(iv.tintColor);
        if (t != iv.tintColor) iv.tintColor = t;
    } @catch (__unused NSException *e) {}
}

static void CLDPlayMorph(UIView *host) {
    UIWindow *win = host.window;
    if (!win) return;
    UIView *button = CLDLikeButtonNear(host);
    if (button) objc_setAssociatedObject(button, kLikeBtnKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIView *icon = nil;
    if (button) { @try { icon = [button valueForKey:@"aweImageView"]; } @catch (__unused NSException *e) {} }
    if (![icon isKindOfClass:UIView.class] || !icon.superview || icon.bounds.size.width < 8) icon = nil;
    UIImageView *like = nil;
    if (!icon) {
        @try { like = [host valueForKey:@"likeImageView"]; } @catch (__unused NSException *e) {}
        if (![like isKindOfClass:UIView.class]) like = nil;
    }
    // In the button: the icon's own frame, in its own container. Else: over the window.
    CALayer *parent = icon ? icon.superview.layer : win.layer;
    CGRect box = icon ? icon.frame
               : like.bounds.size.width > 4 ? [like convertRect:like.bounds toView:win] : [host convertRect:host.bounds toView:win];
    // The heart our shape stands in for: our accent heart when the like is already set,
    // else TikTok's icon.
    UIView *hidden = (button && CLDTintOn() ? CLDLikeOverlayUpdate(button) : nil) ?: icon ?: like;

    CGRect local = CGRectMake(0, 0, box.size.width, box.size.height);
    // Start and end exactly on TikTok's heart (traced from the icon); the drawn heart only
    // when there is no icon image to trace.
    UIImage *iconImg = [icon isKindOfClass:UIImageView.class] ? ((UIImageView *)icon).image : nil;
    CGRect ir = iconImg ? CLDImageRect((UIImageView *)icon) : local;   // where the static heart is drawn
    CGPoint c = CGPointMake(CGRectGetMidX(local), CGRectGetMidY(local));
    CGPathRef heart = NULL;
    CGPathRef traced = iconImg ? CLDTracedPath(iconImg, ir.size, &c) : NULL;
    if (traced) {
        CGAffineTransform t = CGAffineTransformMakeTranslation(ir.origin.x, ir.origin.y);
        heart = CGPathCreateCopyByTransformingPath(traced, &t);
        CGPathRelease(traced);
        c = CGPointMake(c.x + ir.origin.x, c.y + ir.origin.y);
    }
    CGPathRef cookie = heart ? CLDCookieAround(c, MIN(ir.size.width, ir.size.height)) : CLDCookiePath(local);
    if (!heart) heart = CLDHeartPath(local);
    CAShapeLayer *shape = [CAShapeLayer layer];
    shape.frame = local;
    shape.path = heart;
    CAGradientLayer *l = [CAGradientLayer layer];
    l.frame = box;
    // Same colours and direction as the static liked heart (CLDGradientIcon: top-left →
    // bottom-right); with the accent off, TikTok's heart is plain red, so is the shape.
    NSArray *cols = CLDLikeColors();
    if (!CLDTintOn()) cols = @[ cols.firstObject, cols.firstObject ];   // TikTok's plain red heart
    l.colors = cols;
    l.startPoint = CGPointMake(0, 0);
    l.endPoint = CGPointMake(1, 1);
    l.mask = shape;
    l.zPosition = 10000;
    [parent addSublayer:l];

    CFTimeInterval total = 0.95;
    NSArray *times = @[ @0, @0.18, @0.5, @0.62, @1 ];
    NSArray *timing = @[ [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear],
                         [CAMediaTimingFunction functionWithControlPoints:0.4 :0 :0.2 :1],
                         [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear],
                         [CAMediaTimingFunction functionWithControlPoints:0.4 :0 :0.2 :1] ];
    // The way back (cookie → heart) is built just before it starts (0.42, owner's video): by
    // then TikTok shows its LIKED icon, and the static heart we hand over to is that icon's
    // shape. Ending on the unliked icon traced at the tap gave a thinner heart that snapped
    // into the fat liked one on the last frame.
    const double back = 0.62;
    CAKeyframeAnimation *morph = [CAKeyframeAnimation animationWithKeyPath:@"path"];
    morph.values = @[ (__bridge id)heart, (__bridge id)heart, (__bridge id)cookie, (__bridge id)cookie ];
    morph.keyTimes = @[ @0, @(0.18 / back), @(0.5 / back), @1 ];
    morph.timingFunctions = [timing subarrayWithRange:NSMakeRange(0, 3)];
    morph.duration = total * back;
    morph.fillMode = kCAFillModeForwards;
    morph.removedOnCompletion = NO;
    CFTimeInterval t0 = CACurrentMediaTime();
    id heartObj = (__bridge id)heart, cookieObj = (__bridge id)cookie;
    __weak CAShapeLayer *wshape = shape;
    __weak UIView *wicon = icon;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((total * back - 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CAShapeLayer *sh = wshape;
        if (!sh.superlayer) return;
        CGPathRef end = NULL;
        @try {
            UIImageView *iv = [wicon isKindOfClass:UIImageView.class] ? (UIImageView *)wicon : nil;
            if (iv.image) {
                CGRect r = CLDImageRect(iv);
                CGPathRef tr = CLDTracedPath(iv.image, r.size, NULL);
                if (tr) {
                    CGAffineTransform t = CGAffineTransformMakeTranslation(r.origin.x, r.origin.y);
                    end = CGPathCreateCopyByTransformingPath(tr, &t);
                    CGPathRelease(tr);
                }
            }
        } @catch (__unused NSException *e) {}
        id endObj = end ? (__bridge_transfer id)end : heartObj;
        CABasicAnimation *home = [CABasicAnimation animationWithKeyPath:@"path"];
        home.fromValue = cookieObj;
        home.toValue = endObj;
        home.beginTime = [sh convertTime:t0 + total * back fromLayer:nil];
        home.duration = total * (1 - back);
        home.timingFunction = timing.lastObject;
        home.fillMode = kCAFillModeBoth;
        home.removedOnCompletion = NO;
        sh.path = (__bridge CGPathRef)endObj;
        [sh addAnimation:home forKey:@"cld.morph.home"];
    });

    CAKeyframeAnimation *scale = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    scale.values = @[ @0.4, @1.18, @0.96, @1.06, @1.0 ];
    scale.keyTimes = @[ @0, @0.18, @0.5, @0.75, @1 ];
    scale.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    CAKeyframeAnimation *spin = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    spin.values = @[ @0, @0, @(2 * M_PI / 5), @(2 * M_PI / 5), @0 ];
    spin.keyTimes = times;
    spin.timingFunctions = timing;
    // 0.84 (owner: «в последние секунды анимации лайк пропадает на чуть-чуть»): the shape used to fade
    // out while the button's heart faded in — halfway both were half there, a visible dip. The shape
    // now stays solid to the end; the button's heart is put back UNDER it (same outline) a moment
    // before, and the shape is simply taken away on top of an identical heart.
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[ scale, spin ];
    g.duration = total;
    g.fillMode = kCAFillModeForwards;
    g.removedOnCompletion = NO;

    if (button) objc_setAssociatedObject(button, kMorphingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    hidden.alpha = 0;
    __weak UIView *whid = hidden;
    __weak UIView *wbtn0 = button;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((total - 0.14) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { if (wbtn0 && CLDTintOn()) CLDLikeOverlayUpdate(wbtn0); } @catch (__unused NSException *e) {}
        CLDRefilterLike(wbtn0);
        UIView *ov0 = wbtn0 ? objc_getAssociatedObject(wbtn0, kOverlayKey) : nil;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if (!ov0 || !ov0.superview || whid == ov0) whid.alpha = 1;
        [CATransaction commit];
    });
    // TikTok's burst keeps running (its completion matters), unseen — unless our shape lives inside it.
    if (icon && ![icon isDescendantOfView:host]) host.layer.opacity = 0;
    __weak UIView *wbutton = button.superview ?: host.superview.superview;   // the whole like area
    __weak UIView *wbtn = button;
    __weak UIView *whidden = hidden;
    __weak UIView *whost = host;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{
        UIView *btn = wbtn;
        @try { if (btn && CLDTintOn()) CLDLikeOverlayUpdate(btn); } @catch (__unused NSException *e) {}
        UIView *ovNow = btn ? objc_getAssociatedObject(btn, kOverlayKey) : nil;
        if (!ovNow || !ovNow.superview || whidden == ovNow) whidden.alpha = 1;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [l removeFromSuperlayer];
        [CATransaction commit];
        if (btn) {
            objc_setAssociatedObject(btn, kMorphingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            UIView *ov = objc_getAssociatedObject(btn, kOverlayKey);
            if (ov.superview) ov.alpha = 1;
            CLDLikeWatchdog(btn);
        }
        whost.layer.opacity = 1;
        if (!CLDTintOn()) return;
        CLDLikeDump(wbutton);
        // TikTok may switch the button to its liked state late: place our heart now and twice more.
        for (NSNumber *after in @[@0, @0.3, @1.0])
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                @try { if (wbtn) CLDLikeOverlayUpdate(wbtn); } @catch (__unused NSException *e) {}
                CLDRefilterLike(wbtn);
            });
        if (CLDLikeFilterOn()) return;
        // TikTok may set the red liked heart after its own animation ends (no layout pass
        // follows): fill now and twice more.
        for (NSNumber *after in @[@0, @0.3, @1.0])
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                @try { CLDFillLikedHeart(wbutton.layer, 8); CLDFillLikedHeart(whost.layer, 8); } @catch (__unused NSException *e) {}
            });
        CLDLikeDump(wbutton);
    }];
    [shape addAnimation:morph forKey:@"cld.morph"];
    [l addAnimation:g forKey:@"cld.morph"];
    [CATransaction commit];
    CGPathRelease(heart);
    CGPathRelease(cookie);
}

%hook _TtC24TikTokFeedInteractionBiz23PlayInteractionLikeView
- (void)layoutSubviews {
    %orig;
    @try {
        if (CLDTintOn() && !CLDLikeFilterOn()) CLDFillLikedHeart(((UIView *)self).layer, 8);
    } @catch (__unused NSException *e) {}
}
%end

#pragma mark - double tap: the heart flies into the like button (like.anim = 1)

// 0.84 (owner's video 3: «ставишь лайк двойным тапом — он летит в кнопку лайка»; the cookie one stays,
// a choice in the menu). TikTok's big heart still plays (its completion matters) but unseen; ours pops
// where the finger was, holds a beat, then flies on a curve into the side like button, shrinking to its
// size, and the button bumps as it lands.
static UIView *CLDLikeButtonForPoint(UIWindow *win, CGPoint p) {
    static Class btnCls;
    if (!btnCls) btnCls = NSClassFromString(@"AWEFeedVideoButton");
    if (!btnCls || !win) return nil;
    UIView *best = nil;
    CGFloat bestD = CGFLOAT_MAX;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:win];
    for (int n = 0; q.count && n < 4000; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05) continue;
        if ([v isKindOfClass:btnCls]) {
            CGRect f = [v convertRect:v.bounds toView:nil];
            if (CLDIsLikeButton(v) && CGRectIntersectsRect(f, win.bounds)) {
                CGFloat d = fabs(CGRectGetMidY(f) - p.y) * 0.3 + fabs(CGRectGetMidX(f) - p.x) * 0.1 + (CGRectContainsRect(win.bounds, f) ? 0 : 5000);
                if (d < bestD) { bestD = d; best = v; }
            }
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return best;
}

__attribute__((unused)) static void CLDFlyHeart(UIView *view, CGPoint loc) {   // 0.90: unused — TikTok's own heart flies now (CLDFlyStock)
    UIWindow *win = view.window;
    if (!win) return;
    CGPoint start = [view convertPoint:loc toView:win];
    UIView *btn = CLDLikeButtonForPoint(win, start);
    UIView *icon = nil;
    if (btn) { @try { icon = [btn valueForKey:@"aweImageView"]; } @catch (__unused NSException *e) {} }
    UIView *target = [icon isKindOfClass:UIView.class] && icon.window ? icon : btn;
    CGRect tr = target ? [target convertRect:target.bounds toView:win] : CGRectMake(win.bounds.size.width - 50, win.bounds.size.height * 0.55, 34, 34);
    CGPoint end = CGPointMake(CGRectGetMidX(tr), CGRectGetMidY(tr));
    CGFloat big = 96, small = MAX(20, MIN(tr.size.width, tr.size.height) * 0.9);
    CAShapeLayer *mask = [CAShapeLayer layer];
    mask.frame = CGRectMake(0, 0, big, big);
    CGPathRef heart = CLDHeartPath(CGRectMake(0, 0, big, big));
    mask.path = heart;
    CGPathRelease(heart);
    CAGradientLayer *h = [CAGradientLayer layer];
    h.bounds = CGRectMake(0, 0, big, big);
    NSArray *cols = CLDLikeColors();
    h.colors = CLDTintOn() ? cols : @[ cols.firstObject, cols.firstObject ];
    h.startPoint = CGPointMake(0, 0);
    h.endPoint = CGPointMake(1, 1);
    h.mask = mask;
    h.position = start;
    h.zPosition = 10000;
    double tilt = ((double)arc4random_uniform(40) - 20) / 180.0 * M_PI;
    h.transform = CATransform3DMakeRotation(tilt, 0, 0, 1);
    [win.layer addSublayer:h];

    const CFTimeInterval pop = 0.28, hold = 0.16, fly = 0.52, total = pop + hold + fly;
    CAKeyframeAnimation *scale = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    scale.values = @[ @0.2, @1.18, @0.94, @1.0, @1.0, @(small / big) ];
    scale.keyTimes = @[ @0, @(pop * 0.55 / total), @(pop * 0.8 / total), @(pop / total), @((pop + hold) / total), @1 ];
    scale.timingFunctions = @[ [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut],
                               [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
                               [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
                               [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear],
                               [CAMediaTimingFunction functionWithControlPoints:0.55 :0 :0.35 :1] ];
    // A curve: up and over, then down into the button.
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:start];
    CGPoint ctrl = CGPointMake(start.x + (end.x - start.x) * 0.35, MIN(start.y, end.y) - 90);
    [path addQuadCurveToPoint:end controlPoint:ctrl];
    CAKeyframeAnimation *move = [CAKeyframeAnimation animationWithKeyPath:@"position"];
    move.path = path.CGPath;
    move.beginTime = pop + hold;
    move.duration = fly;
    move.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.55 :0 :0.35 :1];
    move.fillMode = kCAFillModeBoth;
    CABasicAnimation *rot = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    rot.fromValue = @(tilt);
    rot.toValue = @0;
    rot.beginTime = pop + hold;
    rot.duration = fly;
    rot.fillMode = kCAFillModeBoth;
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1;
    fade.toValue = @0;
    fade.beginTime = total - 0.08;
    fade.duration = 0.08;
    fade.fillMode = kCAFillModeForwards;
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[ scale, move, rot, fade ];
    g.duration = total;
    g.fillMode = kCAFillModeForwards;
    g.removedOnCompletion = NO;
    __weak UIView *wb = btn;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{
        [h removeFromSuperlayer];
        UIView *b = wb;
        if (!b) return;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        CAKeyframeAnimation *bump = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        bump.values = @[ @1, @1.22, @0.94, @1 ];
        bump.keyTimes = @[ @0, @0.35, @0.7, @1 ];
        bump.duration = 0.32;
        [b.layer addAnimation:bump forKey:@"cld.bump"];
    }];
    [h addAnimation:g forKey:@"cld.fly"];
    [CATransaction commit];
}

// 0.90 (owner, third time: «ТЫ НЕ ДОЛЖЕН ВТОРОЙ ЛАЙК РИСОВАТЬ, ТЫ ДОЛЖЕН АНИМИРОВАТЬ 1, КОТОРЫЙ УЖЕ ТИК ТОКОМ
// РИСУЕТСЯ»): nothing of ours is drawn any more. Whatever TikTok's digg animation adds to the view (its
// heart — views and/or layers) is MOVED into a transparent container of the digg view's own size, so its
// coordinates stay the same and TikTok's own pop / fade keeps playing inside. Only the container moves:
// after TikTok's pop it flies on a curve into the side like button, shrinking to its size, and the
// button bumps as it lands. A second burst within 0.6 s (the second tap of a double tap) is TikTok's
// duplicate heart: it is hidden, so one heart flies.
// 0.98 (owner, again: «АНИМАЦИЯ ЛАЙКА ТАК И НЕ ПОФИКШЕНА»). Why the heart vanished: 0.90–0.97 MOVED TikTok's
// heart views/layers into a container of ours. Re-parenting drops the Core Animation animations running on them,
// and TikTok's heart is invisible at rest (its model opacity/scale) — it is only seen THROUGH those animations.
// So the moment it was moved it was gone, the capture 0.28 s later was empty, and nothing flew. Now TikTok's heart
// is never moved: it plays its pop where TikTok put it, then exactly its own views/layers are drawn into a bitmap
// as they look at that instant (presentation state: the pop's scale and fade included), TikTok's heart is hidden
// for the rest of its run, and the bitmap flies into the like button.

// TikTok's heart pieces as seen now, in `view`'s space. `rects` gets each piece's on-screen frame.
static CGRect CLDHeartBounds(UIView *view, NSArray<UIView *> *views, NSArray<CALayer *> *layers) {
    CGRect hr = CGRectNull;
    for (UIView *v in views) {
        if (v.superview != view || v.hidden) continue;
        CALayer *pl = v.layer.presentationLayer ?: v.layer;
        if (pl.opacity > 0.02) hr = CGRectUnion(hr, pl.frame);
    }
    for (CALayer *l in layers) {
        if (l.superlayer != view.layer || l.hidden) continue;
        CALayer *pl = l.presentationLayer ?: l;
        if (pl.opacity > 0.02) hr = CGRectUnion(hr, pl.frame);
    }
    return hr;
}

// Only TikTok's heart, drawn into an image of `r` (view space). nil when nothing visible came out.
__attribute__((unused)) static UIImage *CLDCaptureHeart(UIView *view, NSArray<UIView *> *views, NSArray<CALayer *> *layers, CGRect r) {
    if (r.size.width < 2 || r.size.height < 2) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIGraphicsImageRenderer *rr = [[UIGraphicsImageRenderer alloc] initWithSize:r.size format:fmt];
    __block int drawnViews = 0;
    UIImage *img = [rr imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGContextRef ctx = c.CGContext;
        for (UIView *v in views) {
            if (v.superview != view || v.hidden) continue;
            CALayer *pl = v.layer.presentationLayer ?: v.layer;
            if (pl.opacity <= 0.02) continue;
            CGRect f = CGRectOffset(pl.frame, -r.origin.x, -r.origin.y);   // the pop's scale is in this frame
            CGContextSaveGState(ctx);
            CGContextSetAlpha(ctx, pl.opacity);
            if ([v drawViewHierarchyInRect:f afterScreenUpdates:NO]) drawnViews++;
            else {
                CGContextTranslateCTM(ctx, f.origin.x, f.origin.y);
                CGContextScaleCTM(ctx, f.size.width / MAX(1, v.bounds.size.width), f.size.height / MAX(1, v.bounds.size.height));
                [pl renderInContext:ctx];
            }
            CGContextRestoreGState(ctx);
        }
        for (CALayer *l in layers) {
            if (l.superlayer != view.layer || l.hidden) continue;
            CALayer *pl = l.presentationLayer ?: l;
            if (pl.opacity <= 0.02) continue;
            CGRect f = CGRectOffset(pl.frame, -r.origin.x, -r.origin.y);
            CGContextSaveGState(ctx);
            CGContextTranslateCTM(ctx, f.origin.x, f.origin.y);
            CGContextScaleCTM(ctx, f.size.width / MAX(1, l.bounds.size.width), f.size.height / MAX(1, l.bounds.size.height));
            [pl renderInContext:ctx];
            CGContextRestoreGState(ctx);
        }
    }];
    // Any ink? (a 24×24 alpha probe)
    const size_t P = 24;
    uint8_t a[24 * 24] = {0};
    CGContextRef probe = CGBitmapContextCreate(a, P, P, 8, P, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    if (!probe || !img.CGImage) { if (probe) CGContextRelease(probe); return nil; }
    CGContextDrawImage(probe, CGRectMake(0, 0, P, P), img.CGImage);
    CGContextRelease(probe);
    int ink = 0;
    for (size_t i = 0; i < P * P; i++) if (a[i] > 40) ink++;
    static int logged;
    if (logged++ < 4) CLDLog(@"like fly: capture %@ views=%lu/%d layers=%lu ink=%d", NSStringFromCGSize(r.size),
                             (unsigned long)views.count, drawnViews, (unsigned long)layers.count, ink);
    return ink >= 6 ? img : nil;
}

// TikTok may reuse its heart views: what we hid comes back once TikTok's own run is over.
static void CLDUnhideLater(NSArray<UIView *> *views, NSArray<CALayer *> *layers, NSTimeInterval after) {
    NSPointerArray *wv = [NSPointerArray weakObjectsPointerArray], *wl = [NSPointerArray weakObjectsPointerArray];
    for (UIView *v in views) [wv addPointer:(__bridge void *)v];
    for (CALayer *l in layers) [wl addPointer:(__bridge void *)l];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        for (UIView *v in wv.allObjects) v.hidden = NO;
        for (CALayer *l in wl.allObjects) l.hidden = NO;
    });
}

// 0.103 (owner, with a UI dump taken mid-flight: «всё также пропадает на время анимации сердце»). The dump showed
// TikTok's heart (TTKDiggNewView) hidden and the flying capture (UIImageView 108×108) fully transparent: the bitmap of
// TikTok's heart came out empty-looking, TikTok's own heart was already hidden — nothing on screen for the flight.
// Now nothing is captured, hidden or re-parented: TikTok's own heart pieces get ADDITIVE animations — a position
// offset along the curve to the like button and a scale-down — layered on top of TikTok's running pop / float / fade,
// which keep playing untouched. The one heart on screen is TikTok's, and it is the one that flies.
// A layer (and what is inside it) keeps exactly the look it has on screen now, and TikTok's animations on it end.
__attribute__((unused)) static void CLDFreezeLayer(CALayer *l, int depth) {
    CALayer *p = l.presentationLayer;
    if (p) {
        l.position = p.position;
        l.bounds = p.bounds;
        l.transform = p.transform;
        l.opacity = p.opacity;
        l.anchorPoint = p.anchorPoint;
    }
    [l removeAllAnimations];
    if (depth < 4) for (CALayer *s in [l.sublayers copy]) CLDFreezeLayer(s, depth + 1);
}

// 2.1.6 (owner: «лайк опять пропадает посередине анимации. он должен лететь сюда: AWEFeedVideoButton (334,447 49×48)
// axid feedLikeButton»). Why it vanished: 0.106 froze TikTok's heart by REMOVING TikTok's animations from it, and TikTok
// takes an animation that stops as its end: its completion ran right then and took its heart away, mid-flight. Now
// TikTok's heart is left completely alone (its animations run to their own end, it is only hidden): at take-off each
// piece is copied by the render server as it looks on screen (snapshotView: HDR / Metal content included, which a
// bitmap drawing missed in 0.98), and the copy flies in a view of ours above everything — nothing of TikTok's can
// remove it. It lands on the side like button's heart, shrinking to its size, and the button bumps.
static UIView *CLDLikeTargetIn(UIView *btn) {
    if (!btn) return nil;
    for (UIView *sv in btn.subviews) for (UIView *x in sv.subviews)
        if ([NSStringFromClass(x.class) isEqualToString:@"CLDLikeOverlayView"] && x.alpha > 0.01) return x;
    id icon = nil;
    @try { icon = [btn valueForKey:@"aweImageView"]; } @catch (__unused NSException *e) {}
    if ([icon isKindOfClass:UIView.class] && ((UIView *)icon).window && ((UIView *)icon).bounds.size.width >= 12) return icon;
    for (UIView *sv in btn.subviews) {
        if ([sv isKindOfClass:UIImageView.class] && !sv.hidden && sv.bounds.size.width >= 16) return sv;
        for (UIView *x in sv.subviews)
            if ([x isKindOfClass:UIImageView.class] && !x.hidden && x.alpha > 0.01 && x.bounds.size.width >= 16) return x;
    }
    return btn;
}

static void CLDFlyStock(UIView *view, CGPoint loc, NSArray<UIView *> *views, NSArray<CALayer *> *layers) {
    UIWindow *win = view.window;
    if (!win || (!views.count && !layers.count)) return;
    static int logged;
    if (logged++ < 2) {
        NSMutableArray *names = [NSMutableArray array];
        for (UIView *v in views) [names addObject:NSStringFromClass(v.class)];
        for (CALayer *l in layers) [names addObject:NSStringFromClass(l.class)];
        CLDLog(@"like fly: TikTok heart = %@", [names componentsJoinedByString:@","]);
    }
    // 2.1.25 (owner: «анимация лайка «влетает в кнопку» как у эталона 1:1»): its numbers — the heart waits 0.26 s after TikTok
    // pops it up, then flies 0.52 s (ease in and out) on a curve that bows left and up by 12 % of the screen, shrinking evenly
    // to the like icon, fading by 0.35 · t²; the button jumps to 1.22 in 0.11 s and springs back.
    const CFTimeInterval hold = 0.26, fly = 0.52;
    __weak UIView *wview = view;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(hold * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *vw = wview;
        UIWindow *w = vw.window;
        if (!vw || !w) return;
        CGRect hr = CLDHeartBounds(vw, views, layers);
        if (CGRectIsNull(hr) || hr.size.width < 4) {
            if (logged < 6) CLDLog(@"like fly: TikTok's heart already gone — it plays on");
            return;
        }
        CGRect hrW = [vw convertRect:hr toView:w];
        // The flight: a container of ours on the window, the heart's copies in it at their on-screen places.
        UIView *box = [[UIView alloc] initWithFrame:hrW];
        box.userInteractionEnabled = NO;
        box.layer.zPosition = 10000;
        NSUInteger copies = 0;
        for (UIView *v in views) {
            if (v.superview != vw || v.hidden) continue;
            CALayer *pl = v.layer.presentationLayer ?: v.layer;
            if (pl.opacity <= 0.02) continue;
            UIView *snap = [v snapshotViewAfterScreenUpdates:NO];
            if (!snap) continue;
            CGRect f = [vw convertRect:pl.frame toView:w];
            snap.frame = CGRectOffset(f, -hrW.origin.x, -hrW.origin.y);
            snap.alpha = pl.opacity;
            [box addSubview:snap];
            copies++;
        }
        if (!copies) {   // nothing could be copied: TikTok's heart plays on where it is
            if (logged < 6) CLDLog(@"like fly: no copy of TikTok's heart — it plays on");
            return;
        }
        [w addSubview:box];
        // TikTok's own heart: hidden only, its animations untouched (they end on their own and TikTok cleans up).
        for (UIView *v in views) v.hidden = YES;
        for (CALayer *l in layers) l.hidden = YES;
        CLDUnhideLater(views, layers, 1.6);
        CGPoint start = CGPointMake(CGRectGetMidX(hrW), CGRectGetMidY(hrW));
        UIView *btn = CLDLikeButtonForPoint(w, start);
        UIView *target = CLDLikeTargetIn(btn);
        CGRect tr = target ? [target convertRect:target.bounds toView:w]
                           : CGRectMake(w.bounds.size.width - 50, w.bounds.size.height * 0.55, 34, 34);
        CGPoint end = CGPointMake(CGRectGetMidX(tr), CGRectGetMidY(tr));
        CGFloat endScale = MAX(0.1, MIN(0.7, MIN(tr.size.width, tr.size.height) / MAX(1, MIN(hrW.size.width, hrW.size.height))));
        UIBezierPath *path = [UIBezierPath bezierPath];
        [path moveToPoint:start];
        [path addQuadCurveToPoint:end controlPoint:CGPointMake((start.x + end.x) / 2 - fabs(end.x - start.x) * 0.25,
                                                               MIN(start.y, end.y) - w.bounds.size.height * 0.12)];
        CAKeyframeAnimation *mv = [CAKeyframeAnimation animationWithKeyPath:@"position"];
        mv.path = path.CGPath;   // along the curve's own parameter, as the reference moves it
        CAKeyframeAnimation *sc = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        sc.values = @[ @1.0, @(endScale) ];
        sc.keyTimes = @[ @0, @1 ];
        CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        NSMutableArray *fv = [NSMutableArray array], *ft = [NSMutableArray array];
        for (int i = 0; i <= 8; i++) { double t = i / 8.0; [fv addObject:@(1 - 0.35 * t * t)]; [ft addObject:@(t)]; }
        fade.values = fv;
        fade.keyTimes = ft;
        CAAnimationGroup *g = [CAAnimationGroup animation];
        g.animations = @[ mv, sc, fade ];
        g.duration = fly;
        g.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        g.fillMode = kCAFillModeForwards;
        g.removedOnCompletion = NO;
        static int tlog;
        if (tlog++ < 3) CLDLog(@"like fly: %lu cop(ies) of TikTok's heart %@ -> %@ (%@)", (unsigned long)copies,
                               NSStringFromCGRect(hrW), NSStringFromCGRect(tr), target ? NSStringFromClass(target.class) : @"fallback");
        __weak UIView *wb = btn;
        [CATransaction begin];
        [CATransaction setCompletionBlock:^{
            [box removeFromSuperview];
            UIView *b = wb;
            if (!b) return;
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
            CAKeyframeAnimation *bump = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
            bump.values = @[ @1, @1.22, @0.93, @1.02, @1 ];
            bump.keyTimes = @[ @0, @0.31, @0.62, @0.84, @1 ];
            bump.duration = 0.35;
            [b.layer addAnimation:bump forKey:@"cld.bump"];
            // 2.1.8 (owner: «лайки не меняют цвета под акцент после анимации «летит в лайк»»): TikTok sets the liked heart
            // while ours is still flying, and the button is not laid out again after that: its colour is put in the
            // accent here and twice more while TikTok settles.
            CLDFilterLikeButton(b);
            [b setNeedsLayout];
            for (NSNumber *t in @[@0.3, @0.9]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    UIView *bb = wb;
                    if (!bb) return;
                    @try { CLDFilterLikeButton(bb); [bb setNeedsLayout]; } @catch (__unused NSException *e) {}
                });
            }
        }];
        [box.layer addAnimation:g forKey:@"cld.fly"];
        [CATransaction commit];
    });
}

%hook AWEDiggAnimationManager
+ (void)playDiggAnimationInView:(UIView *)view location:(CGPoint)loc shouldImpact:(BOOL)impact groupAnimationCompletion:(id)done {
    if ([CLDSettings.shared integerForKey:@"like.anim"] != 1 || ![view isKindOfClass:UIView.class]) {
        %orig;
        return;
    }
    // 2.1.31 (owner: «при анимации, где лайк летит в лайк, можно прям быстро тапать по экрану, и все лайки будут лететь в
    // кнопку, как в маргиТ»): every heart TikTok pops flies, as the reference's. Only TikTok's own echo of one tap — a
    // second heart at the very same spot right away — is still hidden.
    static CFTimeInterval gLastFly = 0;
    static CGPoint gLastLoc;
    CFTimeInterval now = CACurrentMediaTime();
    BOOL echo = now - gLastFly < 0.15 && hypot(loc.x - gLastLoc.x, loc.y - gLastLoc.y) < 4;
    BOOL fly = !echo;
    if (fly) { gLastFly = now; gLastLoc = loc; }
    NSArray *before = [view.subviews copy];
    NSArray *beforeL = [view.layer.sublayers copy];
    %orig;
    @try {
        NSMutableArray<UIView *> *vs = [NSMutableArray array];
        NSMutableArray<CALayer *> *ls = [NSMutableArray array];
        for (UIView *s in view.subviews) if (![before containsObject:s] && ![s.layer.name hasPrefix:@"cld."]) [vs addObject:s];
        for (CALayer *l in view.layer.sublayers) if (![beforeL containsObject:l] && !l.delegate && ![l.name hasPrefix:@"cld."]) [ls addObject:l];
        if (fly) {
            CLDFlyStock(view, loc, vs, ls);
        } else {
            // The duplicate burst of a double tap: hidden, so only one heart flies (back once TikTok is done with it).
            // `hidden`, not alpha: TikTok's own opacity animation overrides a model alpha of 0.
            for (UIView *s in vs) s.hidden = YES;
            for (CALayer *l in ls) l.hidden = YES;
            CLDUnhideLater(vs, ls, 1.6);
        }
    } @catch (__unused NSException *e) {}
}
%end

%hook TTKLikeAnimationNativeView
- (void)playLikeAnimationWithCompletion:(id)completion {
    %orig;
    // 0.88 (owner: «при полёте лайка в кнопку параллельно работает и печенье»): the cookie morph and
    // the fly-to-button heart are two choices of ONE setting (like.anim: 0 печенье, 1 летит в кнопку).
    // The morph used to run on every like regardless, so in fly mode both played — two hearts. The
    // morph now runs only in cookie mode; fly mode is handled by the digg hook below.
    if ([CLDSettings.shared integerForKey:@"like.anim"] != 0) return;
    @try { CLDPlayMorph((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
