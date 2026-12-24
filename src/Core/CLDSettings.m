// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDSettings.h"
#import "CLDLogger.h"
#import <Security/Security.h>
#import <arpa/inet.h>
#import <math.h>
#import <os/lock.h>
#import <stdatomic.h>
#import "CLDBrandLock.h"

// Build-integrity lock (CLDIntegrity.m): features are off on a modified / unsigned build too.
BOOL CLDIntegrityOK(void);
BOOL CLDModDisabled(void);   // 2.1.1 version gate (CLDVersionGate.m): a revoked version reads every switch as off
static inline BOOL CLDGuardOK(void) { return CLDBrandOK() && CLDIntegrityOK() && !CLDModDisabled(); }

// A feature's master switch. When the brand lock is tripped (the mod was rebranded) these
// all read as off, so every cosmetic feature quietly stops. Appearance / per-device keys
// (accent, region, konata files, …) are left alone — they do nothing on their own.
static BOOL CLDFeatureKey(NSString *k) {
    return [k hasPrefix:@"feature."] || [k hasPrefix:@"fun."];
}

NSString * const CLDSettingsDidChangeNotification = @"CLDSettingsDidChangeNotification";

static NSString * const kSuite  = @"com.claudetok.ios.settings";
static NSString * const kMode   = @"cld.mode";
static NSString * const kAccent = @"cld.accent";

// Read cache (0.57 optimisation): the hooks ask for flags on every label / layer / image change,
// and each NSUserDefaults read takes a lock and searches its domains. Values are kept in memory
// and dropped on ANY defaults change in the process (our setters, other modules writing the suite
// directly, registerDefaults) — so a read never returns something stale.
static os_unfair_lock gCacheLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary *gCache;
static uint64_t gCacheGen = 1;
static void CLDCacheClear(void) {
    os_unfair_lock_lock(&gCacheLock);
    [gCache removeAllObjects];
    gCacheGen++;
    os_unfair_lock_unlock(&gCacheLock);
}

static _Atomic int gPerf = -1;   // -1: not read since the last change

@implementation CLDSettings {
    NSUserDefaults *_db;
}

+ (instancetype)shared {
    static CLDSettings *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [CLDSettings new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _db = [[NSUserDefaults alloc] initWithSuiteName:kSuite] ?: NSUserDefaults.standardUserDefaults;
        [_db registerDefaults:@{
            @"deleted.badge": @YES,
            @"ui.notchLogo": @YES,
            @"ui.notchLogoMode": @0,
            @"feature.hideAds": @YES,
            @"comments.repost": @YES,
            @"feature.seekWave": @YES,
            @"sponsor.markers": @YES,
            @"sponsor.subtitles": @YES,
            @"sponsor.merge": @YES,
            @"sponsor.notify": @YES,
            @"sponsor.stats": @YES,
            @"sponsor.cloudSync": @YES,
            @"sponsor.autoLearn": @YES,
        }];
        gCache = [NSMutableDictionary dictionary];
        NSUserDefaults *db = _db;
        [NSNotificationCenter.defaultCenter addObserverForName:NSUserDefaultsDidChangeNotification object:nil queue:nil
                                                    usingBlock:^(NSNotification *n) {
            // Ignore TikTok's frequent standardUserDefaults churn when we have our own suite.
            if (n.object == NSUserDefaults.standardUserDefaults && db != NSUserDefaults.standardUserDefaults) return;
            atomic_store_explicit(&gPerf, -1, memory_order_relaxed);
            CLDCacheClear();
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:@"UIApplicationDidEnterBackgroundNotification" object:nil queue:nil
                                                    usingBlock:^(__unused NSNotification *x) { [db synchronize]; }];
        [NSNotificationCenter.defaultCenter addObserverForName:@"UIApplicationWillTerminateNotification" object:nil queue:nil
                                                    usingBlock:^(__unused NSNotification *x) { [db synchronize]; }];
    }
    return self;
}

// 2.1.40 «Режим производительности» (perf.mode; owner: «мод вырубает тяжёлые анимации и всё, что сильно влияет на
// производительность, при этом остаются лёгкие и красивые анимации»). While it is on, the heavy effects read as off, and
// what the user chose for them stays stored (the menu shows it, and it is back as soon as the mode is off):
// motion blur, motion cues, zero gravity, fake lags, Konata, the adaptive interface, the ambient glow, the flowing nicks
// and their particles, the feed's scroll effects. The glass bar drops its bent rim and the bent lens (CLDM3Hook.x).
static BOOL CLDHeavyBool(NSString *k) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = [NSSet setWithArray:@[@"fun.motionBlur", @"fun.motionCues", @"fun.zeroG", @"fun.lags", @"feature.konata",
                                     @"feature.adaptiveUI", @"video.ambient", @"nick.shimmer", @"nick.particles"]];
    });
    return k && [keys containsObject:k];
}
static BOOL CLDHeavyInt(NSString *k) { return [k isEqualToString:@"feed.scrollAnim"]; }

- (void)notifyChanged {
    atomic_store_explicit(&gPerf, -1, memory_order_relaxed);
    CLDCacheClear();
    if (NSThread.isMainThread) {
        [NSNotificationCenter.defaultCenter postNotificationName:CLDSettingsDidChangeNotification object:self];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter postNotificationName:CLDSettingsDidChangeNotification object:self];
        });
    }
}

#pragma mark - Appearance

- (CLDMode)mode {
    id v = [self cachedObjectForKey:kMode];
    return [v respondsToSelector:@selector(integerValue)] ? (CLDMode)[v integerValue] : CLDModeMaterial;
}
- (CLDAccent)accent {
    // Unset key → brand palette; an explicit Green (0) choice is kept.
    id v = [self cachedObjectForKey:kAccent];
    return [v respondsToSelector:@selector(integerValue)] ? (CLDAccent)[v integerValue] : CLDAccentCloud;
}

- (void)setMode:(CLDMode)mode {
    if ([self persistedValueForKey:kMode] && self.mode == mode) return;
    [_db setInteger:mode forKey:kMode];
    [self notifyChanged];
}
- (void)setAccent:(CLDAccent)accent {
    if ([self persistedValueForKey:kAccent] && self.accent == accent) return;
    [_db setInteger:accent forKey:kAccent];
    [self notifyChanged];
}

#pragma mark - Generic flags

// Single-key lookup in the suite's persisted domain (avoids copying the entire suite dictionary).
- (id)persistedValueForKey:(NSString *)key {
    if (!key) return nil;
    if (_db != NSUserDefaults.standardUserDefaults) {
        return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)kSuite));
    }
    return [_db objectForKey:key];
}

// The raw stored object (NSNull = unset), through the cache.
- (id)cachedObjectForKey:(NSString *)key {
    if (!key) return nil;
    os_unfair_lock_lock(&gCacheLock);
    id v = gCache[key];
    uint64_t gen = gCacheGen;
    os_unfair_lock_unlock(&gCacheLock);
    if (v) return v == NSNull.null ? nil : v;
    v = [_db objectForKey:key];
    os_unfair_lock_lock(&gCacheLock);
    if (gen == gCacheGen) {
        if (gCache.count > 600) [gCache removeAllObjects];
        gCache[key] = v ?: NSNull.null;
    }
    os_unfair_lock_unlock(&gCacheLock);
    return v;
}

// Features with no menu toggle remain always on; features with an explicit user toggle (such as
// feature.hideAds and comments.repost) default to YES via registerDefaults so turning them off persists.
static BOOL CLDAlwaysOn(NSString *key) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = [NSSet setWithArray:@[@"feed.noRepeats", @"comments.copyNoAt",
                                     @"feature.readAll", @"story.likeCount", @"nick.shimmer", @"nick.particles"]];
    });
    return key && [keys containsObject:key];
}
- (BOOL)perfMode {
    int p = atomic_load_explicit(&gPerf, memory_order_relaxed);
    if (p < 0) {
        os_unfair_lock_lock(&gCacheLock);
        uint64_t gen = gCacheGen;
        os_unfair_lock_unlock(&gCacheLock);
        id v = [self cachedObjectForKey:@"perf.mode"];
        p = [v respondsToSelector:@selector(boolValue)] && [v boolValue] ? 1 : 0;
        os_unfair_lock_lock(&gCacheLock);
        if (gen == gCacheGen) {
            atomic_store_explicit(&gPerf, p, memory_order_relaxed);
        }
        os_unfair_lock_unlock(&gCacheLock);
    }
    return p == 1;
}
- (BOOL)storedBoolForKey:(NSString *)key {
    if (CLDFeatureKey(key) && !CLDGuardOK()) return NO;
    if (CLDAlwaysOn(key)) return YES;
    id v = [self cachedObjectForKey:key];
    return [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : NO;
}
- (BOOL)boolForKey:(NSString *)key {
    if (atomic_load_explicit(&gPerf, memory_order_relaxed) != 0 && [self perfMode] && CLDHeavyBool(key)) return NO;
    return [self storedBoolForKey:key];
}
- (NSInteger)storedIntegerForKey:(NSString *)key {
    id v = [self cachedObjectForKey:key];
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 0;
}
- (NSInteger)integerForKey:(NSString *)key {
    if (atomic_load_explicit(&gPerf, memory_order_relaxed) != 0 && [self perfMode] && CLDHeavyInt(key)) return 0;
    return [self storedIntegerForKey:key];
}

- (void)setBool:(BOOL)value forKey:(NSString *)key {
    if (!key) return;
    id cur = [self persistedValueForKey:key];
    if ([cur isKindOfClass:NSNumber.class] && [cur boolValue] == value && [cur integerValue] == (value ? 1 : 0)) return;
    [_db setBool:value forKey:key];
    [self notifyChanged];
}
- (void)setInteger:(NSInteger)value forKey:(NSString *)key {
    if (!key) return;
    id cur = [self persistedValueForKey:key];
    if ([cur isKindOfClass:NSNumber.class] && [cur integerValue] == value) return;
    [_db setInteger:value forKey:key];
    [self notifyChanged];
}

- (id)objectForKey:(NSString *)key {
    // «unset = on» features read the raw object; hand them an explicit off when locked.
    if (CLDFeatureKey(key) && !CLDGuardOK()) return @NO;
    if (atomic_load_explicit(&gPerf, memory_order_relaxed) != 0 && [self perfMode] && (CLDHeavyBool(key) || CLDHeavyInt(key))) return @NO;
    if (CLDAlwaysOn(key)) return @YES;
    return [self cachedObjectForKey:key];
}
- (void)setObject:(id)value forKey:(NSString *)key {
    if (!key) return;
    if (value && ![NSPropertyListSerialization propertyList:value isValidForFormat:NSPropertyListBinaryFormat_v1_0]) {
        CLDLog(@"settings: refused non-plist value for %@", key);
        return;
    }
    id cur = [self persistedValueForKey:key];
    if (cur == value || (cur && value && [cur isEqual:value])) return;
    if (value) [_db setObject:value forKey:key]; else [_db removeObjectForKey:key];
    [self notifyChanged];
}
// 2.1.47 (owner: «мод нагревает телефон»): a data cache (the badge server's lists, a count, what was seen last) is
// written without telling the whole app that its settings changed: every listener re-styled its screens for it,
// every 30-90 s. An unchanged value is not written at all.
- (void)setQuietObject:(id)value forKey:(NSString *)key {
    if (!key) return;
    if (value && ![NSPropertyListSerialization propertyList:value isValidForFormat:NSPropertyListBinaryFormat_v1_0]) return;
    id cur = [_db objectForKey:key];
    if (cur == value || (value && [cur isEqual:value])) return;
    if (value) [_db setObject:value forKey:key]; else [_db removeObjectForKey:key];
    os_unfair_lock_lock(&gCacheLock);
    [gCache removeObjectForKey:key];
    gCacheGen++;
    os_unfair_lock_unlock(&gCacheLock);
}

// 2.1.6 (owner: «свой цвет интерфейса после перезапуска меняется на другой»): NSUserDefaults writes its file a little
// later; the mod's restart (exit right after a change) and a quick swipe-away could lose the last values. The suite
// is written out before every exit the mod makes and whenever TikTok leaves the screen.
- (void)flush { [_db synchronize]; }

- (void)registerDefaults:(NSDictionary<NSString *,id> *)defaults {
    [_db registerDefaults:defaults];
    CLDCacheClear();
}

#pragma mark - JSON export / import

// Ours by prefix; journals / caches / secrets / security locks are excluded from settings export/import.
static BOOL CLDIsSettingKey(NSString *k) {
    static NSArray *prefixes, *skip;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        prefixes = @[@"cld.", @"app.", @"pip.", @"offline.", @"emoji.", @"links.", @"feature.", @"feed.", @"inbox.", @"stickers.", @"avatar.", @"font.", @"accent.", @"comments.", @"typing.", @"region.", @"videoMeta.", @"notices.", @"privacy.", @"sponsor.", @"chat.", @"video.", @"speed.", @"story.", @"vibe.",
                     @"oled.", @"motionBlur.", @"streak.", @"fun.", @"appIcon.", @"covers.", @"konata.", @"theme.", @"tabbar.", @"menu.",
                     @"design.", @"newYear.", @"autoScroll.", @"like.", @"seekWave.", @"download.", @"profile.", @"perf.", @"topTabs.", @"hide.", @"fx.", @"update.", @"repost.", @"deleted.", @"ghost.", @"ui.", @"screamer."];
        // Per-device files, fingerprints, caches, security controls, debug overrides, and secrets are excluded.
        skip = @[@"streak.journal", @"streak.lastCheck", @"streak.state", @"streak.sent", @"streak.consent", @"streak.known",
                 @"streak.contacts", @"streak.convSent", @"streak.lastSent", @"streak.ledger", @"streak.server.", @"streak.auth.",
                 @"konata.sound", @"konata.image", @"deleted.kept",
                 @"sponsor.deviceID", @"sponsor.learnedPack", @"sponsor.learnedVer", @"sponsor.learnModel",
                 @"update.latest", @"update.latestBuild", @"update.notified",
                 @"cld.crash.seen", @"cld.flex.lastLog", @"cld.feed.seen", @"cld.emoji.urlMap", @"cld.lock.",
                 @"comments.bg", @"font.custom", @"font.customCyrillic", @"emoji.font", @"avatar.myFiles",
                 @"story.watched", @"privacy.lockedChats", @"privacy.lock", @"privacy.protect", @"hide.topTabs.known",
                 @"debug.", @"flags.", @"social.secret.", @"verify.holder.", @"meow.badges.ghToken", @"meowtok.music."];
    });
    if (![k isKindOfClass:NSString.class] || !k.length || k.length > 128) return NO;
    for (NSString *s in skip) if ([k hasPrefix:s]) return NO;
    for (NSString *p in prefixes) if ([k hasPrefix:p]) return YES;
    return NO;
}

static BOOL CLDIsJSONValueDepth(id v, NSUInteger depth) {
    if (depth > 8) return NO;
    if ([v isKindOfClass:NSString.class]) return ((NSString *)v).length <= 16384;
    if ([v isKindOfClass:NSNumber.class]) {
        double d = [v doubleValue];
        return isfinite(d);
    }
    if ([v isKindOfClass:NSArray.class]) {
        NSArray *arr = (NSArray *)v;
        if (arr.count > 256) return NO;
        for (id x in arr) if (!CLDIsJSONValueDepth(x, depth + 1)) return NO;
        return YES;
    }
    if ([v isKindOfClass:NSDictionary.class]) {
        NSDictionary *dict = (NSDictionary *)v;
        if (dict.count > 256) return NO;
        for (id k in dict) {
            if (![k isKindOfClass:NSString.class] || ((NSString *)k).length > 128) return NO;
            if (!CLDIsJSONValueDepth(dict[k], depth + 1)) return NO;
        }
        return YES;
    }
    return NO;
}

static BOOL CLDIsJSONValue(id v) {
    return CLDIsJSONValueDepth(v, 0);
}

static BOOL CLDKeyMustBeNumber(NSString *k) {
    if ([k hasPrefix:@"feature."] || [k hasPrefix:@"ghost."]) return YES;
    static NSSet<NSString *> *numKeys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        numKeys = [NSSet setWithArray:@[
            kMode, kAccent, @"font.scalePct", @"font.family", @"autoScroll.seconds",
            @"design.style", @"accent.saturation", @"deleted.alpha", @"deleted.badge", @"deleted.style",
            @"covers.radius", @"ui.notchLogo", @"ui.notchLogoMode", @"perf.mode",
            @"typing.style", @"typing.speed", @"typing.delete", @"typing.caret",
            @"newYear.palette", @"theme.newYear", @"feed.scrollAnim", @"sponsor.mode",
            @"comments.repost", @"comments.copyNoAt", @"comments.full",
        ]];
    });
    return [numKeys containsObject:k];
}

static id CLDSanitizeImportedValue(NSString *k, id v, NSDictionary *regDefaults) {
    id defVal = regDefaults[k];
    if (defVal) {
        if ([defVal isKindOfClass:NSNumber.class] && ![v isKindOfClass:NSNumber.class]) return nil;
        if ([defVal isKindOfClass:NSString.class] && ![v isKindOfClass:NSString.class]) return nil;
        if ([defVal isKindOfClass:NSArray.class] && ![v isKindOfClass:NSArray.class]) return nil;
        if ([defVal isKindOfClass:NSDictionary.class] && ![v isKindOfClass:NSDictionary.class]) return nil;
    }
    if (CLDKeyMustBeNumber(k) && ![v isKindOfClass:NSNumber.class]) return nil;
    if ([k isEqualToString:kMode]) {
        NSInteger m = [v integerValue];
        return (m == CLDModeMaterial || m == CLDModeBlur) ? @(m) : @(CLDModeMaterial);
    }
    if ([k isEqualToString:kAccent]) {
        NSInteger a = [v integerValue];
        return (a >= CLDAccentGreen && a <= CLDAccentGraphite) ? @(a) : @(CLDAccentCloud);
    }
    if ([k isEqualToString:@"font.scalePct"]) {
        NSInteger p = [v integerValue];
        return @(MAX(70, MIN(150, p)));
    }
    if ([k isEqualToString:@"autoScroll.seconds"]) {
        NSInteger sec = [v integerValue];
        return @(MAX(1, MIN(300, sec)));
    }
    if ([k isEqualToString:@"design.style"]) {
        NSInteger ds = [v integerValue];
        return @(MAX(0, MIN(3, ds)));
    }
    if ([k isEqualToString:@"accent.saturation"]) {
        double sat = [v doubleValue];
        return @(MAX(0.0, MIN(2.0, sat)));
    }
    if ([k isEqualToString:@"deleted.alpha"]) {
        double al = [v doubleValue];
        return @(MAX(0.15, MIN(1.0, al)));
    }
    if ([k isEqualToString:@"covers.radius"]) {
        double r = [v doubleValue];
        return @(MAX(0.0, MIN(32.0, r)));
    }
    if ([k isEqualToString:@"ui.notchLogoMode"]) {
        NSInteger m = [v integerValue];
        return @(m == 1 ? 1 : 0);
    }
    return v;
}

- (NSDictionary<NSString *, id> *)exportAll {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSDictionary *reg = [_db volatileDomainForName:NSRegistrationDomain];
    for (NSString *k in reg) if (CLDIsSettingKey(k) && CLDIsJSONValue(reg[k])) out[k] = reg[k];
    NSDictionary *mine = [_db persistentDomainForName:kSuite];
    for (NSString *k in mine) if (CLDIsSettingKey(k) && CLDIsJSONValue(mine[k])) out[k] = mine[k];
    return out;
}

- (NSUInteger)importAll:(NSDictionary<NSString *, id> *)values {
    if (![values isKindOfClass:NSDictionary.class]) return 0;
    NSDictionary *reg = [_db volatileDomainForName:NSRegistrationDomain] ?: @{};
    NSUInteger n = 0;
    for (NSString *k in values) {
        if (n >= 256) break;
        id v = values[k];
        if (!CLDIsSettingKey(k) || !CLDIsJSONValue(v)) continue;
        v = CLDSanitizeImportedValue(k, v, reg);
        if (!v || ![NSPropertyListSerialization propertyList:v isValidForFormat:NSPropertyListBinaryFormat_v1_0]) continue;
        [_db setObject:v forKey:k];
        n++;
    }
    if (n) [self notifyChanged];
    return n;
}

@end

BOOL CLDPerfMode(void) { return [CLDSettings.shared perfMode]; }

#pragma mark - Keychain secret storage & HTTPS URL guard

static NSString * const kCLDSecretService = @"meowtok.secrets";

static NSDictionary *CLDSecretBaseQuery(NSString *account) {
    return @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kCLDSecretService,
        (__bridge id)kSecAttrAccount: account,
    };
}

NSString *CLDSecretGet(NSString *account) {
    if (![account isKindOfClass:NSString.class] || !account.length) return nil;
    NSMutableDictionary *q = [CLDSecretBaseQuery(account) mutableCopy];
    q[(__bridge id)kSecReturnData] = @YES;
    q[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef out = NULL;
    OSStatus st = SecItemCopyMatching((__bridge CFDictionaryRef)q, &out);
    if (st != errSecSuccess || !out) return nil;
    NSData *d = (__bridge_transfer NSData *)out;
    NSString *s = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    return s.length ? s : nil;
}

BOOL CLDSecretDelete(NSString *account) {
    if (![account isKindOfClass:NSString.class] || !account.length) return NO;
    OSStatus st = SecItemDelete((__bridge CFDictionaryRef)CLDSecretBaseQuery(account));
    return st == errSecSuccess || st == errSecItemNotFound;
}

BOOL CLDSecretSet(NSString *account, NSString *value) {
    if (![account isKindOfClass:NSString.class] || !account.length) return NO;
    if (!value.length) {
        return CLDSecretDelete(account);
    }
    NSData *data = [value dataUsingEncoding:NSUTF8StringEncoding];
    if (!data.length) return NO;
    NSDictionary *base = CLDSecretBaseQuery(account);
    NSDictionary *upd = @{
        (__bridge id)kSecValueData: data,
        (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    };
    OSStatus st = SecItemUpdate((__bridge CFDictionaryRef)base, (__bridge CFDictionaryRef)upd);
    if (st == errSecItemNotFound) {
        NSMutableDictionary *q = [base mutableCopy];
        q[(__bridge id)kSecValueData] = data;
        q[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
        st = SecItemAdd((__bridge CFDictionaryRef)q, NULL);
    }
    if (st != errSecSuccess) {
        CLDLog(@"keychain: save failed for %@ (status %d)", account, (int)st);
        return NO;
    }
    return YES;
}

NSString *CLDSecretMigrateFromDefaults(NSString *account, NSUserDefaults *defaults, NSString *legacyKey) {
    if (![account isKindOfClass:NSString.class] || !account.length) return nil;
    NSMutableDictionary *q = [CLDSecretBaseQuery(account) mutableCopy];
    q[(__bridge id)kSecReturnData] = @YES;
    q[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef out = NULL;
    OSStatus st = SecItemCopyMatching((__bridge CFDictionaryRef)q, &out);
    if (st == errSecSuccess && out) {
        NSData *d = (__bridge_transfer NSData *)out;
        NSString *kc = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
        if (kc.length) {
            if (defaults && legacyKey.length && [defaults objectForKey:legacyKey]) {
                [defaults removeObjectForKey:legacyKey];
            }
            return kc;
        }
    } else if (out) {
        CFRelease(out);
    }
    if (!defaults || !legacyKey.length) return nil;
    id raw = [defaults objectForKey:legacyKey];
    if (![raw isKindOfClass:NSString.class] || !((NSString *)raw).length) return nil;
    NSString *legacy = (NSString *)raw;
    // Only migrate into Keychain when the item truly does not exist yet (not on transient lock/interaction error).
    if (st == errSecItemNotFound && CLDSecretSet(account, legacy)) {
        [defaults removeObjectForKey:legacyKey];
    }
    return legacy;
}

static BOOL CLDIsPublicIPv4(uint32_t ip) {
    uint8_t a = (uint8_t)(ip >> 24), b = (uint8_t)((ip >> 16) & 0xFF);
    if (a == 0 || a == 10 || a == 127) return NO;                     // 0.0.0.0/8, 10/8, 127/8
    if (a == 169 && b == 254) return NO;                              // 169.254/16 link-local / cloud metadata
    if (a == 172 && b >= 16 && b <= 31) return NO;                    // 172.16/12
    if (a == 192 && b == 168) return NO;                              // 192.168/16
    if (a == 100 && b >= 64 && b <= 127) return NO;                   // 100.64/10 CGNAT
    if (a >= 224) return NO;                                          // multicast / reserved
    return YES;
}

BOOL CLDIsSafeHost(NSString *host) {
    if (![host isKindOfClass:NSString.class] || !host.length || host.length > 253) return NO;
    NSString *h = host.lowercaseString;
    while ([h hasSuffix:@"."]) h = [h substringToIndex:h.length - 1];
    if (!h.length) return NO;
    if ([h isEqualToString:@"localhost"] || [h hasSuffix:@".localhost"] || [h hasSuffix:@".local"] || [h hasSuffix:@".internal"]) return NO;
    // Strip IPv6 brackets if present
    NSString *ipStr = ([h hasPrefix:@"["] && [h hasSuffix:@"]"] && h.length > 2) ? [h substringWithRange:NSMakeRange(1, h.length - 2)] : h;
    // Reject zone IDs (fe80::1%en0)
    if ([ipStr containsString:@"%"]) return NO;
    struct in_addr v4;
    if (inet_pton(AF_INET, ipStr.UTF8String, &v4) == 1 || inet_aton(ipStr.UTF8String, &v4) == 1) {
        return CLDIsPublicIPv4(ntohl(v4.s_addr));
    }
    struct in6_addr v6;
    if (inet_pton(AF_INET6, ipStr.UTF8String, &v6) == 1) {
        if (IN6_IS_ADDR_LOOPBACK(&v6) || IN6_IS_ADDR_UNSPECIFIED(&v6) || IN6_IS_ADDR_LINKLOCAL(&v6) ||
            IN6_IS_ADDR_MULTICAST(&v6) || IN6_IS_ADDR_SITELOCAL(&v6)) return NO;
        if ((v6.s6_addr[0] & 0xFE) == 0xFC) return NO;                    // fc00::/7 ULA
        if (IN6_IS_ADDR_V4MAPPED(&v6) || IN6_IS_ADDR_V4COMPAT(&v6)) {
            uint32_t mapped = ((uint32_t)v6.s6_addr[12] << 24) | ((uint32_t)v6.s6_addr[13] << 16) |
                              ((uint32_t)v6.s6_addr[14] << 8)  |  (uint32_t)v6.s6_addr[15];
            return CLDIsPublicIPv4(mapped);
        }
        return YES;
    }
    return [h containsString:@"."];
}

BOOL CLDIsSafeHTTPSURL(NSURL *url) {
    if (![url isKindOfClass:NSURL.class]) return NO;
    if (![url.scheme.lowercaseString isEqualToString:@"https"]) return NO;
    if (url.user.length || url.password.length) return NO;
    return CLDIsSafeHost(url.host);
}
