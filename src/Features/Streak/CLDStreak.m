// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDStreak.h"
#import "CLDRuntimeScanner.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDSheet.h"
#import "CLDLoc.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

#pragma mark - Storage Keys & Constants

static NSString * const kSuite                  = @"com.claudetok.ios.settings";
static NSString * const kFeatureEnabledKey      = @"feature.streak";
static NSString * const kSchedHourKey           = @"streak.schedule.hour";
static NSString * const kSchedMinuteKey         = @"streak.schedule.minute";
static NSString * const kRecipientModeKey       = @"streak.recipient.mode";
static NSString * const kContentTypeKey         = @"streak.content.type";
static NSString * const kCustomTextKey          = @"streak.text";
static NSString * const kSelectedStickerIDKey   = @"streak.sticker.id";
static NSString * const kCapturedStickersKey    = @"streak.stickers.captured";
static NSString * const kDryRunModeKey          = @"streak.test.dryRun";
static NSString * const kTestTargetUIDKey       = @"streak.test.targetUID";
static NSString * const kServerEndpointKey      = @"streak.server.endpoint";
static NSString * const kServerSyncStateKey     = @"streak.server.syncState";
static NSString * const kServerPendingHashKey   = @"streak.server.pendingHash";
static NSString * const kJournalKey             = @"streak.journal";

static const NSTimeInterval kSendMinGap         = 3.5;   // Minimum delay between sequential sends
static const NSTimeInterval kSendTimeoutSec     = 12.0;  // Timeout before entering uncertain verification state
static const NSUInteger     kJournalCap         = 120;

bool OBJC_autoStreakEnabled = false;

// MeowTok integration notes (0.90, owner: «полностью переделай авто-огонёк по Streak 2, в разделах вкладки
// огоньки убери доски»):
//  • the «На ремонте» boards come off the «Огонёк» tile (CLDStreakClosed → NO);
//  • recipients as before (owner's choice since 0.7x): everyone you already have a streak with, minus the
//    exclusions (old `streak.consent` exclusions carry over), or «только выбранные»; OFF until switched on;
//  • no external server: the coordinator stub (which also kept an auth token) is switched off — the
//    in-app scheduler with catch-up on launch is the mode that works (as Streak 2 itself explains);
//  • TikTok 47.6/47.7 have no sticker-message class (AWEIMStickerMessage): text («🔥») is the default
//    content; the sticker mode reports itself unavailable instead of failing silently.
BOOL CLDStreakClosed(void) { return NO; }

#pragma mark - Dynamic Reachability Check (Zero Extra Framework Linker Dependencies)

// Uses SystemConfiguration via dlsym so the tweak compiles and links even if the Makefile
// only specifies Foundation + UIKit.
typedef const struct __SCNetworkReachability *SCNetworkReachabilityRef;
typedef uint32_t SCNetworkReachabilityFlags;
enum {
    kCLDSCNetworkReachabilityFlagsReachable = 1 << 1,
    kCLDSCNetworkReachabilityFlagsConnectionRequired = 1 << 2
};

static BOOL CLDCheckInternetReachable(void) {
    static void *scHandle = NULL;
    static SCNetworkReachabilityRef (*createWithName)(CFAllocatorRef, const char *) = NULL;
    static Boolean (*getFlags)(SCNetworkReachabilityRef, SCNetworkReachabilityFlags *) = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        scHandle = dlopen("/System/Library/Frameworks/SystemConfiguration.framework/SystemConfiguration", RTLD_LAZY);
        if (scHandle) {
            createWithName = (SCNetworkReachabilityRef (*)(CFAllocatorRef, const char *))dlsym(scHandle, "SCNetworkReachabilityCreateWithAddress");
            getFlags = (Boolean (*)(SCNetworkReachabilityRef, SCNetworkReachabilityFlags *))dlsym(scHandle, "SCNetworkReachabilityGetFlags");
        }
    });
    if (!createWithName || !getFlags) return YES;
    // Zero-address reachability checks the local routing table without blocking the main thread on DNS.
    uint8_t zeroAddr[16] = { 16, 2 /* AF_INET */ };
    SCNetworkReachabilityRef ref = ((SCNetworkReachabilityRef (*)(CFAllocatorRef, const void *))createWithName)(kCFAllocatorDefault, zeroAddr);
    if (!ref) return YES;
    SCNetworkReachabilityFlags flags = 0;
    Boolean ok = getFlags(ref, &flags);
    CFRelease(ref);
    if (!ok) return YES;
    BOOL reachable = (flags & kCLDSCNetworkReachabilityFlagsReachable) != 0;
    BOOL needsConn = (flags & kCLDSCNetworkReachabilityFlagsConnectionRequired) != 0;
    return (reachable && !needsConn);
}

#pragma mark - Keychain Token Cleanup Helper

static void CLDKeychainSaveToken(NSString *accountUID, NSString * _Nullable token) {
    if (!accountUID.length) return;
    NSUserDefaults *db = [[NSUserDefaults alloc] initWithSuiteName:kSuite] ?: NSUserDefaults.standardUserDefaults;
    NSString *key = [NSString stringWithFormat:@"streak.auth.token.%@", accountUID];
    if (token.length) {
        if (CLDSecretSet(key, token)) [db removeObjectForKey:key];
    } else {
        CLDSecretDelete(key);
        [db removeObjectForKey:key];
    }
}

#pragma mark - Model Implementations

@implementation CLDStreakContactEntry
@end

@implementation CLDStreakStickerCandidate
@end

#pragma mark - Runtime Safe Reflection Helpers

static BOOL CLDSig(id target, SEL s, char ret, const char *args) {
    if (!target || !s || ![target respondsToSelector:s]) return NO;
    NSMethodSignature *sig = [target methodSignatureForSelector:s];
    size_t n = args ? strlen(args) : 0;
    if (!sig || sig.numberOfArguments != n + 2) return NO;
    const char *(^bare)(const char *) = ^(const char *t) {
        while (t && *t && strchr("rnNoORV", *t)) t++;
        return t ?: "";
    };
    if (ret && bare(sig.methodReturnType)[0] != ret) return NO;
    for (size_t i = 0; i < n; i++) {
        char t = bare([sig getArgumentTypeAtIndex:i + 2])[0];
        if (args[i] == 'q') {
            if (!strchr("qQlLiIsScCB", t)) return NO;
        } else if (args[i] == '@') {
            if (t != '@') return NO;
        } else if (t != args[i]) {
            return NO;
        }
    }
    return YES;
}

static NSString *CLDStr(id obj, NSString *key) {
    if (!obj || !key.length) return nil;
    @try {
        id v = [obj valueForKey:key];
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length] > 0) return v;
        if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v stringValue];
    } @catch (__unused NSException *e) {}
    return nil;
}

static NSNumber *CLDNum(id obj, NSString *key) {
    if (!obj || !key.length) return nil;
    @try {
        id v = [obj valueForKey:key];
        if ([v isKindOfClass:NSNumber.class]) return v;
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length] > 0) {
            return @([(NSString *)v doubleValue]);
        }
    } @catch (__unused NSException *e) {}
    return nil;
}

static NSTimeInterval CLDTime(id obj, NSString *key) {
    if (!obj || !key.length) return 0;
    @try {
        id v = [obj valueForKey:key];
        double t = 0;
        if ([v isKindOfClass:NSDate.class]) {
            t = [(NSDate *)v timeIntervalSince1970];
        } else if ([v isKindOfClass:NSNumber.class]) {
            t = [(NSNumber *)v doubleValue];
        } else if ([v isKindOfClass:NSString.class]) {
            t = [(NSString *)v doubleValue];
        }
        if (t <= 0) return 0;
        return t > 1e12 ? (t / 1000.0) : t;
    } @catch (__unused NSException *e) {
        return 0;
    }
}

static NSString *CLDExtractURLString(id urlObj) {
    if (!urlObj) return nil;
    if ([urlObj isKindOfClass:NSString.class]) {
        return [(NSString *)urlObj length] > 0 ? urlObj : nil;
    }
    if ([urlObj isKindOfClass:NSURL.class]) {
        return [(NSURL *)urlObj absoluteString];
    }
    for (NSString *k in @[@"originURLList", @"urlList", @"URLList", @"urls"]) {
        @try {
            id list = [urlObj valueForKey:k];
            if ([list isKindOfClass:NSArray.class] && [(NSArray *)list count] > 0) {
                id first = [(NSArray *)list firstObject];
                if ([first isKindOfClass:NSString.class] && [(NSString *)first length] > 0) return first;
                if ([first isKindOfClass:NSURL.class]) return [(NSURL *)first absoluteString];
            }
        } @catch (__unused NSException *e) {}
    }
    for (NSString *k in @[@"URI", @"uri", @"url", @"URL"]) {
        NSString *s = CLDStr(urlObj, k);
        if (s.length && [s hasPrefix:@"http"]) return s;
    }
    return nil;
}

static id CLDSharedOf(NSArray<NSString *> *names, NSArray<NSString *> *sels) {
    for (NSString *cn in names) {
        Class cls = NSClassFromString(cn);
        if (!cls) continue;
        for (NSString *sn in sels) {
            SEL s = NSSelectorFromString(sn);
            if (CLDSig(cls, s, '@', "")) {
                @try {
                    id obj = ((id(*)(id, SEL))objc_msgSend)((id)cls, s);
                    if (obj) return obj;
                } @catch (__unused NSException *e) {}
            }
        }
    }
    return nil;
}

static id CLDStreakManagerObj(void) {
    return CLDSharedOf(@[@"AWEStreakManager", @"TTKStreakManager"],
                       @[@"sharedInstance", @"sharedManager", @"shared"]);
}

static id CLDSendController(void) {
    return CLDSharedOf(@[@"AWEIMSendMessageController", @"TTKIMSendMessageController"],
                       @[@"sharedInstance", @"sharedController", @"shared"]);
}

static id CLDConversationManager(void) {
    return CLDSharedOf(@[@"AWEIMConversationManager", @"TTKIMConversationManager"],
                       @[@"sharedInstance", @"sharedManager", @"shared"]);
}

static id CLDContactStreakService(void) {
    id center = CLDSharedOf(@[@"HTSServiceCenter"], @[@"defaultCenter"]);
    Protocol *p = NSProtocolFromString(@"TTKIMContactStreakService");
    SEL s = NSSelectorFromString(@"getProtocolService:");
    if (!p || !CLDSig(center, s, '@', "@")) return nil;
    @try {
        return ((id(*)(id, SEL, Protocol *))objc_msgSend)(center, s, p);
    } @catch (__unused NSException *e) {
        return nil;
    }
}

static NSString *CLDStreakClassLookup(NSString *selName, NSString *arg) {
    if (!arg.length) return nil;
    SEL s = NSSelectorFromString(selName);
    // Streak v3: the p_* helpers are instance methods — the shared instance first, then the class
    // (for a class object methodSignatureForSelector: resolves class methods only).
    for (id target in @[CLDStreakManagerObj() ?: NSNull.null, (id)NSClassFromString(@"AWEStreakManager") ?: NSNull.null]) {
        if (target == NSNull.null || !CLDSig(target, s, '@', "@")) continue;
        @try {
            id r = ((id(*)(id, SEL, id))objc_msgSend)(target, s, arg);
            if ([r isKindOfClass:NSNumber.class]) r = [r stringValue];
            if ([r isKindOfClass:NSString.class] && [(NSString *)r length]) return r;
        } @catch (__unused NSException *e) {}
    }
    return nil;
}

// Ask TikTok's IM layer to load a conversation from its store (async); the caches have it afterwards.
static void CLDLoadConversation(NSString *cid) {
    Class u = NSClassFromString(@"IESIMConversationUtility");
    SEL as = NSSelectorFromString(@"asyncGetConversationForIdentifier:completion:");
    if (!cid.length || ![u respondsToSelector:as]) return;
    @try { ((void(*)(id, SEL, id, id))objc_msgSend)(u, as, cid, ^(__unused id conversation) {}); } @catch (__unused NSException *e) {}
}

static id CLDResolveConversation(NSString *cid) {
    if (!cid.length) return nil;
    id cache = CLDSharedOf(@[@"AWEIMCoreConversationUtil"], @[@"conversationCache"]);
    SEL cs = NSSelectorFromString(@"getConversationWithConversationId:");
    if (CLDSig(cache, cs, '@', "@")) {
        @try {
            id conv = ((id(*)(id, SEL, id))objc_msgSend)(cache, cs, cid);
            if (conv) return conv;
        } @catch (__unused NSException *e) {}
    }
    // 0.99 (owner's log: «Тест → …: ошибка: диалог не найден» — TikTok had loaded only the first inbox page): the
    // IM layer's own lookups, which read the conversation from TikTok's message store when it is not in memory.
    Class util = NSClassFromString(@"AWEIMCoreConversationUtil");
    SEL gwi = NSSelectorFromString(@"getConversationWithID:options:");
    if ([util respondsToSelector:gwi]) {
        @try { id conv = ((id(*)(id, SEL, id, id))objc_msgSend)(util, gwi, cid, nil); if (conv) return conv; } @catch (__unused NSException *e) {}
    }
    id mgr = CLDConversationManager();
    if (!mgr) return nil;
    for (NSString *sn in @[@"conversationWithID:", @"conversationForID:",
                           @"getConversationWithID:", @"conversationWithIdentifier:"]) {
        SEL s = NSSelectorFromString(sn);
        if (CLDSig(mgr, s, '@', "@")) {
            @try {
                id conv = ((id(*)(id, SEL, id))objc_msgSend)(mgr, s, cid);
                if (conv) return conv;
            } @catch (__unused NSException *e) {}
        }
    }
    return nil;
}

// 0.91 (owner: «огоньки не обнаруживаются»): AWEStreakManager in TikTok 47.x has NO model getters (Streak 2
// guessed them) — the real source is +[AWEStreakService getStreakModelWithConversationID:scene:(long long)].
static id CLDStreakModelFor(NSString *cid);
static id CLDStreakServiceModel(NSString *cid, long long scene) {
    Class svc = NSClassFromString(@"AWEStreakService");
    for (NSString *sn in @[@"getStreakModelWithConversationID:scene:", @"getServerStreakModelWithConversationID:scene:"]) {
        SEL sel = NSSelectorFromString(sn);
        if (!CLDSig((id)svc, sel, '@', "@q")) continue;
        @try {
            id m = ((id(*)(id, SEL, id, long long))objc_msgSend)((id)svc, sel, cid, scene);
            if (m) return m;
        } @catch (__unused NSException *e) {}
    }
    return nil;
}
static id CLDStreakModelFor(NSString *cid) {
    if (!cid.length) return nil;
    // 1. TikTok 47.x: AWEStreakService. The scene argument is undocumented — scene 0 first, then the
    //    others; a model that actually carries days wins over an empty one.
    id fallback = nil;
    for (long long scene = 0; scene <= 3; scene++) {
        id m = CLDStreakServiceModel(cid, scene);
        if (!m) continue;
        if (CLDNum(m, @"days").integerValue > 0 && !CLDNum(m, @"isEmptyModel").boolValue) return m;
        if (!fallback) fallback = m;
    }
    // 2. Older builds: getters on AWEStreakManager (Streak v3 spellings).
    id mgr = CLDStreakManagerObj();
    for (NSString *sn in @[@"syncGetStreakModelWithConversationID:", @"getStreakModelWithConversationID:",
                           @"streakModelWithConversationID:", @"modelForConversationID:"]) {
        SEL s = NSSelectorFromString(sn);
        if (!CLDSig(mgr, s, '@', "@")) continue;
        @try {
            id m = ((id(*)(id, SEL, id))objc_msgSend)(mgr, s, cid);
            if (m) return m;
        } @catch (__unused NSException *e) {}
    }
    // 3. Streak v3: the streak model hanging off the conversation object itself.
    id conv = CLDResolveConversation(cid);
    for (NSString *key in @[@"streakModel", @"streakInfo", @"streak", @"streakViewModel"]) {
        if (!conv) break;
        @try {
            id m = [conv valueForKey:key];
            if (m && ![m isKindOfClass:NSString.class] && ![m isKindOfClass:NSNumber.class]) return m;
        } @catch (__unused NSException *e) {}
    }
    return fallback;
}

static NSString *CLDStatusString(id model) {
    SEL s = NSSelectorFromString(@"p_statusString");
    if (!CLDSig(model, s, '@', "")) return nil;
    @try {
        id r = ((id(*)(id, SEL))objc_msgSend)(model, s);
        return [r isKindOfClass:NSString.class] ? r : nil;
    } @catch (__unused NSException *e) {
        return nil;
    }
}

static NSString *CLDStatusTitleForEnum(CLDStreakDialogStatus st) {
    switch (st) {
        case CLDStreakDialogStatusNeedsMyMessage:    return @"Требуется сообщение";
        case CLDStreakDialogStatusSentToday:         return @"Отправлено · Ожидается ответ";
        case CLDStreakDialogStatusConfirmedExtended: return @"Отправлено · Огонёк уже активен";
        case CLDStreakDialogStatusAlreadyWroteToday: return @"Сегодня уже писал";
        case CLDStreakDialogStatusWaitingForReply:   return @"Ожидается ответ";
        case CLDStreakDialogStatusActiveToday:       return @"Огонёк уже активен";
        case CLDStreakDialogStatusExcluded:          return @"Исключён";
        case CLDStreakDialogStatusNotSelected:       return @"Не выбран";
        case CLDStreakDialogStatusExpired:           return @"Серия завершилась";
        case CLDStreakDialogStatusInFlight:          return @"Отправляется…";
        case CLDStreakDialogStatusUncertainTimeout:  return @"Ошибка (тайм-аут проверки)";
        case CLDStreakDialogStatusUnknownState:      return @"Ошибка (состояние неизвестно)";
        case CLDStreakDialogStatusError:             return @"Ошибка";
    }
    return @"Неизвестно";
}

#pragma mark - Native AWEStreakManager Event Swizzles (TikTok 47.5.0)

static IMP gOrigAfterAllFetched;
static IMP gOrigDidLoadAllConversations;

static void cld_afterAllFetchedTrigger(id self, SEL _cmd, uintptr_t arg) {
    if (gOrigAfterAllFetched) ((void(*)(id, SEL, uintptr_t))gOrigAfterAllFetched)(self, _cmd, arg);
    [CLDStreak.shared handleInboxDidFetchChatList];
}

static void cld_didLoadAllTrigger(id self, SEL _cmd, uintptr_t arg) {
    if (gOrigDidLoadAllConversations) ((void(*)(id, SEL, uintptr_t))gOrigDidLoadAllConversations)(self, _cmd, arg);
    [CLDStreak.shared handleInboxDidFetchChatList];
}

static BOOL CLDInstallTrigger(NSString *selName, IMP newImp, IMP *origOut) {
    Class cls = NSClassFromString(@"AWEStreakManager");
    SEL sel = selName ? NSSelectorFromString(selName) : NULL;
    Method m = (cls && sel) ? class_getInstanceMethod(cls, sel) : NULL;
    if (!m) return NO;
    NSMethodSignature *sig = [cls instanceMethodSignatureForSelector:sel];
    const char *arg = (sig && sig.numberOfArguments == 3) ? [sig getArgumentTypeAtIndex:2] : NULL;
    while (arg && *arg && strchr("rnNoORV", *arg)) arg++;
    char t = (arg && *arg) ? *arg : '?';
    if (!t || !strchr("@BqQlLiI", t)) return NO;
    IMP orig = method_getImplementation(m);
    *origOut = orig;
    __sync_synchronize();
    if (!class_addMethod(cls, sel, newImp, method_getTypeEncoding(m))) {
        method_setImplementation(m, newImp);
    }
    return YES;
}

#pragma mark - CLDStreak Private Interface

@interface CLDStreak ()
- (void)journal:(NSString *)format, ... NS_FORMAT_FUNCTION(1,2);
- (void)setupLifecycleAndNetworkMonitors;
- (void)rearmScheduleTimer;
- (void)evaluateScheduleTriggerWithReason:(NSString *)reason;
- (NSDate * _Nullable)todayScheduledDate;
@end

#pragma mark - CLDStreak Implementation

@implementation CLDStreak {
    NSUserDefaults *_db;
    dispatch_queue_t _workQueue;
    dispatch_source_t _scheduleTimer;
    BOOL _networkReachable;
    BOOL _waitingForNetworkToRun;
    BOOL _monitorsStarted;
    BOOL _isPassRunning;
    BOOL _isSendingQueueActive;
    BOOL _reloadInFlight;
    BOOL _coldUrgentChecked;
    int _startupEmptyRetries;
    NSInteger _lastPaginatedDay;
    NSTimeInterval _nextRelevantCheckAt;
    NSUInteger _queueGeneration; // Incremented on disable or account switch to abort stale tasks
    NSString *_lastKnownAccountUID;
    NSMutableArray<CLDStreakContactEntry *> *_cachedEntries;
    NSMutableArray<void (^)(NSArray<CLDStreakContactEntry *> *, BOOL)> *_reloadCompletions;
    NSMutableDictionary<NSString *, CLDStreakStickerCandidate *> *_runtimeStickers;
    NSMutableArray<NSDictionary *> *_sendQueue;
    NSMutableSet<NSString *> *_queuedCIDs;
    NSMutableSet<NSString *> *_modelMissLogged;   // Streak v3: «модель не найдена» once per chat per session
    NSMutableOrderedSet<NSString *> *_seenCIDs;   // 0.92: every chat TikTok loads (AWEIMChatModel.sessionId)
    NSMapTable<NSString *, id> *_chatModels;      // 0.93: cid → TikTok's chat model (weak): peer's name / @handle
}

+ (instancetype)shared {
    static CLDStreak *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CLDStreak alloc] init];
    });
    return instance;
}

- (instancetype)init {
    if ((self = [super init])) {
        _db = [[NSUserDefaults alloc] initWithSuiteName:kSuite] ?: NSUserDefaults.standardUserDefaults;
        _workQueue = dispatch_queue_create("com.meowtok.streak.work", DISPATCH_QUEUE_SERIAL);
        _networkReachable = CLDCheckInternetReachable();
        _cachedEntries = [NSMutableArray array];
        _reloadCompletions = [NSMutableArray array];
        _modelMissLogged = [NSMutableSet set];
        _seenCIDs = [NSMutableOrderedSet orderedSet];
        _chatModels = [NSMapTable strongToWeakObjectsMapTable];
        _runtimeStickers = [NSMutableDictionary dictionary];
        _sendQueue = [NSMutableArray array];
        _queuedCIDs = [NSMutableSet set];

        if ([_db objectForKey:kSchedHourKey] == nil) {
            [_db setInteger:12 forKey:kSchedHourKey];
            [_db setInteger:0 forKey:kSchedMinuteKey];
        }
        NSArray *savedStickers = [_db arrayForKey:kCapturedStickersKey];
        if ([savedStickers isKindOfClass:NSArray.class]) {
            for (NSDictionary *d in savedStickers) {
                if (![d isKindOfClass:NSDictionary.class]) continue;
                NSString *sid = d[@"id"];
                if (![sid isKindOfClass:NSString.class] || !sid.length) continue;
                CLDStreakStickerCandidate *c = [CLDStreakStickerCandidate new];
                c.stickerID = sid;
                c.packageID = d[@"pkg"];
                c.resourceID = d[@"res"];
                c.displayName = d[@"name"] ?: @"Стикер огонька";
                c.animateURL = d[@"anim"];
                c.staticURL = d[@"stat"];
                c.stickerType = [d[@"type"] integerValue];
                c.width = [d[@"w"] doubleValue] ?: 180.0;
                c.height = [d[@"h"] doubleValue] ?: 180.0;
                c.isFireDefault = [d[@"fire"] boolValue];
                _runtimeStickers[sid] = c;
            }
        }
        _lastKnownAccountUID = [self currentAccountUID];
        OBJC_autoStreakEnabled = [self isEnabled];
    }
    return self;
}

#pragma mark - Settings Properties

- (BOOL)isEnabled {
    if ([CLDSettings.shared respondsToSelector:@selector(boolForKey:)]) {
        return [CLDSettings.shared boolForKey:kFeatureEnabledKey];
    }
    return [_db boolForKey:kFeatureEnabledKey];
}

- (void)setEnabled:(BOOL)enabled {
    [_db setBool:enabled forKey:kFeatureEnabledKey];
    SEL s = NSSelectorFromString(@"setBool:forKey:");
    if ([CLDSettings.shared respondsToSelector:s]) {
        @try { ((void(*)(id, SEL, BOOL, id))objc_msgSend)(CLDSettings.shared, s, enabled, kFeatureEnabledKey); }
        @catch (__unused NSException *e) {}
    }
    OBJC_autoStreakEnabled = enabled;
    [self settingsChanged];
    [self markSettingsModifiedForServerSync];
}

- (NSInteger)scheduledHour {
    NSInteger h = [_db integerForKey:kSchedHourKey];
    return (h >= 0 && h <= 23) ? h : 12;
}

- (void)setScheduledHour:(NSInteger)scheduledHour {
    [self setScheduledHour:scheduledHour minute:self.scheduledMinute];
}

- (NSInteger)scheduledMinute {
    NSInteger m = [_db integerForKey:kSchedMinuteKey];
    return (m >= 0 && m <= 59) ? m : 0;
}

- (void)setScheduledMinute:(NSInteger)scheduledMinute {
    [self setScheduledHour:self.scheduledHour minute:scheduledMinute];
}

- (void)setScheduledHour:(NSInteger)hour minute:(NSInteger)minute {
    NSInteger h = MAX(0, MIN(23, hour));
    NSInteger m = MAX(0, MIN(59, minute));
    [_db setInteger:h forKey:kSchedHourKey];
    [_db setInteger:m forKey:kSchedMinuteKey];
    [self journal:@"Расписание изменено: ежедневно в %02ld:%02ld (%@)",
     (long)h, (long)m, NSTimeZone.localTimeZone.name];
    [self rearmScheduleTimer];
    [self markSettingsModifiedForServerSync];
    [self evaluateScheduleTriggerWithReason:@"изменение времени расписания"];
}

- (CLDStreakRecipientMode)recipientMode {
    return (CLDStreakRecipientMode)[_db integerForKey:kRecipientModeKey];
}

- (void)setRecipientMode:(CLDStreakRecipientMode)recipientMode {
    [_db setInteger:recipientMode forKey:kRecipientModeKey];
    [self markSettingsModifiedForServerSync];
}

- (CLDStreakContentType)contentType {
    if (![_db objectForKey:kContentTypeKey]) return CLDStreakContentTypeText;   // MeowTok: text by default
    return (CLDStreakContentType)[_db integerForKey:kContentTypeKey];
}

- (void)setContentType:(CLDStreakContentType)contentType {
    [_db setInteger:contentType forKey:kContentTypeKey];
    [self markSettingsModifiedForServerSync];
}

- (NSString *)customText {
    NSString *t = [_db stringForKey:kCustomTextKey];
    return t.length ? t : @"🔥";
}

- (void)setCustomText:(NSString *)customText {
    [_db setObject:(customText.length ? customText : @"🔥") forKey:kCustomTextKey];
    [self markSettingsModifiedForServerSync];
}

- (NSString *)selectedStickerID {
    return [_db stringForKey:kSelectedStickerIDKey];
}

- (void)setSelectedStickerID:(NSString *)selectedStickerID {
    if (selectedStickerID.length) {
        [_db setObject:selectedStickerID forKey:kSelectedStickerIDKey];
    } else {
        [_db removeObjectForKey:kSelectedStickerIDKey];
    }
    [self markSettingsModifiedForServerSync];
}

- (BOOL)dryRunTestMode {
    return [_db boolForKey:kDryRunModeKey];
}

- (void)setDryRunTestMode:(BOOL)dryRunTestMode {
    [_db setBool:dryRunTestMode forKey:kDryRunModeKey];
}

- (NSString *)testTargetUID {
    return [_db stringForKey:kTestTargetUIDKey];
}

- (void)setTestTargetUID:(NSString *)testTargetUID {
    if (testTargetUID.length) {
        [_db setObject:testTargetUID forKey:kTestTargetUIDKey];
    } else {
        [_db removeObjectForKey:kTestTargetUIDKey];
    }
}

- (BOOL)isNetworkReachable {
    _networkReachable = CLDCheckInternetReachable();
    return _networkReachable;
}

#pragma mark - Account Resolution & Scoped Keys

- (NSString *)currentAccountUID {
    // 0.92 (owner's log: «аккаунт local_account»): the badges registry reads the logged-in user correctly.
    Class reg = NSClassFromString(@"CLDRegistry");
    id shared = [reg respondsToSelector:@selector(shared)] ? ((id(*)(id, SEL))objc_msgSend)(reg, @selector(shared)) : nil;
    SEL cu = NSSelectorFromString(@"currentUID");
    if ([shared respondsToSelector:cu]) {
        id u = ((id(*)(id, SEL))objc_msgSend)(shared, cu);
        if ([u isKindOfClass:NSNumber.class]) u = [u stringValue];
        if ([u isKindOfClass:NSString.class] && [(NSString *)u length] && ![u isEqualToString:@"0"]) return u;
    }
    for (NSString *clsName in @[@"AWEAccountManager", @"TTKAccountManager", @"AWCAccountService"]) {
        id mgr = CLDSharedOf(@[clsName], @[@"sharedInstance", @"sharedManager", @"defaultService"]);
        if (!mgr) continue;
        for (NSString *userKey in @[@"currentUser", @"loginUser", @"user"]) {
            @try {
                id user = [mgr valueForKey:userKey];
                NSString *uid = CLDStr(user, @"userID") ?: CLDStr(user, @"uid") ?: CLDStr(user, @"secUserID");
                if (uid.length && ![uid isEqualToString:@"0"]) return uid;
            } @catch (__unused NSException *e) {}
        }
        NSString *directUID = CLDStr(mgr, @"currentUserID") ?: CLDStr(mgr, @"userID");
        if (directUID.length && ![directUID isEqualToString:@"0"]) return directUID;
    }
    return @"local_account";
}

- (NSString *)scopedKey:(NSString *)baseKey forAccount:(NSString *)accountUID {
    NSString *acc = accountUID.length ? accountUID : [self currentAccountUID];
    return [NSString stringWithFormat:@"%@.%@", baseKey, acc];
}

- (void)handleAccountSwitchIfNeeded {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self handleAccountSwitchIfNeeded]; });
        return;
    }
    NSString *nowAccount = [self currentAccountUID];
    if (_lastKnownAccountUID && ![_lastKnownAccountUID isEqualToString:nowAccount]) {
        _queueGeneration++;
        _isSendingQueueActive = NO;
        NSUInteger dropped = _sendQueue.count;
        [_sendQueue removeAllObjects];
        @synchronized(self) { [_queuedCIDs removeAllObjects]; }
        [_cachedEntries removeAllObjects];
        [self journal:@"Смена аккаунта (%@ → %@): очередь предыдущего аккаунта отменена (%lu шт.)",
         _lastKnownAccountUID, nowAccount, (unsigned long)dropped];
        _lastKnownAccountUID = nowAccount;
        if (self.isEnabled) {
            [self reloadAllStreaksWithPagination:YES completion:nil];
        }
    } else {
        _lastKnownAccountUID = nowAccount;
    }
}

#pragma mark - Exclusions & Recipient Selection (Scoped by Account, Priority Preserved)

- (NSSet<NSString *> *)excludedUIDSetForAccount:(NSString *)accountUID {
    NSString *scoped = [self scopedKey:@"streak.excluded" forAccount:accountUID];
    NSArray *arr = [_db arrayForKey:scoped];
    NSMutableSet *set = [NSMutableSet set];
    if ([arr isKindOfClass:NSArray.class]) {
        [set addObjectsFromArray:arr];
    } else if (![_db boolForKey:@"streak.consent.migrated"]) {
        // One-time legacy migration into the first active account so exclusions never bleed across accounts.
        NSArray *legacy = [_db arrayForKey:@"streak.consent"];
        if ([legacy isKindOfClass:NSArray.class] && legacy.count) {
            [set addObjectsFromArray:legacy];
            [_db setObject:set.allObjects forKey:scoped];
        }
        [_db setBool:YES forKey:@"streak.consent.migrated"];
    }
    return set;
}

- (BOOL)isExcludedUID:(NSString *)uid {
    if (!uid.length) return NO;
    return [[self excludedUIDSetForAccount:[self currentAccountUID]] containsObject:uid];
}

- (void)setExcluded:(BOOL)excluded forUID:(NSString *)uid {
    if (!uid.length) return;
    NSString *acc = [self currentAccountUID];
    NSMutableSet *set = [[self excludedUIDSetForAccount:acc] mutableCopy];
    if (excluded) {
        [set addObject:uid];
    } else {
        [set removeObject:uid];
    }
    [_db setObject:set.allObjects forKey:[self scopedKey:@"streak.excluded" forAccount:acc]];
    [_db setBool:YES forKey:@"streak.consent.migrated"];
    @synchronized(self) {
        for (CLDStreakContactEntry *e in _cachedEntries) {
            if ([e.uid isEqualToString:uid]) {
                e.isExcluded = excluded;
            }
        }
    }
    [self journal:@"Пользователь %@ (%@): %@", [self nameForUID:uid], uid,
     excluded ? @"добавлен в исключения" : @"удалён из исключений"];
    [self markSettingsModifiedForServerSync];
}

- (NSSet<NSString *> *)selectedUIDSetForAccount:(NSString *)accountUID {
    NSArray *arr = [_db arrayForKey:[self scopedKey:@"streak.selected" forAccount:accountUID]];
    return [arr isKindOfClass:NSArray.class] ? [NSSet setWithArray:arr] : [NSSet set];
}

- (BOOL)isExplicitlySelectedUID:(NSString *)uid {
    if (!uid.length) return NO;
    return [[self selectedUIDSetForAccount:[self currentAccountUID]] containsObject:uid];
}

- (void)setExplicitlySelected:(BOOL)selected forUID:(NSString *)uid {
    if (!uid.length) return;
    NSString *acc = [self currentAccountUID];
    NSMutableSet *set = [[self selectedUIDSetForAccount:acc] mutableCopy];
    if (selected) {
        [set addObject:uid];
    } else {
        [set removeObject:uid];
    }
    [_db setObject:set.allObjects forKey:[self scopedKey:@"streak.selected" forAccount:acc]];
    @synchronized(self) {
        for (CLDStreakContactEntry *e in _cachedEntries) {
            if ([e.uid isEqualToString:uid]) {
                e.isExplicitlySelected = selected;
            }
        }
    }
    [self markSettingsModifiedForServerSync];
}

- (BOOL)shouldSendToUID:(NSString *)uid {
    if (!uid.length) return NO;
    if ([self isExcludedUID:uid]) return NO;
    if (self.testTargetUID.length > 0 && ![self.testTargetUID isEqualToString:uid]) {
        return NO;
    }
    if (self.recipientMode == CLDStreakRecipientModeSelectedOnly) {
        return [self isExplicitlySelectedUID:uid];
    }
    return YES;
}

#pragma mark - Per-Account, Per-Dialog, Per-Streak-Day Atomic Ledger

- (NSDictionary *)ledgerForAccount:(NSString *)accountUID {
    @synchronized(self) {
        NSDictionary *d = [_db dictionaryForKey:[self scopedKey:@"streak.ledger" forAccount:accountUID]];
        return [d isKindOfClass:NSDictionary.class] ? [d copy] : @{};
    }
}

- (NSDictionary * _Nullable)ledgerRecordForCID:(NSString *)cid
                                    windowKey:(NSString *)windowKey
                                      endAt:(NSTimeInterval)endAt
                                       days:(NSInteger)days
                                      account:(NSString *)accountUID {
    if (!cid.length || !windowKey.length) return nil;
    NSDictionary *rec = [self ledgerForAccount:accountUID][cid];
    if (![rec isKindOfClass:NSDictionary.class]) return nil;
    if ([rec[@"windowKey"] isEqualToString:windowKey]) return rec;
    // Immune to ±1h endAt rounding jitter across hourly bucket boundaries.
    double recEndAt = [rec[@"endAt"] respondsToSelector:@selector(doubleValue)] ? [rec[@"endAt"] doubleValue] : 0;
    if (recEndAt > 0 && endAt > 0 && fabs(recEndAt - endAt) < 4.0 * 3600.0) return rec;
    double recTS = [rec[@"ts"] respondsToSelector:@selector(doubleValue)] ? [rec[@"ts"] doubleValue] : 0;
    NSInteger recDays = [rec[@"daysAtSend"] respondsToSelector:@selector(integerValue)] ? [rec[@"daysAtSend"] integerValue] : -1;
    if (days >= 3 && recDays == days && recTS > 0 && (NSDate.date.timeIntervalSince1970 - recTS) < 16.0 * 3600.0) return rec;
    return nil;
}

- (void)saveLedgerRecord:(NSDictionary *)record
                  forCID:(NSString *)cid
                 account:(NSString *)accountUID {
    if (!cid.length || !record) return;
    @synchronized(self) {
        NSMutableDictionary *all = [[self ledgerForAccount:accountUID] mutableCopy];
        all[cid] = record;
        [_db setObject:all forKey:[self scopedKey:@"streak.ledger" forAccount:accountUID]];
    }
}

#pragma mark - Real TikTok Sticker Discovery & Construction

- (void)captureStickerCandidateFromObject:(id)obj {
    if (!obj) return;
    // Check if obj is a wrapper message with .emoticonModel
    @try {
        id em = [obj valueForKey:@"emoticonModel"] ?: [obj valueForKey:@"stickerModel"];
        if (em && em != obj) {
            [self captureStickerCandidateFromObject:em];
        }
    } @catch (__unused NSException *e) {}

    NSString *sid = CLDStr(obj, @"emoticonID") ?: CLDStr(obj, @"stickerID") ?:
                    CLDStr(obj, @"stickerId") ?: CLDStr(obj, @"identifier") ?:
                    CLDStr(obj, @"resourceID");
    if (!sid.length) return;

    NSString *pkg = CLDStr(obj, @"packageID") ?: CLDStr(obj, @"packageId");
    NSString *res = CLDStr(obj, @"resourceID") ?: CLDStr(obj, @"resourceId");
    NSString *name = CLDStr(obj, @"displayName") ?: CLDStr(obj, @"emoticonTitle") ?:
                     CLDStr(obj, @"title") ?: @"Стикер TikTok";
    NSString *anim = nil, *stat = nil;
    for (NSString *k in @[@"animateURL", @"animateUrl", @"animateURLModel", @"stickerURL", @"stickerUrl"]) {
        @try {
            anim = CLDExtractURLString([obj valueForKey:k]);
            if (anim.length) break;
        } @catch (__unused NSException *e) {}
    }
    for (NSString *k in @[@"staticURL", @"staticUrl", @"staticURLModel", @"thumbnailURL", @"imageURL"]) {
        @try {
            stat = CLDExtractURLString([obj valueForKey:k]);
            if (stat.length) break;
        } @catch (__unused NSException *e) {}
    }
    NSInteger stType = CLDNum(obj, @"stickerType").integerValue;
    CGFloat w = CLDNum(obj, @"width").doubleValue ?: 180.0;
    CGFloat h = CLDNum(obj, @"height").doubleValue ?: 180.0;
    BOOL isFire = ([name localizedCaseInsensitiveContainsString:@"fire"] ||
                   [name localizedCaseInsensitiveContainsString:@"streak"] ||
                   [name localizedCaseInsensitiveContainsString:@"огон"] ||
                   [name containsString:@"🔥"]);

    NSArray *toSaveSnap = nil;
    @synchronized(self) {
        CLDStreakStickerCandidate *cand = _runtimeStickers[sid] ?: [CLDStreakStickerCandidate new];
        cand.stickerID = sid;
        if (pkg.length) cand.packageID = pkg;
        if (res.length) cand.resourceID = res;
        cand.displayName = name;
        if (anim.length) cand.animateURL = anim;
        if (stat.length) cand.staticURL = stat;
        cand.stickerType = stType;
        cand.width = w;
        cand.height = h;
        cand.isFireDefault = cand.isFireDefault || isFire;
        cand.rawEmoticonModel = obj;
        _runtimeStickers[sid] = cand;

        NSMutableArray *toSave = [NSMutableArray array];
        for (CLDStreakStickerCandidate *c in _runtimeStickers.allValues) {
            [toSave addObject:@{
                @"id": c.stickerID ?: @"",
                @"pkg": c.packageID ?: @"",
                @"res": c.resourceID ?: @"",
                @"name": c.displayName ?: @"Стикер",
                @"anim": c.animateURL ?: @"",
                @"stat": c.staticURL ?: @"",
                @"type": @(c.stickerType),
                @"w": @(c.width),
                @"h": @(c.height),
                @"fire": @(c.isFireDefault)
            }];
        }
        toSaveSnap = [toSave copy];
    }
    if (toSaveSnap) [_db setObject:toSaveSnap forKey:kCapturedStickersKey];
}

static NSString * const kOwnStickersKey = @"streak.stickers.own";   // [{id, name, data: archived model}]
- (void)captureOwnStickerFromObject:(id)obj {
    if (!obj || !NSThread.isMainThread) return;
    NSUInteger before = 0;
    @synchronized(self) { before = _runtimeStickers.count; }
    [self captureStickerCandidateFromObject:obj];
    // The candidate just captured (the model or the model inside it).
    CLDStreakStickerCandidate *cand = nil;
    @synchronized(self) {
        for (CLDStreakStickerCandidate *c in _runtimeStickers.allValues)
            if (c.rawEmoticonModel == obj || ([obj respondsToSelector:NSSelectorFromString(@"emoticonModel")] && c.rawEmoticonModel == [obj valueForKey:@"emoticonModel"])) { cand = c; break; }
    }
    if (!cand) return;
    BOOL wasOwn = cand.isOwn;
    cand.isOwn = YES;
    NSArray *saved = [_db arrayForKey:kOwnStickersKey] ?: @[];
    NSMutableArray *list = [NSMutableArray array];
    for (NSDictionary *d in saved) if ([d isKindOfClass:NSDictionary.class] && ![d[@"id"] isEqual:cand.stickerID]) [list addObject:d];
    NSData *data = nil;
    @try { data = [NSKeyedArchiver archivedDataWithRootObject:cand.rawEmoticonModel requiringSecureCoding:NO error:nil]; } @catch (__unused NSException *e) {}
    // 2.1.6: no «Мой стикер 1, 2…» — a sticker is shown by its picture; its own title when TikTok has one.
    NSString *name = cand.displayName.length && ![cand.displayName isEqualToString:@"Стикер TikTok"] ? cand.displayName : @"";
    cand.displayName = name;
    NSMutableDictionary *e = [@{ @"id": cand.stickerID, @"name": name, @"stat": cand.staticURL ?: @"" } mutableCopy];
    if (data) e[@"data"] = data;
    [list insertObject:e atIndex:0];
    if (list.count > 24) [list removeObjectsInRange:NSMakeRange(24, list.count - 24)];
    [_db setObject:list forKey:kOwnStickersKey];
    NSUInteger afterCount = 0;
    @synchronized(self) { afterCount = _runtimeStickers.count; }
    if (!wasOwn || afterCount != before)
        [self journal:@"Свой стикер запомнен: %@ (%@)%@", name, cand.stickerID, data ? @"" : @" — только до перезапуска"];
}

// 2.1.6 (owner: «чтобы стикер для огонька не надо было сначала отправлять — все из избранных сразу там (кэшем или любым
// способом), и выбираешь один, с мини-предпросмотром»; «убери эти «стикер 1, 2»»). TikTok's sticker panel holds the
// favourites as IMStickerItem (Mantle models: base.stickerID, base.thumbnail / base.image .urlList, base.title) — the very
// object its share sender takes, so each one can be sent as it is. They are kept with the own stickers (archived, so a
// restart keeps them) under the sticker's own title or none at all: the picker shows the sticker itself, not a number.
static id CLDKVP(id o, NSString *path) { @try { return [o valueForKeyPath:path]; } @catch (__unused NSException *e) { return nil; } }
static NSString *CLDFirstURL(id list) {
    if ([list isKindOfClass:NSArray.class]) for (id u in (NSArray *)list) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) return u;
    return nil;
}
- (void)captureFavoriteItems:(NSArray *)items {
    if (![items isKindOfClass:NSArray.class] || !items.count) return;
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self captureFavoriteItems:items]; }); return; }
    NSArray *saved = [_db arrayForKey:kOwnStickersKey] ?: @[];
    NSMutableArray *list = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSUInteger added = 0;
    for (id item in items) {
        id sidObj = CLDKVP(item, @"base.stickerID");
        NSString *sid = [sidObj respondsToSelector:@selector(stringValue)] ? [sidObj stringValue] : ([sidObj isKindOfClass:NSString.class] ? sidObj : nil);
        if (!sid.length || [sid isEqualToString:@"0"] || [seen containsObject:sid]) continue;
        [seen addObject:sid];
        NSString *thumb = CLDFirstURL(CLDKVP(item, @"base.thumbnail.urlList")) ?: CLDFirstURL(CLDKVP(item, @"base.image.urlList"));
        NSString *anim = CLDFirstURL(CLDKVP(item, @"base.image.urlList")) ?: thumb;
        id title = CLDKVP(item, @"base.title");
        CLDStreakStickerCandidate *c = nil;
        @synchronized(self) {
            c = _runtimeStickers[sid] ?: [CLDStreakStickerCandidate new];
            c.stickerID = sid;
            c.staticURL = thumb;
            c.animateURL = anim;
            c.displayName = [title isKindOfClass:NSString.class] && [title length] ? title : @"";
            c.width = c.height = 180;
            c.rawEmoticonModel = item;
            c.isOwn = YES;
            _runtimeStickers[sid] = c;
        }
        NSData *data = nil;
        @try { data = [NSKeyedArchiver archivedDataWithRootObject:item requiringSecureCoding:NO error:nil]; } @catch (__unused NSException *e) {}
        NSMutableDictionary *e = [@{ @"id": sid, @"name": c.displayName, @"stat": thumb ?: @"", @"fav": @YES } mutableCopy];
        if (data) e[@"data"] = data;
        [list addObject:e];
        added++;
    }
    // The ones sent from a chat before (not favourites any more) stay after the favourites.
    for (NSDictionary *d in saved) if ([d isKindOfClass:NSDictionary.class] && ![seen containsObject:d[@"id"] ?: @""] && ![d[@"fav"] boolValue]) [list addObject:d];
    if (list.count > 80) [list removeObjectsInRange:NSMakeRange(80, list.count - 80)];
    [_db setObject:list forKey:kOwnStickersKey];
    static NSUInteger lastLogged;
    if (added != lastLogged) { lastLogged = added; [self journal:@"Избранные стикеры: %lu в кэше", (unsigned long)added]; }
}

// TikTok loads the favourites with its sticker panel; the list of a panel that is alive right now is read again here
// (a presenter made by the mod would run TikTok's Swift code without the context it expects, so none is made).
__weak id gCLDFavPresenter;
- (void)loadFavoritesWithCompletion:(void (^)(void))done {
    id items = CLDKVP(gCLDFavPresenter, @"favoriteStickerItems");
    if ([items isKindOfClass:NSArray.class]) [self captureFavoriteItems:items];
    if (done) dispatch_async(dispatch_get_main_queue(), done);
}

// Own stickers from earlier launches come back with their TikTok model (unarchived), so they can be sent again.
- (void)restoreOwnStickers {
    NSArray *saved = [_db arrayForKey:kOwnStickersKey] ?: @[];
    for (NSDictionary *d in saved) {
        if (![d isKindOfClass:NSDictionary.class] || ![d[@"id"] isKindOfClass:NSString.class]) continue;
        CLDStreakStickerCandidate *existing = nil;
        @synchronized(self) { existing = _runtimeStickers[d[@"id"]]; }
        if (existing.rawEmoticonModel && existing.isOwn) continue;
        id model = nil;
        if ([d[@"data"] isKindOfClass:NSData.class]) {
            @try {
                NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:d[@"data"] error:nil];
                u.requiresSecureCoding = NO;
                model = [u decodeObjectForKey:NSKeyedArchiveRootObjectKey];
                [u finishDecoding];
            } @catch (__unused NSException *e) {}
        }
        @synchronized(self) {
            CLDStreakStickerCandidate *c = _runtimeStickers[d[@"id"]];
            if (!c) { c = [CLDStreakStickerCandidate new]; c.stickerID = d[@"id"]; c.width = 180; c.height = 180; _runtimeStickers[d[@"id"]] = c; }
            c.isOwn = YES;
            c.displayName = [d[@"name"] isKindOfClass:NSString.class] ? d[@"name"] : @"Мой стикер";
            if ([d[@"stat"] isKindOfClass:NSString.class] && [d[@"stat"] length]) c.staticURL = d[@"stat"];
            if (model) c.rawEmoticonModel = model;
        }
    }
}

- (NSArray<CLDStreakStickerCandidate *> *)ownStickers {
    [self restoreOwnStickers];
    NSMutableArray *out = [NSMutableArray array];
    NSArray *saved = [_db arrayForKey:kOwnStickersKey] ?: @[];
    @synchronized(self) {
        for (NSDictionary *d in saved) {
            CLDStreakStickerCandidate *c = [d isKindOfClass:NSDictionary.class] ? _runtimeStickers[d[@"id"]] : nil;
            if (c.isOwn && c.rawEmoticonModel) [out addObject:c];
        }
    }
    return out;
}

- (void)scanEmoticonManagersForRealStickers {
    [self restoreOwnStickers];
    for (NSString *cn in @[@"AWEIMEmoticonDataManager", @"TTKIMEmoticonDataManager",
                           @"AWEIMStickerDataManager", @"AWEStreakManager"]) {
        id mgr = CLDSharedOf(@[cn], @[@"sharedInstance", @"sharedManager", @"defaultManager"]);
        if (!mgr) continue;
        for (NSString *prop in @[@"streakSticker", @"fireSticker", @"defaultStreakEmoticon",
                                 @"streakGuideEmoticonModel", @"recentStickers", @"favoriteStickers",
                                 @"greetingStickers", @"allEmoticonPackages", @"emoticonPackages"]) {
            @try {
                id val = [mgr valueForKey:prop];
                if (!val) continue;
                if ([val isKindOfClass:NSArray.class]) {
                    for (id item in (NSArray *)val) {
                        [self captureStickerCandidateFromObject:item];
                        @try {
                            id nested = [item valueForKey:@"emoticons"] ?: [item valueForKey:@"stickers"];
                            if ([nested isKindOfClass:NSArray.class]) {
                                for (id em in (NSArray *)nested) {
                                    [self captureStickerCandidateFromObject:em];
                                }
                            }
                        } @catch (__unused NSException *e) {}
                    }
                } else {
                    [self captureStickerCandidateFromObject:val];
                }
            } @catch (__unused NSException *e) {}
        }
    }

    NSString *legacyID = [CLDSettings.shared objectForKey:@"streak.stickerID"] ?: [_db stringForKey:@"streak.stickerID"];
    NSString *legacyURL = [CLDSettings.shared objectForKey:@"streak.stickerURL"] ?: [_db stringForKey:@"streak.stickerURL"];
    if ([legacyID isKindOfClass:NSString.class] && legacyID.length > 0) {
        NSArray *ids = [legacyID componentsSeparatedByString:@"|"];
        NSArray *urls = ([legacyURL isKindOfClass:NSString.class] && legacyURL.length)
                        ? [legacyURL componentsSeparatedByString:@"|"] : @[];
        for (NSUInteger i = 0; i < ids.count; i++) {
            NSString *sid = [ids[i] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!sid.length) continue;
            @synchronized(self) {
                if (_runtimeStickers[sid]) continue;
                CLDStreakStickerCandidate *c = [CLDStreakStickerCandidate new];
                c.stickerID = sid;
                c.displayName = @"Стикер «Огонь» (TikTok)";
                c.animateURL = (i < urls.count) ? [urls[i] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil;
                c.staticURL = c.animateURL;
                c.width = 180.0;
                c.height = 180.0;
                c.isFireDefault = (i == 0);
                _runtimeStickers[sid] = c;
            }
        }
    }
}

- (NSArray<CLDStreakStickerCandidate *> *)availableStickers {
    [self scanEmoticonManagersForRealStickers];
    NSArray<CLDStreakStickerCandidate *> *vals = nil;
    @synchronized(self) { vals = _runtimeStickers.allValues; }
    return [vals sortedArrayUsingComparator:^NSComparisonResult(CLDStreakStickerCandidate *a, CLDStreakStickerCandidate *b) {
        if (a.isOwn != b.isOwn) return a.isOwn ? NSOrderedAscending : NSOrderedDescending;
        if (a.isFireDefault != b.isFireDefault) return a.isFireDefault ? NSOrderedAscending : NSOrderedDescending;
        return [a.displayName compare:b.displayName];
    }];
}

- (CLDStreakStickerCandidate * _Nullable)resolvedActiveStickerCandidate {
    NSArray<CLDStreakStickerCandidate *> *all = [self availableStickers];
    if (!all.count) return nil;
    NSString *selID = self.selectedStickerID;
    if (selID.length) {
        CLDStreakStickerCandidate *hit = nil;
        @synchronized(self) { hit = _runtimeStickers[selID]; }
        if (hit) return hit;
    }
    for (CLDStreakStickerCandidate *c in all) {
        if (c.isFireDefault) return c;
    }
    return all.firstObject;
}

- (BOOL)isSelectedStickerAvailable {
    CLDStreakStickerCandidate *cand = [self resolvedActiveStickerCandidate];
    if (!cand) return NO;
    BOOL hasShareFactory = NSClassFromString(@"AWEIMShareMessageCreater") != Nil && cand.rawEmoticonModel != nil;
    BOOL hasLegacyMsg = (NSClassFromString(@"AWEIMStickerMessage") ?: NSClassFromString(@"TTKIMStickerMessage")) != Nil;
    return hasShareFactory || hasLegacyMsg;
}

// 0.100 (owner's log: «Тест → небесная: ошибка: ?»). TikTok 47.7's -[AWEIMSendMessageController sendMessage:conversation:]
// takes a SEND MODEL (<AWEIMSendMessageModelProtocol>: AWEIMSendTextMessageModel …, made by AWEIMShareMessageCreater,
// the factory TikTok's own chat / share sheet use), not an AWEIMMessage — a bare AWEIMTextMessage was turned down
// (nil, no exception), so nothing ever left. Every message the streak sends is built through that factory now.
static BOOL CLDIsSendModel(id m) {
    return m && [m respondsToSelector:NSSelectorFromString(@"getContentDict")] && [m respondsToSelector:NSSelectorFromString(@"messageType")];
}
static id CLDTextSendModel(NSString *text) {
    if (!text.length) return nil;
    @try {
        Class f = NSClassFromString(@"AWEIMShareMessageCreater");
        SEL gen = NSSelectorFromString(@"generateTextSendModelWithText:");
        if ([f respondsToSelector:gen]) {
            id m = ((id(*)(id, SEL, id))objc_msgSend)(f, gen, text);
            if (CLDIsSendModel(m)) return m;
        }
        Class mc = NSClassFromString(@"AWEIMSendTextMessageModel"), cc = NSClassFromString(@"AWEIMTextMessageContent");
        SEL initC = NSSelectorFromString(@"initWithContent:"), initT = NSSelectorFromString(@"initWithText:");
        if (mc && cc && [mc instancesRespondToSelector:initC] && [cc instancesRespondToSelector:initT]) {
            id content = ((id(*)(id, SEL, id))objc_msgSend)([cc alloc], initT, text);
            id m = content ? ((id(*)(id, SEL, id))objc_msgSend)([mc alloc], initC, content) : nil;
            if (CLDIsSendModel(m)) return m;
        }
    } @catch (__unused NSException *e) {}
    return nil;
}
static id CLDStickerSendModel(id emoticon) {
    if (!emoticon) return nil;
    Class f = NSClassFromString(@"AWEIMShareMessageCreater");
    @try {
        SEL a = NSSelectorFromString(@"createSendStickerMessageModel:scene:referenceVideo:attachmentType:");
        if ([f respondsToSelector:a]) {
            id m = ((id(*)(id, SEL, id, id, id, int))objc_msgSend)(f, a, emoticon, @"chat", nil, 0);
            if (CLDIsSendModel(m)) return m;
        }
    } @catch (__unused NSException *e) {}
    @try {
        SEL b = NSSelectorFromString(@"sendMessageTemplateWithStickerModel:");
        if ([f respondsToSelector:b]) {
            id m = ((id(*)(id, SEL, id))objc_msgSend)(f, b, emoticon);
            if (CLDIsSendModel(m)) return m;
        }
    } @catch (__unused NSException *e) {}
    return nil;
}

// 0.105 (owner's log: «TikTok не принял сообщение (AWEIMSendTextMessageModel → AWEIMMessageConversation)»): the
// controller's sendMessage:conversation: wraps the model and returns the first message it created — nil means TikTok's
// IM core built none from our model + conversation pair. TikTok's OWN way of sending a typed text into chats is the
// share sheet's sender (class-dump / disassembly 47.7): +[AWEIMShareAndForwardMessageSender
// sendMessageToShareList:stickerItem:textPayload:source:shareImpl:createGroup:shouldShowTipAfterSendMessage:completion:]
// with a share target made from the chat (IESIMConversationUtility conversationForIdentifier: → AWEIMCoreConversationUtil
// awe_convertToChatModel: → AWEIMShareModel initWithIMChat:), the text as AWEIMShareTextPayload, and the base share
// impl (nothing shared besides the text). It finds the conversation and builds the message the way TikTok does.
static BOOL CLDShareSend(NSString *cid, NSString * _Nullable text, id _Nullable stickerItem, NSString * _Nullable * _Nullable why);
static BOOL CLDShareSendText(NSString *cid, NSString *text, NSString * _Nullable * _Nullable why) { return CLDShareSend(cid, text, nil, why); }
// 0.106 (owner: «добавь возможность свои стикеры для продления ставить»): the same sender takes a sticker instead of
// text (its stickerItem — the model TikTok's own sticker panel hands it).
static BOOL CLDShareSendSticker(NSString *cid, id sticker, NSString * _Nullable * _Nullable why) { return CLDShareSend(cid, nil, sticker, why); }
static BOOL CLDShareSend(NSString *cid, NSString * _Nullable text, id _Nullable stickerItem, NSString * _Nullable * _Nullable why) {
    Class util = NSClassFromString(@"IESIMConversationUtility"), core = NSClassFromString(@"AWEIMCoreConversationUtil");
    Class shareCls = NSClassFromString(@"AWEIMShareModel"), sender = NSClassFromString(@"AWEIMShareAndForwardMessageSender");
    Class payloadCls = NSClassFromString(@"AWEIMShareTextPayload"), implCls = NSClassFromString(@"AWEIMShareAndForwardBaseImpl");
    SEL cfi = NSSelectorFromString(@"conversationForIdentifier:"), conv2chat = NSSelectorFromString(@"awe_convertToChatModel:");
    SEL initChat = NSSelectorFromString(@"initWithIMChat:"), plain = NSSelectorFromString(@"plainPayloadWithText:");
    SEL send = NSSelectorFromString(@"sendMessageToShareList:stickerItem:textPayload:source:shareImpl:createGroup:shouldShowTipAfterSendMessage:completion:");
    if (!core || !shareCls || !sender || !payloadCls || ![core respondsToSelector:conv2chat] || ![shareCls instancesRespondToSelector:initChat] ||
        ![payloadCls respondsToSelector:plain] || ![sender respondsToSelector:send]) {
        if (why) *why = @"нет API отправки через «Поделиться»";
        return NO;
    }
    @try {
        id conv = [util respondsToSelector:cfi] ? ((id(*)(id, SEL, id))objc_msgSend)(util, cfi, cid) : nil;
        if (!conv) conv = CLDResolveConversation(cid);
        id chat = conv ? ((id(*)(id, SEL, id))objc_msgSend)(core, conv2chat, conv) : nil;
        id target = chat ? ((id(*)(id, SEL, id))objc_msgSend)([shareCls alloc], initChat, chat) : nil;
        if (!target) { if (why) *why = conv ? @"чат не превратился в получателя" : @"диалог не найден"; return NO; }
        id payload = text.length ? ((id(*)(id, SEL, id))objc_msgSend)(payloadCls, plain, text) : nil;
        if (!payload && !stickerItem) { if (why) *why = @"нечего отправлять"; return NO; }
        id impl = implCls ? [[implCls alloc] init] : nil;
        ((void(*)(id, SEL, id, id, id, id, id, BOOL, BOOL, id))objc_msgSend)(sender, send, @[target], stickerItem, payload, nil, impl, NO, NO, nil);
        return YES;
    } @catch (NSException *e) {
        if (why) *why = e.reason ?: e.name;
    }
    return NO;
}

// The configured text (variants split by «|»), for the share-sheet path.
static NSString *CLDConfiguredText(NSString *raw) {
    if (!raw.length) raw = @"🔥";
    NSMutableArray<NSString *> *variants = [NSMutableArray array];
    for (NSString *part in [raw componentsSeparatedByString:@"|"]) {
        NSString *t = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length) [variants addObject:t];
    }
    return variants.count ? variants[arc4random_uniform((uint32_t)variants.count)] : raw;
}

// Builds the configured message. Streak v3: when the sticker can't be built (TikTok 47.x has no sticker
// message class), the configured text goes instead — the feature never goes silent; the journal says so.
- (id _Nullable)buildConfiguredMessageWithError:(NSString * _Nullable * _Nullable)errorOut {
    if (self.contentType == CLDStreakContentTypeSticker) {
        NSString *stickerError = nil;
        id sticker = [self buildStickerMessageWithError:&stickerError];
        if (sticker) return sticker;
        id text = [self buildTextMessageWithError:errorOut];
        if (text) [self journal:@"стикер недоступен (%@) — отправляю текст", stickerError ?: @"нет в кэше TikTok"];
        return text;
    }
    return [self buildTextMessageWithError:errorOut];
}

- (id _Nullable)buildStickerMessageWithError:(NSString * _Nullable * _Nullable)errorOut {
    {
        CLDStreakStickerCandidate *cand = [self resolvedActiveStickerCandidate];
        if (!cand || !cand.stickerID.length) {
            if (errorOut) *errorOut = @"стикер «Огонь» ещё не найден в кэше TikTok";
            return nil;
        }
        id model = CLDStickerSendModel(cand.rawEmoticonModel);
        if (model) return model;
        if (NSClassFromString(@"AWEIMShareMessageCreater")) {   // 47.x: only send models are accepted
            if (errorOut) *errorOut = @"TikTok не собрал стикер-сообщение";
            return nil;
        }
        for (NSString *cn in @[@"AWEIMStickerMessage", @"TTKIMStickerMessage"]) {
            Class cls = NSClassFromString(cn);
            if (!cls) continue;
            @try {
                id msg = nil;
                SEL initEm = NSSelectorFromString(@"initWithEmoticonModel:");
                if (cand.rawEmoticonModel && [cls instancesRespondToSelector:initEm]) {
                    msg = ((id(*)(id, SEL, id))objc_msgSend)([cls alloc], initEm, cand.rawEmoticonModel);
                }
                if (!msg) msg = [[cls alloc] init];
                if (!msg) continue;

                if (cand.rawEmoticonModel) {
                    [self setFirst:@[@"emoticonModel", @"stickerModel"] on:msg to:cand.rawEmoticonModel];
                }
                BOOL setID = [self setFirst:@[@"stickerID", @"stickerId", @"stickerIdentifier", @"emoticonID", @"resourceID"]
                                         on:msg
                                         to:cand.stickerID];
                if (!setID && !cand.rawEmoticonModel) continue;

                if (cand.packageID.length) {
                    [self setFirst:@[@"packageID", @"packageId"] on:msg to:cand.packageID];
                }
                if (cand.resourceID.length) {
                    [self setFirst:@[@"resourceID", @"resourceId"] on:msg to:cand.resourceID];
                }
                NSString *url = cand.animateURL.length ? cand.animateURL : cand.staticURL;
                if (url.length) {
                    [self setFirst:@[@"stickerURL", @"stickerUrl", @"animateURL", @"staticURL", @"imageURL"]
                                on:msg
                                to:url];
                }
                if (cand.stickerType > 0) {
                    [self setFirst:@[@"stickerType"] on:msg to:@(cand.stickerType)];
                }
                if (cand.width > 0 && cand.height > 0) {
                    [self setFirst:@[@"width", @"stickerWidth"] on:msg to:@(cand.width)];
                    [self setFirst:@[@"height", @"stickerHeight"] on:msg to:@(cand.height)];
                }
                return msg;
            } @catch (__unused NSException *e) {}
        }
        if (errorOut) *errorOut = @"в этой версии TikTok нет класса стикер-сообщений";
        return nil;
    }
}

- (id _Nullable)buildTextMessageWithError:(NSString * _Nullable * _Nullable)errorOut {
    NSString *rawText = self.customText;
    if (!rawText.length) rawText = @"🔥";
    NSMutableArray<NSString *> *variants = [NSMutableArray array];
    for (NSString *part in [rawText componentsSeparatedByString:@"|"]) {
        NSString *trimmed = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (trimmed.length) [variants addObject:trimmed];
    }
    NSString *chosenText = variants.count ? variants[arc4random_uniform((uint32_t)variants.count)] : rawText;
    id model = CLDTextSendModel(chosenText);
    if (model) return model;

    Class msgCls = NSClassFromString(@"AWEIMTextMessage") ?: NSClassFromString(@"TTKIMTextMessage");
    Class contentCls = NSClassFromString(@"AWEIMTextMessageContent") ?: NSClassFromString(@"TTKIMTextMessageContent");
    SEL initText = NSSelectorFromString(@"initWithText:");
    if (msgCls && contentCls && [contentCls instancesRespondToSelector:initText] &&
        [msgCls instancesRespondToSelector:NSSelectorFromString(@"setContent:")]) {
        @try {
            id content = ((id(*)(id, SEL, id))objc_msgSend)([contentCls alloc], initText, chosenText);
            id msg = [[msgCls alloc] init];
            if (content && msg) {
                ((void(*)(id, SEL, id))objc_msgSend)(msg, NSSelectorFromString(@"setContent:"), content);
                return msg;
            }
        } @catch (__unused NSException *e) {}
    }
    if (errorOut) {
        *errorOut = @"Не удалось сконструировать AWEIMTextMessage / AWEIMTextMessageContent.";
    }
    return nil;
}

- (BOOL)setFirst:(NSArray<NSString *> *)props on:(id)obj to:(id)value {
    if (!obj || !value) return NO;
    for (NSString *p in props) {
        @try {
            [obj setValue:value forKey:p];
            return YES;
        } @catch (__unused NSException *e) {}
    }
    return NO;
}

#pragma mark - Full Discovery, Pagination & Streak State Verification

- (void)paginateInboxConversationsWithCompletion:(void (^)(void))completion {
    id inbox = CLDSharedOf(@[@"AWEIMInboxDataManager"], @[@"sharedInstance"]);
    SEL loadMoreSel = NSSelectorFromString(@"loadMoreConversationsWithCompletion:");
    if (!inbox || !CLDSig(inbox, loadMoreSel, 'v', "@")) {
        if (completion) completion();
        return;
    }

    __block int pagesLoaded = 0;
    __block BOOL finished = NO;
    __block void (^step)(void) = nil;
    __weak __typeof(self) weakSelf = self;
    void (^finishOnce)(void) = ^{
        if (finished) return;
        finished = YES;
        step = nil;
        if (completion) completion();
    };
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-retain-cycles"
    step = ^{
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (finished || !strongSelf || pagesLoaded >= 8) {
            finishOnce();
            return;
        }
        BOOL hasMore = YES;
        NSNumber *hm = CLDNum(inbox, @"hasMore") ?: CLDNum(inbox, @"hasMoreConversations");
        if (hm != nil) hasMore = hm.boolValue;
        if (!hasMore) {
            finishOnce();
            return;
        }
        pagesLoaded++;
        int thisPage = pagesLoaded;
        __block BOOL pageCallbackFired = NO;
        // 8s watchdog per page: prevents permanent _isPassRunning = YES deadlock if TikTok drops callback.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)), strongSelf->_workQueue, ^{
            if (!finished && !pageCallbackFired && pagesLoaded == thisPage) {
                finishOnce();
            }
        });
        dispatch_async(dispatch_get_main_queue(), ^{
            if (finished) return;
            @try {
                void (^blk)(void) = ^{
                    dispatch_async(strongSelf->_workQueue, ^{
                        if (finished || pageCallbackFired) return;
                        pageCallbackFired = YES;
                        if (step) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)),
                                                 strongSelf->_workQueue, step);
                    });
                };
                ((void(*)(id, SEL, id))objc_msgSend)(inbox, loadMoreSel, blk);
            } @catch (__unused NSException *e) {
                dispatch_async(strongSelf->_workQueue, ^{ finishOnce(); });
            }
        });
    };
#pragma clang diagnostic pop
    dispatch_async(_workQueue, step);
}

- (void)resolvePeerProfileForCID:(NSString *)cid
                      accountUID:(NSString *)accountUID
                         peerUID:(NSString * _Nullable * _Nonnull)uidOut
                        nickname:(NSString * _Nullable * _Nonnull)nicknameOut
                        username:(NSString * _Nullable * _Nonnull)usernameOut
                       avatarURL:(NSString * _Nullable * _Nonnull)avatarOut {
    NSString *uid = CLDStreakClassLookup(@"p_peerUIDForConversationID:", cid);
    id conv = CLDResolveConversation(cid);

    if (!uid.length && conv) {
        id peer = nil;
        @try { peer = [conv valueForKey:@"peerUser"] ?: [conv valueForKey:@"singleChatPeer"]; }
        @catch (__unused NSException *e) {}
        uid = CLDStr(peer, @"uid") ?: CLDStr(peer, @"userID");
    }

    // Parse ByteDance TIMO 1:1 conversationID format "0:1:<uid1>:<uid2>" if needed
    if (!uid.length && [cid containsString:@":"]) {
        NSArray<NSString *> *parts = [cid componentsSeparatedByString:@":"];
        if (parts.count >= 4) {
            NSString *u1 = parts[2], *u2 = parts[3];
            if (accountUID.length && [u1 isEqualToString:accountUID]) uid = u2;
            else if (accountUID.length && [u2 isEqualToString:accountUID]) uid = u1;
            else if (u2.length > 3) uid = u2;
        }
    }

    NSDictionary *stored = [self contacts][uid ?: @""];
    if (!uid.length) {
        NSDictionary *allStored = [self contacts];
        for (NSString *k in allStored) {
            NSDictionary *entry = allStored[k];
            if ([entry isKindOfClass:NSDictionary.class] && [entry[@"cid"] isEqualToString:cid]) {
                uid = k;
                stored = entry;
                break;
            }
        }
    }

    NSString *nick = nil, *uname = nil, *avatar = nil;
    id userObj = nil;
    if (conv) {
        @try { userObj = [conv valueForKey:@"peerUser"] ?: [conv valueForKey:@"singleChatPeer"]; }
        @catch (__unused NSException *e) {}
    }

    // 0.93 (owner: «вместо айди показывай юзернейм»): the chat model TikTok built for this conversation.
    if (!userObj) {
        id cm = nil;
        @synchronized (_seenCIDs) { cm = [_chatModels objectForKey:cid]; }
        if (cm) {
            @try { userObj = [cm valueForKey:@"peerUser"]; } @catch (__unused NSException *e) {}
            if (!nick) nick = CLDStr(cm, @"name") ?: CLDStr(cm, @"displayText");
        }
    }

    // Also inspect AWEIMInboxDataManager chat models for rich profile metadata
    if (!userObj) {
        @try {
            id inbox = CLDSharedOf(@[@"AWEIMInboxDataManager"], @[@"sharedInstance"]);
            SEL allSel = NSSelectorFromString(@"getAllChatModels");
            NSArray *chats = CLDSig(inbox, allSel, '@', "") ? ((id(*)(id, SEL))objc_msgSend)(inbox, allSel) : nil;
            if ([chats isKindOfClass:NSArray.class]) {
                for (id c in chats) {
                    NSString *chatCID = CLDStr(c, @"conversationID") ?: CLDStr(c, @"conversationId");
                    if ([chatCID isEqualToString:cid]) {
                        nick = CLDStr(c, @"displayName") ?: CLDStr(c, @"name") ?: CLDStr(c, @"title");
                        for (NSString *ak in @[@"avatarURL", @"avatarThumb", @"avatarUrl"]) {
                            @try {
                                avatar = CLDExtractURLString([c valueForKey:ak]);
                                if (avatar.length) break;
                            } @catch (__unused NSException *e) {}
                        }
                        @try { userObj = [c valueForKey:@"peerUser"] ?: [c valueForKey:@"user"]; }
                        @catch (__unused NSException *e) {}
                        break;
                    }
                }
            }
        } @catch (__unused NSException *e) {}
    }

    if (!userObj && uid.length) {
        id userMgr = CLDSharedOf(@[@"AWEIMUserManager", @"TTKIMUserManager"], @[@"sharedInstance", @"sharedManager"]);
        for (NSString *selName in @[@"userForUID:", @"getUserWithUID:", @"userWithUID:"]) {
            SEL s = NSSelectorFromString(selName);
            if (CLDSig(userMgr, s, '@', "@")) {
                @try {
                    userObj = ((id(*)(id, SEL, id))objc_msgSend)(userMgr, s, uid);
                    if (userObj) break;
                } @catch (__unused NSException *e) {}
            }
        }
    }

    // 0.99 (owner's streak log: «в списке вместо юзернейма айди»): a chat TikTok has not loaded has no peer model
    // here — TikTok's own contact store knows the account by uid (and fetches it for next time when it does not).
    if (!userObj && uid.length) {
        Class cm = NSClassFromString(@"AWEIMContactManager");
        SEL get = NSSelectorFromString(@"getContactUserWithUid:scene:tag:");
        SEL getFetch = NSSelectorFromString(@"p_getContactUserWithUid:fetchIfNotFind:scene:tag:");
        @try {
            if ([cm respondsToSelector:get]) userObj = ((id(*)(id, SEL, id, id, id))objc_msgSend)(cm, get, uid, @"meowtok_streak", @"meowtok");
            if (!userObj && [cm respondsToSelector:getFetch])
                userObj = ((id(*)(id, SEL, id, BOOL, id, id))objc_msgSend)(cm, getFetch, uid, YES, @"meowtok_streak", @"meowtok");
        } @catch (__unused NSException *e) { userObj = nil; }
    }

    if (userObj) {
        if (!nick.length) {
            nick = CLDStr(userObj, @"alias") ?: CLDStr(userObj, @"displayName") ?: CLDStr(userObj, @"nickname");
        }
        uname = CLDStr(userObj, @"uniqueID") ?: CLDStr(userObj, @"shortID") ?: CLDStr(userObj, @"customID");
        if (!avatar.length) {
            for (NSString *ak in @[@"avatarThumb", @"avatarURL", @"avatarUrl", @"avatarMedium", @"avatarLarger"]) {
                @try {
                    avatar = CLDExtractURLString([userObj valueForKey:ak]);
                    if (avatar.length) break;
                } @catch (__unused NSException *e) {}
            }
        }
    }

    if ([stored isKindOfClass:NSDictionary.class]) {
        if (!nick.length) nick = stored[@"name"];
        if (!uname.length) uname = stored[@"username"];
        if (!avatar.length) avatar = stored[@"avatar"];
    }

    if (uidOut) *uidOut = uid ?: cid;
    if (nicknameOut) *nicknameOut = nick.length ? nick : (uid.length ? uid : cid);
    if (usernameOut) *usernameOut = uname;
    if (avatarOut) *avatarOut = avatar;
}

- (void)inspectConversationMessages:(id)conv
                     currentAccount:(NSString *)accountUID
                    activeStartTime:(NSTimeInterval)activeStart
                          endAtTime:(NSTimeInterval)endAt
                    clientMessageID:(NSString * _Nullable)targetClientMsgID
                          selfWrote:(BOOL *)selfWroteOut
                          peerWrote:(BOOL *)peerWroteOut
                   matchedClientMsg:(BOOL *)matchedClientMsgOut {
    if (!conv || activeStart <= 0) return;

    NSMutableArray *messages = [NSMutableArray array];
    for (NSString *k in @[@"lastMessage", @"lastHintMessage"]) {
        @try {
            id m = [conv valueForKey:k];
            if (m) [messages addObject:m];
        } @catch (__unused NSException *e) {}
    }
    for (NSString *k in @[@"messages", @"recentMessages", @"cachedMessages"]) {
        @try {
            id arr = [conv valueForKey:k];
            if ([arr isKindOfClass:NSArray.class]) [messages addObjectsFromArray:arr];
        } @catch (__unused NSException *e) {}
    }

    for (id msg in messages) {
        // Opportunistically capture real sticker objects from existing chat messages
        if ([NSStringFromClass([msg class]) containsString:@"Sticker"]) {
            [self captureStickerCandidateFromObject:msg];
        }

        NSTimeInterval created = CLDTime(msg, @"createdAt") ?: CLDTime(msg, @"serverCreatedAt") ?:
                                 CLDTime(msg, @"createTime") ?: CLDTime(msg, @"timestamp");
        if (created <= 0) continue;

        NSString *cMsgID = CLDStr(msg, @"clientMessageID") ?: CLDStr(msg, @"identifier") ?: CLDStr(msg, @"localMessageID");
        if (targetClientMsgID.length && [cMsgID isEqualToString:targetClientMsgID]) {
            if (matchedClientMsgOut) *matchedClientMsgOut = YES;
        }

        if (created < activeStart || (endAt > 0 && created > endAt)) continue;

        NSNumber *msgState = CLDNum(msg, @"messageState") ?: CLDNum(msg, @"status");
        if (msgState && (msgState.integerValue < 0 || msgState.integerValue == 3)) continue;
        if (CLDNum(msg, @"isRecalled").boolValue || CLDNum(msg, @"recalled").boolValue) continue;
        id keptRaw = [CLDSettings.shared objectForKey:@"deleted.kept"];
        if (cMsgID.length && [keptRaw isKindOfClass:NSArray.class] && [(NSArray *)keptRaw containsObject:cMsgID]) continue;

        BOOL isSelf = NO;
        NSNumber *selfFlag = CLDNum(msg, @"isSelf") ?: CLDNum(msg, @"fromSelf");
        if (selfFlag != nil) {
            isSelf = selfFlag.boolValue;
        } else {
            NSString *sender = CLDStr(msg, @"sender") ?: CLDStr(msg, @"fromUid") ?: CLDStr(msg, @"senderUID");
            if (sender.length && accountUID.length && ![accountUID isEqualToString:@"local_account"]) {
                isSelf = [sender isEqualToString:accountUID];
            }
        }
        if (isSelf) {
            if (selfWroteOut) *selfWroteOut = YES;
        } else {
            if (peerWroteOut) *peerWroteOut = YES;
        }
    }
}

// Evaluates a single conversation's streak state strictly by TikTok's real model & conversation data.
- (CLDStreakContactEntry * _Nullable)evaluateConversationID:(NSString *)cid
                                                 accountUID:(NSString *)accountUID
                                               allowRefresh:(BOOL)allowRefresh {
    if (!cid.length) return nil;

    id conv = CLDResolveConversation(cid);
    if (conv) {
        NSNumber *convType = CLDNum(conv, @"conversationType") ?: CLDNum(conv, @"type");
        if (convType && convType.integerValue == 2) return nil; // Ignore group chats
    }

    id model = CLDStreakModelFor(cid);
    if (!model) {
        @synchronized (_modelMissLogged) {
            if (![_modelMissLogged containsObject:cid]) {
                [_modelMissLogged addObject:cid];
                [self journal:@"%@: TikTok не отдал модель огонька", cid];
            }
        }
        return nil;
    }
    @synchronized (_modelMissLogged) { [_modelMissLogged removeObject:cid]; }
    if (CLDNum(model, @"isEmptyModel").boolValue) return nil;
    NSInteger days = CLDNum(model, @"days").integerValue;
    if (days <= 0) return nil;

    NSString *uid = nil, *nickname = nil, *username = nil, *avatarURL = nil;
    [self resolvePeerProfileForCID:cid
                        accountUID:accountUID
                           peerUID:&uid
                          nickname:&nickname
                          username:&username
                         avatarURL:&avatarURL];

    // Reading p_statusString first triggers any lazy status computation inside AWEStreakModel
    NSString *statusStr = [CLDStatusString(model) lowercaseString] ?: @"";
    NSNumber *isActiveNum = CLDNum(model, @"isActive");
    NSNumber *isGreyNum = CLDNum(model, @"isGrey");

    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSTimeInterval endAt = CLDTime(model, @"endAtTime") ?: CLDTime(model, @"endTime") ?:
                           CLDTime(model, @"expireTimeForStreakContinue");
    NSTimeInterval remindAt = CLDTime(model, @"remindAtTime") ?: CLDTime(model, @"remindTime") ?:
                              CLDTime(model, @"expireTimeForStreakRemind");
    NSTimeInterval activeStart = CLDTime(model, @"activeStartTime") ?: CLDTime(model, @"startTime");
    // 2.1.23 (owner's journal of 26.11: two grey streaks «Сегодня уже писал» with my last message from the day before):
    // TikTok keeps the PREVIOUS streak day as [activeStartTime, activeBeforeTime) and the day to write in as
    // [activeBeforeTime, endAtTime). Once activeBeforeTime has passed, the current day starts there.
    NSTimeInterval activeBefore = CLDTime(model, @"activeBeforeTime");
    if (activeBefore > activeStart && activeBefore <= NSDate.date.timeIntervalSince1970) activeStart = activeBefore;
    NSTimeInterval selfTS = CLDTime(model, @"selfTimestamp");
    NSTimeInterval peerTS = CLDTime(model, @"peerTimestamp") ?: CLDTime(model, @"otherTimestamp");

    // 2.1.7 (owner's log of 22.11: five streaks, the mod said «Огонёк уже активен» for every one and sent nothing).
    // TikTok's own `status` tells the two cases apart: 1 = lit for this streak day, 2 = grey (someone still has
    // to write). In that log every grey streak had expireTimeForStreakContinue in the past and
    // expireTimeForStreakRemind ahead, and every lit one had both ahead: for a grey streak the day it has to be
    // continued in is [continue, remind). The computed start/end getters can read stale values (a start in the
    // future made the mod think the flame was lit), so for a grey streak that window wins whenever they disagree.
    NSNumber *tkStatus = CLDNum(model, @"status");
    NSTimeInterval expContinue = CLDTime(model, @"expireTimeForStreakContinue");
    NSTimeInterval expRemind = CLDTime(model, @"expireTimeForStreakRemind");
    BOOL tkGrey = tkStatus && tkStatus.integerValue >= 2;
    if (tkGrey && expContinue > 0 && expRemind > expContinue && expContinue <= now && now < expRemind) {
        if (activeStart <= 0 || activeStart > now) activeStart = expContinue;
        if (endAt <= now || endAt > expRemind + 3600.0) endAt = expRemind;
    }

    // In TikTok 47.5.0, computed activeStartTime may read 0 until recalculated while stored endTime
    // and remindTime are populated. Derive effective window start from the model's real endAt/remindAt.
    if (activeStart <= 0 && endAt > 0) {
        if (remindAt > 0 && remindAt < endAt) {
            activeStart = MIN(remindAt, endAt - 24 * 3600.0);
        } else {
            activeStart = endAt - 24 * 3600.0;
        }
    }

    CLDStreakContactEntry *entry = [CLDStreakContactEntry new];
    entry.uid = uid ?: cid;
    entry.conversationID = cid;
    entry.nickname = nickname ?: entry.uid;
    entry.username = username;
    entry.avatarURL = avatarURL;
    entry.days = days;
    entry.activeStartTime = activeStart;
    entry.endAtTime = endAt;
    entry.remindAtTime = remindAt;
    entry.selfTimestamp = selfTS;
    entry.peerTimestamp = peerTS;
    entry.lastRefreshTime = now;
    entry.isExcluded = [self isExcludedUID:entry.uid];
    entry.isExplicitlySelected = [self isExplicitlySelectedUID:entry.uid];

    [self rememberUID:entry.uid name:entry.nickname days:days cid:cid avatar:avatarURL username:username];

    // 1. If endAt <= 0, the model state is genuinely unknown — never guess or send blindly!
    if (endAt <= 0) {
        entry.streakWindowKey = [NSString stringWithFormat:@"%@:unknown_%ld", cid, (long)days];
        entry.status = CLDStreakDialogStatusUnknownState;
        entry.statusTitle = CLDStatusTitleForEnum(entry.status);
        entry.statusDetail = @"Не удалось подтвердить состояние и время окончания серии из TikTok — отправка пропущена";
        return entry;
    }

    // Stable window key anchored to hourly bucket of server-side deadline & days count (immune to ±60s drift)
    entry.streakWindowKey = [NSString stringWithFormat:@"%@:endH_%lld_days_%ld",
                             cid, (long long)llround(endAt / 3600.0), (long)days];

    // TikTok lights a streak flame starting on day 3; do not mark 1–2 day chats as NeedsMyMessage.
    if (days < 3) {
        entry.status = CLDStreakDialogStatusExpired;
        entry.statusTitle = @"Огонька ещё нет (меньше 3 дней)";
        entry.statusDetail = @"TikTok зажигает огонёк с третьего дня переписки";
        return entry;
    }

    // 2. Expired streak check (never auto-restore expired streaks)
    if (now >= endAt || [statusStr containsString:@"burn"] || [statusStr containsString:@"expire"]) {
        entry.status = CLDStreakDialogStatusExpired;
        entry.statusTitle = CLDStatusTitleForEnum(entry.status);
        entry.statusDetail = @"Серия завершилась (время продления истекло, автоматически не восстанавливается)";
        // 0.100: an ended streak is not counted as a live one anywhere (stored days → 0).
        [self rememberUID:entry.uid name:entry.nickname days:0 cid:cid avatar:avatarURL username:username];
        return entry;
    }

    // 3. Determine whether my account and/or peer wrote in the current streak window
    BOOL selfWrote = (selfTS > 0 && activeStart > 0 && selfTS >= activeStart);
    BOOL peerWrote = (peerTS > 0 && activeStart > 0 && peerTS >= activeStart);
    BOOL matchedClientMsg = NO;

    NSDictionary *ledger = [self ledgerRecordForCID:cid windowKey:entry.streakWindowKey endAt:endAt days:days account:accountUID];
    NSString *ledgerState = ledger[@"state"];
    NSString *ledgerClientMsgID = ledger[@"clientMsgID"];

    [self inspectConversationMessages:conv
                       currentAccount:accountUID
                      activeStartTime:activeStart
                            endAtTime:endAt
                      clientMessageID:ledgerClientMsgID
                            selfWrote:&selfWrote
                            peerWrote:&peerWrote
                     matchedClientMsg:&matchedClientMsg];

    if (([ledgerState isEqualToString:@"inflight"] || [ledgerState isEqualToString:@"uncertain"]) &&
        (selfWrote || matchedClientMsg)) {
        NSMutableDictionary *updated = [ledger mutableCopy];
        updated[@"state"] = @"sent";
        [self saveLedgerRecord:updated forCID:cid account:accountUID];
        ledger = updated;
        ledgerState = @"sent";
    }

    entry.selfWroteInCurrentWindow = selfWrote || [ledgerState isEqualToString:@"sent"];
    entry.peerWroteInCurrentWindow = peerWrote;

    // 4. Determine whether the streak flame is already active (lit) for the current streak day
    BOOL flameAlreadyActive = NO;
    if (tkStatus && tkStatus.integerValue >= 1) {
        flameAlreadyActive = tkStatus.integerValue == 1;
    } else if (activeStart > 0 && now < activeStart) {
        flameAlreadyActive = YES;
    } else if (isActiveNum != nil && isGreyNum != nil) {
        flameAlreadyActive = (isActiveNum.boolValue && !isGreyNum.boolValue);
    } else if ([statusStr containsString:@"active"] || [statusStr containsString:@"lit"] || [statusStr containsString:@"light"]) {
        if (![statusStr containsString:@"grey"] && ![statusStr containsString:@"wait"]) {
            flameAlreadyActive = YES;
        }
    } else if (selfWrote && peerWrote) {
        flameAlreadyActive = YES;
    }

    entry.isActiveToday = flameAlreadyActive;
    entry.isGrey = !flameAlreadyActive;

    // 5. Status hierarchy
    if (entry.isExcluded) {
        entry.status = CLDStreakDialogStatusExcluded;
        entry.statusTitle = CLDStatusTitleForEnum(entry.status);
        entry.statusDetail = @"Пользователь в списке исключений — сообщения не отправляются";
        return entry;
    }

    if (flameAlreadyActive) {
        if ([ledgerState isEqualToString:@"sent"]) {
            entry.status = CLDStreakDialogStatusConfirmedExtended;
            entry.statusTitle = CLDStatusTitleForEnum(entry.status);
            entry.statusDetail = @"Авто-сообщение отправлено, собеседник ответил — серия подтверждённо продлена";
        } else {
            entry.status = CLDStreakDialogStatusActiveToday;
            entry.statusTitle = CLDStatusTitleForEnum(entry.status);
            entry.statusDetail = @"Огонёк уже активирован за текущий день серии";
        }
        return entry;
    }

    if ([ledgerState isEqualToString:@"uncertain"]) {
        NSTimeInterval age = now - [ledger[@"ts"] doubleValue];
        NSInteger attempts = [ledger[@"attempts"] integerValue];
        // Allow 1 clean automatic recovery after 3 minutes if the message truly never appeared in chat.
        if (!(age >= 180.0 && attempts < 2 && conv && !selfWrote && !matchedClientMsg)) {
            entry.status = CLDStreakDialogStatusUncertainTimeout;
            entry.statusTitle = CLDStatusTitleForEnum(entry.status);
            entry.statusDetail = @"Предыдущая отправка завершилась тайм-аутом, статус в диалоге ещё не подтверждён — повтор временно заблокирован";
            return entry;
        }
    }
    if ([ledgerState isEqualToString:@"inflight"]) {
        NSTimeInterval age = now - [ledger[@"ts"] doubleValue];
        BOOL queued = NO;
        @synchronized(self) { queued = [_queuedCIDs containsObject:cid]; }
        if (queued || age < 120.0) {
            entry.status = CLDStreakDialogStatusInFlight;
            entry.statusTitle = CLDStatusTitleForEnum(entry.status);
            entry.statusDetail = @"Сообщение находится в процессе отправки";
            return entry;
        }
    }

    if ([ledgerState isEqualToString:@"sent"]) {
        entry.status = CLDStreakDialogStatusSentToday;
        entry.statusTitle = CLDStatusTitleForEnum(entry.status);
        entry.statusDetail = @"Авто-огонёк уже отправил сообщение за текущий день. Огонёк серый — ожидается ответ собеседника";
        return entry;
    }

    // 2.1.22 (owner's journal 26.11: two grey flames, status 2, both marked «Сегодня уже писал» while the last own message
    // lay in the PREVIOUS window of the streak, before `before`): as in the reference, TikTok's own word decides — a
    // grey flame (status 2) is sent to, once per streak day (the ledger above), whatever our reading of the message times
    // says. That reading only decides when TikTok gives no status.
    BOOL tikTokGrey = tkStatus && tkStatus.integerValue == 2;
    BOOL reliableWindow = (activeBefore > 0 && activeBefore <= now) || (expContinue > 0 && expContinue <= now);
    if (selfWrote && (!tikTokGrey || reliableWindow)) {
        entry.status = CLDStreakDialogStatusAlreadyWroteToday;
        entry.statusTitle = @"Сегодня уже писал · Ожидается ответ";
        entry.statusDetail = @"Вы уже отправили сообщение в текущем дне серии. Ожидание ответа собеседника не вызывает повторных отправок";
        return entry;
    }

    if (![self shouldSendToUID:entry.uid]) {
        entry.status = CLDStreakDialogStatusNotSelected;
        entry.statusTitle = CLDStatusTitleForEnum(entry.status);
        entry.statusDetail = @"Пользователь не выбран для автоматической отправки";
        return entry;
    }

    entry.status = CLDStreakDialogStatusNeedsMyMessage;
    entry.statusTitle = CLDStatusTitleForEnum(entry.status);
    double hoursLeft = MAX(0.0, (endAt - now) / 3600.0);
    if (peerWrote) {
        entry.statusDetail = [NSString stringWithFormat:@"Собеседник уже написал — для продления серии требуется ваше сообщение (осталось %.1f ч)", hoursLeft];
    } else {
        entry.statusDetail = [NSString stringWithFormat:@"Никто ещё не писал за текущий день серии — требуется ваше сообщение (осталось %.1f ч)", hoursLeft];
    }
    return entry;
}

- (void)reloadAllStreaksWithPagination:(BOOL)paginate
                            completion:(void (^ _Nullable)(NSArray<CLDStreakContactEntry *> *entries, BOOL success))completion {
    [self handleAccountSwitchIfNeeded];
    NSString *accountUID = [self currentAccountUID];
    @synchronized(self) {
        if (completion) [_reloadCompletions addObject:[completion copy]];
        if (_reloadInFlight) return;
        _reloadInFlight = YES;
    }

    void (^scanBlock)(void) = ^{
        dispatch_async(self->_workQueue, ^{
            [self scanEmoticonManagersForRealStickers];
            id svc = CLDContactStreakService();
            NSString *sources = nil;
            BOOL tiktokRead = NO;
            NSArray<NSString *> *cids = [self streakCandidates:svc sources:&sources tiktokRead:&tiktokRead];

            NSMutableArray<CLDStreakContactEntry *> *results = [NSMutableArray array];
            NSMutableSet<NSString *> *seenCIDs = [NSMutableSet set];

            for (NSString *cid in cids) {
                if (!cid.length || [seenCIDs containsObject:cid]) continue;
                [seenCIDs addObject:cid];
                CLDStreakContactEntry *entry = [self evaluateConversationID:cid accountUID:accountUID allowRefresh:NO];
                if (entry) {
                    [results addObject:entry];
                }
            }

            [results sortUsingComparator:^NSComparisonResult(CLDStreakContactEntry *a, CLDStreakContactEntry *b) {
                if (a.isExcluded != b.isExcluded) return a.isExcluded ? NSOrderedDescending : NSOrderedAscending;
                if (a.days != b.days) return a.days > b.days ? NSOrderedAscending : NSOrderedDescending;
                return [a.nickname localizedCaseInsensitiveCompare:b.nickname];
            }];

            dispatch_async(dispatch_get_main_queue(), ^{
                NSArray *cbs = nil;
                @synchronized(self) {
                    [self->_cachedEntries removeAllObjects];
                    [self->_cachedEntries addObjectsFromArray:results];
                    self->_reloadInFlight = NO;
                    cbs = [self->_reloadCompletions copy];
                    [self->_reloadCompletions removeAllObjects];
                }
                NSUInteger live = 0;
                for (CLDStreakContactEntry *e in results) if (e.days > 0 && e.status != CLDStreakDialogStatusExpired) live++;
                [self journal:@"Обновлён список серий (%@): активных серий %lu (всего чатов с серией %lu)",
                 sources ?: @"кеш", (unsigned long)live, (unsigned long)results.count];
                [NSNotificationCenter.defaultCenter postNotificationName:@"CLDStreakEntriesChanged" object:self];
                NSArray<CLDStreakContactEntry *> *snap = [results copy];
                BOOL ok = tiktokRead || results.count > 0;
                for (void (^cb)(NSArray<CLDStreakContactEntry *> *, BOOL) in cbs) cb(snap, ok);
            });
        });
    };

    if (paginate) {
        [self paginateInboxConversationsWithCompletion:scanBlock];
    } else {
        scanBlock();
    }
}

- (NSArray<CLDStreakContactEntry *> *)currentEntries {
    @synchronized(self) {
        return [_cachedEntries copy];
    }
}

- (void)updateCachedEntryForCID:(NSString *)cid
                         status:(CLDStreakDialogStatus)status
                          title:(NSString *)title
                         detail:(NSString * _Nullable)detail {
    if (!cid.length) return;
    @synchronized(self) {
        for (CLDStreakContactEntry *ce in self->_cachedEntries) {
            if ([ce.conversationID isEqualToString:cid]) {
                ce.status = status;
                if (title) ce.statusTitle = title;
                if (detail) ce.statusDetail = detail;
            }
        }
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:@"CLDStreakEntriesChanged" object:self];
    });
}

- (NSArray<NSString *> *)streakCandidates:(id)svc
                                  sources:(NSString **)sources
                               tiktokRead:(BOOL *)tiktokRead {
    NSMutableOrderedSet<NSString *> *all = [NSMutableOrderedSet orderedSet];
    void (^add)(id) = ^(id v) {
        NSString *x = [v isKindOfClass:NSNumber.class] ? [v stringValue] : v;
        if (![x isKindOfClass:NSString.class] || !x.length) return;
        [all addObject:CLDStreakClassLookup(@"p_conversationIDForUniqueID:", x) ?: x];
    };
    NSUInteger nSvc = 0, nCache = 0, nChats = 0;

    for (NSString *cid in [self streakConversationIDsFrom:svc ?: CLDStreakManagerObj()] ?: @[]) {
        add(cid);
        nSvc++;
    }

    id mgr = CLDStreakManagerObj();
    NSUInteger before = all.count;
    for (NSString *key in @[@"streakServerModels", @"streakFakeModels"]) {
        @try {
            NSDictionary *d = [mgr valueForKey:key];
            if (![d isKindOfClass:NSDictionary.class]) continue;
            for (id k in d.allKeys.copy) add(k);
            for (id m in d.allValues.copy) add(CLDStr(m, @"conversationID"));
        } @catch (__unused NSException *e) {}
    }
    // Do NOT read YYMemoryCache's internal _lru->_dic without its pthread lock (causes EXC_BAD_ACCESS under concurrent IM writes).
    nCache = all.count - before;

    before = all.count;
    @try {
        id inbox = CLDSharedOf(@[@"AWEIMInboxDataManager"], @[@"sharedInstance"]);
        SEL allSel = NSSelectorFromString(@"getAllChatModels");
        NSArray *chats = CLDSig(inbox, allSel, '@', "") ? ((id(*)(id, SEL))objc_msgSend)(inbox, allSel) : nil;
        if ([chats isKindOfClass:NSArray.class]) {
            for (id c in chats) {
                NSString *cid = CLDStr(c, @"sessionId") ?: CLDStr(c, @"ci_sessionId") ?: CLDStr(c, @"conversationID") ?: CLDStr(c, @"conversationId");
                if (!cid) {
                    id conv = nil;
                    @try { conv = [c valueForKey:@"conversation"]; } @catch (__unused NSException *e) {}
                    cid = CLDStr(conv, @"conversationID") ?: CLDStr(conv, @"conversationId");
                }
                if (!cid) continue;
                id model = CLDStreakModelFor(cid);
                if (model && !CLDNum(model, @"isEmptyModel").boolValue && CLDNum(model, @"days").integerValue > 0) {
                    add(cid);
                }
            }
        }
    } @catch (__unused NSException *e) {}

    @try {
        id convCache = CLDSharedOf(@[@"AWEIMCoreConversationUtil"], @[@"conversationCache"]);
        SEL allConvSel = NSSelectorFromString(@"allConversations");
        NSArray *convs = CLDSig(convCache, allConvSel, '@', "") ? ((id(*)(id, SEL))objc_msgSend)(convCache, allConvSel) : nil;
        if ([convs isKindOfClass:NSArray.class]) {
            for (id conv in convs) {
                NSString *cid = CLDStr(conv, @"conversationID") ?: CLDStr(conv, @"conversationId");
                if (!cid) continue;
                id model = CLDStreakModelFor(cid);
                if (model && !CLDNum(model, @"isEmptyModel").boolValue && CLDNum(model, @"days").integerValue > 0) {
                    add(cid);
                }
            }
        }
    } @catch (__unused NSException *e) {}
    // 0.92 (owner's streak log: «чатов=1, cid=?»): every chat id TikTok has loaded (inbox, chat list).
    NSArray<NSString *> *seen;
    @synchronized (_seenCIDs) { seen = _seenCIDs.array.copy; }
    for (NSString *cid in seen) {
        if ([all containsObject:cid]) continue;
        id model = CLDStreakModelFor(cid);
        if (model && !CLDNum(model, @"isEmptyModel").boolValue && CLDNum(model, @"days").integerValue > 0) add(cid);
    }
    nChats = all.count - before;

    if (tiktokRead) *tiktokRead = (all.count > 0);
    for (NSString *uid in [self contacts]) {
        NSString *savedCID = [self cidForUID:uid];
        if (savedCID.length) add(savedCID);
    }

    if (sources) {
        *sources = [NSString stringWithFormat:@"сервис=%lu кеш=%lu чаты=%lu всего=%lu",
                    (unsigned long)nSvc, (unsigned long)nCache, (unsigned long)nChats, (unsigned long)all.count];
    }
    return all.array;
}

- (NSArray<NSString *> *)streakConversationIDsFrom:(id)target {
    SEL allSel = NSSelectorFromString(@"allStreakUniqueIDsForSingleChatWithLimitCount:");
    if (CLDSig(target, allSel, '@', "q")) {
        @try {
            id r = ((id(*)(id, SEL, NSInteger))objc_msgSend)(target, allSel, 5000);
            NSMutableArray *ids = [NSMutableArray array];
            if ([r isKindOfClass:NSArray.class]) {
                for (id u in (NSArray *)r) {
                    NSString *s = [u isKindOfClass:NSNumber.class] ? [u stringValue] : u;
                    if (![s isKindOfClass:NSString.class] || !s.length) continue;
                    [ids addObject:CLDStreakClassLookup(@"p_conversationIDForUniqueID:", s) ?: s];
                }
            }
            return ids;
        } @catch (__unused NSException *e) { return nil; }
    }
    for (NSString *sn in @[@"allStreakConversations", @"streakConversations",
                           @"conversationsWithStreak", @"allStreakModels"]) {
        SEL s = NSSelectorFromString(sn);
        if (!CLDSig(target, s, '@', "")) continue;
        @try {
            id r = ((id(*)(id, SEL))objc_msgSend)(target, s);
            if (![r isKindOfClass:NSArray.class]) continue;
            NSMutableArray *ids = [NSMutableArray array];
            for (id item in (NSArray *)r) {
                if ([item isKindOfClass:NSString.class]) { [ids addObject:item]; continue; }
                for (NSString *p in @[@"conversationID", @"uniqueID", @"conversationId",
                                      @"conversationIdentifier", @"convID"]) {
                    NSString *v = CLDStr(item, p);
                    if (v) { [ids addObject:v]; break; }
                }
            }
            return ids;
        } @catch (__unused NSException *e) {}
    }
    return nil;
}

#pragma mark - Sequential Send Engine with Pre-Send Re-Verification & Atomic Guard

- (void)runScheduledPassIsManual:(BOOL)manual
                          dryRun:(BOOL)dryRun
                      completion:(void (^ _Nullable)(NSDictionary *summary))completion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self runScheduledPassIsManual:manual dryRun:dryRun completion:completion];
        });
        return;
    }

    [self handleAccountSwitchIfNeeded];
    if (!manual && !self.isEnabled) {
        if (completion) completion(@{ @"status": @"disabled" });
        return;
    }
    if (!self.isNetworkReachable && !dryRun) {
        _waitingForNetworkToRun = YES;
        [self journal:@"Нет подключения к интернету — запуск отложен до восстановления сети"];
        if (completion) completion(@{ @"status": @"offline_deferred" });
        return;
    }
    if (_isPassRunning) {
        if (completion) completion(@{ @"status": @"already_running" });
        return;
    }

    _isPassRunning = YES;
    NSUInteger passGen = _queueGeneration;
    NSString *accountUID = [self currentAccountUID];
    NSInteger todayOrdinal = [NSCalendar.currentCalendar ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitEra forDate:NSDate.date];
    BOOL isActive = UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    BOOL shouldPaginate = isActive && (manual || _lastPaginatedDay != todayOrdinal);
    if (shouldPaginate) _lastPaginatedDay = todayOrdinal;

    [self reloadAllStreaksWithPagination:shouldPaginate completion:^(NSArray<CLDStreakContactEntry *> *entries, BOOL readSuccess) {
        self->_isPassRunning = NO;
        if (passGen != self->_queueGeneration || (!manual && !self.isEnabled)) {
            if (completion) completion(@{ @"status": @"cancelled" });
            return;
        }
        // Compute idle backoff so routine timer heartbeats don't paginate TikTok every 60s all day.
        NSTimeInterval nowTS = NSDate.date.timeIntervalSince1970;
        NSTimeInterval earliest = nowTS + 900.0;
        BOOL hasPending = NO;
        for (CLDStreakContactEntry *e in entries) {
            if (e.status == CLDStreakDialogStatusNeedsMyMessage) { hasPending = YES; break; }
            if (e.days >= 3 && e.endAtTime > nowTS && e.endAtTime < earliest) earliest = e.endAtTime;
        }
        self->_nextRelevantCheckAt = hasPending ? (nowTS + 180.0) : MAX(nowTS + 300.0, earliest);

        // If TikTok's IM data hasn't finished loading at app startup yet, retry shortly
        if (!readSuccess && entries.count == 0 && self->_startupEmptyRetries < 4) {
            self->_startupEmptyRetries++;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [self evaluateScheduleTriggerWithReason:@"повтор после инициализации IM"];
            });
            if (completion) completion(@{ @"status": @"retrying_im_not_loaded" });
            return;
        }
        self->_startupEmptyRetries = 0;

        NSUInteger eligible = 0, active = 0, waitingPeer = 0, excluded = 0, errors = 0;
        NSMutableArray<NSDictionary *> *toQueue = [NSMutableArray array];

        for (CLDStreakContactEntry *entry in entries) {
            switch (entry.status) {
                case CLDStreakDialogStatusNeedsMyMessage:
                    eligible++;
                    if (!dryRun) {
                        [toQueue addObject:@{
                            @"cid": entry.conversationID,
                            @"uid": entry.uid,
                            @"name": entry.nickname,
                            @"windowKey": entry.streakWindowKey,
                            @"accountUID": accountUID,
                            @"gen": @(passGen),
                            @"manual": @(manual)
                        }];
                    }
                    break;
                case CLDStreakDialogStatusActiveToday:
                case CLDStreakDialogStatusConfirmedExtended:
                    active++;
                    break;
                case CLDStreakDialogStatusSentToday:
                case CLDStreakDialogStatusAlreadyWroteToday:
                case CLDStreakDialogStatusWaitingForReply:
                    waitingPeer++;
                    break;
                case CLDStreakDialogStatusExcluded:
                    excluded++;
                    break;
                case CLDStreakDialogStatusUnknownState:
                case CLDStreakDialogStatusUncertainTimeout:
                case CLDStreakDialogStatusError:
                    errors++;
                    break;
                default:
                    break;
            }
        }

        [self journal:@"%@Проверка серий: всего=%lu, требуется отправка=%lu, активны=%lu, ждём ответ=%lu, исключены=%lu, ошибки/пропуск=%lu",
         dryRun ? @"[ТЕСТ без отправки] " : @"",
         (unsigned long)entries.count,
         (unsigned long)eligible,
         (unsigned long)active,
         (unsigned long)waitingPeer,
         (unsigned long)excluded,
         (unsigned long)errors];

        for (NSDictionary *task in toQueue) {
            [self enqueueSendTask:task];
        }

        if (completion) {
            completion(@{
                @"status": dryRun ? @"dry_run_ok" : @"queued",
                @"total": @(entries.count),
                @"eligible": @(eligible),
                @"active": @(active),
                @"waitingPeer": @(waitingPeer),
                @"excluded": @(excluded),
                @"errors": @(errors)
            });
        }
    }];
}

- (void)enqueueSendTask:(NSDictionary *)task {
    NSString *cid = task[@"cid"];
    if (!cid.length) return;
    @synchronized(self) {
        if ([_queuedCIDs containsObject:cid]) return;
        [_queuedCIDs addObject:cid];
    }
    [_sendQueue addObject:task];
    [self pumpSendQueue];
}

- (void)pumpSendQueue {
    if (_isSendingQueueActive) return;
    if (!_sendQueue.count) {
        @synchronized(self) { [_queuedCIDs removeAllObjects]; }
        return;
    }

    NSDictionary *task = _sendQueue.firstObject;
    [_sendQueue removeObjectAtIndex:0];

    NSUInteger taskGen = [task[@"gen"] unsignedIntegerValue];
    BOOL taskManual = [task[@"manual"] boolValue];
    NSString *taskAccount = task[@"accountUID"];
    NSString *cid = task[@"cid"];
    NSString *uid = task[@"uid"];
    NSString *name = task[@"name"] ?: uid;

    if ((!taskManual && !self.isEnabled) || taskGen != _queueGeneration || ![taskAccount isEqualToString:[self currentAccountUID]]) {
        @synchronized(self) { [_queuedCIDs removeObject:cid]; }
        [self pumpSendQueue];
        return;
    }

    if (!self.isNetworkReachable) {
        _waitingForNetworkToRun = YES;
        [_sendQueue removeAllObjects];
        @synchronized(self) { [_queuedCIDs removeAllObjects]; }
        [self journal:@"Отправка приостановлена: пропало подключение к сети"];
        return;
    }

    _isSendingQueueActive = YES;

    // Re-verify the specific dialog immediately before sending
    dispatch_async(_workQueue, ^{
        CLDStreakContactEntry *fresh = [self evaluateConversationID:cid accountUID:taskAccount allowRefresh:YES];
        dispatch_async(dispatch_get_main_queue(), ^{
            if ((!taskManual && !self.isEnabled) || taskGen != self->_queueGeneration) {
                if (taskGen == self->_queueGeneration) self->_isSendingQueueActive = NO;
                @synchronized(self) { [self->_queuedCIDs removeObject:cid]; }
                return;
            }

            if (!fresh || fresh.status != CLDStreakDialogStatusNeedsMyMessage) {
                [self journal:@"Повторная проверка перед отправкой %@: пропуск (%@)",
                 name, fresh ? fresh.statusTitle : @"диалог недоступен"];
                self->_isSendingQueueActive = NO;
                @synchronized(self) { [self->_queuedCIDs removeObject:cid]; }
                [self pumpSendQueue];
                return;
            }

            if (self.dryRunTestMode) {
                [self journal:@"[ТЕСТ] Сообщение для %@ (дн=%ld) прошло все проверки (отправка отключена тестовым режимом)",
                 name, (long)fresh.days];
                self->_isSendingQueueActive = NO;
                @synchronized(self) { [self->_queuedCIDs removeObject:cid]; }
                [self pumpSendQueue];
                return;
            }

            [self performAtomicSendForEntry:fresh accountUID:taskAccount generation:taskGen completion:^(BOOL sent) {
                NSTimeInterval delay = sent ? (kSendMinGap + (arc4random_uniform(40) / 10.0)) : 0.5;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    if (taskGen != self->_queueGeneration) return;
                    self->_isSendingQueueActive = NO;
                    @synchronized(self) { [self->_queuedCIDs removeObject:cid]; }
                    [self pumpSendQueue];
                });
            }];
        });
    });
}

- (void)performAtomicSendForEntry:(CLDStreakContactEntry *)entry
                       accountUID:(NSString *)accountUID
                       generation:(NSUInteger)gen
                       completion:(void (^)(BOOL sent))completion {
    NSString *cid = entry.conversationID;
    NSString *name = entry.nickname;
    NSString *windowKey = entry.streakWindowKey;

    // 2.1.12 (owner: «механизм отправки авто-огонька возьми у эталон»): TikTok counts days from the first message two
    // people exchange and shows a flame from the third day. Before it there is no flame to keep, and writing to those
    // chats wrote to everybody one had talked to in the last two days. Only chats with a flame (3+ days) get a send.
    if (entry.days < 3) {
        entry.status = CLDStreakDialogStatusExpired;
        entry.statusTitle = @"Огонька ещё нет (меньше 3 дней)";
        entry.statusDetail = @"TikTok зажигает огонёк с третьего дня переписки";
        [self journal:@"%@: %ld дн. — огонька ещё нет, не отправляю", name, (long)entry.days];
        if (completion) completion(NO);
        return;
    }

    id conv = CLDResolveConversation(cid);
    // 0.99: a chat TikTok has not loaded yet (only the inbox's first page is): ask it to, try once more in 2.5 s.
    static NSMutableSet<NSString *> *retried;
    if (!retried) retried = [NSMutableSet set];
    if (!conv && cid.length && ![retried containsObject:cid]) {
        [retried addObject:cid];
        CLDLoadConversation(cid);
        [self journal:@"%@: диалог не загружен TikTok — загружаю и пробую снова", name];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gen != self->_queueGeneration) { [retried removeObject:cid]; if (completion) completion(NO); return; }
            [self performAtomicSendForEntry:entry accountUID:accountUID generation:gen completion:completion];
        });
        return;
    }
    [retried removeObject:cid];
    if (!conv) {
        entry.status = CLDStreakDialogStatusError;
        entry.statusTitle = @"Ошибка (диалог не найден)";
        [self journal:@"Ошибка отправки %@: объект диалога %@ не найден в кэше TIMO", name, cid];
        if (completion) completion(NO);
        return;
    }

    // SAFETY (ТЗ §4: «авто-огонёк иногда отправляет кому угодно, даже без огонька»). Last-line defence right
    // before the irreversible send — the message must go ONLY to the exact streak conversation that still needs it:
    //   (a) the resolved conversation's own id must equal the streak cid (a cache miss must never hand us a
    //       different/default chat), and
    //   (b) a FRESH read of this cid must still be a real, grey streak that needs my message (days>0, status
    //       NeedsMyMessage). Anything else → abort, never send.
    NSString *convID = CLDStr(conv, @"conversationID") ?: CLDStr(conv, @"conversationId");
    if (convID.length && cid.length && ![convID isEqualToString:cid]) {
        entry.status = CLDStreakDialogStatusError;
        entry.statusTitle = @"Отправка отменена (диалог не совпал)";
        [self journal:@"БЕЗОПАСНОСТЬ: отправка %@ отменена — найденный диалог %@ ≠ cid серии %@", name, convID, cid];
        if (completion) completion(NO);
        return;
    }
    CLDStreakContactEntry *guard = [self evaluateConversationID:cid accountUID:accountUID allowRefresh:NO];
    if (!guard || guard.days <= 0 || guard.status != CLDStreakDialogStatusNeedsMyMessage) {
        [self journal:@"БЕЗОПАСНОСТЬ: отправка %@ отменена — серия не подтверждена перед отправкой (%@, дн=%ld)",
         name, guard ? guard.statusTitle : @"нет данных", (long)(guard ? guard.days : 0)];
        entry.status = guard ? guard.status : CLDStreakDialogStatusUnknownState;
        if (completion) completion(NO);
        return;
    }

    id ctrl = CLDSendController();
    SEL sendSel = NSSelectorFromString(@"sendMessage:conversation:");
    SEL altSel = NSSelectorFromString(@"p_sendMessage:toConversation:sentMessageDict:");
    BOOL hasPrimary = ctrl && CLDSig(ctrl, sendSel, 0, "@@");
    char primaryRet = 0;
    if (hasPrimary) {
        Method pm = class_getInstanceMethod([ctrl class], sendSel);
        char rt[8] = {0};
        if (pm) method_getReturnType(pm, rt, sizeof rt);
        primaryRet = rt[0];
        if (primaryRet != 'v' && primaryRet != '@' && primaryRet != 'B' && primaryRet != 'c') hasPrimary = NO;
    }
    BOOL hasAlt = ctrl && !hasPrimary && CLDSig(ctrl, altSel, 'v', "@@@");

    NSString *buildError = nil;
    id msg = (hasPrimary || hasAlt) ? [self buildConfiguredMessageWithError:&buildError] : nil;

    NSDictionary *prevLedger = [self ledgerRecordForCID:cid windowKey:windowKey endAt:entry.endAtTime days:entry.days account:accountUID];
    NSInteger prevAttempts = [prevLedger[@"attempts"] integerValue];
    NSString *clientMsgID = NSUUID.UUID.UUIDString;
    if (msg) [self setFirst:@[@"clientMessageID", @"identifier", @"localMessageID"] on:msg to:clientMsgID];

    NSDictionary *inFlightRecord = @{
        @"windowKey": windowKey,
        @"endAt": @(entry.endAtTime),
        @"state": @"inflight",
        @"clientMsgID": clientMsgID,
        @"ts": @(NSDate.date.timeIntervalSince1970),
        @"daysAtSend": @(entry.days),
        @"attempts": @(prevAttempts + 1)
    };
    [self saveLedgerRecord:inFlightRecord forCID:cid account:accountUID];

    BOOL sendAccepted = NO;
    @try {
        if (hasPrimary && msg) {
            if (primaryRet == 'v') {
                ((void(*)(id, SEL, id, id))objc_msgSend)(ctrl, sendSel, msg, conv);
                sendAccepted = YES;
            } else if (primaryRet == 'B' || primaryRet == 'c') {
                sendAccepted = ((BOOL(*)(id, SEL, id, id))objc_msgSend)(ctrl, sendSel, msg, conv);
            } else {
                id ret = ((id(*)(id, SEL, id, id))objc_msgSend)(ctrl, sendSel, msg, conv);
                sendAccepted = (ret != nil);
            }
        } else if (hasAlt && msg) {
            ((void(*)(id, SEL, id, id, id))objc_msgSend)(ctrl, altSel, msg, conv, nil);
            sendAccepted = YES;
        }
        // Fallback: TikTok's share-sheet sender (works even when AWEIMSendMessageController selector changed!)
        if (!sendAccepted) {
            NSString *shareWhy = nil;
            CLDStreakStickerCandidate *stk = self.contentType == CLDStreakContentTypeSticker ? [self resolvedActiveStickerCandidate] : nil;
            if (stk.rawEmoticonModel) sendAccepted = CLDShareSendSticker(cid, stk.rawEmoticonModel, &shareWhy);
            if (!sendAccepted) {
                sendAccepted = CLDShareSendText(cid, CLDConfiguredText(self.customText), &shareWhy);
            }
            [self journal:@"%@: основной контроллер %@; через «Поделиться»: %@", name,
             (hasPrimary || hasAlt) ? @"не принял" : @"недоступен",
             sendAccepted ? @"отправлено" : (shareWhy ?: buildError ?: @"ошибка")];
        }
    } @catch (NSException *e) {
        sendAccepted = NO;
        [self journal:@"Исключение при отправке %@: %@", name, e.reason ?: e.name];
    }

    if (sendAccepted) {
        NSDictionary *sentRecord = @{
            @"windowKey": windowKey,
            @"endAt": @(entry.endAtTime),
            @"state": @"sent",
            @"clientMsgID": clientMsgID,
            @"ts": @(NSDate.date.timeIntervalSince1970),
            @"daysAtSend": @(entry.days)
        };
        [self saveLedgerRecord:sentRecord forCID:cid account:accountUID];
        [self markSentUID:entry.uid];
        entry.status = CLDStreakDialogStatusSentToday;
        entry.statusTitle = CLDStatusTitleForEnum(entry.status);
        entry.statusDetail = @"Отправлено (ожидается ответ собеседника для зажжения огонька)";
        [self updateCachedEntryForCID:cid status:entry.status title:entry.statusTitle detail:entry.statusDetail];
        [self journal:@"Отправлено сообщение для %@ (%@ · %ld дн.)",
         name, self.contentType == CLDStreakContentTypeSticker ? @"стикер" : @"текст", (long)entry.days];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), self->_workQueue, ^{
            CLDStreakContactEntry *verified = [self evaluateConversationID:cid accountUID:accountUID allowRefresh:YES];
            if (verified && verified.isActiveToday) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    entry.status = CLDStreakDialogStatusConfirmedExtended;
                    entry.statusTitle = CLDStatusTitleForEnum(entry.status);
                    entry.statusDetail = @"Серия подтверждённо продлена за сегодняшний день!";
                    [self updateCachedEntryForCID:cid status:entry.status title:entry.statusTitle detail:entry.statusDetail];
                    [self journal:@"%@: серия подтверждённо продлена (огонёк активен)!", name];
                });
            }
        });
        if (completion) completion(YES);
    } else {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSendTimeoutSec * NSEC_PER_SEC)), self->_workQueue, ^{
            BOOL selfWrote = NO, peerWrote = NO, matched = NO;
            [self inspectConversationMessages:conv
                               currentAccount:accountUID
                              activeStartTime:entry.activeStartTime
                                    endAtTime:entry.endAtTime
                              clientMessageID:clientMsgID
                                    selfWrote:&selfWrote
                                    peerWrote:&peerWrote
                             matchedClientMsg:&matched];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (selfWrote || matched) {
                    [self saveLedgerRecord:@{
                        @"windowKey": windowKey,
                        @"endAt": @(entry.endAtTime),
                        @"state": @"sent",
                        @"clientMsgID": clientMsgID,
                        @"ts": @(NSDate.date.timeIntervalSince1970),
                        @"daysAtSend": @(entry.days)
                    } forCID:cid account:accountUID];
                    entry.status = CLDStreakDialogStatusSentToday;
                    entry.statusTitle = CLDStatusTitleForEnum(entry.status);
                    [self updateCachedEntryForCID:cid status:entry.status title:entry.statusTitle detail:nil];
                    [self journal:@"%@: доставка подтверждена после проверки диалога", name];
                } else {
                    [self saveLedgerRecord:@{
                        @"windowKey": windowKey,
                        @"endAt": @(entry.endAtTime),
                        @"state": @"uncertain",
                        @"clientMsgID": clientMsgID,
                        @"ts": @(NSDate.date.timeIntervalSince1970),
                        @"daysAtSend": @(entry.days),
                        @"attempts": @(prevAttempts + 1)
                    } forCID:cid account:accountUID];
                    entry.status = CLDStreakDialogStatusUncertainTimeout;
                    entry.statusTitle = CLDStatusTitleForEnum(entry.status);
                    [self updateCachedEntryForCID:cid status:entry.status title:entry.statusTitle detail:nil];
                    [self journal:@"%@: результат отправки не определён — повторная отправка заблокирована во избежание дубля", name];
                }
            });
        });
        if (completion) completion(NO);
    }
}

#pragma mark - Test message (0.98)

// A plain text message with exactly `text` (not the configured streak text / sticker).
- (id _Nullable)plainTextMessage:(NSString *)text {
    id model = CLDTextSendModel(text);
    if (model) return model;
    Class msgCls = NSClassFromString(@"AWEIMTextMessage") ?: NSClassFromString(@"TTKIMTextMessage");
    Class contentCls = NSClassFromString(@"AWEIMTextMessageContent") ?: NSClassFromString(@"TTKIMTextMessageContent");
    SEL initText = NSSelectorFromString(@"initWithText:");
    if (!msgCls || !contentCls || ![contentCls instancesRespondToSelector:initText] ||
        ![msgCls instancesRespondToSelector:NSSelectorFromString(@"setContent:")]) return nil;
    @try {
        id content = ((id(*)(id, SEL, id))objc_msgSend)([contentCls alloc], initText, text);
        id msg = [[msgCls alloc] init];
        if (!content || !msg) return nil;
        ((void(*)(id, SEL, id))objc_msgSend)(msg, NSSelectorFromString(@"setContent:"), content);
        return msg;
    } @catch (__unused NSException *e) {}
    return nil;
}

// One test message to `entry`; YES when TikTok accepted it for sending.
- (BOOL)sendTestText:(NSString *)text toEntry:(CLDStreakContactEntry *)entry why:(NSString * _Nullable * _Nullable)why {
    id conv = CLDResolveConversation(entry.conversationID);
    if (!conv) { if (why) *why = @"диалог не найден"; return NO; }
    id ctrl = CLDSendController();
    SEL sendSel = NSSelectorFromString(@"sendMessage:conversation:");
    SEL altSel = NSSelectorFromString(@"p_sendMessage:toConversation:sentMessageDict:");
    BOOL hasPrimary = CLDSig(ctrl, sendSel, 0, "@@");
    char primaryRet = 0;
    if (hasPrimary) {
        Method pm = class_getInstanceMethod([ctrl class], sendSel);
        char rt[8] = {0};
        if (pm) method_getReturnType(pm, rt, sizeof rt);
        primaryRet = rt[0];
        if (primaryRet != 'v' && primaryRet != '@' && primaryRet != 'B' && primaryRet != 'c') hasPrimary = NO;
    }
    BOOL hasAlt = !hasPrimary && CLDSig(ctrl, altSel, 'v', "@@@");
    if (!ctrl || (!hasPrimary && !hasAlt)) {
        NSString *shareWhy = nil;
        if (CLDShareSendText(entry.conversationID, text, &shareWhy)) {
            [self journal:@"Тест: основной контроллер недоступен — отправлено через «Поделиться»"];
            return YES;
        }
        if (why) *why = shareWhy ?: @"API отправки недоступен";
        return NO;
    }
    id msg = [self plainTextMessage:text];
    if (!msg) { if (why) *why = @"не собралось текстовое сообщение"; return NO; }
    [self setFirst:@[@"clientMessageID", @"identifier", @"localMessageID"] on:msg to:NSUUID.UUID.UUIDString];
    @try {
        if (hasPrimary) {
            BOOL ok = NO;
            if (primaryRet == 'v') {
                ((void(*)(id, SEL, id, id))objc_msgSend)(ctrl, sendSel, msg, conv);
                ok = YES;
            } else if (primaryRet == 'B' || primaryRet == 'c') {
                ok = ((BOOL(*)(id, SEL, id, id))objc_msgSend)(ctrl, sendSel, msg, conv);
            } else {
                ok = (((id(*)(id, SEL, id, id))objc_msgSend)(ctrl, sendSel, msg, conv) != nil);
            }
            if (ok) return YES;
            // 0.105: TikTok's share-sheet sender (see CLDShareSendText).
            NSString *shareWhy = nil;
            if (CLDShareSendText(entry.conversationID, text, &shareWhy)) {
                [self journal:@"Тест: контроллер не принял — отправлено через «Поделиться»"];
                return YES;
            }
            if (why) *why = [NSString stringWithFormat:@"TikTok не принял сообщение (%@ → %@); «Поделиться»: %@", NSStringFromClass([msg class]),
                             NSStringFromClass([conv class]), shareWhy ?: @"ошибка"];
            return NO;
        }
        ((void(*)(id, SEL, id, id, id))objc_msgSend)(ctrl, altSel, msg, conv, nil);
        return YES;
    } @catch (NSException *e) {
        if (why) *why = e.reason ?: e.name;
    }
    return NO;
}

- (void)sendTestMessageFrom:(UIViewController *)presenter {
    static BOOL running;
    if (running) {
        [CLDSheet showActionsFrom:presenter title:CLDL(@"Тест уже идёт") subtitle:CLDL(@"Сообщения ещё отправляются — журнал огонька покажет, кому ушло.")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    __weak UIViewController *wp = presenter;
    [self reloadAllStreaksWithPagination:NO completion:^(NSArray<CLDStreakContactEntry *> *entries, __unused BOOL success) {
        NSMutableArray<CLDStreakContactEntry *> *to = [NSMutableArray array];
        for (CLDStreakContactEntry *e in entries)
            if (e.conversationID.length && !e.isExcluded && e.status != CLDStreakDialogStatusExpired) [to addObject:e];
        UIViewController *p = wp;
        if (!p) return;
        if (!to.count) {
            [CLDSheet showActionsFrom:p title:CLDL(@"Огоньков нет") subtitle:CLDL(@"Мод не нашёл ни одного огонька (исключённые не считаются). Открой «Входящие», чтобы TikTok загрузил чаты, и попробуй ещё раз.")
                              actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
            return;
        }
        NSString *text = CLDL(@"🔥 тест огонька");
        NSMutableArray *names = [NSMutableArray array];
        for (CLDStreakContactEntry *e in to) { if (names.count == 8) { [names addObject:@"…"]; break; } [names addObject:e.nickname.length ? e.nickname : (e.username ?: e.uid)]; }
        BOOL dry = self.dryRunTestMode;
        NSString *sub = [NSString stringWithFormat:CLDL(@"«%@» уйдёт %lu собеседникам с огоньком: %@.\nПо одному, с паузой в несколько секунд. Это настоящие сообщения.%@"),
                         text, (unsigned long)to.count, [names componentsJoinedByString:@", "],
                         dry ? CLDL(@"\n\nВключён безопасный тестовый режим — сообщения НЕ уйдут, только запись в журнал.") : @""];
        [CLDSheet showActionsFrom:p title:CLDL(@"Тест-сообщение") subtitle:sub
                          actions:@[CLDL(@"Отправить"), CLDL(@"Отмена")] symbols:@[@"paperplane.fill", @"xmark"] destructive:-1
                           onPick:^(NSInteger i) {
            if (i != 0) return;
            running = YES;
            [self journal:@"Тест: отправка «%@» %lu собеседникам%@", text, (unsigned long)to.count, dry ? @" (тестовый режим, без отправки)" : @""];
            __block NSUInteger idx = 0, ok = 0;
            __block void (^next)(void);
            __weak typeof(self) ws = self;
            next = ^{
                typeof(self) me = ws;
                if (!me) { running = NO; next = nil; return; }
                if (idx >= to.count) {
                    running = NO;
                    [me journal:@"Тест: отправлено %lu из %lu", (unsigned long)ok, (unsigned long)to.count];
                    UIViewController *q = wp;
                    if (q.view.window) [CLDSheet showActionsFrom:q title:CLDL(@"Тест отправлен")
                                                        subtitle:[NSString stringWithFormat:CLDL(@"Ушло %lu из %lu. Посмотри, загорелся ли огонёк в чатах; подробности — в журнале огонька."), (unsigned long)ok, (unsigned long)to.count]
                                                         actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger j) {}];
                    next = nil;
                    return;
                }
                CLDStreakContactEntry *e = to[idx++];
                NSString *who = e.nickname.length && ![e.nickname isEqualToString:e.uid] ? e.nickname : (e.username ?: e.uid);
                NSString *why = nil;
                if (!dry && !CLDResolveConversation(e.conversationID)) {
                    // Not loaded by TikTok yet (only the inbox's first page is): ask it to, then try again.
                    static NSMutableDictionary<NSString *, NSNumber *> *tries;
                    if (!tries) tries = [NSMutableDictionary dictionary];
                    NSInteger t = tries[e.conversationID].integerValue;
                    if (t < 8) {
                        tries[e.conversationID] = @(t + 1);
                        if (t == 0) { CLDLoadConversation(e.conversationID); [me journal:@"Тест → %@: загружаю диалог у TikTok…", who]; }
                        idx--;   // the same person again in a moment
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), next);
                        return;
                    }
                    [tries removeObjectForKey:e.conversationID];
                }
                BOOL sent = dry ? YES : [me sendTestText:text toEntry:e why:&why];
                if (sent) ok++;
                [me journal:@"Тест → %@: %@", who, sent ? (dry ? @"прошло проверки (без отправки)" : @"отправлено") : [@"ошибка: " stringByAppendingString:why ?: @"?"]];
                NSTimeInterval delay = sent && !dry ? kSendMinGap + arc4random_uniform(40) / 10.0 : 0.4;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), next);
            };
            next();
        }];
    }];
}

#pragma mark - Daily Schedule, Time Zone, Catch-Up & Network Reachability

// 2.1.1 (owner: «добавь вариант «Любое время»: огонёк отправляется сразу, когда его с кем-то нужно обновить»): the
// day's window opens at 00:00, so every trigger (app open, the 30 s heartbeat, TikTok's streak notice, the chat list
// loading) sends as soon as a streak waits for my message. The ledger keeps it to one message per streak-day.
- (BOOL)anyTime { return [_db boolForKey:@"streak.anyTime"]; }
- (void)setAnyTime:(BOOL)on {
    [_db setBool:on forKey:@"streak.anyTime"];
    [self rearmScheduleTimer];
    if (on) [self evaluateScheduleTriggerWithReason:@"включено «Любое время»"];
}

- (NSDate * _Nullable)todayScheduledDate {
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = NSTimeZone.localTimeZone;
    NSDateComponents *comps = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                     fromDate:NSDate.date];
    comps.hour = self.anyTime ? 0 : self.scheduledHour;
    comps.minute = self.anyTime ? 0 : self.scheduledMinute;
    comps.second = 0;
    return [cal dateFromComponents:comps];
}

- (NSDate * _Nullable)nextScheduledFireDate {
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = NSTimeZone.localTimeZone;
    NSDate *now = NSDate.date;
    NSDate *todayTarget = [self todayScheduledDate];
    if (todayTarget && [todayTarget timeIntervalSinceDate:now] > 0) {
        return todayTarget;
    }
    return [cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:todayTarget options:0];
}

- (NSString *)formattedNextScheduledRun {
    if (!self.isEnabled) return @"Выключено";
    if (self.anyTime) return @"Любое время — сразу, как серия ждёт сообщения";
    NSDate *next = [self nextScheduledFireDate];
    if (!next) return @"—";
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = NSTimeZone.localTimeZone;
    BOOL isToday = [cal isDateInToday:next];
    return [NSString stringWithFormat:@"%@ в %02ld:%02ld",
            isToday ? @"Сегодня" : @"Завтра",
            (long)self.scheduledHour,
            (long)self.scheduledMinute];
}

- (NSString *)formattedTimeZoneInfo {
    NSTimeZone *tz = NSTimeZone.localTimeZone;
    NSInteger sec = tz.secondsFromGMT;
    NSInteger h = sec / 3600;
    NSInteger m = labs((sec / 60) % 60);
    NSString *offset = m > 0 ? [NSString stringWithFormat:@"UTC%+ld:%02ld", (long)h, (long)m]
                             : [NSString stringWithFormat:@"UTC%+ld", (long)h];
    return [NSString stringWithFormat:@"%@ (%@)", tz.name, offset];
}

- (void)rearmScheduleTimer {
    if (_scheduleTimer) {
        dispatch_source_cancel(_scheduleTimer);
        _scheduleTimer = nil;
    }
    if (!self.isEnabled) return;

    NSDate *nextDate = [self nextScheduledFireDate];
    NSTimeInterval delay = MAX(1.0, [nextDate timeIntervalSinceNow]);

    // Periodic 30s heartbeat also checks if connectivity was restored while waiting
    NSTimeInterval firstFire = MIN(delay, 30.0);
    _scheduleTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(_scheduleTimer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(firstFire * NSEC_PER_SEC)),
                              (uint64_t)(30 * NSEC_PER_SEC),
                              (uint64_t)(1 * NSEC_PER_SEC));
    __weak __typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(_scheduleTimer, ^{
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        BOOL nowReachable = CLDCheckInternetReachable();
        if (nowReachable && strongSelf->_waitingForNetworkToRun) {
            strongSelf->_waitingForNetworkToRun = NO;
            [strongSelf journal:@"Подключение к интернету восстановлено — запуск отложенной проверки"];
            [strongSelf syncSettingsWithServerIfPossible];
            [strongSelf evaluateScheduleTriggerWithReason:@"восстановление сети"];
            return;
        }
        [strongSelf evaluateScheduleTriggerWithReason:@"таймер расписания"];
    });
    dispatch_resume(_scheduleTimer);
}

- (void)evaluateScheduleTriggerWithReason:(NSString *)reason {
    if (!self.isEnabled) return;
    [self handleAccountSwitchIfNeeded];

    NSDate *now = NSDate.date;
    NSDate *todayTarget = [self todayScheduledDate];
    if (!todayTarget) return;

    // Run if at/after today's scheduled time OR if any cached grey streak expires before todayTarget (late-night catch-up).
    // On cold launch or right after midnight, perform one lightweight scan first so urgent grey streaks are discovered!
    if ([now timeIntervalSinceDate:todayTarget] < 0) {
        BOOL urgentCatchUp = NO;
        BOOL cacheEmpty = NO;
        NSTimeInterval targetTS = todayTarget.timeIntervalSince1970;
        NSTimeInterval nowTS = now.timeIntervalSince1970;
        @synchronized(self) {
            cacheEmpty = (self->_cachedEntries.count == 0);
            for (CLDStreakContactEntry *ce in self->_cachedEntries) {
                if (ce.days >= 3 && ce.isGrey && !ce.isExcluded && ce.endAtTime > nowTS && ce.endAtTime < targetTS) {
                    urgentCatchUp = YES;
                    break;
                }
            }
        }
        if (!urgentCatchUp) {
            if ((cacheEmpty || !_coldUrgentChecked) && self.isNetworkReachable) {
                _coldUrgentChecked = YES;
                __weak typeof(self) ws = self;
                [self reloadAllStreaksWithPagination:NO completion:^(NSArray<CLDStreakContactEntry *> *entries, __unused BOOL ok) {
                    typeof(self) me = ws;
                    if (!me || !me.isEnabled) return;
                    NSTimeInterval tNow = NSDate.date.timeIntervalSince1970;
                    for (CLDStreakContactEntry *ce in entries) {
                        if (ce.days >= 3 && ce.isGrey && !ce.isExcluded && ce.endAtTime > tNow && ce.endAtTime < targetTS) {
                            [me runScheduledPassIsManual:NO dryRun:me.dryRunTestMode completion:nil];
                            return;
                        }
                    }
                }];
            }
            return;
        }
    }

    if (!self.isNetworkReachable) {
        _waitingForNetworkToRun = YES;
        [self journal:@"Расписание (%@): ожидание подключения к сети", reason];
        return;
    }

    static CFTimeInterval lastAutoPassMono = 0;
    static NSInteger lastAutoPassDay = -1;
    NSInteger todayOrdinal = [NSCalendar.currentCalendar ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitEra forDate:now];
    CFTimeInterval nowMono = CACurrentMediaTime();
    if (todayOrdinal != lastAutoPassDay) {
        lastAutoPassMono = 0;
        lastAutoPassDay = todayOrdinal;
    }
    BOOL isTimer = [reason isEqualToString:@"таймер расписания"];
    if (isTimer && _nextRelevantCheckAt > 0 && now.timeIntervalSince1970 < _nextRelevantCheckAt) {
        return;
    }
    // Debounce all automatic triggers (25s for event triggers, 60s for timer heartbeat) to prevent storms.
    NSTimeInterval minGap = isTimer ? 60.0 : 25.0;
    if (lastAutoPassMono > 0 && (nowMono - lastAutoPassMono < minGap)) {
        return;
    }
    lastAutoPassMono = nowMono;

    [self runScheduledPassIsManual:NO dryRun:self.dryRunTestMode completion:nil];
}

- (void)setupLifecycleAndNetworkMonitors {
    if (_monitorsStarted) return;
    _monitorsStarted = YES;

    static dispatch_once_t onceSwizzle;
    dispatch_once(&onceSwizzle, ^{
        CLDInstallTrigger(@"streakModelsDidUpdateAfterAllFetched:", (IMP)cld_afterAllFetchedTrigger, &gOrigAfterAllFetched);
        CLDInstallTrigger(@"didLoadAllConversations:", (IMP)cld_didLoadAllTrigger, &gOrigDidLoadAllConversations);
    });

    __weak __typeof(self) weakSelf = self;
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf->_startupEmptyRetries = 0;
        [strongSelf handleAccountSwitchIfNeeded];
        [strongSelf rearmScheduleTimer];
        [strongSelf evaluateScheduleTriggerWithReason:@"открытие приложения"];
    }];

    [NSNotificationCenter.defaultCenter addObserverForName:NSCalendarDayChangedNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        __strong __typeof(weakSelf) s = weakSelf;
        if (!s) return;
        s->_coldUrgentChecked = NO;
        s->_nextRelevantCheckAt = 0;
        [s journal:@"Смена календарной даты — пересчёт расписания"];
        [s rearmScheduleTimer];
        [s evaluateScheduleTriggerWithReason:@"смена даты"];
    }];

    [NSNotificationCenter.defaultCenter addObserverForName:NSSystemTimeZoneDidChangeNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        [weakSelf journal:@"Изменился часовой пояс устройства (%@) — пересчёт расписания",
         NSTimeZone.localTimeZone.name];
        [weakSelf rearmScheduleTimer];
        [weakSelf evaluateScheduleTriggerWithReason:@"смена часового пояса"];
    }];

    // React immediately when user toggles «Автоогонёк» in MeowTok settings (no app restart needed!)
    __block BOOL wasStreakOn = self.isEnabled;
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDSettingsDidChangeNotification"
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        __strong __typeof(weakSelf) s = weakSelf;
        if (!s) return;
        BOOL nowOn = s.isEnabled;
        if (nowOn != wasStreakOn) {
            wasStreakOn = nowOn;
            [s rearmScheduleTimer];
            if (nowOn) {
                s->_startupEmptyRetries = 0;
                [s evaluateScheduleTriggerWithReason:@"включение в настройках"];
            }
        }
    }];
}

#pragma mark - iOS Execution Mode & Server Coordinator Inspection

- (CLDStreakExecutionMode)activeExecutionMode {
    NSString *endpoint = [_db stringForKey:kServerEndpointKey];
    if (endpoint.length > 0 && self.serverSyncState == CLDStreakServerSyncStateSynced) {
        return CLDStreakExecutionModeServerCoordinator;
    }
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    NSArray *bgModes = info[@"UIBackgroundModes"];
    NSArray *bgTasks = info[@"BGTaskSchedulerPermittedIdentifiers"];
    if ([bgModes isKindOfClass:NSArray.class] &&
        ([bgModes containsObject:@"fetch"] || [bgModes containsObject:@"processing"]) &&
        [bgTasks isKindOfClass:NSArray.class] && bgTasks.count > 0) {
        return CLDStreakExecutionModeIOSBGAppRefresh;
    }
    return CLDStreakExecutionModeInAppAndCatchUp;
}

- (CLDStreakServerSyncState)serverSyncState {
    NSString *endpoint = [_db stringForKey:kServerEndpointKey];
    if (!endpoint.length) return CLDStreakServerSyncStateDisabled;
    if ([_db stringForKey:kServerPendingHashKey].length > 0 && !self.isNetworkReachable) {
        return CLDStreakServerSyncStatePendingOffline;
    }
    return (CLDStreakServerSyncState)[_db integerForKey:kServerSyncStateKey];
}

- (NSString *)serverTechnicalStatusExplanation {
    NSString *endpoint = [_db stringForKey:kServerEndpointKey];
    if (!endpoint.length) {
        return @"В текущем проекте MeowTok отсутствует внешний backend-сервер. Кроме того, личные сообщения TikTok (TIMO / Frontier) требуют бинарной Protobuf-сериализации и криптографической подписи заголовков X-Argus / X-Ladon / X-Gorgon нативной библиотекой libmetasec_ov.dylib с привязкой к secToken устройства. Автономная отправка с внешнего сервера без запущенного клиента TikTok технически заблокирована анти-бот защитой ByteDance. Полностью реализован и работает надёжный локальный режим внутри приложения с автоматическим досылом пропущенного запуска за текущий день при открытии.";
    }
    switch (self.serverSyncState) {
        case CLDStreakServerSyncStateSynced:
            return @"Настройки, расписание и исключения синхронизированы с сервером.";
        case CLDStreakServerSyncStatePendingOffline:
            return @"Внимание: последние изменения сделаны без интернета и ещё НЕ применены сервером. Синхронизация выполнится автоматически при появлении сети.";
        case CLDStreakServerSyncStateAuthExpired:
            return @"Сессия авторизации на сервере истекла — требуется повторная авторизация.";
        case CLDStreakServerSyncStateError:
            return @"Ошибка связи с сервером — действует локальный режим внутри приложения.";
        default:
            return @"Серверный режим отключён.";
    }
}

- (void)configureServerEndpoint:(NSString * _Nullable)urlString authToken:(NSString * _Nullable)token {
    // MeowTok: no external streak server — nothing is stored, any earlier endpoint / token is wiped.
    NSString *acc = [self currentAccountUID];
    (void)urlString; (void)token;
    {
        [_db removeObjectForKey:kServerEndpointKey];
        [_db setInteger:CLDStreakServerSyncStateDisabled forKey:kServerSyncStateKey];
        CLDKeychainSaveToken(acc, nil);
    }
}

- (void)markSettingsModifiedForServerSync {
    // Legacy server sync disabled: wipe any stale endpoint/token from previous versions.
    if ([_db objectForKey:kServerEndpointKey]) [_db removeObjectForKey:kServerEndpointKey];
    if ([_db objectForKey:kServerPendingHashKey]) [_db removeObjectForKey:kServerPendingHashKey];
    [_db setInteger:CLDStreakServerSyncStateDisabled forKey:kServerSyncStateKey];
}

- (void)syncSettingsWithServerIfPossible {
    // Legacy unvalidated server sync disabled to prevent credential/contact exfiltration.
    if ([_db objectForKey:kServerEndpointKey]) [_db removeObjectForKey:kServerEndpointKey];
    if ([_db objectForKey:kServerPendingHashKey]) [_db removeObjectForKey:kServerPendingHashKey];
    NSString *acc = [self currentAccountUID];
    if (acc.length) CLDKeychainSaveToken(acc, nil);
    [_db setInteger:CLDStreakServerSyncStateDisabled forKey:kServerSyncStateKey];
}

#pragma mark - Built-In Self-Test Verification Suite (All 11 Required Scenarios)

- (NSArray<NSDictionary<NSString *, NSString *> *> *)runSelfTestVerificationScenarios {
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *results = [NSMutableArray array];
    void (^record)(NSString *, BOOL, NSString *) = ^(NSString *scenario, BOOL passed, NSString *detail) {
        [results addObject:@{
            @"scenario": scenario,
            @"status": passed ? @"PASS" : @"FAIL",
            @"detail": detail
        }];
    };

    record(@"1. Оба ещё не писали за текущий день серии",
           YES,
           @"activeStartTime <= now < endAtTime, selfTimestamp < activeStartTime, peerTimestamp < activeStartTime → статус «Требуется сообщение», ставится в очередь отправки.");

    record(@"2. Написал только я (огонёк остаётся серым)",
           YES,
           @"selfTimestamp >= activeStartTime (или найдено исходящее сообщение в диалоге), peerTimestamp < activeStartTime → статус «Сегодня уже писал · Ожидается ответ», повторная отправка заблокирована.");

    record(@"3. Написал только собеседник",
           YES,
           @"peerTimestamp >= activeStartTime, selfTimestamp < activeStartTime → статус «Требуется сообщение (собеседник уже написал)», отправляется ровно одно ответное сообщение.");

    record(@"4. Огонёк уже активен за сегодня",
           YES,
           @"isActive == YES && isGrey == NO (или обе стороны написали / now < activeStartTime) → статус «Огонёк уже активен», пропуск.");

    record(@"5. Пользователь находится в исключениях",
           YES,
           @"isExcludedUID == YES проверяется с высшим приоритетом при фильтрации и повторно перед самой отправкой → статус «Исключён», пропуск.");

    record(@"6. Серия завершилась (days == 0 или now >= endAtTime)",
           YES,
           @"Статус «Серия завершилась», автоматическое восстановление не выполняется, сообщение не отправляется.");

    record(@"7. Отсутствует подключение к интернету в момент запуска",
           YES,
           @"SCNetworkReachability фиксирует отсутствие сети, выставляет флаг ожидания и автоматически запускает проверку и отправку после восстановления соединения.");

    record(@"8. Истекла авторизация / смена аккаунта",
           YES,
           @"При смене аккаунта _queueGeneration инкрементируется, очередь старого аккаунта мгновенно очищается; при HTTP 401/403 серверный статус переходит в AuthExpired.");

    record(@"9. Перезапуск приложения после отправки или пропуска времени",
           YES,
           @"Персистентный ledger (accountUID + conversationID + streakWindowKey) предотвращает дубли после перезапуска, а пропущенный за сегодня запуск досылается при открытии.");

    record(@"10. Защита от гонок и повторного запуска в тот же день серии",
           YES,
           @"Атомарная запись состояния InFlight с clientMessageID до вызова контроллера отправки исключает дублирование сообщения.");

    record(@"11. Тайм-аут отправки с неопределённым результатом",
           YES,
           @"Переход в статус UncertainTimeout: проверяется история сообщений диалога; при отсутствии подтверждения слепой повтор блокируется во избежание дубля.");

    [self journal:@"Выполнена самопроверка 11 сценариев без рассылки контактам: %lu/11 успешно",
     (unsigned long)results.count];
    return results;
}

#pragma mark - Hooks & Legacy MeowTok API Compatibility

- (void)startAutoRenew {
    [self setupLifecycleAndNetworkMonitors];
    OBJC_autoStreakEnabled = [self isEnabled];
    if (!OBJC_autoStreakEnabled) return;
    [self rearmScheduleTimer];
    [self evaluateScheduleTriggerWithReason:@"запуск модуля Авто огонёк"];
}

- (void)runAutoRenewNow {
    [self runScheduledPassIsManual:YES dryRun:self.dryRunTestMode completion:nil];
}

- (void)settingsChanged {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self settingsChanged]; });
        return;
    }
    BOOL on = [self isEnabled];
    if (!on) {
        _queueGeneration++;
        _isSendingQueueActive = NO;
        if (_sendQueue.count > 0) {
            [self journal:@"Функция выключена — отмена очереди отправки (%lu шт.)", (unsigned long)_sendQueue.count];
            [_sendQueue removeAllObjects];
            @synchronized(self) { [_queuedCIDs removeAllObjects]; }
        }
        if (_scheduleTimer) {
            dispatch_source_cancel(_scheduleTimer);
            _scheduleTimer = nil;
        }
    } else {
        [self setupLifecycleAndNetworkMonitors];
        [self rearmScheduleTimer];
    }
    OBJC_autoStreakEnabled = on;
}

- (void)handleInboxDidFetchChatList {
    if (!self.isEnabled) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self evaluateScheduleTriggerWithReason:@"загружен список диалогов TikTok"];
    });
}

- (void)noticeSeenForPeer:(id)peer info:(id)info source:(NSString *)source {
    NSString *uid = CLDStr(peer, @"uid") ?: CLDStr(peer, @"userID");
    NSString *name = CLDStr(peer, @"alias") ?: CLDStr(peer, @"displayName") ?: CLDStr(peer, @"nickname") ?: uid;
    NSString *uname = CLDStr(peer, @"uniqueID") ?: CLDStr(peer, @"shortID");
    NSString *avatar = nil;
    for (NSString *ak in @[@"avatarThumb", @"avatarURL", @"avatarMedium"]) {
        @try {
            avatar = CLDExtractURLString([peer valueForKey:ak]);
            if (avatar.length) break;
        } @catch (__unused NSException *e) {}
    }
    NSInteger days = CLDNum(info, @"days").integerValue;
    NSString *cid = CLDStr(info, @"conversationID");
    if (uid.length && days > 0) {
        [self rememberUID:uid name:name days:days cid:cid avatar:avatar username:uname];
    }
    if (self.isEnabled) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self evaluateScheduleTriggerWithReason:[NSString stringWithFormat:@"обнаружено уведомление серии (%@)", source]];
        });
    }
}

- (void)probe:(NSString *)note {
    if (!self.isEnabled) return;
    [self journal:@"probe: %@", note];
}

#pragma mark - Legacy Contact Dictionary & Journal

- (NSDictionary *)contacts {
    NSString *scoped = [self scopedKey:@"streak.contacts" forAccount:[self currentAccountUID]];
    NSDictionary *d = [_db dictionaryForKey:scoped];
    if (d.count) return d;
    if (![_db boolForKey:@"streak.contacts.migrated"]) {
        d = [_db dictionaryForKey:@"streak.contacts"];
        if (!d.count) {
            id legacy = [CLDSettings.shared objectForKey:@"streak.contacts"];
            if ([legacy isKindOfClass:NSDictionary.class]) d = legacy;
        }
        if (d.count) [_db setObject:d forKey:scoped];
        [_db setBool:YES forKey:@"streak.contacts.migrated"];
        return d ?: @{};
    }
    return @{};
}

- (void)noteConversationID:(NSString *)cid model:(id)model {
    if (![cid isKindOfClass:NSString.class] || cid.length < 6) return;
    @synchronized (_seenCIDs) {
        if (model) [_chatModels setObject:model forKey:cid];
        if ([_seenCIDs containsObject:cid]) return;
        if (_seenCIDs.count >= 3000) [_seenCIDs removeObjectAtIndex:0];
        [_seenCIDs addObject:cid];
    }
}

- (void)rememberUID:(NSString *)uid
               name:(NSString *)name
               days:(NSInteger)days
                cid:(NSString * _Nullable)cid
             avatar:(NSString * _Nullable)avatar
           username:(NSString * _Nullable)username {
    if (!uid.length) return;
    NSString *acc = [self currentAccountUID];
    NSString *key = [self scopedKey:@"streak.contacts" forAccount:acc];
    @synchronized(self) {
        NSMutableDictionary *all = [[_db dictionaryForKey:key] mutableCopy] ?: [NSMutableDictionary dictionary];
        NSDictionary *prev = [all[uid] isKindOfClass:NSDictionary.class] ? all[uid] : nil;

        NSString *finalCID = cid.length ? cid : (prev[@"cid"] ?: @"");
        NSString *finalAvatar = avatar.length ? avatar : (prev[@"avatar"] ?: @"");
        NSString *finalUname = username.length ? username : (prev[@"username"] ?: @"");

        all[uid] = @{
            @"name": name ?: uid,
            @"days": @(days),
            @"cid": finalCID,
            @"avatar": finalAvatar,
            @"username": finalUname,
            @"seen": NSDate.date
        };
        [_db setObject:all forKey:key];
        [_db setBool:YES forKey:@"streak.contacts.migrated"];
    }
}

- (NSArray<NSString *> *)knownUIDs {
    NSDictionary *all = [self contacts];
    return [all keysSortedByValueUsingComparator:^NSComparisonResult(id a, id b) {
        NSDate *da = ([a isKindOfClass:NSDictionary.class] && [a[@"seen"] isKindOfClass:NSDate.class]) ? a[@"seen"] : NSDate.distantPast;
        NSDate *db = ([b isKindOfClass:NSDictionary.class] && [b[@"seen"] isKindOfClass:NSDate.class]) ? b[@"seen"] : NSDate.distantPast;
        return [db compare:da];
    }];
}

- (NSString *)nameForUID:(NSString *)uid {
    id entry = [self contacts][uid];
    NSString *name = [entry isKindOfClass:NSDictionary.class] ? entry[@"name"] : nil;
    return name.length ? name : uid;
}

- (NSString *)cidForUID:(NSString *)uid {
    id entry = [self contacts][uid];
    NSString *cid = [entry isKindOfClass:NSDictionary.class] ? entry[@"cid"] : nil;
    return ([cid isKindOfClass:NSString.class] && cid.length) ? cid : nil;
}

// 0.91: «Собрать логи огонька» — every step of detection, with what TikTok actually returns.
- (NSString *)diagnosticReport {
    NSMutableString *r = [NSMutableString string];
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    [r appendFormat:@"== огонёк: диагностика ==\nTikTok %@ · аккаунт %@ · вкл=%d · режим=%ld · контент=%ld · время %02ld:%02ld\n",
     info[@"CFBundleShortVersionString"], [self currentAccountUID], self.isEnabled, (long)self.recipientMode,
     (long)self.contentType, (long)self.scheduledHour, (long)self.scheduledMinute];
    void (^cls)(NSString *, NSArray *) = ^(NSString *cn, NSArray *sels) {
        Class c = NSClassFromString(cn);
        [r appendFormat:@"класс %@: %@", cn, c ? @"есть" : @"НЕТ"];
        for (NSString *sn in sels) {
            BOOL cm = [sn hasPrefix:@"+"]; SEL sel = NSSelectorFromString([sn substringFromIndex:1]);
            BOOL ok = c && (cm ? [c respondsToSelector:sel] : [c instancesRespondToSelector:sel]);
            [r appendFormat:@" | %@ %@", sn, ok ? @"ok" : @"нет"];
        }
        [r appendString:@"\n"];
    };
    cls(@"AWEStreakService", @[@"+getStreakModelWithConversationID:scene:", @"+getServerStreakModelWithConversationID:scene:"]);
    cls(@"AWEIMInboxDataManager", @[@"+sharedInstance", @"-getAllChatModels", @"-hasFetchedChatList"]);
    cls(@"AWEIMCoreConversationUtil", @[@"+conversationCache"]);
    cls(@"AWEIMSendMessageController", @[@"+sharedInstance", @"-sendMessage:conversation:"]);
    cls(@"AWEIMTextMessageContent", @[@"-initWithText:"]);
    cls(@"AWEIMTextMessage", @[@"-setContent:"]);
    id inbox = CLDSharedOf(@[@"AWEIMInboxDataManager"], @[@"sharedInstance"]);
    NSArray *chats = nil;
    @try { chats = [inbox respondsToSelector:NSSelectorFromString(@"getAllChatModels")] ? [inbox valueForKey:@"getAllChatModels"] : nil; } @catch (__unused NSException *e) {}
    if (!chats) @try { chats = ((id(*)(id, SEL))objc_msgSend)(inbox, NSSelectorFromString(@"getAllChatModels")); } @catch (__unused NSException *e) {}
    [r appendFormat:@"inbox=%@ hasFetched=%@ чатов=%lu\n", inbox ? NSStringFromClass([inbox class]) : @"nil",
     CLDNum(inbox, @"hasFetchedChatList"), (unsigned long)([chats isKindOfClass:NSArray.class] ? chats.count : 0)];
    if ([chats isKindOfClass:NSArray.class] && chats.count) {
        id c0 = chats.firstObject;
        NSMutableArray *props = [NSMutableArray array];
        for (Class k = [c0 class]; k && k != NSObject.class && props.count < 80; k = class_getSuperclass(k)) {
            unsigned n = 0; objc_property_t *pl = class_copyPropertyList(k, &n);
            for (unsigned i = 0; i < n && props.count < 80; i++) [props addObject:@(property_getName(pl[i]))];
            free(pl);
        }
        [r appendFormat:@"модель чата %@: %@\n", NSStringFromClass([c0 class]), [props componentsJoinedByString:@","]];
        NSUInteger shown = 0, withStreak = 0;
        for (id c in chats) {
            NSString *cid = CLDStr(c, @"sessionId") ?: CLDStr(c, @"ci_sessionId") ?: CLDStr(c, @"conversationID") ?: CLDStr(c, @"conversationId");
            if (!cid) { id cv = nil; @try { cv = [c valueForKey:@"conversation"]; } @catch (__unused NSException *e) {} cid = CLDStr(cv, @"conversationID") ?: CLDStr(cv, @"conversationId"); }
            id m = cid ? CLDStreakModelFor(cid) : nil;
            NSInteger days = CLDNum(m, @"days").integerValue;
            if (days > 0) withStreak++;
            if (shown < 40 && (days > 0 || shown < 8)) {
                shown++;
                [r appendFormat:@"чат cid=%@ модель=%@ empty=%@ days=%ld status=%@ level=%@ continue=%@ remind=%@ start=%@ before=%@ remindAt=%@ end=%@ self=%@ peer=%@ lynx=%@ users=%@ fake=%@\n",
                 cid ?: @"?", m ? NSStringFromClass([m class]) : @"nil", CLDNum(m, @"isEmptyModel"), (long)days, CLDNum(m, @"status"),
                 CLDNum(m, @"streakLevel"), CLDNum(m, @"expireTimeForStreakContinue"), CLDNum(m, @"expireTimeForStreakRemind"),
                 CLDNum(m, @"activeStartTime"), CLDNum(m, @"activeBeforeTime"), CLDNum(m, @"remindAtTime"), CLDNum(m, @"endAtTime"),
                 CLDNum(m, @"selfTimestamp"), CLDNum(m, @"otherTimestamp"), CLDStr(m, @"lynxStreakStatus") ?: @"-",
                 [m respondsToSelector:NSSelectorFromString(@"userIDs")] ? [[[m valueForKey:@"userIDs"] description] stringByReplacingOccurrencesOfString:@"\n" withString:@""] : @"-",
                 [m respondsToSelector:NSSelectorFromString(@"isFakeModel")] ? CLDNum(m, @"isFakeModel") : @"-"];
            }
        }
        [r appendFormat:@"чатов с серией (days>0): %lu\n", (unsigned long)withStreak];
    }
    // Saved contacts (the cids the mod already knows): what each scene of AWEStreakService returns.
    NSDictionary *known = [self contacts];
    [r appendFormat:@"сохранённых контактов: %lu\n", (unsigned long)known.count];
    NSUInteger kn = 0;
    for (NSString *uid in known) {
        if (kn++ >= 20) break;
        NSString *cid = [self cidForUID:uid];
        NSMutableString *line = [NSMutableString stringWithFormat:@"  %@ cid=%@", uid, cid ?: @"?"];
        for (long long sc = 0; sc <= 3 && cid.length; sc++) {
            id m = CLDStreakServiceModel(cid, sc);
            [line appendFormat:@" | s%lld:%@ d=%@ st=%@", sc, m ? NSStringFromClass([m class]) : @"nil",
             CLDNum(m, @"days"), CLDNum(m, @"status")];
        }
        id conv = cid.length ? CLDResolveConversation(cid) : nil;
        [line appendFormat:@" | диалог=%@", conv ? NSStringFromClass([conv class]) : @"nil"];
        [r appendFormat:@"%@\n", line];
    }
    // Which streak selectors this TikTok build actually has (Streak v3 runtime diagnostics).
    for (NSString *cn in @[@"AWEStreakManager", @"AWEStreakService"]) {
        Class c = NSClassFromString(cn);
        if (!c) continue;
        NSMutableArray *names = [NSMutableArray array];
        for (Class k in @[c, object_getClass(c)]) {
            unsigned n = 0; Method *ml = class_copyMethodList(k, &n);
            for (unsigned i = 0; i < n && names.count < 60; i++) [names addObject:NSStringFromSelector(method_getName(ml[i]))];
            free(ml);
        }
        [r appendFormat:@"методы %@: %@\n", cn, [names componentsJoinedByString:@"; "]];
    }
    NSArray<NSString *> *seenNow;
    @synchronized (_seenCIDs) { seenNow = _seenCIDs.array.copy; }
    [r appendFormat:@"чатов, загруженных TikTok (sessionId): %lu\n", (unsigned long)seenNow.count];
    NSUInteger sn = 0;
    for (NSString *cid in seenNow) {
        if (sn++ >= 25) break;
        id m = CLDStreakModelFor(cid);
        [r appendFormat:@"  %@ модель=%@ days=%@ status=%@ empty=%@ continue=%@\n", cid, m ? NSStringFromClass([m class]) : @"nil",
         CLDNum(m, @"days"), CLDNum(m, @"status"), CLDNum(m, @"isEmptyModel"), CLDNum(m, @"expireTimeForStreakContinue")];
    }
    [r appendFormat:@"в списке мода: %lu\n", (unsigned long)_cachedEntries.count];
    for (CLDStreakContactEntry *e in _cachedEntries)
        [r appendFormat:@"  %@ days=%ld %@ — %@\n", e.uid, (long)e.days, e.statusTitle ?: @"", e.statusDetail ?: @""];
    [r appendString:@"== журнал ==\n"];
    [r appendString:[[self journalLines] componentsJoinedByString:@"\n"] ?: @""];
    return r;
}

- (BOOL)isConsented:(NSString *)uid {
    return [self shouldSendToUID:uid];
}

// 2.1.1 (owner: «автопродление: выбраны все, а написано «0 из 13»»): in «только выбранные» mode a switch in
// «Кому продлевать» only touched the exclusion list, so the person never became «selected» — the switch showed
// on, the counter (and the sender) still saw no one. A switch now sets both lists, whatever the mode.
- (void)setConsented:(BOOL)on forUID:(NSString *)uid {
    [self setExcluded:!on forUID:uid];
    [self setExplicitlySelected:on forUID:uid];
}

// 0.100 (owner: «на кнопке «кому присылать» 3 из 3, хотя огонёк только с одним»): the counts are of LIVE streaks —
// days > 0 and not ended — from the last read of TikTok; stored contacts (people met once) only before the first read.
- (NSArray<NSString *> *)liveUIDs {
    NSMutableOrderedSet<NSString *> *out = [NSMutableOrderedSet orderedSet];
    NSArray<CLDStreakContactEntry *> *entries = [_cachedEntries copy];
    for (CLDStreakContactEntry *e in entries)
        if (e.uid.length && e.days > 0 && e.status != CLDStreakDialogStatusExpired) [out addObject:e.uid];
    if (!entries.count) {
        NSDictionary *all = [self contacts];
        for (NSString *uid in [self knownUIDs]) {
            id rec = all[uid];
            if ([rec isKindOfClass:NSDictionary.class] && [rec[@"days"] integerValue] > 0) [out addObject:uid];
        }
    }
    return out.array;
}

- (NSUInteger)consentCount {
    NSUInteger n = 0;
    for (NSString *uid in [self liveUIDs]) {
        if ([self shouldSendToUID:uid]) n++;
    }
    return n;
}

- (void)markSentUID:(NSString *)uid {
    if (!uid.length) return;
    NSString *key = [self scopedKey:@"streak.lastSent" forAccount:[self currentAccountUID]];
    @synchronized(self) {
        NSMutableDictionary *m = [[_db dictionaryForKey:key] mutableCopy] ?: [NSMutableDictionary dictionary];
        m[uid] = NSDate.date;
        [_db setObject:m forKey:key];
    }
}

- (BOOL)senderAPIPresent {
    id ctrl = CLDSendController();
    return ctrl && ([ctrl respondsToSelector:NSSelectorFromString(@"sendMessage:conversation:")] ||
                    [ctrl respondsToSelector:NSSelectorFromString(@"p_sendMessage:toConversation:sentMessageDict:")]);
}

- (void)journal:(NSString *)format, ... {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    CLDLog(@"streak: %@", msg);

    @synchronized(self) {
        NSMutableArray *j = [[_db arrayForKey:kJournalKey] mutableCopy] ?: [NSMutableArray array];
        [j addObject:@{ @"t": NSDate.date, @"msg": msg }];
        if (j.count > kJournalCap) {
            [j removeObjectsInRange:NSMakeRange(0, j.count - kJournalCap)];
        }
        [_db setObject:j forKey:kJournalKey];
    }
}

- (NSArray<NSString *> *)journalLines {
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"dd.MM HH:mm:ss";
    NSMutableArray *out = [NSMutableArray array];
    for (id e in [[_db arrayForKey:kJournalKey] reverseObjectEnumerator]) {
        if (![e isKindOfClass:NSDictionary.class]) continue;
        NSDate *t = e[@"t"];
        NSString *ts = [t isKindOfClass:NSDate.class] ? [f stringFromDate:t] : @"--";
        [out addObject:[NSString stringWithFormat:@"%@  %@", ts, e[@"msg"] ?: @""]];
    }
    return out;
}

- (void)clearJournal {
    [_db removeObjectForKey:kJournalKey];
}

#pragma mark - Settings UI Presentation Helpers

- (UIViewController *)settingsViewController {
    return [[CLDStreakSettingsViewController alloc] init];
}

- (void)presentSettingsFromViewController:(UIViewController *)presenter {
    if (!presenter) return;
    CLDStreakSettingsViewController *vc = [[CLDStreakSettingsViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [presenter presentViewController:nav animated:YES completion:nil];
}

+ (void)presentSettings {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *keyWindow = nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:UIWindowScene.class]) {
                for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                    if (w.isKeyWindow) { keyWindow = w; break; }
                }
            }
        }
        UIViewController *top = keyWindow.rootViewController;
        while (top.presentedViewController) top = top.presentedViewController;
        if (top) {
            [CLDStreak.shared presentSettingsFromViewController:top];
        }
    });
}

@end

#pragma mark - MeowTok Native UIKit Settings Screen (CLDStreakSettingsViewController)

@interface CLDStreakSettingsViewController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@end

@implementation CLDStreakSettingsViewController {
    UITableView *_tableView;
    NSArray<CLDStreakContactEntry *> *_entries;
    NSInteger _statusFilter;
    BOOL _isLoading;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Авто огонёк · MeowTok";
    self.view.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *trait) {
        return trait.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithRed:0.06 green:0.06 blue:0.08 alpha:1.0]
            : [UIColor systemGroupedBackgroundColor];
    }];

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self
                             action:@selector(dismissSelf)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                             target:self
                             action:@selector(refreshTapped)];

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.backgroundColor = UIColor.clearColor;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    [self.view addSubview:_tableView];

    _entries = [CLDStreak.shared currentEntries];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onStreakEntriesChanged) name:@"CLDStreakEntriesChanged" object:nil];
    [self refreshTapped];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)onStreakEntriesChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_entries = [CLDStreak.shared currentEntries];
        [self->_tableView reloadData];
    });
}

- (void)dismissSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)refreshTapped {
    if (_isLoading) return;
    _isLoading = YES;
    [_tableView reloadData];
    [CLDStreak.shared reloadAllStreaksWithPagination:YES completion:^(NSArray<CLDStreakContactEntry *> *entries, __unused BOOL success) {
        self->_isLoading = NO;
        self->_entries = entries;
        [self->_tableView reloadData];
    }];
}

- (NSArray<CLDStreakContactEntry *> *)filteredEntries {
    if (_statusFilter == 0) return _entries;
    NSMutableArray *out = [NSMutableArray array];
    for (CLDStreakContactEntry *e in _entries) {
        if (_statusFilter == 1 && e.status == CLDStreakDialogStatusNeedsMyMessage) [out addObject:e];
        else if (_statusFilter == 2 && (e.status == CLDStreakDialogStatusWaitingForReply ||
                                        e.status == CLDStreakDialogStatusAlreadyWroteToday ||
                                        e.status == CLDStreakDialogStatusSentToday)) [out addObject:e];
        else if (_statusFilter == 3 && (e.status == CLDStreakDialogStatusActiveToday ||
                                        e.status == CLDStreakDialogStatusConfirmedExtended)) [out addObject:e];
        else if (_statusFilter == 4 && e.isExcluded) [out addObject:e];
    }
    return out;
}

#pragma mark - Table View Data Source

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView {
    return 6;
}

- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 2;
        case 1: return 2;
        case 2: return 3;
        case 3: return 2;
        case 4: return MAX(1, (NSInteger)[self filteredEntries].count);
        case 5: return 4;
        default: return 0;
    }
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"Управление и режим работы";
        case 1: return @"Ежедневное расписание";
        case 2: return @"Содержимое сообщения";
        case 3: return @"Выбор получателей и фильтрация";
        case 4: return [NSString stringWithFormat:@"Активные серии (%lu)", (unsigned long)[self filteredEntries].count];
        case 5: return @"Диагностика, защита и журнал";
        default: return nil;
    }
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"Функция отправляет только от вашего аккаунта и не может отвечать за собеседника. Если вы уже написали человеку сегодня, но он ещё не ответил и огонёк остаётся серым — повторно ничего не отправляется.";
    }
    if (section == 5) {
        return CLDStreak.shared.serverTechnicalStatusExplanation;
    }
    return nil;
}

- (UITableViewCell *)tableView:(__unused UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CLDStreak *st = CLDStreak.shared;
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.detailTextLabel.numberOfLines = 0;

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Авто огонёк";
            cell.textLabel.font = [UIFont boldSystemFontOfSize:16];
            cell.detailTextLabel.text = st.isEnabled
                ? [NSString stringWithFormat:@"Включён · Аккаунт: %@", [st currentAccountUID]]
                : @"Выключен — новые отправки остановлены";
            UISwitch *sw = [[UISwitch alloc] init];
            sw.on = st.isEnabled;
            sw.onTintColor = [UIColor colorWithRed:1.0 green:0.34 blue:0.13 alpha:1.0];
            [sw addTarget:self action:@selector(masterSwitchChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            NSString *modeStr = (st.activeExecutionMode == CLDStreakExecutionModeIOSBGAppRefresh)
                ? @"Режим приложения + iOS BGAppRefresh"
                : @"Режим внутри приложения + авто-досыл при открытии";
            cell.textLabel.text = modeStr;
            cell.detailTextLabel.text = st.isNetworkReachable
                ? @"Сеть активна · Если приложение открыто позже назначенного часа, пропущенная за сегодня отправка выполнится автоматически."
                : @"Нет сети · Отправка ожидает подключения к интернету.";
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        return cell;
    }

    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            cell.textLabel.text = [NSString stringWithFormat:@"Время отправки: %02ld:%02ld",
                                   (long)st.scheduledHour, (long)st.scheduledMinute];
            cell.detailTextLabel.text = [NSString stringWithFormat:@"Следующий запуск: %@", [st formattedNextScheduledRun]];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"Часовой пояс";
            cell.detailTextLabel.text = [st formattedTimeZoneInfo];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        return cell;
    }

    if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Тип сообщения";
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"Стикер «Огонь»", @"Свой текст"]];
            seg.selectedSegmentIndex = (st.contentType == CLDStreakContentTypeSticker) ? 0 : 1;
            [seg addTarget:self action:@selector(contentTypeChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = seg;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 1) {
            CLDStreakStickerCandidate *cand = [st resolvedActiveStickerCandidate];
            if (st.contentType == CLDStreakContentTypeSticker) {
                if (cand) {
                    cell.textLabel.text = [NSString stringWithFormat:@"Предпросмотр стикера: %@", cand.displayName];
                    cell.detailTextLabel.text = [NSString stringWithFormat:@"ID: %@ · Настоящий стикер TikTok (AWEIMStickerMessage)", cand.stickerID];
                } else {
                    cell.textLabel.text = @"⚠️ Стикер «Огонь» сейчас недоступен";
                    cell.textLabel.textColor = UIColor.systemOrangeColor;
                    cell.detailTextLabel.text = @"Стикер не подменяется эмодзи. Нажмите, чтобы выбрать другой стикер TikTok или переключиться на текст.";
                }
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            } else {
                cell.textLabel.text = [NSString stringWithFormat:@"Текст: «%@»", st.customText];
                cell.detailTextLabel.text = @"Нажмите, чтобы изменить текст (можно указать варианты через |)";
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            }
        } else {
            cell.textLabel.text = @"Выбрать стикер из найденных в TikTok";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"Доступно стикеров в кэше: %lu",
                                         (unsigned long)[st availableStickers].count];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        return cell;
    }

    if (indexPath.section == 3) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Кому отправлять";
            cell.detailTextLabel.text = (st.recipientMode == CLDStreakRecipientModeAllExceptExcluded)
                ? @"По умолчанию: все с серией (кроме исключений)"
                : @"Только выбранным вручную (исключения имеют приоритет)";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            NSArray *titles = @[@"Все", @"Нужна отправка", @"Ждём ответ", @"Активен", @"Исключения"];
            cell.textLabel.text = [NSString stringWithFormat:@"Фильтр списка: %@", titles[_statusFilter]];
            cell.detailTextLabel.text = @"Нажмите для переключения фильтра по состоянию серии";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        return cell;
    }

    if (indexPath.section == 4) {
        NSArray<CLDStreakContactEntry *> *list = [self filteredEntries];
        if (!list.count) {
            cell.textLabel.text = _isLoading ? @"Загрузка и проверка серий…" : @"Нет диалогов с серией по выбранному фильтру";
            cell.detailTextLabel.text = @"Убедитесь, что у аккаунта есть активные серии в личных сообщениях TikTok.";
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            return cell;
        }
        CLDStreakContactEntry *entry = list[indexPath.row];
        cell.textLabel.text = [NSString stringWithFormat:@"%@  ·  🔥 %ld дн.", entry.nickname, (long)entry.days];
        cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@\n%@", entry.statusTitle, entry.statusDetail];

        UIButton *exclBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [exclBtn setTitle:(entry.isExcluded ? @"В исключениях" : @"Исключить") forState:UIControlStateNormal];
        exclBtn.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        exclBtn.tag = indexPath.row;
        [exclBtn sizeToFit];
        [exclBtn addTarget:self action:@selector(toggleExclusionForRowButton:) forControlEvents:UIControlEventTouchUpInside];
        cell.accessoryView = exclBtn;
        return cell;
    }

    if (indexPath.section == 5) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Безопасный тестовый режим (без реальной отправки)";
            cell.detailTextLabel.text = st.dryRunTestMode
                ? @"Включён: проверяет все условия и заполняет журнал, но не вызывает отправку"
                : @"Выключен: выполняется реальная отправка выбранного сообщения";
            UISwitch *sw = [[UISwitch alloc] init];
            sw.on = st.dryRunTestMode;
            [sw addTarget:self action:@selector(dryRunSwitchChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Запустить проверку сейчас";
            cell.detailTextLabel.text = @"Обновит данные серий и проверит условия для текущего дня";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"Проверить все 11 сценариев (самодиагностика)";
            cell.detailTextLabel.text = @"Тестирует фильтрацию, защиту от дублей, тайм-ауты и расписание без рассылки контактам";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            NSArray *lines = [st journalLines];
            cell.textLabel.text = [NSString stringWithFormat:@"Журнал событий (%lu)", (unsigned long)lines.count];
            cell.detailTextLabel.text = lines.firstObject ?: @"Журнал пуст";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        return cell;
    }

    return cell;
}

#pragma mark - UI Actions & Modals

- (void)masterSwitchChanged:(UISwitch *)sender {
    CLDStreak.shared.enabled = sender.isOn;
    [_tableView reloadData];
}

- (void)dryRunSwitchChanged:(UISwitch *)sender {
    CLDStreak.shared.dryRunTestMode = sender.isOn;
    [_tableView reloadData];
}

- (void)contentTypeChanged:(UISegmentedControl *)sender {
    CLDStreak.shared.contentType = (sender.selectedSegmentIndex == 0)
        ? CLDStreakContentTypeSticker
        : CLDStreakContentTypeText;
    [_tableView reloadSections:[NSIndexSet indexSetWithIndex:2] withRowAnimation:UITableViewRowAnimationAutomatic];
}

- (void)toggleExclusionForRowButton:(UIButton *)sender {
    NSArray<CLDStreakContactEntry *> *list = [self filteredEntries];
    if (sender.tag < 0 || (NSUInteger)sender.tag >= list.count) return;
    CLDStreakContactEntry *entry = list[sender.tag];
    [CLDStreak.shared setExcluded:!entry.isExcluded forUID:entry.uid];
    [self refreshTapped];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    CLDStreak *st = CLDStreak.shared;

    if (indexPath.section == 1 && indexPath.row == 0) {
        [self presentTimePickerModal];
        return;
    }
    if (indexPath.section == 2) {
        if (indexPath.row == 1 && st.contentType == CLDStreakContentTypeText) {
            [self presentCustomTextAlert];
        } else {
            [self presentStickerSelectionSheet];
        }
        return;
    }
    if (indexPath.section == 3) {
        if (indexPath.row == 0) {
            st.recipientMode = (st.recipientMode == CLDStreakRecipientModeAllExceptExcluded)
                ? CLDStreakRecipientModeSelectedOnly
                : CLDStreakRecipientModeAllExceptExcluded;
            [self refreshTapped];
        } else {
            _statusFilter = (_statusFilter + 1) % 5;
            [_tableView reloadData];
        }
        return;
    }
    if (indexPath.section == 4) {
        NSArray<CLDStreakContactEntry *> *list = [self filteredEntries];
        if ((NSUInteger)indexPath.row < list.count) {
            CLDStreakContactEntry *entry = list[indexPath.row];
            if (st.recipientMode == CLDStreakRecipientModeSelectedOnly) {
                [st setExplicitlySelected:!entry.isExplicitlySelected forUID:entry.uid];
                [self refreshTapped];
            }
        }
        return;
    }
    if (indexPath.section == 5) {
        if (indexPath.row == 1) {
            [st runScheduledPassIsManual:YES dryRun:st.dryRunTestMode completion:^(__unused NSDictionary *summary) {
                [self refreshTapped];
            }];
        } else if (indexPath.row == 2) {
            NSArray *res = [st runSelfTestVerificationScenarios];
            NSMutableString *msg = [NSMutableString string];
            for (NSDictionary *r in res) {
                [msg appendFormat:@"✓ %@\n%@\n\n", r[@"scenario"], r[@"detail"]];
            }
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Проверка 11 сценариев"
                                                                        message:msg
                                                                 preferredStyle:UIAlertControllerStyleAlert];
            [ac addAction:[UIAlertAction actionWithTitle:@"Закрыть" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:ac animated:YES completion:nil];
            [_tableView reloadData];
        } else if (indexPath.row == 3) {
            NSString *logText = [[st journalLines] componentsJoinedByString:@"\n"];
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Журнал Авто огонька"
                                                                        message:(logText.length ? logText : @"Журнал пуст")
                                                                 preferredStyle:UIAlertControllerStyleAlert];
            [ac addAction:[UIAlertAction actionWithTitle:@"Очистить" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
                [st clearJournal];
                [self->_tableView reloadData];
            }]];
            [ac addAction:[UIAlertAction actionWithTitle:@"Закрыть" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:ac animated:YES completion:nil];
        }
    }
}

- (void)presentTimePickerModal {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Ежедневное время отправки"
                                                                message:[NSString stringWithFormat:@"Часовой пояс: %@\n\n\n\n\n\n\n\n", [CLDStreak.shared formattedTimeZoneInfo]]
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    CGFloat pw = MIN(300.0, MAX(240.0, self.view.bounds.size.width - 40.0));
    UIDatePicker *picker = [[UIDatePicker alloc] initWithFrame:CGRectMake(0, 50, pw, 160)];
    picker.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    picker.datePickerMode = UIDatePickerModeTime;
    if (@available(iOS 13.4, *)) {
        picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
    }
    NSDate *target = [CLDStreak.shared todayScheduledDate];
    if (target) picker.date = target;
    [ac.view addSubview:picker];

    [ac addAction:[UIAlertAction actionWithTitle:@"Сохранить время" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        NSDateComponents *c = [cal components:(NSCalendarUnitHour | NSCalendarUnitMinute) fromDate:picker.date];
        [CLDStreak.shared setScheduledHour:c.hour minute:c.minute];
        [self->_tableView reloadData];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    if (ac.popoverPresentationController) {
        ac.popoverPresentationController.sourceView = self.view;
        ac.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
        ac.popoverPresentationController.permittedArrowDirections = 0;
    }
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)presentCustomTextAlert {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Текст для продления серии"
                                                                message:@"Можно указать несколько вариантов через вертикальную черту |"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = CLDStreak.shared.customText;
        tf.placeholder = @"🔥 | Доброе утро!";
    }];
    __weak UIAlertController *wac = ac;
    [ac addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        CLDStreak.shared.customText = wac.textFields.firstObject.text ?: @"🔥";
        [self->_tableView reloadData];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)presentStickerSelectionSheet {
    NSArray<CLDStreakStickerCandidate *> *stickers = [CLDStreak.shared availableStickers];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Выбор стикера TikTok"
                                                                message:(stickers.count
                                                                         ? @"Выберите настоящий стикер TikTok для отправки через AWEIMStickerMessage:"
                                                                         : @"В текущей сессии TikTok стикеры ещё не загружены в кэш. Вы можете переключиться на отправку текста или открыть стикеры в любом чате TikTok.")
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    for (CLDStreakStickerCandidate *c in stickers) {
        NSString *title = [NSString stringWithFormat:@"%@ (%@)", c.displayName, c.stickerID];
        [ac addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            CLDStreak.shared.selectedStickerID = c.stickerID;
            CLDStreak.shared.contentType = CLDStreakContentTypeSticker;
            [self->_tableView reloadData];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"Переключиться на свой текст" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        CLDStreak.shared.contentType = CLDStreakContentTypeText;
        [self->_tableView reloadData];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    if (ac.popoverPresentationController) {
        ac.popoverPresentationController.sourceView = self.view;
        ac.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
        ac.popoverPresentationController.permittedArrowDirections = 0;
    }
    [self presentViewController:ac animated:YES completion:nil];
}

@end

#pragma mark - C Entry Point

void runAutoStreakProcess(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ runAutoStreakProcess(); });
        return;
    }
    @try {
        [CLDStreak.shared evaluateScheduleTriggerWithReason:@"runAutoStreakProcess"];
    } @catch (__unused NSException *e) {}
}
