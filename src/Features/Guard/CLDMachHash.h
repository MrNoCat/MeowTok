// MeowTok — © 2025-2026 @m3owmeres (m3owmeres). Licensed under GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @m3owmeres if you reuse this code.
// Shared, dependency-free Mach-O section hasher. The SAME code runs at build time on Linux
// (over the dylib file) and at runtime on iOS (over the loaded image), so the two agree
// byte-for-byte. Only the __TEXT segment sections are hashed — code and string/const
// literals, which are position-independent and are NOT rebased by the loader or touched by
// re-signing (ldid / zsign / SideStore only rewrite __LINKEDIT). So re-signing does not
// change the hash, but editing the code does.
#ifndef CLD_MACH_HASH_H
#define CLD_MACH_HASH_H
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif

// SHA-256 of `len` bytes at `data` into `out` (32 bytes).
void cld_sha256(const uint8_t *data, size_t len, uint8_t out[32]);

// SHA-256 over the __TEXT sections of a thin arm64 Mach-O image.
//   base        pointer to the mach_header_64 (file start on disk, or in-memory header)
//   slide       vm slide added to a section's addr when from_memory != 0 (pass 0 on disk)
//   from_memory 0 = locate section bytes by file offset (base+offset);
//               1 = locate by virtual address (addr+slide), i.e. a loaded image
//   out         receives the 32-byte digest
// Returns 0 on success, non-zero if the image is malformed / unsupported.
int cld_image_text_sha256(const void *base, long slide, int from_memory, uint8_t out[32]);

#ifdef __cplusplus
}
#endif
#endif
