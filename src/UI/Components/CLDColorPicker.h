// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import <UIKit/UIKit.h>

// 2.1.26 (owner: «сделай красивее кастомные пикеры цветов везде»): the mod's own colour window, as the reference's —
// a sample with its #RRGGBB, a saturation × brightness square, a hue strip and a row of ready colours.
@interface CLDColorPicker : NSObject
+ (void)showWithTitle:(NSString *)title initial:(UIColor *)initial onPick:(void (^)(UIColor *color))onPick onCancel:(void (^)(void))onCancel;
@end
