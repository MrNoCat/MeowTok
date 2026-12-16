// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#include "CLDMachHash.h"
#include <string.h>

/* ------------------------------------------------------------------ SHA-256 */
typedef struct { uint32_t s[8]; uint64_t n; uint8_t buf[64]; size_t len; } cld_sha_ctx;

static uint32_t cld_ror(uint32_t x, int r) { return (x >> r) | (x << (32 - r)); }

static void cld_sha_block(cld_sha_ctx *c, const uint8_t *p) {
    static const uint32_t K[64] = {
        0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
        0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
        0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
        0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
        0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
        0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
        0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
        0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2 };
    uint32_t w[64];
    for (int i = 0; i < 16; i++)
        w[i] = (uint32_t)p[i*4] << 24 | (uint32_t)p[i*4+1] << 16 | (uint32_t)p[i*4+2] << 8 | p[i*4+3];
    for (int i = 16; i < 64; i++) {
        uint32_t s0 = cld_ror(w[i-15],7) ^ cld_ror(w[i-15],18) ^ (w[i-15] >> 3);
        uint32_t s1 = cld_ror(w[i-2],17) ^ cld_ror(w[i-2],19) ^ (w[i-2] >> 10);
        w[i] = w[i-16] + s0 + w[i-7] + s1;
    }
    uint32_t a=c->s[0],b=c->s[1],cc=c->s[2],d=c->s[3],e=c->s[4],f=c->s[5],g=c->s[6],h=c->s[7];
    for (int i = 0; i < 64; i++) {
        uint32_t S1 = cld_ror(e,6) ^ cld_ror(e,11) ^ cld_ror(e,25);
        uint32_t ch = (e & f) ^ (~e & g);
        uint32_t t1 = h + S1 + ch + K[i] + w[i];
        uint32_t S0 = cld_ror(a,2) ^ cld_ror(a,13) ^ cld_ror(a,22);
        uint32_t maj = (a & b) ^ (a & cc) ^ (b & cc);
        uint32_t t2 = S0 + maj;
        h=g; g=f; f=e; e=d+t1; d=cc; cc=b; b=a; a=t1+t2;
    }
    c->s[0]+=a; c->s[1]+=b; c->s[2]+=cc; c->s[3]+=d; c->s[4]+=e; c->s[5]+=f; c->s[6]+=g; c->s[7]+=h;
}

static void cld_sha_init(cld_sha_ctx *c) {
    c->s[0]=0x6a09e667; c->s[1]=0xbb67ae85; c->s[2]=0x3c6ef372; c->s[3]=0xa54ff53a;
    c->s[4]=0x510e527f; c->s[5]=0x9b05688c; c->s[6]=0x1f83d9ab; c->s[7]=0x5be0cd19;
    c->n = 0; c->len = 0;
}
static void cld_sha_update(cld_sha_ctx *c, const uint8_t *p, size_t n) {
    c->n += n;
    while (n) {
        size_t take = 64 - c->len; if (take > n) take = n;
        memcpy(c->buf + c->len, p, take); c->len += take; p += take; n -= take;
        if (c->len == 64) { cld_sha_block(c, c->buf); c->len = 0; }
    }
}
static void cld_sha_final(cld_sha_ctx *c, uint8_t out[32]) {
    uint64_t bits = c->n * 8;
    uint8_t pad = 0x80; cld_sha_update(c, &pad, 1);
    uint8_t z = 0; while (c->len != 56) cld_sha_update(c, &z, 1);
    uint8_t lb[8]; for (int i = 0; i < 8; i++) lb[i] = (uint8_t)(bits >> (56 - 8*i));
    cld_sha_update(c, lb, 8);
    for (int i = 0; i < 8; i++) { out[i*4]=(uint8_t)(c->s[i]>>24); out[i*4+1]=(uint8_t)(c->s[i]>>16); out[i*4+2]=(uint8_t)(c->s[i]>>8); out[i*4+3]=(uint8_t)c->s[i]; }
}
void cld_sha256(const uint8_t *data, size_t len, uint8_t out[32]) {
    cld_sha_ctx c; cld_sha_init(&c); cld_sha_update(&c, data, len); cld_sha_final(&c, out);
}

/* ---------------------------------------------------- minimal Mach-O structs */
/* Self-contained so the same file compiles on Linux (no mach-o headers) and iOS. */
#define CLD_MH_MAGIC_64   0xfeedfacfu
#define CLD_LC_SEGMENT_64 0x19u

typedef struct { uint32_t magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved; } cld_mh64;
typedef struct { uint32_t cmd, cmdsize; } cld_lc;
typedef struct {
    uint32_t cmd, cmdsize; char segname[16];
    uint64_t vmaddr, vmsize, fileoff, filesize;
    uint32_t maxprot, initprot, nsects, flags;
} cld_seg64;
typedef struct {
    char sectname[16], segname[16];
    uint64_t addr, size; uint32_t offset, align, reloff, nreloc, flags, r1, r2, r3;
} cld_sect64;

int cld_image_text_sha256(const void *base, long slide, int from_memory, uint8_t out[32]) {
    const uint8_t *b = (const uint8_t *)base;
    const cld_mh64 *mh = (const cld_mh64 *)base;
    if (!b || mh->magic != CLD_MH_MAGIC_64) return 1;

    cld_sha_ctx ctx; cld_sha_init(&ctx);
    const uint8_t *p = b + sizeof(cld_mh64);
    if (mh->sizeofcmds > (64u * 1024u * 1024u)) return 3;
    const uint8_t *cmdEnd = p + mh->sizeofcmds;
    int hashed = 0;
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        if ((size_t)(cmdEnd - p) < sizeof(cld_lc)) return 3;
        const cld_lc *lc = (const cld_lc *)p;
        if (lc->cmdsize < sizeof(cld_lc) || (size_t)(cmdEnd - p) < lc->cmdsize) return 3;   // malformed
        if (lc->cmd == CLD_LC_SEGMENT_64) {
            if (lc->cmdsize < sizeof(cld_seg64)) return 3;
            const cld_seg64 *seg = (const cld_seg64 *)p;
            uint32_t maxSects = (uint32_t)((lc->cmdsize - sizeof(cld_seg64)) / sizeof(cld_sect64));
            if (seg->nsects > maxSects) return 3;
            if (memcmp(seg->segname, "__TEXT", 7) == 0) {        // exactly __TEXT (not __TEXT_EXEC)
                const cld_sect64 *sect = (const cld_sect64 *)(p + sizeof(cld_seg64));
                for (uint32_t s = 0; s < seg->nsects; s++) {
                    uint64_t size = sect[s].size;
                    if (!size || size >= (64ull * 1024 * 1024)) continue;
                    if (from_memory) {
                        if (sect[s].addr < seg->vmaddr || sect[s].addr + size < sect[s].addr ||
                            sect[s].addr + size > seg->vmaddr + seg->vmsize) continue;
                    } else {
                        if ((uint64_t)sect[s].offset < seg->fileoff || (uint64_t)sect[s].offset + size < (uint64_t)sect[s].offset ||
                            (uint64_t)sect[s].offset + size > seg->fileoff + seg->filesize) continue;
                    }
                    const uint8_t *data = from_memory
                        ? (const uint8_t *)(uintptr_t)((uint64_t)sect[s].addr + (uint64_t)(int64_t)slide)
                        : (b + sect[s].offset);
                    // Domain-separate by section name + length so re-ordered / resized
                    // sections cannot collide.
                    cld_sha_update(&ctx, (const uint8_t *)sect[s].sectname, 16);
                    uint8_t lenbuf[8];
                    for (int k = 0; k < 8; k++) lenbuf[k] = (uint8_t)(size >> (8 * k));
                    cld_sha_update(&ctx, lenbuf, 8);
                    cld_sha_update(&ctx, data, (size_t)size);
                    hashed = 1;
                }
            }
        }
        p += lc->cmdsize;
    }
    if (!hashed) return 2;
    cld_sha_final(&ctx, out);
    return 0;
}
