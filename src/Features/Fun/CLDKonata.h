// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Конаты» (feature.konata): three konatas hop along a wave just above the tab bar while a
// video is on screen. Tap — sound (konata.volume, own sound ≤ 4 s), drag — throw them anywhere.
#import <UIKit/UIKit.h>

void CLDKonataInit(void);

// Menu helpers. `done` gets a short status line for the menu (nil = nothing changed).
void CLDKonataPickSound(UIViewController *host, void (^done)(NSString *status));
void CLDKonataPickImage(UIViewController *host, void (^done)(NSString *status));
void CLDKonataResetSound(void);
void CLDKonataResetImage(void);
BOOL CLDKonataHasCustomSound(void);
BOOL CLDKonataHasCustomImage(void);
void CLDKonataPlaySound(void);   // once, at the set volume (menu preview)
void CLDKonataShowSettings(UIViewController *host);   // «Ещё о конатах»: count + walking height
UIImage *CLDKonataBuiltinImage(void);                 // built-in Konata sprite for UI cards
