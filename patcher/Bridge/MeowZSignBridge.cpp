// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// Clean-room C++ bridge over vendored open-source zsign, minizip, and OpenSSL.
#include "MeowZSignBridge.h"
#include "bundle.h"
#include "openssl.h"
#include "unzip.h"
#include "zip.h"

#include <openssl/bio.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/pkcs12.h>
#include <openssl/x509.h>

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <dirent.h>
#include <fcntl.h>
#include <mutex>
#include <string>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

namespace {

std::mutex g_bridgeMutex;

void SetErr(char *buf, int cap, const std::string &msg) {
    if (!buf || cap <= 0) return;
    std::snprintf(buf, static_cast<size_t>(cap), "%s", msg.c_str());
}

bool MakeDirs(const std::string &path) {
    if (path.empty()) return false;
    std::string cur;
    size_t pos = 0;
    if (path[0] == '/') {
        cur = "/";
        pos = 1;
    }
    while (pos <= path.size()) {
        size_t slash = path.find('/', pos);
        std::string part = (slash == std::string::npos) ? path.substr(pos) : path.substr(pos, slash - pos);
        if (!part.empty()) {
            if (!cur.empty() && cur.back() != '/') cur += '/';
            cur += part;
            struct stat st {};
            if (stat(cur.c_str(), &st) != 0) {
                if (mkdir(cur.c_str(), 0755) != 0 && errno != EEXIST) return false;
            }
        }
        if (slash == std::string::npos) break;
        pos = slash + 1;
    }
    return true;
}

bool IsSafeRelPath(const std::string &rel) {
    if (rel.empty() || rel[0] == '/') return false;
    if (rel == ".." || rel.find("../") != std::string::npos || rel.find("/..") != std::string::npos) return false;
    return true;
}

bool IsAlreadyCompressed(const std::string &name) {
    size_t dot = name.rfind('.');
    if (dot == std::string::npos) return false;
    std::string ext = name.substr(dot + 1);
    std::transform(ext.begin(), ext.end(), ext.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    static const char *kExts[] = {
        "png", "jpg", "jpeg", "webp", "heic", "gif", "mp4", "mov", "m4v",
        "mp3", "m4a", "aac", "ogg", "opus", "zip", "gz", "xz", "bz2", "car", "woff2"
    };
    for (const char *e : kExts) {
        if (ext == e) return true;
    }
    return false;
}

struct FileEntry {
    std::string fullPath;
    std::string relPath;
    uint64_t size;
    mode_t mode;
    bool isSymlink;
};

void CollectFiles(const std::string &baseDir, const std::string &relDir,
                  std::vector<FileEntry> &out, int64_t &totalBytes) {
    std::string dirPath = relDir.empty() ? baseDir : (baseDir + "/" + relDir);
    DIR *d = opendir(dirPath.c_str());
    if (!d) return;
    std::vector<std::string> names;
    while (struct dirent *ent = readdir(d)) {
        if (std::strcmp(ent->d_name, ".") == 0 || std::strcmp(ent->d_name, "..") == 0) continue;
        names.emplace_back(ent->d_name);
    }
    closedir(d);
    std::sort(names.begin(), names.end());

    for (const std::string &name : names) {
        std::string full = dirPath + "/" + name;
        std::string rel = relDir.empty() ? name : (relDir + "/" + name);
        struct stat st {};
        if (lstat(full.c_str(), &st) != 0) continue;
        if (S_ISDIR(st.st_mode)) {
            CollectFiles(baseDir, rel, out, totalBytes);
        } else if (S_ISLNK(st.st_mode)) {
            out.push_back({full, rel, 0, st.st_mode, true});
        } else if (S_ISREG(st.st_mode)) {
            uint64_t sz = static_cast<uint64_t>(st.st_size > 0 ? st.st_size : 0);
            totalBytes += static_cast<int64_t>(sz);
            out.push_back({full, rel, sz, st.st_mode, false});
        }
    }
}

} // namespace

extern "C" {

int mp_unzip(const char *zipPath, const char *outDir,
             MPProgressFn onProgress, void *ctx,
             char *errBuf, int errCap) {
    std::lock_guard<std::mutex> lock(g_bridgeMutex);
    if (!zipPath || !outDir) {
        SetErr(errBuf, errCap, "Invalid archive path");
        return -1;
    }
    unzFile uf = unzOpen64(zipPath);
    if (!uf) {
        SetErr(errBuf, errCap, "Failed to open ZIP/IPA archive");
        return -1;
    }

    // First pass: sum uncompressed size for accurate progress reporting.
    int64_t totalBytes = 0;
    if (unzGoToFirstFile(uf) == UNZ_OK) {
        do {
            unz_file_info64 fi {};
            if (unzGetCurrentFileInfo64(uf, &fi, nullptr, 0, nullptr, 0, nullptr, 0) == UNZ_OK) {
                totalBytes += static_cast<int64_t>(fi.uncompressed_size);
            }
        } while (unzGoToNextFile(uf) == UNZ_OK);
    }

    if (!MakeDirs(outDir)) {
        unzClose(uf);
        SetErr(errBuf, errCap, "Failed to create extraction directory");
        return -2;
    }

    int64_t doneBytes = 0;
    std::vector<char> buf(256 * 1024);

    if (unzGoToFirstFile(uf) != UNZ_OK) {
        unzClose(uf);
        SetErr(errBuf, errCap, "Archive is empty");
        return -3;
    }

    do {
        char nameBuf[2048] = {};
        unz_file_info64 fi {};
        if (unzGetCurrentFileInfo64(uf, &fi, nameBuf, sizeof(nameBuf) - 1, nullptr, 0, nullptr, 0) != UNZ_OK) {
            unzClose(uf);
            SetErr(errBuf, errCap, "Corrupted ZIP entry header");
            return -4;
        }
        std::string rel(nameBuf);
        if (!IsSafeRelPath(rel)) continue;

        std::string full = std::string(outDir) + "/" + rel;
        if (!rel.empty() && rel.back() == '/') {
            MakeDirs(full);
            continue;
        }

        size_t slash = full.rfind('/');
        if (slash != std::string::npos) MakeDirs(full.substr(0, slash));

        if (unzOpenCurrentFile(uf) != UNZ_OK) {
            unzClose(uf);
            SetErr(errBuf, errCap, "Failed to open entry: " + rel);
            return -5;
        }

        uint32_t unixMode = (fi.external_fa >> 16) & 0xFFFF;
        if (S_ISLNK(unixMode)) {
            std::string target;
            int n = 0;
            while ((n = unzReadCurrentFile(uf, buf.data(), static_cast<unsigned>(buf.size()))) > 0) {
                target.append(buf.data(), static_cast<size_t>(n));
            }
            unzCloseCurrentFile(uf);
            unlink(full.c_str());
            symlink(target.c_str(), full.c_str());
            continue;
        }

        int fd = open(full.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0644);
        if (fd < 0) {
            unzCloseCurrentFile(uf);
            unzClose(uf);
            SetErr(errBuf, errCap, "Failed to write file: " + rel);
            return -6;
        }

        int n = 0;
        bool writeOK = true;
        while ((n = unzReadCurrentFile(uf, buf.data(), static_cast<unsigned>(buf.size()))) > 0) {
            ssize_t off = 0;
            while (off < n) {
                ssize_t w = write(fd, buf.data() + off, static_cast<size_t>(n - off));
                if (w <= 0) { writeOK = false; break; }
                off += w;
            }
            if (!writeOK) break;
            doneBytes += n;
            if (onProgress && totalBytes > 0) onProgress(doneBytes, totalBytes, ctx);
        }
        close(fd);
        unzCloseCurrentFile(uf);

        if (!writeOK || n < 0) {
            unzClose(uf);
            SetErr(errBuf, errCap, "Error extracting file: " + rel);
            return -7;
        }
        if (unixMode & 0777) {
            chmod(full.c_str(), unixMode & 0777);
        }
    } while (unzGoToNextFile(uf) == UNZ_OK);

    unzClose(uf);
    if (onProgress && totalBytes > 0) onProgress(totalBytes, totalBytes, ctx);
    return 0;
}

int mp_zip_dir(const char *srcDir, const char *outZipPath, int zipLevel,
               MPProgressFn onProgress, void *ctx,
               char *errBuf, int errCap) {
    std::lock_guard<std::mutex> lock(g_bridgeMutex);
    if (!srcDir || !outZipPath) {
        SetErr(errBuf, errCap, "Invalid zip arguments");
        return -1;
    }
    std::vector<FileEntry> files;
    int64_t totalBytes = 0;
    CollectFiles(srcDir, "", files, totalBytes);
    if (files.empty()) {
        SetErr(errBuf, errCap, "Nothing to pack into IPA");
        return -2;
    }

    unlink(outZipPath);
    zipFile zf = zipOpen64(outZipPath, APPEND_STATUS_CREATE);
    if (!zf) {
        SetErr(errBuf, errCap, "Failed to create output IPA file");
        return -3;
    }

    std::vector<char> buf(256 * 1024);
    int64_t doneBytes = 0;

    for (const FileEntry &fe : files) {
        zip_fileinfo zi {};
        zi.external_fa = static_cast<unsigned long>(fe.mode) << 16;

        int lvl = (fe.isSymlink || zipLevel <= 0 || IsAlreadyCompressed(fe.relPath)) ? 0 : std::min(zipLevel, 9);
        int method = (lvl == 0) ? 0 : Z_DEFLATED;
        int zip64 = (fe.size >= 0xFFFFFFFFULL) ? 1 : 0;

        if (zipOpenNewFileInZip4_64(zf, fe.relPath.c_str(), &zi,
                                    nullptr, 0, nullptr, 0, nullptr,
                                    method, lvl, 0,
                                    -MAX_WBITS, DEF_MEM_LEVEL, Z_DEFAULT_STRATEGY,
                                    nullptr, 0, 3 << 8 | 20, 0, zip64) != ZIP_OK) {
            zipClose(zf, nullptr);
            SetErr(errBuf, errCap, "Failed to add entry to IPA: " + fe.relPath);
            return -4;
        }

        if (fe.isSymlink) {
            char linkBuf[2048] = {};
            ssize_t len = readlink(fe.fullPath.c_str(), linkBuf, sizeof(linkBuf) - 1);
            if (len > 0) {
                zipWriteInFileInZip(zf, linkBuf, static_cast<unsigned>(len));
            }
            zipCloseFileInZip(zf);
            continue;
        }

        int fd = open(fe.fullPath.c_str(), O_RDONLY);
        if (fd < 0) {
            zipCloseFileInZip(zf);
            zipClose(zf, nullptr);
            SetErr(errBuf, errCap, "Failed to read file: " + fe.relPath);
            return -5;
        }

        ssize_t n = 0;
        while ((n = read(fd, buf.data(), buf.size())) > 0) {
            if (zipWriteInFileInZip(zf, buf.data(), static_cast<unsigned>(n)) != ZIP_OK) {
                close(fd);
                zipCloseFileInZip(zf);
                zipClose(zf, nullptr);
                SetErr(errBuf, errCap, "Failed writing IPA entry: " + fe.relPath);
                return -6;
            }
            doneBytes += n;
            if (onProgress && totalBytes > 0) onProgress(doneBytes, totalBytes, ctx);
        }
        close(fd);
        zipCloseFileInZip(zf);
    }

    if (zipClose(zf, nullptr) != ZIP_OK) {
        SetErr(errBuf, errCap, "Failed to finalize IPA archive");
        return -7;
    }
    if (onProgress && totalBytes > 0) onProgress(totalBytes, totalBytes, ctx);
    return 0;
}

int mp_sign_bundle(const MPSignOptions *opts, char *errBuf, int errCap) {
    std::lock_guard<std::mutex> lock(g_bridgeMutex);
    if (!opts || !opts->appFolder || !opts->appFolder[0]) {
        SetErr(errBuf, errCap, "Missing app bundle path");
        return -1;
    }

    bool adhoc = !(opts->p12Path && opts->p12Path[0] && opts->provisionPath && opts->provisionPath[0]);
    ZSignAsset asset;
    if (!asset.Init("",
                    adhoc ? "" : opts->p12Path,
                    adhoc ? "" : opts->provisionPath,
                    "",
                    (opts->p12Password ? opts->p12Password : ""),
                    adhoc,
                    false,
                    false)) {
        SetErr(errBuf, errCap, adhoc ? "Failed to initialize ad-hoc signer"
                                     : "Failed to load certificate or provisioning profile (check password)");
        return -2;
    }

    ZBundle bundle;
    bundle.m_bEnableDocuments = (opts->enableDocuments != 0);
    bundle.m_bRemoveExtensions = (opts->removeExtensions != 0);
    bundle.m_bRemoveWatchApp = true;
    bundle.m_bRemoveUISupportedDevices = (opts->removeUISupportedDevices != 0);
    if (opts->iconPNGPath && opts->iconPNGPath[0]) {
        bundle.m_strIconFile = opts->iconPNGPath;
    }

    std::vector<std::string> dylibs;
    if (opts->injectDylibPath && opts->injectDylibPath[0]) {
        dylibs.emplace_back(opts->injectDylibPath);
    }
    std::vector<std::string> removeDylibs;

    std::string bid = (opts->bundleID && opts->bundleID[0]) ? opts->bundleID : "";
    std::string dname = (opts->displayName && opts->displayName[0]) ? opts->displayName : "";

    bool ok = bundle.SignFolder(&asset,
                                opts->appFolder,
                                bid,
                                "",
                                dname,
                                dylibs,
                                removeDylibs,
                                true,   // force resign
                                false,  // hard LC_LOAD_DYLIB
                                false,  // no cache
                                false);
    if (!ok) {
        SetErr(errBuf, errCap, "ZSign failed while patching/signing app bundle");
        return -3;
    }
    return 0;
}

int mp_inspect_p12(const void *data, int len, const char *password,
                   char *cnBuf, int cnCap, char *expiryBuf, int expiryCap) {
    if (!data || len <= 0) return -1;
    BIO *bio = BIO_new_mem_buf(data, len);
    if (!bio) return -1;
    PKCS12 *p12 = d2i_PKCS12_bio(bio, nullptr);
    BIO_free(bio);
    if (!p12) return -1;

    EVP_PKEY *pkey = nullptr;
    X509 *cert = nullptr;
    STACK_OF(X509) *ca = nullptr;
    const char *pw = password ? password : "";
    int parsed = PKCS12_parse(p12, pw, &pkey, &cert, &ca);
    if (!parsed && pw[0] == '\0') {
        parsed = PKCS12_parse(p12, nullptr, &pkey, &cert, &ca);
    }
    PKCS12_free(p12);
    if (!parsed) return -2;

    if (!pkey || !cert) {
        if (pkey) EVP_PKEY_free(pkey);
        if (cert) X509_free(cert);
        if (ca) sk_X509_pop_free(ca, X509_free);
        return -3;
    }

    if (cnBuf && cnCap > 0) {
        cnBuf[0] = '\0';
        X509_NAME *subj = X509_get_subject_name(cert);
        if (subj) {
            X509_NAME_get_text_by_NID(subj, NID_commonName, cnBuf, cnCap);
        }
    }
    if (expiryBuf && expiryCap > 0) {
        expiryBuf[0] = '\0';
        const ASN1_TIME *notAfter = X509_get0_notAfter(cert);
        if (notAfter) {
            std::string s = ZSignAsset::ASN1_TIMEtoString(notAfter);
            std::snprintf(expiryBuf, static_cast<size_t>(expiryCap), "%s", s.c_str());
        }
    }

    EVP_PKEY_free(pkey);
    X509_free(cert);
    if (ca) sk_X509_pop_free(ca, X509_free);
    return 0;
}

} // extern "C"
