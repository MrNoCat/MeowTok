// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDTheme — the single source of design tokens for the UIKit side.
// Mirrors design/styleguide.html and docs/02-design-system.md.
// Colours derive from the current accent (CLDSettings); surfaces derive
// from the current mode (Material You / Liquid Blur).
#import <UIKit/UIKit.h>
#import "CLDSettings.h"

// 0.85 design systems (design.style, owner: «две альтернативы Material 3»). Only the LOOK changes: every
// control keeps its frame, hit area and action whatever the style.
typedef NS_ENUM(NSInteger, CLDDesign) {
    CLDDesignMaterial = 0,   // Material 3 — tonal accent surfaces (the look up to 0.84)
    CLDDesignGlass    = 1,   // Liquid Glass — Apple's glass (UIGlassEffect on iOS 26+, a live material before)
    CLDDesignNothing  = 2,   // Nothing UI — monochrome, dot-matrix type, hairlines, crisp motion
    CLDDesignNewYear  = 3,   // New Year — winter night palette, snowfall, garland, frost & snowdrifts
};
FOUNDATION_EXPORT NSString * const CLDDesignDidChangeNotification;

@interface CLDTheme : NSObject

+ (instancetype)shared;          // follows CLDSettings.mode / .accent

@property (nonatomic, readonly) CLDMode   mode;
@property (nonatomic, readonly) CLDAccent accent;

// Colours (recomputed from the current accent/mode)
@property (nonatomic, readonly) UIColor *bg;            // deepest background
@property (nonatomic, readonly) UIColor *glow;          // accent glow over bg
@property (nonatomic, readonly) UIColor *surface;       // card (Material) fill
@property (nonatomic, readonly) UIColor *surface2;      // row fill
@property (nonatomic, readonly) UIColor *accentBright;  // selection, progress, active icon
@property (nonatomic, readonly) UIColor *accentPillBg;  // pale pill fill
@property (nonatomic, readonly) UIColor *accentPillFg;  // text on pale pill / icon glyph
@property (nonatomic, readonly) UIColor *textPrimary;
@property (nonatomic, readonly) UIColor *textMuted;
@property (nonatomic, readonly) UIColor *hairline;

// Metrics
@property (nonatomic, readonly) CGFloat cardRadius;     // 26
@property (nonatomic, readonly) CGFloat groupRadius;    // 18
@property (nonatomic, readonly) CGFloat rowHeight;      // 58
@property (nonatomic, readonly) CGFloat chipSize;       // 40

// Type (display = SF Pro Rounded, body = SF Pro Text)
- (UIFont *)displayFontOfSize:(CGFloat)size weight:(UIFontWeight)weight;
- (UIFont *)bodyFontOfSize:(CGFloat)size weight:(UIFontWeight)weight;

// true when Liquid Blur is active (use UIVisualEffectView surfaces)
@property (nonatomic, readonly) BOOL usesBlur;

// Design system (0.85)
@property (nonatomic, readonly) CLDDesign design;
@property (nonatomic, readonly) NSString *designName;      // «Material 3» / «Liquid Glass» / «Nothing UI»
@property (nonatomic, readonly) BOOL nothingLight;         // Nothing UI follows the light / dark appearance
@property (nonatomic, readonly) UIColor *controlOn;        // a filled control (switch on, chosen chip)
@property (nonatomic, readonly) UIColor *controlOnFg;      // its glyph / text
@property (nonatomic, readonly) UIColor *nothingRed;       // Nothing's single signal colour
+ (BOOL)hasNativeGlass;                                    // UIGlassEffect (iOS 26+)
// A glass material: Apple's own Liquid Glass where the system has it (regular or clear, tinted,
// interactive), the system's thinnest live material elsewhere. Never an opaque fill.
+ (UIVisualEffect *)glassEffectTint:(UIColor *)tint clear:(BOOL)clear interactive:(BOOL)interactive;
// Dot-matrix lettering (Nothing UI): the text rasterised on a dot grid, `rows` dots tall.
+ (UIImage *)dotMatrixText:(NSString *)text height:(CGFloat)height color:(UIColor *)color;
// Text written for Material 3 («капсула Material 3…») in the style now chosen.
+ (NSString *)styled:(NSString *)text;

// Hex helper (e.g. 0xA7E8B0)
+ (UIColor *)colorFromHex:(uint32_t)hex;
+ (UIColor *)colorFromHex:(uint32_t)hex alpha:(CGFloat)alpha;

// accent.saturation slider (0.0…2.0, default 1.0) and the helper that applies it.
+ (CGFloat)accentSaturation;
+ (UIColor *)adjustSaturation:(UIColor *)c by:(CGFloat)factor;

@end

// 0.84: a live accent (adaptive interface / mood mode) overrides the chosen one while set; nil clears.
FOUNDATION_EXPORT void CLDThemeSetLiveAccent(UIColor *c);
FOUNDATION_EXPORT UIColor *CLDThemeLiveAccent(void);
