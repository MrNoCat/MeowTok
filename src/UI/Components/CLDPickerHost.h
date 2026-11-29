// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Present from the existing scene after an outgoing sheet finishes closing.
#import <UIKit/UIKit.h>
@interface CLDPickerHost : NSObject
+ (void)present:(UIViewController *)picker from:(UIViewController *)host;
@end

// 0.46 (owner: «любое действие с проводником — всё зависает»): files are first offered from
// the app's own Documents (visible in the Files app as «На iPhone → TikTok»), with no system
// window inside TikTok at all. `exts` lowercase without dots. The last option opens the system
// picker the old way (`system`), for whoever it works for.
void CLDPickLocalFile(UIViewController *host, NSString *title, NSArray<NSString *> *exts,
                      void (^done)(NSURL *url), void (^system)(void));
