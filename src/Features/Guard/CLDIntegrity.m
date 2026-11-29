// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// Использует код SkyTok — © @nebeesny (небесный). См. LICENSE.
//
// Build-integrity helper for MeowTok.
// Fails open for community / local / self-built MeowTok IPAs so users can always patch and run
// their own builds without being locked out.
#import <UIKit/UIKit.h>
#import "CLDLogger.h"

BOOL CLDIntegrityOK(void);
void CLDIntegrityEnforce(void);

BOOL CLDIntegrityOK(void) {
    return YES;
}

void CLDIntegrityEnforce(void) {
    // Open fork by m3owmeres: local & patched builds are always permitted.
}
