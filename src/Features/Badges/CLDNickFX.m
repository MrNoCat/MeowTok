// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.10 (owner: «очень плавный, медленный переливающийся градиент ников» and «частицы по бейджам, у кастомного бейджа
// его картинка, с низкой нагрузкой»).
//
// Colour flow (nick.shimmer). 2.1.19 (owner: «убери переливание ников, нужно только что сам цвет переливается, а не
// вокруг ника белое сияние»): no light band any more. The nickname's own colours flow along its letters: a strip of
// them (first, last, first …) slides by one period, so a pass ends where it began and nothing jumps. It is masked by a
// picture of the label's own text, so it stays inside the letters. The nickname layer is rasterized for its glow and
// anything moving inside re-renders that bitmap, so it does not run all the time: one shared timer starts a single
// 2.6 s pass every few seconds on the nicknames on screen; between passes nothing moves and the bitmap stays.
//
// Particles (nick.particles): a few tiny copies of the badge glyphs (a custom badge: its picture) float up from the
// badge row and fade. One emitter per badge row, about one particle a second, all of it in the render server.
//
// Both are off in Low Power Mode and with Reduce Motion.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDRegistry.h"
#import "CLDBadgeView.h"

static BOOL CLDFXAllowed(void) {
    return !NSProcessInfo.processInfo.isLowPowerModeEnabled && !NO /* 2.1.31: Reduce Motion does not change the mod (owner) */;
}
static BOOL CLDFXKey(NSString *k) {
    if (CLDPerfMode()) return NO;
    id v = [CLDSettings.shared objectForKey:k];
    return v ? [v boolValue] : YES;
}

#pragma mark - sheen

static const void *kSheenBoxKey = &kSheenBoxKey;
static const void *kSheenTextKey = &kSheenTextKey;
static const void *kSheenTriesKey = &kSheenTriesKey;
static NSHashTable<UIView *> *gSheenLabels;
static NSTimer *gSheenTimer;

static NSString *CLDLabelText(UIView *l) {
    if ([l respondsToSelector:@selector(text)]) { id t = [(id)l text]; if ([t isKindOfClass:NSString.class]) return t; }
    if ([l respondsToSelector:@selector(attributedText)]) { id t = [(id)l attributedText]; if ([t isKindOfClass:NSAttributedString.class]) return [t string]; }
    return @"";
}

// 2.1.23 (owner: «градиенты часто не переливаются»): a label that had not drawn its text yet gave an empty mask, and after
// two such tries the flow stayed invisible for good. A mask counts only when it has letters in it (a 32×8 look is enough).
// 2.1.37 (owner: «ники в списке чатов иногда просто полоской градиента становятся»): a label with a background of its own
// gave a mask that was solid all over, and the band showed as a plain strip. A mask is letters only: some ink, and not
// most of the label filled.
static BOOL CLDHasInk(CGImageRef img) {
    uint8_t px[32 * 8] = {0};
    CGContextRef c = CGBitmapContextCreate(px, 32, 8, 8, 32, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    if (!c) return YES;
    CGContextDrawImage(c, CGRectMake(0, 0, 32, 8), img);
    CGContextRelease(c);
    int ink = 0, solid = 0;
    for (int i = 0; i < 32 * 8; i++) { if (px[i] > 24) ink++; if (px[i] > 230) solid++; }
    return ink > 0 && solid < 32 * 8 * 0.8;
}

// The mask: the label as drawn right now (letters opaque, the rest clear), without the band itself.
static BOOL CLDSheenMask(UIView *label, CALayer *box) {
    CGSize sz = label.bounds.size;
    if (sz.width < 4 || sz.height < 4 || sz.width * sz.height > 600 * 80) return NO;
    BOOL wasHidden = box.hidden;
    box.hidden = YES;
    // the letters only: the label's own fill is off while it is drawn
    CGColorRef fill = label.layer.backgroundColor;
    if (fill) CGColorRetain(fill);
    label.layer.backgroundColor = NULL;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [label.layer renderInContext:c.CGContext];
    }];
    label.layer.backgroundColor = fill;
    if (fill) CGColorRelease(fill);
    box.hidden = wasHidden;
    if (!img.CGImage || !CLDHasInk(img.CGImage)) return NO;   // 2.1.23: not drawn yet — tried again next pass
    CALayer *m = box.mask ?: [CALayer layer];
    m.frame = box.bounds;
    m.contents = (__bridge id)img.CGImage;
    m.contentsScale = img.scale;
    box.mask = m;
    return YES;
}

static void CLDSheenPass(UIView *label) {
    CALayer *box = objc_getAssociatedObject(label, kSheenBoxKey);
    if (!box || !label.window || label.hidden || label.alpha < 0.05) return;
    CGRect onScreen = [label convertRect:label.bounds toView:nil];
    if (!CGRectIntersectsRect(onScreen, label.window.bounds)) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    box.frame = label.bounds;
    NSString *key = [NSString stringWithFormat:@"%@|%.0fx%.0f", CLDLabelText(label), label.bounds.size.width, label.bounds.size.height];
    NSInteger tries = [objc_getAssociatedObject(label, kSheenTriesKey) integerValue];
    // A label that draws itself later (YYLabel) may give an empty picture at first: drawn again on the next two passes.
    if (![key isEqualToString:objc_getAssociatedObject(label, kSheenTextKey)] || tries < 2) {
        if (!CLDSheenMask(label, box)) {
            box.mask = nil;
            box.hidden = YES;
            objc_setAssociatedObject(label, kSheenTextKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);   // not a try: asked again
            [CATransaction commit];
            return;
        }
        objc_setAssociatedObject(label, kSheenTextKey, key, OBJC_ASSOCIATION_COPY_NONATOMIC);
        objc_setAssociatedObject(label, kSheenTriesKey, @(tries + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!box.mask) { box.hidden = YES; [CATransaction commit]; return; }   // never a band without its letters
    box.hidden = NO;
    CAGradientLayer *band = (CAGradientLayer *)box.sublayers.firstObject;
    CGFloat W = MAX(box.bounds.size.width, 8), H = box.bounds.size.height;
    CGFloat period = MAX(40, W * 0.9);   // one colour cycle a little shorter than the nickname
    band.bounds = CGRectMake(0, 0, period * 3, H);   // the strip holds the cycle three times: it covers the text at both ends of a pass
    band.anchorPoint = CGPointMake(0, 0.5);
    band.position = CGPointMake(-period, H / 2);
    [CATransaction commit];
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.x"];
    a.fromValue = @(-period);
    a.toValue = @0;
    a.duration = 2.6;
    a.beginTime = CACurrentMediaTime() + fmod(MAX(0, CGRectGetMinX(onScreen)), 320) / 320.0 * 0.35;   // a slow wave down a list
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    a.removedOnCompletion = YES;
    [band addAnimation:a forKey:@"cld.sheen"];
}

static void CLDSheenStartTimerIfNeeded(void);

static void CLDSheenTick(void) {
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) {
        [gSheenTimer invalidate];
        gSheenTimer = nil;
        return;
    }
    NSArray<UIView *> *live = gSheenLabels.allObjects;
    if (!live.count || !CLDFXKey(@"nick.shimmer")) {
        [gSheenTimer invalidate];
        gSheenTimer = nil;
        return;
    }
    if (!CLDFXAllowed()) return;
    for (UIView *l in live) CLDSheenPass(l);
}

static void CLDSheenStartTimerIfNeeded(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
                                                        object:nil
                                                         queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            if (gSheenLabels.allObjects.count > 0 && CLDFXKey(@"nick.shimmer")) {
                CLDSheenStartTimerIfNeeded();
            }
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification
                                                        object:nil
                                                         queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            [gSheenTimer invalidate];
            gSheenTimer = nil;
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification
                                                        object:nil
                                                         queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            BOOL allowed = CLDFXAllowed() && CLDFXKey(@"nick.shimmer");
            if (!allowed) {
                [gSheenTimer invalidate];
                gSheenTimer = nil;
                for (UIView *l in gSheenLabels.allObjects) {
                    CALayer *b = objc_getAssociatedObject(l, kSheenBoxKey);
                    b.hidden = YES;
                }
            } else if (gSheenLabels.allObjects.count > 0) {
                for (UIView *l in gSheenLabels.allObjects) {
                    CALayer *b = objc_getAssociatedObject(l, kSheenBoxKey);
                    if (b.mask) b.hidden = NO;
                }
                CLDSheenStartTimerIfNeeded();
            }
        }];
    });
    if (!gSheenTimer && UIApplication.sharedApplication.applicationState != UIApplicationStateBackground) {
        gSheenTimer = [NSTimer timerWithTimeInterval:4.2 repeats:YES block:^(__unused NSTimer *t) { CLDSheenTick(); }];
        gSheenTimer.tolerance = 0.6;
        [NSRunLoop.mainRunLoop addTimer:gSheenTimer forMode:NSRunLoopCommonModes];
    }
}

void CLDNickSheen(UIView *label, BOOL want, NSArray<NSNumber *> *stops) {
    if (![label isKindOfClass:UIView.class]) return;
    CALayer *box = objc_getAssociatedObject(label, kSheenBoxKey);
    want = want && CLDFXKey(@"nick.shimmer");
    if (!want) {
        if (box) { [box removeFromSuperlayer]; objc_setAssociatedObject(label, kSheenBoxKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        [gSheenLabels removeObject:label];
        return;
    }
    if (!gSheenLabels) gSheenLabels = [NSHashTable weakObjectsHashTable];
    if (!box) {
        box = [CALayer layer];
        box.name = @"cld.sheen";
        box.masksToBounds = YES;
        box.hidden = YES;   // stay invisible until CLDSheenMask attaches a valid text glyph mask
        CAGradientLayer *band = [CAGradientLayer layer];
        band.startPoint = CGPointMake(0, 0.5);
        band.endPoint = CGPointMake(1, 0.5);
        [box addSublayer:band];
        [label.layer addSublayer:box];
        objc_setAssociatedObject(label, kSheenBoxKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (box.superlayer != label.layer) [label.layer addSublayer:box];
    // The nickname's colours, then the first again: three periods of the cycle, so the strip can slide by one.
    CAGradientLayer *band = (CAGradientLayer *)box.sublayers.firstObject;
    NSMutableArray *cycle = [NSMutableArray array];
    for (NSNumber *n in stops.count >= 2 ? stops : @[]) {
        uint32_t c = n.unsignedIntValue;
        CGFloat comp[4] = { ((c >> 16) & 0xFF) / 255.0, ((c >> 8) & 0xFF) / 255.0, (c & 0xFF) / 255.0, 1 };
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGColorRef cg = CGColorCreate(sp, comp);
        CGColorSpaceRelease(sp);
        if (cg) { [cycle addObject:(__bridge_transfer id)cg]; }
    }
    if (cycle.count < 2) { [box removeFromSuperlayer]; objc_setAssociatedObject(label, kSheenBoxKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); [gSheenLabels removeObject:label]; return; }
    NSMutableArray *strip = [NSMutableArray array];
    for (int k = 0; k < 3; k++) [strip addObjectsFromArray:cycle];
    [strip addObject:cycle.firstObject];
    if (![band.colors isEqualToArray:strip]) band.colors = strip;
    BOOL fresh = ![gSheenLabels containsObject:label];
    NSString *curKey = [NSString stringWithFormat:@"%@|%.0fx%.0f", CLDLabelText(label), label.bounds.size.width, label.bounds.size.height];
    NSString *oldKey = objc_getAssociatedObject(label, kSheenTextKey);
    BOOL textChanged = oldKey && ![oldKey isEqualToString:curKey];
    if (textChanged) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        box.mask = nil;
        box.hidden = YES;
        [CATransaction commit];
        objc_setAssociatedObject(label, kSheenTextKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        objc_setAssociatedObject(label, kSheenTriesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [gSheenLabels addObject:label];
    // 2.1.23: a nickname that just appeared flows right away, not only on the next shared pass (up to 4 s later).
    if ((fresh || textChanged) && CLDFXAllowed()) {
        __weak UIView *wl = label;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *l = wl;
            CALayer *b = l ? objc_getAssociatedObject(l, kSheenBoxKey) : nil;
            if (b && ![b.sublayers.firstObject animationForKey:@"cld.sheen"]) CLDSheenPass(l);
        });
    }
    CLDSheenStartTimerIfNeeded();
}

#pragma mark - particles

static const void *kEmitterKey = &kEmitterKey;
static const void *kEmitterSigKey = &kEmitterSigKey;
static const void *kNickEmitterKey = &kNickEmitterKey;
static const void *kNickEmitterSigKey = &kNickEmitterSigKey;
static const void *kNickEmitterSentinelKey = &kNickEmitterSentinelKey;
static NSHashTable<UIView *> *gBadgeParticleRows;
static NSHashTable<UIView *> *gNickParticleLabels;

@interface CLDNickEmitterSentinel : NSObject
@property (nonatomic, weak) CAEmitterLayer *emitter;
@end
@implementation CLDNickEmitterSentinel
- (void)dealloc {
    CAEmitterLayer *e = _emitter;
    if (!e) return;
    if (NSThread.isMainThread) [e removeFromSuperlayer];
    else dispatch_async(dispatch_get_main_queue(), ^{ [e removeFromSuperlayer]; });
}
@end

static void CLDParticleSyncAll(void) {
    BOOL bg = UIApplication.sharedApplication.applicationState == UIApplicationStateBackground;
    BOOL on = !bg && CLDFXKey(@"nick.particles") && CLDFXAllowed();
    for (UIView *r in gBadgeParticleRows.allObjects) {
        CAEmitterLayer *e = objc_getAssociatedObject(r, kEmitterKey);
        if (e) e.birthRate = on ? 1.0f : 0.0f;
    }
    for (UIView *l in gNickParticleLabels.allObjects) {
        CAEmitterLayer *e = objc_getAssociatedObject(l, kNickEmitterKey);
        if (e) e.birthRate = on ? 1.0f : 0.0f;
    }
}

static void CLDParticleObserveOnce(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gBadgeParticleRows = [NSHashTable weakObjectsHashTable];
        gNickParticleLabels = [NSHashTable weakObjectsHashTable];
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        void (^sync)(NSNotification *) = ^(__unused NSNotification *n) { CLDParticleSyncAll(); };
        [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:sync];
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:sync];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:sync];
        [nc addObserverForName:NSProcessInfoPowerStateDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:sync];
    });
}

static UIImage *CLDDot(UIImage *glyph, uint32_t hex) {
    CGFloat S = 18;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIColor *c = [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0 green:((hex >> 8) & 0xFF) / 255.0 blue:(hex & 0xFF) / 255.0 alpha:1];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *rc) {
        if (glyph) {
            UIImage *g = glyph.renderingMode == UIImageRenderingModeAlwaysOriginal ? glyph : [glyph imageWithTintColor:c renderingMode:UIImageRenderingModeAlwaysOriginal];
            CGSize gs = g.size;
            CGFloat k = MIN(S / MAX(1, gs.width), S / MAX(1, gs.height));
            CGSize d = CGSizeMake(gs.width * k, gs.height * k);
            [g drawInRect:CGRectMake((S - d.width) / 2, (S - d.height) / 2, d.width, d.height)];
        } else {
            [c setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(5, 5, 8, 8)] fill];
        }
    }];
}

static CAEmitterCell *CLDCell(UIImage *img) {
    CAEmitterCell *c = [CAEmitterCell emitterCell];
    c.contents = (__bridge id)img.CGImage;
    c.contentsScale = img.scale;
    c.birthRate = 0.45;
    c.lifetime = 2.0; c.lifetimeRange = 0.5;
    c.velocity = 11; c.velocityRange = 5;
    c.emissionLongitude = -M_PI_2; c.emissionRange = M_PI / 3;
    c.yAcceleration = -3;
    c.scale = 0.42; c.scaleRange = 0.12; c.scaleSpeed = -0.12;
    c.alphaSpeed = -0.5;
    c.spin = 0; c.spinRange = 1.2;
    return c;
}

void CLDBadgeParticles(UIView *row, NSArray<CLDBadgeDef *> *defs) {
    if (![row isKindOfClass:UIView.class]) return;
    CAEmitterLayer *em = objc_getAssociatedObject(row, kEmitterKey);
    BOOL want = defs.count && CLDFXKey(@"nick.particles") && CLDFXAllowed();
    if (!want) {
        if (em) { [em removeFromSuperlayer]; objc_setAssociatedObject(row, kEmitterKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        objc_setAssociatedObject(row, kEmitterSigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    NSMutableArray *ids = [NSMutableArray array];
    for (CLDBadgeDef *d in defs) [ids addObject:[NSString stringWithFormat:@"%@:%x:%@", d.bid, d.c1, d.imageURL ?: @""]];
    NSString *sig = [ids componentsJoinedByString:@","];
    CLDParticleObserveOnce();
    if (!em) {
        em = [CAEmitterLayer layer];
        em.name = @"cld.particles";
        em.emitterShape = kCAEmitterLayerRectangle;
        em.emitterMode = kCAEmitterLayerSurface;
        em.renderMode = kCAEmitterLayerUnordered;
        [row.layer insertSublayer:em atIndex:0];
        objc_setAssociatedObject(row, kEmitterKey, em, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [gBadgeParticleRows addObject:row];
    em.birthRate = UIApplication.sharedApplication.applicationState == UIApplicationStateBackground ? 0.0f : 1.0f;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect b = row.bounds;
    em.frame = b;
    em.emitterPosition = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    em.emitterSize = CGSizeMake(MAX(4, b.size.width), MAX(4, b.size.height * 0.6));
    [CATransaction commit];
    if ([sig isEqualToString:objc_getAssociatedObject(row, kEmitterSigKey)]) return;
    objc_setAssociatedObject(row, kEmitterSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
    NSMutableArray<CAEmitterCell *> *cells = [NSMutableArray array];
    NSUInteger n = MIN(defs.count, (NSUInteger)3);
    for (NSUInteger i = 0; i < n; i++) {
        CLDBadgeDef *d = defs[i];
        [cells addObject:CLDCell(CLDDot(CLDBadgeSymbol(d, 18), d.c1))];
    }
    for (CAEmitterCell *c in cells) c.birthRate = 0.9 / MAX(1, cells.count);   // about one a second per row in all
    em.emitterCells = cells;
    // A custom badge: its own picture instead of the symbol, once it is loaded.
    __weak CAEmitterLayer *wem = em;
    __weak UIView *wrow = row;
    for (NSUInteger i = 0; i < n; i++) {
        CLDBadgeDef *d = defs[i];
        if (!d.imageURL.length) continue;
        CLDBadgeImage(d.imageURL, ^(UIImage *img) {
            CAEmitterLayer *e = wem;
            if (!img || !e || ![sig isEqualToString:objc_getAssociatedObject(wrow, kEmitterSigKey)] || i >= e.emitterCells.count) return;
            UIImage *pic = CLDDot([img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal], d.c1);
            NSMutableArray<CAEmitterCell *> *cs = [e.emitterCells mutableCopy];
            CAEmitterCell *c = CLDCell(pic);
            c.birthRate = cs[i].birthRate;
            cs[i] = c;
            e.emitterCells = cs;
        });
    }
}

// 2.1.25 (owner: «частицы из градиентных ников тоже»): a gradient nickname gives off a few tiny dots in its own colours,
// rising from its letters and fading — the badges' particles, quieter (about one every 1.5 s per nickname), only while
// «Частицы» is on and the phone is not saving power.
void CLDNickParticles(UIView *label, BOOL want, NSArray<NSNumber *> *stops) {
    if (![label isKindOfClass:UIView.class]) return;
    CLDParticleObserveOnce();
    CAEmitterLayer *em = objc_getAssociatedObject(label, kNickEmitterKey);
    // beside the nickname, not inside it: its layer is rasterized for the glow, and moving dots inside would redraw it every frame
    UIView *host = label.superview;
    want = want && host && stops.count >= 2 && CLDFXKey(@"nick.particles") && CLDFXAllowed() && label.bounds.size.width > 8;
    if (!want) {
        if (em) { [em removeFromSuperlayer]; objc_setAssociatedObject(label, kNickEmitterKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        objc_setAssociatedObject(label, kNickEmitterSentinelKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, kNickEmitterSigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [gNickParticleLabels removeObject:label];
        return;
    }
    if (!em) {
        em = [CAEmitterLayer layer];
        em.name = @"cld.nickParticles";
        em.emitterShape = kCAEmitterLayerLine;
        em.emitterMode = kCAEmitterLayerOutline;
        em.renderMode = kCAEmitterLayerUnordered;
        objc_setAssociatedObject(label, kNickEmitterKey, em, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDNickEmitterSentinel *sentinel = [CLDNickEmitterSentinel new];
        sentinel.emitter = em;
        objc_setAssociatedObject(label, kNickEmitterSentinelKey, sentinel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [gNickParticleLabels addObject:label];
    em.birthRate = UIApplication.sharedApplication.applicationState == UIApplicationStateBackground ? 0.0f : 1.0f;
    if (em.superlayer != host.layer) [host.layer insertSublayer:em above:label.layer];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect b = label.bounds;
    // the text's own width (a label is often wider than its words)
    CGFloat tw = [label respondsToSelector:@selector(sizeThatFits:)] ? MIN(b.size.width, [label sizeThatFits:CGSizeMake(CGFLOAT_MAX, b.size.height)].width) : b.size.width;
    em.frame = label.frame;
    NSTextAlignment al = [label isKindOfClass:UILabel.class] ? ((UILabel *)label).textAlignment : NSTextAlignmentLeft;
    CGFloat mx = al == NSTextAlignmentCenter ? b.size.width / 2 : al == NSTextAlignmentRight ? b.size.width - tw / 2 : tw / 2;
    em.emitterPosition = CGPointMake(mx, b.size.height * 0.35);
    em.emitterSize = CGSizeMake(MAX(4, tw), 1);
    [CATransaction commit];
    NSString *sig = [stops componentsJoinedByString:@","];
    if ([sig isEqualToString:objc_getAssociatedObject(label, kNickEmitterSigKey)]) return;
    objc_setAssociatedObject(label, kNickEmitterSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
    NSMutableArray<CAEmitterCell *> *cells = [NSMutableArray array];
    NSUInteger n = MIN(stops.count, (NSUInteger)3);
    for (NSUInteger i = 0; i < n; i++) {
        CAEmitterCell *c = CLDCell(CLDDot(nil, stops[i].unsignedIntValue));
        c.scale = 0.32; c.scaleRange = 0.08;
        c.velocity = 9; c.lifetime = 1.6;
        [cells addObject:c];
    }
    for (CAEmitterCell *c in cells) c.birthRate = 0.65 / MAX(1, cells.count);
    em.emitterCells = cells;
}
