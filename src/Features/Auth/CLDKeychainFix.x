// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Keychain access-group repair (0.56, owner: «через Sideloadly / iLoader не входит — слишком
// много попыток»; «при входе по номеру телефона у всех»).
//
// Why login breaks on a re-signed build. TikTok keeps its session in the keychain under its own
// access groups (MJ797D8U6F.com.zhiliaoapp.musically / .shared …). The default access group of a
// re-signed app is «<your team id>.com.zhiliaoapp.musically» — a different prefix — so every
// SecItem call that names a ByteDance group returns errSecMissingEntitlement (-34018): the
// session is never saved, each launch logs in again, and the server answers «too many attempts».
// Phone-number login does several keychain writes in a row, so it trips first and for everyone.
//
// The fix, jailbreak-safe (fishhook rebind of TikTok's OWN import slots — never the dyld shared
// cache, so it works on a non-jailbroken sideload, unlike the %hookf that crashed 0.27): wrap the
// four SecItem functions. TikTok's own query runs first, UNCHANGED; only when it fails with
// -34018 (or -50, bad group) is it retried with the access group stripped, so the item falls into
// the app's real default group, which is always entitled. On TrollStore with the original identity
// the first call succeeds and nothing is stripped — a pure no-op there.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import "CLDRebind.h"
#import "CLDLogger.h"

extern NSString *CLDInstalledBundleID(void);

static OSStatus (*gCopy)(CFDictionaryRef, CFTypeRef *);
static OSStatus (*gAdd)(CFDictionaryRef, CFTypeRef *);
static OSStatus (*gUpdate)(CFDictionaryRef, CFDictionaryRef);
static OSStatus (*gDelete)(CFDictionaryRef);

static BOOL gLog = YES;

// 0.86 (owner: «через Sideloadly / iloader не входит, „слишком много попыток“, всегда — найди точную
// причину»): a TRACE of TikTok's keychain traffic, so one log from a failed login says whether the
// keychain is still the cause. The first 80 calls: function, item class, service, access group asked,
// status (and the status after the group fallback). No account names, no data — only labels.
static int gTraceN = 0;
static NSString *CLDKCStr(CFDictionaryRef q, CFStringRef key) {
    if (!q) return @"-";
    CFTypeRef v = CFDictionaryGetValue(q, key);
    if (!v || CFGetTypeID(v) != CFStringGetTypeID()) return @"-";
    NSString *str = (__bridge NSString *)v;
    return str.length > 48 ? [[str substringToIndex:48] stringByAppendingString:@"…"] : str;
}
// 2.0 (owner: «после переключения на один акк, а потом на второй — ошибка „слишком много попыток“»): the trace was
// spent at launch; an account switch arms it again, so the log shows exactly what the switch asks of the keychain.
void CLDKeychainTraceRearm(void) { gTraceN = 0; CLDLog(@"kc: account switch — keychain trace on again"); }
static void CLDKCTrace(const char *fn, CFDictionaryRef q, OSStatus first, OSStatus final) {
    if (gTraceN >= 80) return;
    gTraceN++;
    CLDLog(@"kc %s class=%@ svc=%@ group=%@ → %d%@", fn, CLDKCStr(q, kSecClass), CLDKCStr(q, kSecAttrService),
           CLDKCStr(q, kSecAttrAccessGroup), (int)first, final != first ? [NSString stringWithFormat:@" → %d", (int)final] : @"");
}
static void CLDKCNote(const char *fn, OSStatus first, OSStatus second) {
    static int n = 0;
    if (!gLog || n >= 20) return;
    n++;
    CLDLog(@"keychain: %s %d → stripped group → %d", fn, (int)first, (int)second);
}

// A copy of the query without kSecAttrAccessGroup, or NULL when it had none (nothing to retry).
static CFDictionaryRef CLDStripGroup(CFDictionaryRef query) {
    if (!query || !CFDictionaryContainsKey(query, kSecAttrAccessGroup)) return NULL;
    CFMutableDictionaryRef m = CFDictionaryCreateMutableCopy(NULL, 0, query);
    CFDictionaryRemoveValue(m, kSecAttrAccessGroup);
    return m;
}

static BOOL CLDGroupFail(OSStatus s) {
    return s == errSecMissingEntitlement || s == errSecParam || s == errSecNoAccessForItem;
}

// 0.88 (owner: «через Sideloadly / iloader всё равно не входит, слишком много попыток — сделай чтобы
// работало»): on a re-signed build the ByteDance keychain groups (MJ797D8U6F.*) NEVER work — every
// SecItem call with one fails -34018 and the on-error retry doubled the keychain traffic, which could
// still trip the server's rate limit. When the identity probe shows a non-original team (set below),
// the access group is stripped PROACTIVELY on the first call, so TikTok's session always lands in the
// app's own default group and reads back the same way. On TrollStore (original identity) this stays
// off and the original group is used untouched.
static BOOL gStripAlways = NO;

static OSStatus CLDCopy(CFDictionaryRef query, CFTypeRef *result) {
    CFDictionaryRef pre = gStripAlways ? CLDStripGroup(query) : NULL;
    OSStatus s = gCopy(pre ? pre : query, result);
    if (pre) CFRelease(pre);
    if (!CLDGroupFail(s) || pre) { CLDKCTrace("Copy", query, s, s); return s; }
    CFDictionaryRef q = CLDStripGroup(query);
    if (!q) { CLDKCTrace("Copy", query, s, s); return s; }
    OSStatus s2 = gCopy(q, result);
    CLDKCNote("CopyMatching", s, s2);
    CFRelease(q);
    OSStatus out = s2 == errSecSuccess ? s2 : s;
    CLDKCTrace("Copy", query, s, s2);
    return out;
}

static OSStatus CLDAdd(CFDictionaryRef attrs, CFTypeRef *result) {
    CFDictionaryRef pre = gStripAlways ? CLDStripGroup(attrs) : NULL;
    OSStatus s = gAdd(pre ? pre : attrs, result);
    if (pre) CFRelease(pre);
    if (!CLDGroupFail(s) || pre) { CLDKCTrace("Add", attrs, s, s); return s; }
    CFDictionaryRef q = CLDStripGroup(attrs);
    if (!q) { CLDKCTrace("Add", attrs, s, s); return s; }
    OSStatus s2 = gAdd(q, result);
    CLDKCNote("Add", s, s2);
    CFRelease(q);
    CLDKCTrace("Add", attrs, s, s2);
    return s2 == errSecSuccess || s2 == errSecDuplicateItem ? s2 : s;
}

static OSStatus CLDUpdate(CFDictionaryRef query, CFDictionaryRef attrs) {
    CFDictionaryRef pre = gStripAlways ? CLDStripGroup(query) : NULL;
    OSStatus s = gUpdate(pre ? pre : query, attrs);
    if (pre) CFRelease(pre);
    if (!CLDGroupFail(s) || pre) { CLDKCTrace("Update", query, s, s); return s; }
    CFDictionaryRef q = CLDStripGroup(query);
    if (!q) { CLDKCTrace("Update", query, s, s); return s; }
    OSStatus s2 = gUpdate(q, attrs);
    CLDKCNote("Update", s, s2);
    CFRelease(q);
    CLDKCTrace("Update", query, s, s2);
    return s2 == errSecSuccess ? s2 : s;
}

static OSStatus CLDDelete(CFDictionaryRef query) {
    CFDictionaryRef pre = gStripAlways ? CLDStripGroup(query) : NULL;
    OSStatus s = gDelete(pre ? pre : query);
    if (pre) CFRelease(pre);
    if (!CLDGroupFail(s) || pre) { CLDKCTrace("Delete", query, s, s); return s; }
    CFDictionaryRef q = CLDStripGroup(query);
    if (!q) { CLDKCTrace("Delete", query, s, s); return s; }
    OSStatus s2 = gDelete(q);
    CLDKCNote("Delete", s, s2);
    CFRelease(q);
    CLDKCTrace("Delete", query, s, s2);
    return s2 == errSecSuccess || s2 == errSecItemNotFound ? s2 : s;
}

void CLDKeychainFixInit(void) {
    const char *app = [NSBundle.mainBundle.bundlePath fileSystemRepresentation];
    CLDRebinding rb[] = {
        { "SecItemCopyMatching", (void *)CLDCopy,   (void **)&gCopy },
        { "SecItemAdd",          (void *)CLDAdd,    (void **)&gAdd },
        { "SecItemUpdate",       (void *)CLDUpdate, (void **)&gUpdate },
        { "SecItemDelete",       (void *)CLDDelete, (void **)&gDelete },
    };
    int n = CLDRebindSymbols(rb, sizeof rb / sizeof rb[0], app, "MeowTok.dylib");
    // If an image bound a symbol after our first pass (lazy), the originals are still filled by
    // the rebinder; a missing original means that function was not imported, so our wrapper would
    // deadlink — guard each.
    if (!gCopy)   gCopy   = (void *)SecItemCopyMatching;
    if (!gAdd)    gAdd    = (void *)SecItemAdd;
    if (!gUpdate) gUpdate = (void *)SecItemUpdate;
    if (!gDelete) gDelete = (void *)SecItemDelete;
    CLDLog(@"keychain fix: rebound %d SecItem slots (fallback on -34018, strips access group)", n);
    // The signature's real identity: the default keychain group is «<team id>.<signed bundle id>».
    // A throw-away item (our own service name) is added without a group and read back.
    NSDictionary *probe = @{ (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                             (__bridge id)kSecAttrService: @"meowtok.identity.probe",
                             (__bridge id)kSecAttrAccount: @"probe",
                             (__bridge id)kSecValueData: [@"1" dataUsingEncoding:NSUTF8StringEncoding],
                             (__bridge id)kSecReturnAttributes: @YES };
    CFTypeRef attrs = NULL;
    OSStatus ps = gAdd((__bridge CFDictionaryRef)probe, &attrs);
    if (ps == errSecDuplicateItem) {
        NSDictionary *q = @{ (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                             (__bridge id)kSecAttrService: @"meowtok.identity.probe",
                             (__bridge id)kSecReturnAttributes: @YES };
        ps = gCopy((__bridge CFDictionaryRef)q, &attrs);
    }
    NSString *group = attrs ? ((__bridge NSDictionary *)attrs)[(__bridge id)kSecAttrAccessGroup] : nil;
    if (attrs) CFRelease(attrs);
    // Re-signed (any team but ByteDance's MJ797D8U6F): strip the ByteDance group on every call from now
    // on, so login never trips -34018 (and so no doubled keychain traffic). On the original identity
    // (TrollStore) the group is kept. If the probe could not read a group, assume re-signed by the
    // bundle's own default group prefix is unknown → strip, since the common install IS a re-sign.
    gStripAlways = ![group hasPrefix:@"MJ797D8U6F."];
    CLDLog(@"identity: bundle id %@, default keychain group %@ (probe %d)%@ — %@", CLDInstalledBundleID() ?: NSBundle.mainBundle.bundleIdentifier,
           group ?: @"?", (int)ps, [group hasPrefix:@"MJ797D8U6F."] ? @" — original TikTok team" : @" — re-signed (another team)",
           gStripAlways ? @"stripping ByteDance keychain group on all calls" : @"keeping original keychain group");
}
