// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// Использует код SkyTok — © @nebeesny (небесный). См. LICENSE.
//
// Version gate for MeowTok: does not contact skytok.site and never locks out local or
// self-patched MeowTok builds.
#import <UIKit/UIKit.h>
#import "CLDVersion.h"
#import "CLDLogger.h"

BOOL CLDModDisabled(void);
void CLDVersionGateStart(void);
void CLDVersionGateShow(void);

BOOL CLDModDisabled(void) {
    return NO;
}

void CLDVersionGateShow(void) {
    // No remote kill-switch in MeowTok.
}

void CLDVersionGateStart(void) {
    // No-op: MeowTok works offline and never disables itself remotely.
}
