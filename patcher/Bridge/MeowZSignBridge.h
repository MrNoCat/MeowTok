// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// Clean C bridge for ZIP extract/pack, OpenSSL PKCS#12 inspection, and ZSign IPA signing.
#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void (*MPProgressFn)(int64_t done, int64_t total, void *ctx);

typedef struct {
    const char *appFolder;          // Path to Payload/<App>.app
    const char *injectDylibPath;    // Optional: e.g. "@rpath/MeowTok.dylib"
    const char *bundleID;           // Optional: NULL or "" to keep original
    const char *displayName;        // Optional: NULL or "" to keep original
    const char *iconPNGPath;        // Optional: NULL or "" to keep original
    const char *p12Path;            // Optional: NULL or "" for ad-hoc signing
    const char *p12Password;        // Optional
    const char *provisionPath;      // Optional
    int removeExtensions;           // 1 = strip PlugIns/Extensions
    int enableDocuments;            // 1 = UIFileSharingEnabled
    int removeUISupportedDevices;   // 1 = strip UISupportedDevices
} MPSignOptions;

// Extracts a ZIP/IPA archive into outDir. Returns 0 on success.
int mp_unzip(const char *zipPath, const char *outDir,
             MPProgressFn onProgress, void *ctx,
             char *errBuf, int errCap);

// Packs srcDir (e.g. containing Payload/) into outZipPath. zipLevel 0..9. Returns 0 on success.
int mp_zip_dir(const char *srcDir, const char *outZipPath, int zipLevel,
               MPProgressFn onProgress, void *ctx,
               char *errBuf, int errCap);

// Injects dylib and signs the .app bundle using vendored zsign. Returns 0 on success.
int mp_sign_bundle(const MPSignOptions *opts, char *errBuf, int errCap);

// Inspects a PKCS#12 (.p12) buffer using OpenSSL 3.
// Returns 0 on success, -1 invalid format, -2 wrong password, -3 missing cert/key pair.
int mp_inspect_p12(const void *data, int len, const char *password,
                   char *cnBuf, int cnCap, char *expiryBuf, int expiryCap);

#ifdef __cplusplus
}
#endif
