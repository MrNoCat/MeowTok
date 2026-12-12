// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// p12-test <file.p12> <password|-> : prints ct_p12_inspect's result code and CN (host test of the bridge).
#include "ZSignBridge.h"

#include <cstdio>
#include <cstring>
#include <vector>

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    FILE *f = fopen(argv[1], "rb");
    if (!f) return 2;
    std::vector<unsigned char> data;
    unsigned char buf[4096];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), f)) > 0) data.insert(data.end(), buf, buf + n);
    fclose(f);
    const char *pw = strcmp(argv[2], "-") == 0 ? "" : argv[2];
    char cn[256];
    unsigned char der[16384];
    int derLen = 0;
    int rc = ct_p12_inspect(data.data(), (int)data.size(), pw, cn, sizeof(cn), der, sizeof(der), &derLen);
    printf("rc=%d cn=%s der=%d\n", rc, rc == 0 ? cn : "", derLen);
    return 0;
}
