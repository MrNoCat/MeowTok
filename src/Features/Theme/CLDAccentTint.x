// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Accent tint — TikTok's own UI follows the mod's accent.
//
// TikTok's identity is a two-colour pair: brand red (#FE2C55: like heart, double-tap
// heart, follow "+", record, badges) and brand cyan (#25F4EE / #20D5EC: secondary
// highlights). Only those two hue bands are remapped, everything neutral stays as it is:
//   red  → the accent itself            (primary)
//   cyan → the accent's neighbour hue    (+40°, secondary)
// so the app keeps a two-tone look in the accent's family instead of one flat colour.
// Each colour keeps its own brightness/alpha, so pressed/dimmed/dark variants stay distinct.
//
// Where colours come from, and where they are caught:
//   TUX colour tokens     +[UIColor tux_colorName:theme:(p3:)], hex helpers — wrapped (dynamic
//                         colours stay dynamic: the remap runs per trait collection)
//   code-built colours    +[UIColor colorWithRed:green:blue:alpha:]
//   Lottie (Swift engine) / shapes   -[CAShapeLayer setFillColor:/setStrokeColor:],
//                         -[CALayer setBackgroundColor:], colour animations in -addAnimation:forKey:
//   PNG icons             -[UIImageView setImage:] for small single-colour asset icons in a
//                         brand band (the like heart, "+" badges): shown as a TEMPLATE image
//                         with the mapped tintColor — UIKit's own tinting, crisp edges, no
//                         per-pixel recolouring (the old chroma-key gave the hearts fringes).
//                         Multi-colour artwork is never touched.
//   story ring            -[TTKAvatarRingView setBorderColors:forBorderView:] — the unviewed
//                         ring becomes an accent → neighbour-hue gradient.
// Gated by feature.accentTint (ON by default). An accent change re-resolves visible
// dynamic colours at once (trait flip); a relaunch repaints everything.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDAvatarHook.h"
#import "CLDLogger.h"

static volatile BOOL gTint = NO;
static volatile BOOL gSurf = NO;   // feature.accentSurfaces: neutral plates / chips in accent tones too
static volatile BOOL gText = NO;   // feature.accentText: dark / grey text and glyph tints in accent tones
static UIColor *CLDTextToneAny(UIColor *c);
static UIColor *gWhiteSurface;     // opaque white layer backgrounds → this (see CLDTintSurfaceCG)
static volatile CGFloat gHue1 = 0.38, gHue2 = 0.49, gSat = 0.7;   // primary / secondary hue, accent saturation
static __thread BOOL gInTint = NO;

// Neutral chrome in the accent's tones (owner 0.33: profile header, comment panel and the rest
// of the UI stayed TikTok grey). Only plates and chips, never text or white backgrounds:
//   light grey fills  F1F1F1 / F8F8F8 / EAEAEA (v .86–.985)  → pale accent tone
//   faint black chips 000000/0.03–0.12 (inactive filter pills, placeholders) → faint accent
//   dark-mode plates  v .10–.24, mostly opaque                → deep accent tone
// Pure white / black, mid greys (text, glyphs) and anything chromatic stay as they are.
// Applied to colours (UIColor factories, layer fills), never to icon images.
static void CLDRGBtoHSB(CGFloat r, CGFloat g, CGFloat b, CGFloat *h, CGFloat *s, CGFloat *v);
static BOOL CLDMapNeutral(CGFloat *r, CGFloat *g, CGFloat *b, CGFloat *a) {
    if (!gSurf || gSat == 0) return NO;
    CGFloat h, s, v;
    CLDRGBtoHSB(*r, *g, *b, &h, &s, &v);
    // TikTok's dark plates are faintly blue (#16191E, #161823 — s ≈ 0.2): neutral for us too
    // (0.57, owner: «цвета акцента на чёрной теме не работают»).
    if (s > (v <= 0.30 ? 0.30 : 0.07)) return NO;
    CGFloat ns, nv = v;
    if (v >= 0.86 && v <= 0.985 && *a > 0.3) ns = 0.08;
    else if (v <= 0.03 && *a >= 0.03 && *a <= 0.12) { ns = MIN(0.85, MAX(0.5, gSat)); nv = 0.6; *a = MIN(0.16, *a * 1.65); }
    else if (v >= 0.07 && v <= 0.30 && *a > 0.5) ns = 0.26;
    else return NO;
    UIColor *c = [UIColor colorWithHue:gHue1 saturation:ns brightness:nv alpha:1];
    CGFloat al = 1;
    [c getRed:r green:g blue:b alpha:&al];
    return YES;
}

typedef enum { CLDBandNone = 0, CLDBandRed, CLDBandCyan, CLDBandPurple } CLDBand;

static void CLDRGBtoHSB(CGFloat r, CGFloat g, CGFloat b, CGFloat *h, CGFloat *s, CGFloat *v) {
    CGFloat mx = MAX(r, MAX(g, b)), mn = MIN(r, MIN(g, b)), d = mx - mn;
    *v = mx; *s = mx > 0 ? d / mx : 0;
    if (d <= 0) { *h = 0; return; }
    CGFloat hh = mx == r ? fmod((g - b) / d, 6.0) : mx == g ? (b - r) / d + 2.0 : (r - g) / d + 4.0;
    hh /= 6.0;
    *h = hh < 0 ? hh + 1.0 : hh;
}

static CLDBand CLDBandOf(CGFloat h, CGFloat s, CGFloat v) {
    if (s >= 0.55 && v >= 0.45 && (h >= 0.935 || h <= 0.025)) return CLDBandRed;   // #FE2C55 family
    if (s >= 0.50 && v >= 0.50 && h >= 0.47 && h <= 0.55) return CLDBandCyan;       // #25F4EE / #20D5EC
    // 0.61 (owner: a blue accent, yet the dark inbox / activity stayed violet): TikTok's purple
    // (#7439F9, #7642EC, #692CF4, #6A35E5 — unread rows, filter pills, IM badges) is brand colour
    // too: it follows the accent like the red does.
    if (s >= 0.45 && v >= 0.35 && h >= 0.68 && h <= 0.80) return CLDBandPurple;
    return CLDBandNone;
}

static void CLDMapRGB(CGFloat *r, CGFloat *g, CGFloat *b, CLDBand band, CGFloat s, CGFloat v) {
    CGFloat h = band == CLDBandCyan ? gHue2 : gHue1;
    // Grey accent: grey, and a mid-dark one for the red band (follow buttons, "+" badges carry
    // white text / glyphs — a light grey made them vanish).
    CGFloat ns = gSat == 0 ? 0 : MIN(0.9, MAX(0.45, s * 0.6 + gSat * 0.4));
    CGFloat nv = gSat == 0 && band == CLDBandRed ? MIN(v, 0.42) : MAX(0.5, v);
    UIColor *c = [UIColor colorWithHue:h saturation:ns brightness:nv alpha:1];
    CGFloat a = 1;
    [c getRed:r green:g blue:b alpha:&a];
}

static UIColor *CLDTintColor(UIColor *c) {
    if (!gTint || gInTint || !c) return c;
    CGFloat r, g, b, a, h, s, v;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) return c;
    CLDRGBtoHSB(r, g, b, &h, &s, &v);
    CLDBand band = CLDBandOf(h, s, v);
    gInTint = YES;
    BOOL mapped = YES;
    if (band != CLDBandNone) CLDMapRGB(&r, &g, &b, band, s, v);
    else mapped = CLDMapNeutral(&r, &g, &b, &a);
    UIColor *out = mapped ? [UIColor colorWithRed:r green:g blue:b alpha:a] : c;
    gInTint = NO;
    return out;
}

static UIColor *CLDTintAny(UIColor *c) {
    if (!gTint || ![c isKindOfClass:UIColor.class]) return c;
    if ([NSStringFromClass(c.class) containsString:@"Dynamic"]) {
        return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
            return CLDTintColor([c resolvedColorWithTraitCollection:tc]);
        }];
    }
    return CLDTintColor(c);
}

// CGColor variant for layer setters; mapped colours are kept alive in a small cache.
static os_unfair_lock gCacheLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary<NSNumber *, UIColor *> *gCGCache;
static CGColorRef CLDTintCG(CGColorRef cg) {
    if (!gTint || gInTint || !cg) return cg;
    if (CGColorSpaceGetModel(CGColorGetColorSpace(cg)) != kCGColorSpaceModelRGB || CGColorGetNumberOfComponents(cg) < 4) return cg;
    const CGFloat *p = CGColorGetComponents(cg);
    CGFloat r = MAX(0.0, MIN(1.0, p[0])), g = MAX(0.0, MIN(1.0, p[1])), b = MAX(0.0, MIN(1.0, p[2])), a = MAX(0.0, MIN(1.0, p[3])), h, s, v;
    CLDRGBtoHSB(r, g, b, &h, &s, &v);
    CLDBand band = CLDBandOf(h, s, v);
    if (band == CLDBandNone && (!gSurf || s > (v <= 0.30 ? 0.30 : 0.07))) return cg;
    uint32_t key = ((uint32_t)lround(r * 255.0) << 24) | ((uint32_t)lround(g * 255.0) << 16) | ((uint32_t)lround(b * 255.0) << 8) | (uint32_t)lround(a * 255.0);
    os_unfair_lock_lock(&gCacheLock);
    UIColor *m = gCGCache[@(key)];
    os_unfair_lock_unlock(&gCacheLock);
    if (!m) {
        gInTint = YES;
        BOOL mapped = YES;
        if (band != CLDBandNone) CLDMapRGB(&r, &g, &b, band, s, v);
        else mapped = CLDMapNeutral(&r, &g, &b, &a);
        m = mapped ? [UIColor colorWithRed:r green:g blue:b alpha:a] : [UIColor colorWithCGColor:cg];
        gInTint = NO;
        os_unfair_lock_lock(&gCacheLock);
        if (gCGCache.count > 512) [gCGCache removeAllObjects];
        gCGCache[@(key)] = m;
        os_unfair_lock_unlock(&gCacheLock);
    }
    return (CGColorRef)CFAutorelease(CGColorRetain(m.CGColor));
}

// MARK: - images

static const void *kBandKey = &kBandKey;   // on a UIImage: @(CLDBand) of a single-colour icon

// The band a small asset icon is drawn in, when ALL its opaque pixels are in one brand
// band (sampled on a 12×12 thumbnail); CLDBandNone for photos and multi-colour art.
static CLDBand CLDIconBand(UIImage *img) {
    if (!img || img.renderingMode == UIImageRenderingModeAlwaysTemplate || img.images.count) return CLDBandNone;
    if (!img.imageAsset || img.isSymbolImage) return CLDBandNone;   // downloaded pictures have no asset
    NSNumber *cached = objc_getAssociatedObject(img, kBandKey);
    if (cached) return (CLDBand)cached.intValue;
    CLDBand band = CLDBandNone;
    CGImageRef cg = img.CGImage;
    size_t w = cg ? CGImageGetWidth(cg) : 0, hgt = cg ? CGImageGetHeight(cg) : 0;
    if (cg && w && hgt && w <= 320 && hgt <= 320) {
        enum { N = 12 };
        uint8_t px[N * N * 4] = {0};
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(px, N, N, 8, N * 4, sp, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(sp);
        if (ctx) {
            CGContextDrawImage(ctx, CGRectMake(0, 0, N, N), cg);
            CGContextRelease(ctx);
            int seen = 0, other = 0;
            for (int i = 0; i < N * N; i++) {
                CGFloat a = px[i * 4 + 3] / 255.0;
                if (a < 0.6) continue;   // edges blend with transparency
                CGFloat h, sat, v;
                CLDRGBtoHSB(MIN(px[i * 4] / 255.0 / a, 1), MIN(px[i * 4 + 1] / 255.0 / a, 1), MIN(px[i * 4 + 2] / 255.0 / a, 1), &h, &sat, &v);
                CLDBand b = CLDBandOf(h, sat, v);
                if (b == CLDBandNone || (band != CLDBandNone && b != band)) other++;
                else band = b;
                seen++;
            }
            if (!seen || other * 10 > seen) band = CLDBandNone;   // ≥90% one band = a mono icon
        }
    }
    objc_setAssociatedObject(img, kBandKey, @(band), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return band;
}

static UIColor *CLDBandColor(CLDBand band) {
    return [UIColor colorWithHue:band == CLDBandCyan ? gHue2 : gHue1 saturation:gSat == 0 ? 0 : MIN(0.9, MAX(0.55, gSat))
                      brightness:gSat == 0 && band == CLDBandRed ? 0.42 : 0.95 alpha:1];
}

// MARK: - TikTok colour factories (any signature, see CLDFontHook for the technique)

// A dark neutral background (black … #3a3a3a, opaque) → the accent's deep tone at least as
// bright as #181f18; plates a little lighter keep their steps.
static UIColor *CLDDarkSurface(UIColor *c) {
    CGFloat r, g, b, a, h, s, v;
    if (gInTint || ![c getRed:&r green:&g blue:&b alpha:&a] || a < 0.5) return c;
    CLDRGBtoHSB(r, g, b, &h, &s, &v);
    if (s > 0.30 || v > 0.30) return c;
    gInTint = YES;
    UIColor *out = [UIColor colorWithHue:gHue1 saturation:0.34 brightness:MAX(0.12, v + 0.05)   /* 2.1.4: «акценты на фонах выраженнее» */ alpha:a];
    gInTint = NO;
    return out;
}

#define CLD_TINT_MAX 16
static SEL gTintSel[CLD_TINT_MAX];
static IMP gTintImp[CLD_TINT_MAX];
static unsigned gTintCount = 0;
typedef id (*CLDRegFn)(id, SEL, long, long, long, long, long, long,
                       double, double, double, double, double, double, double, double);

static id CLDTintWrap(id self, SEL _cmd, long a, long b, long c, long d, long e, long f,
                      double d0, double d1, double d2, double d3, double d4, double d5, double d6, double d7) {
    CLDRegFn orig = NULL;
    for (unsigned i = 0; i < gTintCount; i++) if (gTintSel[i] == _cmd) { orig = (CLDRegFn)gTintImp[i]; break; }
    if (!orig) return nil;
    id res = CLDTintAny(orig(self, _cmd, a, b, c, d, e, f, d0, d1, d2, d3, d4, d5, d6, d7));
    // Dark theme (owner 0.42, photo 3 — profile on black with a green accent): TikTok's
    // background tokens (BGPrimary #121212, BGBase #000, BGLevitation #191919 …) take a deep
    // accent tone (#181f18 for green). Only the BG* tokens: the feed's video black is a plain
    // constant, never one of these, so it stays black.
    if (gSurf && gSat != 0 && [NSStringFromSelector(_cmd) containsString:@"olorName"] && [res isKindOfClass:UIColor.class]) {
        id name = (__bridge id)(void *)a;
        if ([name isKindOfClass:NSString.class] && [(NSString *)name hasPrefix:@"BG"]) {
            UIColor *base = res;
            res = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
                UIColor *r = [base resolvedColorWithTraitCollection:tc];
                return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? CLDDarkSurface(r) : r;
            }];
        }
    }
    return res;
}

static BOOL CLDForwardable(Method m) {
    char ret[64] = {0};
    method_getReturnType(m, ret, sizeof ret);
    if (ret[0] != '@') return NO;
    unsigned n = method_getNumberOfArguments(m), ints = 0, fps = 0;
    for (unsigned i = 2; i < n; i++) {
        char t[64] = {0};
        method_getArgumentType(m, i, t, sizeof t);
        const char *p = t;
        while (*p == 'r' || *p == 'n' || *p == 'N' || *p == 'o' || *p == 'O' || *p == 'R' || *p == 'V') p++;
        switch (*p) {
            case 'd': case 'f': fps++; break;
            case '@': case '#': case ':': case '*': case '^': case 'q': case 'Q': case 'l': case 'L':
            case 'i': case 'I': case 's': case 'S': case 'c': case 'C': case 'B': ints++; break;
            default: return NO;
        }
    }
    return ints <= 6 && fps <= 8;
}

static void CLDInstallColorFactories(void) {
#if defined(__arm64__)
    Class meta = object_getClass(UIColor.class);
    for (NSString *name in @[@"tux_colorName:theme:", @"tux_colorName:theme:p3:", @"colorWithHex:", @"colorWithHex:andAlpha:",
                             @"tux_experiment_acc_colorWithColorName:", @"tux_experiment_acc_dynamicColorWithColorName:"]) {
        Method m = class_getClassMethod(UIColor.class, NSSelectorFromString(name));
        if (!m || !CLDForwardable(m) || gTintCount >= CLD_TINT_MAX) continue;
        // Only methods UIColor's metaclass itself defines (categories); never a superclass's.
        unsigned cnt = 0; BOOL own = NO;
        Method *list = class_copyMethodList(meta, &cnt);
        for (unsigned i = 0; i < cnt; i++) if (list[i] == m) { own = YES; break; }
        free(list);
        if (!own) continue;
        gTintSel[gTintCount] = method_getName(m);
        gTintImp[gTintCount] = method_getImplementation(m);
        gTintCount++;
        method_setImplementation(m, (IMP)CLDTintWrap);
    }
    CLDLog(@"Accent tint: wrapped %u TikTok colour factories", gTintCount);
#endif
}

// Visible views re-resolve their dynamic colours (the wrapped TUX tokens) right away.
extern BOOL CLDSystemSheetUp(void);
static void CLDRepaintVisible(void) {
    if (CLDSystemSheetUp()) return;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (w.hidden || [w.layer.name hasPrefix:@"cld."]) continue;
            NSString *wn = NSStringFromClass(w.class);
            if ([wn containsString:@"Keyboard"] || [wn containsString:@"TextEffects"] || [wn containsString:@"StatusBar"] || [wn hasPrefix:@"CLD"]) continue;
            UIUserInterfaceStyle was = w.overrideUserInterfaceStyle;
            UIUserInterfaceStyle cur = w.traitCollection.userInterfaceStyle;
            w.overrideUserInterfaceStyle = cur == UIUserInterfaceStyleDark ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
            [w layoutIfNeeded];
            w.overrideUserInterfaceStyle = was;
        }
    }
}

// Re-sync every view's background with its CURRENT appearance (0.55, owner's photo 3 + dump:
// after leaving the app and coming back in the dark theme, half the inbox was the light accent
// surface #E8F0FF next to black rows). iOS snapshots a backgrounded app in both appearances; the
// light pass went through our white → pale-accent mapping, and views whose colour TikTok had
// set once were never re-resolved for dark. Each view with a dynamic background is resolved
// again for its own traits and goes back through the layer hook (so the mapping matches the
// theme now on screen). Also run on a theme switch and after the accent settings change, so
// they apply without a relaunch.
static BOOL CLDIsDynamicColor(UIColor *c) {
    NSString *n = NSStringFromClass(c.class);
    return [n containsString:@"Dynamic"] || [n containsString:@"Provider"];
}

static BOOL CLDCGRGBA(CGColorRef c, CGFloat out[4]);
static UIColor *CLDDarkChrome(CGColorRef color, id delegate);

static NSArray *CLDDarkGradientColors(NSArray *colors, CALayer *layer);
static BOOL CLDIsPageChrome(UIView *v);
static NSUInteger CLDResyncTree(UIView *v, int depth) {
    NSUInteger fixed = 0;
    UIColor *bg = v.backgroundColor;
    if (bg && CLDIsDynamicColor(bg)) {
        UIColor *r = [bg resolvedColorWithTraitCollection:v.traitCollection];
        CGColorRef cur = v.layer.backgroundColor ? CGColorRetain(v.layer.backgroundColor) : NULL;
        v.layer.backgroundColor = r.CGColor;   // through the hook: mapped for this appearance
        if (!cur || !CGColorEqualToColor(cur, v.layer.backgroundColor)) fixed++;
        if (cur) CGColorRelease(cur);
    }
    // A page-sized light background left from a light pass (iOS snapshots a backgrounded app in
    // both appearances; TikTok then set it as a static colour) inside a DARK view: deep accent
    // tone (or black with «Фоны под акцент» off). Only big views — pages, lists, headers.
    // Gradients (fades) set before their layer was on screen: once more, now that it can be told.
    if (v.window && v.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
        NSMutableArray<CALayer *> *gl = [NSMutableArray arrayWithObject:v.layer];   // AWEGradientView: the view's own layer
        if (v.layer.sublayers.count) [gl addObjectsFromArray:v.layer.sublayers];
        for (CALayer *l in gl) {
            if (![l isKindOfClass:CAGradientLayer.class] || [l.name hasPrefix:@"cld."]) continue;
            NSArray *cols = ((CAGradientLayer *)l).colors;
            NSArray *dark = CLDDarkGradientColors(cols, l);
            if (dark) { ((CAGradientLayer *)l).colors = dark; fixed++; }
        }
    }
    // Dark chrome painted before the hook could tell (view not in a window yet): once more.
    if (v.window && v.layer.backgroundColor && v.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
        CGFloat c[4];
        if (CLDCGRGBA(v.layer.backgroundColor, c) && ((c[3] > 0.99 && c[0] < 0.04 && c[1] < 0.04 && c[2] < 0.04) ||
                                                       (c[3] >= 0.05 && c[3] <= 0.30 && c[0] > 0.95 && c[1] > 0.95 && c[2] > 0.95))) {
            UIColor *dark = CLDDarkChrome(v.layer.backgroundColor, v);
            if (dark) { v.layer.backgroundColor = dark.CGColor; fixed++; }
        }
    }
    // NOTE: Do NOT overwrite static light/white backgrounds with dark brown when traitCollection is Dark!
    // When iOS is in Dark Mode and the user switches TikTok's in-app «Экран» (Display) to Light Mode,
    // TikTok's views keep traitCollection.userInterfaceStyle == Dark while painting light backgrounds & black text.
    // Overwriting light views with dark brown broke Settings, Inbox, and Profile in TikTok's Light Mode.
    // Reverse case (Dark -> Light theme switch): a page-sized dark accent background left behind
    // on a LIGHT chrome view makes black light-mode text unreadable. Restore a clean light tone.
    if (v.window && v.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight && v.layer.backgroundColor &&
        CLDIsPageChrome(v) &&
        v.bounds.size.width >= UIScreen.mainScreen.bounds.size.width * 0.85 && v.bounds.size.height >= 60) {
        CGColorRef cg = v.layer.backgroundColor;
        if (CGColorSpaceGetModel(CGColorGetColorSpace(cg)) == kCGColorSpaceModelRGB && CGColorGetNumberOfComponents(cg) >= 4) {
            const CGFloat *p = CGColorGetComponents(cg);
            CGFloat h, sat, val;
            CLDRGBtoHSB(p[0], p[1], p[2], &h, &sat, &val);
            if (val <= 0.25 && p[3] > 0.9) {
                UIColor *lightBg = (gSurf && gSat != 0)
                    ? [UIColor colorWithHue:gHue1 saturation:0.06 brightness:0.96 alpha:1]
                    : [UIColor colorWithRed:0.96 green:0.96 blue:0.97 alpha:1];
                v.layer.backgroundColor = lightBg.CGColor;
                fixed++;
            }
        }
    }
    if (depth > 0) for (UIView *s in v.subviews) fixed += CLDResyncTree(s, depth - 1);
    return fixed;
}

extern BOOL CLDSystemSheetUp(void);
static void CLDResyncBackgrounds(NSString *why, BOOL force) {
    if (CLDSystemSheetUp()) return;   // never walk the whole UI while Files / share is opening
    if ((!gTint && !force) || UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;
    NSUInteger fixed = 0;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (w.hidden || [NSStringFromClass(w.class) containsString:@"Keyboard"] || [NSStringFromClass(w.class) containsString:@"TextEffects"]) continue;
            @try { fixed += CLDResyncTree(w, 60); } @catch (__unused NSException *e) {}
        }
    }
    static int logged;
    if (fixed && logged++ < 6) CLDLog(@"accent: re-synced %lu backgrounds (%@)", (unsigned long)fixed, why);
}

static void CLDResyncSoon(NSString *why) {
    // Debounced: a burst of triggers (screens appearing, trait passes) gives ONE walk now-ish and
    // ONE a moment later (TikTok re-lays out its lists after the app is back).
    static BOOL pendingSoon, pendingLate;
    if (!pendingSoon) {
        pendingSoon = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            pendingSoon = NO;
            CLDResyncBackgrounds(why, NO);
        });
    }
    if (!pendingLate) {
        pendingLate = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            pendingLate = NO;
            CLDResyncBackgrounds(why, NO);
        });
    }
}

static void CLDAccentTintRefresh(void) {
    // This %ctor may run before Tweak.x registers defaults: unset means ON.
    id on = [CLDSettings.shared objectForKey:@"feature.accentTint"];
    gTint = on ? [on boolValue] : YES;
    id surf = [CLDSettings.shared objectForKey:@"feature.accentSurfaces"];
    gSurf = gTint && (surf ? [surf boolValue] : YES);
    id txt = [CLDSettings.shared objectForKey:@"feature.accentText"];
    gText = gTint && (txt ? [txt boolValue] : YES);
    CGFloat h = 0, s = 0, b = 0, a = 0;
    gInTint = YES;
    [CLDTheme.shared.accentBright getHue:&h saturation:&s brightness:&b alpha:&a];
    gInTint = NO;
    gHue1 = h;
    gHue2 = fmod(h + 40.0 / 360.0, 1.0);
    gSat = s < 0.08 ? 0 : MAX(0.5, s);   // a grey accent recolours to grey, not to its hue
    os_unfair_lock_lock(&gCacheLock);
    [gCGCache removeAllObjects];
    gWhiteSurface = nil;
    os_unfair_lock_unlock(&gCacheLock);
}

static void CLDAccentTintChanged(void) {
    CGFloat h1 = gHue1, s1 = gSat; BOOL t = gTint, sf = gSurf, tx = gText;
    CLDAccentTintRefresh();
    BOOL off = t && !gTint;
    if (fabs(h1 - gHue1) > 0.001 || fabs(s1 - gSat) > 0.001 || t != gTint || sf != gSurf || tx != gText) dispatch_async(dispatch_get_main_queue(), ^{
        CLDRepaintVisible();
        if (off) CLDResyncBackgrounds(@"tint off", YES);   // TikTok's own colours back (the hooks pass them through now)
        else CLDResyncSoon(@"settings");
    });
}

// A screen appears in the dark theme (owner 0.57, profile photo): stale light plates are fixed
// right away, scoped to the appearing VC's subtree so per-cell feed VCs never trigger 60-level full-window walks.
%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try {
        UIViewController *vc = (UIViewController *)self;
        if (!gTint || !vc.isViewLoaded || !vc.view.window) return;
        if (vc.view.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark) return;
        if (CLDSystemSheetUp() || UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;
        NSString *cls = NSStringFromClass(vc.class);
        if ([cls containsString:@"FeedCell"] || [cls containsString:@"PlayInteraction"] || [cls containsString:@"VideoPlayer"]) return;
        if (vc.parentViewController && ![vc.parentViewController isKindOfClass:UINavigationController.class] &&
            ![vc.parentViewController isKindOfClass:UITabBarController.class]) {
            CLDResyncTree(vc.view, 18);
        } else {
            CLDResyncTree(vc.view, 32);
        }
    } @catch (__unused NSException *e) {}
}
%end

// A theme switch (TikTok's own appearance setting or the system's): the same re-sync.
%hook UIWindow
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    @try {
        UIWindow *w = (UIWindow *)self;
        if (previous && previous.userInterfaceStyle != w.traitCollection.userInterfaceStyle &&
            UIApplication.sharedApplication.applicationState == UIApplicationStateActive) CLDResyncSoon(@"theme switch");
    } @catch (__unused NSException *e) {}
}
%end

%hook UIColor
+ (UIColor *)colorWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    UIColor *c = %orig;
    return CLDTintColor(c);
}
%end

// 0.69: the mod's own named layers («cld.…») and MeowTok UI views (CLD*) carry exact theme/preset
// colours (New Year ruby tiles, Nothing UI Light monochrome, swatches, avatar frames) — never remap them.
static inline BOOL CLDOwnView(UIView *v) {
    for (int i = 0; v && i < 6; i++, v = v.superview) {
        if ([v.layer.name hasPrefix:@"cld."]) return YES;
        if ([NSStringFromClass(v.class) hasPrefix:@"CLD"]) return YES;
    }
    return NO;
}
static inline BOOL CLDOwnLayer(CALayer *l) {
    if ([l.name hasPrefix:@"cld."]) return YES;
    id d = l.delegate;
    if ([d isKindOfClass:UIView.class] && CLDOwnView((UIView *)d)) return YES;
    return NO;
}

// 0.84 (owner's photo 5: a heart in a chat painted in the accent): shapes drawn inside chats, emoji
// and stickers are artwork — their colours stay. Checked only when the layer already sits in a view.
static BOOL CLDInArtworkContext(UIView *v);
static UIView *CLDHostView(CALayer *l);
static BOOL CLDShapeIsArtwork(CALayer *l) {
    UIView *h = l.superlayer ? CLDHostView(l) : nil;
    return h && CLDInArtworkContext(h);
}
%hook CAShapeLayer
- (void)setFillColor:(CGColorRef)color {
    %orig(CLDOwnLayer((CALayer *)self) || CLDShapeIsArtwork((CALayer *)self) ? color : CLDTintCG(color));
}
- (void)setStrokeColor:(CGColorRef)color {
    %orig(CLDOwnLayer((CALayer *)self) || CLDShapeIsArtwork((CALayer *)self) ? color : CLDTintCG(color));
}
%end

static id CLDTintAnimValue(id v) {
    if (!v || CFGetTypeID((__bridge CFTypeRef)v) != CGColorGetTypeID()) return v;
    return (__bridge id)CLDTintCG((__bridge CGColorRef)v);
}

static BOOL CLDIsColorKey(NSString *k) {
    return [k isEqualToString:@"fillColor"] || [k isEqualToString:@"strokeColor"] || [k isEqualToString:@"backgroundColor"];
}

// White SURFACES too (owner 0.34: profile and comment panel stayed white): only through a
// layer's background — the panels, the nav bar, the profile header — never text, icons or
// shape fills, where white is content. A barely-there accent tone, like Material's surface.
static CGColorRef CLDTintSurfaceCG(CGColorRef cg) {
    if (!gSurf || gSat == 0 || gInTint || !cg) return CLDTintCG(cg);
    if (CGColorSpaceGetModel(CGColorGetColorSpace(cg)) == kCGColorSpaceModelRGB && CGColorGetNumberOfComponents(cg) >= 4) {
        const CGFloat *p = CGColorGetComponents(cg);
        if (p[0] > 0.985 && p[1] > 0.985 && p[2] > 0.985 && p[3] > 0.999) {   // opaque white only
            os_unfair_lock_lock(&gCacheLock);
            UIColor *ws = gWhiteSurface;
            os_unfair_lock_unlock(&gCacheLock);
            if (!ws) {
                gInTint = YES;
                ws = [UIColor colorWithHue:gHue1 saturation:0.045 brightness:0.995 alpha:1];
                gInTint = NO;
                os_unfair_lock_lock(&gCacheLock);
                gWhiteSurface = ws;
                os_unfair_lock_unlock(&gCacheLock);
            }
            return (CGColorRef)CFAutorelease(CGColorRetain(ws.CGColor));
        }
    }
    return CLDTintCG(cg);
}

// White fades (0.42, owner's photos 2 and 7): the profile header's banner fades into WHITE
// through a gradient layer (an abrupt white band down to y 238 over the tinted page), the
// Activity tab strip fades its edges to white. White stops of a gradient — any alpha — take
// the page's tone, so the fade ends in the colour actually underneath.
static BOOL CLDIsPageChrome(UIView *v);
static BOOL CLDCGRGBA(CGColorRef c, CGFloat out[4]);

// The view a (sub)layer is drawn in.
static UIView *CLDHostView(CALayer *l) {
    for (int i = 0; l && i < 8; i++, l = l.superlayer)
        if ([l.delegate isKindOfClass:UIView.class]) return (UIView *)l.delegate;
    return nil;
}

// 0.59 (owner's profile photo: a black band under the banner on the dark theme): the dark twin of
// the white fades below — black stops of a gradient on a dark TikTok page take the page's deep
// accent tone, same alpha, so the fade ends in the colour actually underneath.
// Inside the profile banner (TTKProfileBackgroundView)?
static BOOL CLDInBanner(UIView *v) {
    static Class banner;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ banner = objc_getClass("_TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView"); });
    for (int i = 0; v && i < 6; i++, v = v.superview) if (banner && [v isKindOfClass:banner]) return YES;
    return NO;
}

static NSArray *CLDDarkGradientColors(NSArray *colors, CALayer *layer) {
    if (!gSurf || gSat == 0 || gInTint || ![colors isKindOfClass:NSArray.class] || !layer) return nil;
    BOOL anyBlack = NO;
    for (id c in colors) {
        CGFloat k[4];
        if (CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() && CLDCGRGBA((__bridge CGColorRef)c, k) &&
            MAX(k[0], MAX(k[1], k[2])) <= 0.14 && MAX(k[0], MAX(k[1], k[2])) - MIN(k[0], MIN(k[1], k[2])) <= 0.05 && k[3] > 0.01) { anyBlack = YES; break; }
    }
    if (!anyBlack) return nil;
    UIView *v = CLDHostView(layer);
    if (!v || v.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark || !CLDIsPageChrome(v)) return nil;
    // 0.69 (owner's profile photo + dump: the banner still ran into a BLACK band before the page):
    // the profile banner's darkening layer (TUXDarkLayerView over the banner picture) is only partly
    // opaque, so even in the page's tone the picture showed through it almost black. There the fade
    // now ends fully in the page colour — the banner melts into the profile, like on the light theme.
    CGFloat boost = 1;
    if ([NSStringFromClass(v.class) containsString:@"DarkLayer"] && CLDInBanner(v)) {
        CGFloat maxA = 0;
        for (id c in colors) {
            CGFloat k[4];
            if (CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() && CLDCGRGBA((__bridge CGColorRef)c, k)) maxA = MAX(maxA, k[3]);
        }
        if (maxA > 0.02 && maxA < 1) boost = 1 / maxA;
    }
    NSMutableArray *out = [colors mutableCopy];
    gInTint = YES;
    for (NSUInteger i = 0; i < out.count; i++) {
        CGFloat k[4];
        id c = out[i];
        if (CFGetTypeID((__bridge CFTypeRef)c) != CGColorGetTypeID() || !CLDCGRGBA((__bridge CGColorRef)c, k)) continue;
        if (MAX(k[0], MAX(k[1], k[2])) <= 0.14 && MAX(k[0], MAX(k[1], k[2])) - MIN(k[0], MIN(k[1], k[2])) <= 0.05)   // black / #121212
            out[i] = (__bridge id)[UIColor colorWithHue:gHue1 saturation:0.34 brightness:0.11 alpha:MIN(1, k[3] * boost)].CGColor;
    }
    gInTint = NO;
    return out;
}

static NSArray *CLDTintGradientColors(NSArray *colors) {
    if (!gSurf || gSat == 0 || gInTint || ![colors isKindOfClass:NSArray.class]) return colors;
    NSMutableArray *out = nil;
    for (NSUInteger i = 0; i < colors.count; i++) {
        id c = colors[i];
        if (CFGetTypeID((__bridge CFTypeRef)c) != CGColorGetTypeID()) continue;
        CGColorRef cg = (__bridge CGColorRef)c;
        if (CGColorSpaceGetModel(CGColorGetColorSpace(cg)) != kCGColorSpaceModelRGB || CGColorGetNumberOfComponents(cg) < 4) continue;
        const CGFloat *p = CGColorGetComponents(cg);
        if (!(p[0] > 0.985 && p[1] > 0.985 && p[2] > 0.985)) continue;
        if (!out) out = [colors mutableCopy];
        gInTint = YES;
        out[i] = (__bridge id)[UIColor colorWithHue:gHue1 saturation:0.045 brightness:0.995 alpha:p[3]].CGColor;
        gInTint = NO;
    }
    return out ?: colors;
}

%hook CAGradientLayer
- (void)setColors:(NSArray *)colors {
    if (CLDOwnLayer((CALayer *)self)) { %orig; return; }
    NSArray *dark = nil;
    @try { dark = CLDDarkGradientColors(colors, (CALayer *)self); } @catch (__unused NSException *e) {}
    %orig(dark ?: CLDTintGradientColors(colors));
}
%end

// RGBA of a CGColor in an RGB or grey colour space (UIColor.blackColor is grey: 2 components).
static BOOL CLDCGRGBA(CGColorRef c, CGFloat out[4]) {
    if (!c) return NO;
    CGColorSpaceModel m = CGColorSpaceGetModel(CGColorGetColorSpace(c));
    size_t n = CGColorGetNumberOfComponents(c);
    const CGFloat *p = CGColorGetComponents(c);
    if (m == kCGColorSpaceModelRGB && n >= 4) { out[0] = p[0]; out[1] = p[1]; out[2] = p[2]; out[3] = p[3]; return YES; }
    if (m == kCGColorSpaceModelMonochrome && n >= 2) { out[0] = out[1] = out[2] = p[0]; out[3] = p[1]; return YES; }
    return NO;
}

// TikTok page chrome — inbox, profile, settings, lists — and NOT the feed / video / camera /
// stories / live, whose black is the picture's frame. Decided once per view (in a window).
static const void *kChromeKey = &kChromeKey;
static BOOL CLDIsPageChrome(UIView *v) {
    NSNumber *known = objc_getAssociatedObject(v, kChromeKey);
    if (known) return known.boolValue;
    static NSArray<NSString *> *media;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        media = @[@"Feed", @"Aweme", @"Play", @"Video", @"Live", @"Camera", @"Story", @"Photo", @"Media", @"Preview",
                  @"Record", @"Studio", @"Player", @"Splash", @"Keyboard", @"CLD", @"Konata", @"Effect", @"Album"];
    });
    // 0.59 (owner's inbox photo: the story cells stayed black squares — TTKInboxSkylightStoryCell
    // has «Story» in its name): a TikTok PAGE anywhere up the chain (inbox, profile, notices,
    // settings) makes it chrome whatever the cell is called; otherwise a media name excludes it.
    static NSArray<NSString *> *pages;
    static dispatch_once_t once2;
    dispatch_once(&once2, ^{ pages = @[@"Inbox", @"Skylight", @"Profile", @"Notice", @"Notification", @"Setting", @"IMImpl", @"AWEIM"]; });
    BOOL page = NO, isMedia = NO;
    for (UIView *u = v; u && !page; u = u.superview) {
        NSString *n = NSStringFromClass(u.class);
        for (NSString *m in pages) if ([n containsString:m]) { page = YES; break; }
        if (!page && !isMedia) for (NSString *m in media) if ([n containsString:m]) { isMedia = YES; break; }
    }
    BOOL ok = page || !isMedia;
    if (v.window) objc_setAssociatedObject(v, kChromeKey, @(ok), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return ok;
}

// Dark theme, TikTok page chrome (0.58, owner: «в списке чатов фон акцента не отображается на
// тёмной теме»; «все функции акцента — и на чёрной, только тёмного оттенка»): the light theme's
// white page → pale accent has its dark twin — pure black page → the accent's deep tone, and the
// faint white chips (FFFFFF/0.13: inbox filter pills) → a faint accent. nil = leave it.
static UIColor *CLDDarkChrome(CGColorRef color, id delegate) {
    if (!gSurf || gSat == 0 || ![delegate isKindOfClass:UIView.class]) return nil;
    CGFloat c[4];
    if (!CLDCGRGBA(color, c)) return nil;
    BOOL black = c[3] > 0.99 && c[0] < 0.04 && c[1] < 0.04 && c[2] < 0.04;
    BOOL faint = c[3] >= 0.05 && c[3] <= 0.30 && c[0] > 0.95 && c[1] > 0.95 && c[2] > 0.95;
    if (!black && !faint) return nil;
    UIView *v = (UIView *)delegate;
    if (v.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark || !CLDIsPageChrome(v)) return nil;
    gInTint = YES;
    UIColor *out = black ? [UIColor colorWithHue:gHue1 saturation:0.34 brightness:0.11 alpha:1]
                         : [UIColor colorWithHue:gHue1 saturation:MIN(0.6, MAX(0.35, gSat)) brightness:0.95 alpha:MIN(0.32, c[3] * 1.5)];
    gInTint = NO;
    return out;
}

%hook CALayer
- (void)setBackgroundColor:(CGColorRef)color {
    if (CLDOwnLayer((CALayer *)self)) {
        %orig(color);
        return;
    }
    if (gSurf && color) {
        id d = ((CALayer *)self).delegate;
        CGFloat c[4];
        if (CLDCGRGBA(color, c)) {
            // Dark theme chrome: deep accent for black, faint accent for faint white chips.
            UIColor *dark = (c[0] < 0.04 || c[0] > 0.95) ? CLDDarkChrome(color, d) : nil;
            if (dark) {
                CGColorRef use = dark.CGColor;
                %orig(use);
                return;
            }
            // In the dark theme a white page never becomes the PALE accent tone (owner 0.57).
            if (c[3] > 0.999 && c[0] > 0.985 && c[1] > 0.985 && c[2] > 0.985 && [d isKindOfClass:UIView.class] &&
                ((UIView *)d).traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
                %orig(CLDTintCG(color));
                return;
            }
        }
    }
    %orig(CLDTintSurfaceCG(color));
}
// Lottie's Core Animation engine plays colours as keyframe animations.
// 2.1.1 (owner: «сердечко в чате при зажатии становится цвета акцента»): the press animation of a heart in a
// chat is such a keyframe animation — artwork, like the shape fills above, so it keeps its own colours.
- (void)addAnimation:(CAAnimation *)anim forKey:(NSString *)key {
    if (gTint && [anim isKindOfClass:CAPropertyAnimation.class] && CLDIsColorKey(((CAPropertyAnimation *)anim).keyPath) &&
        !CLDOwnLayer((CALayer *)self) && !CLDShapeIsArtwork((CALayer *)self)) {
        @try {
            CAPropertyAnimation *a = [anim copy];
            if ([a isKindOfClass:CAKeyframeAnimation.class]) {
                NSMutableArray *vals = [NSMutableArray array];
                for (id v in ((CAKeyframeAnimation *)a).values) [vals addObject:CLDTintAnimValue(v) ?: v];
                ((CAKeyframeAnimation *)a).values = vals;
            } else if ([a isKindOfClass:CABasicAnimation.class]) {
                CABasicAnimation *ba = (CABasicAnimation *)a;
                ba.fromValue = CLDTintAnimValue(ba.fromValue);
                ba.toValue = CLDTintAnimValue(ba.toValue);
                ba.byValue = CLDTintAnimValue(ba.byValue);
            }
            anim = a;
        } @catch (__unused NSException *e) {}
    }
    %orig(anim, key);
}
%end

// Emoji, reactions and stickers are artwork, not TikTok chrome: a red heart emoji or a
// heart reaction in a chat passed the "small single-colour red icon" test and turned
// accent. An image view that turns out (once on screen) to sit in such a place gets its
// original picture back and is never tinted again. A cell configured off screen is only
// known by its context on -didMoveToWindow, hence the two steps.
static const void *kOrigImgKey = &kOrigImgKey;   // the picture before we made it a template
static const void *kOrigTintKey = &kOrigTintKey; // original tintColor before we overrode it for a brand icon
static const void *kNoTintKey = &kNoTintKey;     // this view shows artwork: leave it alone

static BOOL CLDInArtworkContext(UIView *v) {
    static NSArray<NSString *> *marks;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        marks = @[@"Emoji", @"Emoticon", @"Reaction", @"Sticker", @"AWEIM", @"TTKIM", @"TikTokIMImpl", @"IESIM",
                  @"ChatRoom", @"Message"];
    });
    for (int i = 0; v && i < 14; i++, v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        for (NSString *m in marks) if ([n containsString:m]) return YES;
    }
    return NO;
}

%hook UIImageView
- (void)setImage:(UIImage *)image {
    UIImageView *iv = (UIImageView *)self;
    if (CLDOwnView(iv)) { %orig(image); return; }
    CLDBand band = gTint && !objc_getAssociatedObject(self, kNoTintKey) ? CLDIconBand(image) : CLDBandNone;
    UIImage *img = image;
    if (band != CLDBandNone && iv.window && CLDInArtworkContext(iv)) {
        objc_setAssociatedObject(self, kNoTintKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        band = CLDBandNone;
    }
    objc_setAssociatedObject(self, kOrigImgKey, band != CLDBandNone ? image : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (band != CLDBandNone) {
        if (!objc_getAssociatedObject(self, kOrigTintKey)) {
            objc_setAssociatedObject(self, kOrigTintKey, iv.tintColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        iv.tintColor = CLDBandColor(band);
        img = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    } else {
        id savedTint = objc_getAssociatedObject(self, kOrigTintKey);
        if (savedTint) {
            objc_setAssociatedObject(self, kOrigTintKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            iv.tintColor = [savedTint isKindOfClass:UIColor.class] ? savedTint : nil;
        }
    }
    %orig(img);
}
- (void)didMoveToWindow {
    %orig;
    UIImage *orig = objc_getAssociatedObject(self, kOrigImgKey);
    if (!orig || !((UIView *)self).window || !CLDInArtworkContext((UIView *)self)) return;
    objc_setAssociatedObject(self, kNoTintKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, kOrigImgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ((UIImageView *)self).image = orig;   // back through the hook, now marked: restores tintColor & leaves untouched
}
- (void)setTintColor:(UIColor *)color {
    %orig(CLDOwnView((UIView *)self) ? color : CLDTextToneAny(color));   // see «text and glyphs» below
}
%end

// Unviewed-story ring: TikTok's cyan→pink gradient becomes accent → neighbour hue.
// A grey accent: a bright white → silver ring (TikTok's watched ring is a dimmer grey).
static id CLDRingColor(id c, CGFloat hue, CGFloat t) {
    UIColor *u = gSat == 0 ? [UIColor colorWithWhite:0.97 - 0.2 * t alpha:1]
                           : [UIColor colorWithHue:hue saturation:MIN(0.85, MAX(0.5, gSat)) brightness:0.95 alpha:1];
    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID()) return (__bridge id)u.CGColor;
    return u;
}

static NSArray *CLDRemapRing(NSArray *colors) {
    // A watched story gets TikTok's grey ring: only a colourful (unwatched) ring is remapped.
    BOOL colourful = [colors isKindOfClass:NSArray.class] && colors.count >= 2;
    for (id c in colourful ? colors : @[]) {
        UIColor *u = CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() ? [UIColor colorWithCGColor:(__bridge CGColorRef)c]
                   : [c isKindOfClass:UIColor.class] ? c : nil;
        CGFloat h = 0, s = 0, v = 0, a = 0;
        if (![u getHue:&h saturation:&s brightness:&v alpha:&a] || s < 0.25 || a < 0.05) { colourful = NO; break; }
    }
    if (!gTint || !colourful) return colors;
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:colors.count];
    for (NSUInteger i = 0; i < colors.count; i++) {
        CGFloat t = (CGFloat)i / (colors.count - 1);
        [out addObject:CLDRingColor(colors[i], fmod(gHue1 + t * 40.0 / 360.0, 1.0), t)];
    }
    return out;
}

%hook TTKAvatarRingView
- (void)setBorderColors:(NSArray *)colors forBorderView:(id)view {
    @try { CLDRingNoteOriginal(view, colors); } @catch (__unused NSException *e) {}
    NSArray *use = colors;
    @try { use = CLDRemapRing(colors); } @catch (__unused NSException *e) {}
    %orig(use, view);
    @try { CLDRingNoteColors(view, use); } @catch (__unused NSException *e) {}   // ring in the avatar shape
}
%end

// The feed side bar's ring gets its colours straight from TTKStoryBorderView, not through
// the ring view above.
%hook TTKStoryGradientBorderView
- (void)setColors:(NSArray *)colors {
    @try { CLDRingNoteOriginal((UIView *)self, colors); } @catch (__unused NSException *e) {}
    NSArray *use = colors;
    @try { use = CLDRemapRing(colors); } @catch (__unused NSException *e) {}
    %orig(use);
}
%end

// The profile header (owner 0.35, profile photo): the band under the banner around the name
// stayed near-white (#fdfafe vs the page's tinted #f7efff) — TikTok lays a white blur veil
// (UIVisualEffectView, bg white) over its background view, and a blur is no colour our layer
// hook can change. With «Фон и плашки под акцент» the veil becomes the page's own pale tone.
static const void *kProfileVeilKey = &kProfileVeilKey;
static void CLDHideVeil(UIVisualEffectView *fx) {
    if (fx.effect) fx.effect = nil;
    fx.alpha = 0;
    fx.hidden = YES;
}

// 0.83 (owner's profile photo: «чёрная фигня плавно переходит в баннер, а должна быть цвета
// профиля»): the banner's darkening fade (TUXDarkLayerView, a gradient layer) gets its colours before
// it is on screen, so the dark-theme fix in -setColors: (which needs the window's trait) never saw it
// and it stayed BLACK. Each layout of the banner now gives that fade the page's own colour (the first
// opaque background under the banner), stop by stop with TikTok's alphas — strongest stop fully opaque.
UIColor *CLDBannerPageColor(UIView *banner);   // CLDM3Hook.x: the page colour read from the screen under the banner
static void CLDBannerFadeToPage(UIView *banner) {
    // 2.1.47: the colour the page really shows under the banner (read from the screen) when it is known: the first opaque
    // view above the banner is often a black container, and TikTok's fade went to that black
    UIColor *page = CLDBannerPageColor(banner);
    BOOL seen = page != nil;
    for (UIView *a = banner.superview; a && !page; a = a.superview) {
        UIColor *bg = a.backgroundColor;
        if (bg && CGColorGetAlpha(bg.CGColor) > 0.99) page = [bg resolvedColorWithTraitCollection:a.traitCollection];
    }
    // 0.84 (owner: «так и не пофиксил, что в профиле на чёрной теме градиент к баннеру не под цвет
    // акцента»): the first opaque ancestor is often TikTok's plain black — the page the user SEES is
    // our deep accent surface painted on a sibling. In the dark theme the fade takes that surface
    // tone (the same one big black pages get), and it is put back after TikTok's -updateLayer.
    BOOL dark = banner.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    if (!seen && dark && gTint && gSurf && gSat != 0) {
        CGFloat h0 = 0, s0 = 0, v0 = 0, a0 = 1;
        if (!page || ([page getHue:&h0 saturation:&s0 brightness:&v0 alpha:&a0] && v0 < 0.2 && s0 < 0.3))
            page = CLDDarkSurface([UIColor colorWithRed:0 green:0 blue:0 alpha:1]);
    } else if (!seen && !dark && gTint && gSurf && gSat != 0) {
        CGFloat h0 = 0, s0 = 0, v0 = 0, a0 = 1;
        if (!page || ([page getHue:&h0 saturation:&s0 brightness:&v0 alpha:&a0] && v0 > 0.96 && s0 < 0.03)) {
            gInTint = YES;
            page = [UIColor colorWithHue:gHue1 saturation:0.045 brightness:0.995 alpha:1];
            gInTint = NO;
        }
    }
    if (!page) return;
    CGFloat pr = 0, pg = 0, pb = 0, pa = 1;
    if (![page getRed:&pr green:&pg blue:&pb alpha:&pa]) return;
    NSMutableArray<UIView *> *fades = [NSMutableArray array];
    NSMutableArray<UIView *> *lvl = [NSMutableArray arrayWithArray:banner.subviews];
    for (int d = 0; d < 3 && lvl.count; d++) {
        NSMutableArray *nx = [NSMutableArray array];
        for (UIView *x in lvl) { if ([NSStringFromClass(x.class) containsString:@"DarkLayer"]) [fades addObject:x]; else [nx addObjectsFromArray:x.subviews]; }
        lvl = nx;
    }
    for (UIView *v in fades) {
        if (![NSStringFromClass(v.class) containsString:@"DarkLayer"] || ![v.layer isKindOfClass:CAGradientLayer.class]) continue;
        CAGradientLayer *g = (CAGradientLayer *)v.layer;
        NSArray *cols = g.colors;
        if (cols.count < 2) continue;
        CGFloat maxA = 0;
        NSMutableArray<NSNumber *> *alphas = [NSMutableArray array];
        for (id c in cols) {
            CGFloat a = CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() ? CGColorGetAlpha((__bridge CGColorRef)c) : 0;
            [alphas addObject:@(a)];
            maxA = MAX(maxA, a);
        }
        if (maxA < 0.02) continue;
        NSMutableArray *out = [NSMutableArray array];
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        for (NSNumber *a in alphas) {
            CGFloat comps[4] = { pr, pg, pb, MIN(1, a.doubleValue / maxA) };
            CGColorRef cg = CGColorCreate(sp, comps);
            [out addObject:(__bridge_transfer id)cg];
        }
        CGColorSpaceRelease(sp);
        // Already ours: nothing to do (layout runs often).
        BOOL same = YES;
        for (NSUInteger i = 0; i < out.count && same; i++) {
            CFTypeRef raw = (__bridge CFTypeRef)cols[i];
            same = (CFGetTypeID(raw) == CGColorGetTypeID()) && CGColorEqualToColor((CGColorRef)raw, (__bridge CGColorRef)out[i]);
        }
        if (same) continue;
        gInTint = YES;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        g.colors = out;
        [CATransaction commit];
        gInTint = NO;
    }
    // 2.1.7 (owner: «так и не пофикшен градиент перехода к баннеру, под цвет акцента»): in 47.8 the banner's fade
    // into the page is not only the dark band. Its dim layer (TTKProfileBackgroundView.dimGradientLayer) and any other
    // gradient drawn over the picture fade into TikTok's own black / white. Every such gradient whose most opaque end is
    // the bottom one (the edge that meets the page) takes the page colour too, its transparency steps kept. Masks
    // (layers with no superlayer) and top bands (most opaque at the top: status bar readability) are left alone.
    NSMutableArray<CALayer *> *todo = [NSMutableArray arrayWithObject:banner.layer];
    NSMutableArray<CAGradientLayer *> *grads = [NSMutableArray array];
    for (NSUInteger i = 0; i < todo.count && i < 200; i++) {
        CALayer *l = todo[i];
        if (l != banner.layer && [l isKindOfClass:CAGradientLayer.class] && l.superlayer && !CLDOwnLayer(l)) [grads addObject:(CAGradientLayer *)l];
        if (l.sublayers.count && todo.count < 200) [todo addObjectsFromArray:l.sublayers];
    }
    for (CAGradientLayer *g in grads) {
        if ([NSStringFromClass(g.delegate.class) containsString:@"DarkLayer"]) continue;   // done above
        NSArray *cols = g.colors;
        if (cols.count < 2 || fabs(g.endPoint.y - g.startPoint.y) < 0.3) continue;
        NSMutableArray<NSNumber *> *alphas = [NSMutableArray array];
        CGFloat maxA = 0;
        for (id c in cols) {
            CGFloat a = CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() ? CGColorGetAlpha((__bridge CGColorRef)c) : 0;
            [alphas addObject:@(a)];
            maxA = MAX(maxA, a);
        }
        if (maxA < 0.02) continue;
        BOOL down = g.endPoint.y > g.startPoint.y;
        CGFloat bottomA = down ? alphas.lastObject.doubleValue : alphas.firstObject.doubleValue;
        CGFloat topA = down ? alphas.firstObject.doubleValue : alphas.lastObject.doubleValue;
        if (bottomA < topA + 0.05 || bottomA < maxA * 0.6) continue;
        NSMutableArray *out = [NSMutableArray array];
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        for (NSNumber *a in alphas) {
            CGFloat comps[4] = { pr, pg, pb, a.doubleValue };
            CGColorRef cg = CGColorCreate(sp, comps);
            [out addObject:(__bridge_transfer id)cg];
        }
        CGColorSpaceRelease(sp);
        BOOL same = YES;
        for (NSUInteger i = 0; i < out.count && same; i++) {
            CFTypeRef raw = (__bridge CFTypeRef)cols[i];
            same = (CFGetTypeID(raw) == CGColorGetTypeID()) && CGColorEqualToColor((CGColorRef)raw, (__bridge CGColorRef)out[i]);
        }
        if (same) continue;
        gInTint = YES;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        g.colors = out;
        [CATransaction commit];
        gInTint = NO;
        static int logged; if (logged++ < 3) CLDLog(@"banner: page fade recoloured (%lu stops)", (unsigned long)out.count);
    }
}

%hook _TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView
- (void)layoutSubviews {
    %orig;
    @try { CLDBannerFadeToPage((UIView *)self); } @catch (__unused NSException *e) {}
    if (!gSurf || gSat == 0) return;
    @try {
        // 0.42 (owner's photo + dump, still #fbf8ff over a #f1e8fd page): TikTok gives the veil
        // its blur back after our layout pass (the dump showed effect nil, the screen a white
        // haze). The veil is now marked and kept out entirely — see UIVisualEffectView below.
        for (UIView *v in ((UIView *)self).subviews) {
            if (![v isKindOfClass:UIVisualEffectView.class]) continue;
            objc_setAssociatedObject(v, kProfileVeilKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDHideVeil((UIVisualEffectView *)v);
        }
    } @catch (__unused NSException *e) {}
}
%end

%hook _TtC12TUXSwiftBase16TUXDarkLayerView
- (void)updateLayer {
    %orig;
    @try {
        UIView *v = (UIView *)self;
        for (UIView *a = v.superview; a && a.superview != a; a = a.superview) {
            if ([NSStringFromClass(a.class) containsString:@"ProfileBackgroundView"]) { CLDBannerFadeToPage(a); break; }
            if (a == v.window) break;
        }
    } @catch (__unused NSException *e) {}
}
%end

%hook UIVisualEffectView
- (void)setEffect:(UIVisualEffect *)effect {
    %orig(gSurf && gSat != 0 && objc_getAssociatedObject(self, kProfileVeilKey) ? nil : effect);
}
- (void)setAlpha:(CGFloat)alpha {
    %orig(gSurf && gSat != 0 && objc_getAssociatedObject(self, kProfileVeilKey) ? 0 : alpha);
}
- (void)setHidden:(BOOL)hidden {
    %orig(gSurf && gSat != 0 && objc_getAssociatedObject(self, kProfileVeilKey) ? YES : hidden);
}
%end

#pragma mark - text and glyphs (feature.accentText)

// Owner 0.38: «the whole interface» in the accent's tones, not only plates. Text and template
// glyphs that are dark or grey (no colour of their own) take the accent's hue: near-black →
// a deep accent (still dark, readable), mid greys → a muted accent at the same brightness.
// White text (video captions) and anything coloured is left alone. Only labels, buttons'
// titles and image-view tints — never backgrounds (the feed's black stays black).
static UIColor *CLDTextTone(UIColor *c) {
    if (!gText || gSat == 0 || gInTint || ![c isKindOfClass:UIColor.class]) return c;
    CGFloat r, g, b, a, h, s, v;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) return c;   // pattern colours (our gradients) stay
    CLDRGBtoHSB(r, g, b, &h, &s, &v);
    if (s > 0.12 || a < 0.05) return c;
    gInTint = YES;
    UIColor *out = c;
    if (v <= 0.24) out = [UIColor colorWithHue:gHue1 saturation:MIN(0.6, MAX(0.35, gSat * 0.7)) brightness:MAX(v, 0.17) alpha:a];
    else if (v >= 0.33 && v <= 0.78) out = [UIColor colorWithHue:gHue1 saturation:0.22 brightness:v alpha:a];
    gInTint = NO;
    return out;
}

static UIColor *CLDTextToneAny(UIColor *c) {
    if (!gText || ![c isKindOfClass:UIColor.class]) return c;
    // These setters also run in UIKit's document/share-service host. Preserve
    // system semantic colours instead of introducing provider blocks into XPC
    // or wrapping the same colour again when UIKit updates its traits.
    // TikTok-specific dynamic tokens are still tinted by CLDTintAny above.
    if ([NSStringFromClass(c.class) containsString:@"Dynamic"]) return c;
    return CLDTextTone(c);
}

static NSAttributedString *CLDTextToneAttributed(NSAttributedString *s) {
    if (!gText || ![s isKindOfClass:NSAttributedString.class] || !s.length) return s;
    __block NSMutableAttributedString *m = nil;
    [s enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0, s.length) options:0
               usingBlock:^(id value, NSRange range, __unused BOOL *stop) {
        if (![value isKindOfClass:UIColor.class]) return;
        UIColor *mapped = CLDTextToneAny(value);
        if (mapped == value) return;
        if (!m) m = [s mutableCopy];
        [m addAttribute:NSForegroundColorAttributeName value:mapped range:range];
    }];
    return m ?: s;
}

%hook UILabel
- (void)setTextColor:(UIColor *)color {
    %orig(CLDOwnView((UIView *)self) ? color : CLDTextToneAny(color));
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(CLDOwnView((UIView *)self) ? text : CLDTextToneAttributed(text));
}
%end

%hook UIButton
- (void)setTitleColor:(UIColor *)color forState:(UIControlState)state {
    %orig(CLDOwnView((UIView *)self) ? color : CLDTextToneAny(color), state);
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    gCGCache = [NSMutableDictionary dictionary];
    CLDAccentTintRefresh();
    CLDInstallColorFactories();
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDAccentTintChanged(); }];
    // 0.84: the live accent (adaptive interface / mood) moved — TikTok's colours set from now on
    // take its hue (cheap: caches only; no repaint of the whole UI twice a second).
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDAdaptiveDidChangeNotification" object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDAccentTintRefresh(); }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDResyncSoon(@"back in the app"); }];
}

