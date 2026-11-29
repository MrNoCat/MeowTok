// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Brand lock — a plain anti-rebrand guard, no crashes and no memory tricks.
//
// The mod's authorship line is baked into the binary (kBrand below). At launch its
// hash is checked once; if someone has edited that line to pass the mod off as their
// own, the hash no longer matches and CLDBrandOK() returns NO. Every feature reads its
// switch through CLDSettings, and CLDSettings reports all feature.* / fun.* flags as off
// when the brand is not OK — so the whole cosmetic layer quietly does nothing. Nothing is
// corrupted, nothing crashes; login / feed / the rest of TikTok keep working as normal.
//
// This is honest, limited protection: a client-side check can always be patched out by
// someone with the source or enough time. The point is that a casual rebrand (renaming in
// the binary / configs) breaks the mod instead of silently handing the work to a thief.
#import <Foundation/Foundation.h>

// NO if the embedded authorship line was altered. Computed once, then cached.
BOOL CLDBrandOK(void);
