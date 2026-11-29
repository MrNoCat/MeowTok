// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDSettingsViewController — the meowtok settings screen, opened from the
// "Настройки мода" entry injected into TikTok's settings. Built entirely on
// CLDTheme so it renders in the current mode/accent and re-themes live.
#import <UIKit/UIKit.h>

@interface CLDSettingsViewController : UIViewController
// The video that was on screen when the menu opened (two-finger tap); nil elsewhere.
@property (nonatomic, strong) id contextAweme;
// TikTok's view tree taken just before the menu opened (a full-screen menu takes TikTok's
// views off the screen, so a dump made from inside the menu sees nothing).
@property (nonatomic, copy) NSString *uiSnapshot;
@end

NSString *CLDUIDump(void);
