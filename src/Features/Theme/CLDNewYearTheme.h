// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// Detailed New Year UI theme engine: winter palettes, glowing swaying garland,
// 3-layer GPU snowfall, sculpted snowdrifts & frost crystals, ornament badges,
// festive sparkle bursts, and live Appearance preview.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const CLDNewYearDidChangeNotification;

typedef struct {
    uint32_t accent;      // primary festive gold / ice accent
    uint32_t pillBg;      // warm champagne / frost pill fill
    uint32_t pillFg;      // deep pine / midnight ink on pill
    uint32_t bg0;         // deep winter night background
    uint32_t surface;     // card surface
    uint32_t surface2;    // elevated row / pill surface
    uint32_t secondary;   // crimson berry / aurora / warm red accent
    uint32_t frost;       // snow / frost tint
    uint32_t textPrimary;
    uint32_t textMuted;
} CLDNewYearPalette;

BOOL CLDNewYearEnabled(void);
NSInteger CLDNewYearPaletteIndex(void);   // 0 Pine & Gold, 1 Frost & Aurora, 2 Velvet Crimson
CLDNewYearPalette CLDNewYearCurrentPalette(void);
BOOL CLDNewYearSnowEnabled(void);
NSInteger CLDNewYearSnowDensity(void);    // 0 Light, 1 Medium, 2 Blizzard
BOOL CLDNewYearGarlandEnabled(void);
BOOL CLDNewYearFrostEnabled(void);
BOOL CLDNewYearFXEnabled(void);

// Cached crisp vector artwork
UIImage *CLDNewYearSnowflakeImage(CGFloat size, BOOL ornate);
UIImage *CLDNewYearStarImage(CGFloat size, UIColor *color);
UIImage *CLDNewYearSantaHatImage(CGFloat size);
UIImage *CLDNewYearDesignTilePreview(CGSize size);
// Multi-color festive vector icons for the bottom tab bar:
// role 0 = Главная (snowy chalet), 1 = Друзья (friends in Santa hats),
// 2 = Входящие (festive gift-envelope with ribbon bow), 3 = Профиль (Santa-hat profile)
UIImage * _Nullable CLDNewYearTabIcon(NSInteger role, BOOL selected, CGFloat size);

// Sculpted wavy snow cap + frost shimmer attached to the top edge of any card / bar
void CLDNewYearApplySnowCap(UIView *view, CGFloat cornerRadius, CGFloat depth, BOOL enabled);

// Animated GPU garland bar (swaying wire, golden sockets, glowing multi-color bulbs)
UIView *CLDNewYearMakeGarlandView(CGRect frame, NSInteger bulbCount, BOOL compact);

// 3-layer GPU CAEmitterLayer snowfall
CAEmitterLayer *CLDNewYearMakeSnowLayer(CGRect bounds, NSInteger density);

// One-shot festive burst of carved snowflakes & golden stars (on double-tap / like)
void CLDNewYearBurstAtPoint(UIView *host, CGPoint point);

// Live animated New Year preview card for «Оформление»
UIView *CLDNewYearMakeLivePreviewView(void);

// Sync the global non-interactive TikTok overlay (top garland + snowfall)
void CLDNewYearRefreshGlobalOverlay(void);

NS_ASSUME_NONNULL_END
