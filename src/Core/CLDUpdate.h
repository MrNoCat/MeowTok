// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// New-version notice: the MeowTok releases feed (what Meow Patcher installs from) is read
// at launch and every 6 h; a newer version shows once as a sheet and stays as a row at the
// top of the mod menu until it is installed.
#import <Foundation/Foundation.h>

void CLDUpdateStart(void);
// The newer version on the feed ("0.8.0"), or nil when this build is current / unknown.
NSString *CLDUpdateAvailable(void);
