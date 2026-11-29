// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// Deleted text turns to dust (2.1.9, owner, video 3: «анимация удаления текста должна быть такая же как на 3 видео»):
// the removed letters, drawn once into a small image, become specks of their own colour (a few take a red / green /
// blue tint, as in the video) that drift off to the right and up and fade, the left ones first, like a sweep.
// At most 320 specks, each a plain layer with one group animation (all of it runs in the render server); the image is
// read once on the CPU (a few thousand pixels).
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

void CLDDustBurst(UIView *host, UIView *ghost, double speed) {
    if (!host || !ghost || ghost.bounds.size.width < 1 || ghost.bounds.size.height < 1) return;
    CGSize sz = ghost.bounds.size;
    const CGFloat scale = 2.0;               // the specks are coarser than a pixel anyway
    size_t pw = (size_t)ceil(sz.width * scale), ph = (size_t)ceil(sz.height * scale);
    if (pw * ph > 900 * 220) return;         // a whole page of text: no dust (too big to look good)
    uint8_t *px = calloc(pw * ph, 4);
    if (!px) return;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, pw, ph, 8, pw * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) { free(px); return; }
    CGContextTranslateCTM(ctx, 0, ph);
    CGContextScaleCTM(ctx, scale, -scale);
    UIGraphicsPushContext(ctx);
    [ghost.layer renderInContext:ctx];
    UIGraphicsPopContext();

    const CGFloat cell = 1.7;                // points per speck
    size_t step = (size_t)MAX(1.0, round(cell * scale));
    typedef struct { CGFloat x, y; uint8_t r, g, b, a; } Speck;
    size_t cap = (pw / step + 1) * (ph / step + 1);
    Speck *sp = malloc(cap * sizeof(Speck));
    size_t n = 0;
    for (size_t y = step / 2; y < ph && sp; y += step)
        for (size_t x = step / 2; x < pw; x += step) {
            uint8_t *p = px + (y * pw + x) * 4;
            if (p[3] < 90) continue;
            CGFloat a = p[3] / 255.0;
            sp[n++] = (Speck){ x / scale, y / scale, (uint8_t)MIN(255, p[0] / a), (uint8_t)MIN(255, p[1] / a), (uint8_t)MIN(255, p[2] / a), p[3] };
        }
    CGContextRelease(ctx);
    free(px);
    if (!sp || !n) { free(sp); return; }

    CGRect frame = [ghost.superview convertRect:ghost.frame toView:host];
    CALayer *box = [CALayer layer];
    box.frame = frame;
    box.masksToBounds = NO;
    [host.layer addSublayer:box];
    const size_t maxSpecks = 320;
    double keep = n > maxSpecks ? (double)maxSpecks / n : 1.0;
    double dur = 0.72 / MAX(0.25, speed), sweep = MIN(0.32, 0.05 + sz.width / 900.0) / MAX(0.25, speed);
    CFTimeInterval t0 = [box convertTime:CACurrentMediaTime() fromLayer:nil];
    static const CGFloat tints[3][3] = { {1.0, 0.28, 0.32}, {0.35, 1.0, 0.55}, {0.35, 0.6, 1.0} };
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    double longest = 0;
    for (size_t i = 0; i < n; i++) {
        if (keep < 1.0 && arc4random_uniform(10000) / 10000.0 > keep) continue;
        Speck s = sp[i];
        CGFloat r = s.r / 255.0, g = s.g / 255.0, b = s.b / 255.0;
        uint32_t roll = arc4random_uniform(100);
        if (roll < 26) { const CGFloat *t = tints[roll % 3]; r = t[0]; g = t[1]; b = t[2]; }
        CALayer *d = [CALayer layer];
        CGFloat side = cell * (0.7 + arc4random_uniform(50) / 100.0);
        d.bounds = CGRectMake(0, 0, side, side);
        d.cornerRadius = side / 2;
        d.position = CGPointMake(s.x, s.y);
        d.backgroundColor = [UIColor colorWithRed:r green:g blue:b alpha:1].CGColor;
        d.opacity = 0;
        double u = s.x / MAX(1.0, sz.width);
        double begin = u * sweep + arc4random_uniform(60) / 1000.0;
        double life = dur * (0.65 + arc4random_uniform(45) / 100.0);
        CGFloat dx = 10 + arc4random_uniform(34) + u * 10, dy = -14.0 + arc4random_uniform(22);
        CABasicAnimation *move = [CABasicAnimation animationWithKeyPath:@"position"];
        move.fromValue = [NSValue valueWithCGPoint:d.position];
        move.toValue = [NSValue valueWithCGPoint:CGPointMake(s.x + dx, s.y + dy)];
        move.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.6 :0.35 :1.0];
        CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        fade.values = @[@1, @0.9, @0];
        fade.keyTimes = @[@0, @0.35, @1];
        CABasicAnimation *shrink = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        shrink.fromValue = @1;
        shrink.toValue = @0.35;
        CAAnimationGroup *grp = [CAAnimationGroup animation];
        grp.animations = @[move, fade, shrink];
        grp.beginTime = t0 + begin;
        grp.duration = life;
        grp.fillMode = kCAFillModeBoth;
        grp.removedOnCompletion = NO;
        [d addAnimation:grp forKey:@"cld.dust"];
        [box addSublayer:d];
        longest = MAX(longest, begin + life);
    }
    [CATransaction commit];
    free(sp);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((longest + 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [box removeFromSuperlayer];
    });
}
