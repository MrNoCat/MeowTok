// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Host (Linux) driver for the exact bridge code the iOS app calls, so the patch pipeline can be
// tested end-to-end on a real TikTok IPA without a device.
// patch-test <tiktok.ipa> <modDir> <out.ipa> <workDir> <bundleId|-> <name|-> <icon.png|-> [p12 password provision]
#include "ZSignBridge.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

static const char *opt(const char *s) { return strcmp(s, "-") == 0 ? "" : s; }

static void progress(CTStage s, long long done, long long total, void *) {
    if (done == total) printf("[progress] %d %lld/%lld\n", (int)s, done, total);
}

static void stage(CTStage s, void *) {
    static const char *names[] = {"unzip", "patch", "sign", "zip"};
    printf("[stage] %s\n", names[s]);
    fflush(stdout);
}

int main(int argc, char **argv) {
    // patch-test --info <ipa>: what the app shows for an imported IPA (ct_ipa_info).
    if (argc == 3 && strcmp(argv[1], "--info") == 0) {
        char bundle[256], version[64];
        int rc = ct_ipa_info(argv[2], bundle, sizeof(bundle), version, sizeof(version));
        printf("info rc=%d bundle=%s version=%s\n", rc, bundle, version);
        return rc == 0 ? 0 : 1;
    }
    if (argc != 8 && argc != 11) {
        fprintf(stderr, "usage: %s ipa modDir out.ipa work bundleId name icon [p12 password provision]\n", argv[0]);
        return 2;
    }
    CTPatchConfig cfg = {};
    cfg.tiktokIPA = argv[1];
    cfg.modDir = argv[2];
    cfg.outputIPA = argv[3];
    cfg.workDir = argv[4];
    cfg.bundleID = opt(argv[5]);
    cfg.displayName = opt(argv[6]);
    cfg.iconPNG = opt(argv[7]);
    if (argc == 11) {
        cfg.p12Path = argv[8];
        cfg.password = argv[9];
        cfg.provisionPath = argv[10];
    }
    // KEEP_EXT=1: the "with widgets and share extension" export.
    const char *keep = getenv("KEEP_EXT");
    cfg.removeExtensions = (keep && strcmp(keep, "1") == 0) ? 0 : 1;
    // ZIP_LEVEL=0: the install path (everything stored).
    const char *lvl = getenv("ZIP_LEVEL");
    cfg.zipLevel = lvl ? atoi(lvl) : 1;
    cfg.onProgress = progress;
    // 1.2.0: DISPLAY_VERSION / UPDATE_NAME → Info.plist MeowTokDisplayVersion / MeowTokUpdateName.
    cfg.displayVersion = getenv("DISPLAY_VERSION");
    cfg.betaTicket = getenv("BETA_TICKET");   // 1.2.5
    cfg.updateName = getenv("UPDATE_NAME");
    CTPatchReport rep;
    char err[4096];
    int rc = ct_patch_ipa(&cfg, stage, nullptr, &rep, err, sizeof(err));
    // 1.2.0: the bridge only renames the unpacked app (<work>/payload.trash-*); the app deletes it in the
    // background. Here: check the rename happened, then delete it, so the test cases don't pile up GBs.
    {
        std::string cmd = std::string("ls -d '") + cfg.workDir + "'/payload.trash-* >/dev/null 2>&1 && echo '[cleanup] renamed'; rm -rf '" +
                          cfg.workDir + "'/payload.trash-*";
        if (system(cmd.c_str()) != 0) {}
    }
    printf("input: %s %s (mod built for %s)\n", rep.bundleID, rep.version, rep.modTargetVersion);
    if (rep.warnings[0]) printf("warnings:\n%s\n", rep.warnings);
    if (rc != 0) {
        printf("FAILED: %s\n", err);
        return 1;
    }
    printf("OK -> %s\n", cfg.outputIPA);
    return 0;
}
