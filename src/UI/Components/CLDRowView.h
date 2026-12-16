// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDRowView — one reusable settings row: scalloped chip + title/subtitle + a
// trailing control (toggle, value+chevron, chevron, or none). Tap via onTap.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, CLDRowTrailing) {
    CLDTrailingNone = 0,
    CLDTrailingChevron,
    CLDTrailingValueChevron,
    CLDTrailingToggle,
};

@interface CLDRowView : UIControl
- (instancetype)initWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                      subtitle:(NSString *)subtitle
                      trailing:(CLDRowTrailing)trailing;
@property (nonatomic, copy)   NSString *value;        // for value+chevron
@property (nonatomic, assign, getter=isOn) BOOL on;   // for toggle
@property (nonatomic, assign) BOOL showSeparator;     // top hairline
@property (nonatomic, copy)   void (^onToggle)(BOOL);
@property (nonatomic, copy)   void (^onTap)(void);
@property (nonatomic, copy)   NSString *detail;       // long-press description (else the subtitle)
@property (nonatomic, readonly) NSString *titleText, *subtitleText;
@property (nonatomic, readonly) NSString *symbolName;   // 2.1.4: for pinned tiles
@property (nonatomic, readonly) CLDRowTrailing trailingKind;
// 0.70 (owner: «вместо описания — i: когда выключено, обычное описание, когда включено, оно плавно
// переходит в i»): a toggle row with a subtitle folds the subtitle into an ⓘ after the title while ON.
@property (nonatomic, copy)   void (^onInfo)(void);
// 0.70: a small live picture of the setting (CLDMiniPreview), right before the value / chevron.
@property (nonatomic, strong) UIView *preview;
- (void)applyTheme;
// 2.1.24 (owner: «меню как у эталона 1:1, Material 3»): in Material 3 a row is one tile of its list — its own fill, large
// corners at the ends of the list and small ones inside, which spring round while the finger holds it.
@property (nonatomic, strong) UIColor *tileFill;
@property (nonatomic) CGFloat tileTop, tileBottom;
// 2.1.24: a control under the row's name, the row's whole width (a choice made right in the list)
@property (nonatomic, strong) UIView *below;
// 2.1.32 (owner: «верни иконки для разделов, формы Material 3 должны быть именно на функциях»): a row that opens a
// subsection keeps its picture; a function starts with a Material 3 shape.
@property (nonatomic) BOOL keepsIcon;
- (CGFloat)preferredHeight;
@end

// 2.1.24: Material 3 segmented buttons — one outlined capsule, the chosen part filled with a check before its name.
@interface CLDSealToggle : UIControl
@property (nonatomic, getter=isOn) BOOL on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

@interface CLDSegments : UIControl
- (instancetype)initWithLabels:(NSArray<NSString *> *)labels chosen:(NSInteger)chosen;
@property (nonatomic) NSInteger chosen;
@property (nonatomic, copy) void (^onPick)(NSInteger i);
@end

// A tiny drawing (about 44×26 pt) for a row: `draw` paints it in the given rect, with the theme's
// colours at hand; -setNeedsDisplay redraws it.
@interface CLDMiniPreview : UIView
@property (nonatomic, copy) void (^draw)(CGContextRef ctx, CGRect rect);
+ (instancetype)previewWithDraw:(void (^)(CGContextRef ctx, CGRect rect))draw;
@end

// 2.1.26: choices as tiles in a sideways strip under a row (the reference's icons, fonts, shapes, colour dots): a picture
// and a name each; the chosen one has a ring of the accent (colour dots: a rounded square with a ring).
@interface CLDTileChoice : UIScrollView
- (instancetype)initWithImages:(NSArray<UIImage *> *)images labels:(NSArray<NSString *> *)labels chosen:(NSInteger)chosen tile:(CGSize)tile;
@property (nonatomic) BOOL dots;   // round colour swatches, no names
@property (nonatomic, copy) void (^onPick)(NSInteger i);
@end
