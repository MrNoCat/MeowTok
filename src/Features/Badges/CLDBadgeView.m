// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDInfoCard.h"
#import "CLDBadgeView.h"
#import "CLDLoc.h"
#import "CLDRegistry.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDBadgeAssets.h"
#import <CommonCrypto/CommonDigest.h>
#import <os/lock.h>

static CGFloat CLDGap(CGFloat h) { return floor(h * 0.25); }

static NSString *CLDBadgeCacheFilename(NSString *url) {
    NSData *d = [url dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t md[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, md);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2 + 4];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", md[i]];
    [hex appendString:@".img"];
    return hex;
}

// Custom badge pictures: memory + Caches/meowtok-badges (URLs are versioned, so a file
// never goes stale). The callback runs on the main queue, possibly right away.
void CLDBadgeImage(NSString *url, void (^cb)(UIImage *img)) {
    static NSCache *mem;
    static NSMutableDictionary<NSString *, NSMutableArray *> *waiting;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ mem = [NSCache new]; mem.countLimit = 160; waiting = [NSMutableDictionary dictionary]; });
    if (!url.length || !cb) return;
    UIImage *hit = [mem objectForKey:url];
    if (hit) { cb(hit); return; }
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject
                     stringByAppendingPathComponent:@"meowtok-badges"];
    NSString *file = [dir stringByAppendingPathComponent:CLDBadgeCacheFilename(url)];
    UIImage *disk = [UIImage imageWithContentsOfFile:file];
    if (disk) { [mem setObject:disk forKey:url]; cb(disk); return; }
    NSURL *reqURL = [NSURL URLWithString:url];
    if (!CLDIsSafeHTTPSURL(reqURL)) return;
    os_unfair_lock_lock(&lock);
    if (waiting[url]) {
        [waiting[url] addObject:[cb copy]];
        os_unfair_lock_unlock(&lock);
        return;
    }
    waiting[url] = [NSMutableArray arrayWithObject:[cb copy]];
    os_unfair_lock_unlock(&lock);
    NSURLRequest *req = [NSURLRequest requestWithURL:reqURL cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:15];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        UIImage *img = (code >= 200 && code < 300 && d.length && d.length < 512 * 1024) ? [UIImage imageWithData:d] : nil;
        if (img) {
            [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            [d writeToFile:file atomically:YES];
        }
        os_unfair_lock_lock(&lock);
        NSArray *cbs = waiting[url];
        [waiting removeObjectForKey:url];
        os_unfair_lock_unlock(&lock);
        if (!img || !cbs.count) return;
        [mem setObject:img forKey:url];
        dispatch_async(dispatch_get_main_queue(), ^{
            for (void (^c)(UIImage *) in cbs) c(img);
        });
    }] resume];
}

// 0.84 drawn glyphs (template images, the badge's gradient fills them):
//  cld:helper — «Помощь в разработке», the owner's picture: a gear ring with soft rounded teeth and a
//               four-point star in the middle.
//  cld:custom — a custom badge: a rosette seal with a brush cut out of it («your own», not a stock badge).
static UIImage *CLDDrawnGlyph(NSString *name, CGFloat pointSize) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"%@|%.0f", name, pointSize];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    CGFloat S = pointSize * 1.15;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef cx = rc.CGContext;
        CGFloat c = S / 2;
        [UIColor.blackColor setFill];
        if ([name isEqualToString:@"cld:net"]) {
            // 2.1.45 (owner: «иконку баг-хантера переделай в сачок для ловли бабочек»): a handle from the lower left up to a
            // hoop, and the net hanging from the hoop with its mesh
            [UIColor.blackColor setStroke];
            CGFloat lw = MAX(1.2, S * 0.085);
            CGPoint hc = CGPointMake(S * 0.62, S * 0.36);
            CGFloat hr = S * 0.25;
            UIBezierPath *handle = [UIBezierPath bezierPath];
            [handle moveToPoint:CGPointMake(S * 0.12, S * 0.88)];
            [handle addLineToPoint:CGPointMake(hc.x - hr * 0.74, hc.y + hr * 0.74)];
            handle.lineWidth = lw * 1.2;
            handle.lineCapStyle = kCGLineCapRound;
            [handle stroke];
            UIBezierPath *hoop = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(hc.x - hr, hc.y - hr, hr * 2, hr * 2)];
            hoop.lineWidth = lw;
            [hoop stroke];
            // the net: from the hoop's two sides down to a rounded tip below it
            CGPoint a = CGPointMake(hc.x - hr * 0.95, hc.y + hr * 0.30), b = CGPointMake(hc.x + hr * 0.95, hc.y + hr * 0.30);
            CGPoint tip = CGPointMake(hc.x + hr * 0.30, S * 0.92);
            UIBezierPath *bag = [UIBezierPath bezierPath];
            [bag moveToPoint:a];
            [bag addQuadCurveToPoint:tip controlPoint:CGPointMake(hc.x - hr * 0.55, S * 0.86)];
            [bag addQuadCurveToPoint:b controlPoint:CGPointMake(hc.x + hr * 1.15, S * 0.80)];
            bag.lineWidth = lw * 0.8;
            bag.lineJoinStyle = kCGLineJoinRound;
            [bag stroke];
            CGContextSaveGState(cx);
            [bag addClip];
            UIBezierPath *mesh = [UIBezierPath bezierPath];
            for (int i = 1; i <= 2; i++) {   // two strings down the net and one across it
                CGFloat f = i / 3.0;
                [mesh moveToPoint:CGPointMake(a.x + (b.x - a.x) * f, a.y)];
                [mesh addQuadCurveToPoint:tip controlPoint:CGPointMake(a.x + (b.x - a.x) * f + hr * 0.1, (a.y + tip.y) / 2)];
            }
            [mesh moveToPoint:CGPointMake(a.x, (a.y + tip.y) / 2)];
            [mesh addLineToPoint:CGPointMake(b.x + hr * 0.2, (a.y + tip.y) / 2 - hr * 0.05)];
            mesh.lineWidth = lw * 0.5;
            [mesh stroke];
            CGContextRestoreGState(cx);
        } else if ([name isEqualToString:@"cld:helper"]) {
            // Gear: radius swings between an outer and inner value with 8 rounded teeth.
            UIBezierPath *gear = [UIBezierPath bezierPath];
            const int N = 160;
            CGFloat R0 = S * 0.47, R1 = S * 0.40;
            for (int i = 0; i <= N; i++) {
                double t = (double)i / N * 2 * M_PI;
                double k = 0.5 + 0.5 * cos(8 * t);
                k = k * k * (3 - 2 * k);   // smoothstep: flat-topped, round teeth
                double r = R1 + (R0 - R1) * k;
                CGPoint p = CGPointMake(c + cos(t) * r, c + sin(t) * r);
                if (i == 0) [gear moveToPoint:p]; else [gear addLineToPoint:p];
            }
            [gear closePath];
            // The ring's hole: a gear-shaped inner edge too (as in the picture).
            UIBezierPath *hole = [UIBezierPath bezierPath];
            for (int i = 0; i <= N; i++) {
                double t = (double)i / N * 2 * M_PI;
                double k = 0.5 + 0.5 * cos(8 * t);
                k = k * k * (3 - 2 * k);
                double r = S * 0.27 + S * 0.035 * k;
                CGPoint p = CGPointMake(c + cos(t) * r, c + sin(t) * r);
                if (i == 0) [hole moveToPoint:p]; else [hole addLineToPoint:p];
            }
            [hole closePath];
            [gear appendPath:hole];
            gear.usesEvenOddFillRule = YES;
            [gear fill];
            // Four-point star with concave sides.
            CGFloat a = S * 0.2;
            UIBezierPath *star = [UIBezierPath bezierPath];
            [star moveToPoint:CGPointMake(c, c - a)];
            [star addQuadCurveToPoint:CGPointMake(c + a, c) controlPoint:CGPointMake(c + a * 0.16, c - a * 0.16)];
            [star addQuadCurveToPoint:CGPointMake(c, c + a) controlPoint:CGPointMake(c + a * 0.16, c + a * 0.16)];
            [star addQuadCurveToPoint:CGPointMake(c - a, c) controlPoint:CGPointMake(c - a * 0.16, c + a * 0.16)];
            [star addQuadCurveToPoint:CGPointMake(c, c - a) controlPoint:CGPointMake(c - a * 0.16, c - a * 0.16)];
            [star fill];
        } else {
            // Rosette seal (12 soft points) with a paintbrush cut out.
            UIBezierPath *seal = [UIBezierPath bezierPath];
            const int N = 180;
            for (int i = 0; i <= N; i++) {
                double t = (double)i / N * 2 * M_PI;
                double r = S * (0.44 + 0.04 * cos(12 * t));
                CGPoint p = CGPointMake(c + cos(t) * r, c + sin(t) * r);
                if (i == 0) [seal moveToPoint:p]; else [seal addLineToPoint:p];
            }
            [seal closePath];
            [seal fill];
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:S * 0.42 weight:UIImageSymbolWeightBold];
            UIImage *brush = [UIImage systemImageNamed:@"paintbrush.pointed.fill" withConfiguration:cfg] ?: [UIImage systemImageNamed:@"pencil" withConfiguration:cfg];
            if (brush) {
                CGSize bs = brush.size;
                [brush drawInRect:CGRectMake(c - bs.width / 2, c - bs.height / 2, bs.width, bs.height) blendMode:kCGBlendModeDestinationOut alpha:1];
            }
            (void)cx;
        }
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (img) [cache setObject:img forKey:key];
    return img;
}

// 2.1.22 (owner: «переделай все иконки бейджей, они должны быть как у маргиТ, бейдж создателя: нотка с короной … но с
// облачком!»): MeowTok's own badges are clouds — a soft cloud filled with the badge's gradient, its sign cut out of it.
// The creator's is a note with a crown. Custom badges keep their own pictures.
// 2.1.31 (owner: «иконки бейджей должны быть без фона: облачко, и над облачком корона, облачко с молотком у разраба»):
// the sign is no longer cut out of a big cloud. A small cloud sits low, the badge's sign stands on it (the creator's: a
// crown), a thin gap of air between them; both take the badge's gradient, nothing behind them.
__attribute__((unused)) static UIImage *CLDCloudGlyph(NSString *symbol, CGFloat pointSize, BOOL owner) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"cloud2|%@|%d|%.0f", symbol, owner, pointSize];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    CGFloat S = pointSize * 1.15;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *rc) {
        [UIColor.blackColor setFill];
        UIBezierPath *cloud = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(S * 0.06, S * 0.64, S * 0.88, S * 0.30) cornerRadius:S * 0.15];
        [cloud appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(S * 0.08, S * 0.52, S * 0.34, S * 0.34)]];
        [cloud appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(S * 0.29, S * 0.42, S * 0.42, S * 0.42)]];
        [cloud appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(S * 0.57, S * 0.53, S * 0.32, S * 0.32)]];
        cloud.usesEvenOddFillRule = NO;
        [cloud fill];
        NSString *name = owner ? @"crown.fill" : symbol;
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:S * (owner ? 0.36 : 0.34) weight:UIImageSymbolWeightBlack];
        UIImage *g = [UIImage systemImageNamed:name withConfiguration:cfg];
        if (!g) return;
        CGSize z = g.size;
        CGFloat k = MIN(1.0, MIN(S * 0.62 / MAX(1, z.width), S * 0.42 / MAX(1, z.height)));
        z = CGSizeMake(z.width * k, z.height * k);
        CGRect at = CGRectMake(S * 0.5 - z.width / 2, S * 0.46 - z.height, z.width, z.height);
        // the gap of air: the sign, a little bigger all round, cut out of the cloud first
        CGFloat gap = MAX(0.6, S * 0.045);
        for (int i = 0; i < 8; i++) {
            CGFloat a = i * M_PI_4;
            [g drawInRect:CGRectOffset(at, cos(a) * gap, sin(a) * gap) blendMode:kCGBlendModeDestinationOut alpha:1];
        }
        [g drawInRect:at blendMode:kCGBlendModeNormal alpha:1];
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (img) [cache setObject:img forKey:key];
    return img;
}

UIImage *CLDBadgeSymbol(CLDBadgeDef *def, CGFloat pointSize) {
    NSString *name = def.symbol ?: @"seal.fill";
    // 2.1.32 (owner: «верни иконки бейджей до того, как ты их менял, когда на овнере была корона просто»): the badges'
    // own symbols again, as up to 2.1.22 — no clouds (CLDCloudGlyph is kept below, unused).
    if ([name isEqualToString:@"cld:helper"] || [name isEqualToString:@"cld:custom"] || [name isEqualToString:@"cld:net"]) return CLDDrawnGlyph(name, pointSize);
    if ([name isEqualToString:@"cld:tester"]) {
        static UIImage *tester;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            UIImage *raw = [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)cld_badge_tester_png length:sizeof cld_badge_tester_png freeWhenDone:NO]];
            tester = [[UIImage imageWithCGImage:raw.CGImage scale:2 orientation:UIImageOrientationUp] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        });
        if (pointSize >= 40 || !tester) return tester;
        CGFloat s = pointSize * 1.15;   // a symbol at `pointSize` is about this wide
        return [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(s, s)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
            [tester drawInRect:CGRectMake(0, 0, s, s)];
        }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightBold];
    return [[UIImage systemImageNamed:name withConfiguration:cfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

// 0.98: a picture painted in one colour (the reference's «colour»: its shape, filled), cached per picture + colour.
static UIImage *CLDTinted(UIImage *img, uint32_t hex) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"%p|%06x", img, hex];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = img.scale;
    UIImage *out = [[[UIGraphicsImageRenderer alloc] initWithSize:img.size format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGRect r = (CGRect){CGPointZero, img.size};
        [img drawInRect:r];
        [[CLDTheme colorFromHex:hex] setFill];
        UIRectFillUsingBlendMode(r, kCGBlendModeSourceIn);
    }];
    out = [out imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    if (out) [cache setObject:out forKey:key];
    return out ?: img;
}

// The symbol, or the badge's own picture once it is loaded (filling the chip).
static void CLDSetGlyph(UIImageView *glyph, CLDBadgeDef *def) {
    // Big enough to be the whole badge (it is the mask of the badge's gradient since 0.45).
    glyph.image = CLDBadgeSymbol(def, 48);
    glyph.tag = 1;
    glyph.accessibilityIdentifier = nil;
    if (!def.imageURL) return;
    NSString *want = def.imageURL;
    glyph.accessibilityIdentifier = want;
    __weak UIImageView *wg = glyph;
    CLDBadgeImage(want, ^(UIImage *img) {
        UIImageView *g = wg;
        if (!img || !g || ![g.accessibilityIdentifier isEqualToString:want]) return;   // reused for another badge
        g.image = def.hasTint ? CLDTinted(img, def.tintHex) : [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        g.tag = 2;
        for (UIView *p = g.superview; p; p = p.superview) {
            [p setNeedsLayout];
            if ([p isKindOfClass:CLDBadgeView.class]) break;
        }
    });
}

static CAGradientLayer *CLDChipGradient(CLDBadgeDef *d) {
    CAGradientLayer *g = [CAGradientLayer layer];
    g.colors = @[ (id)[CLDTheme colorFromHex:d.c1].CGColor, (id)[CLDTheme colorFromHex:d.c2].CGColor ];
    g.startPoint = CGPointMake(0, 0);
    g.endPoint = CGPointMake(1, 1);
    return g;
}

void CLDBadgeParticles(UIView *row, NSArray<CLDBadgeDef *> *defs);
// 2.1.22 (owner: «сделай, что бейджи листаются, но только если их, например, «6+»»): a row with more badges than room
// fills the room and scrolls sideways under a finger (the chips sit in a clipping strip, so the particles above the row
// are not cut off); «+N» is left only for a room too small for two badges.
@interface CLDBadgeView () <UIGestureRecognizerDelegate>
@end
@implementation CLDBadgeView {
    NSArray<CLDBadgeDef *> *_defs;
    NSMutableArray<UIView *> *_chips;
    UILabel *_more;          // "+N"
    NSUInteger _visible;     // chips laid out (the rest is counted in _more)
    UIView *_strip;          // 2.1.22: holds the chips, clips them while the row scrolls
    CGFloat _scroll, _panFrom;
    BOOL _scrolls, _panning;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _chips = [NSMutableArray array];
        _more = [UILabel new];
        _more.textAlignment = NSTextAlignmentCenter;
        _more.textColor = UIColor.whiteColor;
        _more.backgroundColor = [UIColor colorWithWhite:0.45 alpha:0.9];
        _more.clipsToBounds = YES;
        _more.hidden = YES;
        _strip = [UIView new];
        _strip.clipsToBounds = YES;
        _strip.userInteractionEnabled = NO;
        [self addSubview:_strip];
        [self addSubview:_more];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cldTap:)]];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(cldPan:)];
        pan.delegate = self;
        [self addGestureRecognizer:pan];
    }
    return self;
}

- (void)applyBadges:(NSArray<CLDBadgeDef *> *)defs {
    BOOL same = defs.count == _defs.count;
    for (NSUInteger i = 0; same && i < defs.count; i++)
        same = [defs[i].bid isEqualToString:_defs[i].bid] && defs[i].c1 == _defs[i].c1 && defs[i].c2 == _defs[i].c2 &&
               (defs[i].imageURL == _defs[i].imageURL || [defs[i].imageURL isEqualToString:_defs[i].imageURL]);
    _defs = [defs copy];
    self.hidden = defs.count == 0;
    @try { CLDBadgeParticles(self, _defs); } @catch (__unused NSException *e) {}
    if (same) return;   // called on every layout pass; rebuild only on change
    for (UIView *c in _chips) [c removeFromSuperview];
    [_chips removeAllObjects];
    for (CLDBadgeDef *def in defs) {
        UIView *chip = [UIView new];
        chip.clipsToBounds = YES;
        [chip.layer addSublayer:CLDChipGradient(def)];
        UIImageView *glyph = [UIImageView new];
        glyph.contentMode = UIViewContentModeScaleAspectFit;
        glyph.tintColor = UIColor.whiteColor;
        glyph.contentMode = UIViewContentModeScaleAspectFill;
        glyph.clipsToBounds = YES;
        CLDSetGlyph(glyph, def);
        [chip addSubview:glyph];
        chip.isAccessibilityElement = YES;
        chip.accessibilityLabel = def.title;
        chip.accessibilityTraits = UIAccessibilityTraitButton;
        [_strip addSubview:chip];
        [_chips addObject:chip];
    }
    [self setNeedsLayout];
}

- (NSUInteger)fitCount:(CGFloat)h maxWidth:(CGFloat)maxW {
    NSUInteger n = _defs.count;
    CGFloat step = h + CLDGap(h);
    CGFloat all = n ? n * step - CLDGap(h) : 0;
    if (all <= maxW) return n;
    // Not all fit: with room for two or more the row scrolls (all chips, 2.1.22); with less, «+N» only.
    return maxW >= 2 * step - CLDGap(h) ? n : 0;
}

- (CGFloat)widthForHeight:(CGFloat)h maxWidth:(CGFloat)maxW {
    NSUInteger n = _defs.count;
    if (!n || h <= 0) return 0;
    NSUInteger k = [self fitCount:h maxWidth:maxW];
    CGFloat all = n * (h + CLDGap(h)) - CLDGap(h);
    if (k == n) return MIN(all, floor(maxW));   // all of them, or as many as the room shows (the rest scrolls)
    return maxW >= h ? h : 0;   // only "+N"
}

- (CGFloat)widthForHeight:(CGFloat)h { return [self widthForHeight:h maxWidth:CGFLOAT_MAX]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = self.bounds.size.height;
    if (h <= 0) return;
    _visible = [self fitCount:h maxWidth:self.bounds.size.width + 0.5];
    CGFloat allW = _defs.count * (h + CLDGap(h)) - CLDGap(h);
    _scrolls = _visible == _defs.count && allW > self.bounds.size.width + 0.5;
    if (!_scrolls) _scroll = 0;
    else if (!_panning) _scroll = MAX(0, MIN(_scroll, allW - self.bounds.size.width));
    // the strip reaches a little above and below the row: the bigger pictures of other mods' badges are not cut
    CGFloat pad = round(h * 0.2);
    _strip.frame = CGRectInset(self.bounds, 0, -pad);
    _strip.clipsToBounds = _scrolls;
    CGFloat x = -_scroll, g = floor(h * 0.58);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSUInteger i = 0; i < _chips.count; i++) {
        UIView *chip = _chips[i];
        chip.hidden = i >= _visible;
        if (chip.hidden) continue;
        chip.frame = CGRectMake(x, pad, h, h);
        // 0.45 redesign (owner, photo 14): no circle — the badge IS its glyph, filled with the
        // badge's gradient (a picture badge shows its picture with soft corners).
        chip.layer.cornerRadius = 0;
        chip.clipsToBounds = NO;
        CALayer *grad = chip.layer.sublayers.firstObject;
        UIImageView *glyph = (UIImageView *)chip.subviews.firstObject;
        if (glyph.tag == 2 || !glyph.image.CGImage) {
            grad.hidden = glyph.tag == 2;
            glyph.hidden = NO;
            grad.frame = chip.bounds;
            grad.cornerRadius = h / 2.0;
            glyph.frame = glyph.tag == 2 ? chip.bounds : CGRectMake((h - g) / 2.0, (h - g) / 2.0, g, g);
            glyph.layer.cornerRadius = glyph.tag == 2 ? h * 0.22 : 0;
            // 0.101 (owner: «бейджи эталон слишком мелкие по сравнению с обычными»): the reference's pictures carry their own
            // transparent margin, so they are drawn ~30 % bigger than the chip (centred, nothing clips them).
            if (glyph.tag == 2 && i < _defs.count && _defs[i].external) {
                CGFloat e = round(h * 0.15);
                glyph.frame = CGRectInset(chip.bounds, -e, -e);
                glyph.layer.cornerRadius = 0;
            }
        } else {
            grad.hidden = NO;
            grad.cornerRadius = 0;
            grad.frame = chip.bounds;
            CALayer *m = grad.mask ?: [CALayer layer];
            m.frame = grad.bounds;
            m.contents = (__bridge id)glyph.image.CGImage;
            m.contentsGravity = kCAGravityResizeAspect;
            m.contentsScale = glyph.image.scale;
            grad.mask = m;
            glyph.hidden = YES;
        }
        x += h + CLDGap(h);
    }
    [CATransaction commit];
    NSUInteger rest = _defs.count - _visible;
    _more.hidden = rest == 0;
    if (rest) {
        _more.text = [NSString stringWithFormat:@"%lu+", (unsigned long)rest];
        _more.font = [UIFont systemFontOfSize:h * 0.5 weight:UIFontWeightBold];
        _more.frame = CGRectMake(x, 0, MAX(h, [_more sizeThatFits:CGSizeMake(CGFLOAT_MAX, h)].width + h * 0.4), h);
        _more.layer.cornerRadius = h / 2.0;
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    if (!_scrolls) return NO;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:self];
    return fabs(v.x) > fabs(v.y) * 1.2;   // sideways only: a list keeps its vertical scroll
}
- (void)cldPan:(UIPanGestureRecognizer *)p {
    CGFloat h = self.bounds.size.height;
    CGFloat allW = _defs.count * (h + CLDGap(h)) - CLDGap(h), room = MAX(0, allW - self.bounds.size.width);
    if (p.state == UIGestureRecognizerStateBegan) { _panFrom = _scroll; _panning = YES; }
    CGFloat want = _panFrom - [p translationInView:self].x;
    if (want < 0) want = -sqrt(-want) * 2;                 // a little give past the ends
    else if (want > room) want = room + sqrt(want - room) * 2;
    _scroll = want;
    if (p.state == UIGestureRecognizerStateEnded || p.state == UIGestureRecognizerStateCancelled) {
        _scroll = MAX(0, MIN(room, want));
        _panning = NO;
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0
                         animations:^{ [self layoutSubviews]; } completion:nil];
        return;
    }
    [self layoutSubviews];
}

// Taps on a small row are easy to miss: the hit area grows to at least 32 pt high.
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
    CGFloat dy = MAX(0, (32 - self.bounds.size.height) / 2.0);
    return CGRectContainsPoint(CGRectInset(self.bounds, -4, -dy), p);
}

- (void)cldTap:(UITapGestureRecognizer *)t {
    if (!_defs.count) return;
    CGFloat x = [t locationInView:self].x, h = self.bounds.size.height;
    NSUInteger i = (NSUInteger)MAX(0, floor((x + _scroll) / (h + CLDGap(h))));
    [CLDBadgeCard showBadges:_defs startingAt:MIN(i, _defs.count - 1)];
}

@end

#pragma mark - Card

@interface CLDBadgeCardView : UIView
@end

@implementation CLDBadgeCardView {
    NSArray<CLDBadgeDef *> *_defs;
    NSUInteger _index;
    UIView *_dim, *_card, *_icon;
    CAGradientLayer *_iconGrad, *_glow;
    UIImageView *_glyph;
    UILabel *_title, *_desc, *_meta, *_pager;
}

- (instancetype)initWithDefs:(NSArray<CLDBadgeDef *> *)defs index:(NSUInteger)index frame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _defs = defs; _index = index;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dim = [[UIView alloc] initWithFrame:self.bounds];
        _dim.autoresizingMask = self.autoresizingMask;
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
        [self addSubview:_dim];

        CLDTheme *t = CLDTheme.shared;
        _card = [UIView new];
        _card.backgroundColor = t.surface;
        _card.layer.cornerRadius = 30;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        _card.clipsToBounds = YES;
        [self addSubview:_card];
        _glow = [CAGradientLayer layer];
        _glow.type = kCAGradientLayerRadial;
        _glow.startPoint = CGPointMake(0.5, 0.0);
        _glow.endPoint = CGPointMake(1.1, 0.9);
        [_card.layer addSublayer:_glow];

        _icon = [UIView new];
        _icon.layer.cornerRadius = 38;
        _icon.clipsToBounds = YES;
        _iconGrad = [CAGradientLayer layer];
        _iconGrad.startPoint = CGPointMake(0, 0); _iconGrad.endPoint = CGPointMake(1, 1);
        [_icon.layer addSublayer:_iconGrad];
        _glyph = [UIImageView new];
        _glyph.contentMode = UIViewContentModeScaleAspectFit;
        _glyph.tintColor = UIColor.whiteColor;
        [_icon addSubview:_glyph];
        [_card addSubview:_icon];

        _title = [UILabel new];
        _title.font = [t displayFontOfSize:24 weight:UIFontWeightHeavy];
        _title.textColor = t.textPrimary;
        _title.textAlignment = NSTextAlignmentCenter;
        _desc = [UILabel new];
        _desc.font = [t bodyFontOfSize:15 weight:UIFontWeightRegular];
        _desc.textColor = t.textMuted;
        _desc.numberOfLines = 0;
        _desc.textAlignment = NSTextAlignmentCenter;
        _meta = [UILabel new];
        _meta.font = [t bodyFontOfSize:13 weight:UIFontWeightSemibold];
        _meta.textColor = t.accentBright;
        _meta.numberOfLines = 0;
        _meta.textAlignment = NSTextAlignmentCenter;
        _pager = [UILabel new];
        _pager.font = [t bodyFontOfSize:12 weight:UIFontWeightMedium];
        _pager.textColor = t.textMuted;
        _pager.textAlignment = NSTextAlignmentCenter;
        for (UIView *v in @[_title, _desc, _meta, _pager]) [_card addSubview:v];

        // Several badges: swipe sideways between them.
        for (NSNumber *dir in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight)]) {
            UISwipeGestureRecognizer *s = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipe:)];
            s.direction = dir.unsignedIntegerValue;
            [_card addGestureRecognizer:s];
        }
        [_card addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
        [self fill];
    }
    return self;
}

- (void)fill {
    CLDBadgeDef *d = _defs[_index];
    UIColor *c1 = [CLDTheme colorFromHex:d.c1], *c2 = [CLDTheme colorFromHex:d.c2];
    _iconGrad.colors = @[ (id)c1.CGColor, (id)c2.CGColor ];
    _glow.colors = @[ (id)[c1 colorWithAlphaComponent:0.35].CGColor, (id)[c2 colorWithAlphaComponent:0.0].CGColor ];
    CLDSetGlyph(_glyph, d);
    _title.text = d.title;
    _desc.text = d.desc.length ? d.desc : CLDL(@"Кастомный бейдж meowtok.");
    NSMutableArray *meta = [NSMutableArray array];
    // 2.1.4 (owner: «на бейдже при нажатии НЕ показывается, кто выдал — видно только в админ-панели»).
    if (d.grantedAt) {
        NSDateFormatter *f = [NSDateFormatter new];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"ru_RU"];
        f.dateFormat = @"d MMMM yyyy";
        [meta addObject:[CLDL(@"Дата: ") stringByAppendingString:[f stringFromDate:d.grantedAt]]];
    }
    // 0.99 (owner): another mod's badge has no grant history here — it says whose it is instead of a date.
    if (d.external) _meta.text = CLDL(@"Значок другого мода");
    else _meta.text = meta.count ? [meta componentsJoinedByString:@"\n"] : CLDL(@"Выдан до появления истории выдачи");
    _pager.text = nil;   // 2.1.4: one badge per card, no paging
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = MIN(self.bounds.size.width - 48, 340), pad = 24, inner = w - pad * 2;
    CGFloat y = 30;
    _icon.frame = CGRectMake((w - 76) / 2.0, y, 76, 76);
    // 0.48 (owner: the card still showed the old round chip): like the badge row — the glyph
    // itself filled with the badge's gradient, a picture badge with soft corners, no circle.
    _icon.layer.cornerRadius = 0;
    _icon.clipsToBounds = NO;
    _iconGrad.frame = _icon.bounds;
    if (_glyph.tag == 2 || !_glyph.image.CGImage) {
        _iconGrad.hidden = _glyph.tag == 2;
        _iconGrad.mask = nil;
        _iconGrad.cornerRadius = _icon.bounds.size.width / 2.0;
        _glyph.hidden = NO;
        _glyph.frame = _glyph.tag == 2 ? _icon.bounds : CGRectInset(_icon.bounds, 19, 19);
        _glyph.contentMode = _glyph.tag == 2 ? UIViewContentModeScaleAspectFill : UIViewContentModeScaleAspectFit;
        _glyph.clipsToBounds = YES;
        _glyph.layer.cornerRadius = _glyph.tag == 2 ? _glyph.bounds.size.width * 0.22 : 0;
    } else {
        _iconGrad.hidden = NO;
        _iconGrad.cornerRadius = 0;
        CALayer *m = _iconGrad.mask ?: [CALayer layer];
        m.frame = _iconGrad.bounds;
        m.contents = (__bridge id)_glyph.image.CGImage;
        m.contentsGravity = kCAGravityResizeAspect;
        _iconGrad.mask = m;
        _glyph.hidden = YES;
    }
    y += 76 + 18;
    _title.frame = CGRectMake(pad, y, inner, 30); y += 36;
    CGFloat dh = [_desc sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height;
    _desc.frame = CGRectMake(pad, y, inner, dh); y += dh + 14;
    CGFloat mh = [_meta sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height;
    _meta.frame = CGRectMake(pad, y, inner, mh); y += mh + (_pager.text ? 12 : 26);
    if (_pager.text) { _pager.frame = CGRectMake(pad, y, inner, 16); y += 16 + 18; }
    _card.bounds = CGRectMake(0, 0, w, y);
    _card.center = CGPointMake(self.bounds.size.width / 2.0, self.bounds.size.height / 2.0);
    _glow.frame = _card.bounds;
}

- (void)swipe:(UISwipeGestureRecognizer *)s {
    if (_defs.count < 2) return;
    BOOL next = s.direction == UISwipeGestureRecognizerDirectionLeft;
    _index = (_index + (next ? 1 : _defs.count - 1)) % _defs.count;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    CGFloat dx = next ? -24 : 24;
    [UIView animateWithDuration:0.12 animations:^{
        self->_card.alpha = 0.0; self->_card.transform = CGAffineTransformMakeTranslation(dx, 0);
    } completion:^(__unused BOOL f) {
        [self fill];
        [self layoutIfNeeded];
        self->_card.transform = CGAffineTransformMakeTranslation(-dx, 0);
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.4 options:0 animations:^{
            self->_card.alpha = 1; self->_card.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];
}

- (void)present {
    [self layoutIfNeeded];
    _dim.alpha = 0;
    _card.alpha = 0;
    _card.transform = CGAffineTransformMakeScale(0.86, 0.86);
    _icon.transform = CGAffineTransformMakeScale(0.4, 0.4);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [UIView animateWithDuration:0.25 animations:^{ self->_dim.alpha = 1; }];
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.5 options:0 animations:^{
        self->_card.alpha = 1; self->_card.transform = CGAffineTransformIdentity;
    } completion:nil];
    [UIView animateWithDuration:0.6 delay:0.08 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:0 animations:^{
        self->_icon.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)dismiss {
    [UIView animateWithDuration:0.2 animations:^{
        self->_dim.alpha = 0; self->_card.alpha = 0;
        self->_card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    } completion:^(__unused BOOL f) { [self removeFromSuperview]; }];
}

@end

@implementation CLDBadgeCard

+ (void)showBadges:(NSArray<CLDBadgeDef *> *)defs startingAt:(NSUInteger)index {
    if (!defs.count) return;
    // 2.1.4 (owner: «убери возможность листать бейджи; информация только при нажатии»): only the badge tapped.
    defs = @[defs[MIN(index, defs.count - 1)]];
    index = 0;
    UIWindow *win = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) return;
    // 2.1.17 (owner: «переделай плашки при нажатии на бейджи, сделай более MD3 и не слопно»): the badge in the shared
    // Material 3 info card — its own picture (a glyph in its gradient), its name, what it is for, when it was given.
    CLDBadgeDef *d = defs.firstObject;
    NSMutableArray *meta = [NSMutableArray array];
    if (d.grantedAt) {
        NSDateFormatter *f = [NSDateFormatter new];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"ru_RU"];
        f.dateFormat = @"d MMMM yyyy";
        [meta addObject:[CLDL(@"Выдан: ") stringByAppendingString:[f stringFromDate:d.grantedAt]]];
    } else if (d.external) [meta addObject:CLDL(@"Значок другого мода")];
    if ([d.bid isEqualToString:@"supporter"]) [meta addObject:CLDL(@"Вместе с ним — рамка «Ангельское свечение».")];
    NSString *body = d.desc.length ? d.desc : CLDL(@"Кастомный бейдж MeowTok.");
    UIColor *tint = [CLDTheme colorFromHex:d.c1];

    void (^presentWithImage)(UIImage *, BOOL) = ^(UIImage *rawPic, BOOL isCustomPic) {
        UIImage *pic = rawPic;
        if (pic && !isCustomPic) {   // a glyph: drawn in the badge's own gradient, as big as the popup shows it
            pic = CLDBadgeSymbol(d, 96) ?: pic;
            UIColor *c1 = [CLDTheme colorFromHex:d.c1], *c2 = [CLDTheme colorFromHex:d.c2];
            CGSize sz = CGSizeMake(96, 96);
            pic = [[[UIGraphicsImageRenderer alloc] initWithSize:sz] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
                CGContextRef c = ctx.CGContext;
                UIImage *m = [pic imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
                CGRect r = CGRectMake(0, 0, sz.width, sz.height);
                CGContextSaveGState(c);
                CGContextTranslateCTM(c, 0, sz.height); CGContextScaleCTM(c, 1, -1);
                CGContextClipToMask(c, r, m.CGImage);
                CGContextScaleCTM(c, 1, -1); CGContextTranslateCTM(c, 0, -sz.height);
                CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
                CGGradientRef g = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)@[(id)c1.CGColor, (id)c2.CGColor], NULL);
                CGContextDrawLinearGradient(c, g, CGPointZero, CGPointMake(sz.width, sz.height), 0);
                CGGradientRelease(g); CGColorSpaceRelease(cs);
                CGContextRestoreGState(c);
            }];
            pic = [pic imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        } else if (pic) {
            pic = d.hasTint ? CLDTinted(pic, d.tintHex) : [pic imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        }
        [CLDInfoCard showWithIcon:pic tint:tint title:d.title body:body details:meta];
    };

    if (d.imageURL.length) {
        __block BOOL presented = NO;
        CLDBadgeImage(d.imageURL, ^(UIImage *img) {
            if (presented || !img) return;
            presented = YES;
            presentWithImage(img, YES);
        });
        if (!presented) {
            // If not synchronously cached, give network a brief window before falling back to the symbol.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (presented) return;
                presented = YES;
                presentWithImage(CLDBadgeSymbol(d, 48), NO);
            });
        }
    } else {
        presentWithImage(CLDBadgeSymbol(d, 48), NO);
    }
    (void)win;
}

@end
