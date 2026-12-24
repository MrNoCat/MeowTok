// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDSectionArt.h"
#import "CLDTheme.h"
#import "CLDSettings.h"

// Every picture is drawn in a 48×48 box: `soft` is the accent laid thin over the card, `ink` the accent itself,
// `line` the theme's muted text colour for small details.
typedef struct { UIColor *soft, *ink, *line; } CLDArtInk;

static UIBezierPath *R(CGFloat x, CGFloat y, CGFloat w, CGFloat h, CGFloat r) {
    return [UIBezierPath bezierPathWithRoundedRect:CGRectMake(x, y, w, h) cornerRadius:r];
}
static UIBezierPath *O(CGFloat cx, CGFloat cy, CGFloat r) {
    return [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - r, cy - r, 2 * r, 2 * r)];
}
static void Fill(UIBezierPath *p, UIColor *c) { [c setFill]; [p fill]; }
static void Stroke(UIBezierPath *p, UIColor *c, CGFloat w) {
    [c setStroke]; p.lineWidth = w; p.lineCapStyle = kCGLineCapRound; p.lineJoinStyle = kCGLineJoinRound; [p stroke];
}
static UIBezierPath *Heart(CGFloat cx, CGFloat cy, CGFloat s) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(cx, cy + s * 0.9)];
    [p addCurveToPoint:CGPointMake(cx - s, cy - s * 0.15) controlPoint1:CGPointMake(cx - s * 0.55, cy + s * 0.5) controlPoint2:CGPointMake(cx - s, cy + s * 0.25)];
    [p addCurveToPoint:CGPointMake(cx, cy - s * 0.45) controlPoint1:CGPointMake(cx - s, cy - s * 0.85) controlPoint2:CGPointMake(cx - s * 0.2, cy - s * 0.95)];
    [p addCurveToPoint:CGPointMake(cx + s, cy - s * 0.15) controlPoint1:CGPointMake(cx + s * 0.2, cy - s * 0.95) controlPoint2:CGPointMake(cx + s, cy - s * 0.85)];
    [p addCurveToPoint:CGPointMake(cx, cy + s * 0.9) controlPoint1:CGPointMake(cx + s, cy + s * 0.25) controlPoint2:CGPointMake(cx + s * 0.55, cy + s * 0.5)];
    [p closePath];
    return p;
}
static UIBezierPath *Shield(CGFloat x, CGFloat y, CGFloat w, CGFloat h) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(x + w / 2, y)];
    [p addCurveToPoint:CGPointMake(x + w, y + h * 0.16) controlPoint1:CGPointMake(x + w * 0.68, y + h * 0.1) controlPoint2:CGPointMake(x + w * 0.86, y + h * 0.14)];
    [p addCurveToPoint:CGPointMake(x + w / 2, y + h) controlPoint1:CGPointMake(x + w, y + h * 0.62) controlPoint2:CGPointMake(x + w * 0.78, y + h * 0.86)];
    [p addCurveToPoint:CGPointMake(x, y + h * 0.16) controlPoint1:CGPointMake(x + w * 0.22, y + h * 0.86) controlPoint2:CGPointMake(x, y + h * 0.62)];
    [p addCurveToPoint:CGPointMake(x + w / 2, y) controlPoint1:CGPointMake(x + w * 0.14, y + h * 0.14) controlPoint2:CGPointMake(x + w * 0.32, y + h * 0.1)];
    [p closePath];
    return p;
}

static void CLDDrawArt(NSString *k, CLDArtInk c) {
    if ([k isEqualToString:@"Оформление"]) {            // a palette with three paints
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(24, 6)];
        [p addCurveToPoint:CGPointMake(42, 24) controlPoint1:CGPointMake(34, 6) controlPoint2:CGPointMake(42, 13)];
        [p addCurveToPoint:CGPointMake(33, 31) controlPoint1:CGPointMake(42, 30) controlPoint2:CGPointMake(37, 31)];
        [p addCurveToPoint:CGPointMake(28, 37) controlPoint1:CGPointMake(29, 31) controlPoint2:CGPointMake(26, 33)];
        [p addCurveToPoint:CGPointMake(24, 42) controlPoint1:CGPointMake(30, 41) controlPoint2:CGPointMake(28, 42)];
        [p addCurveToPoint:CGPointMake(6, 24) controlPoint1:CGPointMake(14, 42) controlPoint2:CGPointMake(6, 34)];
        [p addCurveToPoint:CGPointMake(24, 6) controlPoint1:CGPointMake(6, 14) controlPoint2:CGPointMake(14, 6)];
        Fill(p, c.soft);
        Fill(O(16, 18, 3.6), c.ink);
        Fill(O(25, 14, 3.6), c.line);
        Fill(O(33, 19, 3.6), c.ink);
        Fill(O(15, 29, 3.6), c.line);
    } else if ([k isEqualToString:@"Профиль"]) {         // a card: the avatar and two lines
        Fill(R(6, 9, 36, 30, 9), c.soft);
        Fill(O(17, 21, 5.5), c.ink);
        Stroke([UIBezierPath bezierPathWithArcCenter:CGPointMake(17, 35.5) radius:8 startAngle:M_PI * 1.12 endAngle:M_PI * 1.88 clockwise:YES], c.ink, 3);
        UIBezierPath *l = [UIBezierPath bezierPath];
        [l moveToPoint:CGPointMake(27, 19)]; [l addLineToPoint:CGPointMake(36, 19)];
        [l moveToPoint:CGPointMake(27, 27)]; [l addLineToPoint:CGPointMake(33, 27)];
        Stroke(l, c.line, 3);
    } else if ([k isEqualToString:@"Лента и видео"]) {   // a tall screen with a play mark
        Fill(R(12, 4, 24, 40, 7), c.soft);
        UIBezierPath *t = [UIBezierPath bezierPath];
        [t moveToPoint:CGPointMake(20.5, 17)]; [t addLineToPoint:CGPointMake(31, 24)]; [t addLineToPoint:CGPointMake(20.5, 31)]; [t closePath];
        Fill(t, c.ink);
        Stroke([UIBezierPath bezierPathWithRoundedRect:CGRectMake(18, 38, 12, 0.01) cornerRadius:0], c.line, 2.4);
    } else if ([k isEqualToString:@"Чаты"]) {            // two bubbles
        UIBezierPath *a = R(5, 8, 26, 19, 9.5);
        UIBezierPath *ta = [UIBezierPath bezierPath];
        [ta moveToPoint:CGPointMake(10, 24)]; [ta addLineToPoint:CGPointMake(8, 32)]; [ta addLineToPoint:CGPointMake(17, 26)]; [ta closePath];
        [a appendPath:ta];
        Fill(a, c.soft);
        UIBezierPath *b = R(18, 22, 25, 17, 8.5);
        UIBezierPath *tb = [UIBezierPath bezierPath];
        [tb moveToPoint:CGPointMake(38, 36)]; [tb addLineToPoint:CGPointMake(41, 43)]; [tb addLineToPoint:CGPointMake(32, 38)]; [tb closePath];
        [b appendPath:tb];
        Fill(b, c.ink);
        Fill(O(25, 30.5, 1.9), c.soft); Fill(O(30.5, 30.5, 1.9), c.soft); Fill(O(36, 30.5, 1.9), c.soft);
    } else if ([k isEqualToString:@"Огонёк"]) {          // a flame, a smaller one inside
        UIBezierPath *f = [UIBezierPath bezierPath];
        [f moveToPoint:CGPointMake(24, 4)];
        [f addCurveToPoint:CGPointMake(38, 29) controlPoint1:CGPointMake(30, 12) controlPoint2:CGPointMake(38, 18)];
        [f addCurveToPoint:CGPointMake(24, 44) controlPoint1:CGPointMake(38, 38) controlPoint2:CGPointMake(32, 44)];
        [f addCurveToPoint:CGPointMake(10, 29) controlPoint1:CGPointMake(16, 44) controlPoint2:CGPointMake(10, 38)];
        [f addCurveToPoint:CGPointMake(17, 15) controlPoint1:CGPointMake(10, 22) controlPoint2:CGPointMake(14, 18)];
        [f addCurveToPoint:CGPointMake(24, 4) controlPoint1:CGPointMake(18, 20) controlPoint2:CGPointMake(22, 12)];
        [f closePath];
        Fill(f, c.soft);
        UIBezierPath *in = [UIBezierPath bezierPath];
        [in moveToPoint:CGPointMake(24, 24)];
        [in addCurveToPoint:CGPointMake(31, 35) controlPoint1:CGPointMake(28, 28) controlPoint2:CGPointMake(31, 31)];
        [in addCurveToPoint:CGPointMake(24, 41) controlPoint1:CGPointMake(31, 39) controlPoint2:CGPointMake(28, 41)];
        [in addCurveToPoint:CGPointMake(17, 35) controlPoint1:CGPointMake(20, 41) controlPoint2:CGPointMake(17, 39)];
        [in addCurveToPoint:CGPointMake(24, 24) controlPoint1:CGPointMake(17, 30) controlPoint2:CGPointMake(21, 28)];
        [in closePath];
        Fill(in, c.ink);
    } else if ([k isEqualToString:@"Приватность"]) {     // a shield with a keyhole
        Fill(Shield(9, 5, 30, 38), c.soft);
        Fill(O(24, 20, 4.5), c.ink);
        UIBezierPath *s = [UIBezierPath bezierPath];
        [s moveToPoint:CGPointMake(22, 22)]; [s addLineToPoint:CGPointMake(20.5, 32)]; [s addLineToPoint:CGPointMake(27.5, 32)]; [s addLineToPoint:CGPointMake(26, 22)]; [s closePath];
        Fill(s, c.ink);
    } else if ([k isEqualToString:@"Мои бейджи"]) {      // a medal on two ribbons
        UIBezierPath *rb = [UIBezierPath bezierPath];
        [rb moveToPoint:CGPointMake(15, 4)]; [rb addLineToPoint:CGPointMake(22, 4)]; [rb addLineToPoint:CGPointMake(27, 18)]; [rb addLineToPoint:CGPointMake(20, 19)]; [rb closePath];
        [rb moveToPoint:CGPointMake(33, 4)]; [rb addLineToPoint:CGPointMake(26, 4)]; [rb addLineToPoint:CGPointMake(21, 18)]; [rb addLineToPoint:CGPointMake(28, 19)]; [rb closePath];
        Fill(rb, c.ink);
        Fill(O(24, 30, 12), c.soft);
        Fill(O(24, 30, 6), c.ink);
    } else if ([k isEqualToString:@"Смифно"] || [k isEqualToString:@"Приколы"]) {          // a face laughing with its eyes shut
        Fill(O(24, 24, 18), c.soft);
        UIBezierPath *e = [UIBezierPath bezierPath];
        [e moveToPoint:CGPointMake(14, 21)]; [e addQuadCurveToPoint:CGPointMake(21, 21) controlPoint:CGPointMake(17.5, 16)];
        [e moveToPoint:CGPointMake(27, 21)]; [e addQuadCurveToPoint:CGPointMake(34, 21) controlPoint:CGPointMake(30.5, 16)];
        Stroke(e, c.ink, 3);
        UIBezierPath *m = [UIBezierPath bezierPath];
        [m moveToPoint:CGPointMake(15, 27)]; [m addQuadCurveToPoint:CGPointMake(33, 27) controlPoint:CGPointMake(24, 40)]; [m closePath];
        Fill(m, c.ink);
    } else if ([k isEqualToString:@"Пожертвования"]) {   // a heart over a coin
        Fill(O(32, 32, 10), c.soft);
        Stroke(O(32, 32, 5), c.line, 2.2);
        Fill(Heart(19, 20, 13), c.ink);
    } else if ([k isEqualToString:@"Настройки мода"]) {  // a sheet with arrows in and out
        Fill(R(8, 5, 25, 33, 6), c.soft);
        UIBezierPath *l = [UIBezierPath bezierPath];
        [l moveToPoint:CGPointMake(14, 15)]; [l addLineToPoint:CGPointMake(26, 15)];
        [l moveToPoint:CGPointMake(14, 22)]; [l addLineToPoint:CGPointMake(22, 22)];
        Stroke(l, c.line, 2.8);
        UIBezierPath *a = [UIBezierPath bezierPath];
        [a moveToPoint:CGPointMake(36, 25)]; [a addLineToPoint:CGPointMake(36, 43)];
        [a moveToPoint:CGPointMake(30.5, 37.5)]; [a addLineToPoint:CGPointMake(36, 43)]; [a addLineToPoint:CGPointMake(41.5, 37.5)];
        Stroke(a, c.ink, 3.4);
    } else if ([k isEqualToString:@"Админ-панель"]) {    // a person with a medal beside them
        Fill(O(19, 16, 7.5), c.soft);
        Fill([UIBezierPath bezierPathWithRoundedRect:CGRectMake(5, 27, 28, 16) byRoundingCorners:UIRectCornerTopLeft | UIRectCornerTopRight cornerRadii:CGSizeMake(13, 13)], c.soft);
        Stroke(O(35, 31, 6.5), c.ink, 3.2);
    } else if ([k isEqualToString:@"Разделы"]) {         // three rows
        for (int i = 0; i < 3; i++) {
            Fill(O(11, 13 + i * 11, 3.5), i == 0 ? c.ink : c.soft);
            Fill(R(18, 10 + i * 11, 24, 6.5, 3.25), c.soft);
        }
    } else {                                             // anything else: four tiles
        Fill(R(7, 7, 15, 15, 5), c.ink);
        Fill(R(26, 7, 15, 15, 5), c.soft);
        Fill(R(7, 26, 15, 15, 5), c.soft);
        Fill(R(26, 26, 15, 15, 5), c.soft);
    }
}

@implementation CLDSectionArtView {
    NSString *_key;
}
- (instancetype)initWithSection:(NSString *)key {
    if ((self = [super initWithFrame:CGRectZero])) {
        _key = [key copy];
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        for (NSString *n in @[CLDSettingsDidChangeNotification, CLDDesignDidChangeNotification, @"CLDAdaptiveDidChangeNotification", @"CLDNewYearDidChangeNotification"])
            [nc addObserver:self selector:@selector(themeChanged) name:n object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)themeChanged {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self themeChanged]; }); return; }
    if (self.window) [self setNeedsDisplay];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self setNeedsDisplay];
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self setNeedsDisplay];
}
- (void)drawRect:(CGRect)rect {
    CGFloat s = MIN(self.bounds.size.width, self.bounds.size.height) / 48.0;
    if (s <= 0.01) return;
    CLDTheme *t = CLDTheme.shared;
    UITraitCollection *tc = self.traitCollection;
    UIColor *ink = [t.accentBright resolvedColorWithTraitCollection:tc];
    UIColor *muted = [t.textMuted resolvedColorWithTraitCollection:tc];
    BOOL dark = !t.nothingLight;
    CLDArtInk c = { [ink colorWithAlphaComponent:dark ? 0.30 : 0.22], ink, [muted colorWithAlphaComponent:0.9] };
    CGContextRef cx = UIGraphicsGetCurrentContext();
    CGContextSaveGState(cx);
    CGContextTranslateCTM(cx, (self.bounds.size.width - 48 * s) / 2, (self.bounds.size.height - 48 * s) / 2);
    CGContextScaleCTM(cx, s, s);
    @try { CLDDrawArt(_key, c); } @catch (__unused NSException *e) {}
    CGContextRestoreGState(cx);
}
@end
