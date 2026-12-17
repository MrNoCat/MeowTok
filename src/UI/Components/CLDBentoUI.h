// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// CLDBentoUI — Expressive Bento design-system components for MeowTok settings.
// Generous proportions, bold typography, giant stylized watermarks, Konata wave art,
// and full adaptation across Material 3, Liquid Glass, Nothing UI and New Year themes.
#import <UIKit/UIKit.h>
#import "CLDTheme.h"

NS_ASSUME_NONNULL_BEGIN

// MARK: - Top Quick-Links Pill Bar (Канал | Патчер | GitHub)
@interface CLDBentoQuickLinksBar : UIView
- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items onTap:(void (^)(NSUInteger idx))onTap;
@end

// MARK: - Expressive 2-Column Bento Quick-Toggle Tile
// Used in Home 2×2 Quick Grid (Призрак, Автоогонёк, Удалённые сообщения, Конаты)
// and in Feed & Video (Без рекламы, Анти-HDR).
typedef NS_ENUM(NSInteger, CLDBentoTileArt) {
    CLDBentoTileArtScallopSymbol = 0, // giant SF Symbol inside scalloped ring watermark
    CLDBentoTileArtKonataWave,        // 3 Konata sprites bobbing along an accent sine wave
    CLDBentoTileArtCrossedAds,        // giant crossed-out "Ads" badge watermark
    CLDBentoTileArtSunBurst,          // giant radiant sun/flash watermark
};

@interface CLDBentoQuickToggleTile : UIControl
@property (nonatomic, copy, nullable) void (^onToggle)(BOOL on);
@property (nonatomic, copy, nullable) void (^onTapCard)(void);
@property (nonatomic, assign) BOOL on;
- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(nullable NSString *)subtitle
                       symbol:(NSString *)symbol
                          art:(CLDBentoTileArt)art
                           on:(BOOL)on
              subtleActiveFill:(BOOL)subtleActiveFill
                  toggleOnLeft:(BOOL)toggleOnLeft;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
- (void)updateSubtitle:(nullable NSString *)subtitle;
@end

// MARK: - Inline Appearance Widget («Оформление» with scalloped Aa, 5 gradient swatches & theme pills)
@interface CLDBentoAppearanceCard : UIView
@property (nonatomic, copy, nullable) void (^onTapFont)(void);
@property (nonatomic, copy, nullable) void (^onTapGear)(void);
@property (nonatomic, copy, nullable) void (^onPickAccent)(CLDAccent accent);
@property (nonatomic, copy, nullable) void (^onPickDesign)(CLDDesign design);
- (instancetype)initWithCurrentAccent:(CLDAccent)accent currentDesign:(CLDDesign)design;
@end

// MARK: - Expressive Bento Section Card (Asymmetric Bento Grid, Konata Banner & Compact Cards)
typedef NS_ENUM(NSInteger, CLDBentoTone) {
    CLDBentoToneProfileDeep = 0,  // deep rich accent-navy (tall left Profile card)
    CLDBentoToneHeroAccent,       // bright pastel accent surface + dark text (Feed & Video)
    CLDBentoToneChatsIndigo,      // complementary deep indigo/violet (Chats)
    CLDBentoToneFunPastel,        // soft pastel lavender/accent banner + Konata wave (Fun / Приколы)
    CLDBentoToneDark,             // dark tonal surface (Privacy, Badges, Export, Diagnostics, About)
    CLDBentoToneGold,             // golden ribbon (Admin Panel)
};

typedef NS_ENUM(NSInteger, CLDBentoCardLayout) {
    CLDBentoCardLayoutTallLeft = 0,    // tall left column card (244 pt) with giant top-right scalloped watermark
    CLDBentoCardLayoutStackRight,      // stacked right column card (117 pt) with giant right watermark
    CLDBentoCardLayoutFunBanner,       // full-width pastel banner (108 pt) with Konata wave sprites on right
    CLDBentoCardLayoutGrid,            // 2-col card (124 pt) with giant watermark (left or right)
    CLDBentoCardLayoutCompactGrid,     // 2-col "Другое" card (108 pt) with giant corner watermark + bold title
    CLDBentoCardLayoutRibbon,          // full-width sleek row (70 pt) with icon chip + chevron
};

@interface CLDBentoSectionCard : UIControl
@property (nonatomic, copy, nullable) void (^onTap)(void);
- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(nullable NSString *)subtitle
                       symbol:(NSString *)symbol
                         tone:(CLDBentoTone)tone
                       layout:(CLDBentoCardLayout)layout
                   alignRight:(BOOL)alignRight
                 scallopArt:(BOOL)scallopArt;
@end

// MARK: - Feed & Video Live Mini-Preview Card
@interface CLDBentoFeedHeroCard : UIView
- (instancetype)initWithAmbient:(BOOL)ambient
                        hideAds:(BOOL)hideAds
                   sponsorBlock:(BOOL)sponsorBlock
                      downloads:(BOOL)downloads;
- (void)updateAmbient:(BOOL)ambient
              hideAds:(BOOL)hideAds
         sponsorBlock:(BOOL)sponsorBlock
            downloads:(BOOL)downloads;
@end

// MARK: - Split Action Card (Streak: «Кому? / 3 из 4» & «Время / Любое»)
@interface CLDBentoActionCard : UIControl
@property (nonatomic, copy, nullable) void (^onTap)(void);
- (instancetype)initWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                         value:(NSString *)value;
@end

// MARK: - Unified Master Toggle Card (Function subpage top switch)
@interface CLDBentoMasterToggleCard : UIControl
@property (nonatomic, copy, nullable) void (^onToggle)(BOOL on);
@property (nonatomic, assign) BOOL on;
- (instancetype)initWithTitleOn:(NSString *)titleOn
                       titleOff:(NSString *)titleOff
                       subtitle:(nullable NSString *)subtitle
                             on:(BOOL)on;
- (instancetype)initWithTitleOn:(NSString *)titleOn
                       titleOff:(NSString *)titleOff
                       subtitle:(nullable NSString *)subtitle
                         symbol:(nullable NSString *)symbol
                             on:(BOOL)on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

// MARK: - Search Empty State Card
@interface CLDBentoSearchEmptyView : UIView
- (instancetype)initWithOnReset:(void (^)(void))onReset;
- (void)updateQuery:(NSString *)query;
@end

NS_ASSUME_NONNULL_END
