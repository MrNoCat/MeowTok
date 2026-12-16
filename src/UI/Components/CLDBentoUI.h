// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// CLDBentoUI — Expressive Bento cards, live micro-animations, quick-toggle tiles,
// appearance studio widget, and live feed/streak hero headers in MeowTok style.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, CLDBentoTone) {
    CLDBentoToneDark = 0,         // velvety dark tonal card with subtle accent rim
    CLDBentoToneDeepAccent,       // deep saturated accent-tinted card (e.g. Profile)
    CLDBentoToneBrightAccent,     // luminous pale-accent pill container with dark text (e.g. Feed & Video)
    CLDBentoToneSecondary,        // shifted-hue secondary tonal card (e.g. Chats)
    CLDBentoTonePastelBanner,     // soft luminous pastel banner with animated wave & Konata sprites
    CLDBentoToneGold,             // warm gold-rimmed accent card (e.g. Admin panel)
};

// 3-pill top quick action strip (Канал · Обновления · GitHub).
@interface CLDBentoQuickLinksBar : UIView
- (instancetype)initWithItems:(NSArray<NSDictionary *> *)items onTap:(void (^)(NSInteger index))onTap;
@end

// Expressive Bento quick-toggle card with animated color morph, decorative watermark,
// embedded CLDSealToggle switch, and optional live animated Konata wave micro-scene.
@interface CLDBentoToggleTile : UIControl
@property (nonatomic, assign, getter=isOn) BOOL on;
@property (nonatomic, copy) void (^onToggle)(BOOL on);
@property (nonatomic, copy) void (^onTapCard)(void);
- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
              watermarkSymbol:(NSString *)symbol
                           on:(BOOL)on
                   konataWave:(BOOL)konataWave
              compactTrailing:(BOOL)compact;
- (void)updateSubtitle:(NSString *)subtitle;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

// Expressive «Оформление» Studio Card: scalloped Aa font button, gear button,
// dual-tone gradient accent swatch orbs, and sliding design-system segmented bar.
@interface CLDBentoAppearanceCard : UIView
- (instancetype)initWithSelectedAccentIndex:(NSInteger)accentIdx
                             selectedDesign:(NSInteger)designIdx
                                 onTapFonts:(void (^)(void))onTapFonts
                              onTapSettings:(void (^)(void))onTapSettings
                               onPickAccent:(void (^)(NSInteger accentRow))onPickAccent
                               onPickDesign:(void (^)(NSInteger designIdx))onPickDesign;
@end

// Expressive Bento section tile for the asymmetric «Разделы» & «Другое» grids.
@interface CLDBentoSectionCard : UIControl
@property (nonatomic, copy) NSString *sectionKey;
@property (nonatomic, copy) void (^onTap)(void);
- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
              watermarkSymbol:(NSString *)symbol
                         tone:(CLDBentoTone)tone
                 scallopBadge:(BOOL)scallopBadge
                   konataWave:(BOOL)konataWave
                  alignBottom:(BOOL)alignBottom;
@end

// Live «Лента и видео» preview hero card: mini animated TikTok feed + live status checklist.
@interface CLDBentoFeedHeroCard : UIView
- (instancetype)initWithAmbient:(BOOL)ambient
                        hideAds:(BOOL)hideAds
                   sponsorBlock:(BOOL)sponsor
                      downloads:(BOOL)downloads;
- (void)updateAmbient:(BOOL)ambient hideAds:(BOOL)hideAds sponsorBlock:(BOOL)sponsor downloads:(BOOL)downloads;
@end

// Compact Bento split action card (e.g. «Кому?» / «Время» in Streak).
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
