// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDSettings.h"
#import "CLDLogger.h"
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
        id v = [self cachedObjectForKey:@"perf.mode"];
        p = [v respondsToSelector:@selector(boolValue)] && [v boolValue] ? 1 : 0;
        atomic_store_explicit(&gPerf, p, memory_order_relaxed);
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

// Ours by prefix; journals / caches / per-device state are not settings.
static BOOL CLDIsSettingKey(NSString *k) {
    static NSArray *prefixes, *skip;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        prefixes = @[@"cld.", @"app.", @"pip.", @"offline.", @"emoji.", @"links.", @"feature.", @"feed.", @"inbox.", @"stickers.", @"avatar.", @"font.", @"accent.", @"comments.", @"typing.", @"region.", @"videoMeta.", @"notices.", @"privacy.", @"flags.", @"sponsor.", @"chat.", @"video.", @"speed.", @"story.", @"vibe.",
                     @"oled.", @"motionBlur.", @"streak.", @"fun.", @"appIcon.", @"covers.", @"konata.", @"theme.", @"tabbar.", @"menu.",
                     @"design.", @"newYear.", @"autoScroll.", @"like.", @"seekWave.", @"download.", @"profile.", @"perf.", @"topTabs.", @"hide.", @"fx.", @"update.", @"repost.", @"debug.", @"deleted.", @"ghost.", @"ui.", @"screamer."];
        // Per-device files, fingerprints, caches, and private state are excluded from settings export/import.
        skip = @[@"streak.journal", @"streak.lastCheck", @"streak.state", @"streak.sent", @"streak.consent", @"streak.known",
                 @"streak.contacts", @"streak.convSent", @"streak.lastSent", @"streak.ledger", @"streak.server.",
                 @"konata.sound", @"konata.image", @"deleted.kept",
                 @"sponsor.deviceID", @"sponsor.learnedPack", @"sponsor.learnedVer", @"sponsor.learnModel",
                 @"update.latest", @"update.latestBuild", @"update.notified",
                 @"cld.crash.seen", @"cld.flex.lastLog", @"cld.feed.seen", @"cld.emoji.urlMap",
                 @"comments.bg", @"font.custom", @"font.customCyrillic", @"emoji.font", @"avatar.myFiles",
                 @"story.watched", @"privacy.lockedChats", @"hide.topTabs.known"];
    });
    if (![k isKindOfClass:NSString.class]) return NO;
    for (NSString *s in skip) if ([k hasPrefix:s]) return NO;
    for (NSString *p in prefixes) if ([k hasPrefix:p]) return YES;
    return NO;
}

static BOOL CLDIsJSONValue(id v) {
    if ([v isKindOfClass:NSString.class] || [v isKindOfClass:NSNumber.class]) return YES;
    if ([v isKindOfClass:NSArray.class]) { for (id x in v) if (!CLDIsJSONValue(x)) return NO; return YES; }
    if ([v isKindOfClass:NSDictionary.class]) {
        for (id k in v) if (![k isKindOfClass:NSString.class] || !CLDIsJSONValue(v[k])) return NO;
        return YES;
    }
    return NO;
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
    NSUInteger n = 0;
    for (NSString *k in values) {
        id v = values[k];
        if (!CLDIsSettingKey(k) || !CLDIsJSONValue(v)) continue;
        [_db setObject:v forKey:k];
        n++;
    }
    if (n) [self notifyChanged];
    return n;
}

@end

BOOL CLDPerfMode(void) { return [CLDSettings.shared perfMode]; }
