// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.30 (owner: «остальные превью меню эталона: телефон с ambient, кот, рамки»). The reference draws its settings as
// small live pictures; these are MeowTok's own, of MeowTok's switches. A picture eases to the new state of a switch in
// about 0.3 s (a time constant of 90 ms), at once with Reduce Motion.
#import "CLDPreviewArt.h"
#import "CLDTheme.h"
#import "CLDSettings.h"
#import "CLDShapes.h"
#import "CLDLoc.h"

UIImage *CLDAvatarFramePreview(NSInteger kind);

@interface CLDPhoneArt (Step)
- (void)step:(CADisplayLink *)l;
@end
static UIColor *CLDTikTokRed(void) { return [CLDTheme colorFromHex:0xFE2C55]; }

// The display link holds its target strongly: a weak hop in between, so a picture that left the menu goes away.
@interface CLDArtTicker : NSObject
@property (nonatomic, weak) id view;
@end
@implementation CLDArtTicker
- (void)tick:(CADisplayLink *)l {
    id v = self.view;
    if (!v) { [l invalidate]; return; }
    [(CLDPhoneArt *)v step:l];
}
@end

typedef struct { CGFloat now, want; } CLDEase;

static UIColor *CLDMix(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    t = MAX(0, MIN(1, t));
    return [[UIColor alloc] initWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:a1 + (a2 - a1) * t];
}

#pragma mark - the phone

@implementation CLDPhoneArt {
    CLDEase _ambient, _liked, _date, _info, _capsule;
    CADisplayLink *_link;
    CFTimeInterval _last;
    CGFloat u;
}

+ (instancetype)art {
    CLDPhoneArt *a = [[self alloc] initWithFrame:CGRectMake(0, 0, 300, 250)];
    [a readSettings:NO];
    return a;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = CLDL(@"Как выглядит лента");
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        for (NSString *name in @[CLDSettingsDidChangeNotification, CLDDesignDidChangeNotification, @"CLDNewYearDidChangeNotification", @"CLDAdaptiveDidChangeNotification"]) {
            [nc addObserver:self selector:@selector(changed:) name:name object:nil];
        }
        [nc addObserver:self selector:@selector(reduceMotionChanged:) name:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [_link invalidate];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) { [_link invalidate]; _link = nil; [self readSettings:NO]; }
}

- (void)changed:(__unused NSNotification *)n {
    dispatch_async(dispatch_get_main_queue(), ^{ [self readSettings:self.window != nil]; });
}

- (void)reduceMotionChanged:(__unused NSNotification *)n {
    if (!UIAccessibilityIsReduceMotionEnabled()) return;
    [_link invalidate];
    _link = nil;
    [self readSettings:NO];
}

- (void)readSettings:(BOOL)animate {
    CLDSettings *s = CLDSettings.shared;
    _ambient.want = [s boolForKey:@"video.ambient"];
    _liked.want = [s boolForKey:@"like.accent"];
    _date.want = [s boolForKey:@"feature.videoMeta"];
    _info.want = [s boolForKey:@"feature.descInfo"];
    _capsule.want = [s boolForKey:@"feature.m3TabBar"];
    CLDEase *all[] = { &_ambient, &_liked, &_date, &_info, &_capsule };
    BOOL moves = NO;
    for (int i = 0; i < 5; i++) if (fabs(all[i]->want - all[i]->now) > 0.001) moves = YES;
    if (!animate || UIAccessibilityIsReduceMotionEnabled()) {
        for (int i = 0; i < 5; i++) all[i]->now = all[i]->want;
        [self setNeedsDisplay];
        return;
    }
    if (!moves) { [self setNeedsDisplay]; return; }
    if (_link) return;
    CLDArtTicker *t = [CLDArtTicker new];
    t.view = self;
    _link = [CADisplayLink displayLinkWithTarget:t selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    _last = 0;
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)step:(CADisplayLink *)l {
    CFTimeInterval dt = _last > 0 ? l.timestamp - _last : 1.0 / 60;
    _last = l.timestamp;
    CGFloat k = 1 - exp(-MIN(dt, 0.1) / 0.09);
    CLDEase *all[] = { &_ambient, &_liked, &_date, &_info, &_capsule };
    BOOL moving = NO;
    for (int i = 0; i < 5; i++) {
        all[i]->now += (all[i]->want - all[i]->now) * k;
        if (fabs(all[i]->want - all[i]->now) < 0.003) all[i]->now = all[i]->want; else moving = YES;
    }
    [self setNeedsDisplay];
    if (!moving) { [_link invalidate]; _link = nil; }
}

#pragma mark drawing

- (void)words:(NSString *)s at:(CGPoint)p size:(CGFloat)size alpha:(CGFloat)a bold:(BOOL)bold align:(NSTextAlignment)align {
    if (a <= 0.01) return;
    NSDictionary *attr = @{ NSFontAttributeName: [UIFont systemFontOfSize:size weight:bold ? UIFontWeightSemibold : UIFontWeightRegular],
                            NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:a] };
    CGSize sz = [s sizeWithAttributes:attr];
    CGFloat x = align == NSTextAlignmentCenter ? p.x - sz.width / 2 : align == NSTextAlignmentRight ? p.x - sz.width : p.x;
    [s drawAtPoint:CGPointMake(x, p.y - sz.height / 2) withAttributes:attr];
}
- (CGFloat)widthOf:(NSString *)s size:(CGFloat)size bold:(BOOL)bold {
    return [s sizeWithAttributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:size weight:bold ? UIFontWeightSemibold : UIFontWeightRegular] }].width;
}

- (void)drawRect:(__unused CGRect)rect {
    CGContextRef c = UIGraphicsGetCurrentContext();
    CLDTheme *t = CLDTheme.shared;
    CGFloat H = self.bounds.size.height - 22, W = H * 0.49, L = (self.bounds.size.width - W) / 2, T = 11;

    // Soft ambient studio glow halo behind the phone mockup matching the active accent
    CGColorSpaceRef haloSp = CGColorSpaceCreateDeviceRGB();
    NSArray *haloColors = @[(id)[t.accentBright colorWithAlphaComponent:0.26].CGColor,
                            (id)[t.accentBright colorWithAlphaComponent:0.0].CGColor];
    CGGradientRef halo = CGGradientCreateWithColors(haloSp, (__bridge CFArrayRef)haloColors, NULL);
    CGPoint hc = CGPointMake(L + W / 2, T + H / 2);
    CGContextDrawRadialGradient(c, halo, hc, W * 0.15, hc, MAX(W, H) * 0.72, 0);
    CGGradientRelease(halo);
    CGColorSpaceRelease(haloSp);

    // Floating phone shadow + titanium bezel
    [[CLDTheme colorFromHex:0x2C2C30] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(L + W - 1, T + H * 0.2, 3.2, H * 0.1) cornerRadius:1] fill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(L + W - 1, T + H * 0.36, 3.2, H * 0.16) cornerRadius:1] fill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(L - 2.2, T + H * 0.24, 3.2, H * 0.08) cornerRadius:1] fill];
    UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(L, T, W, H) cornerRadius:W * 0.16];
    CGContextSaveGState(c);
    CGContextSetShadowWithColor(c, CGSizeMake(0, 8), 16, [UIColor colorWithWhite:0 alpha:0.42].CGColor);
    [[CLDTheme colorFromHex:0x1B1B1F] setFill];
    [body fill];
    CGContextRestoreGState(c);
    [[t.accentBright colorWithAlphaComponent:0.28] setStroke];
    body.lineWidth = 1.2;
    [body stroke];
    CGRect scr = CGRectInset(CGRectMake(L, T, W, H), 2.8, 2.8);
    CGFloat w = scr.size.width, h = scr.size.height;
    u = w / 100;
    CGContextSaveGState(c);
    [[UIBezierPath bezierPathWithRoundedRect:scr cornerRadius:W * 0.13] addClip];
    CGContextTranslateCTM(c, scr.origin.x, scr.origin.y);
    [UIColor.blackColor setFill];
    UIRectFill(CGRectMake(0, 0, w, h));
    [self video:c w:w h:h];
    [self top:w];
    [self rail:w h:h];
    [self caption:w h:h];
    [self nav:w h:h];
    [self status:w h:h];
    CGContextRestoreGState(c);
}

// A landscape video in the middle, black bars above and below; with Ambient the bars glow with the picture's colours.
- (void)video:(CGContextRef)c w:(CGFloat)w h:(CGFloat)h {
    UIColor *acc = CLDTheme.shared.accentBright;
    CGFloat vh = w * 9 / 16, vy = h * 0.44 - vh / 2;
    CGRect band = CGRectMake(0, vy, w, vh);
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    UIColor *warm = CLDMix(acc, UIColor.whiteColor, 0.2), *cool = [CLDTheme colorFromHex:0x25C9D6];
    CGFloat a = _ambient.now;
    if (a > 0.01) {
        CGContextSaveGState(c);
        UIBezierPath *bars = [UIBezierPath bezierPathWithRect:CGRectMake(0, 0, w, h)];
        [bars appendPath:[UIBezierPath bezierPathWithRect:band]];
        bars.usesEvenOddFillRule = YES;
        [bars addClip];
        NSArray *g1 = @[(id)[warm colorWithAlphaComponent:0.62 * a].CGColor, (id)[warm colorWithAlphaComponent:0].CGColor];
        NSArray *g2 = @[(id)[cool colorWithAlphaComponent:0.5 * a].CGColor, (id)[cool colorWithAlphaComponent:0].CGColor];
        CGGradientRef r1 = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)g1, NULL);
        CGGradientRef r2 = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)g2, NULL);
        CGContextDrawRadialGradient(c, r1, CGPointMake(w * 0.3, vy), 0, CGPointMake(w * 0.3, vy), w * 0.95, 0);
        CGContextDrawRadialGradient(c, r2, CGPointMake(w * 0.72, vy + vh), 0, CGPointMake(w * 0.72, vy + vh), w * 0.85, 0);
        CGGradientRelease(r1);
        CGGradientRelease(r2);
        // towards the screen's edges the glow fades into black
        NSArray *vig = @[(id)[UIColor colorWithWhite:0 alpha:0.75].CGColor, (id)[UIColor colorWithWhite:0 alpha:0].CGColor];
        CGGradientRef v = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)vig, NULL);
        CGContextDrawLinearGradient(c, v, CGPointMake(0, 0), CGPointMake(0, vy * 0.9), 0);
        CGContextDrawLinearGradient(c, v, CGPointMake(0, h), CGPointMake(0, vy + vh + (h - vy - vh) * 0.1), 0);
        CGGradientRelease(v);
        CGContextRestoreGState(c);
    }
    // the picture: a dark scene with two soft lights in it
    CGContextSaveGState(c);
    UIRectClip(band);
    NSArray *bg = @[(id)CLDMix([CLDTheme colorFromHex:0x1B1530], acc, 0.25).CGColor, (id)[CLDTheme colorFromHex:0x0B1418].CGColor];
    CGGradientRef lin = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)bg, NULL);
    CGContextDrawLinearGradient(c, lin, CGPointMake(0, vy), CGPointMake(0, vy + vh), 0);
    CGGradientRelease(lin);
    NSArray *l1 = @[(id)[warm colorWithAlphaComponent:0.45].CGColor, (id)[warm colorWithAlphaComponent:0].CGColor];
    NSArray *l2 = @[(id)[cool colorWithAlphaComponent:0.35].CGColor, (id)[cool colorWithAlphaComponent:0].CGColor];
    CGGradientRef q1 = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)l1, NULL);
    CGGradientRef q2 = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)l2, NULL);
    CGContextDrawRadialGradient(c, q1, CGPointMake(w * 0.3, vy + vh * 0.4), 0, CGPointMake(w * 0.3, vy + vh * 0.4), w * 0.5, 0);
    CGContextDrawRadialGradient(c, q2, CGPointMake(w * 0.74, vy + vh * 0.66), 0, CGPointMake(w * 0.74, vy + vh * 0.66), w * 0.42, 0);
    CGGradientRelease(q1);
    CGGradientRelease(q2);
    CGContextRestoreGState(c);
    CGColorSpaceRelease(sp);
}

- (void)top:(CGFloat)w {
    CGFloat y = 17 * u;
    UIBezierPath *live = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(5 * u, y - 4 * u, 12 * u, 8 * u) cornerRadius:2 * u];
    live.lineWidth = 1.1 * u;
    [[UIColor colorWithWhite:1 alpha:0.9] setStroke];
    [live stroke];
    [self words:@"LIVE" at:CGPointMake(11 * u, y) size:4.2 * u alpha:0.9 bold:YES align:NSTextAlignmentCenter];
    [self words:CLDL(@"Подписки") at:CGPointMake(40 * u, y) size:5.4 * u alpha:0.62 bold:NO align:NSTextAlignmentCenter];
    [self words:CLDL(@"Для вас") at:CGPointMake(66 * u, y) size:5.4 * u alpha:1 bold:YES align:NSTextAlignmentCenter];
    [UIColor.whiteColor setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(62 * u, y + 4.4 * u, 8 * u, 1 * u) cornerRadius:0.5 * u] fill];
    UIBezierPath *glass = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(85.8 * u, y - 3.7 * u, 6.4 * u, 6.4 * u)];
    [glass moveToPoint:CGPointMake(91.4 * u, y + 1.9 * u)];
    [glass addLineToPoint:CGPointMake(93.5 * u, y + 4 * u)];
    glass.lineWidth = 1.3 * u;
    [UIColor.whiteColor setStroke];
    [glass stroke];
}

- (UIBezierPath *)heartAt:(CGPoint)p r:(CGFloat)r {
    UIBezierPath *b = [UIBezierPath bezierPath];
    [b moveToPoint:CGPointMake(p.x, p.y + r)];
    [b addCurveToPoint:CGPointMake(p.x, p.y - r * 0.45) controlPoint1:CGPointMake(p.x - r * 1.9, p.y - r * 0.2) controlPoint2:CGPointMake(p.x - r * 0.7, p.y - r * 1.5)];
    [b addCurveToPoint:CGPointMake(p.x, p.y + r) controlPoint1:CGPointMake(p.x + r * 0.7, p.y - r * 1.5) controlPoint2:CGPointMake(p.x + r * 1.9, p.y - r * 0.2)];
    [b closePath];
    return b;
}
- (UIBezierPath *)bubbleAt:(CGPoint)p r:(CGFloat)r {
    UIBezierPath *b = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(p.x - r * 1.2, p.y - r, r * 2.4, r * 1.8)];
    UIBezierPath *tail = [UIBezierPath bezierPath];
    [tail moveToPoint:CGPointMake(p.x - r * 0.5, p.y + r * 0.5)];
    [tail addLineToPoint:CGPointMake(p.x - r * 0.9, p.y + r * 1.25)];
    [tail addLineToPoint:CGPointMake(p.x + r * 0.1, p.y + r * 0.7)];
    [tail closePath];
    [b appendPath:tail];
    return b;
}
- (UIBezierPath *)bookmarkAt:(CGPoint)p r:(CGFloat)r {
    UIBezierPath *b = [UIBezierPath bezierPath];
    [b moveToPoint:CGPointMake(p.x - r * 0.85, p.y - r)];
    [b addLineToPoint:CGPointMake(p.x + r * 0.85, p.y - r)];
    [b addLineToPoint:CGPointMake(p.x + r * 0.85, p.y + r)];
    [b addLineToPoint:CGPointMake(p.x, p.y + r * 0.45)];
    [b addLineToPoint:CGPointMake(p.x - r * 0.85, p.y + r)];
    [b closePath];
    return b;
}
- (UIBezierPath *)shareAt:(CGPoint)p r:(CGFloat)r {
    UIBezierPath *b = [UIBezierPath bezierPath];
    [b moveToPoint:CGPointMake(p.x + r, p.y - r * 0.1)];
    [b addLineToPoint:CGPointMake(p.x + r * 0.05, p.y - r)];
    [b addLineToPoint:CGPointMake(p.x + r * 0.05, p.y - r * 0.5)];
    [b addCurveToPoint:CGPointMake(p.x - r, p.y + r) controlPoint1:CGPointMake(p.x - r * 0.9, p.y - r * 0.4) controlPoint2:CGPointMake(p.x - r * 1.1, p.y + r * 0.4)];
    [b addCurveToPoint:CGPointMake(p.x + r * 0.05, p.y + r * 0.25) controlPoint1:CGPointMake(p.x - r * 0.6, p.y + r * 0.2) controlPoint2:CGPointMake(p.x - r * 0.2, p.y + r * 0.25)];
    [b addLineToPoint:CGPointMake(p.x + r * 0.05, p.y + r * 0.8)];
    [b closePath];
    return b;
}

- (void)rail:(CGFloat)w h:(CGFloat)h {
    CGFloat x = 91 * u, y = h * 0.5, step = 14.5 * u, r = 5.6 * u;
    CGRect av = CGRectMake(x - r, y - step - r, r * 2, r * 2);
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSaveGState(c);
    [[UIBezierPath bezierPathWithOvalInRect:av] addClip];
    if (self.avatar) {
        CGSize s = self.avatar.size;
        CGFloat k = MAX(av.size.width / MAX(1, s.width), av.size.height / MAX(1, s.height));
        [self.avatar drawInRect:CGRectMake(CGRectGetMidX(av) - s.width * k / 2, CGRectGetMidY(av) - s.height * k / 2, s.width * k, s.height * k)];
    } else {
        [[CLDTheme.shared.accentBright colorWithAlphaComponent:0.6] setFill];
        UIRectFill(av);
    }
    CGContextRestoreGState(c);
    UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:av];
    ring.lineWidth = 0.8 * u;
    [UIColor.whiteColor setStroke];
    [ring stroke];
    [CLDTheme.shared.accentBright setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 2.2 * u, y - step + r - 2.2 * u, 4.4 * u, 4.4 * u)] fill];

    // the liked heart: TikTok's red, or the accent with «Лайк в цвет акцента»
    NSArray<NSString *> *counts = @[@"12K", @"345", @"1K", @"89"];
    UIColor *red = CLDTikTokRed();
    for (int i = 0; i < 4; i++) {
        CGPoint p = CGPointMake(x, y + i * step);
        CGFloat rr = 3.6 * u;
        UIBezierPath *icon = i == 0 ? [self heartAt:p r:rr] : i == 1 ? [self bubbleAt:p r:rr] : i == 2 ? [self bookmarkAt:p r:rr] : [self shareAt:p r:rr];
        [(i == 0 ? CLDMix(red, CLDTheme.shared.accentBright, _liked.now) : UIColor.whiteColor) setFill];
        [icon fill];
        [self words:counts[i] at:CGPointMake(x, p.y + rr + 3.2 * u) size:3.6 * u alpha:1 bold:YES align:NSTextAlignmentCenter];
    }
    // the turning record
    CGFloat ry = h * 0.83;
    [[UIColor colorWithWhite:0.16 alpha:1] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 4.8 * u, ry - 4.8 * u, 9.6 * u, 9.6 * u)] fill];
    [[UIColor colorWithWhite:0.78 alpha:1] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 1.8 * u, ry - 1.8 * u, 3.6 * u, 3.6 * u)] fill];
}

// The author's name, with «Дата и регион» its date and flag after it; with «Описание по ⓘ» the description lines give
// way to an ⓘ.
- (void)caption:(CGFloat)w h:(CGFloat)h {
    CGFloat y = h * 0.735;
    NSString *nick = @"@m3owmeres";
    CGFloat nw = [self widthOf:nick size:5 * u bold:YES];
    [self words:nick at:CGPointMake(5 * u, y) size:5 * u alpha:1 bold:YES align:NSTextAlignmentLeft];
    CGFloat after = 5 * u + nw;
    if (_date.now > 0.01) {
        NSString *d = [@" · " stringByAppendingString:CLDL(@"21 час")];
        [self words:d at:CGPointMake(after, y) size:4.2 * u alpha:0.8 * _date.now bold:NO align:NSTextAlignmentLeft];
        after += [self widthOf:d size:4.2 * u bold:NO] * _date.now;
    }
    if (_info.now > 0.01) {
        CGFloat a = _info.now, cx = after + 4.4 * u, rr = 2.4 * u;
        UIBezierPath *o = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - rr, y - rr, rr * 2, rr * 2)];
        o.lineWidth = 0.6 * u;
        [[UIColor colorWithWhite:1 alpha:0.9 * a] setStroke];
        [o stroke];
        [self words:@"i" at:CGPointMake(cx, y) size:3.4 * u alpha:0.9 * a bold:YES align:NSTextAlignmentCenter];
    }
    CGFloat lines = 1 - _info.now, lh = 2.2 * u;
    if (lines > 0.01) {
        [[UIColor colorWithWhite:1 alpha:0.82 * lines] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(5 * u, y + 4 * u, 62 * u, lh) cornerRadius:lh / 2] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(5 * u, y + 8 * u, 46 * u, lh) cornerRadius:lh / 2] fill];
    }
    [self words:@"♫  MeowTok · original sound" at:CGPointMake(5 * u, y + 13.6 * u) size:3.6 * u alpha:0.9 bold:NO align:NSTextAlignmentLeft];
}

// TikTok's bar along the bottom edge, or the new tab bar: a floating capsule.
- (void)nav:(CGFloat)w h:(CGFloat)h {
    CGFloat c = _capsule.now;
    CGFloat top = h - 16 * u - 2.5 * u * c;
    CGRect bar = CGRectMake(7 * u * c, top, w - 14 * u * c, h - 3 * u * c - top);
    [CLDMix(UIColor.blackColor, [UIColor colorWithRed:0.11 green:0.11 blue:0.125 alpha:0.78], c) setFill];
    [[UIBezierPath bezierPathWithRoundedRect:bar cornerRadius:6.5 * u * c] fill];
    if (c > 0.01) {
        UIBezierPath *edge = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(bar, 0.25 * u, 0.25 * u) cornerRadius:6.5 * u * c];
        edge.lineWidth = 0.5 * u;
        [[UIColor colorWithWhite:1 alpha:0.16 * c] setStroke];
        [edge stroke];
    }
    // Live seek bar above nav (shows wavy seek bar & YouTube SponsorBlock green segment marker!)
    CGFloat sy = top - 3.6 * u;
    [[UIColor colorWithWhite:1 alpha:0.22] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(5 * u, sy, w - 10 * u, 1.3 * u) cornerRadius:0.65 * u] fill];
    [CLDTheme.shared.accentBright setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(5 * u, sy, (w - 10 * u) * 0.42, 1.3 * u) cornerRadius:0.65 * u] fill];
    if ([CLDSettings.shared boolForKey:@"sponsor.skip"]) {
        [[UIColor colorWithRed:0.0 green:0.83 blue:0.0 alpha:0.95] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(5 * u + (w - 10 * u) * 0.56, sy - 0.3 * u, (w - 10 * u) * 0.22, 1.9 * u) cornerRadius:0.95 * u] fill];
    }

    CGFloat y = top + 6 * u;
    UIColor *acc = CLDTheme.shared.accentBright;
    for (int i = 0; i < 5; i++) {
        CGFloat x = bar.origin.x + bar.size.width * (0.1 + 0.2 * i);
        if (i == 2) {
            // TikTok's «+»: cyan and red edges; on the capsule the edges take the accent
            [CLDMix([CLDTheme colorFromHex:0x25F4EE], acc, c) setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x - 6.3 * u, y - 3.6 * u, 11 * u, 7.2 * u) cornerRadius:1.6 * u + 1.2 * u * c] fill];
            [CLDMix(CLDTikTokRed(), acc, c) setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x - 4.7 * u, y - 3.6 * u, 11 * u, 7.2 * u) cornerRadius:1.6 * u + 1.2 * u * c] fill];
            [UIColor.whiteColor setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x - 5.5 * u, y - 3.6 * u, 11 * u, 7.2 * u) cornerRadius:1.6 * u + 1.2 * u * c] fill];
            [UIColor.blackColor setFill];
            UIRectFill(CGRectMake(x - 2.4 * u, y - 0.45 * u, 4.8 * u, 0.9 * u));
            UIRectFill(CGRectMake(x - 0.45 * u, y - 2.4 * u, 0.9 * u, 4.8 * u));
        } else {
            [[UIColor colorWithWhite:1 alpha:i == 0 ? 1 : 0.66] setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 2.3 * u, y - 2.3 * u, 4.6 * u, 4.6 * u)] fill];
        }
    }
}

// The phone's own: the time, the island, signal and battery, the home indicator.
- (void)status:(CGFloat)w h:(CGFloat)h {
    [self words:@"12:00" at:CGPointMake(8 * u, 5.2 * u) size:4 * u alpha:1 bold:YES align:NSTextAlignmentLeft];
    [UIColor.blackColor setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(w / 2 - 13 * u, 2.2 * u, 26 * u, 6.4 * u) cornerRadius:3.2 * u] fill];
    [UIColor.whiteColor setFill];
    for (int i = 0; i < 4; i++) {
        CGFloat bx = w - 22 * u + i * 1.6 * u, bh = (1.2 + i * 0.9) * u;
        UIRectFill(CGRectMake(bx, 6.4 * u - bh, 1 * u, bh));
    }
    UIBezierPath *bat = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(w - 14 * u, 3.6 * u, 6.5 * u, 3 * u) cornerRadius:0.8 * u];
    bat.lineWidth = 0.5 * u;
    [UIColor.whiteColor setStroke];
    [bat stroke];
    UIRectFill(CGRectMake(w - 13.3 * u, 4.3 * u, 3.8 * u, 1.6 * u));
    UIRectFill(CGRectMake(w - 7.3 * u, 4.6 * u, 0.6 * u, 1 * u));
    [[UIColor colorWithWhite:1 alpha:0.8] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(w / 2 - 15 * u, h - 2.6 * u, 30 * u, 1 * u) cornerRadius:0.5 * u] fill];
}
@end

#pragma mark - the avatar

@implementation CLDAvatarArt {
    CALayer *_pic, *_glow;
    CAShapeLayer *_mask;
    CGSize _lastSize;
    NSInteger _lastShape;
    BOOL _lastSpin;
    BOOL _lastFramed;
}

+ (instancetype)art {
    CLDAvatarArt *a = [[self alloc] initWithFrame:CGRectMake(0, 0, 300, 150)];
    return a;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _lastShape = -1;
        self.backgroundColor = UIColor.clearColor;
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = CLDL(@"Как выглядит аватарка");
        _glow = [CALayer layer];
        _glow.contentsGravity = kCAGravityResizeAspect;
        _pic = [CALayer layer];
        _pic.contentsGravity = kCAGravityResizeAspectFill;
        _pic.masksToBounds = YES;
        _mask = [CAShapeLayer layer];
        _pic.mask = _mask;
        [self.layer addSublayer:_glow];
        [self.layer addSublayer:_pic];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:CLDSettingsDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)changed:(__unused NSNotification *)n { dispatch_async(dispatch_get_main_queue(), ^{ _lastShape = -1; [self setNeedsLayout]; }); }
- (void)setPicture:(UIImage *)picture { _picture = picture; [self setNeedsLayout]; }
- (void)setFramed:(BOOL)framed { _framed = framed; _lastFramed = !framed; [self setNeedsLayout]; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) [CLDShapes spinLayer:_mask seconds:0 on:NO base:_pic];
    else [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CLDSettings *s = CLDSettings.shared;
    NSInteger shape = [s boolForKey:@"feature.avatarShape"] ? [s integerForKey:@"avatar.shape"] : 0;
    BOOL spin = shape != 0 && [s boolForKey:@"feature.avatarShape"] && [s boolForKey:@"avatar.spin"];
    double secs = [[s objectForKey:@"avatar.spinSpeed"] doubleValue];
    if (!(secs >= 1 && secs <= 30)) secs = 8;
    CGFloat d = MIN(96, self.bounds.size.height - 24);
    CGRect a = CGRectMake((self.bounds.size.width - d) / 2, (self.bounds.size.height - d) / 2, d, d);
    BOOL pathDirty = !CGSizeEqualToSize(_lastSize, self.bounds.size) || _lastShape != shape || _lastSpin != spin;
    BOOL frameDirty = _lastFramed != self.framed || _lastShape != shape;
    _lastSize = self.bounds.size;
    _lastShape = shape;
    _lastSpin = spin;
    _lastFramed = self.framed;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _pic.frame = a;
    _pic.contents = (__bridge id)(self.picture.CGImage);
    _pic.backgroundColor = self.picture ? nil : [CLDTheme.shared.accentBright colorWithAlphaComponent:0.5].CGColor;
    if (pathDirty) {
        _mask.frame = _pic.bounds;
        CGRect in = _pic.bounds;
        _mask.path = (spin ? [CLDShapes spinPathForShape:shape inRect:in] : [CLDShapes avatarPathForShape:shape inRect:in]).CGPath;
    }
    // the frame picture is twice the avatar's side, its circle = the avatar
    _glow.frame = CGRectInset(a, -d / 2, -d / 2);
    if (frameDirty) _glow.contents = self.framed ? (__bridge id)CLDAvatarFramePreview(200).CGImage : nil;
    [CATransaction commit];
    [CLDShapes spinLayer:_mask seconds:secs on:(spin && self.window != nil) base:_pic];
}
@end
