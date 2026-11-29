// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Where MeowTok keeps its files (0.58, owner: «разложи всё в папке meowtok красиво, ничего не
// ломая»). Everything lives under Documents/meowtok (Files → On My iPhone → meowtok → meowtok):
//   fonts/   imported fonts + emoji fonts        konata/  your konata picture / sound
//   import/  files you drop in to import
// Names are lowercase on purpose: the iOS file system may ignore case, and the old folder was
// already «meowtok». Old locations (Documents/CLDFonts, Documents/CLDKonata, loose files in
// meowtok/) move here once, on first use; old report copies are removed.
#import <Foundation/Foundation.h>

// Documents/meowtok/<sub> (created). nil / empty sub → Documents/meowtok itself.
NSURL *CLDFilesDir(NSString *sub);
