// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Build-time host tool: prints the __TEXT SHA-256 of a thin arm64 Mach-O dylib as hex.
// Uses the SAME hasher the mod runs at launch, so the digest matches on device.
//   cc -O2 -o cld-machhash tools/signtool/machhash-main.c src/Features/Guard/CLDMachHash.c
//   ./cld-machhash src/.theos/obj/arm64/MeowTok.dylib    ->  <64 hex chars>
#include <stdio.h>
#include <stdlib.h>
#include "../../src/Features/Guard/CLDMachHash.h"

int main(int argc, char **argv) {
    if (argc != 2) { fprintf(stderr, "usage: %s <dylib>\n", argv[0]); return 2; }
    FILE *f = fopen(argv[1], "rb");
    if (!f) { perror("open"); return 2; }
    fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
    if (n <= 0) { fprintf(stderr, "empty\n"); return 2; }
    unsigned char *buf = (unsigned char *)malloc((size_t)n);
    if (!buf || fread(buf, 1, (size_t)n, f) != (size_t)n) { fprintf(stderr, "read\n"); return 2; }
    fclose(f);
    unsigned char d[32];
    int rc = cld_image_text_sha256(buf, 0, 0, d);   // file mode
    free(buf);
    if (rc != 0) { fprintf(stderr, "hash failed rc=%d (not a thin arm64 Mach-O?)\n", rc); return 1; }
    for (int i = 0; i < 32; i++) printf("%02x", d[i]);
    printf("\n");
    return 0;
}
