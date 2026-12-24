// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// C entry points into the vendored zsign (MIT, vendor/zsign) so Swift can patch and sign an IPA on-device.
#pragma once

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    CTStageUnzip = 0,   // extracting the user's TikTok IPA
    CTStagePatch = 1,   // copying the mod in, injecting the load command, editing Info.plist
    CTStageSign  = 2,   // codesigning every Mach-O + CodeResources
    CTStageZip   = 3,   // packing the result
    // 1.2.1: markers after the bytes are packed (owner: «на "IPA упакован, завершаю" зависает»), for the build log.
    // Sent through the progress callback (done/total = bytes packed); the UI keeps showing CTStageZip.
    CTStageZipEntries = 4,  // every entry written, central directory not yet
    CTStageZipClosed  = 5,  // zip closed (central directory written, file closed)
    CTStageCleaned    = 6,  // unpacked app moved aside; the call returns right after
} CTStage;

// Called from the working thread when a stage starts.
typedef void (*CTStageCallback)(CTStage stage, void *ctx);

// Byte progress inside a stage (today: CTStageZip), from the working thread; same ctx as the stage callback.
typedef void (*CTProgressCallback)(CTStage stage, long long done, long long total, void *ctx);

typedef struct {
    const char *tiktokIPA;      // user's original, decrypted TikTok .ipa
    const char *modDir;         // unpacked MeowTok mod package (see release/README.md for the layout)
    const char *outputIPA;
    const char *workDir;        // scratch folder; emptied by the call
    const char *bundleID;       // NULL/"" = keep the IPA's own
    const char *displayName;    // NULL/"" = keep
    const char *iconPNG;        // NULL/"" = keep TikTok's icon; else a square PNG
    const char *p12Path;        // NULL = ad-hoc signature (for re-signing in SideStore/eSign/TrollStore)
    const char *password;
    const char *provisionPath;
    int removeExtensions;       // strip PlugIns/Extensions (free certificates can't sign them)
    int zipLevel;               // 0 = store everything (fastest; the install path), 1..9 = deflate, except
                                // already-compressed files (png/jpg/mp3/mp4/…), which are always stored
    CTProgressCallback onProgress;  // optional
    int preSigned;              // 1.0.15 jailbreak build: Info.plist TSBundlePreSigned = true, so TrollStore installs
                                // it as signed here (per-binary ad-hoc, entitlements kept) and skips its own whole-bundle
                                // `ldid -s`, the step that fails on TikTok's ~900 MB binary (error 175)
    const char *displayVersion; // 1.2.0: NULL/"" = none; else Info.plist MeowTokDisplayVersion (the public version the
                                // owner gave the release; the mod shows it and checks updates/deactivation by it)
    const char *updateName;     // 1.2.0: NULL/"" = none; else Info.plist MeowTokUpdateName («Epic Style Update»)
    const char *betaTicket;     // 1.2.5: NULL/"" = none; else Info.plist MeowTokBetaTicket = hex SHA-256 of the tester's
                                // beta token (never the token). The mod asks /beta/ticket/<hex> and stops if it is revoked.
    int *cancelFlag;            // optional cooperative cancellation flag set via ct_set_cancel()
} CTPatchConfig;

typedef struct {
    char bundleID[256];         // of the input IPA
    char version[64];           // CFBundleShortVersionString of the input IPA
    char modTargetVersion[64];  // TikTok version the mod was built against (mod.json "tiktok")
    char warnings[1024];        // newline-separated, non-fatal
} CTPatchReport;

// Returns 0 on success, -2 if cancelled via cfg->cancelFlag, -1 on failure.
// Not reentrant: one call at a time (serialised internally).
int ct_patch_ipa(const CTPatchConfig *cfg, CTStageCallback onStage, void *ctx,
                 CTPatchReport *report, char *errBuf, int errBufLen);

void ct_set_cancel(int *flag);

// Reads CFBundleIdentifier / CFBundleShortVersionString of Payload/*.app/Info.plist without unpacking the IPA.
// Returns 0 ok, -1 not a zip, -2 no app Info.plist, -3 unreadable plist.
int ct_ipa_info(const char *ipaPath, char *bundleID, int bundleLen, char *version, int versionLen);

// Extracts a zip (the mod package) into outDir. Returns 0 on success.
int ct_unzip(const char *zipPath, const char *outDir);

// Reads a .p12 with OpenSSL (the same parser the signer uses): handles AES/PBES2 files from OpenSSL 3,
// legacy RC2/3DES ones and empty passwords, which iOS' SecPKCS12Import rejects with errSecDecode.
// Returns 0 ok, -1 not a PKCS#12 file, -2 wrong password, -3 no certificate + private key pair inside.
// On success writes the leaf certificate's subject CN and DER bytes (derLen = bytes needed/written).
int ct_p12_inspect(const void *data, int len, const char *password,
                   char *cnBuf, int cnBufLen, unsigned char *der, int derCap, int *derLen);

#ifdef __cplusplus
}
#endif
