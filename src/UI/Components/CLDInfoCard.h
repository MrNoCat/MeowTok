// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import <UIKit/UIKit.h>

// 2.1.17 (owner: «плашки при нажатии на бейджи более MD3 и не слопно»; photo: «⛔ Не рекомендуемый — Администрация … Причина»):
// one Material 3 info card for badges, the recommendation, «не рекомендовано» and the frame. A rounded card on the page's
// surface with the meaning's colour mixed in and a thin outline of it, the icon and the title in a row, the words under
// them, details smaller, and a tonal «Понятно».
@interface CLDInfoCard : NSObject
+ (void)showWithIcon:(UIImage *)icon tint:(UIColor *)tint title:(NSString *)title body:(NSString *)body details:(NSArray<NSString *> *)details;
@end
