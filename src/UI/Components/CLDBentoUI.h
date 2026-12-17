// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// CLDBentoUI — Original MeowTok Signature UI components: layered squircle icon badges,
// soft corner glow surfaces, 1+3 quick-access deck, 4-theme visual studio with squircle
// accents, modular category cards with live micro-pills, and unified system dock.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, CLDBentoTone) {
    CLDBentoToneDark = 0,         // velvety dark tonal surface with subtle accent edge
    CLDBentoToneHeroAccent,       // rich featured accent-gradient card (top Feed & Video hero)
    CLDBentoToneSapphire,         // deep cool accent-tinted card (Profile)
    CLDBentoToneViolet,           // complementary shifted-hue tonal card (Chats)
    CLDBentoToneEmerald,          // subtle emerald-tinted security card (Privacy)
    CLDBentoToneAmber,            // warm rose/amber-tinted creative card (Badges / Fun)
    CLDBentoToneGold,             // warm gold-rimmed card (Admin panel)
};

typedef NS_ENUM(NSInteger, CLDBentoCardLayout) {
    CLDBentoCardLayoutGrid = 0,   // balanced 2-column card: icon chip + chevron top, title + subtitle bottom
    CLDBentoCardLayoutHeroWide,   // full-width hero card: icon chip + title/sub top, live status micro-pills bottom
    CLDBentoCardLayoutRibbon,     // compact full-width horizontal ribbon: icon chip left, text center, pill + chevron right
};

// Full-width featured quick-toggle card (e.g., Автоогонёк spotlight row on Home).
@interface CLDBentoSpotlightToggleCard : UIControl
@property (nonatomic, assign, getter=isOn) BOOL on;
@property (nonatomic, copy) void (^onToggle)(BOOL on);
@property (nonatomic, copy) void (^onTapCard)(void);
- (instancetype)initWithTitle:(NSString *)title
                   statusText:(NSString *)statusText
                       symbol:(NSString *)symbol
                           on:(BOOL)on;
- (void)updateStatusText:(NSString *)statusText;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

// MeowTok Signature quick-toggle card: squircle icon badge + soft corner glow + embedded switch.
// compact3Col=YES renders the 3-column Home pill-tile with a tactile bottom switch pill;
// compact3Col=NO renders a 2-column subpage toggle card with CLDSealToggle top-right.
@interface CLDBentoCompactToggleCard : UIControl
@property (nonatomic, assign, getter=isOn) BOOL on;
@property (nonatomic, copy) void (^onToggle)(BOOL on);
@property (nonatomic, copy) void (^onTapCard)(void);
- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                       symbol:(NSString *)symbol
                           on:(BOOL)on
                  compact3Col:(BOOL)compact3Col;
- (void)updateSubtitle:(NSString *)subtitle;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

// Original MeowTok «Стиль и тема» Studio Card: header with Aa & All pills,
// 4-column visual theme mini-cards (Material, Glass, Nothing, New Year),
// and rounded-square (squircle) accent color swatches with checkmark.
@interface CLDBentoAppearanceCard : UIView
- (instancetype)initWithSelectedAccentIndex:(NSInteger)accentIdx
                             selectedDesign:(NSInteger)designIdx
                                 accentName:(NSString *)accentName
                                 onTapFonts:(void (^)(void))onTapFonts
                              onTapSettings:(void (^)(void))onTapSettings
                               onPickAccent:(void (^)(NSInteger accentRow))onPickAccent
                               onPickDesign:(void (^)(NSInteger designIdx))onPickDesign;
@end

// Original MeowTok Signature category card (Grid / HeroWide with live pills / Ribbon).
@interface CLDBentoSectionCard : UIControl
@property (nonatomic, copy) NSString *sectionKey;
@property (nonatomic, copy) void (^onTap)(void);
- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                       symbol:(NSString *)symbol
                         tone:(CLDBentoTone)tone
                       layout:(CLDBentoCardLayout)layout
                    badgeText:(NSString *)badgeText
                   liveBadges:(NSArray<NSDictionary *> *)liveBadges;
@end

// Unified 3-segment iOS Utility Dock (Бэкап | Диагностика | О моде).
@interface CLDBentoSystemDock : UIView
- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items onTap:(void (^)(NSInteger index))onTap;
@end

// Live «Лента и видео» preview card: live status chips left + animated mini MeowTok preview right.
@interface CLDBentoFeedHeroCard : UIView
- (instancetype)initWithAmbient:(BOOL)ambient
                        hideAds:(BOOL)hideAds
                   sponsorBlock:(BOOL)sponsor
                      downloads:(BOOL)downloads;
- (void)updateAmbient:(BOOL)ambient hideAds:(BOOL)hideAds sponsorBlock:(BOOL)sponsor downloads:(BOOL)downloads;
@end

// Split action card (e.g., «Получатели» / «Расписание» in Streak).
@interface CLDBentoActionCard : UIControl
@property (nonatomic, copy) void (^onTap)(void);
- (instancetype)initWithSymbol:(NSString *)symbol title:(NSString *)title value:(NSString *)value;
@end

// Unified master toggle banner for function subpages (uses CLDSealToggle, 4 themes, shadowPath, VoiceOver).
@interface CLDBentoMasterToggleCard : UIControl
@property (nonatomic, assign, getter=isOn) BOOL on;
@property (nonatomic, copy) void (^onToggle)(BOOL on);
- (instancetype)initWithTitleOn:(NSString *)titleOn
                       titleOff:(NSString *)titleOff
                       subtitle:(NSString *)subtitle
                             on:(BOOL)on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

// Empty-state card shown when settings search finds zero matches.
@interface CLDBentoSearchEmptyView : UIView
@property (nonatomic, copy) void (^onReset)(void);
- (instancetype)initWithOnReset:(void (^)(void))onReset;
- (void)updateQuery:(NSString *)query;
@end
