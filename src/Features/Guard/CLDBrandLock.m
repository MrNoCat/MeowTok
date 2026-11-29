// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
#import "CLDBrandLock.h"
#import "CLDLogger.h"

static const char kBrand[] =
    "MeowTok — Personal TikTok mod by m3owmeres. Client-side cosmetics only.";

static uint64_t CLDFNV1a(const char *p, size_t n) {
    uint64_t h = 1469598103934665603ULL;
    for (size_t i = 0; i < n; i++) { h ^= (uint8_t)p[i]; h *= 1099511628211ULL; }
    return h;
}

#define CLD_BRAND_HASH 0x9B014DE66C30D189ULL

BOOL CLDBrandOK(void) {
    static BOOL ok;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ok = (CLDFNV1a(kBrand, sizeof(kBrand) - 1) == CLD_BRAND_HASH);
        if (!ok) CLDLog(@"brand: authorship line changed — features off");
    });
    return ok;
}
