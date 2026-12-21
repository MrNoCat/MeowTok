// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"
#import "CLDLoc.h"
#import <objc/message.h>
#import "CLDFontHook.h"

// Per-accent token table — identical values to the HTML styleguide.
typedef struct {
    uint32_t accentBright, pillBg, pillFg, bg0, surface, surface2;
} CLDAccentTokens;

static uint32_t CLDHexHSB(CGFloat h, CGFloat s, CGFloat b) {
    CGFloat r = 0, g = 0, bl = 0, al = 1;
    [[UIColor colorWithHue:h saturation:MIN(MAX(s, 0), 1) brightness:MIN(MAX(b, 0), 1) alpha:1] getRed:&r green:&g blue:&bl alpha:&al];
    return ((uint32_t)lround(r * 255) << 16) | ((uint32_t)lround(g * 255) << 8) | (uint32_t)lround(bl * 255);
}

// A full token set grown from one colour: same hue everywhere, tones like the presets.
static CLDAccentTokens TokensFromColor(UIColor *c) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [c getHue:&h saturation:&s brightness:&b alpha:&a];
    // A grey pick stays grey: forcing a minimum saturation onto its (meaningless) hue
    // turned the top-row greys of the picker purple.
    BOOL grey = s < 0.08;
    if (grey) s = 0;
    // 2.1.16: black pick keeps deep black pages/surfaces while using a legible light silver-white accentBright
    // so switches, icons, and active buttons never disappear black-on-black.
    if (grey && b < 0.15) return (CLDAccentTokens){ 0xEBEBEB, 0x2A2A2A, 0xFFFFFF, 0x000000, 0x0E0E0E, 0x161616 };
    return (CLDAccentTokens){ CLDHexHSB(h, grey ? 0 : MAX(s, 0.25), MAX(b, 0.6)), CLDHexHSB(h, s * 0.32, 0.95), CLDHexHSB(h, MIN(1, s + 0.2), 0.24),
                              CLDHexHSB(h, s * 0.45, 0.07), CLDHexHSB(h, s * 0.38, 0.13), CLDHexHSB(h, s * 0.34, 0.17) };
}

static CLDAccentTokens CustomTokens(void) {
    static NSString *lastRaw;
    static CLDAccentTokens lastTok;
    static BOOL hasLast;
    id v = [CLDSettings.shared objectForKey:@"accent.custom"];
    NSString *s = [v isKindOfClass:NSString.class] ? (NSString *)v : @"";
    if (hasLast && [lastRaw isEqualToString:s]) return lastTok;
    unsigned hex = 0xA78BFA;
    NSString *clean = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([clean hasPrefix:@"#"]) clean = [clean substringFromIndex:1];
    if ([clean hasPrefix:@"0x"] || [clean hasPrefix:@"0X"]) clean = [clean substringFromIndex:2];
    if (clean.length) [[NSScanner scannerWithString:clean] scanHexInt:&hex];
    lastRaw = [s copy];
    lastTok = TokensFromColor([CLDTheme colorFromHex:hex]);
    hasLast = YES;
    return lastTok;
}

// 0.84: a LIVE accent (adaptive interface: the colour on screen; mood mode: the chosen vibe) wins
// over the chosen one while it is set. Set from the main thread only.
static UIColor *gLiveAccent;
static CLDAccentTokens gLiveTokens;
void CLDThemeSetLiveAccent(UIColor *c) {
    gLiveAccent = c;
    if (c) gLiveTokens = TokensFromColor(c);
}
UIColor *CLDThemeLiveAccent(void) { return gLiveAccent; }

static CLDAccentTokens ThemeTokens(void);

static CLDAccentTokens TokensFor(CLDAccent a) {
    if (gLiveAccent) return gLiveTokens;
    switch (a) {
        case CLDAccentTheme:  return ThemeTokens();
        case CLDAccentCustom: return CustomTokens();
        case CLDAccentPurple: return (CLDAccentTokens){0xD9C2F0,0xE3D2F3,0x2C1C40,0x110C18,0x1D1626,0x241C2F};
        case CLDAccentBlue:   return (CLDAccentTokens){0xA9D7F0,0xCBE6F6,0x103142,0x09121A,0x13212B,0x182A35};
        case CLDAccentAmber:  return (CLDAccentTokens){0xE8CE9A,0xEBD9AF,0x3A2C12,0x140F07,0x211A0F,0x2A2214};
        // MeowTok signature lavender-violet palette by m3owmeres.
        case CLDAccentCloud:  return (CLDAccentTokens){0xA78BFA,0xD8B4FE,0x1E1033,0x0A0812,0x141022,0x1E1833};
        // 2.1.4: graphite — a near-black grey; light enough to read as an accent on dark pages, no hue.
        case CLDAccentGraphite: return (CLDAccentTokens){0x8B8F96,0xC9CCD1,0x1C1E22,0x0A0A0B,0x151618,0x1D1E21};
        case CLDAccentGreen:
        default:              return (CLDAccentTokens){0xA7E8B0,0xC7E8B6,0x15331C,0x0A140D,0x16241B,0x1C2D22};
    }
}


#pragma mark - Custom Material 3 theme (0.70)

// «Своя тема (M3)» (accent = CLDAccentTheme): a theme file the user imports — docs/custom-theme.md.
// Kept in settings as theme.custom, already normalised to these keys (all "#RRGGBB", outline
// "#RRGGBBAA"): name, primary, primaryContainer, onPrimaryContainer, background, surface,
// surfaceVariant, onSurface, onSurfaceVariant, outline, card, group.
static NSDictionary *CLDThemeDict(void) {
    id v = [CLDSettings.shared objectForKey:@"theme.custom"];
    return [v isKindOfClass:NSDictionary.class] ? v : nil;
}

// "#RGB" / "#RRGGBB" / "#RRGGBBAA" (or without «#») → rgb + alpha. NO for anything else.
static BOOL CLDParseHex(id v, uint32_t *rgb, CGFloat *alpha) {
    if (![v isKindOfClass:NSString.class]) return NO;
    NSString *s = [[(NSString *)v stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] uppercaseString];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if ([s hasPrefix:@"0X"]) s = [s substringFromIndex:2];
    NSCharacterSet *bad = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEF"] invertedSet];
    if (!s.length || [s rangeOfCharacterFromSet:bad].location != NSNotFound) return NO;
    if (s.length == 3) s = [NSString stringWithFormat:@"%C%C%C%C%C%C", [s characterAtIndex:0], [s characterAtIndex:0],
                            [s characterAtIndex:1], [s characterAtIndex:1], [s characterAtIndex:2], [s characterAtIndex:2]];
    if (s.length != 6 && s.length != 8) return NO;
    unsigned long long x = 0;
    [[NSScanner scannerWithString:s] scanHexLongLong:&x];
    if (s.length == 8) { if (rgb) *rgb = (uint32_t)(x >> 8); if (alpha) *alpha = (x & 0xFF) / 255.0; }
    else { if (rgb) *rgb = (uint32_t)x; if (alpha) *alpha = 1; }
    return YES;
}

static uint32_t CLDThemeRGB(NSString *key, uint32_t fallback) {
    uint32_t c = fallback;
    return CLDParseHex(CLDThemeDict()[key], &c, NULL) ? c : fallback;
}

static CLDAccentTokens ThemeTokens(void) {
    CLDAccentTokens d = TokensFor(CLDAccentCloud);
    return (CLDAccentTokens){ CLDThemeRGB(@"primary", d.accentBright), CLDThemeRGB(@"primaryContainer", d.pillBg),
                              CLDThemeRGB(@"onPrimaryContainer", d.pillFg), CLDThemeRGB(@"background", d.bg0),
                              CLDThemeRGB(@"surface", d.surface), CLDThemeRGB(@"surfaceVariant", d.surface2) };
}

NSString * const CLDDesignDidChangeNotification = @"CLDDesignDidChangeNotification";

static CLDDesign CLDDesignNow(void) {
    if (CLDNewYearEnabled()) return CLDDesignNewYear;
    NSInteger v = [CLDSettings.shared integerForKey:@"design.style"];
    return v >= 0 && v <= 3 ? (CLDDesign)v : CLDDesignMaterial;
}

// Nothing UI: light or dark, as TikTok / iOS show it now.
static BOOL CLDAppearanceLight(void) {
    UIUserInterfaceStyle st = UIUserInterfaceStyleUnspecified;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) st = w.traitCollection.userInterfaceStyle;
    }
    if (st == UIUserInterfaceStyleUnspecified) st = UIScreen.mainScreen.traitCollection.userInterfaceStyle;
    return st == UIUserInterfaceStyleLight;
}

@implementation CLDTheme

+ (instancetype)shared {
    static CLDTheme *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [CLDTheme new]; });
    return t;
}

- (CLDMode)mode     { return CLDSettings.shared.mode; }
- (CLDAccent)accent { return CLDSettings.shared.accent; }
// Style (app.style, owner 0.42): 0 Material 3 (default), 1 Liquid Glass — iOS 26 only, where
// UIGlassEffect exists; older systems stay Material 3 whatever the setting says.
- (BOOL)usesBlur    { return CLDDesignNow() == CLDDesignGlass; }
- (CLDDesign)design { return CLDDesignNow(); }
- (NSString *)designName {
    switch (CLDDesignNow()) {
        case CLDDesignGlass: return @"Liquid Glass";
        case CLDDesignNothing: return @"Nothing UI";
        case CLDDesignNewYear: return CLDL(@"Новый год");
        default: return @"MeowTok";
    }
}
- (BOOL)nothingLight { return CLDDesignNow() == CLDDesignNothing && CLDAppearanceLight(); }
- (UIColor *)nothingRed { return [CLDTheme colorFromHex:0xD71921]; }
- (UIColor *)controlOn {
    if (CLDDesignNow() == CLDDesignNothing) return self.textPrimary;   // monochrome: ink on paper
    return self.accentBright;
}
- (UIColor *)controlOnFg {
    if (CLDDesignNow() == CLDDesignNothing) return self.bg;
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if ([self.accentBright getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
        if (lum < 0.52) return UIColor.whiteColor;
    }
    return CLDDesignNow() == CLDDesignGlass ? [CLDTheme colorFromHex:0x0A0A0C] : self.bg;
}

+ (BOOL)hasNativeGlass { return NSClassFromString(@"UIGlassEffect") != nil; }

+ (UIVisualEffect *)glassEffectTint:(UIColor *)tint clear:(BOOL)clear interactive:(BOOL)interactive {
    Class g = NSClassFromString(@"UIGlassEffect");
    if (g) {
        UIVisualEffect *e = nil;
        SEL withStyle = NSSelectorFromString(@"effectWithStyle:");
        if ([g respondsToSelector:withStyle]) e = ((UIVisualEffect *(*)(id, SEL, NSInteger))objc_msgSend)(g, withStyle, clear ? 1 : 0);
        if (!e) e = [g new];
        SEL setInteractive = NSSelectorFromString(@"setInteractive:"), setTint = NSSelectorFromString(@"setTintColor:");
        if ([e respondsToSelector:setInteractive]) ((void (*)(id, SEL, BOOL))objc_msgSend)(e, setInteractive, interactive);
        if (tint && [e respondsToSelector:setTint]) ((void (*)(id, SEL, id))objc_msgSend)(e, setTint, tint);
        if (e) return e;
    }
    return [UIBlurEffect effectWithStyle:clear ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemThinMaterialDark];
}

+ (UIImage *)dotMatrixText:(NSString *)text height:(CGFloat)height color:(UIColor *)color {
    if (!text.length || height < 4 || !color) return nil;
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 120; });
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    NSString *key = [NSString stringWithFormat:@"%@|%.1f|%.2f%.2f%.2f%.2f", text, height, r, g, b, a];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    // The text at 11 px cap height in a small bitmap; every lit cell becomes one round dot.
    const int rows = 13;
    UIFont *f = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
    NSDictionary *at = @{ NSFontAttributeName: f, NSForegroundColorAttributeName: UIColor.whiteColor, NSKernAttributeName: @1.2 };
    CGSize ts = [text sizeWithAttributes:at];
    int cols = (int)ceil(ts.width) + 2;
    if (cols < 2 || cols > 1200) return nil;
    uint8_t *px = calloc((size_t)cols * rows, 1);
    if (!px) return nil;
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceGray();
    CGContextRef cx = CGBitmapContextCreate(px, cols, rows, 8, cols, sp, kCGImageAlphaNone);
    CGColorSpaceRelease(sp);
    if (!cx) { free(px); return nil; }
    UIGraphicsPushContext(cx);
    CGContextTranslateCTM(cx, 0, rows);
    CGContextScaleCTM(cx, 1, -1);
    CGContextSetShouldAntialias(cx, YES);
    [text drawAtPoint:CGPointMake(1, (rows - f.lineHeight) / 2.0 + 0.5) withAttributes:at];
    UIGraphicsPopContext();
    CGContextRelease(cx);
    CGFloat cell = height / rows;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(cols * cell, height) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGContextRef ctx = c.CGContext;
        CGContextSetFillColorWithColor(ctx, color.CGColor);
        for (int y = 0; y < rows; y++) for (int x = 0; x < cols; x++) {
            uint8_t v = px[y * cols + x];
            if (v < 110) continue;
            CGFloat d = cell * (v > 200 ? 0.82 : 0.62);
            CGContextFillEllipseInRect(ctx, CGRectMake(x * cell + (cell - d) / 2, y * cell + (cell - d) / 2, d, d));
        }
    }];
    free(px);
    if (img) [cache setObject:img forKey:key];
    return img;
}

+ (NSString *)styled:(NSString *)text {
    if (![text isKindOfClass:NSString.class] || CLDDesignNow() == CLDDesignMaterial) return text;
    NSString *name = CLDTheme.shared.designName;
    for (NSString *m in @[@"Material 3", @"Material You", @"Material", @"M3"])
        text = [text stringByReplacingOccurrencesOfString:m withString:name];
    return text;
}

#pragma mark - Colours

// accent.saturation (0.0…2.0, default 1.0): a slider that scales the chroma of the accent
// colour. 1.0 keeps the preset exactly; below desaturates toward grey, above boosts.
+ (CGFloat)accentSaturation {
    id v = [CLDSettings.shared objectForKey:@"accent.saturation"];
    if (![v respondsToSelector:@selector(doubleValue)]) return 1.0;
    CGFloat f = [v doubleValue];
    return MIN(2.0, MAX(0.0, f));
}

+ (UIColor *)adjustSaturation:(UIColor *)c by:(CGFloat)factor {
    if (factor == 1.0 || !c) return c;
    CGFloat h = 0, s = 0, b = 0, a = 1;
    if (![c getHue:&h saturation:&s brightness:&b alpha:&a]) return c;
    return [UIColor colorWithHue:h saturation:MIN(1.0, MAX(0.0, s * factor)) brightness:b alpha:a];
}

// Nothing UI: black / white and greys only (the accent still colours TikTok — «Цвета TikTok под акцент»).
// Liquid Glass: translucent whites over the page; the glass itself is a material (CLDSurfaceView).
- (UIColor *)bg {
    if (CLDDesignNow() == CLDDesignNewYear) return [CLDTheme colorFromHex:CLDNewYearCurrentPalette().bg0];
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0xF2F2F2 : 0x000000];
    return [CLDTheme colorFromHex:TokensFor(self.accent).bg0];
}
- (UIColor *)surface {
    if (CLDDesignNow() == CLDDesignNewYear) return [CLDTheme colorFromHex:CLDNewYearCurrentPalette().surface];
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0xFFFFFF : 0x0F0F0F];
    if (CLDDesignNow() == CLDDesignGlass) return [UIColor colorWithWhite:1 alpha:0.09];
    return [CLDTheme colorFromHex:TokensFor(self.accent).surface];
}
- (UIColor *)surface2 {
    if (CLDDesignNow() == CLDDesignNewYear) return [CLDTheme colorFromHex:CLDNewYearCurrentPalette().surface2];
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0xE8E8E8 : 0x1C1C1C];
    if (CLDDesignNow() == CLDDesignGlass) return [UIColor colorWithWhite:1 alpha:0.13];
    return [CLDTheme colorFromHex:TokensFor(self.accent).surface2];
}
- (UIColor *)accentBright {
    if (CLDDesignNow() == CLDDesignNewYear) return [CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent];
    return [CLDTheme adjustSaturation:[CLDTheme colorFromHex:TokensFor(self.accent).accentBright] by:[CLDTheme accentSaturation]];
}
- (UIColor *)accentPillBg {
    if (CLDDesignNow() == CLDDesignNewYear) return [CLDTheme colorFromHex:CLDNewYearCurrentPalette().pillBg];
    return [CLDTheme adjustSaturation:[CLDTheme colorFromHex:TokensFor(self.accent).pillBg] by:[CLDTheme accentSaturation]];
}
- (UIColor *)accentPillFg {
    if (CLDDesignNow() == CLDDesignNewYear) return [CLDTheme colorFromHex:CLDNewYearCurrentPalette().pillFg];
    return [CLDTheme adjustSaturation:[CLDTheme colorFromHex:TokensFor(self.accent).pillFg] by:[CLDTheme accentSaturation]];
}
- (UIColor *)glow {
    if (CLDDesignNow() == CLDDesignNewYear) return [[CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent] colorWithAlphaComponent:0.26];
    if (CLDDesignNow() == CLDDesignNothing) return UIColor.clearColor;
    return [[CLDTheme colorFromHex:TokensFor(self.accent).accentBright] colorWithAlphaComponent:CLDDesignNow() == CLDDesignGlass ? 0.45 : 0.20];
}
- (BOOL)themed            { return self.accent == CLDAccentTheme && CLDThemeDict() != nil; }
- (UIColor *)textPrimary  {
    if (CLDDesignNow() == CLDDesignNewYear) return [CLDTheme colorFromHex:CLDNewYearCurrentPalette().textPrimary];
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0x0A0A0A : 0xF5F5F5];
    if (CLDDesignNow() == CLDDesignGlass) return [CLDTheme colorFromHex:0xFFFFFF];
    return [CLDTheme colorFromHex:self.themed ? CLDThemeRGB(@"onSurface", 0xECF3EE) : 0xECF3EE];
}
- (UIColor *)textMuted    {
    if (CLDDesignNow() == CLDDesignNewYear) return [CLDTheme colorFromHex:CLDNewYearCurrentPalette().textMuted];
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0x5E5E5E : 0x9A9A9A];
    if (CLDDesignNow() == CLDDesignGlass) return [UIColor colorWithWhite:1 alpha:0.72];
    return [CLDTheme colorFromHex:self.themed ? CLDThemeRGB(@"onSurfaceVariant", 0x9FB2A6) : 0x9FB2A6];
}
- (UIColor *)hairline {
    if (CLDDesignNow() == CLDDesignNewYear) return [[CLDTheme colorFromHex:CLDNewYearCurrentPalette().accent] colorWithAlphaComponent:0.24];
    if (CLDDesignNow() == CLDDesignNothing) return CLDAppearanceLight() ? [UIColor colorWithWhite:0 alpha:0.14] : [UIColor colorWithWhite:1 alpha:0.16];
    if (CLDDesignNow() == CLDDesignGlass) return [UIColor colorWithWhite:1 alpha:0.22];
    uint32_t c = 0xFFFFFF; CGFloat a = 0.07;
    if (self.themed && CLDParseHex(CLDThemeDict()[@"outline"], &c, &a)) return [CLDTheme colorFromHex:c alpha:a];
    return [UIColor colorWithWhite:1 alpha:0.07];
}

#pragma mark - Metrics

- (CGFloat)cardRadius  {
    if (CLDDesignNow() == CLDDesignNothing) return 18;
    if (CLDDesignNow() == CLDDesignGlass) return 30;
    id v = self.themed ? CLDThemeDict()[@"card"] : nil;
    return [v respondsToSelector:@selector(doubleValue)] ? MIN(40.0, MAX(0.0, [v doubleValue])) : 26; }
- (CGFloat)groupRadius {
    if (CLDDesignNow() == CLDDesignNothing) return 12;
    if (CLDDesignNow() == CLDDesignGlass) return 22;
    id v = self.themed ? CLDThemeDict()[@"group"] : nil;
    return [v respondsToSelector:@selector(doubleValue)] ? MIN(40.0, MAX(0.0, [v doubleValue])) : 18; }
- (CGFloat)rowHeight   { return 58; }
- (CGFloat)chipSize    { return 40; }

#pragma mark - Type

// Bounded Dynamic Type scale factor (0.90x .. 1.20x) so iOS Text Size preferences improve readability
// across all settings screens without overflowing compact Bento tiles or segmented controls.
static CGFloat CLDDynamicTypeScale(void) {
    CGFloat base = 17.0;
    CGFloat scaled = [[UIFontMetrics defaultMetrics] scaledValueForValue:base];
    CGFloat ratio = scaled / base;
    if (fabs(ratio - 1.0) < 0.03) return 1.0;
    return MAX(0.90, MIN(1.20, ratio));
}

- (UIFont *)displayFontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    CGFloat sz = round(size * CLDDynamicTypeScale() * 2.0) * 0.5;
    UIFont *mod = CLDModFont(sz, weight);   // the global font wins everywhere in the mod
    if (mod) return mod;
    UIFont *base = [UIFont systemFontOfSize:sz weight:weight];
    // Nothing UI: the mono grotesk of its system texts; Liquid Glass: SF Pro, as iOS 26 itself.
    if (CLDDesignNow() == CLDDesignNothing) return [UIFont monospacedSystemFontOfSize:sz weight:MIN(weight, UIFontWeightSemibold)];
    if (CLDDesignNow() == CLDDesignGlass) return base;
    UIFontDescriptor *d = [base.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return d ? [UIFont fontWithDescriptor:d size:sz] : base;
}

- (UIFont *)bodyFontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    CGFloat sz = round(size * CLDDynamicTypeScale() * 2.0) * 0.5;
    UIFont *mod = CLDModFont(sz, weight);
    if (mod) return mod;
    UIFont *base = [UIFont systemFontOfSize:sz weight:weight];
    if (CLDDesignNow() == CLDDesignMaterial) {
        UIFontDescriptor *d = [base.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
        if (d) return [UIFont fontWithDescriptor:d size:sz];
    }
    return base;
}

#pragma mark - Hex

+ (UIColor *)colorFromHex:(uint32_t)hex { return [self colorFromHex:hex alpha:1]; }
+ (UIColor *)colorFromHex:(uint32_t)hex alpha:(CGFloat)alpha {
    // -init…, not +colorWithRed… (0.69): the accent tint wraps the factory, and the mod's own exact
    // colours (badge gradients, the red nick colour, swatches) must stay what they are.
    return [[UIColor alloc] initWithRed:((hex >> 16) & 0xFF) / 255.0
                                  green:((hex >>  8) & 0xFF) / 255.0
                                   blue:( hex        & 0xFF) / 255.0
                                  alpha:alpha];
}

@end
