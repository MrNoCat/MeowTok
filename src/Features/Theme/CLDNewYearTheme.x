// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// Detailed New Year UI theme engine for MeowTok (configurable inside «Оформление»).
#import "CLDNewYearTheme.h"
#import "CLDTheme.h"
#import "CLDSettings.h"
#import "CLDLoc.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

NSString * const CLDNewYearDidChangeNotification = @"CLDNewYearDidChangeNotification";
BOOL CLDModDisabled(void);

#pragma mark - Settings & Palettes

BOOL CLDNewYearEnabled(void) {
    if (CLDModDisabled()) return NO;
    CLDSettings *s = CLDSettings.shared;
    return [s integerForKey:@"design.style"] == CLDDesignNewYear || [s boolForKey:@"theme.newYear"];
}

NSInteger CLDNewYearPaletteIndex(void) {
    NSInteger p = [CLDSettings.shared integerForKey:@"newYear.palette"];
    return (p >= 0 && p <= 2) ? p : 0;
}

BOOL CLDNewYearSnowEnabled(void) {
    id v = [CLDSettings.shared objectForKey:@"newYear.snow"];
    return v ? [CLDSettings.shared boolForKey:@"newYear.snow"] : YES;
}

NSInteger CLDNewYearSnowDensity(void) {
    id v = [CLDSettings.shared objectForKey:@"newYear.snowDensity"];
    if (!v) return 1;
    NSInteger d = [CLDSettings.shared integerForKey:@"newYear.snowDensity"];
    return (d >= 0 && d <= 2) ? d : 1;
}

BOOL CLDNewYearGarlandEnabled(void) {
    id v = [CLDSettings.shared objectForKey:@"newYear.garland"];
    return v ? [CLDSettings.shared boolForKey:@"newYear.garland"] : YES;
}

BOOL CLDNewYearFrostEnabled(void) {
    id v = [CLDSettings.shared objectForKey:@"newYear.frost"];
    return v ? [CLDSettings.shared boolForKey:@"newYear.frost"] : YES;
}

BOOL CLDNewYearFXEnabled(void) {
    id v = [CLDSettings.shared objectForKey:@"newYear.fx"];
    return v ? [CLDSettings.shared boolForKey:@"newYear.fx"] : YES;
}

CLDNewYearPalette CLDNewYearCurrentPalette(void) {
    switch (CLDNewYearPaletteIndex()) {
        case 1:
            // «Морозная сказка» — polar midnight blue, crystal ice cyan, northern aurora mint
            return (CLDNewYearPalette){
                .accent      = 0x7DD3FC,
                .pillBg      = 0xBAE6FD,
                .pillFg      = 0x071C2E,
                .bg0         = 0x060E1C,
                .surface     = 0x0D1B33,
                .surface2    = 0x142747,
                .secondary   = 0x6EE7B7,
                .frost       = 0xE8F6FF,
                .textPrimary = 0xF0F8FF,
                .textMuted   = 0x94B4D4,
            };
        case 2:
            // «Рождественский бархат» — warm velvet burgundy, champagne gold, ruby berry
            return (CLDNewYearPalette){
                .accent      = 0xFCD34D,
                .pillBg      = 0xFDE68A,
                .pillFg      = 0x2B0C14,
                .bg0         = 0x16070C,
                .surface     = 0x250D15,
                .surface2    = 0x33141E,
                .secondary   = 0xF43F5E,
                .frost       = 0xFFF7ED,
                .textPrimary = 0xFFF5F0,
                .textMuted   = 0xCFA0AD,
            };
        default:
            // «Ёлка и золото» — deep spruce evergreen, warm festive gold, holly ruby red
            return (CLDNewYearPalette){
                .accent      = 0xFFD670,
                .pillBg      = 0xFCE39D,
                .pillFg      = 0x102419,
                .bg0         = 0x06140E,
                .surface     = 0x0D2219,
                .surface2    = 0x143125,
                .secondary   = 0xE63946,
                .frost       = 0xF4FAFF,
                .textPrimary = 0xF2FAF5,
                .textMuted   = 0x98B8A7,
            };
    }
}

#pragma mark - Vector Artwork (Cached Snowflakes, Stars, Santa Hat, Tile Preview)

UIImage *CLDNewYearSnowflakeImage(CGFloat size, BOOL ornate) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 24; });
    NSString *key = [NSString stringWithFormat:@"sf_%.0f_%d", size, ornate];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef cg = ctx.CGContext;
        CGFloat cx = size * 0.5, cy = size * 0.5;
        if (!ornate) {
            // Soft luminous bokeh snow orb
            CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
            CGFloat comps[] = {
                1.0, 1.0, 1.0, 0.96,
                0.88, 0.96, 1.0, 0.58,
                0.80, 0.92, 1.0, 0.0
            };
            CGFloat locs[] = { 0.0, 0.45, 1.0 };
            CGGradientRef g = CGGradientCreateWithColorComponents(sp, comps, locs, 3);
            CGContextDrawRadialGradient(cg, g, CGPointMake(cx, cy), 0, CGPointMake(cx, cy), size * 0.48, 0);
            CGGradientRelease(g);
            CGColorSpaceRelease(sp);
            return;
        }
        // Crisp 6-pointed crystalline snowflake with delicate crystal branches
        CGFloat r = size * 0.42;
        CGContextSetStrokeColorWithColor(cg, [UIColor colorWithRed:0.95 green:0.98 blue:1.0 alpha:0.96].CGColor);
        CGContextSetLineCap(cg, kCGLineCapRound);
        CGContextSetLineWidth(cg, MAX(1.0, size * 0.068));

        for (int i = 0; i < 6; i++) {
            CGFloat ang = (CGFloat)i * (M_PI / 3.0);
            CGFloat dx = cos(ang), dy = sin(ang);
            CGContextMoveToPoint(cg, cx, cy);
            CGContextAddLineToPoint(cg, cx + dx * r, cy + dy * r);

            // Inner & outer V-branches along each arm
            CGFloat bPos[2] = { 0.44, 0.72 };
            CGFloat bLen[2] = { r * 0.28, r * 0.20 };
            for (int b = 0; b < 2; b++) {
                CGFloat bx = cx + dx * (r * bPos[b]);
                CGFloat by = cy + dy * (r * bPos[b]);
                for (int side = -1; side <= 1; side += 2) {
                    CGFloat bang = ang + side * (M_PI / 3.4);
                    CGContextMoveToPoint(cg, bx, by);
                    CGContextAddLineToPoint(cg, bx + cos(bang) * bLen[b], by + sin(bang) * bLen[b]);
                }
            }
        }
        CGContextStrokePath(cg);
        // Tiny icy center hexagon dot
        CGContextSetFillColorWithColor(cg, UIColor.whiteColor.CGColor);
        CGFloat cr = size * 0.09;
        CGContextFillEllipseInRect(cg, CGRectMake(cx - cr, cy - cr, cr * 2, cr * 2));
    }];
    if (img) [cache setObject:img forKey:key];
    return img;
}

UIImage *CLDNewYearStarImage(CGFloat size, UIColor *color) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 24; });
    UIColor *col = color ?: [CLDTheme colorFromHex:0xFFD670];
    CGFloat r = 1, g = 0.84, b = 0.44, a = 1;
    [col getRed:&r green:&g blue:&b alpha:&a];
    NSString *key = [NSString stringWithFormat:@"st_%.0f_%.2f_%.2f_%.2f_%.2f", size, r, g, b, a];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        CGFloat cx = size * 0.5, cy = size * 0.5;
        CGFloat outer = size * 0.46, inner = size * 0.16;
        UIBezierPath *p = [UIBezierPath bezierPath];
        for (int i = 0; i < 8; i++) {
            CGFloat ang = i * (M_PI / 4.0) - M_PI_2;
            CGFloat rad = (i % 2 == 0) ? outer : inner;
            CGPoint pt = CGPointMake(cx + cos(ang) * rad, cy + sin(ang) * rad);
            if (i == 0) [p moveToPoint:pt]; else [p addLineToPoint:pt];
        }
        [p closePath];
        [col setFill];
        [p fill];
    }];
    if (img) [cache setObject:img forKey:key];
    return img;
}

#pragma mark - Custom Multi-Color New Year Tab Bar Icons (Главная, Друзья, Входящие, Профиль)

static void CLDDrawMiniSantaHat(CGContextRef cg, CGPoint baseLeft, CGPoint baseRight, CGFloat height, BOOL tiltRight) {
    CGFloat w = fabs(baseRight.x - baseLeft.x);
    CGFloat cx = (baseLeft.x + baseRight.x) * 0.5;
    CGFloat y0 = (baseLeft.y + baseRight.y) * 0.5;
    CGFloat dir = tiltRight ? 1.0 : -1.0;

    // Crimson velvet cone
    UIBezierPath *cone = [UIBezierPath bezierPath];
    [cone moveToPoint:CGPointMake(baseLeft.x + w * 0.06, y0)];
    [cone addQuadCurveToPoint:CGPointMake(cx + dir * w * 0.52, y0 - height * 0.88)
                 controlPoint:CGPointMake(cx - dir * w * 0.05, y0 - height * 1.15)];
    [cone addQuadCurveToPoint:CGPointMake(baseRight.x - w * 0.06, y0)
                 controlPoint:CGPointMake(cx + dir * w * 0.34, y0 - height * 0.44)];
    [cone closePath];
    [[CLDTheme colorFromHex:0xE63946] setFill];
    [cone fill];

    // Warm subtle highlight on velvet
    UIBezierPath *hi = [UIBezierPath bezierPath];
    [hi moveToPoint:CGPointMake(cx - dir * w * 0.14, y0 - height * 0.25)];
    [hi addQuadCurveToPoint:CGPointMake(cx + dir * w * 0.24, y0 - height * 0.78)
               controlPoint:CGPointMake(cx, y0 - height * 0.78)];
    hi.lineWidth = MAX(0.9, w * 0.10);
    hi.lineCapStyle = kCGLineCapRound;
    [[UIColor colorWithRed:1.0 green:0.65 blue:0.68 alpha:0.55] setStroke];
    [hi stroke];

    // Fluffy white fur cuff
    CGFloat cuffH = MAX(2.2, height * 0.28);
    UIBezierPath *cuff = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(baseLeft.x - w * 0.04, y0 - cuffH * 0.55, w * 1.08, cuffH)
                                                    cornerRadius:cuffH * 0.5];
    [[CLDTheme colorFromHex:0xFFFFFF] setFill];
    [cuff fill];
    [[UIColor colorWithRed:0.70 green:0.84 blue:0.96 alpha:0.60] setStroke];
    cuff.lineWidth = 0.55;
    [cuff stroke];

    // Snowy pom-pom at tip
    CGFloat pr = MAX(1.5, height * 0.22);
    CGPoint tip = CGPointMake(cx + dir * w * 0.56, y0 - height * 0.76);
    UIBezierPath *pom = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(tip.x - pr, tip.y - pr, pr * 2, pr * 2)];
    [[CLDTheme colorFromHex:0xFFFFFF] setFill];
    [pom fill];
    (void)cg;
}

UIImage *CLDNewYearTabIcon(NSInteger role, BOOL selected, CGFloat size) {
    if (role < 0 || role > 3) return nil;
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 48; });

    NSInteger palIdx = CLDNewYearPaletteIndex();
    NSString *key = [NSString stringWithFormat:@"nytab_%ld_%d_%ld_%.0f", (long)role, selected, (long)palIdx, size];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;

    CLDNewYearPalette pal = CLDNewYearCurrentPalette();
    UIColor *gold   = [CLDTheme colorFromHex:pal.accent];
    UIColor *ruby   = [CLDTheme colorFromHex:(palIdx == 1 ? 0x38BDF8 : 0xE63946)];
    UIColor *frost  = [CLDTheme colorFromHex:pal.frost];
    UIColor *ink    = [CLDTheme colorFromHex:pal.pillFg];

    // Foreground body tone contrasts crisply on golden pill (selected) or dark winter bar (unselected)
    UIColor *bodyFill   = selected ? [ink colorWithAlphaComponent:0.95] : [frost colorWithAlphaComponent:0.86];
    UIColor *bodyStroke = selected ? [ink colorWithAlphaComponent:0.98] : [frost colorWithAlphaComponent:0.94];
    UIColor *snowWhite  = [UIColor colorWithRed:0.97 green:0.99 blue:1.0 alpha:1.0];

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef cg = ctx.CGContext;
        CGFloat s = size;

        if (role == 0) {
            // === ГЛАВНАЯ: Cozy Snow-Roofed Christmas Chalet with Glowing Window & Star ===
            // Little chimney on the right slope
            UIBezierPath *chim = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.65, s * 0.18, s * 0.13, s * 0.24) cornerRadius:s * 0.03];
            [bodyFill setFill];
            [chim fill];
            // Snow puff on top of chimney
            UIBezierPath *chimSnow = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.63, s * 0.16, s * 0.17, s * 0.08) cornerRadius:s * 0.04];
            [snowWhite setFill];
            [chimSnow fill];

            // House walls
            UIBezierPath *walls = [UIBezierPath bezierPath];
            [walls moveToPoint:CGPointMake(s * 0.21, s * 0.45)];
            [walls addLineToPoint:CGPointMake(s * 0.50, s * 0.22)];
            [walls addLineToPoint:CGPointMake(s * 0.79, s * 0.45)];
            [walls addLineToPoint:CGPointMake(s * 0.79, s * 0.84)];
            [walls addQuadCurveToPoint:CGPointMake(s * 0.73, s * 0.89) controlPoint:CGPointMake(s * 0.79, s * 0.89)];
            [walls addLineToPoint:CGPointMake(s * 0.27, s * 0.89)];
            [walls addQuadCurveToPoint:CGPointMake(s * 0.21, s * 0.84) controlPoint:CGPointMake(s * 0.21, s * 0.89)];
            [walls closePath];
            [bodyFill setFill];
            [walls fill];

            // Arched holiday door (crimson/ruby with golden doorknob or festive wreath)
            UIBezierPath *door = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.30, s * 0.59, s * 0.19, s * 0.30)
                                                       byRoundingCorners:UIRectCornerTopLeft | UIRectCornerTopRight
                                                             cornerRadii:CGSizeMake(s * 0.095, s * 0.095)];
            [ruby setFill];
            [door fill];
            // Tiny green/gold Christmas wreath on door
            UIBezierPath *wreath = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(s * 0.355, s * 0.66, s * 0.08, s * 0.08)];
            [[CLDTheme colorFromHex:0x34D399] setStroke];
            wreath.lineWidth = MAX(1.1, s * 0.048);
            [wreath stroke];

            // Warm glowing cozy window on right
            CGRect winR = CGRectMake(s * 0.54, s * 0.58, s * 0.17, s * 0.17);
            UIBezierPath *win = [UIBezierPath bezierPathWithRoundedRect:winR cornerRadius:s * 0.035];
            [(selected ? [CLDTheme colorFromHex:0xFFE07D] : gold) setFill];
            [win fill];
            // Window cross mullion
            UIBezierPath *cross = [UIBezierPath bezierPath];
            [cross moveToPoint:CGPointMake(CGRectGetMidX(winR), CGRectGetMinY(winR))];
            [cross addLineToPoint:CGPointMake(CGRectGetMidX(winR), CGRectGetMaxY(winR))];
            [cross moveToPoint:CGPointMake(CGRectGetMinX(winR), CGRectGetMidY(winR))];
            [cross addLineToPoint:CGPointMake(CGRectGetMaxX(winR), CGRectGetMidY(winR))];
            [bodyFill setStroke];
            cross.lineWidth = MAX(0.8, s * 0.032);
            [cross stroke];

            // Thick fluffy snowy pitched roof draping past eaves
            UIBezierPath *roof = [UIBezierPath bezierPath];
            [roof moveToPoint:CGPointMake(s * 0.11, s * 0.49)];
            [roof addLineToPoint:CGPointMake(s * 0.50, s * 0.16)];
            [roof addLineToPoint:CGPointMake(s * 0.89, s * 0.49)];
            roof.lineWidth = MAX(3.0, s * 0.135);
            roof.lineCapStyle = kCGLineCapRound;
            roof.lineJoinStyle = kCGLineJoinRound;
            [snowWhite setStroke];
            [roof stroke];

            // Subtle icy shadow line under roof snow
            UIBezierPath *roofEdge = [UIBezierPath bezierPath];
            [roofEdge moveToPoint:CGPointMake(s * 0.15, s * 0.52)];
            [roofEdge addLineToPoint:CGPointMake(s * 0.50, s * 0.23)];
            [roofEdge addLineToPoint:CGPointMake(s * 0.85, s * 0.52)];
            roofEdge.lineWidth = MAX(0.9, s * 0.036);
            roofEdge.lineCapStyle = kCGLineCapRound;
            roofEdge.lineJoinStyle = kCGLineJoinRound;
            [[UIColor colorWithRed:0.65 green:0.84 blue:0.98 alpha:0.65] setStroke];
            [roofEdge stroke];

            // Tiny gleaming golden star floating above roof peak
            UIImage *star = CLDNewYearStarImage(s * 0.24, selected ? ruby : gold);
            [star drawInRect:CGRectMake(s * 0.50 - star.size.width * 0.5, s * 0.01, star.size.width, star.size.height)];
        } else if (role == 1) {
            // === ДРУЗЬЯ: Two Festive Friends Wearing Santa Hats ===
            // Secondary friend (right/back)
            UIBezierPath *h2 = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(s * 0.55, s * 0.34, s * 0.22, s * 0.22)];
            [[bodyFill colorWithAlphaComponent:selected ? 0.78 : 0.72] setFill];
            [h2 fill];
            UIBezierPath *b2 = [UIBezierPath bezierPath];
            [b2 moveToPoint:CGPointMake(s * 0.52, s * 0.84)];
            [b2 addQuadCurveToPoint:CGPointMake(s * 0.90, s * 0.84) controlPoint:CGPointMake(s * 0.71, s * 0.54)];
            [b2 closePath];
            [b2 fill];
            CLDDrawMiniSantaHat(cg, CGPointMake(s * 0.55, s * 0.37), CGPointMake(s * 0.78, s * 0.37), s * 0.20, YES);

            // Primary friend (left/front)
            UIBezierPath *h1 = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(s * 0.21, s * 0.31, s * 0.26, s * 0.26)];
            [bodyFill setFill];
            [h1 fill];
            UIBezierPath *b1 = [UIBezierPath bezierPath];
            [b1 moveToPoint:CGPointMake(s * 0.11, s * 0.87)];
            [b1 addQuadCurveToPoint:CGPointMake(s * 0.62, s * 0.87) controlPoint:CGPointMake(s * 0.365, s * 0.52)];
            [b1 closePath];
            [b1 fill];
            // Cute cozy festive scarf around primary friend's neck
            UIBezierPath *scarf = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.26, s * 0.56, s * 0.18, s * 0.085) cornerRadius:s * 0.042];
            [ruby setFill];
            [scarf fill];
            CLDDrawMiniSantaHat(cg, CGPointMake(s * 0.20, s * 0.35), CGPointMake(s * 0.48, s * 0.35), s * 0.24, NO);

            // Tiny festive sparkle star between hats
            UIImage *star = CLDNewYearStarImage(s * 0.22, selected ? ruby : gold);
            [star drawInRect:CGRectMake(s * 0.44, s * 0.06, star.size.width, star.size.height)];
        } else if (role == 2) {
            // === ВХОДЯЩИЕ: Festive Christmas Gift Box / Holiday Envelope with Satin Bow ===
            // Gift body
            CGRect boxR = CGRectMake(s * 0.16, s * 0.42, s * 0.68, s * 0.44);
            UIBezierPath *box = [UIBezierPath bezierPathWithRoundedRect:boxR cornerRadius:s * 0.10];
            [bodyFill setFill];
            [box fill];

            // Lid overhanging slightly
            CGRect lidR = CGRectMake(s * 0.12, s * 0.30, s * 0.76, s * 0.17);
            UIBezierPath *lid = [UIBezierPath bezierPathWithRoundedRect:lidR cornerRadius:s * 0.065];
            [bodyStroke setFill];
            [lid fill];

            // Subtle lid shadow divider
            UIBezierPath *lidLine = [UIBezierPath bezierPath];
            [lidLine moveToPoint:CGPointMake(s * 0.16, s * 0.47)];
            [lidLine addLineToPoint:CGPointMake(s * 0.84, s * 0.47)];
            [[UIColor colorWithWhite:0 alpha:selected ? 0.18 : 0.25] setStroke];
            lidLine.lineWidth = MAX(0.8, s * 0.032);
            [lidLine stroke];

            // Vertical & horizontal festive crimson/ice satin ribbon
            UIBezierPath *vRib = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.435, s * 0.30, s * 0.13, s * 0.56) cornerRadius:s * 0.02];
            [ruby setFill];
            [vRib fill];
            UIBezierPath *hRib = [UIBezierPath bezierPathWithRect:CGRectMake(s * 0.16, s * 0.60, s * 0.68, s * 0.10)];
            [ruby setFill];
            [hRib fill];

            // Sculpted two-loop ribbon bow on top of lid
            UIBezierPath *bowL = [UIBezierPath bezierPath];
            [bowL moveToPoint:CGPointMake(s * 0.50, s * 0.31)];
            [bowL addCurveToPoint:CGPointMake(s * 0.50, s * 0.25)
                    controlPoint1:CGPointMake(s * 0.24, s * 0.32)
                    controlPoint2:CGPointMake(s * 0.24, s * 0.09)];
            bowL.lineWidth = MAX(2.0, s * 0.085);
            bowL.lineCapStyle = kCGLineCapRound;
            [ruby setStroke];
            [bowL stroke];

            UIBezierPath *bowR = [UIBezierPath bezierPath];
            [bowR moveToPoint:CGPointMake(s * 0.50, s * 0.31)];
            [bowR addCurveToPoint:CGPointMake(s * 0.50, s * 0.25)
                    controlPoint1:CGPointMake(s * 0.76, s * 0.32)
                    controlPoint2:CGPointMake(s * 0.76, s * 0.09)];
            bowR.lineWidth = MAX(2.0, s * 0.085);
            bowR.lineCapStyle = kCGLineCapRound;
            [ruby setStroke];
            [bowR stroke];

            // Golden knot dot in center of bow
            UIBezierPath *knot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(s * 0.445, s * 0.245, s * 0.11, s * 0.11)];
            [(selected ? [CLDTheme colorFromHex:0xFFE07D] : gold) setFill];
            [knot fill];

            // Sparkle star at top right
            UIImage *star = CLDNewYearStarImage(s * 0.22, selected ? ruby : gold);
            [star drawInRect:CGRectMake(s * 0.76, s * 0.07, star.size.width, star.size.height)];
        } else if (role == 3) {
            // === ПРОФИЛЬ: Festive User Wearing Santa Hat ===
            UIBezierPath *head = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(s * 0.34, s * 0.32, s * 0.32, s * 0.32)];
            [bodyFill setFill];
            [head fill];
            UIBezierPath *body = [UIBezierPath bezierPath];
            [body moveToPoint:CGPointMake(s * 0.18, s * 0.87)];
            [body addQuadCurveToPoint:CGPointMake(s * 0.82, s * 0.87) controlPoint:CGPointMake(s * 0.50, s * 0.52)];
            [body closePath];
            [body fill];
            CLDDrawMiniSantaHat(cg, CGPointMake(s * 0.33, s * 0.36), CGPointMake(s * 0.67, s * 0.36), s * 0.26, YES);
        }
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    if (img) [cache setObject:img forKey:key];
    return img;
}

UIImage *CLDNewYearSantaHatImage(CGFloat size) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 8; });
    NSString *key = [NSString stringWithFormat:@"hat_%.0f", size];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        CGFloat w = size, h = size;
        // Plush crimson velvet hat body
        UIBezierPath *body = [UIBezierPath bezierPath];
        [body moveToPoint:CGPointMake(w * 0.14, h * 0.72)];
        [body addCurveToPoint:CGPointMake(w * 0.56, h * 0.18)
                controlPoint1:CGPointMake(w * 0.18, h * 0.30)
                controlPoint2:CGPointMake(w * 0.38, h * 0.14)];
        [body addCurveToPoint:CGPointMake(w * 0.86, h * 0.52)
                controlPoint1:CGPointMake(w * 0.72, h * 0.22)
                controlPoint2:CGPointMake(w * 0.84, h * 0.36)];
        [body addCurveToPoint:CGPointMake(w * 0.72, h * 0.72)
                controlPoint1:CGPointMake(w * 0.76, h * 0.44)
                controlPoint2:CGPointMake(w * 0.72, h * 0.56)];
        [body closePath];
        [[CLDTheme colorFromHex:0xD92338] setFill];
        [body fill];

        // Subtle warm highlight along top ridge
        UIBezierPath *hi = [UIBezierPath bezierPath];
        [hi moveToPoint:CGPointMake(w * 0.24, h * 0.56)];
        [hi addQuadCurveToPoint:CGPointMake(w * 0.56, h * 0.24) controlPoint:CGPointMake(w * 0.34, h * 0.26)];
        hi.lineWidth = MAX(1.5, w * 0.06);
        hi.lineCapStyle = kCGLineCapRound;
        [[UIColor colorWithRed:1.0 green:0.55 blue:0.58 alpha:0.45] setStroke];
        [hi stroke];

        // Fluffy white fur cuff
        UIBezierPath *cuff = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(w * 0.08, h * 0.65, w * 0.68, h * 0.22) cornerRadius:h * 0.11];
        [[CLDTheme colorFromHex:0xF8FAFC] setFill];
        [cuff fill];
        [[UIColor colorWithRed:0.75 green:0.86 blue:0.96 alpha:0.65] setStroke];
        cuff.lineWidth = 0.8;
        [cuff stroke];

        // Fluffy pom-pom at tip
        CGFloat pr = w * 0.13;
        UIBezierPath *pom = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(w * 0.84 - pr, h * 0.54 - pr, pr * 2, pr * 2)];
        [[CLDTheme colorFromHex:0xFFFFFF] setFill];
        [pom fill];
        [[UIColor colorWithRed:0.78 green:0.88 blue:0.98 alpha:0.6] setStroke];
        pom.lineWidth = 0.8;
        [pom stroke];
    }];
    if (img) [cache setObject:img forKey:key];
    return img;
}

UIImage *CLDNewYearDesignTilePreview(CGSize size) {
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef cg = ctx.CGContext;
        CGFloat w = size.width, h = size.height;
        CGRect r = CGRectInset(CGRectMake(0, 0, w, h), 0.5, 0.5);
        UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:MIN(w, h) * 0.26];
        [clip addClip];

        // Deep winter night gradient
        CLDNewYearPalette pal = CLDNewYearCurrentPalette();
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        UIColor *cTop = [CLDTheme colorFromHex:pal.surface2];
        UIColor *cBot = [CLDTheme colorFromHex:pal.bg0];
        NSArray *cols = @[ (id)cTop.CGColor, (id)cBot.CGColor ];
        CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)cols, NULL);
        CGContextDrawLinearGradient(cg, g, CGPointMake(0, 0), CGPointMake(0, h), 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(sp);

        // Mini glowing garland arc at top
        UIBezierPath *wire = [UIBezierPath bezierPath];
        [wire moveToPoint:CGPointMake(0, h * 0.15)];
        [wire addQuadCurveToPoint:CGPointMake(w, h * 0.15) controlPoint:CGPointMake(w * 0.5, h * 0.30)];
        [[UIColor colorWithWhite:1 alpha:0.35] setStroke];
        wire.lineWidth = 1.0;
        [wire stroke];

        uint32_t bulbs[4] = { 0xFF4D5E, 0xFFD670, 0x34D399, 0x7DD3FC };
        for (int i = 0; i < 4; i++) {
            CGFloat t = (i + 1) / 5.0;
            CGFloat bx = w * t;
            CGFloat by = (1 - t) * (1 - t) * (h * 0.15) + 2 * (1 - t) * t * (h * 0.30) + t * t * (h * 0.15) + 2.0;
            CGFloat br = MAX(2.0, MIN(w, h) * 0.065);
            UIColor *bc = [CLDTheme colorFromHex:bulbs[i]];
            [[bc colorWithAlphaComponent:0.35] setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(bx - br * 1.8, by - br * 1.8, br * 3.6, br * 3.6)] fill];
            [bc setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(bx - br, by - br, br * 2, br * 2)] fill];
        }

        // Layered stylized Christmas tree in the center
        CGFloat cx = w * 0.5;
        UIColor *pine = [CLDTheme colorFromHex:0x1E6B47];
        UIColor *pineLight = [CLDTheme colorFromHex:0x2D8E60];
        for (int tier = 0; tier < 3; tier++) {
            CGFloat ty = h * (0.36 + tier * 0.14);
            CGFloat tw = w * (0.28 + tier * 0.14);
            CGFloat th = h * 0.22;
            UIBezierPath *tri = [UIBezierPath bezierPath];
            [tri moveToPoint:CGPointMake(cx, ty)];
            [tri addLineToPoint:CGPointMake(cx + tw * 0.5, ty + th)];
            [tri addLineToPoint:CGPointMake(cx - tw * 0.5, ty + th)];
            [tri closePath];
            [(tier == 0 ? pineLight : pine) setFill];
            [tri fill];
        }
        // Golden star on top of tree
        UIImage *star = CLDNewYearStarImage(MAX(8, MIN(w, h) * 0.24), [CLDTheme colorFromHex:0xFFD670]);
        [star drawInRect:CGRectMake(cx - star.size.width * 0.5, h * 0.25, star.size.width, star.size.height)];

        // Soft snowdrift at bottom
        UIBezierPath *drift = [UIBezierPath bezierPath];
        [drift moveToPoint:CGPointMake(0, h * 0.85)];
        [drift addQuadCurveToPoint:CGPointMake(w * 0.55, h * 0.82) controlPoint:CGPointMake(w * 0.26, h * 0.76)];
        [drift addQuadCurveToPoint:CGPointMake(w, h * 0.86) controlPoint:CGPointMake(w * 0.80, h * 0.88)];
        [drift addLineToPoint:CGPointMake(w, h)];
        [drift addLineToPoint:CGPointMake(0, h)];
        [drift closePath];
        [[CLDTheme colorFromHex:0xF0F8FF alpha:0.92] setFill];
        [drift fill];

        // Crisp golden-frost outer rim
        [[CLDTheme colorFromHex:pal.accent alpha:0.55] setStroke];
        clip.lineWidth = 1.2;
        [clip stroke];
    }];
}

#pragma mark - Sculpted Snow Cap (Card / Bar / Sheet Top Drift)

static const void *kSnowCapLayerKey = &kSnowCapLayerKey;
static const void *kSnowCapSigKey   = &kSnowCapSigKey;

void CLDNewYearApplySnowCap(UIView *view, CGFloat cornerRadius, CGFloat depth, BOOL enabled) {
    if (!view) return;
    CALayer *host = objc_getAssociatedObject(view, kSnowCapLayerKey);
    if (!enabled || !CLDNewYearFrostEnabled()) {
        if (host) {
            [host removeFromSuperlayer];
            objc_setAssociatedObject(view, kSnowCapLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(view, kSnowCapSigKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        }
        return;
    }
    CGFloat W = view.bounds.size.width, H = view.bounds.size.height;
    if (W < 36 || H < 18) return;

    NSInteger palIdx = CLDNewYearPaletteIndex();
    NSString *sig = [NSString stringWithFormat:@"%.1f|%.1f|%.1f|%.1f|%ld", W, H, cornerRadius, depth, (long)palIdx];
    NSString *prevSig = objc_getAssociatedObject(view, kSnowCapSigKey);
    if (host && host.superlayer == view.layer && [prevSig isEqualToString:sig]) {
        return;   // O(1) fast path: skip redundant CGPath recomputation during layout passes
    }

    CAShapeLayer *shadowL = nil;
    CAShapeLayer *icicleL = nil;
    CAGradientLayer *snowGradL = nil;
    CAShapeLayer *snowMaskL = nil;
    CAShapeLayer *glintL = nil;
    if (!host) {
        host = [CALayer layer];
        host.masksToBounds = YES;
        host.zPosition = 90;

        shadowL = [CAShapeLayer layer];
        shadowL.name = @"ny.shadow";
        [host addSublayer:shadowL];

        icicleL = [CAShapeLayer layer];
        icicleL.name = @"ny.icicle";
        [host addSublayer:icicleL];

        snowGradL = [CAGradientLayer layer];
        snowGradL.name = @"ny.snowGrad";
        snowGradL.startPoint = CGPointMake(0.5, 0.0);
        snowGradL.endPoint = CGPointMake(0.5, 1.0);
        snowMaskL = [CAShapeLayer layer];
        snowGradL.mask = snowMaskL;
        [host addSublayer:snowGradL];

        glintL = [CAShapeLayer layer];
        glintL.name = @"ny.glint";
        [host addSublayer:glintL];

        [view.layer addSublayer:host];
        objc_setAssociatedObject(view, kSnowCapLayerKey, host, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        for (CALayer *s in host.sublayers) {
            if ([s.name isEqualToString:@"ny.shadow"]) shadowL = (CAShapeLayer *)s;
            else if ([s.name isEqualToString:@"ny.icicle"]) icicleL = (CAShapeLayer *)s;
            else if ([s.name isEqualToString:@"ny.snowGrad"]) {
                snowGradL = (CAGradientLayer *)s;
                snowMaskL = (CAShapeLayer *)snowGradL.mask;
            }
            else if ([s.name isEqualToString:@"ny.glint"]) glintL = (CAShapeLayer *)s;
        }
        if (host.superlayer != view.layer) [view.layer addSublayer:host];
    }
    objc_setAssociatedObject(view, kSnowCapSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);

    CGFloat capH = MIN(MAX(depth, 4.5), MIN(11.0, H * 0.22));
    CGFloat r = MIN(cornerRadius, MIN(W, H) * 0.5);
    BOOL wantIcicles = (W >= 140.0 && H >= 44.0);
    CGFloat icicleExtra = wantIcicles ? 9.5 : 5.0;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    host.frame = CGRectMake(0, 0, W, capH + icicleExtra);
    host.cornerRadius = r;
    host.cornerCurve = kCACornerCurveContinuous;
    host.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;

    // Organic sculpted snowdrift wave along the top rim of the card
    UIBezierPath *drift = [UIBezierPath bezierPath];
    [drift moveToPoint:CGPointMake(0, 0)];
    [drift addLineToPoint:CGPointMake(W, 0)];
    [drift addLineToPoint:CGPointMake(W, capH * 0.58)];

    NSInteger lumps = MAX(3, MIN(7, (NSInteger)round(W / 64.0)));
    CGFloat segW = W / (CGFloat)lumps;
    for (NSInteger i = lumps; i >= 1; i--) {
        CGFloat x1 = i * segW;
        CGFloat x0 = (i - 1) * segW;
        CGFloat mid = (x0 + x1) * 0.5;
        CGFloat edgeBoost = (i == 1 || i == lumps) ? 1.04 : ((i % 2 == 0) ? 0.92 : 0.64);
        CGFloat yPeak = capH * edgeBoost;
        CGFloat yDip = capH * ((i - 1) == 0 ? 0.54 : ((i % 2 == 0) ? 0.32 : 0.44));
        [drift addQuadCurveToPoint:CGPointMake(x0, yDip) controlPoint:CGPointMake(mid, yPeak + 2.0)];
    }
    [drift closePath];

    CGAffineTransform shiftDown = CGAffineTransformMakeTranslation(0, 1.8);
    CGPathRef shadowPath = CGPathCreateCopyByTransformingPath(drift.CGPath, &shiftDown);
    shadowL.path = shadowPath;
    CGPathRelease(shadowPath);
    shadowL.fillColor = [UIColor colorWithRed:0.48 green:0.78 blue:0.98 alpha:0.22].CGColor;

    // Delicate crystal icicles hanging gently under snowdrift lobes on wider cards
    if (wantIcicles) {
        UIBezierPath *icicles = [UIBezierPath bezierPath];
        NSInteger icCount = MIN(5, MAX(3, (NSInteger)round(W / 86.0)));
        for (NSInteger k = 0; k < icCount; k++) {
            CGFloat u = (k + 0.7) / (CGFloat)(icCount + 0.4);
            CGFloat ix = W * u;
            CGFloat iw = (k % 2 == 0) ? 3.2 : 2.4;
            CGFloat ih = (k % 2 == 0) ? 6.4 : 4.4;
            CGFloat iy = capH * 0.58;
            [icicles moveToPoint:CGPointMake(ix - iw * 0.5, iy)];
            [icicles addLineToPoint:CGPointMake(ix + iw * 0.5, iy)];
            [icicles addQuadCurveToPoint:CGPointMake(ix, iy + ih) controlPoint:CGPointMake(ix + iw * 0.22, iy + ih * 0.62)];
            [icicles addQuadCurveToPoint:CGPointMake(ix - iw * 0.5, iy) controlPoint:CGPointMake(ix - iw * 0.22, iy + ih * 0.62)];
            [icicles closePath];
        }
        icicleL.path = icicles.CGPath;
        icicleL.fillColor = [UIColor colorWithRed:0.76 green:0.92 blue:1.0 alpha:0.42].CGColor;
        icicleL.hidden = NO;
    } else {
        icicleL.path = NULL;
        icicleL.hidden = YES;
    }

    CLDNewYearPalette pal = CLDNewYearCurrentPalette();
    UIColor *frostCol = [CLDTheme colorFromHex:pal.frost];
    snowGradL.frame = CGRectMake(0, 0, W, capH + 4.0);
    snowGradL.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:0.97].CGColor,
        (id)[frostCol colorWithAlphaComponent:0.91].CGColor,
        (id)[UIColor colorWithRed:0.80 green:0.91 blue:0.99 alpha:0.86].CGColor,
    ];
    snowGradL.locations = @[@0.0, @0.62, @1.0];
    snowMaskL.path = drift.CGPath;

    // Crisp 4-point diamond frost glints glistening across the snowdrift
    UIBezierPath *glints = [UIBezierPath bezierPath];
    for (int k = 0; k < 5; k++) {
        CGFloat gx = W * (0.12 + k * 0.19);
        CGFloat gy = capH * ((k % 2 == 0) ? 0.30 : 0.44);
        CGFloat gr = (k % 2 == 0) ? 1.65 : 1.15;
        [glints moveToPoint:CGPointMake(gx, gy - gr)];
        [glints addLineToPoint:CGPointMake(gx + gr * 0.52, gy)];
        [glints addLineToPoint:CGPointMake(gx, gy + gr)];
        [glints addLineToPoint:CGPointMake(gx - gr * 0.52, gy)];
        [glints closePath];
    }
    glintL.path = glints.CGPath;
    glintL.fillColor = [UIColor colorWithWhite:1.0 alpha:0.95].CGColor;
    [CATransaction commit];
}

static UIImage *CLDNewYearGlowImage(CGFloat size, UIColor *color) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 32; });
    CGFloat r = 1, g = 0.84, b = 0.44, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    NSString *key = [NSString stringWithFormat:@"gl_%.0f_%.2f_%.2f_%.2f", size, r, g, b];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef cg = ctx.CGContext;
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = {
            r, g, b, 0.72,
            r, g, b, 0.26,
            r, g, b, 0.0
        };
        CGFloat locs[] = { 0.0, 0.42, 1.0 };
        CGGradientRef grad = CGGradientCreateWithColorComponents(sp, comps, locs, 3);
        CGPoint c = CGPointMake(size * 0.5, size * 0.5);
        CGContextDrawRadialGradient(cg, grad, c, 0, c, size * 0.5, 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(sp);
    }];
    if (img) [cache setObject:img forKey:key];
    return img;
}

#pragma mark - Glowing Swaying Festive Garland (100% GPU)

@interface CLDNewYearGarlandView : UIView
@property (nonatomic, assign) NSInteger bulbCount;
@property (nonatomic, assign) BOOL compact;
- (void)rebuild;
@end

@implementation CLDNewYearGarlandView {
    CGSize _builtSize;
    NSInteger _builtPalette;
}

- (instancetype)initWithFrame:(CGRect)frame bulbCount:(NSInteger)bulbCount compact:(BOOL)compact {
    if ((self = [super initWithFrame:frame])) {
        _bulbCount = MAX(5, bulbCount);
        _compact = compact;
        _builtPalette = -1;
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.clearColor;
        self.clipsToBounds = NO;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGSizeEqualToSize(self.bounds.size, _builtSize) || _builtPalette != CLDNewYearPaletteIndex()) {
        [self rebuild];
    }
}

- (void)rebuild {
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    if (W < 60 || H < 14) return;
    _builtSize = self.bounds.size;
    _builtPalette = CLDNewYearPaletteIndex();

    for (CALayer *s in [self.layer.sublayers copy]) [s removeFromSuperlayer];

    CLDNewYearPalette pal = CLDNewYearCurrentPalette();
    BOOL frostMode = (CLDNewYearPaletteIndex() == 1);

    // Graceful double-catenary garland cord dipping softly left & right of center
    CGFloat topY = _compact ? 2.0 : 3.0;
    CGFloat sagY = _compact ? MIN(H * 0.44, 12.0) : MIN(H * 0.46, 18.0);
    CGFloat midY = _compact ? (topY + sagY * 0.45) : (topY + sagY * 0.25);

    UIBezierPath *wire = [UIBezierPath bezierPath];
    [wire moveToPoint:CGPointMake(-4, topY)];
    [wire addQuadCurveToPoint:CGPointMake(W * 0.5, midY) controlPoint:CGPointMake(W * 0.24, topY + sagY)];
    [wire addQuadCurveToPoint:CGPointMake(W + 4, topY) controlPoint:CGPointMake(W * 0.76, topY + sagY)];

    CAShapeLayer *cord = [CAShapeLayer layer];
    cord.path = wire.CGPath;
    cord.fillColor = UIColor.clearColor.CGColor;
    cord.strokeColor = [UIColor colorWithRed:0.14 green:0.32 blue:0.22 alpha:0.88].CGColor;
    if (frostMode) cord.strokeColor = [UIColor colorWithRed:0.55 green:0.78 blue:0.95 alpha:0.72].CGColor;
    cord.lineWidth = _compact ? 1.3 : 1.7;
    cord.lineCap = kCALineCapRound;
    [self.layer addSublayer:cord];

    // Subtle shimmering gold tinsel wire intertwined with the cord
    CAShapeLayer *tinsel = [CAShapeLayer layer];
    tinsel.path = wire.CGPath;
    tinsel.fillColor = UIColor.clearColor.CGColor;
    tinsel.strokeColor = [[CLDTheme colorFromHex:pal.accent] colorWithAlphaComponent:0.46].CGColor;
    tinsel.lineWidth = 0.75;
    tinsel.lineDashPattern = @[@4, @5];
    [self.layer addSublayer:tinsel];

    // Delicate pine-needle sprigs tucked along the garland cord
    UIBezierPath *needles = [UIBezierPath bezierPath];
    NSInteger sprigCount = _compact ? 14 : 24;
    for (NSInteger s = 0; s < sprigCount; s++) {
        CGFloat u = (s + 0.5) / (CGFloat)sprigCount;
        CGFloat sx = 0, sy = 0;
        if (u < 0.5) {
            CGFloat t = u * 2.0;
            sx = (1 - t) * (1 - t) * (-4) + 2 * (1 - t) * t * (W * 0.24) + t * t * (W * 0.5);
            sy = (1 - t) * (1 - t) * topY + 2 * (1 - t) * t * (topY + sagY) + t * t * midY;
        } else {
            CGFloat t = (u - 0.5) * 2.0;
            sx = (1 - t) * (1 - t) * (W * 0.5) + 2 * (1 - t) * t * (W * 0.76) + t * t * (W + 4);
            sy = (1 - t) * (1 - t) * midY + 2 * (1 - t) * t * (topY + sagY) + t * t * topY;
        }
        if (!_compact && fabs(sx - W * 0.5) < 58.0) continue;
        CGFloat nLen = _compact ? 3.2 : 4.2;
        [needles moveToPoint:CGPointMake(sx, sy)];
        [needles addLineToPoint:CGPointMake(sx - nLen * 0.7, sy + nLen * 0.85)];
        [needles moveToPoint:CGPointMake(sx, sy)];
        [needles addLineToPoint:CGPointMake(sx + nLen * 0.7, sy + nLen * 0.85)];
    }
    CAShapeLayer *sprigL = [CAShapeLayer layer];
    sprigL.path = needles.CGPath;
    sprigL.fillColor = UIColor.clearColor.CGColor;
    sprigL.strokeColor = frostMode
        ? [UIColor colorWithRed:0.62 green:0.86 blue:0.99 alpha:0.45].CGColor
        : [UIColor colorWithRed:0.16 green:0.48 blue:0.30 alpha:0.65].CGColor;
    sprigL.lineWidth = _compact ? 0.9 : 1.15;
    sprigL.lineCap = kCALineCapRound;
    [self.layer addSublayer:sprigL];

    // Festive bulb colors tuned to the active winter palette
    uint32_t bulbHex[5];
    if (frostMode) {
        uint32_t c[5] = { 0x7DD3FC, 0xF8FAFC, 0x6EE7B7, 0x93C5FD, 0xE0F2FE };
        memcpy(bulbHex, c, sizeof c);
    } else if (CLDNewYearPaletteIndex() == 2) {
        uint32_t c[5] = { 0xFF4D6D, 0xFFD670, 0xFFF1E6, 0xFB7185, 0xF59E0B };
        memcpy(bulbHex, c, sizeof c);
    } else {
        uint32_t c[5] = { 0xFF4B5C, 0xFFD670, 0x34D399, 0x60A5FA, 0xFF9F43 };
        memcpy(bulbHex, c, sizeof c);
    }

    CGFloat bw = _compact ? 5.2 : 6.6;
    CGFloat bh = _compact ? 8.2 : 10.6;
    NSInteger count = _bulbCount;

    for (NSInteger i = 0; i < count; i++) {
        CGFloat u = (i + 0.5) / (CGFloat)count;
        // Sample exact point on the two-arch quadratic curve
        CGFloat px = 0, py = 0;
        if (u < 0.5) {
            CGFloat t = u * 2.0;
            px = (1 - t) * (1 - t) * (-4) + 2 * (1 - t) * t * (W * 0.24) + t * t * (W * 0.5);
            py = (1 - t) * (1 - t) * topY + 2 * (1 - t) * t * (topY + sagY) + t * t * midY;
        } else {
            CGFloat t = (u - 0.5) * 2.0;
            px = (1 - t) * (1 - t) * (W * 0.5) + 2 * (1 - t) * t * (W * 0.76) + t * t * (W + 4);
            py = (1 - t) * (1 - t) * midY + 2 * (1 - t) * t * (topY + sagY) + t * t * topY;
        }
        // In full-screen mode skip bulbs directly under the Dynamic Island / notch center
        if (!_compact && fabs(px - W * 0.5) < 62.0) continue;

        UIColor *col = [CLDTheme colorFromHex:bulbHex[i % 5]];

        // Metallic golden socket cap with tiny rim highlight
        CALayer *socket = [CALayer layer];
        socket.frame = CGRectMake(px - bw * 0.34, py - 0.5, bw * 0.68, _compact ? 2.4 : 3.2);
        socket.cornerRadius = 1.0;
        socket.backgroundColor = [CLDTheme colorFromHex:0xC8A96B].CGColor;
        socket.borderWidth = 0.5;
        socket.borderColor = [UIColor colorWithRed:1.0 green:0.93 blue:0.72 alpha:0.55].CGColor;
        [self.layer addSublayer:socket];

        // True soft radial-gradient glowing halo behind bulb (no hard circle edges!)
        CALayer *halo = [CALayer layer];
        CGFloat hs = bh * 3.0;
        halo.frame = CGRectMake(px - hs * 0.5, py + bh * 0.55 - hs * 0.5, hs, hs);
        UIImage *glowImg = CLDNewYearGlowImage(ceil(hs), col);
        halo.contents = (__bridge id)glowImg.CGImage;
        halo.opacity = 0.85;
        [self.layer addSublayer:halo];

        // Teardrop glass bulb
        CALayer *bulb = [CALayer layer];
        bulb.frame = CGRectMake(px - bw * 0.5, py + (_compact ? 1.6 : 2.3), bw, bh);
        bulb.cornerRadius = bw * 0.5;
        bulb.backgroundColor = col.CGColor;
        bulb.shadowColor = col.CGColor;
        bulb.shadowOpacity = 0.65;
        bulb.shadowRadius = _compact ? 3.5 : 5.5;
        bulb.shadowOffset = CGSizeZero;
        bulb.shadowPath = [UIBezierPath bezierPathWithRoundedRect:bulb.bounds cornerRadius:bw * 0.5].CGPath;
        [self.layer addSublayer:bulb];

        // Crisp specular highlight inside glass bulb
        CALayer *spec = [CALayer layer];
        spec.frame = CGRectMake(bw * 0.22, bh * 0.18, bw * 0.26, bh * 0.34);
        spec.cornerRadius = bw * 0.13;
        spec.backgroundColor = [UIColor colorWithWhite:1 alpha:0.82].CGColor;
        [bulb addSublayer:spec];

        // Gentle asynchronous twinkle on GPU (capped to 24-30fps to save battery on 120Hz ProMotion)
        CABasicAnimation *twinkle = [CABasicAnimation animationWithKeyPath:@"opacity"];
        twinkle.fromValue = @(0.28);
        twinkle.toValue = @(0.88);
        twinkle.duration = 1.25 + (i % 4) * 0.32;
        twinkle.autoreverses = YES;
        twinkle.repeatCount = HUGE_VALF;
        twinkle.beginTime = CACurrentMediaTime() - (i * 0.43);
        twinkle.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        twinkle.removedOnCompletion = NO;
        if (@available(iOS 15.0, *)) twinkle.preferredFrameRateRange = CAFrameRateRangeMake(15, 30, 24);
        [halo addAnimation:twinkle forKey:@"ny.glow"];

        CABasicAnimation *bulbPulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
        bulbPulse.fromValue = @(0.74);
        bulbPulse.toValue = @(1.0);
        bulbPulse.duration = twinkle.duration;
        bulbPulse.autoreverses = YES;
        bulbPulse.repeatCount = HUGE_VALF;
        bulbPulse.beginTime = twinkle.beginTime;
        bulbPulse.timingFunction = twinkle.timingFunction;
        bulbPulse.removedOnCompletion = NO;
        if (@available(iOS 15.0, *)) bulbPulse.preferredFrameRateRange = CAFrameRateRangeMake(15, 30, 24);
        [bulb addAnimation:bulbPulse forKey:@"ny.bulb"];

        // Delicate hanging golden star charm every 3rd position for extra festive depth
        if (!_compact && (i % 3 == 1)) {
            UIImage *charmImg = CLDNewYearStarImage(12, [CLDTheme colorFromHex:pal.accent]);
            CALayer *charm = [CALayer layer];
            charm.contents = (__bridge id)charmImg.CGImage;
            charm.frame = CGRectMake(px - 5.5, py + bh + 4.5, 11, 11);
            charm.opacity = 0.85;
            [self.layer addSublayer:charm];

            CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
            spin.fromValue = @(0.78);
            spin.toValue = @(1.12);
            spin.duration = 1.8 + (i % 3) * 0.35;
            spin.autoreverses = YES;
            spin.repeatCount = HUGE_VALF;
            spin.beginTime = CACurrentMediaTime() - (i * 0.5);
            spin.timingFunction = twinkle.timingFunction;
            spin.removedOnCompletion = NO;
            if (@available(iOS 15.0, *)) spin.preferredFrameRateRange = CAFrameRateRangeMake(15, 30, 24);
            [charm addAnimation:spin forKey:@"ny.charm"];
        }
    }
}
@end

UIView *CLDNewYearMakeGarlandView(CGRect frame, NSInteger bulbCount, BOOL compact) {
    return [[CLDNewYearGarlandView alloc] initWithFrame:frame bulbCount:bulbCount compact:compact];
}

#pragma mark - 3-Layer GPU Snowfall

CAEmitterLayer *CLDNewYearMakeSnowLayer(CGRect bounds, NSInteger density) {
    CAEmitterLayer *em = [CAEmitterLayer layer];
    em.frame = bounds;
    em.emitterPosition = CGPointMake(bounds.size.width * 0.5, -14);
    em.emitterSize = CGSizeMake(bounds.size.width * 1.15, 2);
    em.emitterShape = kCAEmitterLayerLine;
    em.emitterMode = kCAEmitterLayerSurface;
    em.masksToBounds = YES;

    float mul = (density == 0) ? 0.48f : (density == 2 ? 1.75f : 1.0f);
    if (CLDPerfMode() || NSProcessInfo.processInfo.lowPowerModeEnabled) mul *= 0.45f;

    UIImage *softFlake = CLDNewYearSnowflakeImage(14, NO);
    UIImage *crystalFlake = CLDNewYearSnowflakeImage(24, YES);

    // Layer 1: distant fine frost powder
    CAEmitterCell *far = [CAEmitterCell emitterCell];
    far.contents = (__bridge id)softFlake.CGImage;
    far.birthRate = 5.0f * mul;
    far.lifetime = 14.0f;
    far.lifetimeRange = 3.0f;
    far.velocity = 34.0f;
    far.velocityRange = 14.0f;
    far.emissionLongitude = (CGFloat)M_PI;
    far.emissionRange = 0.25f;
    far.xAcceleration = 4.0f;
    far.yAcceleration = 3.0f;
    far.scale = 0.22f;
    far.scaleRange = 0.12f;
    far.alphaRange = 0.25f;
    far.alphaSpeed = -0.04f;
    far.color = [UIColor colorWithWhite:1 alpha:0.55].CGColor;

    // Layer 2: mid-ground crisp 6-pointed rotating snowflakes
    CAEmitterCell *mid = [CAEmitterCell emitterCell];
    mid.contents = (__bridge id)crystalFlake.CGImage;
    mid.birthRate = 2.8f * mul;
    mid.lifetime = 11.5f;
    mid.lifetimeRange = 2.5f;
    mid.velocity = 54.0f;
    mid.velocityRange = 20.0f;
    mid.emissionLongitude = (CGFloat)M_PI;
    mid.emissionRange = 0.32f;
    mid.xAcceleration = 7.0f;
    mid.yAcceleration = 6.0f;
    mid.scale = 0.44f;
    mid.scaleRange = 0.20f;
    mid.spin = 0.55f;
    mid.spinRange = 1.2f;
    mid.alphaSpeed = -0.055f;
    mid.color = [UIColor colorWithRed:0.94 green:0.98 blue:1.0 alpha:0.82].CGColor;

    // Layer 3: rare foreground glowing bokeh snowflakes
    CAEmitterCell *near = [CAEmitterCell emitterCell];
    near.contents = (__bridge id)softFlake.CGImage;
    near.birthRate = 1.0f * mul;
    near.lifetime = 8.5f;
    near.lifetimeRange = 2.0f;
    near.velocity = 78.0f;
    near.velocityRange = 22.0f;
    near.emissionLongitude = (CGFloat)M_PI;
    near.emissionRange = 0.30f;
    near.xAcceleration = -5.0f;
    near.yAcceleration = 10.0f;
    near.scale = 0.72f;
    near.scaleRange = 0.25f;
    near.alphaSpeed = -0.09f;
    near.color = [UIColor colorWithRed:0.98 green:0.99 blue:1.0 alpha:0.45].CGColor;

    em.emitterCells = @[far, mid, near];
    return em;
}

#pragma mark - Festive Sparkle Burst (Double-Tap / Like)

void CLDNewYearBurstAtPoint(UIView *host, CGPoint point) {
    if (!host || !CLDNewYearEnabled() || !CLDNewYearFXEnabled() || CLDPerfMode()) return;
    CAEmitterLayer *burst = [CAEmitterLayer layer];
    burst.frame = host.bounds;
    burst.emitterPosition = point;
    burst.emitterShape = kCAEmitterLayerPoint;
    burst.emitterSize = CGSizeMake(8, 8);
    burst.zPosition = 500;

    CLDNewYearPalette pal = CLDNewYearCurrentPalette();
    UIImage *flake = CLDNewYearSnowflakeImage(22, YES);
    UIImage *star = CLDNewYearStarImage(18, [CLDTheme colorFromHex:pal.accent]);

    CAEmitterCell *c1 = [CAEmitterCell emitterCell];
    c1.contents = (__bridge id)flake.CGImage;
    c1.birthRate = 26;
    c1.lifetime = 0.72f;
    c1.velocity = 135;
    c1.velocityRange = 65;
    c1.emissionRange = (CGFloat)(M_PI * 2.0);
    c1.yAcceleration = 140;
    c1.scale = 0.55f;
    c1.scaleRange = 0.25f;
    c1.scaleSpeed = -0.45f;
    c1.spin = 2.2f;
    c1.spinRange = 3.0f;
    c1.alphaSpeed = -1.35f;

    CAEmitterCell *c2 = [CAEmitterCell emitterCell];
    c2.contents = (__bridge id)star.CGImage;
    c2.birthRate = 22;
    c2.lifetime = 0.65f;
    c2.velocity = 155;
    c2.velocityRange = 70;
    c2.emissionRange = (CGFloat)(M_PI * 2.0);
    c2.yAcceleration = 120;
    c2.scale = 0.60f;
    c2.scaleRange = 0.28f;
    c2.scaleSpeed = -0.50f;
    c2.spin = -2.5f;
    c2.alphaSpeed = -1.50f;

    burst.emitterCells = @[c1, c2];
    [host.layer addSublayer:burst];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        burst.birthRate = 0;
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.95 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [burst removeFromSuperlayer];
    });
}

#pragma mark - Live Interactive Preview Card for «Оформление»

@interface CLDNewYearPreviewBox : UIView
@end

@implementation CLDNewYearPreviewBox {
    CAGradientLayer *_sky;
    CAEmitterLayer *_snow;
    UIView *_garland;
    UIView *_miniCard;
    UIView *_miniTab;
    NSInteger _builtPal;
    BOOL _builtSnow;
    CGSize _builtSize;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.clipsToBounds = YES;
        self.layer.cornerRadius = 20;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        _builtPal = -1;
        [self buildUI];
    }
    return self;
}

- (void)buildUI {
    CLDNewYearPalette pal = CLDNewYearCurrentPalette();
    UIColor *acc = [CLDTheme colorFromHex:pal.accent];
    UIColor *sec = [CLDTheme colorFromHex:pal.secondary];
    UIColor *surf = [CLDTheme colorFromHex:pal.surface];
    UIColor *surf2 = [CLDTheme colorFromHex:pal.surface2];
    UIColor *bg0 = [CLDTheme colorFromHex:pal.bg0];
    UIColor *txt = [CLDTheme colorFromHex:pal.textPrimary];
    UIColor *mut = [CLDTheme colorFromHex:pal.textMuted];

    self.layer.borderWidth = 1.0;
    self.layer.borderColor = [acc colorWithAlphaComponent:0.42].CGColor;

    _sky = [CAGradientLayer layer];
    _sky.colors = @[ (id)surf2.CGColor, (id)bg0.CGColor ];
    _sky.startPoint = CGPointMake(0.25, 0);
    _sky.endPoint = CGPointMake(0.75, 1);
    [self.layer insertSublayer:_sky atIndex:0];

    // Mini festive card inside preview
    _miniCard = [UIView new];
    _miniCard.translatesAutoresizingMaskIntoConstraints = NO;
    _miniCard.backgroundColor = [surf colorWithAlphaComponent:0.94];
    _miniCard.layer.cornerRadius = 15;
    _miniCard.layer.cornerCurve = kCACornerCurveContinuous;
    _miniCard.layer.borderWidth = 1.0;
    _miniCard.layer.borderColor = [acc colorWithAlphaComponent:0.35].CGColor;
    [self addSubview:_miniCard];

    // Ornament icon inside mini card
    UIView *orn = [UIView new];
    orn.translatesAutoresizingMaskIntoConstraints = NO;
    orn.backgroundColor = [sec colorWithAlphaComponent:0.92];
    orn.layer.cornerRadius = 16;
    orn.layer.borderWidth = 1.4;
    orn.layer.borderColor = [acc colorWithAlphaComponent:0.85].CGColor;
    [_miniCard addSubview:orn];

    UIImageView *sfIcon = [[UIImageView alloc] initWithImage:CLDNewYearSnowflakeImage(20, YES)];
    sfIcon.translatesAutoresizingMaskIntoConstraints = NO;
    [orn addSubview:sfIcon];

    UILabel *t1 = [UILabel new];
    t1.translatesAutoresizingMaskIntoConstraints = NO;
    t1.text = CLDL(@"Новогодний MeowTok");
    t1.font = [CLDTheme.shared displayFontOfSize:14.5 weight:UIFontWeightBold];
    t1.textColor = txt;
    [_miniCard addSubview:t1];

    UILabel *t2 = [UILabel new];
    t2.translatesAutoresizingMaskIntoConstraints = NO;
    t2.text = CLDL(@"Снег · гирлянда · сугробы · 2026");
    t2.font = [CLDTheme.shared bodyFontOfSize:11.5 weight:UIFontWeightMedium];
    t2.textColor = mut;
    [_miniCard addSubview:t2];

    UILabel *badge = [UILabel new];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.text = @" 2026 ";
    badge.font = [CLDTheme.shared displayFontOfSize:11 weight:UIFontWeightHeavy];
    badge.textColor = [CLDTheme colorFromHex:pal.pillFg];
    badge.backgroundColor = [CLDTheme colorFromHex:pal.pillBg];
    badge.layer.cornerRadius = 9;
    badge.layer.masksToBounds = YES;
    badge.textAlignment = NSTextAlignmentCenter;
    [_miniCard addSubview:badge];

    // Mini festive bottom tab bar capsule
    _miniTab = [UIView new];
    _miniTab.translatesAutoresizingMaskIntoConstraints = NO;
    _miniTab.backgroundColor = [surf2 colorWithAlphaComponent:0.96];
    _miniTab.layer.cornerRadius = 15;
    _miniTab.layer.cornerCurve = kCACornerCurveContinuous;
    _miniTab.layer.borderWidth = 1.0;
    _miniTab.layer.borderColor = [acc colorWithAlphaComponent:0.36].CGColor;
    [self addSubview:_miniTab];

    UIView *activePill = [UIView new];
    activePill.translatesAutoresizingMaskIntoConstraints = NO;
    activePill.backgroundColor = [acc colorWithAlphaComponent:0.25];
    activePill.layer.cornerRadius = 11;
    activePill.layer.borderWidth = 0.8;
    activePill.layer.borderColor = [acc colorWithAlphaComponent:0.65].CGColor;
    [_miniTab addSubview:activePill];

    UIStackView *icons = [UIStackView new];
    icons.translatesAutoresizingMaskIntoConstraints = NO;
    icons.axis = UILayoutConstraintAxisHorizontal;
    icons.distribution = UIStackViewDistributionFillEqually;
    icons.alignment = UIStackViewAlignmentCenter;
    UIImageSymbolConfiguration *sc = [UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold];
    NSArray<UIImage *> *tabImgs = @[
        CLDNewYearTabIcon(0, YES, 18) ?: [UIImage systemImageNamed:@"house.fill" withConfiguration:sc],
        CLDNewYearTabIcon(1, NO,  18) ?: [UIImage systemImageNamed:@"person.2" withConfiguration:sc],
        [UIImage systemImageNamed:@"plus.circle.fill" withConfiguration:sc],
        CLDNewYearTabIcon(2, NO,  18) ?: [UIImage systemImageNamed:@"envelope" withConfiguration:sc],
        CLDNewYearTabIcon(3, NO,  18) ?: [UIImage systemImageNamed:@"person" withConfiguration:sc],
    ];
    for (NSUInteger i = 0; i < tabImgs.count; i++) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:tabImgs[i]];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        if (i == 2) iv.tintColor = sec;
        [icons addArrangedSubview:iv];
    }
    [_miniTab addSubview:icons];

    _garland = CLDNewYearMakeGarlandView(CGRectZero, 9, YES);
    _garland.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_garland];

    [NSLayoutConstraint activateConstraints:@[
        [_garland.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_garland.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_garland.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_garland.heightAnchor constraintEqualToConstant:26],

        [_miniCard.topAnchor constraintEqualToAnchor:self.topAnchor constant:26],
        [_miniCard.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
        [_miniCard.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        [_miniCard.heightAnchor constraintEqualToConstant:58],

        [orn.leadingAnchor constraintEqualToAnchor:_miniCard.leadingAnchor constant:12],
        [orn.centerYAnchor constraintEqualToAnchor:_miniCard.centerYAnchor constant:1],
        [orn.widthAnchor constraintEqualToConstant:32],
        [orn.heightAnchor constraintEqualToConstant:32],

        [sfIcon.centerXAnchor constraintEqualToAnchor:orn.centerXAnchor],
        [sfIcon.centerYAnchor constraintEqualToAnchor:orn.centerYAnchor],
        [sfIcon.widthAnchor constraintEqualToConstant:19],
        [sfIcon.heightAnchor constraintEqualToConstant:19],

        [t1.leadingAnchor constraintEqualToAnchor:orn.trailingAnchor constant:10],
        [t1.topAnchor constraintEqualToAnchor:_miniCard.topAnchor constant:13],
        [t1.trailingAnchor constraintLessThanOrEqualToAnchor:badge.leadingAnchor constant:-8],

        [t2.leadingAnchor constraintEqualToAnchor:t1.leadingAnchor],
        [t2.topAnchor constraintEqualToAnchor:t1.bottomAnchor constant:2],
        [t2.trailingAnchor constraintLessThanOrEqualToAnchor:_miniCard.trailingAnchor constant:-10],

        [badge.trailingAnchor constraintEqualToAnchor:_miniCard.trailingAnchor constant:-12],
        [badge.centerYAnchor constraintEqualToAnchor:t1.centerYAnchor],
        [badge.heightAnchor constraintEqualToConstant:18],

        [_miniTab.topAnchor constraintEqualToAnchor:_miniCard.bottomAnchor constant:10],
        [_miniTab.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:28],
        [_miniTab.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-28],
        [_miniTab.heightAnchor constraintEqualToConstant:30],

        [activePill.leadingAnchor constraintEqualToAnchor:_miniTab.leadingAnchor constant:5],
        [activePill.topAnchor constraintEqualToAnchor:_miniTab.topAnchor constant:4],
        [activePill.bottomAnchor constraintEqualToAnchor:_miniTab.bottomAnchor constant:-4],
        [activePill.widthAnchor constraintEqualToAnchor:_miniTab.widthAnchor multiplier:0.22],

        [icons.topAnchor constraintEqualToAnchor:_miniTab.topAnchor],
        [icons.bottomAnchor constraintEqualToAnchor:_miniTab.bottomAnchor],
        [icons.leadingAnchor constraintEqualToAnchor:_miniTab.leadingAnchor constant:4],
        [icons.trailingAnchor constraintEqualToAnchor:_miniTab.trailingAnchor constant:-4],
    ]];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _sky.frame = self.bounds;
    BOOL wantSnow = CLDNewYearSnowEnabled();
    BOOL wantGarland = CLDNewYearGarlandEnabled();
    BOOL wantFrost = CLDNewYearFrostEnabled();
    _garland.hidden = !wantGarland;
    CLDNewYearApplySnowCap(_miniCard, 15, 7.5, wantFrost);
    CLDNewYearApplySnowCap(_miniTab, 15, 5.5, wantFrost);

    if (!CGSizeEqualToSize(_builtSize, self.bounds.size) || _builtSnow != wantSnow || _builtPal != CLDNewYearPaletteIndex()) {
        _builtSize = self.bounds.size;
        _builtSnow = wantSnow;
        _builtPal = CLDNewYearPaletteIndex();
        [_snow removeFromSuperlayer];
        _snow = nil;
        if (wantSnow && self.bounds.size.width > 40) {
            _snow = CLDNewYearMakeSnowLayer(self.bounds, CLDNewYearSnowDensity());
            _snow.zPosition = 50;
            [self.layer addSublayer:_snow];
        }
    }
}
@end

UIView *CLDNewYearMakeLivePreviewView(void) {
    return [[CLDNewYearPreviewBox alloc] initWithFrame:CGRectZero];
}

#pragma mark - Global Non-Interactive TikTok Overlay (Garland + Snowfall)

@interface CLDNewYearPassthroughWindow : UIWindow
@end

@implementation CLDNewYearPassthroughWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil;   // NEVER intercepts a single tap, swipe, or gesture!
}
@end

@interface CLDNewYearOverlayVC : UIViewController
- (void)syncDecorations;
- (void)pauseSnow:(BOOL)paused;
@end

@implementation CLDNewYearOverlayVC {
    UIView *_garland;
    CAEmitterLayer *_snow;
    NSInteger _lastDensity;
    NSInteger _lastPalette;
    CGSize _lastSize;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    self.view.userInteractionEnabled = NO;
    _lastDensity = -1;
    _lastPalette = -1;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!CGSizeEqualToSize(_lastSize, self.view.bounds.size)) {
        [self syncDecorations];
    }
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self syncDecorations];
}

- (void)pauseSnow:(BOOL)paused {
    if (_snow) _snow.birthRate = paused ? 0.0f : 1.0f;
}

- (void)syncDecorations {
    CGRect b = self.view.bounds;
    if (b.size.width < 40 || b.size.height < 40) return;

    BOOL snowOn = CLDNewYearSnowEnabled();
    BOOL garOn = CLDNewYearGarlandEnabled();
    NSInteger dens = CLDNewYearSnowDensity();
    NSInteger pal = CLDNewYearPaletteIndex();
    CGFloat topInset = self.view.safeAreaInsets.top;
    CGFloat wantGarY = topInset >= 44.0 ? (topInset - 14.0) : MAX(0, topInset - 4.0);
    BOOL garMoved = _garland && fabs(_garland.frame.origin.y - wantGarY) > 1.0;

    if (!garOn) {
        [_garland removeFromSuperview];
        _garland = nil;
    } else if (!_garland || _lastPalette != pal || !CGSizeEqualToSize(_lastSize, b.size) || garMoved) {
        [_garland removeFromSuperview];
        _garland = CLDNewYearMakeGarlandView(CGRectMake(0, wantGarY, b.size.width, 38), 13, NO);
        [self.view addSubview:_garland];
    }

    if (!snowOn) {
        [_snow removeFromSuperlayer];
        _snow = nil;
    } else if (!_snow || _lastDensity != dens || !CGSizeEqualToSize(_lastSize, b.size)) {
        [_snow removeFromSuperlayer];
        _snow = CLDNewYearMakeSnowLayer(b, dens);
        [self.view.layer insertSublayer:_snow atIndex:0];
    }

    _lastDensity = dens;
    _lastPalette = pal;
    _lastSize = b.size;
}
@end

static CLDNewYearPassthroughWindow *gOverlayWin = nil;
static CLDNewYearOverlayVC *gOverlayVC = nil;

void CLDNewYearRefreshGlobalOverlay(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL active = CLDNewYearEnabled() && (CLDNewYearSnowEnabled() || CLDNewYearGarlandEnabled());
        if (!active) {
            if (gOverlayWin) {
                gOverlayWin.hidden = YES;
                gOverlayWin.rootViewController = nil;
                gOverlayWin = nil;
                gOverlayVC = nil;
            }
            return;
        }
        UIWindowScene *scene = nil;
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if ([s isKindOfClass:UIWindowScene.class]) {
                scene = (UIWindowScene *)s;
                if (s.activationState == UISceneActivationStateForegroundActive) break;
            }
        }
        if (!scene) return;
        if (!gOverlayWin || gOverlayWin.windowScene != scene) {
            gOverlayWin.hidden = YES;
            gOverlayWin = [[CLDNewYearPassthroughWindow alloc] initWithWindowScene:scene];
            gOverlayWin.windowLevel = UIWindowLevelStatusBar - 1;
            gOverlayWin.backgroundColor = UIColor.clearColor;
            gOverlayWin.userInteractionEnabled = NO;
            gOverlayVC = [CLDNewYearOverlayVC new];
            gOverlayWin.rootViewController = gOverlayVC;
        }
        gOverlayWin.hidden = NO;
        [gOverlayVC syncDecorations];
    });
}

#pragma mark - Double-Tap Festive Snow Burst Hook

%hook AWEPlayInteractionViewController
- (void)handleDoubleClick:(UITapGestureRecognizer *)g {
    %orig;
    @try {
        if (CLDNewYearEnabled() && CLDNewYearFXEnabled() && [g isKindOfClass:UIGestureRecognizer.class]) {
            UIView *v = g.view;
            if (v) CLDNewYearBurstAtPoint(v, [g locationInView:v]);
        }
    } @catch (__unused NSException *e) {}
}
%end

%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("AWEPlayInteractionViewController")) %init;
    void (^sync)(NSNotification *) = ^(__unused NSNotification *n) { CLDNewYearRefreshGlobalOverlay(); };
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:CLDDesignDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:sync];
    [nc addObserverForName:CLDNewYearDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:sync];
    [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:sync];
    [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        CLDNewYearRefreshGlobalOverlay();
        [gOverlayVC pauseSnow:NO];
    }];
    [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        [gOverlayVC pauseSnow:YES];
        if (gOverlayWin) gOverlayWin.hidden = YES;   // pause GPU emitter while backgrounded
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.65 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDNewYearRefreshGlobalOverlay();
    });
}
