// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDAvatarHook — masks avatar views into a chosen shape (squircle/spark/hexagon/…).
#import <UIKit/UIKit.h>

void CLDAvatarInit(void);     // call once at load, after defaults are registered
void CLDAvatarRefresh(void);  // re-read the settings cache
// Shape the avatar picture inside `host` when `uid` is the logged-in account (other
// surfaces, e.g. the profile header found by CLDBadgeHook); restores it otherwise.
void CLDAvatarShapeHost(UIView *host, NSString *uid);
// Story ring in the avatar's shape: TikTok's ring colours / width for one border view
// (from -[TTKAvatarRingView setBorderColors:forBorderView:] / setBorderWidth:…).
void CLDRingNoteColors(UIView *border, NSArray *colors);
// The colours TikTok itself gave a ring view, before the accent tint recoloured them: the
// unwatched (colour) / watched (grey) decision reads these.
void CLDRingNoteOriginal(UIView *border, NSArray *colors);
// A story the owner opened (uid of its author): its ring turns grey for 24 h.
void CLDStoryNoteWatched(id uid);
