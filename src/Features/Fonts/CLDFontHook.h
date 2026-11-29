// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDFontHook — global-font control (scale + optional system-design restyle).
#import <UIKit/UIKit.h>

void CLDFontHookInit(void);     // call once at load, after defaults are registered
void CLDFontHookRefresh(void);  // re-read the settings cache
// The global font for the mod's own UI (chosen family + size), nil when the global
// font is off — callers fall back to their own font.
UIFont *CLDModFont(CGFloat size, UIFontWeight weight);
