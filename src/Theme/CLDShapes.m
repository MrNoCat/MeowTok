// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDRate.h"
#import "CLDShapes.h"

@implementation CLDShapes

+ (UIBezierPath *)sparkPathInRect:(CGRect)rect lobes:(NSInteger)lobes amplitude:(CGFloat)amp {
    CGPoint c = CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect));
    CGFloat R = MIN(rect.size.width, rect.size.height) / 2.0;
    const NSInteger steps = 180;
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSInteger i = 0; i <= steps; i++) {
        CGFloat t = (CGFloat)i / steps * 2.0 * M_PI;
        CGFloat r = R * (1.0 + amp * cos(lobes * t));
        CGPoint p = CGPointMake(c.x + r * cos(t), c.y + r * sin(t));
        if (i == 0) [path moveToPoint:p];
        else        [path addLineToPoint:p];
    }
    [path closePath];
    return path;
}

+ (UIBezierPath *)chipSparkInRect:(CGRect)rect {
    // inset so the lobes stay inside the rect (amp expands past R)
    CGRect r = CGRectInset(rect, rect.size.width * 0.055, rect.size.height * 0.055);
    return [self sparkPathInRect:r lobes:8 amplitude:0.11];
}

// Superellipse (squircle): |x/a|^n + |y/b|^n = 1, n≈5.
+ (UIBezierPath *)squirclePathInRect:(CGRect)rect {
    CGPoint c = CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect));
    CGFloat a = rect.size.width / 2.0, b = rect.size.height / 2.0;
    const CGFloat n = 5.0;
    const NSInteger steps = 120;
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSInteger i = 0; i <= steps; i++) {
        CGFloat t = (CGFloat)i / steps * 2.0 * M_PI;
        CGFloat ct = cos(t), st = sin(t);
        CGFloat x = c.x + a * copysign(pow(fabs(ct), 2.0 / n), ct);
        CGFloat y = c.y + b * copysign(pow(fabs(st), 2.0 / n), st);
        CGPoint p = CGPointMake(x, y);
        if (i == 0) [path moveToPoint:p]; else [path addLineToPoint:p];
    }
    [path closePath];
    return path;
}

// Pointy-top regular hexagon inscribed in rect.
+ (UIBezierPath *)hexagonPathInRect:(CGRect)rect {
    CGPoint c = CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect));
    CGFloat R = MIN(rect.size.width, rect.size.height) / 2.0;
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSInteger i = 0; i < 6; i++) {
        CGFloat t = (-90.0 + 60.0 * i) * M_PI / 180.0;
        CGPoint p = CGPointMake(c.x + R * cos(t), c.y + R * sin(t));
        if (i == 0) [path moveToPoint:p]; else [path addLineToPoint:p];
    }
    [path closePath];
    return path;
}

+ (UIImage *)avatarPreviewForShape:(NSInteger)shape side:(CGFloat)side color:(UIColor *)color {
    CGRect rect = CGRectMake(0, 0, side, side);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:rect.size];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        UIBezierPath *p = (shape == 0)
            ? [UIBezierPath bezierPathWithOvalInRect:CGRectInset(rect, 1, 1)]
            : [self avatarPathForShape:shape inRect:CGRectInset(rect, 1, 1)];
        [color setFill];
        [p fill];
    }];
}

// r(θ) = R·(1 + amp·cos(n(θ − phase))), shrunk so the lobe tips touch the square's edge.
+ (UIBezierPath *)lobedIn:(CGRect)sq lobes:(NSInteger)n amplitude:(CGFloat)amp phase:(CGFloat)phase {
    CGPoint c = CGPointMake(CGRectGetMidX(sq), CGRectGetMidY(sq));
    CGFloat R = sq.size.width / 2.0 / (1.0 + amp);
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (int i = 0; i <= 240; i++) {
        CGFloat t = (CGFloat)i / 240 * 2 * M_PI, r = R * (1.0 + amp * cos(n * (t - phase)));
        CGPoint q = CGPointMake(c.x + r * cos(t), c.y + r * sin(t));
        if (i == 0) [p moveToPoint:q]; else [p addLineToPoint:q];
    }
    [p closePath];
    return p;
}

// The classic 16·sin³t heart, fitted into the square.
+ (UIBezierPath *)heartPathInRect:(CGRect)sq {
    CGFloat k = sq.size.width / 34.0, cx = CGRectGetMidX(sq), cy = CGRectGetMidY(sq) - 2.0 * k;
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (int i = 0; i <= 240; i++) {
        CGFloat t = (CGFloat)i / 240 * 2 * M_PI, st = sin(t);
        CGFloat x = 16 * st * st * st, y = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t);
        CGPoint q = CGPointMake(cx + x * k, cy - y * k);
        if (i == 0) [p moveToPoint:q]; else [p addLineToPoint:q];
    }
    [p closePath];
    return p;
}

// |x|^n + |y|^n = 1 (n < 2: a rounded diamond).
+ (UIBezierPath *)superellipseIn:(CGRect)sq power:(CGFloat)n {
    CGPoint c = CGPointMake(CGRectGetMidX(sq), CGRectGetMidY(sq));
    CGFloat a = sq.size.width / 2.0;
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (int i = 0; i <= 240; i++) {
        CGFloat t = (CGFloat)i / 240 * 2 * M_PI, ct = cos(t), st = sin(t);
        CGFloat x = a * copysign(pow(fabs(ct), 2.0 / n), ct), y = a * copysign(pow(fabs(st), 2.0 / n), st);
        CGPoint q = CGPointMake(c.x + x, c.y + y);
        if (i == 0) [p moveToPoint:q]; else [p addLineToPoint:q];
    }
    [p closePath];
    return p;
}

+ (UIBezierPath *)spinPathForShape:(NSInteger)shape inRect:(CGRect)rect {
    // How far the shape reaches from its centre, relative to half the side (1 = fits a circle).
    CGFloat reach = shape == 1 ? 1.23 : shape == 4 ? 1.17 : shape == 6 ? 1.12 : 1.0;
    CGFloat w = MIN(rect.size.width, rect.size.height), k = w * (1 - 1 / reach) / 2;
    return [self avatarPathForShape:shape inRect:CGRectInset(rect, k, k)];
}

+ (void)spinLayer:(CALayer *)l seconds:(double)secs on:(BOOL)on { [self spinLayer:l seconds:secs on:on base:nil]; }

// Every spinning shape (avatar mask, story ring, border, tab avatar) shows the same angle at the same
// moment: the turn is pinned to the screen's clock (cycles start at whole multiples of `secs`).
// 0.79 (owner: «форма аватара крутится вместе с кругом историй чуток асинхронно»): masks were
// converted with their OWN (detached) time space, but they run on the masked layer's clock — and
// TikTok's story-ring view shifts its layer time (pause / resume of its own ring animation), so the
// ring drifted against the avatar. Converted through the real clock now, and re-pinned whenever that
// clock has been shifted since (checked on every layout that touches the shape).
+ (void)spinLayer:(CALayer *)l seconds:(double)secs on:(BOOL)on base:(CALayer *)base {
    if (!l) return;
    CABasicAnimation *cur = (CABasicAnimation *)[l animationForKey:@"cld.spin"];
    if (!on || UIAccessibilityIsReduceMotionEnabled()) { if (cur) [l removeAnimationForKey:@"cld.spin"]; return; }
    if (secs <= 0.01) secs = 8.0;
    CALayer *clock = base ?: (l.superlayer ? l : nil);
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval local = clock ? [clock convertTime:now fromLayer:nil] : now;
    CFTimeInterval off = local - now;
    if (cur && fabs(cur.duration - secs) < 0.01 && fabs([[cur valueForKey:@"cld.off"] doubleValue] - off) < 0.004) return;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    a.fromValue = @0;
    a.toValue = @(2 * M_PI);
    a.duration = secs;
    a.repeatCount = HUGE_VALF;
    a.removedOnCompletion = NO;
    a.beginTime = local - fmod(now, secs);
    a.fillMode = kCAFillModeBackwards;
    CLDCapRate(a, secs >= 3 ? 60 : 120);   // a turn of a few seconds is smooth at 60 Hz
    [a setValue:@(off) forKey:@"cld.off"];
    [l addAnimation:a forKey:@"cld.spin"];
}

+ (UIBezierPath *)avatarPathForShape:(NSInteger)shape inRect:(CGRect)rect {
    CGFloat w = MIN(rect.size.width, rect.size.height);
    CGRect sq = CGRectMake(CGRectGetMidX(rect) - w / 2.0, CGRectGetMidY(rect) - w / 2.0, w, w);
    switch (shape) {
        case 2: { // cookie — lobe tips touch the edge so the picture keeps its full size
            const CGFloat amp = 0.07;
            CGFloat k = w * (1.0 - 1.0 / (1.0 + amp)) / 2.0;
            return [self sparkPathInRect:CGRectInset(sq, k, k) lobes:9 amplitude:amp];
        }
        case 0: return [UIBezierPath bezierPathWithOvalInRect:sq];
        case 3: return [self hexagonPathInRect:sq];
        case 4: return [UIBezierPath bezierPathWithRoundedRect:sq cornerRadius:w * 0.30];
        // 0.42 (owner: «новые формы аватара»).
        case 5: return [self lobedIn:sq lobes:6 amplitude:0.14 phase:0];             // flower
        case 6: return [self heartPathInRect:sq];                                   // heart
        case 7: return [self lobedIn:sq lobes:5 amplitude:0.20 phase:-M_PI_2];      // soft star
        case 8: return [self lobedIn:sq lobes:4 amplitude:0.17 phase:M_PI_4];       // clover
        case 9: return [self superellipseIn:sq power:1.45];                         // soft diamond
        case 1:
        default: return [self squirclePathInRect:sq];
    }
}

@end
