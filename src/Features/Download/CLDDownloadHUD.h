// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDDownloadHUD — a themed bottom card showing download progress, mirroring the
// "Видео · без водяного знака · N%" row from the styleguide. Lives in its own window.
#import <UIKit/UIKit.h>

@interface CLDDownloadHUD : NSObject

+ (instancetype)showInKeyWindow;

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle;
- (void)setProgress:(double)fraction;                 // 0.0 … 1.0
- (void)finishWithTitle:(NSString *)title subtitle:(NSString *)subtitle;  // success → auto-dismiss
- (void)failWithTitle:(NSString *)title;              // error → auto-dismiss
- (void)dismiss;                                      // dismiss immediately

@end
