// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDRebind — points a C symbol IMPORTED by the app's own images at our function
// (the fishhook technique: rewrite the image's lazy/non-lazy symbol pointers).
//
// Unlike %hookf this never patches code or the dyld shared cache — only the pointer
// slots in each TikTok image's __DATA/__DATA_CONST, which the app may make writable —
// so it is safe on a sideloaded, non-jailbroken install. Calls made from inside
// system frameworks are NOT redirected, only calls from TikTok's own binaries.
#include <stddef.h>

typedef struct {
    const char *name;      // symbol name without the leading underscore, e.g. "CTFontCreateWithName"
    void *replacement;
    void **original;       // receives the previously bound address (set once)
} CLDRebinding;

// Rebinds in every loaded image whose path contains `pathNeedle` (e.g. the .app
// bundle path) and does not contain `skipNeedle` (our own dylib). Returns the
// number of pointer slots rewritten.
int CLDRebindSymbols(CLDRebinding *rebindings, size_t count, const char *pathNeedle, const char *skipNeedle);
