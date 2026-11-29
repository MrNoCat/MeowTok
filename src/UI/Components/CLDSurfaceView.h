// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDSurfaceView — the menu's surface: an opaque tonal fill (Material), soft shadow when elevated.
// Add children to `contentView`. Call applyTheme after a mode/accent change.
#import <UIKit/UIKit.h>

@interface CLDSurfaceView : UIView
@property (nonatomic, strong, readonly) UIView *contentView;
@property (nonatomic, assign) CGFloat radius;
@property (nonatomic, assign) BOOL elevated;     // soft drop shadow (Material)
@property (nonatomic, assign) BOOL light;
@property (nonatomic, assign) BOOL bare;         // 2.1.24: no fill and no shadow (a Material 3 list: its rows are the tiles)        // 2.1.9: a card in a long list — Liquid Glass drawn without a backdrop
- (instancetype)initWithRadius:(CGFloat)radius;
- (void)applyTheme;
@end
