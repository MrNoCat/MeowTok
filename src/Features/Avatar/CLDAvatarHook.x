// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Avatar shapes — a device-local look: EVERY avatar the app shows (yours and
// everyone else's) is masked into the chosen shape (circle / squircle / cookie /
// hexagon / rounded square) with an optional stroke (avatar.border, colour
// avatar.borderColor, black by default). Nothing is sent anywhere.
//
// Gated by feature.avatarShape. Hooked avatar classes are always avatars; a bare
// UIImageView counts as one when its loaded URL is on TikTok's avatar CDN
// ("-avt-" buckets). The mask goes on the image view itself,
// plus any same-size ancestor up to the host, and their cornerRadius is zeroed
// (restored on removal) — an inner circular clip would otherwise hide the shape.
//
// Surfaces (class-dump 47.5.0):
//   TTKAvatarAvatarView              props.uid      — unified avatar: profile, lists, inbox
//   TTKCommentAvatarView             URL            — comments
//   AWEPlayInteractionUserAvatarView model.author   — feed side bar
//   AWEProfileShareAvatarHeaderView  user           — profile share / edit header
//   GBLSocialAvatarView              URL            — social / suggested cards
//   AWEIMAvatarView                  model uid      — DMs
//   TTKAvatar (NSObject)             avatarImageView — inbox / chat list, story items
//
// VERIFY ON DEVICE: the URL fallback assumes TikTok's ".../<hash>~tplv-…" avatar
// URLs; a story ring or border drawn on the image layer itself gets clipped
// to the shape too.
#import "CLDRate.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDShapes.h"
#import "CLDRegistry.h"
#import "CLDAvatarHook.h"
#import "CLDTheme.h"
#import "CLDFrameAssets.h"
#import "CLDBadgeView.h"
NSDictionary *CLDSocialMe(NSString *uid);

static BOOL      gEnabled = NO;
static NSInteger gShape   = 0;              // 0 circle, 1 squircle, 2 cookie, 3 hexagon, 4 rounded
static BOOL      gBorder  = YES;
static BOOL      gBanners = NO;             // avatar.banners: profile banners get the shape too
static UIColor  *gBorderColor;
static BOOL      gSpin    = NO;             // avatar.spin: the shape (mask, ring, border) turns
static double    gSpinSecs = 8;             // avatar.spinSpeed: seconds per turn
static const void *kBorderKey = &kBorderKey; // our stroke CAShapeLayer, on the picture only
static const void *kMaskKey   = &kMaskKey;   // our CAShapeLayer, per view
static const void *kRadiusKey = &kRadiusKey; // the view's cornerRadius before we zeroed it

// «Вращение формы» (owner 0.42): only the shape turns — our mask, ring and border layers —
// never the picture. Circle has nothing to show turning.
static void CLDSpinOn(CALayer *l, CALayer *base) {
    [CLDShapes spinLayer:l seconds:gSpinSecs on:gSpin && gEnabled && gShape != 0 base:base];
}
static void CLDSpin(CALayer *l) { CLDSpinOn(l, nil); }
// The avatar's shape path; a smaller one while it spins, so no corner is cut (0.46).
static UIBezierPath *CLDAvatarPath(CGRect r) {
    return gSpin && gEnabled && gShape != 0 ? [CLDShapes spinPathForShape:gShape inRect:r] : [CLDShapes avatarPathForShape:gShape inRect:r];
}
static const void *kRetryKey  = &kRetryKey;  // late-image retries used on this host
// Every view we masked or stroked (weak). A settings change re-shapes them directly:
// views off screen (other tabs, reusable cells) get no layout pass until they are
// resized, so a relayout alone left the old shape there until a relaunch.
static NSHashTable<UIView *> *gTouched;

static void CLDTouch(UIView *v) {
    if (!NSThread.isMainThread) return;
    if (!gTouched) gTouched = [NSHashTable weakObjectsHashTable];
    [gTouched addObject:v];
}

static id CLDKV(id obj, NSString *key) {
    if (!obj) return nil;
    return CLDSafeKV(obj, key);
}

// The avatar picture: the host itself when it is an image view, else the LARGEST image
// view inside it — the first one found is often the small verified / live / badge icon.
static UIImageView *CLDFindImageView(UIView *v, int depth) {
    if ([v isKindOfClass:UIImageView.class]) return (UIImageView *)v;
    UIImageView *best = nil;
    CGFloat bestArea = 0;
    NSMutableArray<UIView *> *level = [v.subviews mutableCopy];
    for (int d = 0; d < depth && level.count; d++) {
        NSMutableArray<UIView *> *next = [NSMutableArray array];
        for (UIView *s in level) {
            if (s.hidden) continue;
            CGFloat area = s.bounds.size.width * s.bounds.size.height;
            if ([s isKindOfClass:UIImageView.class] && area > bestArea) { best = (UIImageView *)s; bestArea = area; }
            [next addObjectsFromArray:s.subviews];
        }
        level = next;
    }
    return best;
}

static BOOL CLDActive(void) { return gEnabled && (gShape != 0 || gBorder); }

// Inside a profile banner? Its picture sits on the avatar CDN too, so the URL check alone
// shaped it (class-dump 47.5.0: TikTokProfilePlatformImpl.TTKProfileBackgroundView).
static BOOL CLDInBanner(UIView *v) {
    static Class banner, video;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        banner = objc_getClass("_TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView");
        video = objc_getClass("_TtC21TikTokUserProfileImpl43TTKProfileBackgroundVideoPreviewContentView");
    });
    for (int i = 0; v && i < 10; i++, v = v.superview)
        if ((banner && [v isKindOfClass:banner]) || (video && [v isKindOfClass:video])) return YES;
    return NO;
}

// 1 an avatar picture (TikTok avatar CDN), 0 something else, -1 not loaded yet.
static int CLDURLIsAvatar(UIImageView *iv) {
    if (![iv respondsToSelector:sel_registerName("bd_imageURL")]) return 0;
    NSURL *url = CLDImageURLOf(iv);   // 2.1.38: never retains what is not a live object
    if (!url) return -1;
    NSString *path = ((NSURL *)url).path.lowercaseString;
    return [path containsString:@"-avt-"] || [path containsString:@"/avatar"];
}

static void CLDSetBorder(UIView *v, BOOL on) {
    CAShapeLayer *line = objc_getAssociatedObject(v, kBorderKey);
    if (on && (v.bounds.size.width > 220 || v.bounds.size.height > 220)) on = NO;   // stray layout pass
    if (!on || !gBorder) { [line removeFromSuperlayer]; objc_setAssociatedObject(v, kBorderKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    if (!line) {
        line = [CAShapeLayer layer];
        line.name = @"cld.border";
        line.fillColor = UIColor.clearColor.CGColor;
        objc_setAssociatedObject(v, kBorderKey, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (line.superlayer != v.layer) [v.layer addSublayer:line];
    CLDTouch(v);
    CGRect b = v.bounds;
    CGFloat w = MAX(1.0, MIN(3.0, b.size.width * 0.035));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    line.frame = b;
    line.path = CLDAvatarPath(b).CGPath;
    line.lineWidth = w * 2;   // the mask hides the outer half of the stroke
    line.strokeColor = (gBorderColor ?: UIColor.blackColor).CGColor;
    line.zPosition = 1000;
    [CATransaction commit];
    CLDSpin(line);
}

static void CLDSetMask(UIView *v, BOOL on) {
    CAShapeLayer *mask = objc_getAssociatedObject(v, kMaskKey);
    if (!on) {
        if (!mask) return;
        // 2.1.43: the record goes first, so the guard in -[CALayer setMask:] lets our own removal through
        objc_setAssociatedObject(v, kMaskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (v.layer.mask == mask) v.layer.mask = nil;
        NSNumber *r = objc_getAssociatedObject(v, kRadiusKey);
        if (r) { v.layer.cornerRadius = r.doubleValue; v.layer.masksToBounds = r.doubleValue > 0; }
        objc_setAssociatedObject(v, kRadiusKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    CGRect b = v.bounds;
    if (b.size.width < 4 || b.size.height < 4) return;
    if (!mask) {
        mask = [CAShapeLayer layer];
        mask.name = @"cld.mask";
        objc_setAssociatedObject(v, kMaskKey, mask, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kRadiusKey, @(v.layer.cornerRadius), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDTouch(v);
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    mask.frame = b;
    mask.path = CLDAvatarPath(b).CGPath;
    // TikTok re-applies its round clip on later layouts; with masksToBounds off that
    // corner radius no longer clips, so the shape stays visible (a squircle inside a
    // circle clip would still look round).
    // 2.1.7 (owner: «при выходе из историй аватарка на пол секунды становится квадратной»): the radius itself stays.
    // TikTok's story transitions read the avatar's cornerRadius for the shape the flying picture lands in; at 0 it
    // landed square. Without masksToBounds the radius clips nothing, so our mask alone still gives the shape. A layer
    // with its own border keeps the old behaviour (a round border would show inside a shape bigger than the circle).
    if (v.layer.borderWidth > 0) v.layer.cornerRadius = 0;
    v.layer.masksToBounds = NO;
    v.layer.mask = mask;
    [CATransaction commit];
    CLDSpinOn(mask, v.layer);   // a mask runs on the masked layer's clock
}

// For a wrapper that also holds other things (the profile "+" story button, a live
// badge): only switch its round clip off instead of masking it, so those stay whole.
static const void *kClipKey = &kClipKey;   // the wrapper's masksToBounds before we turned it off
static void CLDSetUnclip(UIView *v, BOOL on) {
    NSNumber *was = objc_getAssociatedObject(v, kClipKey);
    if (on) {
        if (!was) objc_setAssociatedObject(v, kClipKey, @(v.layer.masksToBounds), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        v.layer.masksToBounds = NO;
    } else if (was) {
        v.layer.masksToBounds = was.boolValue;
        objc_setAssociatedObject(v, kClipKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// A corner badge / online dot: a small view (named *Badge* / *Online* / *Active*, or a small
// saturated round view) that sits near the avatar's edge, so a shape mask on an ancestor cuts it.
static BOOL CLDIsCornerBadge(UIView *v) {
    CGSize s = v.bounds.size;
    if (s.width < 6 || s.width > 24 || fabs(s.width - s.height) > 3 || v.hidden || v.alpha < 0.05) return NO;
    NSString *n = NSStringFromClass(v.class);
    if ([n containsString:@"Badge"] || [n containsString:@"Online"] || [n containsString:@"Active"] || [n containsString:@"Dot"] ||
        [n containsString:@"Mark"] || [n containsString:@"Tag"]) return YES;
    CGFloat h = 0, sat = 0, b = 0, a = 0;
    UIColor *c = v.backgroundColor;
    if (!c && [v.layer isKindOfClass:CAShapeLayer.class]) {
        CGColorRef fc = ((CAShapeLayer *)v.layer).fillColor;
        if (fc) c = [UIColor colorWithCGColor:fc];
    }
    return [c getHue:&h saturation:&sat brightness:&b alpha:&a] && a > 0.6 && sat > 0.3 && b > 0.4;
}

// Does `v` show anything besides `child` (the branch that leads to the picture)?
static BOOL CLDHasOtherContent(UIView *v, UIView *child) {
    for (UIView *s in v.subviews)
        if (s != child && !s.hidden && s.alpha > 0.01 && s.bounds.size.width > 1 && ![s.layer.name isEqualToString:@"cld.frame"]) return YES;
    return NO;
}

// 0.56 (owner: «при форме аватара обрезается точка статуса онлайн»): the online dot / verified
// badge is a sibling of the picture and loads after the shape mask is applied, so a masked
// ancestor clips it. Any corner badge that sticks out of a masked ancestor frees that ancestor's
// clip (its pictures keep their own shape). Runs on every avatar layout.
// A visible corner badge anywhere inside `v` (a wrapper holding one is never shape-masked).
static BOOL CLDHasBadgeIn(UIView *v, int depth) {
    for (UIView *s in v.subviews) {
        if (CLDIsCornerBadge(s)) return YES;
        if (depth > 0 && !s.hidden && CLDHasBadgeIn(s, depth - 1)) return YES;
    }
    return NO;
}

// 0.58 (owner's inbox dump: the dot TTKAvatarCommonBadgeView sits INSIDE the 56 pt wrapper, at
// its corner — 0.56 only freed it when it stuck out of the rectangle, but the shape cuts the
// corner even inside it). A badge's ancestors lose OUR shape mask (cld.mask) whatever the
// geometry — the picture's own view keeps its shape — and round clips it sticks out of open.
static void CLDFreeBadgeUp(UIView *badge) {
    if (!badge.superview) return;
    int i = 0;
    for (UIView *up = badge.superview; up && i < 4; up = up.superview, i++) {
        if ([up isKindOfClass:UIImageView.class]) continue;
        if ([up.layer.mask.name isEqualToString:@"cld.mask"]) {
            CLDSetMask(up, NO);
            CLDSetUnclip(up, YES);
            continue;
        }
        CGRect r = [badge convertRect:badge.bounds toView:up];
        BOOL clips = up.layer.masksToBounds || up.clipsToBounds;
        if (clips && !CGRectContainsRect(up.bounds, r)) {
            CGFloat radius = up.layer.cornerRadius;
            up.clipsToBounds = NO; up.layer.masksToBounds = NO;
            for (UIView *sv in up.subviews)
                if ([sv isKindOfClass:UIImageView.class] && sv != badge) { sv.layer.cornerRadius = radius > 0 ? radius : sv.bounds.size.width / 2; sv.layer.masksToBounds = YES; }
        }
        if (up.bounds.size.width > 120) break;   // past the avatar block
    }
}

static void CLDFreeAvatarBadges(UIView *root, int depth) {
    for (UIView *v in root.subviews) {
        if (CLDIsCornerBadge(v)) { CLDFreeBadgeUp(v); continue; }
        if (depth > 0) CLDFreeAvatarBadges(v, depth - 1);
    }
}

// host: the hooked view. inner: where the picture is (nil → search). uid: the
// user the host shows, when the class knows it (nil → match by image URL).
// host: a view known to show an avatar. byURL: only the picture's URL says it is one.

#pragma mark - Avatar frames («Рамки аватаров», avatar.frame, 0.60)

// One universal overlay for every avatar the mod already recognises (the same entry point as the
// shapes — CLDShapeAvatarEx — so profile, feed, comments, chats, lists, stories, reposts all get
// it with no per-screen code). Only the decorative picture is drawn (backdrop / ring cut out
// offline, CLDFrameAssets.h); each asset knows where the AVATAR circle sits in its own pixels, so
// the picture is scaled by the avatar's radius and centred on it — any size, any shape (the
// shapes are inscribed in the same square). It lives in the nearest ancestor that does NOT clip,
// above the avatar's whole block: shape masks, round clips and story rings never cut it, and the
// online dot / badges stay under it untouched. One overlay per avatar picture, never two.
static NSInteger gFrame = 0;                   // avatar.frame: 0 off, 1… = cld_frames[n-1], 101… badge frames
static BOOL gSocialFrames = NO;                // 0.84: anyone on the badges server wears a frame
static const void *kDecoKey = &kDecoKey;       // on the avatar picture: its overlay
static const void *kWantDecoKey = &kWantDecoKey; // on the avatar picture: it had a frame and only left the window (0.74)
static NSHashTable *gDecos;                    // every overlay alive (weak), for the sweep

// 0.64 (owner: «рамки иногда берут форму аватара»): a plain UIView drawing through its layer, NOT a
// UIImageView — the avatar search (largest image view in the block) and every UIImageView hook
// (shape mask, accent tint, share-sheet avatars) no longer see it.
@interface CLDFrameDeco : UIView
@property (nonatomic, weak) UIView *picture;
@property (nonatomic) NSInteger kind;
@property (nonatomic) BOOL covered;              // 0.71: last occlusion answer (see CLDDecoAlpha)
@property (nonatomic) CFTimeInterval coveredAt;  // when it was asked
@property (nonatomic, weak) UIView *cover;       // 0.75: a bar of the screen above the avatar (see CLDLayoutDeco)
@end
@implementation CLDFrameDeco
@end

// 0.84 (owner: «рамки за бейдж — каждый бейдж своя рамка»): kinds 101… are BADGE frames — a ring in
// the badge's own gradient around the avatar with the badge's emblem at the bottom. Kind 100 + i is
// the i-th catalog badge; only someone holding that badge can wear it.
static const CGFloat kBadgeFrameSide = 240, kBadgeFrameR = 86;   // the picture, and the avatar circle in it
static NSString *CLDBadgeFrameBID(NSInteger kind) {
    NSArray *ids = CLDRegistry.shared.catalogIDs;
    return kind > 100 && kind - 101 < (NSInteger)ids.count ? ids[(NSUInteger)(kind - 101)] : nil;
}
NSInteger CLDBadgeFrameKind(NSString *bid) {
    NSUInteger i = [CLDRegistry.shared.catalogIDs indexOfObject:bid ?: @""];
    return i == NSNotFound ? 0 : 101 + (NSInteger)i;
}
// 2.1.4 (owner: «ПОЛНОСТЬЮ удали все существующие рамки и обводку; рамки выдаются только через бота и админ-панель;
// пока одна рамка (фото 8): лучи — подстраивается под форму аватара и вращается вместе с ней»). Kind 200 = «Лучи»,
// the only frame left; the picture frames (1…) and badge rings (101…) are no longer worn.
static const NSInteger kRaysKind = 200;
static const CGFloat kRaysSide = 360, kRaysR = 90;   // the picture, and the avatar circle in it
static BOOL CLDFrameKindValid(NSInteger k) { return k == kRaysKind; }

// 0.100 (owner: «перепиши рамки за бейджи — они круглые в отличие от обычных, у них должна быть своя логика;
// чтобы не пропадали от каждого действия; в профиле перекрывает плюсик»). A badge frame is no longer an overlay
// picture floating above the screen (the picture frames' machinery: screen-root host, display link, occlusion
// tests — any of which hid it on a scroll / sheet / tab switch, and it stuck out over the «+»). It is a ring
// INSIDE the avatar's own edge, drawn by layers on the avatar picture itself: it moves, fades and is clipped
// exactly with the picture, nothing else is ever tested, and the «+» / online dot (siblings above the
// picture) stay on top. It follows the avatar's shape (circle, squircle, …).
static UIImage *CLDBadgeEmblemImage(NSInteger kind) {
    static NSMutableDictionary<NSNumber *, UIImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    UIImage *hit = cache[@(kind)];
    if (hit) return hit;
    CLDBadgeDef *d = [CLDRegistry.shared badgeForID:CLDBadgeFrameBID(kind)];
    if (!d) return nil;
    UIColor *c1 = [CLDTheme colorFromHex:d.c1], *c2 = [CLDTheme colorFromHex:d.c2];
    const CGFloat S = 60, er = 26;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = 3;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef cx = rc.CGContext;
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)@[(id)c1.CGColor, (id)c2.CGColor], NULL);
        CGPoint ec = CGPointMake(S / 2, S / 2);
        UIBezierPath *disc = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(ec.x - er, ec.y - er, er * 2, er * 2)];
        CGContextSaveGState(cx);
        [disc addClip];
        CGContextDrawLinearGradient(cx, g, CGPointMake(ec.x - er, ec.y - er), CGPointMake(ec.x + er, ec.y + er), 0);
        CGContextRestoreGState(cx);
        [[UIColor colorWithWhite:1 alpha:0.9] setStroke];
        disc.lineWidth = 3;
        [disc stroke];
        UIImage *sym = [CLDBadgeSymbol(d, 30) imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        if (sym) {
            CGSize ss = sym.size;
            CGFloat k = MIN(30 / MAX(ss.width, 1), 30 / MAX(ss.height, 1));
            CGSize ds = CGSizeMake(ss.width * k, ss.height * k);
            [sym drawInRect:CGRectMake(ec.x - ds.width / 2, ec.y - ds.height / 2, ds.width, ds.height)];
        }
        CGGradientRelease(g);
        CGColorSpaceRelease(sp);
    }];
    if (img) cache[@(kind)] = img;
    return img;
}

// The ring's geometry for an avatar of bounds `b` (shared by the live layers and the menu preview).
static CGFloat CLDBadgeRingWidth(CGRect b) { return MAX(2.0, MIN(b.size.width, b.size.height) * 0.075); }
static CGRect CLDBadgeEmblemRect(CGRect b) {
    CGFloat D = MIN(b.size.width, b.size.height), es = MIN(30, D * 0.30);
    return CGRectMake(CGRectGetMidX(b) - es / 2, CGRectGetMaxY(b) - es - D * 0.015, es, es);
}

// Menu preview: the ring and emblem over a plain avatar disc.
UIImage *CLDBadgeFrameImage(NSInteger kind) {
    static NSMutableDictionary<NSNumber *, UIImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    UIImage *hit = cache[@(kind)];
    if (hit) return hit;
    CLDBadgeDef *d = [CLDRegistry.shared badgeForID:CLDBadgeFrameBID(kind)];
    if (!d) return nil;
    UIColor *c1 = [CLDTheme colorFromHex:d.c1], *c2 = [CLDTheme colorFromHex:d.c2];
    const CGFloat S = 120;
    CGRect b = CGRectMake(0, 0, S, S);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = 3;
    UIImage *emblem = CLDBadgeEmblemImage(kind);
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:b.size format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef cx = rc.CGContext;
        CGFloat bw = CLDBadgeRingWidth(b);
        [[UIColor colorWithWhite:0.5 alpha:0.35] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:b] fill];
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)@[(id)c1.CGColor, (id)c2.CGColor], NULL);
        UIBezierPath *band = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(b, bw / 2, bw / 2)];
        CGContextSaveGState(cx);
        CGContextAddPath(cx, band.CGPath);
        CGContextSetLineWidth(cx, bw);
        CGContextReplacePathWithStrokedPath(cx);
        CGContextClip(cx);
        CGContextDrawLinearGradient(cx, g, CGPointZero, CGPointMake(S, S), 0);
        CGContextRestoreGState(cx);
        UIBezierPath *line = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(b, bw + 0.8, bw + 0.8)];
        line.lineWidth = 1.4;
        [[UIColor colorWithWhite:1 alpha:0.55] setStroke];
        [line stroke];
        if (emblem) [emblem drawInRect:CLDBadgeEmblemRect(b)];
        CGGradientRelease(g);
        CGColorSpaceRelease(sp);
    }];
    if (img) cache[@(kind)] = img;
    return img;
}

@interface CLDBadgeRing : CALayer
@property (nonatomic) NSInteger kind;
@property (nonatomic) CGRect laidOut;
@property (nonatomic) NSInteger shapeSig;
@property (nonatomic, strong) CAGradientLayer *grad;
@property (nonatomic, strong) CAShapeLayer *band, *line;
@property (nonatomic, strong) CALayer *emblem;
@end
@implementation CLDBadgeRing
@end
static const void *kBRingKey = &kBRingKey;   // on the avatar picture: its badge ring
static NSHashTable *gBRings;                  // every ring alive (weak), for a settings change

static void CLDSetBadgeRing(UIView *pic, NSInteger kind) {
    CLDBadgeRing *r = objc_getAssociatedObject(pic, kBRingKey);
    CGRect b = pic.bounds;
    BOOL on = kind > 100 && CLDBadgeFrameBID(kind) && b.size.width >= 18 && b.size.width <= 260 && fabs(b.size.width - b.size.height) < 3;
    if (!on) {
        if (r) { [r removeFromSuperlayer]; objc_setAssociatedObject(pic, kBRingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!r) {
        r = [CLDBadgeRing layer];
        r.name = @"cld.bring";
        r.grad = [CAGradientLayer layer];
        r.grad.startPoint = CGPointMake(0, 0);
        r.grad.endPoint = CGPointMake(1, 1);
        r.band = [CAShapeLayer layer];
        r.band.fillColor = UIColor.clearColor.CGColor;
        r.band.strokeColor = UIColor.blackColor.CGColor;
        r.grad.mask = r.band;
        r.line = [CAShapeLayer layer];
        r.line.fillColor = UIColor.clearColor.CGColor;
        r.line.strokeColor = [UIColor colorWithWhite:1 alpha:0.55].CGColor;
        r.emblem = [CALayer layer];
        r.emblem.contentsGravity = kCAGravityResizeAspect;
        [r addSublayer:r.grad];
        [r addSublayer:r.line];
        [r addSublayer:r.emblem];
        objc_setAssociatedObject(pic, kBRingKey, r, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gBRings) gBRings = [NSHashTable weakObjectsHashTable];
        [gBRings addObject:r];
    }
    // Above whatever TikTok draws in the picture (zPosition), under our outline (1000).
    if (r.superlayer != pic.layer) [pic.layer addSublayer:r];
    r.zPosition = 900;
    if (r.kind != kind) {
        CLDBadgeDef *d = [CLDRegistry.shared badgeForID:CLDBadgeFrameBID(kind)];
        r.grad.colors = @[(id)[CLDTheme colorFromHex:d.c1].CGColor, (id)[CLDTheme colorFromHex:d.c2].CGColor];
        UIImage *e = CLDBadgeEmblemImage(kind);
        r.emblem.contents = (__bridge id)e.CGImage;
        r.emblem.contentsScale = e.scale ?: 3;
        r.kind = kind;
    }
    NSInteger sig = (gEnabled ? 1 : 0) | (gShape << 1) | ((gSpin ? 1 : 0) << 8);
    if (!CGRectEqualToRect(r.laidOut, b) || r.shapeSig != sig) {
        CGFloat bw = CLDBadgeRingWidth(b);
        CGRect L = CGRectMake(0, 0, b.size.width, b.size.height);
        NSInteger shape = gEnabled ? gShape : 0;
        UIBezierPath *(^path)(CGRect) = ^UIBezierPath *(CGRect rr) {
            return shape ? CLDAvatarPath(rr) : [UIBezierPath bezierPathWithOvalInRect:rr];
        };
        r.frame = b;
        r.grad.frame = r.bounds;
        r.band.frame = r.bounds;
        r.band.path = path(CGRectInset(L, bw / 2, bw / 2)).CGPath;
        r.band.lineWidth = bw;
        r.line.frame = r.bounds;
        r.line.path = path(CGRectInset(L, bw + 0.6, bw + 0.6)).CGPath;
        r.line.lineWidth = MAX(0.6, b.size.width * 0.011);
        r.emblem.hidden = b.size.width < 34;   // a tiny avatar (lists, the tab bar): ring only
        r.emblem.frame = CLDBadgeEmblemRect(L);
        r.laidOut = b;
        r.shapeSig = sig;
    }
    [CATransaction commit];
}

// «Лучи», drawn once: a warm glow, ~34 golden rays of uneven length out of the avatar's edge, a bright white rim and
// a few sparks — transparent inside the avatar (the hole itself follows the avatar's shape: CLDRaysLayout).
static UIImage *CLDRaysImage(void) {
    static UIImage *img;
    if (img) return img;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = 2;
    const CGFloat S = kRaysSide, R = kRaysR, c = S / 2;
    img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef cx = rc.CGContext;
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        // glow
        CGFloat gc[] = { 1.0, 0.86, 0.52, 0.75,   1.0, 0.80, 0.40, 0.0 };
        CGFloat gl[] = { 0, 1 };
        CGGradientRef g = CGGradientCreateWithColorComponents(sp, gc, gl, 2);
        CGContextDrawRadialGradient(cx, g, CGPointMake(c, c), R * 0.96, CGPointMake(c, c), R * 1.62, 0);
        CGGradientRelease(g);
        // rays
        __block uint32_t seed = 0x5EED1234;
        CGFloat (^rnd)(void) = ^CGFloat { seed = seed * 1664525u + 1013904223u; return (seed >> 8) / (CGFloat)(1 << 24); };
        CGContextSaveGState(cx);
        CGContextSetShadowWithColor(cx, CGSizeZero, 6, [UIColor colorWithRed:1 green:0.85 blue:0.45 alpha:0.9].CGColor);
        const int n = 34;
        for (int i = 0; i < n; i++) {
            CGFloat a = (CGFloat)i / n * 2 * M_PI + rnd() * 0.08;
            CGFloat len = R * (1.38 + rnd() * 0.42), w = 0.045 + rnd() * 0.035;
            CGPoint p0 = CGPointMake(c + cos(a - w) * R * 0.98, c + sin(a - w) * R * 0.98);
            CGPoint p1 = CGPointMake(c + cos(a + w) * R * 0.98, c + sin(a + w) * R * 0.98);
            CGPoint tip = CGPointMake(c + cos(a) * len, c + sin(a) * len);
            CGContextBeginPath(cx);
            CGContextMoveToPoint(cx, p0.x, p0.y);
            CGContextAddLineToPoint(cx, tip.x, tip.y);
            CGContextAddLineToPoint(cx, p1.x, p1.y);
            CGContextClosePath(cx);
            CGContextSaveGState(cx);
            CGContextClip(cx);
            CGFloat rc2[] = { 1.0, 0.97, 0.85, 0.95,   1.0, 0.82, 0.38, 0.0 };
            CGGradientRef rg = CGGradientCreateWithColorComponents(sp, rc2, gl, 2);
            CGContextDrawLinearGradient(cx, rg, CGPointMake(c + cos(a) * R, c + sin(a) * R), tip, 0);
            CGGradientRelease(rg);
            CGContextRestoreGState(cx);
        }
        CGContextRestoreGState(cx);
        // white rim
        CGContextSaveGState(cx);
        CGContextSetShadowWithColor(cx, CGSizeZero, 8, [UIColor colorWithWhite:1 alpha:0.95].CGColor);
        CGContextSetStrokeColorWithColor(cx, [UIColor colorWithWhite:1 alpha:0.95].CGColor);
        CGContextSetLineWidth(cx, 3.2);
        CGContextStrokeEllipseInRect(cx, CGRectMake(c - R * 1.0, c - R * 1.0, R * 2.0, R * 2.0));
        CGContextRestoreGState(cx);
        // sparks
        for (int i = 0; i < 16; i++) {
            CGFloat a = rnd() * 2 * M_PI, d = R * (1.35 + rnd() * 0.55), rr = 1.2 + rnd() * 1.8;
            CGContextSetFillColorWithColor(cx, [UIColor colorWithRed:1 green:0.9 blue:0.6 alpha:0.6 + rnd() * 0.4].CGColor);
            CGContextFillEllipseInRect(cx, CGRectMake(c + cos(a) * d - rr, c + sin(a) * d - rr, rr * 2, rr * 2));
        }
        CGColorSpaceRelease(sp);
    }];
    return img;
}

static UIImage *CLDFrameImage(NSInteger kind) {
    if (kind == kRaysKind) return CLDRaysImage();
    if (kind > 100) return CLDBadgeFrameImage(kind);
    static UIImage *cache[8];
    if (kind < 1 || kind > CLD_FRAME_COUNT || kind > 8) return nil;
    if (!cache[kind - 1]) {
        const CLDFrameAsset *a = &cld_frames[kind - 1];
        cache[kind - 1] = [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)a->png length:a->len freeWhenDone:NO]];
    }
    return cache[kind - 1];
}

@interface CLDAvatarWeakBox : NSObject
@property (nonatomic, weak) id obj;
@end
@implementation CLDAvatarWeakBox
@end

static BOOL CLDClips(UIView *v) { return v.clipsToBounds || v.layer.masksToBounds || v.layer.mask != nil; }

// 0.63 (owner's photos: «рамки слишком огромные»): the decoration is drawn at 60 % of the asset's own
// fit, shrunk towards the avatar's TOP edge — the hands / paws stay on the rim, much less sticks out.
// 0.69 (owner: «в некоторых местах рамки мельче»): the same 60 % everywhere, never shrunk further.
static const CGFloat kDecoScale = 0.60;

// 0.75 (owner: «рамки часто отстают от аватарок»): where the picture really is on screen. With no
// animation between it and the host, the model rect — written before the frame is committed
// (the run-loop observer in CLDDecoClockStart), so the overlay and the list move in the same frame.
// While something between them animates (a cell sliding in, a panel easing), the model already
// holds the END of the move: the on-screen (presentation) position is followed instead.
// 2.1.47 (owner: «мод нагревает телефон»): the frames' display link ran at up to 120 Hz for as long as any framed
// avatar existed, so the screen never dropped to the video's rate. Now it sleeps once nothing has moved for half a
// second, and the run-loop observer (any touch, scroll, layout or new animation) wakes it.
static BOOL gDecoMoved;
static CGRect CLDPicRect(UIView *pic, UIView *host) {
    BOOL animating = NO;
    for (UIView *v = pic; v && v != host; v = v.superview) if (v.layer.animationKeys.count) { animating = YES; break; }
    if (animating) gDecoMoved = YES;
    if (animating) {
        CALayer *pl = pic.layer.presentationLayer, *hl = host.layer.presentationLayer;
        if (pl && hl) {
            CGRect r = [pl convertRect:pl.bounds toLayer:hl];
            if (!CGRectIsNull(r) && isfinite(r.origin.x) && isfinite(r.origin.y)) return r;
        }
    }
    return [pic convertRect:pic.bounds toView:host];
}

// Where the decoration goes, in `host` coordinates.
static CGRect CLDDecoRectFor(CGRect pr, NSInteger kind, CGFloat scale) {
    if (kind == kRaysKind) {   // centred on the avatar, its circle = the avatar's
        CGFloat k = (pr.size.width / 2.0) / kRaysR;
        return CGRectMake(CGRectGetMidX(pr) - kRaysSide / 2 * k, CGRectGetMidY(pr) - kRaysSide / 2 * k, kRaysSide * k, kRaysSide * k);
    }
    if (kind > 100) {   // a badge frame: drawn around the avatar at its own size
        CGFloat k = (pr.size.width / 2.0) / kBadgeFrameR;
        return CGRectMake(CGRectGetMidX(pr) - kBadgeFrameSide / 2 * k, CGRectGetMidY(pr) - kBadgeFrameSide / 2 * k, kBadgeFrameSide * k, kBadgeFrameSide * k);
    }
    if (kind < 1 || kind > CLD_FRAME_COUNT) return CGRectZero;
    const CLDFrameAsset *a = &cld_frames[kind - 1];
    CGFloat k = (pr.size.width / 2.0) / a->r;
    CGRect f = CGRectMake(CGRectGetMidX(pr) - a->cx * k, CGRectGetMidY(pr) - a->cy * k, a->w * k, a->h * k);
    CGPoint p = CGPointMake(CGRectGetMidX(pr), CGRectGetMinY(pr));   // scale about the top-centre of the avatar
    return CGRectMake(p.x + (f.origin.x - p.x) * scale, p.y + (f.origin.y - p.y) * scale,
                      f.size.width * scale, f.size.height * scale);
}
static CGRect CLDDecoRect(UIView *pic, UIView *host, NSInteger kind) {
    return CLDDecoRectFor([pic convertRect:pic.bounds toView:host], kind, kDecoScale);
}

// Would `host` itself or anything above it cut a rectangle (host coordinates)?
static BOOL CLDCutsRect(UIView *host, CGRect f) {
    for (UIView *a = host; a && ![a isKindOfClass:UIWindow.class]; a = a.superview) {
        if (!CLDClips(a)) continue;
        CGRect r = [host convertRect:f toView:a];
        if (!CGRectContainsRect(CGRectInset(a.bounds, -1, -1), r)) return YES;
    }
    return NO;
}

static UIViewController *CLDOwningVC(UIView *v) {
    for (UIResponder *r = v.nextResponder; r; r = r.nextResponder)
        if ([r isKindOfClass:UIViewController.class]) return (UIViewController *)r;
    return nil;
}

// The pre-0.69 parent (first ancestor clearly bigger than the picture that does not clip, or its
// list): only for an avatar no screen (view controller) owns.
static UIView *CLDDecoHostNear(UIView *pic) {
    CGFloat w = pic.bounds.size.width;
    int i = 0;
    for (UIView *up = pic.superview; up && i < 10; up = up.superview, i++) {
        if ([up isKindOfClass:UIWindow.class]) return nil;
        if ([up isKindOfClass:UIScrollView.class]) return up;
        if (!CLDClips(up) && up.bounds.size.width >= w * 1.25 && up.bounds.size.height >= w * 0.9) return up;
    }
    return nil;
}

// 0.69 (owner: «у людей без баннера обрезается рамка», «интерфейс их не перекрывает — пусть они поверх
// него будут»): the overlay lives in the ROOT VIEW of the screen that shows the avatar, on top of all
// of it — no cell, list, header or note bubble clips or covers it any more. A child screen whose view
// would still cut it hands it to its parent; never past a navigation / tab container (those hold the
// bars). It follows the avatar while any list in between scrolls (setContentOffset hook below).
// 0.70 (owner: «в профиле без баннера обрезание осталось»): not the FIRST screen view that doesn't
// cut it — a child screen inside a list (the profile header) still sat under the screen's own top
// bar and iOS's scroll-edge fade, which hid the top of the frame. Now the TOPMOST screen view below
// the navigation / tab containers, so nothing of that screen is drawn over it.
// 0.73 (owner's share-sheet photo: «рамки обрезаются»): every screen view up the chain is a
// candidate; the TOPMOST one that does not cut the frame wins. When all of them cut it (a list in a
// container added by hand, no screen of its own), the nearest ancestor above that does not.
static UIView *CLDDecoHost(UIView *pic, NSInteger kind) {
    NSMutableArray<UIView *> *cands = [NSMutableArray array];
    UIViewController *vc = CLDOwningVC(pic);
    for (int i = 0; vc && i < 8; i++, vc = vc.parentViewController) {
        if ([vc isKindOfClass:UINavigationController.class] || [vc isKindOfClass:UITabBarController.class]) break;
        UIView *h = vc.isViewLoaded ? vc.view : nil;
        if (!h || h.window != pic.window || ![pic isDescendantOfView:h]) break;
        if ([h isKindOfClass:UIScrollView.class]) continue;   // a list screen's own view scrolls: its parent
        [cands addObject:h];
    }
    for (UIView *h in cands.reverseObjectEnumerator)
        if (!CLDCutsRect(h, CLDDecoRect(pic, h, kind))) return h;
    UIView *base = cands.lastObject ?: CLDDecoHostNear(pic);
    for (UIView *a = base.superview; a && ![a isKindOfClass:UIWindow.class]; a = a.superview) {
        if ([a isKindOfClass:UIScrollView.class] || [NSStringFromClass(a.class) hasPrefix:@"UITransition"]) continue;
        if (!CLDCutsRect(a, CLDDecoRect(pic, a, kind))) return a;
    }
    return base;
}

// 0.70 (owner: «рамки перекрывают «мысли» в профиле»): the thought / note bubble over an avatar
// (TTKThoughtBubbleBackgroundView in the profile, the notes over the inbox's story avatars) stays on
// top — its shape is cut out of the frame. Found once per placement near the avatar.
static BOOL CLDIsNoteBubble(UIView *v) {
    NSString *n = NSStringFromClass(v.class);
    return [n containsString:@"ThoughtBubble"] || [n containsString:@"NoteBubble"] || [n containsString:@"StoryNote"] ||
           [n containsString:@"ThoughtContent"] || [n containsString:@"ThoughtEntrance"];
}
static UIView *CLDFindNoteBubble(UIView *root, int depth) {
    for (UIView *s in root.subviews) {
        if (s.hidden || s.alpha < 0.05 || [s isKindOfClass:CLDFrameDeco.class]) continue;
        if (CLDIsNoteBubble(s)) return s;
        if (depth > 0) { UIView *f = CLDFindNoteBubble(s, depth - 1); if (f) return f; }
    }
    return nil;
}
static UIView *CLDNoteBubbleNear(UIView *pic) {
    // 0.71 (owner: «сделай, чтобы рамки снова перекрывали «мысли», только нормально»): the frame is
    // whole again, drawn over the bubble — no hole cut out of it.
    if (YES) return nil;
    UIView *up = pic.superview;
    for (int i = 0; up && i < 4; i++, up = up.superview) {
        UIView *b = CLDFindNoteBubble(up, 3);
        if (b) return b;
        if (up.bounds.size.width > pic.bounds.size.width * 3) break;   // past the avatar's block
    }
    return nil;
}
static const void *kNoteKey = &kNoteKey;   // on a deco: the note bubble it leaves visible (weak box)

// 0.73 (owner: «скрытие мыслей не работает»): the bubbles are not only the profile's
// TTKThoughtBubbleBackgroundView — the inbox's notes over story avatars are TTKStoryNoteBubbleView,
// the «add a thought» entry ThoughtEntranceTriggerView (TikTokSocialImplSwift)… Every avatar's
// layout looks around it and hides any such bubble while avatar.hideThoughts is on.
static NSHashTable<UIView *> *gHiddenNotes;
static void CLDHideNotesIn(UIView *root, int depth, BOOL hide) {
    for (UIView *s in root.subviews) {
        if (CLDIsNoteBubble(s)) {
            if (hide && !s.hidden) {
                if (!gHiddenNotes) gHiddenNotes = [NSHashTable weakObjectsHashTable];
                [gHiddenNotes addObject:s];
                s.hidden = YES;
            }
            continue;
        }
        if (depth > 0) CLDHideNotesIn(s, depth - 1, hide);
    }
}
static void CLDHideNotesNear(UIView *pic) {
    if (![CLDSettings.shared boolForKey:@"avatar.hideThoughts"]) return;
    UIView *up = pic.superview;
    for (int i = 0; up && i < 4; i++, up = up.superview) {
        CLDHideNotesIn(up, 3, YES);
        if (up.bounds.size.width > pic.bounds.size.width * 3) break;   // past the avatar's block
    }
}
void CLDShowHiddenNotes(void) {   // the switch went off: TikTok's bubbles back
    for (UIView *v in gHiddenNotes.allObjects) v.hidden = NO;
    [gHiddenNotes removeAllObjects];
}

// Shown only while the picture really is: hidden / faded anywhere between it and the host hides it,
// and so does a picture scrolled (or clipped) out of a list or container between them.
static CGFloat CLDDecoAlpha(UIView *pic, UIView *host, CLDFrameDeco *d) {
    CGFloat a = 1;
    CGPoint c = CGPointMake(CGRectGetMidX(pic.bounds), CGRectGetMidY(pic.bounds));
    for (UIView *v = pic; v && v != host; v = v.superview) {
        if (v.hidden) return 0;
        a *= v.alpha;
        if (v != pic && CLDClips(v) && ![v.layer.mask.name isEqualToString:@"cld.mask"] &&
            !CGRectContainsPoint(v.bounds, [pic convertPoint:c toView:v])) return 0;
    }
    // Under the status bar / a screen's top bar area of the host: gone with the avatar.
    CGPoint ch = [pic convertPoint:c toView:host];
    if (ch.y < host.safeAreaInsets.top) return 0;
    // 0.70 (owner: «когда печатаешь комментарий, рамки под плашкой комментов не скрываются»): the
    // avatar is under something else of the screen — the comment field, a panel, a bar: what a touch
    // at the avatar's centre would reach is neither inside its list nor around it → hidden.
    // 0.71 optimisation: the hit test runs at most every 0.12 s per overlay (a scroll frame reuses it).
    CFTimeInterval now = CACurrentMediaTime();
    if (!d || now - d.coveredAt > 0.12) {
        UIView *container = pic.superview;
        for (UIView *v = pic.superview; v && v != host; v = v.superview) if ([v isKindOfClass:UIScrollView.class]) { container = v; break; }
        UIView *hit = [host hitTest:ch withEvent:nil];
        BOOL covered = hit && container && ![hit isDescendantOfView:container] && ![container isDescendantOfView:hit];
        // 2.1.10 (owner: «частая пропажа рамки аватара»): TikTok's profile header hands touches in its empty parts to
        // the grid under it (its own -hitTest:), so the grid «covered» the avatar and the frame went. Only something
        // that is really drawn over the avatar counts: on the way from the hit view up to the host, a view with an
        // opaque fill or a blur that contains the avatar's centre.
        if (covered) {
            BOOL drawn = NO;
            for (UIView *v = hit; v && v != host && !drawn; v = v.superview) {
                if ([pic isDescendantOfView:v]) break;   // an ancestor of the avatar itself is not over it
                CGFloat a = v.backgroundColor ? CGColorGetAlpha(v.backgroundColor.CGColor) : 0;
                BOOL fill = (a >= 0.5 && v.alpha >= 0.5) || [v isKindOfClass:UIVisualEffectView.class];
                if (fill && CGRectContainsPoint(v.bounds, [host convertPoint:ch toView:v])) drawn = YES;
            }
            covered = drawn;
        }
        if (d) { d.covered = covered; d.coveredAt = now; }
        // 0.75 (owner: «в профиле, когда аватарка уходит вниз при свайпе вверх, рамку ещё чуть-чуть видно»):
        // what is drawn at the TOP of the frame — a bar of the screen (the profile's top bar, the
        // comment panel's header) that is not the avatar's list — is remembered; CLDLayoutDeco cuts
        // the frame along its lower edge once the avatar slides under it.
        if (d && !CGRectIsEmpty(d.frame)) {
            CGPoint tp = CGPointMake(CGRectGetMidX(d.frame), CGRectGetMinY(d.frame) + 2);
            UIView *top = CGRectContainsPoint(host.bounds, tp) ? [host hitTest:tp withEvent:nil] : nil;
            if (top && container && ![top isDescendantOfView:container] && ![container isDescendantOfView:top]) {
                UIView *bar = top;
                while (bar.superview && bar.superview != host && ![container isDescendantOfView:bar.superview]) bar = bar.superview;
                if (![pic isDescendantOfView:bar] && bar.bounds.size.width >= pic.bounds.size.width * 2) d.cover = bar;
            }
        }
        if (covered) return 0;
    } else if (d.covered) return 0;
    return a;
}

static void CLDDropDeco(CLDFrameDeco *d) {
    UIView *pic = d.picture;
    if (pic && objc_getAssociatedObject(pic, kDecoKey) == d) objc_setAssociatedObject(pic, kDecoKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [d removeFromSuperview];
    [gDecos removeObject:d];
}

// The rays fill the overlay; the avatar itself shows through a hole of ITS shape (the user's own shaped avatar:
// that shape; anyone else: a circle), and with «Вращение формы» the rays turn with it. A story ring stays visible
// through the rays' soft inner edge (they are 90 % opaque).
static void CLDRaysLayout(CLDFrameDeco *d, UIView *pic, CGSize size) {
    CALayer *rays = nil;
    for (CALayer *l in d.layer.sublayers) if ([l.name isEqualToString:@"cld.rays"]) { rays = l; break; }
    if (!rays) return;
    CGRect b = CGRectMake(0, 0, size.width, size.height);
    BOOL shaped = pic.layer.mask != nil && gShape != 0;
    NSInteger sig = ((NSInteger)lround(size.width) << 8) | (shaped ? gShape : 0) | ((gSpin && shaped) ? 64 : 0);
    if ([[rays valueForKey:@"cldSig"] integerValue] == sig && sig) return;
    [rays setValue:@(sig) forKey:@"cldSig"];
    rays.frame = b;
    rays.opacity = 0.9;
    CGFloat k = size.width / kRaysSide, r = kRaysR * k;
    CGRect hole = CGRectMake(size.width / 2 - r, size.height / 2 - r, r * 2, r * 2);
    UIBezierPath *p = [UIBezierPath bezierPathWithRect:CGRectInset(b, -2, -2)];
    [p appendPath:shaped ? CLDAvatarPath(hole) : [UIBezierPath bezierPathWithOvalInRect:hole]];
    p.usesEvenOddFillRule = YES;
    CAShapeLayer *m = [rays.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)rays.mask : [CAShapeLayer layer];
    m.frame = b;
    m.fillRule = kCAFillRuleEvenOdd;
    m.path = p.CGPath;
    rays.mask = m;
    [CLDShapes spinLayer:rays seconds:gSpinSecs on:gSpin && shaped];
}

static void CLDLayoutDeco(CLDFrameDeco *d) {
    UIView *pic = d.picture, *host = d.superview;
    if (!pic || !host || !pic.window || pic.window != host.window || ![pic isDescendantOfView:host] || !CLDFrameKindValid(d.kind)) { CLDDropDeco(d); return; }
    CGRect pr = CLDPicRect(pic, host);
    // 0.84 (owner's photo 7: a frame across the whole screen): an avatar blown up by a transition
    // (opening a story / the avatar viewer) is no avatar any more — the frame hides until it is back.
    if (pr.size.width > 200 || pr.size.height > 200) {
        if (d.alpha > 0) { [CATransaction begin]; [CATransaction setDisableActions:YES]; d.alpha = 0; [CATransaction commit]; }
        return;
    }
    CGRect f = CLDDecoRectFor(pr, d.kind, kDecoScale);
    CGFloat alpha = CLDDecoAlpha(pic, host, d);
    // 0.75: the bar above (CLDDecoAlpha) hides the frame's top as the avatar slides under it. At rest
    // the frame may reach over the bar (as before); from the moment the avatar's top meets the bar's
    // edge the visible part shrinks continuously, and once the avatar is under it nothing pokes out.
    CGFloat cut = 0;
    UIView *cv = d.cover;
    if (cv && alpha > 0) {
        if (!cv.window || cv.window != host.window || cv.hidden || cv.alpha < 0.05 || ![cv isDescendantOfView:host]) d.cover = nil;
        else {
            CGRect br = [cv convertRect:cv.bounds toView:host];
            if (CGRectGetMaxX(br) > CGRectGetMinX(f) && CGRectGetMinX(br) < CGRectGetMaxX(f) && CGRectGetMinY(br) <= CGRectGetMinY(pr)) {
                CGFloat gap = CGRectGetMinY(pr) - CGRectGetMaxY(br), over = MAX(0, CGRectGetMinY(pr) - CGRectGetMinY(f));
                if (gap < 0) cut = CGRectGetMaxY(br) - MAX(0, over + gap) - CGRectGetMinY(f);
            }
        }
    }
    if (cut >= f.size.height - 1) alpha = 0;
    CGRect cur = d.frame;
    BOOL moved = fabs(cur.origin.x - f.origin.x) > 0.2 || fabs(cur.origin.y - f.origin.y) > 0.2 ||
                 fabs(cur.size.width - f.size.width) > 0.2 || fabs(cur.size.height - f.size.height) > 0.2;
    if (!moved && fabs(d.alpha - alpha) <= 0.01 && !d.layer.mask && cut <= 0.5) return;   // nothing to write this frame
    gDecoMoved = YES;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (moved) d.frame = f;
    if (fabs(d.alpha - alpha) > 0.01) d.alpha = alpha;
    if (cut <= 0.5) {
        if (d.layer.mask) d.layer.mask = nil;
    } else {
        static CGColorRef black;
        if (!black) { CGFloat c[4] = {0, 0, 0, 1}; CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB(); black = CGColorCreate(sp, c); CGColorSpaceRelease(sp); }
        CALayer *m = [d.layer.mask.name isEqualToString:@"cld.barcut"] ? d.layer.mask : [CALayer layer];
        m.name = @"cld.barcut";
        m.backgroundColor = black;
        m.frame = CGRectMake(0, cut, f.size.width, MAX(0, f.size.height - cut));
        d.layer.mask = m;
    }
    if (d.kind == kRaysKind) CLDRaysLayout(d, pic, f.size);
    [CATransaction commit];
}

// 0.73 (owner: «рамки должны быть привязаны к аватаркам, чтобы никогда не отставали — в комментах при
// листании отстают»): the comment list moves its avatars by more than its scroll offset (the panel
// itself slides, cells settle), so a scroll hook alone left them a beat behind. While overlays exist
// a display link (the screen's own rate, up to 120 Hz) puts each one on its avatar every frame; only
// a frame that really changed is written, the occlusion test stays throttled (CLDDecoAlpha).
@interface CLDDecoClock : NSObject
@end
static CADisplayLink *gDecoLink;
static CFTimeInterval gDecoSheetCheckAt, gDecoBusyUntil;
static BOOL gDecoSheetUp;
static void CLDDecoWake(void) {
    gDecoBusyUntil = CACurrentMediaTime() + 0.5;
    if (gDecoLink.paused) gDecoLink.paused = NO;
}
static void CLDDecoSweep(void) {
    for (CLDFrameDeco *d in gDecos.allObjects) { d.coveredAt = 0; CLDLayoutDeco(d); }   // a fresh occlusion answer
    if (!gDecos.count) { [gDecoLink invalidate]; gDecoLink = nil; }
}
@implementation CLDDecoClock
- (void)tick:(CADisplayLink *)link {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - gDecoSheetCheckAt > 0.5) {   // 0.68: nothing moves under Files / share (asked twice a second)
        extern BOOL CLDSystemSheetUp(void);
        gDecoSheetCheckAt = now;
        gDecoSheetUp = CLDSystemSheetUp();
    }
    if (gDecoSheetUp) return;
    if (!gDecos.count) { [gDecoLink invalidate]; gDecoLink = nil; return; }
    gDecoMoved = NO;
    for (CLDFrameDeco *d in gDecos.allObjects) CLDLayoutDeco(d);
    if (gDecoMoved) gDecoBusyUntil = now + 0.5;
    else if (now > gDecoBusyUntil) link.paused = YES;   // at rest: no frames until something happens
}
@end
static void CLDDecoClockStart(void) {
    // 0.75: also right before every commit (Core Animation's own observer runs at order 2000000): a
    // list moved by a touch this run-loop pass and its frames go to the screen in the same frame.
    static CFRunLoopObserverRef obs;
    if (!obs) {
        obs = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopBeforeWaiting, true, 1999000,
                                                 ^(__unused CFRunLoopObserverRef o, __unused CFRunLoopActivity a) {
            if (!gDecos.count || gDecoSheetUp) return;
            gDecoMoved = NO;
            @try { for (CLDFrameDeco *d in gDecos.allObjects) CLDLayoutDeco(d); } @catch (__unused NSException *e) {}
            if (gDecoMoved) CLDDecoWake();
        });
        CFRunLoopAddObserver(CFRunLoopGetMain(), obs, kCFRunLoopCommonModes);
    }
    if (gDecoLink) { CLDDecoWake(); return; }
    gDecoBusyUntil = CACurrentMediaTime() + 0.5;
    static CLDDecoClock *clock;
    if (!clock) clock = [CLDDecoClock new];
    gDecoLink = [CADisplayLink displayLinkWithTarget:clock selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) gDecoLink.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 120);
    [gDecoLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// Lists between an avatar and its overlay: each knows the overlays to move when it scrolls.
static const void *kScrollDecosKey = &kScrollDecosKey;
static void CLDFollowScrolls(CLDFrameDeco *d, UIView *pic, UIView *host) {
    for (UIView *v = pic.superview; v && v != host; v = v.superview) {
        if (![v isKindOfClass:UIScrollView.class]) continue;
        NSHashTable *t = objc_getAssociatedObject(v, kScrollDecosKey);
        if (!t) { t = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(v, kScrollDecosKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if (![t containsObject:d]) [t addObject:d];
    }
}

static void CLDPlaceDecoKind(UIView *pic, NSInteger kind) {
    if (kind > 100 && kind != kRaysKind) kind = 0;   // badge frames are rings on the picture (CLDSetBadgeRing), never an overlay
    BOOL on = kind > 0;
    if (!NSThread.isMainThread) return;
    CLDFrameDeco *d = objc_getAssociatedObject(pic, kDecoKey);
    CGFloat w = pic.bounds.size.width, h = pic.bounds.size.height;
    // 0.74 (owner: «если закрыть комменты и открыть их заново — пропадают рамки»): the comment panel
    // keeps its cells while closed; they leave the window (the frame is dropped then) and come back
    // without a new layout, so nothing put the frame back. A picture that had one keeps this mark,
    // and coming back into a window (UIImageView didMoveToWindow below) places it again.
    if (!on) objc_setAssociatedObject(pic, kWantDecoKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    else if (pic.window) objc_setAssociatedObject(pic, kWantDecoKey, @(kind), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (on && (!CLDFrameKindValid(kind) || w < 22 || w > 260 || fabs(w - h) > 3 || !pic.window)) on = NO;
    UIView *host = on ? CLDDecoHost(pic, kind) : nil;
    if (!host) { if (d) CLDDropDeco(d); return; }
    if (!d) {
        d = [CLDFrameDeco new];
        d.userInteractionEnabled = NO;
        d.layer.contentsGravity = kCAGravityResize;
        d.layer.name = @"cld.frame";
        d.picture = pic;
        objc_setAssociatedObject(pic, kDecoKey, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gDecos) gDecos = [NSHashTable weakObjectsHashTable];
        [gDecos addObject:d];
    }
    if (d.kind != kind) {
        UIImage *img = CLDFrameImage(kind);
        if (kind == kRaysKind) {   // in a sublayer: it carries the avatar-shaped hole and turns with the shape
            d.layer.contents = nil;
            CALayer *rays = [CALayer layer];
            rays.name = @"cld.rays";
            rays.contents = (__bridge id)img.CGImage;
            rays.contentsScale = img.scale ?: 1;
            rays.contentsGravity = kCAGravityResize;
            for (CALayer *old in [d.layer.sublayers copy]) if ([old.name isEqualToString:@"cld.rays"]) [old removeFromSuperlayer];
            [d.layer addSublayer:rays];
        } else {
            d.layer.contents = (__bridge id)img.CGImage;
            d.layer.contentsScale = img.scale ?: 1;
        }
        d.kind = kind;
    }
    if (d.layer.mask && ![d.layer.mask.name isEqualToString:@"cld.barcut"]) d.layer.mask = nil;   // never an avatar shape on it
    {
        UIView *note = CLDNoteBubbleNear(pic);
        CLDAvatarWeakBox *nb = objc_getAssociatedObject(d, kNoteKey);
        if (!nb) { nb = [CLDAvatarWeakBox new]; objc_setAssociatedObject(d, kNoteKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        nb.obj = note;
    }
    if (d.superview != host) [host addSubview:d];
    d.layer.zPosition = 50;   // above everything the screen shows (0.69)
    CLDFollowScrolls(d, pic, host);
    CLDLayoutDeco(d);
    CLDDecoClockStart();
    // Stack views place the block after this layout pass: follow it once more right away.
    __weak CLDFrameDeco *wd = d;
    dispatch_async(dispatch_get_main_queue(), ^{ CLDFrameDeco *s = wd; if (s) CLDLayoutDeco(s); });
}

// Hooks run for shapes OR frames.
static BOOL CLDHooksOn(void) {
    if (CLDActive() || gFrame > 0 || gSocialFrames) return YES;
    // 2.1.6: the badges list (who wears a glow) may arrive after the settings were read at launch: asked again
    // every few seconds until it says so (this runs on every image set, so never more often).
    static CFTimeInterval last;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - last > 3) { last = now; @try { gSocialFrames = [CLDRegistry.shared anyFrames]; } @catch (__unused NSException *e) {} }
    return gSocialFrames;
}

// Menu preview of a frame (decorative picture only); nil for «no frame».
UIImage *CLDAvatarFramePreview(NSInteger kind) { return CLDFrameImage(kind); }
NSInteger CLDAvatarFrameCount(void) { return CLD_FRAME_COUNT; }

static const void *kTargetKey = &kTargetKey;   // on a hooked view: the picture it shaped last (weak box)
// Any other view under the avatar's host still carrying our outline (see above) loses it.
static void CLDDropStaleBorders(UIView *root, UIView *target, int depth) {
    for (UIView *s in root.subviews) {
        if (s != target && objc_getAssociatedObject(s, kBorderKey)) CLDSetBorder(s, NO);
        if (depth > 0 && s != target) CLDDropStaleBorders(s, target, depth - 1);
    }
}

// 0.84 (owner: «рамки аватаров не ко всему интерфейсу, а серверно, как бейджи / цвет ника: надел рамку —
// её видят все, у тебя и у всех; список рамок обновляется раз в полторы минуты»): each avatar wears the
// frame ITS user chose — yours from your settings at once, everyone else's from the badges server
// (me.json «frame», refreshed every 90 s). A badge frame shows only while its wearer holds the badge.
static __thread __unsafe_unretained id gShapeUID;   // the user of the avatar being shaped (CLDShapeAvatar)

static NSString *CLDUIDString(id u) {
    if ([u isKindOfClass:NSString.class]) return [(NSString *)u length] ? u : nil;
    if ([u respondsToSelector:@selector(stringValue)]) return [u stringValue];
    return nil;
}
static NSString *CLDAvatarFile(UIImageView *iv) {
    if (![iv isKindOfClass:UIImageView.class]) return nil;
    NSURL *url = CLDImageURLOf(iv);   // 2.1.38
    NSString *f = url ? url.path.lastPathComponent : nil;
    NSRange q = [f rangeOfString:@"~"];   // «…~tplv-…»: the same picture at any size
    if (q.location != NSNotFound) f = [f substringToIndex:q.location];
    return f.length > 6 ? f : nil;
}
static NSInteger CLDFrameKindForUID(NSString *uid) {
    // 1.3.26: supports built-in "rays" + any admin-created custom frame in badges.json "_frames".
    if (!uid.length) return 0;
    return [CLDRegistry.shared frameIDForUID:uid].length ? kRaysKind : 0;
}
__attribute__((unused)) static NSInteger CLDFrameKindForUIDOld(NSString *uid) {
    NSString *me = CLDRegistry.shared.currentUID;
    if (uid.length && me.length && [uid isEqualToString:me]) {
        // 0.100: the badge is checked when the avatar is drawn (cached 3 s). At launch the badge list may
        // not be loaded yet — checking it once then switched the frame off until the setting changed.
        if (gFrame <= 100) return gFrame;
        static CFTimeInterval at; static BOOL held; static NSInteger heldKind;
        CFTimeInterval now = CACurrentMediaTime();
        if (heldKind != gFrame || now - at > 3) {
            NSArray *mine = [CLDRegistry.shared badgesForUID:me];
            held = !mine.count || [mine containsObject:CLDBadgeFrameBID(gFrame)];   // nothing loaded yet → keep it
            heldKind = gFrame; at = now;
        }
        return held ? gFrame : 0;
    }
    if (!uid.length) return 0;
    id f = CLDSocialMe(uid)[@"frame"];
    NSInteger k = [f respondsToSelector:@selector(integerValue)] ? [f integerValue] : 0;
    if (!CLDFrameKindValid(k)) return 0;
    if (k > 100 && ![[CLDRegistry.shared badgesForUID:uid] containsObject:CLDBadgeFrameBID(k)]) return 0;   // no longer holds it
    return k;
}

// 0.99 (owner: «рамки за бейджи работают багганно — пусть во всём интерфейсе привязываются к твоей аватарке»).
// Most avatar views are shaped without knowing whose they are and are recognised by their picture file — and the
// logged-in account's own file was only learned once its avatar had been met somewhere WITH a uid, so the frame on
// your avatar came and went. Now the files come straight from the logged-in account (every size TikTok has for it:
// thumb / medium / larger, each URL of each list), refreshed every 10 s and kept across launches.
static NSString *CLDFileOfURL(NSString *u) {
    NSString *f = [NSURL URLWithString:u].path.lastPathComponent;
    NSRange q = [f rangeOfString:@"~"];
    if (q.location != NSNotFound) f = [f substringToIndex:q.location];
    return f.length > 6 ? f : nil;
}
static NSSet<NSString *> *CLDMyAvatarFiles(void) {
    static NSSet *files;
    static CFTimeInterval at;
    CFTimeInterval now = CACurrentMediaTime();
    if (files && now - at < 10) return files;
    at = now;
    NSMutableSet *set = [NSMutableSet set];
    @try {
        id me = [CLDRegistry.shared currentUserModel];
        for (NSString *k in @[@"avatarThumb", @"avatarMedium", @"avatarLarger", @"avatar168x168", @"avatar300x300"]) {
            id m = [me respondsToSelector:NSSelectorFromString(k)] ? [me valueForKey:k] : nil;
            for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
                id list = [m respondsToSelector:NSSelectorFromString(lk)] ? [m valueForKey:lk] : nil;
                if (![list isKindOfClass:NSArray.class]) continue;
                for (id u in list) { NSString *f = [u isKindOfClass:NSString.class] ? CLDFileOfURL(u) : nil; if (f) [set addObject:f]; }
            }
        }
    } @catch (__unused NSException *e) {}
    if (set.count) {
        NSArray *sorted = [set.allObjects sortedArrayUsingSelector:@selector(compare:)];
        if (![[CLDSettings.shared objectForKey:@"avatar.myFiles"] isEqual:sorted]) [CLDSettings.shared setObject:sorted forKey:@"avatar.myFiles"];
        files = set;
    } else if (!files) {
        id saved = [CLDSettings.shared objectForKey:@"avatar.myFiles"];   // before TikTok has the account ready
        files = [saved isKindOfClass:NSArray.class] ? [NSSet setWithArray:saved] : [NSSet set];
    }
    return files;
}

// 0.105 (owner: «рамки аватаров всё так же очень баганные и часто не отображаются»). Most avatar views are recognised
// only by their picture FILE, and file → user was learned only in memory, only from an avatar met somewhere WITH its
// uid — after each launch, and for everyone not yet met that way, the frame was simply missing. Now:
//  • the map is kept on disk (Caches, up to 4000 files) — frames are there from the first screen after a launch;
//  • every user model MeowTok sees (CLDRegistry learnUser:, i.e. feed authors, comments, profiles, lists) teaches the
//    files of all its avatar sizes at once;
//  • when a newly learned user wears a frame, the visible avatars look again (no need to scroll away and back).
static NSMutableDictionary<NSString *, NSString *> *gFileUIDStore;
static BOOL gFileUIDDirty;
static NSString *CLDFileUIDPath(void) {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    return [dir stringByAppendingPathComponent:@"meowtok-avatar-uids.plist"];
}
static void CLDFileUIDLoad(void) {
    if (gFileUIDStore) return;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:CLDFileUIDPath()];
    gFileUIDStore = [d isKindOfClass:NSDictionary.class] ? [d mutableCopy] : [NSMutableDictionary dictionary];
}
static void CLDFileUIDSaveSoon(void) {
    if (gFileUIDDirty) return;
    gFileUIDDirty = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        gFileUIDDirty = NO;
        if (gFileUIDStore.count > 4000) {   // keep the newest half (insertion order is not kept: drop at random)
            NSArray *keys = gFileUIDStore.allKeys;
            for (NSUInteger i = 0; i < keys.count / 2; i++) [gFileUIDStore removeObjectForKey:keys[i]];
        }
        NSDictionary *copy = [gFileUIDStore copy];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ [copy writeToFile:CLDFileUIDPath() atomically:YES]; });
    });
}
static NSString *CLDFileUIDGet(NSString *file) {
    if (!file || !NSThread.isMainThread) return nil;
    CLDFileUIDLoad();
    return gFileUIDStore[file];
}
// YES when this file was new or belonged to someone else.
static BOOL CLDFileUIDSet(NSString *file, NSString *uid) {
    if (!file || !uid.length || !NSThread.isMainThread) return NO;
    CLDFileUIDLoad();
    if ([gFileUIDStore[file] isEqualToString:uid]) return NO;
    gFileUIDStore[file] = uid;
    CLDFileUIDSaveSoon();
    return YES;
}
static void CLDRelayout(UIView *v);
static void CLDRelayoutAllSoon(void) {
    static BOOL queued;
    if (queued) return;
    queued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        queued = NO;
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) CLDRelayout(w);
        }
    });
}
// CLDRegistry -learnUser: hands over every user model it sees.
void CLDAvatarLearnUser(id user, NSString *uid) {
    if (!user || !uid.length || !NSThread.isMainThread) return;
    BOOL learned = NO;
    @try {
        for (NSString *k in @[@"avatarThumb", @"avatarMedium", @"avatarLarger", @"avatar168x168", @"avatar300x300"]) {
            id m = [user respondsToSelector:NSSelectorFromString(k)] ? [user valueForKey:k] : nil;
            for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
                id list = [m respondsToSelector:NSSelectorFromString(lk)] ? [m valueForKey:lk] : nil;
                if (![list isKindOfClass:NSArray.class]) continue;
                for (id u in list) { NSString *f = [u isKindOfClass:NSString.class] ? CLDFileOfURL(u) : nil; if (f && CLDFileUIDSet(f, uid)) learned = YES; }
            }
        }
    } @catch (__unused NSException *e) {}
    if (learned && (gFrame > 0 || gSocialFrames) && CLDFrameKindForUID(uid) > 0) CLDRelayoutAllSoon();
}

#pragma mark - «Ангельское свечение» (2.1.6)

// 2.1.6 (owner: «РАМКА ЛУЧЕЙ НЕ ОТОБРАЖАЕТСЯ», «переименуй рамку лучи в ангельское свечение», «рамка крутилась вместе
// с формой», «кольцо историй просто поверх рамки с небольшой прозрачностью», «везде отображается корректно»; photo 8).
// The rays were an overlay above the whole screen that had to chase its avatar and pass occlusion tests, and the
// avatar code only ever placed frames numbered up to 100 (this one is 200), so it was never shown at all. The glow is
// now a layer of the avatar's own block, BEHIND the picture and its story ring: it scrolls, fades and is covered
// exactly with them, and a story ring stays on top of it. A bright rim hugs the avatar's own shape; the rim, the rays
// and the sparks turn with the shape when it spins (one clock for all, CLDShapes).
static const void *kAngelKey = &kAngelKey;      // on the picture: its glow (CALayer)
static const void *kAngelFileKey = &kAngelFileKey;
static const void *kAngelPicKey = &kAngelPicKey;
static const void *kAngelAtKey = &kAngelAtKey;
static const CGFloat kAngelSpan = 1.9;          // the glow's side, in avatar diameters
static NSHashTable<UIView *> *gAngelPics;       // pictures wearing the glow (weak)
static CADisplayLink *gAngelLink;

static uint32_t CLDHexFromStr(NSString *hex, uint32_t fallback) {
    if (![hex isKindOfClass:NSString.class] || !hex.length) return fallback;
    NSString *s = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    unsigned int v = 0;
    return (s.length == 6 && [[NSScanner scannerWithString:s] scanHexInt:&v]) ? (uint32_t)v : fallback;
}

static void CLDRGBFromHex(uint32_t hex, CGFloat *r, CGFloat *g, CGFloat *b) {
    *r = ((hex >> 16) & 0xFF) / 255.0;
    *g = ((hex >> 8) & 0xFF) / 255.0;
    *b = (hex & 0xFF) / 255.0;
}

static inline UIColor *CLDRawRGBA(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    // Use -initWithRed: (never +colorWithRed:) so CLDAccentTint never remaps ruby/rose/purple frame colors to theme accent!
    return [[UIColor alloc] initWithRed:r green:g blue:b alpha:a];
}

// Helper: smooth dual-color glowing ring used across detailed procedural frames.
static void CLDDrawDualRing(CGContextRef cx, CGFloat c, CGFloat rad, CGFloat lineW,
                            CGFloat r1, CGFloat g1, CGFloat b1, CGFloat r2, CGFloat g2, CGFloat b2, CGFloat alpha) {
    const int segs = 72;
    CGContextSaveGState(cx);
    CGContextSetLineCap(cx, kCGLineCapRound);
    CGContextSetLineWidth(cx, lineW);
    for (int i = 0; i < segs; i++) {
        CGFloat a0 = (CGFloat)i / segs * 2 * M_PI;
        CGFloat a1 = (CGFloat)(i + 1.25) / segs * 2 * M_PI;
        CGFloat mix = 0.5 + 0.5 * sin(a0);
        CGFloat rr = r1 + (r2 - r1) * mix, gg = g1 + (g2 - g1) * mix, bb = b1 + (b2 - b1) * mix;
        CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(rr, gg, bb, alpha).CGColor);
        CGContextBeginPath(cx);
        CGContextAddArc(cx, c, c, rad, a0, a1, 0);
        CGContextStrokePath(cx);
    }
    CGContextRestoreGState(cx);
}

static void CLDDrawSparkle4(CGContextRef cx, CGFloat sx, CGFloat sy, CGFloat sr, CGColorRef fill) {
    CGContextSaveGState(cx);
    CGContextSetFillColorWithColor(cx, fill);
    CGContextBeginPath(cx);
    CGContextMoveToPoint(cx, sx, sy - sr);
    CGContextAddLineToPoint(cx, sx + sr * 0.28, sy - sr * 0.28);
    CGContextAddLineToPoint(cx, sx + sr, sy);
    CGContextAddLineToPoint(cx, sx + sr * 0.28, sy + sr * 0.28);
    CGContextAddLineToPoint(cx, sx, sy + sr);
    CGContextAddLineToPoint(cx, sx - sr * 0.28, sy + sr * 0.28);
    CGContextAddLineToPoint(cx, sx - sr, sy);
    CGContextAddLineToPoint(cx, sx - sr * 0.28, sy - sr * 0.28);
    CGContextClosePath(cx);
    CGContextFillPath(cx);
    CGContextRestoreGState(cx);
}

// Procedural 18-style detailed frame artwork, cached at 3x resolution.
static UIImage *CLDCustomFrameImage(NSString *style, NSString *c1Hex, NSString *c2Hex, CGFloat S) {
    NSString *st = style.length ? style : @"rays";
    uint32_t h1 = CLDHexFromStr(c1Hex, 0xFFD65A);
    uint32_t h2 = CLDHexFromStr(c2Hex, 0xFFF3C4);
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 64; });
    NSString *key = [NSString stringWithFormat:@"v2_%@_%06x_%06x_%.0f", st, h1, h2, S];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;

    CGFloat r1, g1, b1, r2, g2, b2;
    CLDRGBFromHex(h1, &r1, &g1, &b1);
    CLDRGBFromHex(h2, &r2, &g2, &b2);

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = 3;
    const CGFloat R = S / (2 * kAngelSpan), c = S / 2;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef cx = rc.CGContext;
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGFloat gl[] = { 0, 1 };
        __block uint32_t seed = 0xA11E1C05 ^ h1 ^ (h2 << 3);
        CGFloat (^rnd)(void) = ^CGFloat { seed = seed * 1664525u + 1013904223u; return (seed >> 8) / (CGFloat)(1 << 24); };

        if ([st isEqualToString:@"halo"]) {
            CGFloat locs[] = { 0.0, 0.45, 1.0 };
            CGFloat comps[] = { r2, g2, b2, 0.86, r1, g1, b1, 0.50, r1, g1, b1, 0.0 };
            CGGradientRef g = CGGradientCreateWithColorComponents(sp, comps, locs, 3);
            CGContextDrawRadialGradient(cx, g, CGPointMake(c, c), R * 0.92, CGPointMake(c, c), R * 1.74, 0);
            CGGradientRelease(g);
            CLDDrawDualRing(cx, c, R * 1.06, R * 0.06, r1, g1, b1, r2, g2, b2, 0.72);
            for (int i = 0; i < 24; i++) {
                CGFloat a = rnd() * 2 * M_PI, d = R * (1.16 + rnd() * 0.58), rr = S * (0.004 + rnd() * 0.008);
                CGColorRef col = CLDRawRGBA(i % 2 ? r1 : r2, i % 2 ? g1 : g2, i % 2 ? b1 : b2, 0.65 + rnd() * 0.35).CGColor;
                if (i % 5 == 0) CLDDrawSparkle4(cx, c + cos(a) * d, c + sin(a) * d, rr * 3.0, col);
                else { CGContextSetFillColorWithColor(cx, col); CGContextFillEllipseInRect(cx, CGRectMake(c + cos(a) * d - rr, c + sin(a) * d - rr, rr * 2, rr * 2)); }
            }
        } else if ([st isEqualToString:@"ring"] || [st isEqualToString:@"neon"]) {
            BOOL neon = [st isEqualToString:@"neon"];
            CGFloat haze[] = { r1, g1, b1, neon ? 0.78 : 0.48, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.95, CGPointMake(c, c), R * (neon ? 1.62 : 1.42), 0);
            CGGradientRelease(hg);
            CGFloat rad = R * (neon ? 1.12 : 1.14);
            CLDDrawDualRing(cx, c, rad, R * (neon ? 0.16 : 0.22), r1, g1, b1, r2, g2, b2, 0.98);
            CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(MIN(1, r2 + 0.3), MIN(1, g2 + 0.3), MIN(1, b2 + 0.3), neon ? 0.98 : 0.65).CGColor);
            CGContextSetLineWidth(cx, R * (neon ? 0.055 : 0.04));
            CGContextAddArc(cx, c, c, rad, 0, 2 * M_PI, 0);
            CGContextStrokePath(cx);
        } else if ([st isEqualToString:@"sparks"]) {
            CGFloat haze[] = { r1, g1, b1, 0.60, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.94, CGPointMake(c, c), R * 1.60, 0);
            CGGradientRelease(hg);
            CLDDrawDualRing(cx, c, R * 1.08, R * 0.09, r1, g1, b1, r2, g2, b2, 0.92);
            for (int i = 0; i < 16; i++) {
                CGFloat a = (CGFloat)i / 16.0 * 2 * M_PI + rnd() * 0.18;
                CGFloat d = R * (1.20 + rnd() * 0.50);
                CGFloat sx = c + cos(a) * d, sy = c + sin(a) * d;
                CGFloat sr = R * (0.10 + rnd() * 0.14);
                CLDDrawSparkle4(cx, sx, sy, sr, CLDRawRGBA(i % 2 ? r1 : r2, i % 2 ? g1 : g2, i % 2 ? b1 : b2, 0.96).CGColor);
                CLDDrawSparkle4(cx, sx, sy, sr * 0.45, CLDRawRGBA(1, 1, 1, 0.85).CGColor);
            }
        } else if ([st isEqualToString:@"cat"]) {
            // Detailed MeowTok Cat frame: luminous aura + layered gradient ring + plush ears with fur tufts & rim highlight + whiskers + sparkles!
            CGFloat haze[] = { r1, g1, b1, 0.58, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.92, CGPointMake(c, c), R * 1.56, 0);
            CGGradientRelease(hg);

            for (int side = -1; side <= 1; side += 2) {
                CGContextSaveGState(cx);
                CGContextTranslateCTM(cx, c, c);
                CGContextRotateCTM(cx, side * 0.54);
                UIBezierPath *ear = [UIBezierPath bezierPath];
                [ear moveToPoint:CGPointMake(-R * 0.38, -R * 0.92)];
                [ear addCurveToPoint:CGPointMake(0, -R * 1.72) controlPoint1:CGPointMake(-R * 0.34, -R * 1.38) controlPoint2:CGPointMake(-R * 0.14, -R * 1.66)];
                [ear addCurveToPoint:CGPointMake(R * 0.38, -R * 0.92) controlPoint1:CGPointMake(R * 0.14, -R * 1.66) controlPoint2:CGPointMake(R * 0.34, -R * 1.38)];
                [ear closePath];
                CGContextSetShadowWithColor(cx, CGSizeZero, 5, CLDRawRGBA(r1, g1, b1, 0.90).CGColor);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(r1, g1, b1, 0.98).CGColor);
                CGContextAddPath(cx, ear.CGPath);
                CGContextFillPath(cx);
                // Glossy outer rim highlight on ear
                CGContextSetShadowWithColor(cx, CGSizeZero, 0, NULL);
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(MIN(1, r2 + 0.25), MIN(1, g2 + 0.25), MIN(1, b2 + 0.25), 0.85).CGColor);
                CGContextSetLineWidth(cx, R * 0.045);
                CGContextAddPath(cx, ear.CGPath);
                CGContextStrokePath(cx);
                // Inner soft ear (c2) with subtle gradient
                UIBezierPath *inner = [UIBezierPath bezierPath];
                [inner moveToPoint:CGPointMake(-R * 0.22, -R * 1.00)];
                [inner addQuadCurveToPoint:CGPointMake(0, -R * 1.50) controlPoint:CGPointMake(-R * 0.14, -R * 1.38)];
                [inner addQuadCurveToPoint:CGPointMake(R * 0.22, -R * 1.00) controlPoint:CGPointMake(R * 0.14, -R * 1.38)];
                [inner closePath];
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.92).CGColor);
                CGContextAddPath(cx, inner.CGPath);
                CGContextFillPath(cx);
                // Cute ear fur tufts
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.65).CGColor);
                CGContextSetLineWidth(cx, R * 0.03);
                CGContextSetLineCap(cx, kCGLineCapRound);
                CGContextMoveToPoint(cx, -R * 0.10, -R * 1.04);
                CGContextAddLineToPoint(cx, -R * 0.03, -R * 1.18);
                CGContextMoveToPoint(cx, R * 0.08, -R * 1.04);
                CGContextAddLineToPoint(cx, R * 0.02, -R * 1.16);
                CGContextStrokePath(cx);
                CGContextRestoreGState(cx);
            }

            CLDDrawDualRing(cx, c, R * 1.07, R * 0.14, r1, g1, b1, r2, g2, b2, 0.98);
            CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.45).CGColor);
            CGContextSetLineWidth(cx, R * 0.035);
            CGContextAddArc(cx, c, c, R * 1.07, 0, 2 * M_PI, 0);
            CGContextStrokePath(cx);

            // Delicate whiskers + tiny glowing tips
            CGContextSetLineCap(cx, kCGLineCapRound);
            for (int side = -1; side <= 1; side += 2) {
                CGFloat wy[3] = { -0.10, 0.08, 0.26 };
                CGFloat wa[3] = { -0.20, 0.02, 0.24 };
                for (int k = 0; k < 3; k++) {
                    CGFloat x0 = c + side * R * 1.08;
                    CGFloat y0 = c + R * wy[k];
                    CGFloat x1 = c + side * R * 1.58;
                    CGFloat y1 = y0 + R * wa[k];
                    CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(r1, g1, b1, 0.92).CGColor);
                    CGContextSetLineWidth(cx, R * 0.055);
                    CGContextMoveToPoint(cx, x0, y0);
                    CGContextAddQuadCurveToPoint(cx, (x0 + x1) * 0.5, y0 - R * 0.04, x1, y1);
                    CGContextStrokePath(cx);
                    CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.95).CGColor);
                    CGContextSetLineWidth(cx, R * 0.025);
                    CGContextMoveToPoint(cx, x0, y0);
                    CGContextAddQuadCurveToPoint(cx, (x0 + x1) * 0.5, y0 - R * 0.04, x1, y1);
                    CGContextStrokePath(cx);
                }
            }
            CLDDrawSparkle4(cx, c - R * 1.24, c - R * 1.18, R * 0.14, CLDRawRGBA(r2, g2, b2, 0.95).CGColor);
            CLDDrawSparkle4(cx, c + R * 1.26, c - R * 1.12, R * 0.11, CLDRawRGBA(1, 1, 1, 0.85).CGColor);
        } else if ([st isEqualToString:@"bunny"]) {
            // Cute Bunny frame: tall sculpted lop/upright bunny ears + glossy dual ring + pastel sparkles!
            CGFloat haze[] = { r1, g1, b1, 0.54, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.92, CGPointMake(c, c), R * 1.56, 0);
            CGGradientRelease(hg);

            for (int side = -1; side <= 1; side += 2) {
                CGContextSaveGState(cx);
                CGContextTranslateCTM(cx, c, c);
                CGContextRotateCTM(cx, side * 0.30);
                UIBezierPath *ear = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(-R * 0.22, -R * 1.84, R * 0.44, R * 0.96)];
                CGContextSetShadowWithColor(cx, CGSizeZero, 5, CLDRawRGBA(r1, g1, b1, 0.85).CGColor);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(r1, g1, b1, 0.98).CGColor);
                CGContextAddPath(cx, ear.CGPath);
                CGContextFillPath(cx);
                CGContextSetShadowWithColor(cx, CGSizeZero, 0, NULL);
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.55).CGColor);
                CGContextSetLineWidth(cx, R * 0.035);
                CGContextAddPath(cx, ear.CGPath);
                CGContextStrokePath(cx);
                UIBezierPath *inner = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(-R * 0.12, -R * 1.68, R * 0.24, R * 0.68)];
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.92).CGColor);
                CGContextAddPath(cx, inner.CGPath);
                CGContextFillPath(cx);
                CGContextRestoreGState(cx);
            }
            CLDDrawDualRing(cx, c, R * 1.07, R * 0.13, r1, g1, b1, r2, g2, b2, 0.96);
            for (int i = 0; i < 8; i++) {
                CGFloat a = M_PI * 0.15 + (CGFloat)i / 7.0 * M_PI * 0.70;
                CGFloat d = R * (1.28 + (i % 2) * 0.12);
                CLDDrawSparkle4(cx, c + cos(a) * d, c + sin(a) * d, R * (i % 2 ? 0.10 : 0.14), CLDRawRGBA(i % 2 ? r2 : r1, i % 2 ? g2 : g1, i % 2 ? b2 : b1, 0.92).CGColor);
            }
        } else if ([st isEqualToString:@"devil"]) {
            // Detailed Devil frame: glowing ring + 3D-shaded horns + pointed devil tail tip at bottom + fiery embers
            CGFloat haze[] = { r1, g1, b1, 0.64, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.92, CGPointMake(c, c), R * 1.60, 0);
            CGGradientRelease(hg);

            for (int side = -1; side <= 1; side += 2) {
                CGContextSaveGState(cx);
                CGContextTranslateCTM(cx, c, c);
                CGContextScaleCTM(cx, side, 1);
                UIBezierPath *horn = [UIBezierPath bezierPath];
                [horn moveToPoint:CGPointMake(R * 0.28, -R * 0.96)];
                [horn addCurveToPoint:CGPointMake(R * 0.80, -R * 1.72) controlPoint1:CGPointMake(R * 0.36, -R * 1.40) controlPoint2:CGPointMake(R * 0.74, -R * 1.48)];
                [horn addCurveToPoint:CGPointMake(R * 0.68, -R * 0.74) controlPoint1:CGPointMake(R * 0.92, -R * 1.36) controlPoint2:CGPointMake(R * 0.84, -R * 0.98)];
                [horn closePath];
                CGContextSetShadowWithColor(cx, CGSizeZero, 6, CLDRawRGBA(r1, g1, b1, 0.95).CGColor);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(r1, g1, b1, 0.98).CGColor);
                CGContextAddPath(cx, horn.CGPath);
                CGContextFillPath(cx);
                CGContextSetShadowWithColor(cx, CGSizeZero, 0, NULL);
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.90).CGColor);
                CGContextSetLineWidth(cx, R * 0.045);
                CGContextSetLineCap(cx, kCGLineCapRound);
                CGContextMoveToPoint(cx, R * 0.42, -R * 1.06);
                CGContextAddQuadCurveToPoint(cx, R * 0.62, -R * 1.40, R * 0.75, -R * 1.62);
                CGContextStrokePath(cx);
                CGContextRestoreGState(cx);
            }
            // Pointed spade devil tail tip at bottom-right
            CGContextSaveGState(cx);
            CGContextSetShadowWithColor(cx, CGSizeZero, 4, CLDRawRGBA(r1, g1, b1, 0.85).CGColor);
            UIBezierPath *tail = [UIBezierPath bezierPath];
            [tail moveToPoint:CGPointMake(c + R * 0.56, c + R * 0.96)];
            [tail addQuadCurveToPoint:CGPointMake(c + R * 1.24, c + R * 1.30) controlPoint:CGPointMake(c + R * 0.96, c + R * 1.32)];
            CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(r1, g1, b1, 0.96).CGColor);
            CGContextSetLineWidth(cx, R * 0.075);
            CGContextSetLineCap(cx, kCGLineCapRound);
            CGContextAddPath(cx, tail.CGPath);
            CGContextStrokePath(cx);
            UIBezierPath *spade = [UIBezierPath bezierPath];
            [spade moveToPoint:CGPointMake(c + R * 1.44, c + R * 1.20)];
            [spade addLineToPoint:CGPointMake(c + R * 1.18, c + R * 1.16)];
            [spade addLineToPoint:CGPointMake(c + R * 1.24, c + R * 1.44)];
            [spade closePath];
            CGContextSetFillColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.98).CGColor);
            CGContextAddPath(cx, spade.CGPath);
            CGContextFillPath(cx);
            CGContextRestoreGState(cx);

            CLDDrawDualRing(cx, c, R * 1.07, R * 0.14, r1, g1, b1, r2, g2, b2, 0.98);
            for (int i = 0; i < 16; i++) {
                CGFloat a = rnd() * 2 * M_PI, d = R * (1.24 + rnd() * 0.48), rr = S * (0.005 + rnd() * 0.008);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.70 + rnd() * 0.30).CGColor);
                CGContextFillEllipseInRect(cx, CGRectMake(c + cos(a) * d - rr, c + sin(a) * d - rr, rr * 2, rr * 2));
            }
        } else if ([st isEqualToString:@"crown"]) {
            // Detailed Royal 5-peak jeweled crown + beveled ring + sparkles
            CGFloat haze[] = { r1, g1, b1, 0.60, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.94, CGPointMake(c, c), R * 1.58, 0);
            CGGradientRelease(hg);

            CLDDrawDualRing(cx, c, R * 1.07, R * 0.14, r1, g1, b1, r2, g2, b2, 0.98);
            CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.45).CGColor);
            CGContextSetLineWidth(cx, R * 0.03);
            CGContextAddArc(cx, c, c, R * 1.13, 0, 2 * M_PI, 0);
            CGContextStrokePath(cx);

            CGFloat cy0 = c - R * 1.02;
            UIBezierPath *cr = [UIBezierPath bezierPath];
            [cr moveToPoint:CGPointMake(c - R * 0.54, cy0)];
            [cr addLineToPoint:CGPointMake(c - R * 0.64, cy0 - R * 0.50)];
            [cr addLineToPoint:CGPointMake(c - R * 0.34, cy0 - R * 0.24)];
            [cr addLineToPoint:CGPointMake(c - R * 0.22, cy0 - R * 0.56)];
            [cr addLineToPoint:CGPointMake(c - R * 0.10, cy0 - R * 0.28)];
            [cr addLineToPoint:CGPointMake(c, cy0 - R * 0.68)];
            [cr addLineToPoint:CGPointMake(c + R * 0.10, cy0 - R * 0.28)];
            [cr addLineToPoint:CGPointMake(c + R * 0.22, cy0 - R * 0.56)];
            [cr addLineToPoint:CGPointMake(c + R * 0.34, cy0 - R * 0.24)];
            [cr addLineToPoint:CGPointMake(c + R * 0.64, cy0 - R * 0.50)];
            [cr addLineToPoint:CGPointMake(c + R * 0.54, cy0)];
            [cr closePath];
            CGContextSaveGState(cx);
            CGContextSetShadowWithColor(cx, CGSizeZero, 6, CLDRawRGBA(r1, g1, b1, 0.95).CGColor);
            CGContextSetFillColorWithColor(cx, CLDRawRGBA(r1, g1, b1, 0.98).CGColor);
            CGContextAddPath(cx, cr.CGPath);
            CGContextFillPath(cx);
            CGContextSetShadowWithColor(cx, CGSizeZero, 0, NULL);
            CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.90).CGColor);
            CGContextSetLineWidth(cx, R * 0.035);
            CGContextAddPath(cx, cr.CGPath);
            CGContextStrokePath(cx);
            CGContextRestoreGState(cx);

            CGPoint tips[5] = {
                CGPointMake(c - R * 0.64, cy0 - R * 0.52), CGPointMake(c - R * 0.22, cy0 - R * 0.58),
                CGPointMake(c, cy0 - R * 0.70),
                CGPointMake(c + R * 0.22, cy0 - R * 0.58), CGPointMake(c + R * 0.64, cy0 - R * 0.52)
            };
            for (int k = 0; k < 5; k++) {
                CGFloat pr = (k == 2 ? R * 0.085 : R * 0.055);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 1.0).CGColor);
                CGContextFillEllipseInRect(cx, CGRectMake(tips[k].x - pr, tips[k].y - pr, pr * 2, pr * 2));
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.85).CGColor);
                CGContextFillEllipseInRect(cx, CGRectMake(tips[k].x - pr * 0.4, tips[k].y - pr * 0.4, pr * 0.7, pr * 0.7));
            }
            // Center diamond jewel on crown band
            CLDDrawSparkle4(cx, c, cy0 - R * 0.16, R * 0.13, CLDRawRGBA(r2, g2, b2, 1.0).CGColor);
            CLDDrawSparkle4(cx, c - R * 0.86, cy0 - R * 0.44, R * 0.14, CLDRawRGBA(1, 1, 1, 0.90).CGColor);
            CLDDrawSparkle4(cx, c + R * 0.88, cy0 - R * 0.36, R * 0.11, CLDRawRGBA(r2, g2, b2, 0.92).CGColor);
        } else if ([st isEqualToString:@"angel"]) {
            // Detailed 5-plume feathered angel wings + glowing double halo + celestial sparkles
            CGFloat haze[] = { r2, g2, b2, 0.62, r1, g1, b1, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.92, CGPointMake(c, c), R * 1.64, 0);
            CGGradientRelease(hg);

            for (int side = -1; side <= 1; side += 2) {
                CGContextSaveGState(cx);
                CGContextTranslateCTM(cx, c, c);
                CGContextScaleCTM(cx, side, 1);
                CGContextSetShadowWithColor(cx, CGSizeZero, 5, CLDRawRGBA(r1, g1, b1, 0.82).CGColor);
                for (int f = 0; f < 5; f++) {
                    CGFloat yOff = -R * 0.44 + f * R * 0.22;
                    CGFloat reach = R * (1.84 - f * 0.12);
                    UIBezierPath *wing = [UIBezierPath bezierPath];
                    [wing moveToPoint:CGPointMake(R * 0.96, yOff)];
                    [wing addQuadCurveToPoint:CGPointMake(reach, yOff - R * (0.36 - f * 0.06)) controlPoint:CGPointMake(R * 1.48, yOff - R * 0.38)];
                    [wing addQuadCurveToPoint:CGPointMake(R * 0.96, yOff + R * 0.22) controlPoint:CGPointMake(R * 1.40, yOff + R * 0.16)];
                    [wing closePath];
                    CGFloat mix = (CGFloat)f / 4.0;
                    CGContextSetFillColorWithColor(cx, CLDRawRGBA(r2 + (r1 - r2) * mix, g2 + (g1 - g2) * mix, b2 + (b1 - b2) * mix, 0.96 - f * 0.05).CGColor);
                    CGContextAddPath(cx, wing.CGPath);
                    CGContextFillPath(cx);
                    CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.50).CGColor);
                    CGContextSetLineWidth(cx, R * 0.022);
                    CGContextAddPath(cx, wing.CGPath);
                    CGContextStrokePath(cx);
                }
                CGContextRestoreGState(cx);
            }
            CGContextSaveGState(cx);
            CGContextSetShadowWithColor(cx, CGSizeZero, 7, CLDRawRGBA(r2, g2, b2, 0.98).CGColor);
            CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.98).CGColor);
            CGContextSetLineWidth(cx, R * 0.095);
            CGContextStrokeEllipseInRect(cx, CGRectMake(c - R * 0.58, c - R * 1.48, R * 1.16, R * 0.28));
            CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.85).CGColor);
            CGContextSetLineWidth(cx, R * 0.03);
            CGContextStrokeEllipseInRect(cx, CGRectMake(c - R * 0.58, c - R * 1.48, R * 1.16, R * 0.28));
            CGContextRestoreGState(cx);
            CLDDrawDualRing(cx, c, R * 1.06, R * 0.10, r1, g1, b1, r2, g2, b2, 0.94);
        } else if ([st isEqualToString:@"butterfly"]) {
            // Symmetrical detailed glowing butterflies perched at top-left & bottom-right + stardust trail
            CGFloat haze[] = { r1, g1, b1, 0.56, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.94, CGPointMake(c, c), R * 1.60, 0);
            CGGradientRelease(hg);
            CLDDrawDualRing(cx, c, R * 1.07, R * 0.10, r1, g1, b1, r2, g2, b2, 0.94);

            CGFloat bAngles[3] = { -M_PI * 0.72, -M_PI * 0.26, M_PI * 0.22 };
            CGFloat bSizes[3]  = { R * 0.34, R * 0.28, R * 0.24 };
            for (int k = 0; k < 3; k++) {
                CGFloat bx = c + cos(bAngles[k]) * R * 1.24, by = c + sin(bAngles[k]) * R * 1.24;
                CGFloat bs = bSizes[k];
                CGContextSaveGState(cx);
                CGContextTranslateCTM(cx, bx, by);
                CGContextRotateCTM(cx, bAngles[k] + M_PI_2);
                CGContextSetShadowWithColor(cx, CGSizeZero, 4, CLDRawRGBA(r1, g1, b1, 0.85).CGColor);
                for (int side = -1; side <= 1; side += 2) {
                    // Upper wing
                    UIBezierPath *uw = [UIBezierPath bezierPath];
                    [uw moveToPoint:CGPointZero];
                    [uw addCurveToPoint:CGPointMake(side * bs * 1.05, -bs * 0.55) controlPoint1:CGPointMake(side * bs * 0.35, -bs * 0.95) controlPoint2:CGPointMake(side * bs * 1.15, -bs * 0.90)];
                    [uw addCurveToPoint:CGPointZero controlPoint1:CGPointMake(side * bs * 0.95, -bs * 0.05) controlPoint2:CGPointMake(side * bs * 0.35, bs * 0.05)];
                    [uw closePath];
                    CGContextSetFillColorWithColor(cx, CLDRawRGBA(r1, g1, b1, 0.96).CGColor);
                    CGContextAddPath(cx, uw.CGPath);
                    CGContextFillPath(cx);
                    // Lower wing
                    UIBezierPath *lw = [UIBezierPath bezierPath];
                    [lw moveToPoint:CGPointZero];
                    [lw addCurveToPoint:CGPointMake(side * bs * 0.72, bs * 0.62) controlPoint1:CGPointMake(side * bs * 0.88, bs * 0.12) controlPoint2:CGPointMake(side * bs * 0.95, bs * 0.55)];
                    [lw addCurveToPoint:CGPointZero controlPoint1:CGPointMake(side * bs * 0.35, bs * 0.72) controlPoint2:CGPointMake(side * bs * 0.12, bs * 0.35)];
                    [lw closePath];
                    CGContextSetFillColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.94).CGColor);
                    CGContextAddPath(cx, lw.CGPath);
                    CGContextFillPath(cx);
                    // Wing inner spot highlight
                    CGContextSetFillColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.75).CGColor);
                    CGContextFillEllipseInRect(cx, CGRectMake(side * bs * 0.45 - bs * 0.10, -bs * 0.44, bs * 0.20, bs * 0.20));
                }
                CGContextRestoreGState(cx);
            }
            for (int i = 0; i < 14; i++) {
                CGFloat a = rnd() * 2 * M_PI, d = R * (1.20 + rnd() * 0.44);
                CLDDrawSparkle4(cx, c + cos(a) * d, c + sin(a) * d, R * (0.06 + rnd() * 0.08), CLDRawRGBA(i % 2 ? r2 : 1, i % 2 ? g2 : 1, i % 2 ? b2 : 1, 0.88).CGColor);
            }
        } else if ([st isEqualToString:@"sakura"]) {
            // Delicate 5-petal sakura cherry blossoms + floating petals around a luminous ring
            CGFloat haze[] = { r1, g1, b1, 0.56, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.94, CGPointMake(c, c), R * 1.60, 0);
            CGGradientRelease(hg);
            CLDDrawDualRing(cx, c, R * 1.07, R * 0.10, r1, g1, b1, r2, g2, b2, 0.94);

            for (int i = 0; i < 7; i++) {
                CGFloat a = (CGFloat)i / 7.0 * 2 * M_PI - 0.3;
                CGFloat d = R * (i % 2 == 0 ? 1.28 : 1.38);
                CGFloat fx = c + cos(a) * d, fy = c + sin(a) * d;
                CGFloat pr = R * (i % 2 == 0 ? 0.20 : 0.15);
                CGContextSaveGState(cx);
                CGContextTranslateCTM(cx, fx, fy);
                CGContextSetShadowWithColor(cx, CGSizeZero, 3, CLDRawRGBA(r1, g1, b1, 0.65).CGColor);
                for (int p = 0; p < 5; p++) {
                    CGContextSaveGState(cx);
                    CGContextRotateCTM(cx, p * (2 * M_PI / 5.0));
                    UIBezierPath *pet = [UIBezierPath bezierPath];
                    [pet moveToPoint:CGPointZero];
                    [pet addCurveToPoint:CGPointMake(0, -pr) controlPoint1:CGPointMake(-pr * 0.58, -pr * 0.35) controlPoint2:CGPointMake(-pr * 0.42, -pr * 0.96)];
                    [pet addCurveToPoint:CGPointZero controlPoint1:CGPointMake(pr * 0.42, -pr * 0.96) controlPoint2:CGPointMake(pr * 0.58, -pr * 0.35)];
                    [pet closePath];
                    CGContextSetFillColorWithColor(cx, CLDRawRGBA(i % 2 ? r2 : r1, i % 2 ? g2 : g1, i % 2 ? b2 : b1, 0.95).CGColor);
                    CGContextAddPath(cx, pet.CGPath);
                    CGContextFillPath(cx);
                    CGContextRestoreGState(cx);
                }
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(1, 0.96, 0.80, 1.0).CGColor);
                CGContextFillEllipseInRect(cx, CGRectMake(-pr * 0.22, -pr * 0.22, pr * 0.44, pr * 0.44));
                CGContextRestoreGState(cx);
            }
        } else if ([st isEqualToString:@"cyber"]) {
            // Cyberpunk HUD tech ring: segmented neon arcs + corner brackets + circuit ticks
            CGFloat haze[] = { r1, g1, b1, 0.64, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.94, CGPointMake(c, c), R * 1.62, 0);
            CGGradientRelease(hg);

            CGContextSetLineCap(cx, kCGLineCapButt);
            // Outer segmented HUD arcs
            for (int k = 0; k < 4; k++) {
                CGFloat a0 = k * M_PI_2 + 0.16, a1 = (k + 1) * M_PI_2 - 0.16;
                CGContextSetShadowWithColor(cx, CGSizeZero, 5, CLDRawRGBA(k % 2 ? r2 : r1, k % 2 ? g2 : g1, k % 2 ? b2 : b1, 0.95).CGColor);
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(k % 2 ? r2 : r1, k % 2 ? g2 : g1, k % 2 ? b2 : b1, 0.98).CGColor);
                CGContextSetLineWidth(cx, R * 0.10);
                CGContextAddArc(cx, c, c, R * 1.24, a0, a1, 0);
                CGContextStrokePath(cx);
            }
            // Inner crisp tech ring
            CGContextSetShadowWithColor(cx, CGSizeZero, 0, NULL);
            CLDDrawDualRing(cx, c, R * 1.06, R * 0.075, r1, g1, b1, r2, g2, b2, 0.96);
            // 24 radial tick marks
            for (int i = 0; i < 24; i++) {
                CGFloat a = (CGFloat)i / 24.0 * 2 * M_PI;
                CGFloat rIn = R * 1.32, rOut = R * (i % 3 == 0 ? 1.50 : 1.40);
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(i % 2 ? r2 : r1, i % 2 ? g2 : g1, i % 2 ? b2 : b1, i % 3 == 0 ? 0.96 : 0.65).CGColor);
                CGContextSetLineWidth(cx, R * (i % 3 == 0 ? 0.045 : 0.025));
                CGContextMoveToPoint(cx, c + cos(a) * rIn, c + sin(a) * rIn);
                CGContextAddLineToPoint(cx, c + cos(a) * rOut, c + sin(a) * rOut);
                CGContextStrokePath(cx);
            }
        } else if ([st isEqualToString:@"aurora"]) {
            // Flowing Northern Lights multi-ribbon wave aura + twinkling stars
            CGFloat locs[] = { 0.0, 0.42, 0.78, 1.0 };
            CGFloat comps[] = { r2, g2, b2, 0.80, r1, g1, b1, 0.56, r2, g2, b2, 0.20, r1, g1, b1, 0.0 };
            CGGradientRef g = CGGradientCreateWithColorComponents(sp, comps, locs, 4);
            CGContextDrawRadialGradient(cx, g, CGPointMake(c, c), R * 0.92, CGPointMake(c, c), R * 1.72, 0);
            CGGradientRelease(g);
            for (int wave = 0; wave < 3; wave++) {
                UIBezierPath *wp = [UIBezierPath bezierPath];
                for (int i = 0; i <= 72; i++) {
                    CGFloat a = (CGFloat)i / 72.0 * 2 * M_PI;
                    CGFloat rr = R * (1.10 + wave * 0.14 + 0.08 * sin(a * (3 + wave) + wave * 1.4));
                    CGPoint pt = CGPointMake(c + cos(a) * rr, c + sin(a) * rr);
                    if (i == 0) [wp moveToPoint:pt]; else [wp addLineToPoint:pt];
                }
                [wp closePath];
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(wave % 2 ? r2 : r1, wave % 2 ? g2 : g1, wave % 2 ? b2 : b1, 0.88 - wave * 0.18).CGColor);
                CGContextSetLineWidth(cx, R * (0.095 - wave * 0.02));
                CGContextAddPath(cx, wp.CGPath);
                CGContextStrokePath(cx);
            }
            for (int i = 0; i < 14; i++) {
                CGFloat a = rnd() * 2 * M_PI, d = R * (1.18 + rnd() * 0.52);
                CLDDrawSparkle4(cx, c + cos(a) * d, c + sin(a) * d, R * (0.06 + rnd() * 0.09), CLDRawRGBA(1, 1, 1, 0.88).CGColor);
            }
        } else if ([st isEqualToString:@"dragon"]) {
            // Crackling electric lightning arcs + jagged energy aura
            CGFloat haze[] = { r1, g1, b1, 0.70, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.92, CGPointMake(c, c), R * 1.68, 0);
            CGGradientRelease(hg);
            CLDDrawDualRing(cx, c, R * 1.07, R * 0.11, r1, g1, b1, r2, g2, b2, 0.96);

            CGContextSetLineCap(cx, kCGLineCapRound);
            CGContextSetLineJoin(cx, kCGLineJoinRound);
            for (int bolt = 0; bolt < 12; bolt++) {
                CGFloat a0 = (CGFloat)bolt / 12.0 * 2 * M_PI;
                UIBezierPath *bp = [UIBezierPath bezierPath];
                CGFloat curR = R * 1.05, curA = a0;
                [bp moveToPoint:CGPointMake(c + cos(curA) * curR, c + sin(curA) * curR)];
                for (int step = 0; step < 4; step++) {
                    curR += R * (0.12 + rnd() * 0.09);
                    curA += (rnd() - 0.5) * 0.24;
                    [bp addLineToPoint:CGPointMake(c + cos(curA) * curR, c + sin(curA) * curR)];
                }
                CGContextSetShadowWithColor(cx, CGSizeZero, 5, CLDRawRGBA(r1, g1, b1, 0.95).CGColor);
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(r1, g1, b1, 0.95).CGColor);
                CGContextSetLineWidth(cx, R * 0.065);
                CGContextAddPath(cx, bp.CGPath);
                CGContextStrokePath(cx);
                CGContextSetShadowWithColor(cx, CGSizeZero, 0, NULL);
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(MIN(1, r2 + 0.35), MIN(1, g2 + 0.35), MIN(1, b2 + 0.35), 0.98).CGColor);
                CGContextSetLineWidth(cx, R * 0.025);
                CGContextAddPath(cx, bp.CGPath);
                CGContextStrokePath(cx);
            }
        } else if ([st isEqualToString:@"hearts"]) {
            // Romantic glowing ring + 10 plump glossy hearts with white specular highlights
            CGFloat haze[] = { r1, g1, b1, 0.58, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.94, CGPointMake(c, c), R * 1.58, 0);
            CGGradientRelease(hg);
            CLDDrawDualRing(cx, c, R * 1.06, R * 0.11, r1, g1, b1, r2, g2, b2, 0.94);

            for (int i = 0; i < 10; i++) {
                CGFloat a = (CGFloat)i / 10.0 * 2 * M_PI;
                CGFloat d = R * (i % 2 == 0 ? 1.32 : 1.46);
                CGFloat hx = c + cos(a) * d, hy = c + sin(a) * d;
                CGFloat hs = R * (i % 2 == 0 ? 0.18 : 0.13);
                CGContextSaveGState(cx);
                CGContextTranslateCTM(cx, hx, hy);
                CGContextRotateCTM(cx, a + M_PI_2);
                UIBezierPath *hp = [UIBezierPath bezierPath];
                [hp moveToPoint:CGPointMake(0, hs * 0.72)];
                [hp addCurveToPoint:CGPointMake(-hs, -hs * 0.18) controlPoint1:CGPointMake(-hs * 0.9, hs * 0.35) controlPoint2:CGPointMake(-hs, hs * 0.05)];
                [hp addArcWithCenter:CGPointMake(-hs * 0.5, -hs * 0.18) radius:hs * 0.5 startAngle:M_PI endAngle:0 clockwise:YES];
                [hp addArcWithCenter:CGPointMake(hs * 0.5, -hs * 0.18) radius:hs * 0.5 startAngle:M_PI endAngle:0 clockwise:YES];
                [hp addCurveToPoint:CGPointMake(0, hs * 0.72) controlPoint1:CGPointMake(hs, hs * 0.05) controlPoint2:CGPointMake(hs * 0.9, hs * 0.35)];
                [hp closePath];
                CGContextSetShadowWithColor(cx, CGSizeZero, 3, CLDRawRGBA(r1, g1, b1, 0.75).CGColor);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(i % 2 ? r1 : r2, i % 2 ? g1 : g2, i % 2 ? b1 : b2, 0.98).CGColor);
                CGContextAddPath(cx, hp.CGPath);
                CGContextFillPath(cx);
                // Specular highlight dot
                CGContextSetShadowWithColor(cx, CGSizeZero, 0, NULL);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.65).CGColor);
                CGContextFillEllipseInRect(cx, CGRectMake(-hs * 0.62, -hs * 0.42, hs * 0.28, hs * 0.20));
                CGContextRestoreGState(cx);
            }
        } else if ([st isEqualToString:@"frost"]) {
            // Icy crystalline ring + 8 detailed 6-pointed fractal snowflakes + diamond glints
            CGFloat haze[] = { r1, g1, b1, 0.60, r2, g2, b2, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.94, CGPointMake(c, c), R * 1.64, 0);
            CGGradientRelease(hg);
            CLDDrawDualRing(cx, c, R * 1.07, R * 0.10, r1, g1, b1, r2, g2, b2, 0.94);
            CGContextSetLineCap(cx, kCGLineCapRound);
            for (int i = 0; i < 8; i++) {
                CGFloat a = (CGFloat)i / 8.0 * 2 * M_PI;
                CGFloat d = R * (i % 2 == 0 ? 1.38 : 1.24);
                CGFloat fx = c + cos(a) * d, fy = c + sin(a) * d;
                CGFloat fr = R * (i % 2 == 0 ? 0.24 : 0.16);
                CGContextSetStrokeColorWithColor(cx, CLDRawRGBA(i % 2 ? r1 : r2, i % 2 ? g1 : g2, i % 2 ? b1 : b2, 0.98).CGColor);
                CGContextSetLineWidth(cx, MAX(1.2, fr * 0.14));
                for (int arm = 0; arm < 6; arm++) {
                    CGFloat aa = arm * (M_PI / 3.0);
                    CGContextMoveToPoint(cx, fx, fy);
                    CGContextAddLineToPoint(cx, fx + cos(aa) * fr, fy + sin(aa) * fr);
                    for (CGFloat tFrac = 0.45; tFrac <= 0.72; tFrac += 0.26) {
                        CGFloat bx = fx + cos(aa) * (fr * tFrac), by = fy + sin(aa) * (fr * tFrac);
                        for (int s = -1; s <= 1; s += 2) {
                            CGFloat ba = aa + s * 0.72;
                            CGContextMoveToPoint(cx, bx, by);
                            CGContextAddLineToPoint(cx, bx + cos(ba) * (fr * 0.30), by + sin(ba) * (fr * 0.30));
                        }
                    }
                }
                CGContextStrokePath(cx);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(1, 1, 1, 0.90).CGColor);
                CGContextFillEllipseInRect(cx, CGRectMake(fx - fr * 0.14, fy - fr * 0.14, fr * 0.28, fr * 0.28));
            }
        } else if ([st isEqualToString:@"fire"]) {
            // Blazing dual-layer flame tongues (outer c1 + hot c2 inner core) + rising embers
            CGFloat haze[] = { r1, g1, b1, 0.72, r1, g1, b1, 0.0 };
            CGGradientRef hg = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, hg, CGPointMake(c, c), R * 0.92, CGPointMake(c, c), R * 1.68, 0);
            CGGradientRelease(hg);
            const int flames = 26;
            for (int i = 0; i < flames; i++) {
                CGFloat a = (CGFloat)i / flames * 2 * M_PI;
                CGFloat reach = R * (1.38 + (i % 3) * 0.16 + rnd() * 0.12);
                CGFloat w = 0.14 + rnd() * 0.05;
                CGPoint p0 = CGPointMake(c + cos(a - w) * R * 0.96, c + sin(a - w) * R * 0.96);
                CGPoint p1 = CGPointMake(c + cos(a + w) * R * 0.96, c + sin(a + w) * R * 0.96);
                CGPoint tip = CGPointMake(c + cos(a + 0.08) * reach, c + sin(a + 0.08) * reach);
                CGPoint cp1 = CGPointMake(c + cos(a - w * 0.4) * (reach * 0.86), c + sin(a - w * 0.4) * (reach * 0.86));
                CGPoint cp2 = CGPointMake(c + cos(a + w * 0.7) * (reach * 0.86), c + sin(a + w * 0.7) * (reach * 0.86));
                UIBezierPath *fl = [UIBezierPath bezierPath];
                [fl moveToPoint:p0];
                [fl addQuadCurveToPoint:tip controlPoint:cp1];
                [fl addQuadCurveToPoint:p1 controlPoint:cp2];
                [fl closePath];
                CGContextSaveGState(cx);
                [fl addClip];
                CGFloat fcol[] = { r2, g2, b2, 0.98, r1, g1, b1, 0.10 };
                CGGradientRef fg = CGGradientCreateWithColorComponents(sp, fcol, gl, 2);
                CGContextDrawLinearGradient(cx, fg, CGPointMake(c + cos(a) * R, c + sin(a) * R), tip, 0);
                CGGradientRelease(fg);
                CGContextRestoreGState(cx);
            }
            for (int i = 0; i < 18; i++) {
                CGFloat a = rnd() * 2 * M_PI, d = R * (1.35 + rnd() * 0.48), rr = S * (0.004 + rnd() * 0.007);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.75 + rnd() * 0.25).CGColor);
                CGContextFillEllipseInRect(cx, CGRectMake(c + cos(a) * d - rr, c + sin(a) * d - rr, rr * 2, rr * 2));
            }
        } else {
            // Default: "rays" — radiant haze, 36 uneven tapered light rays & sparks
            CGFloat haze[] = { r1, g1, b1, 0.72, r1, g1, b1, 0.0 };
            CGGradientRef g = CGGradientCreateWithColorComponents(sp, haze, gl, 2);
            CGContextDrawRadialGradient(cx, g, CGPointMake(c, c), R * 0.9, CGPointMake(c, c), R * 1.62, 0);
            CGGradientRelease(g);
            CGContextSaveGState(cx);
            CGContextSetShadowWithColor(cx, CGSizeZero, 5, CLDRawRGBA(r1, g1, b1, 0.92).CGColor);
            const int n = 36;
            for (int i = 0; i < n; i++) {
                CGFloat a = (CGFloat)i / n * 2 * M_PI + rnd() * 0.07;
                CGFloat len = R * (1.32 + rnd() * 0.5), w = 0.04 + rnd() * 0.035;
                CGPoint p0 = CGPointMake(c + cos(a - w) * R * 0.96, c + sin(a - w) * R * 0.96);
                CGPoint p1 = CGPointMake(c + cos(a + w) * R * 0.96, c + sin(a + w) * R * 0.96);
                CGPoint tip = CGPointMake(c + cos(a) * len, c + sin(a) * len);
                CGContextBeginPath(cx);
                CGContextMoveToPoint(cx, p0.x, p0.y);
                CGContextAddLineToPoint(cx, tip.x, tip.y);
                CGContextAddLineToPoint(cx, p1.x, p1.y);
                CGContextClosePath(cx);
                CGContextSaveGState(cx);
                CGContextClip(cx);
                CGFloat rcol[] = { r2, g2, b2, 0.96, r1, g1, b1, 0.0 };
                CGGradientRef rg = CGGradientCreateWithColorComponents(sp, rcol, gl, 2);
                CGContextDrawLinearGradient(cx, rg, CGPointMake(c + cos(a) * R, c + sin(a) * R), tip, 0);
                CGGradientRelease(rg);
                CGContextRestoreGState(cx);
            }
            CGContextRestoreGState(cx);
            for (int i = 0; i < 18; i++) {
                CGFloat a = rnd() * 2 * M_PI, d = R * (1.3 + rnd() * 0.55), rr = S * (0.003 + rnd() * 0.005);
                CGContextSetFillColorWithColor(cx, CLDRawRGBA(r2, g2, b2, 0.55 + rnd() * 0.45).CGColor);
                CGContextFillEllipseInRect(cx, CGRectMake(c + cos(a) * d - rr, c + sin(a) * d - rr, rr * 2, rr * 2));
            }
        }
        CGColorSpaceRelease(sp);
    }];
    if (img) [cache setObject:img forKey:key];
    return img;
}

UIImage *CLDCustomFramePreview(NSString *style, NSString *c1Hex, NSString *c2Hex, CGFloat size) {
    return CLDCustomFrameImage(style, c1Hex, c2Hex, MAX(44, size));
}

// The picture's own shape: our mask on it or on a same-size wrapper (a shaped avatar), a circle otherwise.
static BOOL CLDPicShaped(UIView *pic) {
    CGSize s = pic.bounds.size;
    UIView *v = pic;
    for (int i = 0; v && i < 4; i++, v = v.superview) {
        if (fabs(v.bounds.size.width - s.width) > 1.5 || fabs(v.bounds.size.height - s.height) > 1.5) break;
        if (objc_getAssociatedObject(v, kMaskKey)) return gShape != 0;
    }
    return NO;
}

// Where the glow lives: the first ancestor clearly bigger than the picture (outside every same-size wrapper and its
// shape mask), preferring one that does not clip; `block` is the child of it that holds the picture.
// 2.1.45 (owner's photo of the inbox's story row: «рамки обрезаются, сделай, чтобы они просто налезали друг на друга»):
// a list's cell (and its content) clipped the rays at its own edges, where the next cell begins. Such a cell is no longer a
// limit for the glow: it stops clipping, and the glows of neighbours simply lie over each other.
static BOOL CLDIsListCell(UIView *v) {
    if ([v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UITableViewCell.class]) return YES;
    UIView *up = v.superview;
    return ([up isKindOfClass:UICollectionViewCell.class] && ((UICollectionViewCell *)up).contentView == v)
        || ([up isKindOfClass:UITableViewCell.class] && ((UITableViewCell *)up).contentView == v);
}
static UIView *CLDAngelHost(UIView *pic, UIView **blockOut) {
    CGFloat D = pic.bounds.size.width;
    UIView *block = pic, *host = pic.superview, *firstBig = nil, *firstBlock = nil;
    for (int i = 0; host && i < 7; i++, block = host, host = host.superview) {
        if ([host isKindOfClass:UIWindow.class]) break;
        BOOL big = host.bounds.size.width >= D * 1.08 && host.bounds.size.height >= D * 1.08;
        if (!big) continue;
        if (CLDClips(host) && !host.layer.mask && CLDIsListCell(host) && host.bounds.size.width < D * 3) {
            CLDSetUnclip(host, YES);   // a cell of a row of avatars: the rays may leave it
            continue;
        }
        if (!firstBig) { firstBig = host; firstBlock = block; }
        if (!CLDClips(host) || [host isKindOfClass:UIScrollView.class]) { *blockOut = block; return host; }
        if (host.bounds.size.width > D * 4) break;   // past the avatar's block: a clipping card / cell is the limit
    }
    *blockOut = firstBlock;
    return firstBig;
}

// Visible as much as the picture is (TikTok hides / fades the picture itself while it loads or opens a viewer).
static CGFloat CLDAngelAlpha(UIView *pic, UIView *host) {
    CGFloat a = 1;
    for (UIView *v = pic; v && v != host; v = v.superview) {
        if (v.hidden) return 0;
        a *= v.alpha;
    }
    return a;
}

static void CLDAngelFollow(UIView *pic);
static BOOL gAngelMoved;
static CFTimeInterval gAngelBusyUntil;
@interface CLDAngelClock : NSObject
@end
@implementation CLDAngelClock
- (void)tick:(CADisplayLink *)l {
    NSArray *pics = gAngelPics.allObjects;
    if (!pics.count) { [gAngelLink invalidate]; gAngelLink = nil; return; }
    gAngelMoved = NO;
    for (UIView *p in pics) CLDAngelFollow(p);
    // 2.1.47: asleep once no glow has moved for half a second (the run-loop observer wakes it), like the frames
    CFTimeInterval now = CACurrentMediaTime();
    if (gAngelMoved) gAngelBusyUntil = now + 0.5;
    else if (now > gAngelBusyUntil) l.paused = YES;
}
@end
static void CLDAngelWake(void) {
    gAngelBusyUntil = CACurrentMediaTime() + 0.5;
    if (gAngelLink.paused) gAngelLink.paused = NO;
}

static const void *kAngelSentinelKey = &kAngelSentinelKey;
static const void *kCellFramedKey = &kCellFramedKey;
static const void *kCellReuseGenKey = &kCellReuseGenKey;
static const void *kAwaitingFreshImgKey = &kAwaitingFreshImgKey;

@interface CLDAngelDeallocSentinel : NSObject
@property (nonatomic, strong) CALayer *layer;
@end
@implementation CLDAngelDeallocSentinel
- (void)dealloc {
    CALayer *l = _layer;
    _layer = nil;
    if (!l) return;
    if (NSThread.isMainThread) {
        [l removeAllAnimations];
        [l removeFromSuperlayer];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            [l removeAllAnimations];
            [l removeFromSuperlayer];
        });
    }
}
@end

static UIView *CLDEnclosingCell(UIView *v) {
    for (UIView *cur = v.superview; cur; cur = cur.superview) {
        if ([cur isKindOfClass:UITableViewCell.class] || [cur isKindOfClass:UICollectionViewCell.class]) return cur;
    }
    return nil;
}

static NSUInteger CLDCellReuseGen(UIView *v) {
    UIView *cell = CLDEnclosingCell(v);
    return cell ? [objc_getAssociatedObject(cell, kCellReuseGenKey) unsignedIntegerValue] : 0;
}

static void CLDAngelOff(UIView *pic) {
    CLDAngelDeallocSentinel *sen = objc_getAssociatedObject(pic, kAngelSentinelKey);
    if (sen) {
        sen.layer = nil;
        objc_setAssociatedObject(pic, kAngelSentinelKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CALayer *g = objc_getAssociatedObject(pic, kAngelKey);
    if (g) {
        [g removeAllAnimations];
        [g removeFromSuperlayer];
        objc_setAssociatedObject(pic, kAngelKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [gAngelPics removeObject:pic];
    }
    objc_setAssociatedObject(pic, kAngelUIDKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(pic, kAngelFileKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(pic, kAngelPicKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(pic, kAngelAtKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void CLDClearAngelTree(UIView *v, int depth) {
    if (!v) return;
    CLDAngelOff(v);
    if ([v isKindOfClass:UIImageView.class]) {
        objc_setAssociatedObject(v, kAwaitingFreshImgKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (depth <= 0) return;
    for (UIView *sub in v.subviews) CLDClearAngelTree(sub, depth - 1);
}

static void CLDPrepareCellForReuse(UIView *cell) {
    if (!cell) return;
    NSUInteger gen = [objc_getAssociatedObject(cell, kCellReuseGenKey) unsignedIntegerValue] + 1;
    objc_setAssociatedObject(cell, kCellReuseGenKey, @(gen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSHashTable<UIView *> *tracked = objc_getAssociatedObject(cell, kCellFramedKey);
    if (tracked) {
        for (UIView *pic in tracked.allObjects) {
            CLDAngelOff(pic);
            objc_setAssociatedObject(pic, kAwaitingFreshImgKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [tracked removeAllObjects];
    }
    CLDClearAngelTree(cell, 12);
}

// Puts the glow under the picture's block, on its centre, sized to it; a story ring drawn beside the picture (a
// sibling around the same centre) stays above it.
static void CLDAngelFollow(UIView *pic) {
    CALayer *g = objc_getAssociatedObject(pic, kAngelKey);
    if (!g) return;
    if (!pic.window) { if (g.opacity != 0) { [CATransaction begin]; [CATransaction setDisableActions:YES]; g.opacity = 0; [CATransaction commit]; } return; }
    UIView *block = nil, *host = CLDAngelHost(pic, &block);
    if (!host || !block) { CLDAngelOff(pic); return; }
    CGFloat D = pic.bounds.size.width;
    CGPoint c = [pic convertPoint:CGPointMake(CGRectGetMidX(pic.bounds), CGRectGetMidY(pic.bounds)) toView:host];
    CGRect onScreen = [pic convertRect:pic.bounds toView:nil];
    CGFloat alpha = onScreen.size.width > 200 ? 0 : CLDAngelAlpha(pic, host);   // a picture blown up by a viewer: no glow
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (g.superlayer != host.layer || ![[g valueForKey:@"cldBlock"] isEqual:[NSValue valueWithNonretainedObject:block]]) {
        CALayer *below = block.layer;
        for (UIView *s in host.subviews) {
            if (s == block) break;
            CGRect f = s.frame;
            if (!s.hidden && fabs(CGRectGetMidX(f) - c.x) < 3 && fabs(CGRectGetMidY(f) - c.y) < 3 && f.size.width > D * 0.9 && f.size.width < D * 1.7) { below = s.layer; break; }
        }
        [g removeFromSuperlayer];
        [host.layer insertSublayer:g below:below];
        [g setValue:[NSValue valueWithNonretainedObject:block] forKey:@"cldBlock"];
    }
    if (fabs(g.position.x - c.x) > 0.1 || fabs(g.position.y - c.y) > 0.1) { g.position = c; gAngelMoved = YES; }
    if (fabs(g.opacity - alpha) > 0.01) { g.opacity = alpha; gAngelMoved = YES; }
    for (UIView *v = pic; v && v != host; v = v.superview) if (v.layer.animationKeys.count) { gAngelMoved = YES; break; }
    BOOL shaped = CLDPicShaped(pic);
    BOOL frameSpin = [[g valueForKey:@"cldSpin"] boolValue];
    BOOL spin = (shaped && gSpin && gEnabled) || frameSpin;
    NSInteger sig = ((NSInteger)lround(D * 4) << 14) | ((NSInteger)lround(gSpinSecs * 10) << 7) | (shaped ? (gShape & 63) : 0) | (spin ? 64 : 0);
    if ([[g valueForKey:@"cldSig"] integerValue] != sig) {
        [g setValue:@(sig) forKey:@"cldSig"];
        CGFloat S = D * kAngelSpan;
        g.bounds = CGRectMake(0, 0, S, S);
        CALayer *rays = g.sublayers.count > 0 ? g.sublayers[0] : nil;
        CAShapeLayer *rim = g.sublayers.count > 1 ? (CAShapeLayer *)g.sublayers[1] : nil;
        rays.frame = g.bounds;
        rim.frame = CGRectMake((S - D) / 2, (S - D) / 2, D, D);
        // A hair larger than the picture: a thin bright line shows around its shape, the glow spills from it.
        CGRect pr = CGRectInset(rim.bounds, -D * 0.018, -D * 0.018);
        rim.path = (shaped ? CLDAvatarPath(pr) : [UIBezierPath bezierPathWithOvalInRect:pr]).CGPath;
        rim.shadowRadius = MAX(3, D * 0.075);
        rim.shadowPath = rim.path;
        [CLDShapes spinLayer:rays seconds:(frameSpin && !(shaped && gSpin && gEnabled) ? 14.0 : gSpinSecs) on:spin];
        [CLDShapes spinLayer:rim seconds:gSpinSecs on:(shaped && gSpin && gEnabled)];
    }
    [CATransaction commit];
}

static const void *kAngelUIDKey = &kAngelUIDKey;
static void CLDAngelSetFrame(UIView *pic, NSString *fid, NSString *uid) {
    BOOL on = fid.length > 0;
    CALayer *g = objc_getAssociatedObject(pic, kAngelKey);
    if (!on || pic.bounds.size.width < 18 || fabs(pic.bounds.size.width - pic.bounds.size.height) > 3) {
        objc_setAssociatedObject(pic, kAngelUIDKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        CLDAngelOff(pic);
        return;
    }
    if (uid.length) objc_setAssociatedObject(pic, kAngelUIDKey, uid, OBJC_ASSOCIATION_COPY_NONATOMIC);
    NSDictionary *def = [fid isEqualToString:@"_own"]
        ? (uid.length ? [CLDRegistry.shared ownFrameForUID:uid] : nil)
        : [CLDRegistry.shared frameDefForID:fid];
    if (!def && uid.length) def = [CLDRegistry.shared frameInfoForUID:uid];
    NSString *st = def[@"style"] ?: @"rays";
    NSString *c1 = def[@"c1"] ?: @"#FFD65A";
    NSString *c2 = def[@"c2"] ?: @"#FFF3C4";
    BOOL spin = [def[@"spin"] boolValue];
    NSString *fKey = [NSString stringWithFormat:@"%@|%@|%@|%@|%d", fid, st, c1, c2, spin];
    if (!g) {
        g = [CALayer layer];
        g.name = @"cld.angel";
        CALayer *rays = [CALayer layer];
        rays.name = @"cld.angelRays";
        rays.contentsGravity = kCAGravityResize;
        CABasicAnimation *b = [CABasicAnimation animationWithKeyPath:@"opacity"];
        b.fromValue = @0.78;
        b.toValue = @1.0;
        b.duration = 2.6;
        b.autoreverses = YES;
        b.repeatCount = HUGE_VALF;
        b.removedOnCompletion = NO;
        b.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        CLDCapRate(b, 30);
        [rays addAnimation:b forKey:@"cld.breathe"];
        CLDAngelDeallocSentinel *sen = [CLDAngelDeallocSentinel new];
        sen.layer = g;
        objc_setAssociatedObject(pic, kAngelSentinelKey, sen, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIView *cell = CLDEnclosingCell(pic);
        if (cell) {
            NSHashTable<UIView *> *tracked = objc_getAssociatedObject(cell, kCellFramedKey);
            if (!tracked) {
                tracked = [NSHashTable weakObjectsHashTable];
                objc_setAssociatedObject(cell, kCellFramedKey, tracked, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            [tracked addObject:pic];
        }
        [g addSublayer:rays];
        CAShapeLayer *rim = [CAShapeLayer layer];
        rim.name = @"cld.angelRim";
        rim.shadowOpacity = 1;
        rim.shadowOffset = CGSizeZero;
        [g addSublayer:rim];
        objc_setAssociatedObject(pic, kAngelKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gAngelPics) gAngelPics = [NSHashTable weakObjectsHashTable];
        [gAngelPics addObject:pic];
    }
    if (![[g valueForKey:@"cldFKey"] isEqualToString:fKey]) {
        [g setValue:fKey forKey:@"cldFKey"];
        [g setValue:@(spin) forKey:@"cldSpin"];
        [g setValue:@0 forKey:@"cldSig"];
        CALayer *rays = g.sublayers.count > 0 ? g.sublayers[0] : nil;
        CAShapeLayer *rim = g.sublayers.count > 1 ? (CAShapeLayer *)g.sublayers[1] : nil;
        UIImage *img = CLDCustomFrameImage(st, c1, c2, 300);
        rays.contents = (__bridge id)img.CGImage;
        rays.contentsScale = img.scale;
        uint32_t h1 = CLDHexFromStr(c1, 0xFFD65A), h2 = CLDHexFromStr(c2, 0xFFF3C4);
        CGFloat r1, g1, b1, r2, g2, b2;
        CLDRGBFromHex(h1, &r1, &g1, &b1);
        CLDRGBFromHex(h2, &r2, &g2, &b2);
        rim.fillColor = CLDRawRGBA(r2, g2, b2, 1).CGColor;
        rim.shadowColor = CLDRawRGBA(r1, g1, b1, 1).CGColor;
    }
    CLDAngelFollow(pic);
    // The avatar's block can move without the picture's own layout (a header that slides, a ring that appears):
    // while glows exist, each is put back on its picture every frame (a position write only when it moved).
    if (gAngelLink) CLDAngelWake();
    if (!gAngelLink) {
        static CLDAngelClock *clock;
        if (!clock) clock = [CLDAngelClock new];
        static CFRunLoopObserverRef obs;
        if (!obs) {
            obs = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopBeforeWaiting, true, 1999100,
                                                     ^(__unused CFRunLoopObserverRef o, __unused CFRunLoopActivity a) {
                if (!gAngelLink || !gAngelLink.paused) return;
                if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
                gAngelMoved = NO;
                @try { for (UIView *p in gAngelPics.allObjects) CLDAngelFollow(p); } @catch (__unused NSException *e) {}
                if (gAngelMoved) CLDAngelWake();
            });
            CFRunLoopAddObserver(CFRunLoopGetMain(), obs, kCFRunLoopCommonModes);
        }
        gAngelBusyUntil = CACurrentMediaTime() + 0.5;
        gAngelLink = [CADisplayLink displayLinkWithTarget:clock selector:@selector(tick:)];
        if (@available(iOS 15.0, *)) gAngelLink.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 120);
        [gAngelLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
}

static void CLDShapeAvatarEx(UIView *host, UIView *inner, BOOL byURL) {
    @try {
        UIImageView *iv = CLDFindImageView(inner ?: host, 3);
        UIView *target = iv ?: inner ?: host;
        CLDHideNotesNear(target);   // 0.73: «Скрывать «мысли»»
        // 0.69 (owner's photo: two outlines around one avatar, one bigger and shifted): the LARGEST
        // picture inside can change (a story / live ring image appears or goes), and the picture
        // that was the avatar before kept our outline, mask and frame. They come off it now.
        CLDAvatarWeakBox *box = objc_getAssociatedObject(host, kTargetKey);
        UIView *prev = box.obj;
        if (prev && prev != target) {
            CLDSetBorder(prev, NO);
            if (objc_getAssociatedObject(prev, kMaskKey) && ![target isDescendantOfView:prev]) CLDSetMask(prev, NO);
            CLDFrameDeco *old = objc_getAssociatedObject(prev, kDecoKey);
            if (old) CLDDropDeco(old);
            CLDAngelOff(prev);
            CLDSetBadgeRing(prev, 0);
        }
        if (!box) { box = [CLDAvatarWeakBox new]; objc_setAssociatedObject(host, kTargetKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        box.obj = target;
        CLDDropStaleBorders(inner ?: host, target, 4);
        int mine = CLDActive() ? 1 : 0;
        if (mine && !gBanners && CLDInBanner(target)) mine = 0;   // also takes an old shape off
        if (mine && byURL) mine = CLDURLIsAvatar(iv);
        // Frames: their own switch, same avatar test (banners never get one).
        {
            NSString *uid = CLDUIDString(gShapeUID), *file = CLDAvatarFile(iv);
            BOOL awaitingFresh = [objc_getAssociatedObject(target, kAwaitingFreshImgKey) boolValue] ||
                                 (iv && [objc_getAssociatedObject(iv, kAwaitingFreshImgKey) boolValue]);
            if (uid.length) {
                objc_setAssociatedObject(target, kAwaitingFreshImgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (iv) objc_setAssociatedObject(iv, kAwaitingFreshImgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                awaitingFresh = NO;
            }
            // Never write uid->file back into gFileUIDStore here: during cell reuse, the old UIImageView URL
            // may still be attached while gShapeUID already holds the new cell's UID, poisoning future lookups.
            if (!uid && file && !awaitingFresh) uid = CLDFileUIDGet(file);
            // Your own avatar, wherever it is shown (0.99). 2.1.6: no longer behind the old self-picked frame switch
            // (always off since 2.1.4), which kept your own glow from ever being found.
            if (!uid && file && !awaitingFresh && [CLDMyAvatarFiles() containsObject:file]) uid = CLDRegistry.shared.currentUID;
            NSString *fid = uid.length ? [CLDRegistry.shared frameIDForUID:uid] : nil;
            BOOL ok = fid.length > 0 && !CLDInBanner(target) && (!byURL || CLDURLIsAvatar(iv) == 1);
            // 2.1.19 / 2.1.22 / 2.1.31: keep weak reference to the UIImage (CLDAvatarWeakBox, never raw nonretained pointer)
            // so a freed/recycled UIImage at the same address can never falsely match another user's avatar.
            UIImage *shown = [iv isKindOfClass:UIImageView.class] ? iv.image : nil;
            if (uid) {
                BOOL had = objc_getAssociatedObject(target, kAngelKey) != nil;
                CLDAngelSetFrame(target, ok ? fid : nil, uid);
                objc_setAssociatedObject(target, kAngelFileKey, ok ? file : nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
                CLDAvatarWeakBox *pbox = nil;
                if (ok && shown) { pbox = [CLDAvatarWeakBox new]; pbox.obj = shown; }
                objc_setAssociatedObject(target, kAngelPicKey, pbox, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (ok && !had) objc_setAssociatedObject(target, kAngelAtKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (ok != had) {
                    static int said;
                    if (said++ < 40) CLDLog(@"frame: glow %@ %@ in %@", ok ? @"on" : @"off", uid, NSStringFromClass(host.class));
                }
            } else if (objc_getAssociatedObject(target, kAngelKey)) {
                NSString *had = objc_getAssociatedObject(target, kAngelFileKey);
                CLDAvatarWeakBox *pbox = objc_getAssociatedObject(target, kAngelPicKey);
                UIImage *prevImg = pbox.obj;
                BOOL samePicture = (file && had && [file isEqualToString:had]) || (shown && prevImg && prevImg == shown);
                // Only treat as "same avatar finishing initial load" if there was NO previous image (prevImg == nil).
                // A reused collection/table cell that already had another user's UIImage must drop the old frame immediately.
                BOOL loading = !prevImg && !file && shown && CACurrentMediaTime() - [objc_getAssociatedObject(target, kAngelAtKey) doubleValue] < 2.5;
                if (!samePicture && loading) {
                    CLDAvatarWeakBox *nb = [CLDAvatarWeakBox new];
                    nb.obj = shown;
                    objc_setAssociatedObject(target, kAngelPicKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    CLDAngelFollow(target);
                } else if (!samePicture) {
                    CLDAngelSetFrame(target, nil, nil);
                    static int said;
                    if (said++ < 40) CLDLog(@"frame: glow off in %@ (another picture, user unknown)", NSStringFromClass(host.class));
                } else CLDAngelFollow(target);
            }
            // The overlays and badge rings of older versions come off.
            if (objc_getAssociatedObject(target, kDecoKey)) CLDPlaceDecoKind(target, 0);
            if (objc_getAssociatedObject(target, kBRingKey)) CLDSetBadgeRing(target, 0);
        }
        if (mine < 0) {
            // Image URL not set yet (plain UIImageView loads late): look again shortly, 3 tries.
            NSInteger n = [objc_getAssociatedObject(host, kRetryKey) integerValue];
            if (n < 3) {
                objc_setAssociatedObject(host, kRetryKey, @(n + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                __weak UIView *wh = host;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ [wh setNeedsLayout]; });
            }
            return;
        }
        objc_setAssociatedObject(host, kRetryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGSize s = target.bounds.size;
        // A same-size wrapper ABOVE the host often holds the round clip (cornerRadius +
        // masksToBounds); a squircle/rounded square inside a circle clip still looks round,
        // so those wrappers get the shape too. Bigger views (the "+" / live badge holders) stop the walk.
        int above = 0;
        UIView *child = nil, *v = target;
        for (; v && above <= 3; child = v, v = v.superview) {
            BOOL sameSize = fabs(v.bounds.size.width - s.width) < 1.5 && fabs(v.bounds.size.height - s.height) < 1.5;
            if (v != target && !sameSize) break;
            if (v != target && (CLDHasOtherContent(v, child) || CLDHasBadgeIn(v, 3))) { CLDSetMask(v, NO); CLDSetUnclip(v, mine == 1); }
            else CLDSetMask(v, mine == 1);
            if (v == host || above) above++;
        }
        // Wrappers further up that were the picture's size in an EARLIER layout still carry our
        // shape mask. Owner's inbox dump 0.32: a reused chat row now showing a story (picture
        // 56 → 52 pt, ring 64 pt) kept the 56 pt mask from its no-story state, so our ring was
        // drawn (cld.ring present) and cut away — "the ring sometimes isn't there". Take them off.
        for (int up = 0; v && up < 3; up++, v = v.superview)
            if (objc_getAssociatedObject(v, kMaskKey)) CLDSetMask(v, NO);
        CLDSetBorder(target, mine == 1);
        if (mine == 1) {   // keep online dots / badges out of the shape clip (owner 0.56)
            UIView *scope = host;
            for (int i = 0; i < 2 && scope.superview && scope.bounds.size.width < 120; i++) scope = scope.superview;
            CLDFreeAvatarBadges(scope, 5);
        }
    } @catch (__unused NSException *e) {}
}

static void CLDShapeAvatar(UIView *host, UIView *inner, id uid) {
    gShapeUID = uid;
    CLDShapeAvatarEx(host, inner, NO);
    gShapeUID = nil;
}

static void CLDRelayout(UIView *v) {
    [v setNeedsLayout];   // every hooked avatar re-decides in its own layout pass
    for (UIView *sub in v.subviews) CLDRelayout(sub);
}

static void CLDReadSettings(void) {
    gEnabled = [CLDSettings.shared boolForKey:@"feature.avatarShape"];
    gShape   = [CLDSettings.shared integerForKey:@"avatar.shape"];
    gBorder  = NO;   // 2.1.4 (owner): the avatar outline is removed
    gBanners = [CLDSettings.shared boolForKey:@"avatar.banners"];
    gSpin    = [CLDSettings.shared boolForKey:@"avatar.spin"];
    gFrame   = 0;    // 2.1.4: no self-picked frames any more — only the ones given on the server (gSocialFrames)
    @try { gSocialFrames = [CLDRegistry.shared anyFrames]; } @catch (__unused NSException *e) {}
    // A badge frame shows only while the badge is held: checked when drawn (CLDFrameKindForUID).
    double secs = [[CLDSettings.shared objectForKey:@"avatar.spinSpeed"] doubleValue];
    gSpinSecs = secs >= 1 && secs <= 30 ? secs : 8;
    unsigned hex = 0;
    NSString *h = [CLDSettings.shared objectForKey:@"avatar.borderColor"];
    if (![h isKindOfClass:NSString.class]) h = nil;
    if (h.length == 6 && [[NSScanner scannerWithString:h] scanHexInt:&hex])
        gBorderColor = [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0 green:((hex >> 8) & 0xFF) / 255.0 blue:(hex & 0xFF) / 255.0 alpha:1];
    else gBorderColor = UIColor.blackColor;
}

void CLDAvatarRefresh(void) {
    BOOL e = gEnabled, b = gBorder, bn = gBanners, sp = gSpin, sf = gSocialFrames; NSInteger sh = gShape, fr = gFrame; UIColor *c = gBorderColor; double ss = gSpinSecs;
    CLDReadSettings();
    if (e == gEnabled && sh == gShape && b == gBorder && bn == gBanners && [c isEqual:gBorderColor] && sp == gSpin && ss == gSpinSecs && fr == gFrame && sf == gSocialFrames) return;
    if (fr != gFrame) dispatch_async(dispatch_get_main_queue(), ^{
        CLDDecoSweep();   // off / another frame: old overlays go
        for (CALayer *r in gBRings.allObjects) [r removeFromSuperlayer];   // rings come back on the next layout
    });
    // Everything already shaped is re-shaped in place (on screen or not); visible avatars
    // also re-run their hooked layout, which covers ones that had no shape yet.
    dispatch_async(dispatch_get_main_queue(), ^{
        for (UIView *v in gTouched.allObjects) {
            BOOL masked = objc_getAssociatedObject(v, kMaskKey) != nil, stroked = objc_getAssociatedObject(v, kBorderKey) != nil;
            BOOL on = CLDActive() && (gBanners || !CLDInBanner(v));
            if (masked) CLDSetMask(v, on);
            if (stroked || (masked && [v isKindOfClass:UIImageView.class])) CLDSetBorder(v, on);
        }
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if (![s isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)s).windows) CLDRelayout(w);
        }
    });
}

void CLDAvatarInit(void) {
    CLDReadSettings();
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *x) {
        if (![CLDSettings.shared boolForKey:@"avatar.hideThoughts"]) CLDShowHiddenNotes();
    }];
    // The comment field rides up with the keyboard over the list: overlays look again (0.70).
    for (NSString *n in @[UIKeyboardDidShowNotification, UIKeyboardDidHideNotification, UIKeyboardDidChangeFrameNotification])
        [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *x) {
            if (gFrame > 0 || gSocialFrames) CLDDecoSweep();
        }];
    // Re-apply frames immediately to all active avatars and relayout every visible window.
    void (^refreshAllFrames)(void) = ^{
        gSocialFrames = [CLDRegistry.shared anyFrames];
        for (UIView *p in [gAngelPics.allObjects copy]) {
            NSString *u = objc_getAssociatedObject(p, kAngelUIDKey);
            if (!u.length) {
                NSString *f = objc_getAssociatedObject(p, kAngelFileKey);
                if (f.length) u = CLDFileUIDGet(f);
            }
            if (u.length) {
                NSString *newFID = [CLDRegistry.shared frameIDForUID:u];
                CLDAngelSetFrame(p, newFID, u);
            }
        }
        CLDDecoSweep();
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) CLDRelayout(w);
        }
    };
    [NSNotificationCenter.defaultCenter addObserverForName:CLDRegistryNamesChangedNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *x) {
        refreshAllFrames();
    }];
    // The server's frames (everyone's): every 90 s CLDSocial fetches me.json and says so; visible
    // avatars decide again when someone's frame changed.
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDSocialChanged" object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *x) {
        static NSString *lastSig;
        NSMutableArray *parts = [NSMutableArray array];
        id meAll = [CLDSettings.shared objectForKey:@"social.meCache"];
        if ([meAll isKindOfClass:NSDictionary.class])
            for (NSString *u in [[(NSDictionary *)meAll allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
                id e = ((NSDictionary *)meAll)[u];
                if (![e isKindOfClass:NSDictionary.class]) continue;
                id f = e[@"frame"];
                id fp = e[@"framePick"];
                id ow = e[@"ownFrame"];
                if (([f respondsToSelector:@selector(integerValue)] && [f integerValue] > 0) ||
                    ([fp isKindOfClass:NSString.class] && [(NSString *)fp length]) ||
                    [ow isKindOfClass:NSDictionary.class]) {
                    NSString *owSig = [ow isKindOfClass:NSDictionary.class]
                        ? [NSString stringWithFormat:@"%@:%@:%@:%@", ow[@"style"] ?: @"", ow[@"c1"] ?: @"", ow[@"c2"] ?: @"", ow[@"spin"] ?: @""]
                        : @"";
                    [parts addObject:[NSString stringWithFormat:@"%@=%@|%@|%@", u, f ?: @"", fp ?: @"", owSig]];
                }
            }
        id locPick = [CLDSettings.shared objectForKey:@"meow.badges.framePick"];
        if (locPick) [parts addObject:[NSString stringWithFormat:@"loc=%@", locPick]];
        gSocialFrames = [CLDRegistry.shared anyFrames];   // 2.1.4: frames come from badges.json now
        [parts addObject:gSocialFrames ? @"frames" : @"none"];
        NSString *sig = [parts componentsJoinedByString:@","];
        if ([sig isEqualToString:lastSig ?: @""]) return;
        lastSig = sig;
        refreshAllFrames();
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification
                                                    object:nil queue:nil
                                                usingBlock:^(__unused NSNotification *n) {
        CLDAvatarRefresh();
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification
                                                    object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        if (gAngelLink) gAngelLink.paused = YES;
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
                                                    object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        if (gAngelLink && gAngelPics.count) CLDAngelWake();
    }];
}

// 0.72 (owner: «функция скрытия «мыслей», которая включается при включении рамок»):
// avatar.hideThoughts — the thought bubble over the profile avatar (TTKThoughtBubbleBackgroundView,
// with its TTKThoughtContentView) is kept hidden; switching it off gives TikTok's state back.
static BOOL CLDHideThoughts(void) { return [CLDSettings.shared boolForKey:@"avatar.hideThoughts"]; }
static const void *kThoughtWasKey = &kThoughtWasKey;   // TikTok's own hidden state while we hide it
%hook TTKStoryNoteBubbleView
- (void)setHidden:(BOOL)hidden {
    %orig(CLDHideThoughts() ? YES : hidden);
}
- (void)didMoveToWindow {
    %orig;
    if (CLDHideThoughts() && ((UIView *)self).window) ((UIView *)self).hidden = YES;
}
%end

%hook TTKThoughtBubbleBackgroundView
- (void)setHidden:(BOOL)hidden {
    if (CLDHideThoughts()) {
        objc_setAssociatedObject(self, kThoughtWasKey, @(hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        hidden = YES;
    }
    %orig(hidden);
}
- (void)didMoveToWindow {
    %orig;
    UIView *v = (UIView *)self;
    if (v.window && CLDHideThoughts() && !v.hidden) {
        objc_setAssociatedObject(self, kThoughtWasKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        v.hidden = YES;
    } else if (v.window && !CLDHideThoughts()) {
        NSNumber *was = objc_getAssociatedObject(self, kThoughtWasKey);
        if (was) { objc_setAssociatedObject(self, kThoughtWasKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); v.hidden = was.boolValue; }
    }
}
- (void)layoutSubviews {
    %orig;
    UIView *v = (UIView *)self;
    if (CLDHideThoughts() && !v.hidden) v.hidden = YES;
}
%end

// 0.69: overlays sit above the screen, so a list that scrolls moves its avatars' overlays itself.
%hook UIScrollView
- (void)setContentOffset:(CGPoint)offset {
    %orig;
    if (gFrame <= 0 && !gSocialFrames) return;
    NSHashTable *t = objc_getAssociatedObject(self, kScrollDecosKey);
    if (!t.count) return;
    @try { for (CLDFrameDeco *d in t.allObjects) CLDLayoutDeco(d); } @catch (__unused NSException *e) {}
}
%end

%hook TTKAvatarAvatarView
- (void)layoutSubviews {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, CLDKV(CLDKV(self, @"props"), @"uid"));
}
// Reused for another user → new image; re-decide.
- (void)setImage:(UIImage *)image {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, CLDKV(CLDKV(self, @"props"), @"uid"));
}
%end

%hook TTKCommentAvatarView
- (void)layoutSublayersOfLayer:(CALayer *)layer {
    %orig;
    if (layer == ((UIView *)self).layer) CLDShapeAvatar((UIView *)self, nil, nil);
}
- (void)setImage:(UIImage *)image {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, nil);
}
%end

%hook AWEPlayInteractionUserAvatarView
- (void)layoutSubviews {
    %orig;
    UIView *inner = CLDKV(self, @"userAvatarView");
    CLDShapeAvatar((UIView *)self, [inner isKindOfClass:UIView.class] ? inner : nil,
                   CLDKV(CLDKV(CLDKV(self, @"model"), @"author"), @"userID"));
}
- (void)setModel:(id)model {
    %orig;
    [(UIView *)self setNeedsLayout];
}
%end

%hook AWEProfileShareAvatarHeaderView
- (void)layoutSubviews {
    %orig;
    UIView *inner = CLDKV(self, @"avatarView");
    CLDShapeAvatar((UIView *)self, [inner isKindOfClass:UIView.class] ? inner : nil,
                   CLDKV(CLDKV(self, @"user"), @"userID"));
}
%end

%hook GBLSocialAvatarView
- (void)layoutSubviews {
    %orig;
    UIView *inner = CLDKV(self, @"avatarImageView");
    CLDShapeAvatar((UIView *)self, [inner isKindOfClass:UIView.class] ? inner : nil, nil);
}
%end

// The online dot / badge appears later than the shaped avatar (presence loads after): free it then.
%hook TTKAvatarCommonBadgeView
- (void)layoutSubviews {
    %orig;
    @try { if (CLDActive() && !((UIView *)self).hidden) CLDFreeBadgeUp((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setHidden:(BOOL)hidden {
    %orig;
    @try { if (CLDActive() && !hidden) CLDFreeBadgeUp((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    @try { if (CLDActive() && ((UIView *)self).window) CLDFreeBadgeUp((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 0.73 (owner's chat photo: the small avatars by the messages kept the circle): the message cell
// (AWEIMUserMessageCellView) draws its avatar in avatarContainerView (baseAvatarImageViewV0 /
// rectangularAvatarImageView / a TTKAvatar) — the container is shaped like any avatar.
%hook AWEIMUserMessageCellView
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *c = CLDKV(self, @"avatarContainerView");
        if (![c isKindOfClass:UIView.class] || c.hidden || c.bounds.size.width < 16) return;
        if (!CLDHooksOn() && !objc_getAssociatedObject(c, kMaskKey)) return;
        CLDShapeAvatarEx(c, nil, NO);
    } @catch (__unused NSException *e) {}
}
%end

%hook AWEIMAvatarView
- (void)layoutSubviews {
    %orig;
    UIView *inner = CLDKV(self, @"imageView");
    CLDShapeAvatar((UIView *)self, [inner isKindOfClass:UIView.class] ? inner : nil,
                   CLDKV(CLDKV(self, @"model"), @"ttkAvatarUserID"));
}
%end

void CLDAvatarShapeHost(UIView *host, NSString *uid) {
    if (host) CLDShapeAvatar(host, nil, uid);
}

// 47.5.0 comments (Swift TikTokCommentImpl): the avatar wrapper carries the author uid.
%hook _TtC17TikTokCommentImpl23TTKCommentNewAvatarView
- (void)layoutSubviews {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, CLDKV(self, @"userID"));
}
%end

// Everywhere else (comment input bar, replies, DMs, reposts, share sheets…): any image
// view whose loaded picture is the account's avatar (BDWebImage URL hash match) gets
// the shape. Decided when the image lands, re-applied when the view is resized.
static const void *kMineImgKey = &kMineImgKey;

// The «Отправить» sheet (owner 0.61: shapes / spin missing there): its recipient avatars are plain
// round image views loaded past the CDN check. A round-clipped square photo 36–90 pt inside a
// share / send / forward panel counts as an avatar — decided once per view (cheap). App icons
// (rounded squares) and glyph buttons (template / symbol images) never pass.
static const void *kShareCheckedKey = &kShareCheckedKey;
static const void *kShareAvatarKey = &kShareAvatarKey;   // a share-sheet recipient avatar
static BOOL CLDShareSheetAvatar(UIImageView *iv) {
    if (objc_getAssociatedObject(iv, kShareCheckedKey)) return objc_getAssociatedObject(iv, kShareAvatarKey) != nil;
    CGSize sz = iv.bounds.size;
    UIImage *img = iv.image;
    if (sz.width < 36 || sz.width > 90 || fabs(sz.width - sz.height) > 2 || !img || !iv.window) return NO;   // not decided yet
    objc_setAssociatedObject(iv, kShareCheckedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (img.renderingMode == UIImageRenderingModeAlwaysTemplate || img.isSymbolImage || img.size.width * img.scale < 40) return NO;
    BOOL round = NO;
    UIView *v = iv;
    for (int i = 0; v && i < 3 && !round; i++, v = v.superview) {
        CGFloat w = v.bounds.size.width;
        if (fabs(w - sz.width) > 6) break;
        round = (v.layer.cornerRadius >= w * 0.45 && (v.layer.masksToBounds || v.clipsToBounds)) || v.layer.mask != nil;
    }
    if (!round) return NO;
    BOOL share = NO;
    v = iv.superview;
    for (int i = 0; v && i < 14 && !share; i++, v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        share = [n containsString:@"Share"] || [n containsString:@"Transmit"] || [n containsString:@"Forward"] || [n containsString:@"SendTo"];
    }
    if (share) objc_setAssociatedObject(iv, kShareAvatarKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return share;
}

%hook UIImageView
- (void)setImage:(UIImage *)image {
    %orig;
    if (!CLDHooksOn()) return;
    @try {
        UIImageView *iv = (UIImageView *)self;
        CGSize sz = iv.bounds.size;   // zero before first layout: decide by URL, layout applies it
        if (sz.width >= 1 && (sz.width < 16 || fabs(sz.width - sz.height) > 2)) return;   // avatars are square
        int avatar = CLDURLIsAvatar(iv);
        BOOL was = objc_getAssociatedObject(iv, kMineImgKey) != nil;
        if (avatar == 1 || was) {
            objc_setAssociatedObject(iv, kMineImgKey, avatar == 1 ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDShapeAvatarEx(iv, nil, YES);
        }
    } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    // 0.74: back in a window (comments reopened) — the frame it had comes back, after this layout pass.
    UIView *v = (UIView *)self;
    if (!v.window || (gFrame <= 0 && !gSocialFrames) || !objc_getAssociatedObject(v, kWantDecoKey) || objc_getAssociatedObject(v, kDecoKey)) return;
    __weak UIView *wv = v;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *s = wv;
        NSNumber *want = objc_getAssociatedObject(s, kWantDecoKey);
        if (!s.window || !want || objc_getAssociatedObject(s, kDecoKey)) return;
        @try { CLDPlaceDecoKind(s, [want respondsToSelector:@selector(integerValue)] ? want.integerValue : gFrame); } @catch (__unused NSException *e) {}
    });
}
- (void)layoutSubviews {
    %orig;
    if (!CLDHooksOn()) return;
    if (objc_getAssociatedObject(self, kMineImgKey)) { CLDShapeAvatarEx((UIView *)self, nil, YES); return; }
    CGSize sz = ((UIView *)self).bounds.size;
    if (sz.width < 24 || sz.width > 120 || fabs(sz.width - sz.height) > 2) return;
    @try { if (CLDShareSheetAvatar((UIImageView *)self)) CLDShapeAvatarEx((UIView *)self, nil, NO); } @catch (__unused NSException *e) {}
}
%end

// The comment input bar always shows the logged-in account: its avatar is the
// leftmost square picture in the bar.
%hook _TtC17TikTokCommentImpl19TTKCommentInputView
- (void)layoutSubviews {
    %orig;
    if (!CLDHooksOn()) return;
    @try {
        UIImageView *best = nil;
        NSMutableArray<UIView *> *level = [((UIView *)self).subviews mutableCopy];
        for (int d = 0; d < 5 && level.count; d++) {
            NSMutableArray *next = [NSMutableArray array];
            for (UIView *s in level) {
                if (s.hidden) continue;
                CGRect f = [s convertRect:s.bounds toView:(UIView *)self];
                BOOL square = f.size.width >= 20 && f.size.width <= 64 && fabs(f.size.width - f.size.height) < 2;
                if ([s isKindOfClass:UIImageView.class] && square && (!best || CGRectGetMinX(f) <
                        CGRectGetMinX([best convertRect:best.bounds toView:(UIView *)self]))) best = (UIImageView *)s;
                [next addObjectsFromArray:s.subviews];
            }
            level = next;
        }
        // Only a real avatar picture (by its URL): while typing TikTok puts its round video-reply
        // camera button there, and it took the avatar shape (owner 0.46, photo).
        if (best) CLDShapeAvatarEx(best, nil, YES);
    } @catch (__unused NSException *e) {}
}
%end

// «Изменить профиль»: the avatar cell and the grey camera overlay on top of it.
%hook TIKTOKProfileEditAvatarCell
- (void)layoutSubviews {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, nil);
}
%end

%hook TIKTOKProfileAvatarEditView
- (void)layoutSubviews {
    %orig;
    UIView *bg = CLDKV(self, @"backgroundView");
    if ([bg isKindOfClass:UIView.class]) CLDSetMask(bg, CLDActive());
}
%end

// Story avatars (new-style profile header, lists, inbox stories).
%hook TTKStoryAvatarView
- (void)layoutSubviews {
    %orig;
    UIView *c = CLDKV(self, @"contentView");
    CLDShapeAvatar((UIView *)self, [c isKindOfClass:UIView.class] ? c : nil, nil);
}
// 0.88 (owner: «когда смахиваешь историю, аватарка на долю секунды становится квадратной»): the next
// story's avatar enters the window before its first layout pass, so for a frame TikTok's round clip is
// off (we clear it) and our shape mask is not placed yet → a bare square. Shaping it the moment it
// joins the window, and once more next runloop, closes that gap.
- (void)didMoveToWindow {
    %orig;
    if (!((UIView *)self).window) return;
    UIView *c = CLDKV(self, @"contentView");
    UIView *inner = [c isKindOfClass:UIView.class] ? c : nil;
    CLDShapeAvatar((UIView *)self, inner, nil);
    __weak UIView *ws = (UIView *)self, *wi = inner;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *s = ws; if (s.window) CLDShapeAvatar(s, wi, nil); });
}
%end

// Inbox / chats (TikTokIMImplSwift) build avatars through TTKAvatar, an NSObject that owns
// the picture view; its image and node setup can land without another layout pass of
// the picture, so the shape is applied when it renders and when its image arrives.
static NSString *CLDUIDFromObject(id obj) {
    if (!obj) return nil;
    for (NSString *k in @[@"uid", @"userID", @"ttkAvatarUserID", @"authorID"]) {
        NSString *u = CLDUIDString(CLDKV(obj, k));
        if (u.length) return u;
    }
    for (NSString *sub in @[@"props", @"user", @"model", @"item", @"viewModel", @"context", @"config", @"author", @"skylightItem"]) {
        id child = CLDKV(obj, sub);
        if (!child) continue;
        for (NSString *k in @[@"uid", @"userID", @"ttkAvatarUserID"]) {
            NSString *u = CLDUIDString(CLDKV(child, k));
            if (u.length) return u;
        }
        id user = CLDKV(child, @"user") ?: CLDKV(child, @"author");
        if (user) {
            NSString *u = CLDUIDString(CLDKV(user, @"uid")) ?: CLDUIDString(CLDKV(user, @"userID"));
            if (u.length) return u;
        }
    }
    return nil;
}

static BOOL CLDSkylightLooksLikeSelfTile(UIView *cell) {
    if (!cell) return NO;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:cell];
    for (NSUInteger i = 0; i < q.count && i < 40; i++) {
        UIView *v = q[i];
        if ([v isKindOfClass:UILabel.class]) {
            NSString *t = [((UILabel *)v).text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString;
            if ([t isEqualToString:@"создать"] || [t isEqualToString:@"create"] || [t isEqualToString:@"створити"] ||
                [t isEqualToString:@"твоя история"] || [t isEqualToString:@"your story"]) {
                return YES;
            }
        }
        for (UIView *sub in v.subviews) [q addObject:sub];
    }
    return NO;
}

static NSString *CLDUIDForTTKAvatar(id avatar, UIView *iv) {
    NSString *u = CLDUIDFromObject(avatar);
    if (u.length) return u;
    // Walk up to the enclosing Skylight / Inbox cell if available
    for (UIView *v = iv.superview; v; v = v.superview) {
        NSString *cls = NSStringFromClass(v.class);
        if ([cls containsString:@"Skylight"] || [cls containsString:@"StoryCell"] || [v isKindOfClass:UICollectionViewCell.class]) {
            u = CLDUIDFromObject(v);
            if (u.length) return u;
            if ([cls containsString:@"Skylight"] && CLDSkylightLooksLikeSelfTile(v)) {
                return CLDRegistry.shared.currentUID;
            }
            break;
        }
    }
    return nil;
}

static void CLDShapeTTKAvatar(id avatar) {
    UIView *iv = CLDKV(avatar, @"avatarImageView");
    if (![iv isKindOfClass:UIView.class]) return;
    objc_setAssociatedObject(iv, kAwaitingFreshImgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSUInteger reuseGen = CLDCellReuseGen(iv);
    NSString *uid = CLDUIDForTTKAvatar(avatar, iv);
    CLDShapeAvatar(iv, nil, uid);
    __weak UIView *w = iv;
    __weak id wa = avatar;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *s = w; id a = wa;
        if (!s || CLDCellReuseGen(s) != reuseGen) return;
        CLDShapeAvatar(s, nil, a ? CLDUIDForTTKAvatar(a, s) : nil);
    });
}

%hook TTKAvatar
- (void)render {
    %orig;
    CLDShapeTTKAvatar(self);
}
- (void)imageDidLoadWithImage:(id)image error:(id)error {
    %orig;
    CLDShapeTTKAvatar(self);
}
%end

// 2.1.7: the inbox's story row (TTKInboxSkylightStoryCell) hands its avatar to TikTok's story transition and takes it
// back; on the way TikTok can drop the layer mask, and the picture showed as a bare square until the next layout. The
// shape goes back on at both ends of the transition and a few times while it settles.
static void CLDReshapeSkylight(id cell) {
    id avatar = CLDKV(cell, @"avatar");
    if (!avatar) return;
    NSUInteger gen = [cell isKindOfClass:UIView.class] ? [objc_getAssociatedObject(cell, kCellReuseGenKey) unsignedIntegerValue] : 0;
    CLDShapeTTKAvatar(avatar);
    __weak id wa = avatar;
    __weak UIView *wc = [cell isKindOfClass:UIView.class] ? (UIView *)cell : nil;
    for (NSNumber *t in @[@0.08, @0.2, @0.4, @0.7]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            id a = wa; UIView *c = wc;
            if (!a) return;
            if (c && [objc_getAssociatedObject(c, kCellReuseGenKey) unsignedIntegerValue] != gen) return;
            CLDShapeTTKAvatar(a);
        });
    }
}

%hook TTKInboxSkylightStoryCell
- (void)prepareForReuse {
    @try { CLDPrepareCellForReuse((UIView *)self); } @catch (__unused NSException *e) {}
    %orig;
}
- (void)layoutSubviews {
    %orig;
    @try {
        id avatar = CLDKV(self, @"avatar");
        if (avatar) {
            UIView *iv = CLDKV(avatar, @"avatarImageView");
            if ([iv isKindOfClass:UIView.class]) {
                CLDShapeAvatar(iv, nil, CLDUIDForTTKAvatar(avatar, iv));
            }
        }
    } @catch (__unused NSException *e) {}
}
- (void)setTtk_isTransiting:(BOOL)on {
    %orig;
    @try { CLDReshapeSkylight(self); } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    if (!((UIView *)self).window) return;
    @try { CLDReshapeSkylight(self); } @catch (__unused NSException *e) {}
}
%end

%hook TTKAvatarSocialAvatarView
- (void)layoutSubviews {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, nil);
}
%end

%hook UITableViewCell
- (void)prepareForReuse {
    if (gSocialFrames) @try { CLDPrepareCellForReuse((UIView *)self); } @catch (__unused NSException *e) {}
    %orig;
}
%end

%hook UICollectionViewCell
- (void)prepareForReuse {
    if (gSocialFrames) @try { CLDPrepareCellForReuse((UIView *)self); } @catch (__unused NSException *e) {}
    %orig;
}
%end

#pragma mark - story upload ring in the avatar shape (2.1.5)

// Owner: «при загрузке истории круг истории не под форму аватара». While a story uploads TikTok draws its own ring
// around the avatar — TTKAvatarStoryRingAnimationView (the turning ring) and a TUXCircularProgressView (the progress)
// inside TTKStoryPublishProgressView or next to an avatar. Their circle paths (CAShapeLayers) are swapped for the avatar
// shape in the same square; the layers are marked, so TikTok setting a circle again later is shaped as it comes in.
// Strokes, colours and strokeEnd (the progress) stay TikTok's.
static BOOL CLDNearAvatar(UIView *v) {
    int n = 0;
    for (UIView *x = v.superview; x && n < 6; x = x.superview, n++) {
        NSString *c = NSStringFromClass(x.class);
        if ([c containsString:@"Avatar"] || [c containsString:@"StoryPublishProgress"]) return YES;
        for (UIView *s in x.subviews) if (s != v && [NSStringFromClass(s.class) containsString:@"Avatar"]) return YES;
    }
    return NO;
}
static BOOL CLDIsCirclePath(CGPathRef p) {
    if (!p) return NO;
    CGRect b = CGPathGetBoundingBox(p);
    return b.size.width > 12 && fabs(b.size.width - b.size.height) < 1.5;
}
static void CLDShapeRingLayers(CALayer *root, int depth) {
    for (CALayer *l in root.sublayers) {
        if ([l isKindOfClass:CAShapeLayer.class]) {
            CAShapeLayer *sl = (CAShapeLayer *)l;
            if (CLDIsCirclePath(sl.path)) {
                sl.name = sl.name.length ? sl.name : @"cld.uploadRing";
                if (![sl.name isEqualToString:@"cld.uploadRing"]) continue;
                CGRect b = CGPathGetBoundingBox(sl.path);
                sl.path = CLDAvatarPath(b).CGPath;
            }
        }
        if (depth > 0) CLDShapeRingLayers(l, depth - 1);
    }
}
static void CLDShapeUploadRing(UIView *v) {
    if (!gEnabled || gShape == 0 || !v.window) return;
    CGSize s = v.bounds.size;
    if (s.width < 24 || s.width > 260 || fabs(s.width - s.height) > 3) return;
    CLDShapeRingLayers(v.layer, 3);
}

%hook TTKAvatarStoryRingAnimationView
- (void)layoutSubviews {
    %orig;
    @try { CLDShapeUploadRing((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

%hook TUXCircularProgressView
- (void)layoutSubviews {
    %orig;
    @try { if (CLDNearAvatar((UIView *)self)) CLDShapeUploadRing((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

%hook CAShapeLayer
- (void)setPath:(CGPathRef)path {
    if (gEnabled && gShape != 0 && [((CAShapeLayer *)self).name isEqualToString:@"cld.uploadRing"] && CLDIsCirclePath(path)) {
        %orig(CLDAvatarPath(CGPathGetBoundingBox(path)).CGPath);
        return;
    }
    %orig;
}
%end

#pragma mark - story ring in the avatar shape

// TikTok's story rings are circles, drawn by several views: TTKAvatarRingView
// (commonColorBorder / backgroundColorBorder) in lists and the inbox, TTKStoryBorderView
// (AWEGradientBorderView + TTKStoryGradientBorderView) on the feed's side bar (UI dump
// 47.5.0). With a non-circle avatar shape, each such ring view is blanked out with an empty
// mask (its own mask / sublayers / border untouched underneath, so it comes back exactly
// on "circle") and ONE ring is drawn beside it: a gradient stroke along the avatar shape,
// in TikTok's own colours and width, following the ring view's frame and alpha.
static const void *kRingColorsKey = &kRingColorsKey;   // CGColors TikTok gave this border (ring view path)
static const void *kRingWidthKey = &kRingWidthKey;
static const void *kRingLayerKey = &kRingLayerKey;     // our gradient stroke (a sibling layer)
static const void *kRingBlankKey = &kRingBlankKey;     // our empty mask
static const void *kRingSavedKey = &kRingSavedKey;     // TikTok's mask before ours (NSNull = none)
static const void *kRingOrigKey = &kRingOrigKey;       // TikTok's own ring colours, before the accent tint

// UIColors / CGColors → CGColors (nil when none).
static NSArray *CLDCGColors(id colors) {
    NSMutableArray *cg = [NSMutableArray array];
    for (id c in [colors isKindOfClass:NSArray.class] ? colors : @[]) {
        if ([c isKindOfClass:UIColor.class]) [cg addObject:(__bridge id)((UIColor *)c).CGColor];
        else if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID()) [cg addObject:c];
    }
    return cg.count ? cg : nil;
}

// TikTok's ring colours as drawn: AWEGradientBorderView / TTKStoryGradientBorderView paint
// their `colors` in drawRect (no layer to read — 0.11 found nothing there and left the
// circle), else a gradient layer's colours, a stroke, a border, a fill.
static NSArray *CLDRingColorsOf(UIView *border) {
    NSArray *stored = objc_getAssociatedObject(border, kRingColorsKey);
    if (stored.count) return stored;
    if ([border respondsToSelector:@selector(colors)]) {
        NSArray *own = CLDCGColors(((id (*)(id, SEL))objc_msgSend)(border, @selector(colors)));
        if (own) return own;
    }
    NSMutableArray<CALayer *> *level = [NSMutableArray arrayWithObject:border.layer];
    for (int d = 0; d < 4 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (CALayer *l in level) {
            if ([l isKindOfClass:CAGradientLayer.class] && ((CAGradientLayer *)l).colors.count) return ((CAGradientLayer *)l).colors;
            if ([l isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)l).strokeColor) return @[ (__bridge id)((CAShapeLayer *)l).strokeColor ];
            if (l.borderWidth > 0 && l.borderColor) return @[ (__bridge id)l.borderColor ];
            [next addObjectsFromArray:l.sublayers ?: @[]];
        }
        level = next;
    }
    CGColorRef bg = border.layer.backgroundColor;   // a clear fill would draw an invisible ring
    return bg && CGColorGetAlpha(bg) > 0.05 ? @[ (__bridge id)bg ] : nil;
}

static CGFloat CLDRingWidthOf(UIView *border) {
    CGFloat w = [objc_getAssociatedObject(border, kRingWidthKey) doubleValue];
    if (w > 0) return w;
    if ([border respondsToSelector:@selector(borderWidth)]) {
        w = ((CGFloat (*)(id, SEL))objc_msgSend)(border, @selector(borderWidth));
        if (w > 0 && w < border.bounds.size.width / 3) return w;
    }
    if (border.layer.borderWidth > 0) return border.layer.borderWidth;
    for (CALayer *l in border.layer.sublayers) {
        if ([l isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)l).lineWidth > 0) return ((CAShapeLayer *)l).lineWidth;
        if ([l.mask isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)l.mask).lineWidth > 0) return ((CAShapeLayer *)l.mask).lineWidth;
    }
    return MAX(2, round(border.bounds.size.width * 0.045 * 2) / 2);
}

// On a blanked border's layer: our empty mask, kept there while it is wanted. TikTok
// re-masks TTKStoryGradientBorderView itself when a story turns "viewed" (owner's dumps
// 0.13, profile + inbox stories: the grey circle unmasked next to our shaped ring) — the
// new mask is taken as TikTok's own (restored on "circle"), ours stays on.
static const void *kWantBlankKey = &kWantBlankKey;

%hook CALayer
- (void)setMask:(CALayer *)mask {
    // 2.1.43 (owner: «когда выходишь из истории во вкладке «Входящие», на секунду форма аватара квадратная»): TikTok's story
    // transitions take the masks off the avatars they fly; with our shape (TikTok's round clip off) the picture was a
    // bare square until its next layout. Our shape is not taken off by anyone but us: a nil mask on an avatar wearing it
    // puts the shape back, fitted to the picture's size now.
    if (!mask) {
        id d = self.delegate;
        CAShapeLayer *ours = ([d isKindOfClass:UIView.class] && ((UIView *)d).layer == self) ? objc_getAssociatedObject(d, kMaskKey) : nil;
        if (ours && CLDActive() && gShape != 0) {
            CGRect b = self.bounds;
            if (b.size.width >= 4 && b.size.height >= 4 && !CGRectEqualToRect(ours.frame, b)) {
                [CATransaction begin];
                [CATransaction setDisableActions:YES];
                ours.frame = b;
                ours.path = CLDAvatarPath(b).CGPath;
                [CATransaction commit];
            }
            mask = ours;
        }
    }
    CALayer *blank = objc_getAssociatedObject(self, kWantBlankKey);
    if (blank && mask != blank) {
        UIView *owner = [self.delegate isKindOfClass:UIView.class] ? (UIView *)self.delegate : nil;
        if (owner) objc_setAssociatedObject(owner, kRingSavedKey, mask ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        mask = blank;
    }
    %orig(mask);
}
%end

// Blank one TikTok border view (empty mask), remembering its own mask so "circle" restores it.
static void CLDBlankBorder(UIView *border, BOOL blankOn) {
    CALayer *blank = objc_getAssociatedObject(border, kRingBlankKey);
    if (!blankOn) {
        objc_setAssociatedObject(border.layer, kWantBlankKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (blank && border.layer.mask == blank) {
            id saved = objc_getAssociatedObject(border, kRingSavedKey);
            border.layer.mask = saved == NSNull.null ? nil : saved;
        }
        objc_setAssociatedObject(border, kRingSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!blank) {
        blank = [CALayer layer];   // no contents: everything under it is masked out
        blank.name = @"cld.blank";
        objc_setAssociatedObject(border, kRingBlankKey, blank, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (border.layer.mask != blank) {
        objc_setAssociatedObject(border, kRingSavedKey, border.layer.mask ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        border.layer.mask = blank;
    }
    objc_setAssociatedObject(border.layer, kWantBlankKey, blank, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Every ring border view under a story-ring container: the gradient border views
// (AWEGradientBorderView, TTKStoryGradientBorderView, feed + skylight), and the plain-UIView
// commonColorBorder / any view we were handed ring colours for (lists / followers).
static NSArray<UIView *> *CLDRingBorders(UIView *container) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    for (UIView *v in container.subviews)
        if ([NSStringFromClass(v.class) containsString:@"GradientBorderView"] || objc_getAssociatedObject(v, kRingColorsKey))
            [out addObject:v];
    return out;
}

// The feed / comment story ring container of a user who still has stories (all watched when
// TikTok hides both ring views): TTKStoryBorderView → TTKStoryAvatarView.user →
// userAllStoryMetadata.storyLiteMetaData (the user's live stories).
// Users whose story ring was seen in colour lately (uid → time): a story lives 24 h, so a
// ring TikTok hides within that time is a WATCHED story, not "no story" — by account, not
// by guess about TikTok's state enum.
static id CLDStoryUser(UIView *container) {
    static Class borderCls, avatarCls;
    if (!borderCls) borderCls = NSClassFromString(@"TTKStoryBorderView");
    if (!avatarCls) avatarCls = NSClassFromString(@"TTKStoryAvatarView");
    if (!borderCls || ![container isKindOfClass:borderCls] || ![container.superview isKindOfClass:avatarCls]) return nil;
    return CLDKV(container.superview, @"user");
}

static __attribute__((unused)) NSString *CLDStoryUID(id user) {
    id uid = CLDKV(user, @"userID");
    return [uid isKindOfClass:NSString.class] && [(NSString *)uid length] ? uid : nil;
}

// Stories the owner really opened (uid → time, 24 h, persisted as "story.watched"), fed by
// +[TTKStoryNetworkService reportStoryViewedWithStoryID:uid:…] (CLDGhostHook). 0.22–0.26 took
// "a colour ring we saw, now hidden" for watched — but TikTok flashes a colour ring on every
// feed author for ~1 s while a cell loads (report 0.26: four "акцент" in one millisecond,
// hidden a second later), so nearly everyone got a grey ring.
static NSMutableDictionary<NSString *, NSNumber *> *gStoryWatched;

static NSUserDefaults *CLDStoryStore(void) {
    return [[NSUserDefaults alloc] initWithSuiteName:@"com.claudetok.ios.settings"];   // no change notification
}

static void CLDLoadWatched(void) {
    if (gStoryWatched) return;
    gStoryWatched = [NSMutableDictionary dictionary];
    NSUserDefaults *db = CLDStoryStore();
    [db removeObjectForKey:@"story.seen"];   // 0.22–0.26 list, polluted by the loading flash
    NSDictionary *saved = [db objectForKey:@"story.watched"];
    double now = CFAbsoluteTimeGetCurrent();
    if ([saved isKindOfClass:NSDictionary.class])
        for (NSString *k in saved) if (now - [saved[k] doubleValue] < 24 * 3600) gStoryWatched[k] = saved[k];
}

static void CLDRefreshStoryRings(void);

void CLDStoryNoteWatched(id uidObj) {
    NSString *uid = [uidObj isKindOfClass:NSString.class] ? uidObj : [uidObj respondsToSelector:@selector(stringValue)] ? [uidObj stringValue] : nil;
    if (!uid.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL me = [uid isEqualToString:[CLDRegistry.shared currentUID] ?: @""];
        static int logged;
        if (logged++ < 6) CLDLog(@"story ring: story viewed, uid %@%@", uid, me ? @" (это ты — не автор, пропуск)" : @"");
        if (me) return;
        CLDLoadWatched();
        gStoryWatched[uid] = @(CFAbsoluteTimeGetCurrent());
        [CLDStoryStore() setObject:[gStoryWatched copy] forKey:@"story.watched"];
        CLDRefreshStoryRings();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDRefreshStoryRings(); });
    });
}

static __attribute__((unused)) BOOL CLDStoryWasWatched(NSString *uid) {
    if (!uid) return NO;
    CLDLoadWatched();
    double t = [gStoryWatched[uid] doubleValue];
    return t > 0 && CFAbsoluteTimeGetCurrent() - t < 24 * 3600;
}

static void CLDShapeContainerRing(UIView *container);

// Would TikTok's own mask let this border view show anything? (owner 0.22: comment / feed
// border views of users WITHOUT stories are visible, unhidden, with colours — and stock draws
// nothing there, so TikTok cuts the ring with its mask.) The mask TikTok set (ours replaced it,
// it is kept in kRingSavedKey) is rendered small and checked for any opaque pixel.
// -1: no mask of TikTok's (nothing to tell), 0: masked away, 1: shows.
static __attribute__((unused)) int CLDStockMaskShows(UIView *b) {
    CALayer *m = b.layer.mask;
    CALayer *blank = objc_getAssociatedObject(b, kRingBlankKey);
    if (blank && m == blank) { id saved = objc_getAssociatedObject(b, kRingSavedKey); m = saved == NSNull.null ? nil : saved; }
    if (![m isKindOfClass:CALayer.class]) return -1;
    if (m.hidden || m.opacity < 0.01) return 0;
    CGSize sz = b.bounds.size;
    if (sz.width < 2 || sz.height < 2) return 0;
    CGFloat k = MIN(1.0, 40.0 / MAX(sz.width, sz.height));
    size_t w = (size_t)ceil(sz.width * k), h = (size_t)ceil(sz.height * k);
    uint8_t *px = calloc(w * h, 1);
    if (!px) return -1;
    CGContextRef ctx = CGBitmapContextCreate(px, w, h, 8, w, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    int shows = -1;
    if (ctx) {
        CGContextTranslateCTM(ctx, 0, h);   // UIKit orientation; irrelevant for "any pixel" but keeps it sane
        CGContextScaleCTM(ctx, k, -k);
        CGContextTranslateCTM(ctx, m.frame.origin.x, m.frame.origin.y);
        [m renderInContext:ctx];
        shows = 0;
        for (size_t i = 0; i < w * h; i++) if (px[i] > 40) { shows = 1; break; }
        CGContextRelease(ctx);
    }
    free(px);
    return shows;
}

// The user a ring belongs to, for any ring container: the feed / comment TTKStoryAvatarView,
// else a user model held by the container or a view above it (lists, the inbox row's chat).
static __attribute__((unused)) id CLDRingUser(UIView *container) {
    id u = CLDStoryUser(container);
    if (u) return u;
    UIView *v = container;
    for (int up = 0; v && up < 8; up++, v = v.superview) {
        for (NSString *k in @[@"user", @"userModel", @"author", @"model", @"chat"]) {
            id o = CLDKV(v, k);
            if ([k isEqualToString:@"chat"] || [k isEqualToString:@"model"]) { id inner = CLDKV(o, @"peerUser") ?: CLDKV(o, @"user") ?: CLDKV(o, @"author"); if (inner) o = inner; }
            if (o && [o respondsToSelector:NSSelectorFromString(@"storyState")]) return o;
        }
    }
    return nil;
}

// AWEUserModel.storyState — TikTok's own answer (owner 0.20: rings on users with no story, as
// colours / visibility of the ring views did not tell "none" from "watched"). -1: unknown.
// 0 = no story; any other value = has stories (which one is watched is told by TikTok showing
// its colour ring). VERIFY ON DEVICE: the values, logged below.
static __attribute__((unused)) NSInteger CLDStoryStateOf(id user) {
    if (!user || ![user respondsToSelector:NSSelectorFromString(@"storyState")]) return -1;
    id v = CLDKV(user, @"storyState");
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : -1;
}

// A ring someone can see: at least one colour at 40 % opacity. Report 0.25: comment avatars
// carry a faint outline in 000000/0.17 for EVERY user — 0.20–0.24 took it for a watched
// story's grey ring and drew grey around everyone.
static __attribute__((unused)) BOOL CLDColorsVisible(NSArray *cgColors) {
    for (id c in cgColors) if (CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() && CGColorGetAlpha((__bridge CGColorRef)c) >= 0.4) return YES;
    return NO;
}

// TikTok paints a watched story's ring grey (profile, inbox) and an unwatched one in colour.
static BOOL CLDColorsAreGrey(NSArray *cgColors) {
    for (id c in cgColors) {
        CGFloat h = 0, sat = 0, b = 0, a = 0;
        if ([[UIColor colorWithCGColor:(__bridge CGColorRef)c] getHue:&h saturation:&sat brightness:&b alpha:&a] && sat > 0.18 && a > 0.05) return NO;
    }
    return YES;
}

// One ring for a whole container: EVERY TikTok border view inside is blanked (so none is
// left as a circle — the 0.12 double-ring), and a single gradient stroke in the avatar
// shape is kept on the container, in the colours and width of whichever border is the live
// ring (visible + has colours). 0.12 drew/erased each border on its own, so one lacking
// readable colours stayed a circle next to the shaped one.
static void CLDShapeContainerRing(UIView *container) {
    if (![container isKindOfClass:UIView.class]) return;
    NSArray<UIView *> *borders = CLDRingBorders(container);
    if (!borders.count) return;
    CAGradientLayer *g = objc_getAssociatedObject(container, kRingLayerKey);
    CGSize sz = container.bounds.size;
    // The live ring: a visible border with colours (prefer the last — the gradient draws over
    // the pure-colour one); fall back to any border with colours.
    // Only with a shape picked (owner, 0.20): every stock ring is replaced by ours, accent for an
    // unwatched story, grey for a watched one; on "circle" TikTok's own rings stay untouched.
    UIView *lead = nil;
    NSArray *cols = nil;
    BOOL usable = gEnabled && gShape != 0 && sz.width > 8 && sz.width < 240 && fabs(sz.width - sz.height) < 2 && container.superview;

    // Trust TikTok's own ring visibility (owner 0.27, five layer dumps). A story ring is showing
    // exactly when TikTok keeps a gradient-border VIEW not hidden and is drawing in it (it has
    // ring colours, or its layer has contents / a border); no story → TikTok hides the border.
    // 0.19–0.27 instead guessed from storyState, a 1.2 s flash timer, a 24 h "watched" list and
    // by sampling TikTok's mask — each guess hid real rings (profile / chat / repost / scroll in
    // the five dumps) or drew phantom grey. The shape now only re-strokes what TikTok itself
    // shows, in the avatar's shape: an unviewed (coloured) border in the accent, a viewed (grey)
    // one in grey. The stock border is blanked ONLY when our own ring replaces it.
    BOOL anyRing = NO, anyColour = NO;
    if (usable) {
        for (UIView *b in borders) {
            if (b.hidden || b.alpha < 0.5) continue;
            NSArray *orig = objc_getAssociatedObject(b, kRingOrigKey);
            NSArray *src = orig.count ? orig : CLDRingColorsOf(b);
            BOOL draws = src.count > 0 || b.layer.contents != nil || b.layer.borderWidth > 0.1;
            if (!draws) continue;                       // a border view TikTok is not drawing in
            lead = b;
            anyRing = YES;
            if (src.count && !CLDColorsAreGrey(src)) anyColour = YES;
        }
    }
    // Feed / comments: once you watch a story TikTok hides BOTH border views (owner 0.28: "the
    // ring disappears instead of turning grey"). A hidden ring of an author whose story you
    // opened within 24 h (the view event, CLDStoryNoteWatched) is drawn grey. Nobody else's:
    // the 0.22–0.26 phantoms came from guessing "watched" without a real view.
    static Class borderCls;
    if (!borderCls) borderCls = NSClassFromString(@"TTKStoryBorderView");
    if (usable && !anyRing && borderCls && [container isKindOfClass:borderCls] &&
        CLDStoryWasWatched(CLDStoryUID(CLDStoryUser(container)))) {
        anyRing = YES;   // grey, no stock lead
    }
    BOOL colour = anyRing && anyColour;     // unviewed story → accent-tone ring
    BOOL watched = anyRing && !anyColour;   // a visible but grey / plain ring, or a story you opened → grey
    if (usable) {
        // Separate budgets: in 0.32 the feed used up all 40 lines and the inbox logged nothing.
        static int loggedFeed, loggedList;
        BOOL feed = [container isKindOfClass:NSClassFromString(@"TTKStoryBorderView")];
        int *logged = feed ? &loggedFeed : &loggedList;
        if (anyRing && *logged < 20) {
            (*logged)++;
            CLDLog(@"story ring: %@ ring=%d colour=%d → %@", feed ? @"feed" : @"list",
                   anyRing, anyColour, watched ? @"серое" : colour ? @"акцент" : @"нет");
        }
    }
    if (watched) {
        id grey = (__bridge id)[UIColor colorWithWhite:0.62 alpha:0.9].CGColor;
        cols = @[ grey, grey ];
    } else if (colour) {
        UIColor *acc = CLDTheme.shared.accentBright;
        CGFloat h = 0, sat = 0, br = 0, a = 1;
        [acc getHue:&h saturation:&sat brightness:&br alpha:&a];
        UIColor *acc2 = [UIColor colorWithHue:fmod(h + 0.08, 1.0) saturation:sat brightness:MIN(1, br * 1.1) alpha:a];
        cols = @[ (__bridge id)acc.CGColor, (__bridge id)acc2.CGColor ];
    }
    BOOL on = anyRing && cols.count > 0;
    // 0.84 (owner's photo 7: a grey ring across the whole video): TikTok blows the story avatar up
    // into the story while opening it, and the ring followed that container. No ring on anything
    // bigger than an avatar.
    if (sz.width > 170 || sz.height > 170 || [container convertRect:container.bounds toView:nil].size.width > 170) on = NO;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (UIView *b in borders) CLDBlankBorder(b, on);
    if (!on) {
        [g removeFromSuperlayer];
        objc_setAssociatedObject(container, kRingLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [CATransaction commit];
        return;
    }
    if (!g) {
        g = [CAGradientLayer layer];
        g.name = @"cld.ring";
        g.startPoint = CGPointMake(0, 0);
        g.endPoint = CGPointMake(1, 1);
        CAShapeLayer *m = [CAShapeLayer layer];
        m.fillColor = UIColor.clearColor.CGColor;
        m.strokeColor = UIColor.blackColor.CGColor;
        g.mask = m;
        objc_setAssociatedObject(container, kRingLayerKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [container.layer addSublayer:g];   // (re)attach on top of the now-blank border views
    CGFloat wdt = 0;
    if (watched && !lead) wdt = [CLDKV(container, @"inactiveBorderWidth") doubleValue] ?: [CLDKV(container, @"borderWidth") doubleValue];
    if (wdt <= 0 || wdt > sz.width / 4) wdt = lead ? CLDRingWidthOf(lead) : MAX(1.5, round(sz.width * 0.03 * 2) / 2);
    // Where TikTok actually draws its ring (0.42, owner's photo 11: on the own profile the ring
    // container is bigger than the avatar and the ring, drawn over the container's bounds, came
    // out oversized and off to the top-left). The live border's own rect, when it is a square.
    CGRect rf = container.bounds;
    if (lead) {
        CGRect lr = [lead convertRect:lead.bounds toView:container];
        if (lr.size.width > 8 && fabs(lr.size.width - lr.size.height) < 2) rf = lr;
    }
    if (wdt > rf.size.width / 4) wdt = MAX(1.5, round(rf.size.width * 0.03 * 2) / 2);
    // 0.55 (owner's photo, feed side bar): the ring came out huge — the width read from TikTok's
    // border view (its ring plus the gap, up to a third of the avatar) was taken as the stroke.
    // A story ring is thin: at most 6 % of the avatar, never under 1.5 pt.
    wdt = MIN(wdt, MAX(1.5, round(rf.size.width * 0.06 * 2) / 2));
    g.frame = rf;
    g.opacity = lead ? lead.alpha : 1;
    g.colors = cols.count == 1 ? @[cols[0], cols[0]] : cols;
    CAShapeLayer *m = (CAShapeLayer *)g.mask;
    m.frame = g.bounds;
    m.lineWidth = wdt;
    CGRect ringRect = CGRectInset(CGRectMake(0, 0, rf.size.width, rf.size.height), wdt / 2, wdt / 2);
    m.path = (gEnabled && gShape != 0 ? CLDAvatarPath(ringRect) : [UIBezierPath bezierPathWithOvalInRect:ringRect]).CGPath;
    [CATransaction commit];
    CLDSpinOn(m, g);   // the ring's mask: on the ring layer's clock (TikTok shifts its ring view's time)
    CLDTouch(container);
    // The ring is wider than the picture: no shape mask of ours on a view above may cut it
    // (a stale one from a reused row's earlier layout, see CLDShapeAvatarEx).
    UIView *up = container.superview;
    for (int i = 0; up && i < 4; i++, up = up.superview) {
        if (!objc_getAssociatedObject(up, kMaskKey)) continue;
        CGRect r = [container convertRect:container.bounds toView:up];
        if (!CGRectContainsRect(CGRectInset(up.bounds, -0.5, -0.5), r)) {
            CLDSetMask(up, NO);
            static int logged;
            if (logged++ < 6) CLDLog(@"story ring: removed a stale shape mask above the ring (%@ %.0fx%.0f)",
                                     NSStringFromClass(up.class), up.bounds.size.width, up.bounds.size.height);
        }
    }
}

// Every feed / comment story ring on screen re-decides (after a story view).
static void CLDRefreshStoryRings(void) {
    Class borderCls = NSClassFromString(@"TTKStoryBorderView");
    if (!borderCls) return;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:w];
            for (int d = 0; d < 40 && level.count; d++) {
                NSMutableArray *next = [NSMutableArray array];
                for (UIView *v in level) {
                    if ([v isKindOfClass:borderCls]) { @try { CLDShapeContainerRing(v); } @catch (__unused NSException *e) {} continue; }
                    if (!v.hidden) [next addObjectsFromArray:v.subviews];
                }
                level = next;
            }
        }
    }
}

// A border view asks its container to re-shape (colours / visibility just changed).
static void CLDShapeRingBorder(UIView *borderOrContainer) {
    if (![borderOrContainer isKindOfClass:UIView.class]) return;
    UIView *container = CLDRingBorders(borderOrContainer).count ? borderOrContainer : borderOrContainer.superview;
    if (container) CLDShapeContainerRing(container);
}


void CLDRingNoteOriginal(UIView *border, NSArray *colors) {
    if ([border isKindOfClass:UIView.class]) objc_setAssociatedObject(border, kRingOrigKey, CLDCGColors(colors), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void CLDRingNoteColors(UIView *border, NSArray *colors) {
    if (![border isKindOfClass:UIView.class]) return;
    objc_setAssociatedObject(border, kRingColorsKey, CLDCGColors(colors), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try { if (border.superview) CLDShapeContainerRing(border.superview); } @catch (__unused NSException *e) {}
}

%hook TTKAvatarRingView
- (void)setHidden:(BOOL)hidden {
    %orig;
    if (hidden) return;
    @try { CLDShapeContainerRing((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    @try { if (((UIView *)self).window) CLDShapeContainerRing((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setBorderWidth:(CGFloat)w forBorderView:(id)view {
    %orig;
    if ([view isKindOfClass:UIView.class]) objc_setAssociatedObject(view, kRingWidthKey, @(w), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
- (void)layoutSubviews {
    %orig;
    @try {
        // Lists / inbox use commonColorBorder + backgroundColorBorder; the skylight stories
        // put the gradient border views directly on the ring view — both are this container.
        CLDShapeContainerRing((UIView *)self);
        for (NSString *k in @[@"commonColorBorder", @"backgroundColorBorder"]) CLDShapeRingBorder(CLDKV(self, k));
    } @catch (__unused NSException *e) {}
}
%end

// The feed side bar's story ring.
// Story state changed (watched, new story): the ring is re-decided, grey ring included.
%hook TTKStoryAvatarView
- (void)p_refreshUIForStateChange {
    %orig;
    @try { CLDShapeContainerRing(CLDKV(self, @"border")); } @catch (__unused NSException *e) {}
}
%end

%hook TTKStoryBorderView
- (void)layoutSubviews {
    %orig;
    @try { CLDShapeContainerRing((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// A ring view of a story avatar (feed side bar, inbox, lists), not some other gradient frame.
static BOOL CLDIsStoryRing(UIView *v) {
    static Class storyBorder, avatarRing;
    if (!storyBorder) storyBorder = NSClassFromString(@"TTKStoryBorderView");
    if (!avatarRing) avatarRing = NSClassFromString(@"TTKAvatarRingView");
    UIView *s = v.superview;
    return objc_getAssociatedObject(s, kRingLayerKey) || (storyBorder && [s isKindOfClass:storyBorder]) ||
           (avatarRing && [s isKindOfClass:avatarRing]);
}

// Its gradient views re-colour / show / hide on their own (viewed state, loading). The
// colours arrive through -setColors: with no layout pass after it (the stored stale ones
// are dropped then), so each of these re-draws our ring.
%hook AWEGradientBorderView
- (void)layoutSubviews {
    %orig;
    @try { if (CLDIsStoryRing((UIView *)self)) CLDShapeRingBorder((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setHidden:(BOOL)hidden {
    %orig;
    @try {
        UIView *sup = ((UIView *)self).superview;
        if ((sup && objc_getAssociatedObject(sup, kRingLayerKey)) || (hidden == NO && CLDIsStoryRing((UIView *)self)))
            CLDShapeRingBorder((UIView *)self);
    } @catch (__unused NSException *e) {}
}
- (void)setColors:(NSArray *)colors {
    %orig;
    @try {
        objc_setAssociatedObject(self, kRingColorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (CLDIsStoryRing((UIView *)self)) CLDShapeRingBorder((UIView *)self);
    } @catch (__unused NSException *e) {}
}
%end

// The story gradient (unwatched: colourful, watched: grey) — the circle 0.11 left standing
// beside the shaped ring in the inbox, and the only ring of the feed's side bar.
%hook TTKStoryGradientBorderView
- (void)layoutSubviews {
    %orig;
    @try { CLDShapeRingBorder((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setHidden:(BOOL)hidden {
    %orig;
    @try { CLDShapeRingBorder((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setColors:(NSArray *)colors {
    %orig;
    @try {
        objc_setAssociatedObject(self, kRingColorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDShapeRingBorder((UIView *)self);
    } @catch (__unused NSException *e) {}
}
- (void)setAlpha:(CGFloat)alpha {
    %orig;
    @try {
        UIView *sup = ((UIView *)self).superview;
        if (sup && objc_getAssociatedObject(sup, kRingLayerKey)) CLDShapeRingBorder((UIView *)self);
    } @catch (__unused NSException *e) {}
}
%end

void CLDAvatarClearMask(UIView *v) {
    if (v) CLDSetMask(v, NO);
}

// The repost bubble's avatars ("Скажите что-нибудь" / "Репост подписчикам", owner 0.20): each
// picture sits in a same-size masking wrapper of the stack.
%hook _TtC16TikTokRepostImpl24RepostStackedAvatarsView
- (void)layoutSubviews {
    %orig;
    @try {
        for (UIView *wrap in ((UIView *)self).subviews) {
            UIImageView *iv = CLDFindImageView(wrap, 2);
            if (iv && iv.bounds.size.width >= 12) CLDShapeAvatar(wrap, iv, nil);
        }
    } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
