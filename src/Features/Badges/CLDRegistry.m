// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDSafeKV.h"
#import "CLDRegistry.h"
#import "CLDLoc.h"
#import "CLDTheme.h"
NSDictionary *CLDSocialMe(NSString *uid);
NSDictionary *CLDSocialRec(NSString *uid);
BOOL CLDSocialKnows(NSString *uid);
NSString *CLDSocialImageURL(NSString *path);
void CLDSocialRefresh(void);
#import "CLDLoc.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import <objc/message.h>
#import <os/lock.h>

NSString * const CLDOwnerUsername = @"m3owmeres";
// Live MeowTok badges server (Cloudflare Worker + KV).
NSString * const CLDBadgesFeedURL = @"https://meowtok-badges.egorillarionov69.workers.dev/badges.json";
static NSString * const kServerURL = @"meow.badges.serverURL";

static NSString * const kSuite     = @"com.claudetok.ios.settings";   // matches CLDSettings.shared suite
static NSString * const kUIDMap    = @"meow.badges.byUID";            // isolated keys (no legacy SkyTok data)
static NSString * const kOldMap    = @"badges.byUsername";
static NSString * const kSharedMap = @"meow.badges.shared";
static NSString * const kSharedFrames = @"meow.badges.sharedFrames";
static NSString * const kLocalFrames  = @"meow.badges.localFrames";
static NSString * const kSharedOwner = @"meow.badges.sharedOwner";
static NSString * const kOwnerUID  = @"meow.badges.ownerUID";
static NSString * const kToken     = @"meow.badges.ghToken";
static NSString * const kHidden    = @"meow.badges.hidden";
static NSString * const kGradPick  = @"meow.badges.gradPick";
static NSString * const kGradPickAt = @"meow.badges.gradPickAt";
static NSString * const kGradOn    = @"meow.badges.gradOn";
static NSString * const kFramePick = @"meow.badges.framePick";
static NSString * const kOwnFrame  = @"meow.badges.ownFrame";
static NSString * const kNames     = @"meow.badges.displayNames";
static NSString * const kLocalFormat = @"meow.badges.localFormat";
static NSString * const kDeleted   = @"_deleted";            // local tombstone: the uid was removed here
static void CLDAnnounceNames(void);

@implementation CLDBadgeDef @end
@implementation CLDUserStyle @end

@implementation CLDRegistry {
    NSUserDefaults *_db;
    NSDictionary<NSString *, CLDBadgeDef *> *_catalog;
    NSString *_publishStatus;
    BOOL _publishQueued;
    NSMutableDictionary<NSString *, NSString *> *_names;
    os_unfair_lock _namesLock;
    NSSet<NSString *> *_styledUIDs;   // uids in the downloaded list; read from any thread
    NSData *_lastFeed;                // last downloaded list: an unchanged one is not re-applied
    NSUInteger _localGen;             // bumped on every local edit (a publish clears only what it sent)
    dispatch_source_t _poll;
}

+ (instancetype)shared {
    static CLDRegistry *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [CLDRegistry new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _db = [[NSUserDefaults alloc] initWithSuiteName:kSuite] ?: NSUserDefaults.standardUserDefaults;
        _catalog = [self buildCatalog];
        if ([_db objectForKey:kOldMap]) [_db removeObjectForKey:kOldMap];
        // Up to 0.13 every grant stored a full copy of the whole list here, and that copy
        // hid every later change from the server for good (a developer badge granted or taken
        // by the owner never reached the developer's phone, his admin panel vanished).
        // Published edits are on the server: the old copy goes.
        if ([_db integerForKey:kLocalFormat] < 2) {
            [_db removeObjectForKey:kUIDMap];
            [_db setInteger:2 forKey:kLocalFormat];
        }
        id n = [_db dictionaryForKey:kNames];
        _names = [n isKindOfClass:NSDictionary.class] ? [n mutableCopy] : [NSMutableDictionary dictionary];
        _styledUIDs = [NSSet setWithArray:[_db dictionaryForKey:kSharedMap].allKeys ?: @[]];
        [self refreshShared];
        // Poll badges every 5 min with ETag conditional GET (304 = 0 bytes body) to save traffic & battery.
        _poll = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_timer(_poll, dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_SEC), 300 * NSEC_PER_SEC, 30 * NSEC_PER_SEC);
        __weak typeof(self) ws = self;
        dispatch_source_set_event_handler(_poll, ^{
            if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) [ws refreshShared];
        });
        dispatch_resume(_poll);
    }
    return self;
}

- (NSDictionary<NSString *, CLDBadgeDef *> *)buildCatalog {
    CLDBadgeDef *(^mk)(NSString *, NSString *, NSString *, NSString *, uint32_t, uint32_t) =
    ^CLDBadgeDef *(NSString *bid, NSString *title, NSString *desc, NSString *sym, uint32_t c1, uint32_t c2) {
        CLDBadgeDef *d = [CLDBadgeDef new];
        d.bid = bid; d.title = title; d.desc = desc; d.symbol = sym; d.c1 = c1; d.c2 = c2;
        return d;
    };
    NSString *bug = @"cld:net";   // 2.1.45 (owner): a butterfly net, drawn (CLDBadgeView.m)
    NSString *cake = [UIImage systemImageNamed:@"birthday.cake.fill"] ? @"birthday.cake.fill" : @"gift.fill";
    return @{
        @"owner"     : mk(@"owner",     @"Owner",      CLDL(@"Создатель meowtok."),                          @"crown.fill",  0xFFD65A, 0xF0932B),
        @"developer" : mk(@"developer", @"Developer",  CLDL(@"Разработчик meowtok. Может выдавать бейджи."), @"chevron.left.forwardslash.chevron.right", 0x34D399, 0x0EA5E9),
        @"supporter" : mk(@"supporter", @"Supporter",  CLDL(@"Поддерживает проект."),                       @"heart.fill",  0xFF7EB3, 0xC084FC),
        @"old"       : mk(@"old",       CLDL(@"Олд"),        CLDL(@"С нами с самых первых версий."),              @"hourglass",   0x60A5FA, 0x6366F1),
        @"bughunter" : mk(@"bughunter", @"Bug Hunter", CLDL(@"Нашёл и прислал баг."),                       bug,            0xFB923C, 0xEF4444),
        // 0.69 (owner): «Тестер» — the owner's flask icon (built in), pink → cyan like the picture.
        @"tester"    : mk(@"tester",    CLDL(@"Тестер"), CLDL(@"Один из первых тестеров meowtok: присылает много багов и помогает разработке."), @"cld:tester", 0xF29AF7, 0x1BC8FA),
        // 0.84 (owner): «Менеджер» — следит за ТГК и модерирует чат (a shield with a check: the
        // moderator); «Помощь в разработке» — the owner's design: a gear with a four-point star inside,
        // pale lavender on deep violet; «Фишка-дел» — given for an idea that made it into MeowTok.
        @"manager"   : mk(@"manager",   CLDL(@"Менеджер"), CLDL(@"Следит за телеграм-каналом и модерирует чат MeowTok."), @"checkmark.shield.fill", 0x5EEAD4, 0x3B82F6),
        @"helper"    : mk(@"helper",    CLDL(@"Помощь в разработке"), CLDL(@"Помог в разработке мода."), @"cld:helper", 0xD6DEFF, 0x7C83E8),
        @"idea"      : mk(@"idea",      CLDL(@"Фишка-дел"), CLDL(@"Выдаётся за идею фишки, которая была реализована в MeowTok."), @"lightbulb.fill", 0xFDE68A, 0xF59E0B),
        // 0.101 (owner): «Друг» — друг создателя MeowTok; «Сладость» — любимчик небесного. Only the owner gives them.
        @"friend"    : mk(@"friend",    CLDL(@"Друг"), CLDL(@"Друг создателя MeowTok."), @"person.2.fill", 0x86EFAC, 0x22C55E),
        @"sweet"     : mk(@"sweet",     CLDL(@"Сладость"), CLDL(@"Любимчик m3owmeres."), cake, 0xFBCFE8, 0xF472B6),
        @"zhyrny"    : mk(@"zhyrny",    CLDL(@"Жырный MeowTokер"), CLDL(@"Шуточный бейдж от m3owmeres. Самый жырный MeowTok-ер."), @"fork.knife.circle.fill", 0xFFD166, 0xF97316),
        // 2.1.7 (owner: «добавь бейдж «Медийка»: реклама, видео про мод»). Any admin gives it, the bot too.
        @"media"     : mk(@"media",     CLDL(@"Медийка"), CLDL(@"Рассказывает о MeowTok: реклама, видео и посты про мод."), @"megaphone.fill", 0xFF6A88, 0xFFB45E),
    };
}

- (CLDBadgeDef *)badgeForID:(NSString *)bid { return bid ? _catalog[bid] : nil; }
// 1.3.26: «tester», «manager» and «media» are removed from default catalog badges.
- (NSArray<NSString *> *)catalogIDs { return @[@"owner", @"developer", @"supporter", @"old", @"bughunter", @"helper", @"idea", @"friend", @"sweet", @"zhyrny"]; }
- (BOOL)isCustomID:(NSString *)bid { return [bid hasPrefix:@"c"] && !_catalog[bid]; }
- (BOOL)isPrivileged:(NSString *)bid {
    return [bid isEqualToString:@"owner"] || [bid isEqualToString:@"developer"] || [bid isEqualToString:@"friend"] ||
           [bid isEqualToString:@"sweet"] || [bid isEqualToString:@"zhyrny"] || [self isCustomID:bid];
}

// Ids renamed in 0.3.
static NSString *CLDMigrateID(NSString *bid) {
    if ([bid isEqualToString:@"beta"]) return @"developer";
    if ([bid isEqualToString:@"early"]) return @"old";
    return bid;
}

#pragma mark - identity

+ (NSString *)normalizeUsername:(NSString *)raw {
    if (![raw isKindOfClass:NSString.class]) return nil;
    NSString *u = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    while ([u hasPrefix:@"@"]) u = [u substringFromIndex:1];
    u = u.lowercaseString;
    return u.length ? u : nil;
}

+ (NSString *)normalizeUID:(NSString *)raw {
    if ([raw isKindOfClass:NSNumber.class]) raw = [(NSNumber *)raw stringValue];
    if (![raw isKindOfClass:NSString.class]) return nil;
    NSString *d = [[raw componentsSeparatedByCharactersInSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet]
                   componentsJoinedByString:@""];
    return d.length ? d : nil;
}

static id CLDKVC(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

- (NSString *)usernameFromUser:(id)user {
    // 47.5.0 keeps the @handle in AWEUserModel.customID (there is no uniqueId ivar);
    // the others cover IM/contact models.
    for (NSString *k in @[@"customID", @"uniqueIDForShow", @"uniqueId", @"uniqueID", @"unique_id"]) {
        NSString *u = [CLDRegistry normalizeUsername:CLDKVC(user, k)];
        if (u) return u;
    }
    return nil;
}

- (NSString *)uidFromUser:(id)user {
    for (NSString *k in @[@"userID", @"uid", @"userId"]) {
        NSString *u = [CLDRegistry normalizeUID:CLDKVC(user, k)];
        if (u) return u;
    }
    return nil;
}

- (id)currentUserModel {
    id cur = nil;
    @try {
        Class cls = objc_getClass("AWEUser");
        SEL sel = sel_registerName("currentUser");
        if (cls && [cls respondsToSelector:sel]) cur = ((id (*)(Class, SEL))objc_msgSend)(cls, sel);
        if (!cur) {
            // Fallback: -[[AWEUserService sharedService] currentLoginUser]
            Class svc = objc_getClass("AWEUserService");
            SEL shared = sel_registerName("sharedService"), login = sel_registerName("currentLoginUser");
            id s = (svc && [svc respondsToSelector:shared]) ? ((id (*)(Class, SEL))objc_msgSend)(svc, shared) : nil;
            if ([s respondsToSelector:login]) cur = ((id (*)(id, SEL))objc_msgSend)(s, login);
        }
    } @catch (__unused NSException *e) { cur = nil; }
    return cur;
}

- (NSString *)currentUsername { return [self usernameFromUser:[self currentUserModel]]; }
- (NSString *)currentUID      { return [self uidFromUser:[self currentUserModel]]; }

- (BOOL)isOwnerCurrent {
    id me = [self currentUserModel];
    if (![[self usernameFromUser:me] isEqualToString:CLDOwnerUsername]) return NO;
    NSString *uid = [self uidFromUser:me];
    if (uid && ![[_db stringForKey:kOwnerUID] isEqualToString:uid]) [_db setObject:uid forKey:kOwnerUID];
    return YES;
}

- (BOOL)isDeveloperCurrent {
    NSString *me = [self currentUID];
    return me && [[self badgesForUID:me] containsObject:@"developer"];
}

- (BOOL)canGrant:(NSString *)bid {
    if ([self isOwnerCurrent]) return YES;
    return [self isDeveloperCurrent] && ![self isPrivileged:bid];
}

- (BOOL)canCreateCustom { return [self isOwnerCurrent]; }

#pragma mark - maps

static NSDictionary *CLDDict(id m) { return [m isKindOfClass:NSDictionary.class] ? m : @{}; }

- (NSDictionary *)localMap  { return CLDDict([_db objectForKey:kUIDMap]); }
- (NSDictionary *)sharedMap { return CLDDict([_db objectForKey:kSharedMap]); }

// The owner's uid as everyone sees it: this device's own record, else the file's "_owner".
- (NSString *)ownerUID {
    NSString *o = [_db stringForKey:kOwnerUID];
    if (o.length) return o;
    o = [_db stringForKey:kSharedOwner];
    return o.length ? o : nil;
}

// What a granting device edits and publishes: the shared list with this device's
// unpublished edits on top (only the uids edited here; removals are tombstones).
- (NSDictionary *)mergedMap {
    NSMutableDictionary *m = [self.sharedMap mutableCopy];
    [self.localMap enumerateKeysAndObjectsUsingBlock:^(id uid, id e, __unused BOOL *stop) {
        if ([CLDDict(e)[kDeleted] boolValue]) [m removeObjectForKey:uid]; else m[uid] = e;
    }];
    return m;
}

- (BOOL)isOwnerUID:(NSString *)uid {
    NSString *o = [self ownerUID];
    return uid && o && [uid isEqualToString:o];
}

// Local entry, else the shared one, else the built-in owner default.
- (NSDictionary *)entryForUID:(NSString *)uid handle:(NSString *)handle {
    uid = [CLDRegistry normalizeUID:uid];
    id e = uid ? (self.localMap[uid] ?: self.sharedMap[uid]) : nil;
    if ([e isKindOfClass:NSDictionary.class] && ![e[kDeleted] boolValue]) return e;
    if ([self isOwnerUID:uid] || [handle isEqualToString:CLDOwnerUsername])
        return @{ @"badges": @[@"owner"], @"name": CLDOwnerUsername };
    return nil;
}

// Badge ids of an entry: migrated, de-duplicated, and validated — a privileged badge
// counts only when the owner granted it (legacy entries without "grants" predate
// developers, so everything in them came from the owner).
- (NSArray<NSString *> *)validIDsIn:(NSDictionary *)e uid:(NSString *)uid {
    id raw = e[@"badges"];
    if (![raw isKindOfClass:NSArray.class]) return @[];
    NSDictionary *grants = CLDDict(e[@"grants"]);
    BOOL legacy = ![e[@"grants"] isKindOfClass:NSDictionary.class];
    NSString *owner = [self ownerUID];
    NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
    for (id b in raw) if ([b isKindOfClass:NSString.class]) [ids addObject:CLDMigrateID(b)];
    NSMutableArray *out = [NSMutableArray array];
    NSMutableArray *custom = [NSMutableArray array];
    for (NSString *bid in ids) {
        BOOL hiddenDefault = [bid isEqualToString:@"tester"] || [bid isEqualToString:@"manager"] || [bid isEqualToString:@"media"];
        BOOL known = (_catalog[bid] && !hiddenDefault) || ([self isCustomID:bid] && [CLDDict(e[@"custom"])[bid] isKindOfClass:NSDictionary.class]);
        if (!known) continue;
        if ([self isPrivileged:bid] && !legacy) {
            NSString *by = [CLDRegistry normalizeUID:CLDDict(grants[bid])[@"by"]];
            BOOL ownerSelf = [bid isEqualToString:@"owner"] && [self isOwnerUID:uid];
            if (!ownerSelf && !(by && owner && [by isEqualToString:owner])) continue;
        }
        [([self isCustomID:bid] ? custom : out) addObject:bid];
    }
    NSMutableArray *sorted = [NSMutableArray array];
    for (NSString *bid in self.catalogIDs) if ([out containsObject:bid]) [sorted addObject:bid];
    [sorted addObjectsFromArray:custom];
    return sorted;
}

- (CLDBadgeDef *)defFor:(NSString *)bid entry:(NSDictionary *)e {
    CLDBadgeDef *base = _catalog[bid];
    CLDBadgeDef *d = [CLDBadgeDef new];
    if (base) {
        d.bid = bid; d.title = base.title; d.desc = base.desc; d.symbol = base.symbol; d.c1 = base.c1; d.c2 = base.c2;
    } else {
        NSDictionary *c = CLDDict(CLDDict(e[@"custom"])[bid]);
        d.bid = bid; d.custom = YES; d.symbol = @"cld:custom"; d.c1 = 0xA78BFA; d.c2 = 0xF472B6;   // 0.84: a «your own» mark
        d.title = [c[@"title"] isKindOfClass:NSString.class] ? c[@"title"] : CLDL(@"Бейдж");
        d.desc = [c[@"desc"] isKindOfClass:NSString.class] ? c[@"desc"] : @"";
        if ([c[@"img"] isKindOfClass:NSString.class]) {
            NSURL *imgURL = [NSURL URLWithString:c[@"img"]];
            NSURL *srvURL = [NSURL URLWithString:[self serverURL]];
            if (CLDIsSafeHTTPSURL(imgURL) && srvURL.host.length &&
                [imgURL.host.lowercaseString isEqualToString:srvURL.host.lowercaseString]) {
                d.imageURL = c[@"img"];
            }
        }
    }
    NSDictionary *g = CLDDict(CLDDict(e[@"grants"])[bid]);
    // 0.84: «Фишка-дел» names its feature (the note written when it was granted).
    NSString *note = [g[@"note"] isKindOfClass:NSString.class] ? g[@"note"] : nil;
    if ([bid isEqualToString:@"idea"] && note.length)
        d.desc = [NSString stringWithFormat:CLDL(@"Выдаётся за идею фишки «%@», которая была реализована в MeowTok."), note];
    NSString *byName = [g[@"byName"] isKindOfClass:NSString.class] ? g[@"byName"] : nil;
    if (!byName.length && [self isOwnerUID:[CLDRegistry normalizeUID:g[@"by"]]]) byName = CLDOwnerUsername;
    if (!byName.length && ![e[@"grants"] isKindOfClass:NSDictionary.class]) byName = CLDOwnerUsername;   // legacy
    d.grantedBy = byName;
    double at = [g[@"at"] respondsToSelector:@selector(doubleValue)] ? [g[@"at"] doubleValue] : 0;
    d.grantedAt = at > 0 ? [NSDate dateWithTimeIntervalSince1970:at] : nil;
    return d;
}

- (NSArray<CLDBadgeDef *> *)badgeDefsForUID:(NSString *)uid {
    NSDictionary *e = [self entryForUID:uid handle:[self isOwnerUID:uid] ? CLDOwnerUsername : nil];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *bid in [self validIDsIn:e uid:[CLDRegistry normalizeUID:uid]]) [out addObject:[self defFor:bid entry:e]];
    return out;
}

// 1.3.26: built-in «rays» + admin-created custom frames synced via badges.json "_frames".
- (NSDictionary *)mergedFrames {
    NSMutableDictionary *m = [CLDDict([_db objectForKey:kSharedFrames]) mutableCopy];
    [CLDDict([_db objectForKey:kLocalFrames]) enumerateKeysAndObjectsUsingBlock:^(id fid, id f, __unused BOOL *stop) {
        if ([CLDDict(f)[kDeleted] boolValue]) [m removeObjectForKey:fid];
        else if ([f isKindOfClass:NSDictionary.class]) m[fid] = f;
    }];
    return m;
}
- (void)storeLocalFrames:(NSDictionary *)m {
    NSDictionary *shared = CLDDict([_db objectForKey:kSharedFrames]);
    NSMutableDictionary *local = [NSMutableDictionary dictionary];
    [m enumerateKeysAndObjectsUsingBlock:^(id fid, id f, __unused BOOL *stop) {
        if (![f isEqual:shared[fid]]) local[fid] = f;
    }];
    for (id fid in shared) if (!m[fid]) local[fid] = @{ kDeleted: @YES };
    [CLDSettings.shared setObject:local forKey:kLocalFrames];
    _localGen++;
    CLDAnnounceNames();
    [self schedulePublish];
}
- (NSDictionary *)frameDefForID:(NSString *)fid {
    if (![fid isKindOfClass:NSString.class] || !fid.length) return nil;
    if ([fid isEqualToString:@"rays"]) {
        return @{ @"id": @"rays", @"title": CLDL(@"Ангельское свечение"), @"style": @"rays",
                  @"c1": @"#FFD65A", @"c2": @"#FFF3C4", @"spin": @YES, @"builtin": @YES };
    }
    NSDictionary *f = CLDDict(self.mergedFrames[fid]);
    if (!f.count) return nil;
    NSString *title = [f[@"title"] isKindOfClass:NSString.class] && [f[@"title"] length] ? f[@"title"] : fid;
    NSString *style = [f[@"style"] isKindOfClass:NSString.class] && [f[@"style"] length] ? f[@"style"] : @"rays";
    NSString *c1 = [f[@"c1"] isKindOfClass:NSString.class] && [f[@"c1"] length] ? f[@"c1"] : @"#7DD3FC";
    NSString *c2 = [f[@"c2"] isKindOfClass:NSString.class] && [f[@"c2"] length] ? f[@"c2"] : @"#A78BFA";
    return @{ @"id": fid, @"title": title, @"style": style, @"c1": c1, @"c2": c2,
              @"spin": @([f[@"spin"] boolValue]), @"builtin": @NO,
              @"at": [f[@"at"] respondsToSelector:@selector(doubleValue)] ? f[@"at"] : @0 };
}
- (NSArray<NSDictionary *> *)allFrames {
    NSMutableArray *out = [NSMutableArray arrayWithObject:[self frameDefForID:@"rays"]];
    NSDictionary *mf = self.mergedFrames;
    NSArray *keys = [mf.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        double ta = [CLDDict(mf[a])[@"at"] doubleValue], tb = [CLDDict(mf[b])[@"at"] doubleValue];
        if (ta != tb) return ta > tb ? NSOrderedAscending : NSOrderedDescending;
        return [b compare:a];
    }];
    for (NSString *fid in keys) {
        NSDictionary *d = [self frameDefForID:fid];
        if (d) [out addObject:d];
    }
    return out;
}
- (NSString *)createCustomFrameTitled:(NSString *)title style:(NSString *)style c1:(NSString *)c1 c2:(NSString *)c2 spin:(BOOL)spin {
    title = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!title.length || ![self canCreateCustom]) return nil;
    NSString *fid = [NSString stringWithFormat:@"f%lld", (long long)(NSDate.date.timeIntervalSince1970 * 1000)];
    NSMutableDictionary *m = [self.mergedFrames mutableCopy];
    m[fid] = @{
        @"title": [title substringToIndex:MIN(title.length, (NSUInteger)32)],
        @"style": style.length ? style : @"rays",
        @"c1": c1.length ? c1 : @"#7DD3FC",
        @"c2": c2.length ? c2 : @"#A78BFA",
        @"spin": @(spin),
        @"at": @((long long)NSDate.date.timeIntervalSince1970),
        @"by": [self currentUsername] ?: @"",
    };
    [self storeLocalFrames:m];
    CLDLog(@"registry: created custom frame %@ (%@)", fid, title);
    return fid;
}
- (BOOL)updateCustomFrame:(NSString *)fid title:(NSString *)title style:(NSString *)style c1:(NSString *)c1 c2:(NSString *)c2 spin:(BOOL)spin {
    title = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!fid.length || [fid isEqualToString:@"rays"] || !title.length || ![self canCreateCustom]) return NO;
    NSMutableDictionary *m = [self.mergedFrames mutableCopy];
    if (!m[fid]) return NO;
    NSMutableDictionary *f = [CLDDict(m[fid]) mutableCopy];
    f[@"title"] = [title substringToIndex:MIN(title.length, (NSUInteger)32)];
    f[@"style"] = style.length ? style : @"rays";
    f[@"c1"] = c1.length ? c1 : @"#7DD3FC";
    f[@"c2"] = c2.length ? c2 : @"#A78BFA";
    f[@"spin"] = @(spin);
    m[fid] = f;
    [self storeLocalFrames:m];
    return YES;
}
- (BOOL)deleteCustomFrame:(NSString *)fid {
    if (!fid.length || [fid isEqualToString:@"rays"] || ![self canCreateCustom]) return NO;
    NSMutableDictionary *m = [self.mergedFrames mutableCopy];
    if (!m[fid]) return NO;
    [m removeObjectForKey:fid];
    [self storeLocalFrames:m];
    // Strip deleted frame from any user who wore it or had it in their granted frames list
    NSMutableDictionary *users = [self.mergedMap mutableCopy];
    BOOL changed = NO;
    for (NSString *uid in [users.allKeys copy]) {
        NSDictionary *u = CLDDict(users[uid]);
        BOOL uChanged = NO;
        NSMutableDictionary *mu = [u mutableCopy];
        if ([u[@"frames"] isKindOfClass:NSArray.class] && [u[@"frames"] containsObject:fid]) {
            NSMutableArray *arr = [u[@"frames"] mutableCopy];
            [arr removeObject:fid];
            if (arr.count) mu[@"frames"] = arr; else [mu removeObjectForKey:@"frames"];
            uChanged = YES;
        }
        if ([u[@"frame"] isKindOfClass:NSString.class] && [u[@"frame"] isEqualToString:fid]) {
            NSArray *left = [mu[@"frames"] isKindOfClass:NSArray.class] ? mu[@"frames"] : nil;
            if (left.count) mu[@"frame"] = left.firstObject;
            else [mu removeObjectsForKeys:@[@"frame", @"frameAt", @"frameBy"]];
            uChanged = YES;
        }
        if (uChanged) {
            users[uid] = mu;
            changed = YES;
        }
    }
    if (changed) [self saveMap:users];
    return YES;
}

- (NSArray<NSString *> *)grantedFrameIDsForUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid.length) return @[];
    NSDictionary *e = [self entryForUID:uid handle:[self isOwnerUID:uid] ? CLDOwnerUsername : nil];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSArray *arr = [e[@"frames"] isKindOfClass:NSArray.class] ? e[@"frames"] : nil;
    for (id x in arr) {
        if ([x isKindOfClass:NSString.class] && [(NSString *)x length] && [self frameDefForID:x] && ![out containsObject:x]) {
            [out addObject:x];
        }
    }
    NSString *single = [e[@"frame"] isKindOfClass:NSString.class] ? e[@"frame"] : nil;
    if (single.length && [self frameDefForID:single] && ![out containsObject:single]) {
        [out insertObject:single atIndex:0];
    }
    if ([[self badgesForUID:uid] containsObject:@"supporter"] && ![out containsObject:@"rays"]) {
        [out addObject:@"rays"];
    }
    return out;
}

- (BOOL)canCreateOwnFrameForUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid.length) return NO;
    if ([self isOwnerUID:uid]) return YES;
    NSDictionary *e = [self entryForUID:uid handle:nil];
    return [e[@"canCustomFrame"] boolValue];
}

- (BOOL)setCanCreateOwnFrame:(BOOL)on forUID:(NSString *)uid name:(NSString *)name {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || ![self canCreateCustom]) return NO;
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:name nick:nil];
    if (on) e[@"canCustomFrame"] = @YES;
    else [e removeObjectForKey:@"canCustomFrame"];
    m[uid] = e;
    [self saveMap:m];
    CLDLog(@"registry: uid %@ canCustomFrame=%d", uid, on);
    return YES;
}

- (NSString *)scopedKey:(NSString *)base {
    NSString *uid = [self currentUID];
    if (!uid.length) return base;
    NSString *scoped = [NSString stringWithFormat:@"%@.%@", base, uid];
    NSString *migKey = [NSString stringWithFormat:@"%@.mig.%@", base, uid];
    if (![_db objectForKey:scoped] && ![_db boolForKey:migKey]) {
        id legacy = [_db objectForKey:base];
        if (legacy) [_db setObject:legacy forKey:scoped];
        [_db setBool:YES forKey:migKey];
    }
    return scoped;
}

- (NSDictionary *)ownFrameForUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid.length || ![self canCreateOwnFrameForUID:uid]) return nil;
    NSDictionary *raw = nil;
    BOOL isMe = [uid isEqualToString:[self currentUID]];
    // For the current user, local settings always win over cached server me.json so edits apply instantly.
    if (isMe) {
        id loc = [_db objectForKey:[self scopedKey:kOwnFrame]];
        if ([loc isKindOfClass:NSDictionary.class]) {
            if ([loc[@"_deleted"] boolValue]) return nil;
            raw = loc;
        }
    }
    if (!raw) {
        NSDictionary *me = CLDSocialMe(uid);
        raw = [me[@"ownFrame"] isKindOfClass:NSDictionary.class] ? me[@"ownFrame"] : nil;
    }
    if (!raw.count) return nil;
    NSString *title = [raw[@"title"] isKindOfClass:NSString.class] && [raw[@"title"] length] ? raw[@"title"] : CLDL(@"Своя рамка");
    NSString *style = [raw[@"style"] isKindOfClass:NSString.class] && [raw[@"style"] length] ? raw[@"style"] : @"rays";
    NSString *c1 = [raw[@"c1"] isKindOfClass:NSString.class] && [raw[@"c1"] length] ? raw[@"c1"] : @"#7DD3FC";
    NSString *c2 = [raw[@"c2"] isKindOfClass:NSString.class] && [raw[@"c2"] length] ? raw[@"c2"] : @"#A78BFA";
    return @{ @"id": @"_own", @"frame": @"_own", @"title": title, @"style": style, @"c1": c1, @"c2": c2,
              @"spin": @([raw[@"spin"] boolValue]), @"builtin": @NO, @"own": @YES };
}

static NSString *CLDFrameVisualSig(NSDictionary *f) {
    NSString *t = [f[@"title"] isKindOfClass:NSString.class]
        ? [[(NSString *)f[@"title"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString] : @"";
    NSString *s = [f[@"style"] isKindOfClass:NSString.class] ? [(NSString *)f[@"style"] lowercaseString] : @"rays";
    NSString *c1 = [f[@"c1"] isKindOfClass:NSString.class] ? [(NSString *)f[@"c1"] uppercaseString] : @"";
    NSString *c2 = [f[@"c2"] isKindOfClass:NSString.class] ? [(NSString *)f[@"c2"] uppercaseString] : @"";
    BOOL sp = [f[@"spin"] boolValue];
    return [NSString stringWithFormat:@"%@|%@|%@|%@|%d", t, s, c1, c2, sp ? 1 : 0];
}

- (NSArray<NSDictionary *> *)availableFramesForUID:(NSString *)uid {
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seenIDs = [NSMutableSet set];
    NSMutableDictionary<NSString *, NSNumber *> *sigToIdx = [NSMutableDictionary dictionary];
    NSString *activeID = [self frameIDForUID:uid];

    NSDictionary *own = [self ownFrameForUID:uid];
    if (own) {
        [out addObject:own];
        [seenIDs addObject:@"_own"];
    }
    for (NSString *fid in [self grantedFrameIDsForUID:uid]) {
        if (!fid.length || [seenIDs containsObject:fid]) continue;
        NSDictionary *def = [self frameDefForID:fid];
        if (!def) continue;
        NSString *sig = CLDFrameVisualSig(def);
        NSNumber *dupIdx = sigToIdx[sig];
        if (dupIdx != nil) {
            if ([activeID isEqualToString:fid]) {
                out[dupIdx.unsignedIntegerValue] = def;
                [seenIDs addObject:fid];
            }
            continue;
        }
        sigToIdx[sig] = @(out.count);
        [seenIDs addObject:fid];
        [out addObject:def];
    }
    return out;
}

- (void)setLocalFramePick:(NSString *)fid {
    NSString *v = fid.length ? fid : @"_none";
    [CLDSettings.shared setObject:v forKey:[self scopedKey:kFramePick]];
    [NSNotificationCenter.defaultCenter postNotificationName:CLDRegistryNamesChangedNotification object:self];
}

- (void)setLocalOwnFrame:(NSDictionary *)def {
    NSString *ownKey = [self scopedKey:kOwnFrame];
    NSString *pickKey = [self scopedKey:kFramePick];
    if (def.count) {
        [CLDSettings.shared setObject:def forKey:ownKey];
        [CLDSettings.shared setObject:@"_own" forKey:pickKey];
    } else {
        // Explicit tombstone prevents stale social.meCache ownFrame from resurrecting a deleted frame.
        [CLDSettings.shared setObject:@{@"_deleted": @YES} forKey:ownKey];
        if ([[_db objectForKey:pickKey] isEqualToString:@"_own"]) {
            [CLDSettings.shared setObject:nil forKey:pickKey];
        }
    }
    [NSNotificationCenter.defaultCenter postNotificationName:CLDRegistryNamesChangedNotification object:self];
}

- (NSString *)frameIDForUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid.length) return nil;
    NSArray<NSString *> *granted = [self grantedFrameIDsForUID:uid];
    NSDictionary *own = [self ownFrameForUID:uid];
    if (!granted.count && !own) return nil;
    NSString *pick = nil;
    BOOL isMe = [uid isEqualToString:[self currentUID]];
    // Current user's local selection always takes priority over stale server me.json cache.
    if (isMe) {
        id loc = [_db objectForKey:[self scopedKey:kFramePick]];
        if ([loc isKindOfClass:NSString.class] && [(NSString *)loc length]) pick = loc;
    }
    if (!pick.length) {
        NSDictionary *me = CLDSocialMe(uid);
        if ([me[@"framePick"] isKindOfClass:NSString.class]) pick = me[@"framePick"];
    }
    if ([pick isEqualToString:@"_none"]) return nil;
    if ([pick isEqualToString:@"_own"] && own) return @"_own";
    if (pick.length && [granted containsObject:pick]) return pick;
    if (granted.count) return granted.firstObject;
    return own ? @"_own" : nil;
}
- (BOOL)anyFrames {
    id locOwn = [_db objectForKey:[self scopedKey:kOwnFrame]];
    if ([locOwn isKindOfClass:NSDictionary.class] && ![locOwn[@"_deleted"] boolValue] && [(NSDictionary *)locOwn count]) return YES;
    id meAll = [CLDSettings.shared objectForKey:@"social.meCache"];
    if ([meAll isKindOfClass:NSDictionary.class]) {
        for (id e in [(NSDictionary *)meAll allValues]) {
            if ([e isKindOfClass:NSDictionary.class] && [e[@"ownFrame"] isKindOfClass:NSDictionary.class] && [(NSDictionary *)e[@"ownFrame"] count]) return YES;
        }
    }
    for (NSDictionary *m in @[self.sharedMap ?: @{}, self.localMap ?: @{}])
        for (id e in m.allValues) {
            if (![e isKindOfClass:NSDictionary.class]) continue;
            if ([e[@"frame"] isKindOfClass:NSString.class] && [e[@"frame"] length]) return YES;
            if ([e[@"frames"] isKindOfClass:NSArray.class] && [e[@"frames"] count]) return YES;
            if ([e[@"canCustomFrame"] boolValue]) return YES;
            id b = e[@"badges"];
            if ([b isKindOfClass:NSArray.class] && [b containsObject:@"supporter"]) return YES;
        }
    return NO;
}
- (NSDictionary *)frameInfoForUID:(NSString *)uid {
    NSDictionary *e = [self entryForUID:uid handle:nil];
    NSString *fid = [self frameIDForUID:uid];
    if (!fid) return nil;
    if ([fid isEqualToString:@"_own"]) {
        return [self ownFrameForUID:uid];
    }
    NSDictionary *def = [self frameDefForID:fid];
    NSMutableDictionary *o = [NSMutableDictionary dictionaryWithDictionary:def ?: @{ @"id": fid }];
    o[@"frame"] = fid;
    if ([e[@"frameAt"] respondsToSelector:@selector(doubleValue)]) o[@"at"] = e[@"frameAt"];
    if ([e[@"frameBy"] isKindOfClass:NSString.class]) o[@"by"] = e[@"frameBy"];
    return o;
}

- (NSArray<NSString *> *)badgesForUID:(NSString *)uid {
    NSDictionary *e = [self entryForUID:uid handle:[self isOwnerUID:uid] ? CLDOwnerUsername : nil];
    return [self validIDsIn:e uid:[CLDRegistry normalizeUID:uid]];
}

- (NSString *)nameForUID:(NSString *)uid {
    // 0.84 (owner: «после смены юзера бейджи остаются, и в админ-панели он тоже меняется»): grants are
    // by uid; the handle shown is the one the user's own MeowTok last published (me.json «name»).
    NSString *fresh = CLDSocialMe([CLDRegistry normalizeUID:uid])[@"name"];
    if ([fresh isKindOfClass:NSString.class] && fresh.length) return fresh;
    NSString *n = [self entryForUID:uid handle:nil][@"name"];
    return [n isKindOfClass:NSString.class] && n.length ? n : nil;
}

- (NSString *)nickForUID:(NSString *)uid {
    NSString *n = [self entryForUID:uid handle:nil][@"nick"];
    return [n isKindOfClass:NSString.class] && n.length ? n : nil;
}

// 0.84: a @handle → uid, from every handle known here (the server's fresh names first, then
// the badge list, then people seen in the app). nil when nobody with MeowTok uses it.
- (NSString *)uidForUsername:(NSString *)raw {
    NSString *want = [CLDRegistry normalizeUsername:raw];
    if (!want) return nil;
    id meAll = [CLDSettings.shared objectForKey:@"social.meCache"];
    if ([meAll isKindOfClass:NSDictionary.class])
        for (NSString *u in (NSDictionary *)meAll) {
            id e = ((NSDictionary *)meAll)[u];
            if ([e isKindOfClass:NSDictionary.class] && [[e[@"name"] description].lowercaseString isEqualToString:want]) return u;
        }
    NSDictionary *m = self.mergedMap;
    for (NSString *u in m) if ([[CLDDict(m[u])[@"name"] description].lowercaseString isEqualToString:want]) return u;
    NSDictionary *seen = self.lastViewed;
    if ([[seen[@"name"] description].lowercaseString isEqualToString:want]) return seen[@"uid"];
    return nil;
}

- (NSDate *)lastGrantForUID:(NSString *)uid {
    double t = 0;
    for (id g in CLDDict([self entryForUID:uid handle:nil][@"grants"]).allValues) t = MAX(t, [CLDDict(g)[@"at"] doubleValue]);
    return t > 0 ? [NSDate dateWithTimeIntervalSince1970:t] : nil;
}

- (NSString *)granterSummaryForUID:(NSString *)uid {
    CLDBadgeDef *last = nil;
    for (CLDBadgeDef *d in [self badgeDefsForUID:uid])
        if (d.grantedBy && (!last || [d.grantedAt compare:last.grantedAt ?: NSDate.distantPast] == NSOrderedDescending)) last = d;
    return last ? [CLDL(@"выдал @") stringByAppendingString:last.grantedBy] : nil;
}

- (NSArray<NSString *> *)allUIDs {
    NSDictionary *m = self.mergedMap;
    // Newest grant first, so the latest people are on the first page.
    return [m.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        double ta = 0, tb = 0;
        for (NSDictionary *g in CLDDict(CLDDict(m[a])[@"grants"]).allValues) ta = MAX(ta, [CLDDict(g)[@"at"] doubleValue]);
        for (NSDictionary *g in CLDDict(CLDDict(m[b])[@"grants"]).allValues) tb = MAX(tb, [CLDDict(g)[@"at"] doubleValue]);
        if (ta != tb) return ta > tb ? NSOrderedAscending : NSOrderedDescending;
        return [a compare:b];
    }];
}

// `m` is the whole edited list; only what differs from the server's is kept here (as
// unpublished edits), so the rest keeps following the server.
- (void)storeLocal:(NSDictionary *)m {
    NSDictionary *shared = self.sharedMap;
    NSMutableDictionary *local = [NSMutableDictionary dictionary];
    [m enumerateKeysAndObjectsUsingBlock:^(id uid, id e, __unused BOOL *stop) {
        if (![e isEqual:shared[uid]]) local[uid] = e;
    }];
    for (id uid in shared) if (!m[uid]) local[uid] = @{ kDeleted: @YES };
    // Through CLDSettings so badge views get CLDSettingsDidChangeNotification and redraw.
    [CLDSettings.shared setObject:local forKey:kUIDMap];
    _localGen++;
}

- (void)saveMap:(NSDictionary *)m {
    [self storeLocal:m];
    [self schedulePublish];
}

- (NSMutableDictionary *)editableEntry:(NSString *)uid in:(NSDictionary *)m name:(NSString *)name nick:(NSString *)nick {
    NSMutableDictionary *e = [CLDDict(m[uid]) mutableCopy];
    if (![e[@"grants"] isKindOfClass:NSDictionary.class]) {
        // First edit of a legacy entry: its badges were the owner's grants.
        NSMutableDictionary *g = [NSMutableDictionary dictionary];
        NSString *owner = [self ownerUID];
        for (id b in CLDDict(e)[@"badges"] ?: @[]) if ([b isKindOfClass:NSString.class] && owner)
            g[CLDMigrateID(b)] = @{ @"by": owner, @"byName": CLDOwnerUsername, @"at": @0 };
        e[@"grants"] = g;
    }
    NSMutableArray *ids = [NSMutableArray array];
    for (id b in [e[@"badges"] isKindOfClass:NSArray.class] ? e[@"badges"] : @[])
        if ([b isKindOfClass:NSString.class] && ![ids containsObject:CLDMigrateID(b)]) [ids addObject:CLDMigrateID(b)];
    e[@"badges"] = ids;
    [e removeObjectForKey:@"nicks"]; [e removeObjectForKey:@"nick2"];   // colours now come from badges
    NSString *n = [CLDRegistry normalizeUsername:name] ?: [self nameForUID:uid];
    if (n) e[@"name"] = n;
    if ([nick isKindOfClass:NSString.class] && nick.length) e[@"nick"] = nick;
    return e;
}

- (BOOL)setBadge:(NSString *)bid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name nick:(NSString *)nick {
    return [self setBadge:bid granted:on forUID:uid name:name nick:nick note:nil];
}

- (BOOL)setBadge:(NSString *)bid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name nick:(NSString *)nick note:(NSString *)note {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || !bid || ![self canGrant:bid]) { CLDLog(@"registry: grant of %@ refused", bid); return NO; }
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:name nick:nick];
    NSMutableArray *ids = e[@"badges"];
    NSMutableDictionary *grants = [CLDDict(e[@"grants"]) mutableCopy];
    if (on && ![ids containsObject:bid]) {
        [ids addObject:bid];
        NSMutableDictionary *g = [@{ @"by": [self currentUID] ?: @"", @"byName": [self currentUsername] ?: @"",
                                     @"at": @((long long)NSDate.date.timeIntervalSince1970) } mutableCopy];
        if (note.length) g[@"note"] = [note substringToIndex:MIN(note.length, (NSUInteger)60)];
        grants[bid] = g;
    } else if (!on) {
        [ids removeObject:bid];
        [grants removeObjectForKey:bid];
        if ([self isCustomID:bid]) { NSMutableDictionary *c = [CLDDict(e[@"custom"]) mutableCopy]; [c removeObjectForKey:bid]; e[@"custom"] = c; }
    }
    e[@"grants"] = grants;
    m[uid] = e;
    [self saveMap:m];
    CLDLog(@"registry: uid %@ %@ %@ by @%@", uid, on ? @"+" : @"-", bid, [self currentUsername]);
    return YES;
}

// 2.1.4 + 1.3.46: give / take avatar frames (multiple per user, synced via "frames" + legacy "frame").
- (BOOL)setFrame:(NSString *)frameID granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || !frameID.length || ![self canCreateCustom]) { CLDLog(@"registry: frame grant refused"); return NO; }
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:name nick:nil];
    NSMutableArray<NSString *> *arr = [NSMutableArray array];
    if ([e[@"frames"] isKindOfClass:NSArray.class]) {
        for (id x in e[@"frames"]) if ([x isKindOfClass:NSString.class] && [(NSString *)x length] && ![arr containsObject:x]) [arr addObject:x];
    }
    if ([e[@"frame"] isKindOfClass:NSString.class] && [e[@"frame"] length] && ![arr containsObject:e[@"frame"]]) {
        [arr insertObject:e[@"frame"] atIndex:0];
    }
    if (on) {
        [arr removeObject:frameID];
        [arr insertObject:frameID atIndex:0];
        e[@"frames"] = arr;
        e[@"frame"] = frameID;
        e[@"frameAt"] = @((long long)NSDate.date.timeIntervalSince1970);
        e[@"frameBy"] = [self currentUsername] ?: @"";
    } else {
        [arr removeObject:frameID];
        if (arr.count) {
            e[@"frames"] = arr;
            e[@"frame"] = arr.firstObject;
        } else {
            [e removeObjectsForKeys:@[@"frames", @"frame", @"frameAt", @"frameBy"]];
        }
    }
    m[uid] = e;
    [self saveMap:m];
    CLDLog(@"registry: uid %@ frame %@=%d (total %lu)", uid, frameID, on, (unsigned long)arr.count);
    return YES;
}

- (BOOL)setFrame:(NSString *)frameID forUID:(NSString *)uid name:(NSString *)name {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || ![self canCreateCustom]) { CLDLog(@"registry: frame change refused"); return NO; }
    if (frameID.length) return [self setFrame:frameID granted:YES forUID:uid name:name];
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:name nick:nil];
    [e removeObjectsForKeys:@[@"frames", @"frame", @"frameAt", @"frameBy"]];
    m[uid] = e;
    [self saveMap:m];
    CLDLog(@"registry: uid %@ cleared all frames", uid);
    return YES;
}

- (NSString *)createCustomBadgeTitled:(NSString *)title desc:(NSString *)desc forUID:(NSString *)uid
                                 name:(NSString *)name nick:(NSString *)nick {
    uid = [CLDRegistry normalizeUID:uid];
    title = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!uid || !title.length || ![self canCreateCustom]) return nil;
    NSString *cid = [NSString stringWithFormat:@"c%lld", (long long)(NSDate.date.timeIntervalSince1970 * 1000)];
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:name nick:nick];
    NSMutableDictionary *c = [CLDDict(e[@"custom"]) mutableCopy];
    c[cid] = @{ @"title": [title substringToIndex:MIN(title.length, 32)], @"desc": desc ?: @"" };
    e[@"custom"] = c;
    m[uid] = e;
    [self storeLocal:m];   // definition first, then the grant (which publishes)
    return [self setBadge:cid granted:YES forUID:uid name:name nick:nick] ? cid : nil;
}

// 0.84: the owner rewrites a custom badge (title / description) in the shared list.
- (BOOL)setCustomBadge:(NSString *)cid title:(NSString *)title desc:(NSString *)desc forUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || !cid || ![self canCreateCustom]) return NO;
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:nil nick:nil];
    NSMutableDictionary *c = [CLDDict(e[@"custom"]) mutableCopy];
    NSMutableDictionary *one = [CLDDict(c[cid]) mutableCopy];
    if (title) one[@"title"] = [title substringToIndex:MIN(title.length, (NSUInteger)32)];
    if (desc) one[@"desc"] = desc;
    c[cid] = one;
    e[@"custom"] = c;
    m[uid] = e;
    [self saveMap:m];
    return YES;
}

- (NSArray<CLDBadgeDef *> *)customDefsForUID:(NSString *)uid {
    NSMutableArray *out = [NSMutableArray array];
    for (CLDBadgeDef *d in [self badgeDefsForUID:uid]) if (d.custom) [out addObject:d];
    return out;
}

// Centre square, 96×96 px, PNG — small enough for KV and for every install to fetch.
static NSData *CLDBadgePNG(UIImage *img) {
    CGSize s = img.size;
    CGFloat side = MIN(s.width, s.height);
    if (side < 1) return nil;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
    f.scale = 1;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(96, 96) format:f];
    return [r PNGDataWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        CGFloat k = 96.0 / side;
        [img drawInRect:CGRectMake(-(s.width - side) / 2.0 * k, -(s.height - side) / 2.0 * k, s.width * k, s.height * k)];
    }];
}

- (void)setImage:(UIImage *)image forCustomBadge:(NSString *)cid uid:(NSString *)uid done:(void (^)(BOOL, NSString *))done {
    void (^finish)(BOOL, NSString *) = ^(BOOL ok, NSString *msg) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(ok, msg); });
    };
    uid = [CLDRegistry normalizeUID:uid];
    NSString *token = [self publishToken], *feed = [self serverURL];
    if (!uid || ![self isCustomID:cid] || ![self canCreateCustom]) { finish(NO, CLDL(@"только владелец, только кастомный бейдж")); return; }
    if (!token.length || ![feed hasSuffix:@"/badges.json"]) { finish(NO, @"нужны «Сервер значков» и «Токен сервера»"); return; }
    NSData *png = image ? CLDBadgePNG(image) : nil;
    if (!png) { finish(NO, CLDL(@"не удалось прочитать картинку")); return; }
    // Versioned name: a new picture is a new URL, so every cache picks it up.
    NSString *name = [NSString stringWithFormat:@"%@-%lld.png", cid, (long long)NSDate.date.timeIntervalSince1970];
    NSString *url = [[feed substringToIndex:feed.length - @"badges.json".length] stringByAppendingFormat:@"img/%@", name];
    NSURL *putURL = [NSURL URLWithString:url];
    if (!CLDIsSafeHTTPSURL(putURL)) { finish(NO, CLDL(@"укажи «Сервер значков»")); return; }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:putURL cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    r.HTTPMethod = @"PUT";
    r.HTTPBody = png;
    [r setValue:@"image/png" forHTTPHeaderField:@"Content-Type"];
    [r setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    __weak typeof(self) ws = self;
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        if (code != 200) { finish(NO, code == 401 ? CLDL(@"токен не подходит") : [NSString stringWithFormat:CLDL(@"сервер ответил %ld"), (long)code]); return; }
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDRegistry *s = ws;
            if (!s) return;
            NSMutableDictionary *m = [s.mergedMap mutableCopy];
            NSMutableDictionary *e = [CLDDict(m[uid]) mutableCopy];
            NSMutableDictionary *c = [CLDDict(e[@"custom"]) mutableCopy];
            NSMutableDictionary *def = [CLDDict(c[cid]) mutableCopy];
            if (!def.count) { finish(NO, CLDL(@"бейдж не найден")); return; }
            def[@"img"] = url;
            c[cid] = def; e[@"custom"] = c; m[uid] = e;
            [s saveMap:m];
            finish(YES, CLDL(@"картинка сохранена"));
        });
    }] resume];
}

- (void)removeUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || ![self isOwnerCurrent]) return;
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    [m removeObjectForKey:uid];
    [self saveMap:m];
}

- (NSString *)exportJSON {
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSString *o = [self ownerUID];
    if (o && !m[o]) m[o] = @{ @"badges": @[@"owner"], @"name": CLDOwnerUsername,
                               @"grants": @{ @"owner": @{ @"by": o, @"byName": CLDOwnerUsername, @"at": @0 } } };
    if (o) m[@"_owner"] = o;
    NSDictionary *frames = self.mergedFrames;
    if (frames.count) m[@"_frames"] = frames;
    NSData *d = [NSJSONSerialization dataWithJSONObject:m options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
    return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : @"{}";
}

- (NSString *)serverURL {
    id o = [_db objectForKey:kServerURL];
    // 0.91: an override saved for the old Cloudflare address follows the move to the own server.
    if ([o isKindOfClass:NSString.class] && [(NSString *)o containsString:@".workers.dev"]) return CLDBadgesFeedURL;
    return [o isKindOfClass:NSString.class] && [(NSString *)o length] ? o : CLDBadgesFeedURL;
}

static NSString *sBadgesETag;

- (void)setServerURL:(NSString *)url {
    NSString *t = [url stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSURL *nextURL = t.length ? [NSURL URLWithString:t] : nil;
    if (t.length && !CLDIsSafeHTTPSURL(nextURL)) return;   // strict HTTPS + public host only
    NSURL *prevURL = [NSURL URLWithString:[self serverURL]];
    NSString *nextHost = (nextURL ?: [NSURL URLWithString:CLDBadgesFeedURL]).host.lowercaseString;
    if (prevURL.host.length && nextHost.length && ![prevURL.host.lowercaseString isEqualToString:nextHost]) {
        // Never silently forward an existing admin Bearer token to a different server host.
        [self setPublishToken:nil];
    }
    @synchronized (self) { sBadgesETag = nil; }
    [CLDSettings.shared setObject:(t.length ? t : nil) forKey:kServerURL];
    [self refreshShared];
}

- (void)refreshShared {
    NSString *su = [self serverURL];
    NSURL *url = su.length ? [NSURL URLWithString:su] : nil;
    if (!CLDIsSafeHTTPSURL(url)) return;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                   timeoutInterval:15];
    @synchronized (self) {
        if (sBadgesETag.length) [req setValue:sBadgesETag forHTTPHeaderField:@"If-None-Match"];
    }
    NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSHTTPURLResponse *http = [resp isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)resp : nil;
        NSInteger code = http.statusCode;
        if (code == 304) return;   // unchanged: 0 bytes downloaded
        if (data.length > 4 * 1024 * 1024) { CLDLog(@"registry: shared list exceeded size cap"); return; }
        if (data && code == 200) {
            NSString *etag = http.allHeaderFields[@"ETag"] ?: http.allHeaderFields[@"etag"];
            @synchronized (self) {
                if ([etag isKindOfClass:NSString.class] && etag.length) sBadgesETag = etag;
                if ([data isEqualToData:self->_lastFeed]) return;   // nothing new granted
                self->_lastFeed = data;
            }
        }
        id json = (data && code == 200) ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![json isKindOfClass:NSDictionary.class]) { CLDLog(@"registry: shared list not loaded (%ld %@)", (long)code, err); return; }
        NSMutableDictionary *clean = [NSMutableDictionary dictionary];
        [(NSDictionary *)json enumerateKeysAndObjectsUsingBlock:^(id k, id v, __unused BOOL *stop) {
            if (![k isKindOfClass:NSString.class] || [k hasPrefix:@"_"]) return;
            NSString *uid = [CLDRegistry normalizeUID:k];   // non-uid keys (old username format) are ignored
            if (uid && [v isKindOfClass:NSDictionary.class]) clean[uid] = v;
        }];
        NSString *owner = [CLDRegistry normalizeUID:((NSDictionary *)json)[@"_owner"]];
        NSDictionary *rawFrames = [((NSDictionary *)json)[@"_frames"] isKindOfClass:NSDictionary.class] ? ((NSDictionary *)json)[@"_frames"] : @{};
        dispatch_async(dispatch_get_main_queue(), ^{
            if (owner) [self->_db setObject:owner forKey:kSharedOwner];
            [CLDSettings.shared setObject:rawFrames forKey:kSharedFrames];
            [CLDSettings.shared setObject:clean forKey:kSharedMap];
            [self indexNamesFrom:clean];
            CLDLog(@"registry: shared list %lu users, %lu custom frames", (unsigned long)clean.count, (unsigned long)rawFrames.count);
        });
    }];
    task.priority = NSURLSessionTaskPriorityLow;
    [task resume];
}

- (void)noteViewedUser:(id)user {
    [self learnUser:user];
    NSString *uid = [self uidFromUser:user];
    if (!uid || [uid isEqualToString:[self currentUID]]) return;
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObject:uid forKey:@"uid"];
    NSString *name = [self usernameFromUser:user];
    if (name) d[@"name"] = name;
    id nick = CLDKVC(user, @"nickname");
    if ([nick isKindOfClass:NSString.class]) d[@"nick"] = nick;
    _lastViewed = d;
}

#pragma mark - display names

static NSString *CLDNameKey(NSString *s) {
    s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return s.length >= 3 ? s : nil;   // very short names would match unrelated labels
}

- (BOOL)mayBeStyledUID:(NSString *)uid {
    NSSet *s;
    @synchronized (self) { s = _styledUIDs; }
    return uid && ([s containsObject:uid] || CLDSocialKnows(uid) || CLDPeerHas(uid));
}

// 0.98: visible names are checked again whenever the index learns someone (owner: «бейджи показываются когда
// сами захотят» — a name drawn before its account was known stayed plain until TikTok happened to redraw it).
NSString * const CLDRegistryNamesChangedNotification = @"CLDRegistryNamesChanged";
static void CLDAnnounceNames(void) {
    static BOOL queued;
    if (queued) return;
    queued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        queued = NO;
        [NSNotificationCenter.defaultCenter postNotificationName:CLDRegistryNamesChangedNotification object:nil];
    });
}

// nick → uid and, 0.98, "@handle" → uid for every entry of `map` (the list's "name" field is the handle: lists
// such as reposts show only the @handle, and 0.94 learned it only from a user model met somewhere else first).
- (BOOL)addNamesFrom:(NSDictionary *)map {
    BOOL changed = NO;
    NSDictionary *snapshot = nil;
    os_unfair_lock_lock(&_namesLock);
    for (NSString *uid in map) {
        NSDictionary *e = CLDDict(map[uid]);
        NSString *k = CLDNameKey([e[@"nick"] isKindOfClass:NSString.class] ? e[@"nick"] : nil);
        if (k && ![_names[k] isEqualToString:uid]) { _names[k] = uid; changed = YES; }
        NSString *h = [e[@"name"] isKindOfClass:NSString.class] && [e[@"name"] length] ? e[@"name"] : nil;
        NSString *hk = h ? CLDNameKey([@"@" stringByAppendingString:h]) : nil;
        if (hk && ![_names[hk] isEqualToString:uid]) { _names[hk] = uid; changed = YES; }
    }
    if (_names.count > 4000) {
        NSArray *keys = _names.allKeys;
        for (NSUInteger i = 0; i + 3000 < keys.count; i++) [_names removeObjectForKey:keys[i]];
        changed = YES;
    }
    if (changed) snapshot = [_names copy];
    os_unfair_lock_unlock(&_namesLock);
    if (snapshot) { [_db setObject:snapshot forKey:kNames]; CLDAnnounceNames(); }
    return changed;
}

- (void)indexNamesFrom:(NSDictionary *)map {
    @synchronized (self) { _styledUIDs = [NSSet setWithArray:map.allKeys]; }
    [self addNamesFrom:map];
    CLDAnnounceNames();   // the list itself changed: styles of names already known may have too
}

// me.json (nick colours / frames without badges): only names, the styled set is the badge list's.
- (void)indexHandlesFrom:(NSDictionary *)map {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self indexHandlesFrom:map]; }); return; }
    [self addNamesFrom:map];
}

void CLDAvatarLearnUser(id user, NSString *uid);   // CLDAvatarHook.x (0.105): avatar files → this user, for frames
- (void)learnUser:(id)user {
    if (!user || !NSThread.isMainThread) return;
    NSString *uid = [self uidFromUser:user];
    CLDAvatarLearnUser(user, uid);
    NSString *k = CLDNameKey([CLDKVC(user, @"nickname") isKindOfClass:NSString.class] ? CLDKVC(user, @"nickname") : nil);
    // 0.94 (owner: «в репостах не видно цвета ника и бейджей»): lists such as reposts show the @handle, not
    // the nickname — the handle is remembered too.
    id h = CLDKVC(user, @"uniqueID") ?: CLDKVC(user, @"uniqueId");
    NSString *hk = CLDNameKey([h isKindOfClass:NSString.class] ? [@"@" stringByAppendingString:h] : nil);
    BOOL styled = uid && ([self badgesForUID:uid].count || CLDPeerHas(uid));
    if (!styled) return;
    NSDictionary *snapshot = nil;
    os_unfair_lock_lock(&_namesLock);
    BOOL dirty = NO;
    if (hk && ![_names[hk] isEqualToString:uid]) {
        [_names removeObjectsForKeys:[[_names allKeysForObject:uid] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF BEGINSWITH '@'"]]];
        _names[hk] = uid;
        dirty = YES;
    }
    if (k && ![_names[k] isEqualToString:uid]) {
        [_names removeObjectsForKeys:[[_names allKeysForObject:uid] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"NOT (SELF BEGINSWITH '@')"]]];
        _names[k] = uid;
        dirty = YES;
    }
    if (dirty) snapshot = [_names copy];
    os_unfair_lock_unlock(&_namesLock);
    if (snapshot) { [_db setObject:snapshot forKey:kNames]; CLDAnnounceNames(); }
}

- (NSString *)uidForDisplayName:(NSString *)text {
    NSString *k = CLDNameKey(text);
    if (!k) return nil;
    os_unfair_lock_lock(&_namesLock);
    NSString *uid = _names[k];
    if (!uid && ![k hasPrefix:@"@"] && k.length <= 24 && [k rangeOfString:@" "].location == NSNotFound) {
        uid = _names[[@"@" stringByAppendingString:k]];   // a handle shown without its «@»
    }
    os_unfair_lock_unlock(&_namesLock);
    if (uid) return uid;
    // The logged-in account is always known, styled or not yet learned (re-read every 10 s:
    // this runs for every label text set, so it must stay cheap).
    static NSString *myNick, *myUID;
    static CFAbsoluteTime at;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - at > 10) {
        at = now;
        id me = [self currentUserModel];
        id n = CLDKVC(me, @"nickname");
        myNick = CLDNameKey([n isKindOfClass:NSString.class] ? n : nil);
        myUID = [self uidFromUser:me];
    }
    return myNick && [myNick isEqualToString:k] ? myUID : nil;
}

#pragma mark - auto-publish

- (NSString *)publishToken {
    NSString *t = CLDSecretMigrateFromDefaults(@"badges.adminToken", _db, kToken);
    if (!t.length) t = CLDSecretMigrateFromDefaults(@"badges.adminToken", _db, @"badges.ghToken");
    return t;
}

- (BOOL)hasPublishToken { return [self publishToken].length > 0; }

- (void)setPublishToken:(NSString *)token {
    NSString *t = [token stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (t.length) {
        if (CLDSecretSet(@"badges.adminToken", t)) {
            [_db removeObjectForKey:kToken];
            [_db removeObjectForKey:@"badges.ghToken"];
        }
    } else {
        CLDSecretDelete(@"badges.adminToken");
        [_db removeObjectForKey:kToken];
        [_db removeObjectForKey:@"badges.ghToken"];
    }
    _publishStatus = t.length ? CLDL(@"токен сохранён") : nil;
    if (t.length) [self publishNow];
}

- (NSString *)publishStatus { return _publishStatus; }

// Grants usually come in bursts; publish once, shortly after the last one.
- (void)schedulePublish {
    if (![self hasPublishToken] || _publishQueued) return;
    _publishQueued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_publishQueued = NO;
        [self publishNow];
    });
}

- (void)publishNow {
    [self publishNowWithCompletion:nil];
}

- (void)publishNowWithCompletion:(void (^)(BOOL ok, NSString *status))done {
    [self publishNowAllowRetry:YES completion:done];
}

- (void)publishNowAllowRetry:(BOOL)allowRetry completion:(void (^)(BOOL ok, NSString *status))done {
    NSString *token = [self publishToken];
    NSString *su = [self serverURL];
    NSURL *api = su.length ? [NSURL URLWithString:su] : nil;
    if (!token.length) { if (done) done(NO, CLDL(@"нет токена")); return; }
    if (!CLDIsSafeHTTPSURL(api)) { _publishStatus = CLDL(@"укажи «Сервер значков»"); if (done) done(NO, _publishStatus); return; }
    _publishStatus = CLDL(@"публикуется…");
    NSUInteger gen = _localGen;
    NSDictionary *sent = self.mergedMap;
    NSDictionary *sentFrames = self.mergedFrames;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:api cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    r.HTTPMethod = @"PUT";
    r.HTTPBody = [[self exportJSON] dataUsingEncoding:NSUTF8StringEncoding];
    [r setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    @synchronized (self) {
        if (sBadgesETag.length) [r setValue:sBadgesETag forHTTPHeaderField:@"If-Match"];
    }
    __weak typeof(self) ws = self;
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSString *newETag = ([j isKindOfClass:NSDictionary.class] && [j[@"etag"] isKindOfClass:NSString.class]) ? j[@"etag"] : nil;
        if (code == 412 && allowRetry) {
            // Concurrent update on server: fetch latest badges.json, re-merge local diffs, and retry once.
            CLDLog(@"registry: publish got 412 conflict — refreshing and retrying");
            NSMutableURLRequest *getReq = [NSMutableURLRequest requestWithURL:api cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
            [[NSURLSession.sharedSession dataTaskWithRequest:getReq completionHandler:^(NSData *gd, NSURLResponse *gr, __unused NSError *ge) {
                NSHTTPURLResponse *gh = [gr isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)gr : nil;
                id gj = (gd && gh.statusCode == 200) ? [NSJSONSerialization JSONObjectWithData:gd options:0 error:nil] : nil;
                NSString *freshETag = gh.allHeaderFields[@"ETag"] ?: gh.allHeaderFields[@"etag"] ?: newETag;
                dispatch_async(dispatch_get_main_queue(), ^{
                    CLDRegistry *s = ws;
                    if (!s) return;
                    @synchronized (s) {
                        if ([freshETag isKindOfClass:NSString.class] && freshETag.length) sBadgesETag = freshETag;
                        s->_lastFeed = nil;
                    }
                    if ([gj isKindOfClass:NSDictionary.class]) {
                        NSMutableDictionary *clean = [NSMutableDictionary dictionary];
                        [(NSDictionary *)gj enumerateKeysAndObjectsUsingBlock:^(id k, id v, __unused BOOL *stop) {
                            if (![k isKindOfClass:NSString.class] || [k hasPrefix:@"_"]) return;
                            NSString *u = [CLDRegistry normalizeUID:k];
                            if (u && [v isKindOfClass:NSDictionary.class]) clean[u] = v;
                        }];
                        NSDictionary *rawFrames = [((NSDictionary *)gj)[@"_frames"] isKindOfClass:NSDictionary.class] ? ((NSDictionary *)gj)[@"_frames"] : @{};
                        [CLDSettings.shared setQuietObject:rawFrames forKey:kSharedFrames];
                        [CLDSettings.shared setQuietObject:clean forKey:kSharedMap];
                    }
                    [s publishNowAllowRetry:NO completion:done];
                });
            }] resume];
            return;
        }
        NSString *status = code == 200 ? CLDL(@"опубликовано")
            : code == 401 ? CLDL(@"ошибка: токен не подходит")
            : code == 403 ? CLDL(@"ошибка: нужен токен владельца")
            : [NSString stringWithFormat:CLDL(@"ошибка %ld"), (long)code];
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDRegistry *s = ws;
            if (!s) return;
            s->_publishStatus = status;
            CLDLog(@"registry: publish %@", status);
            if (code == 200 && newETag.length) {
                @synchronized (s) { sBadgesETag = newETag; }
            }
            // On the server now: it is the shared list, and nothing is left unpublished
            // (unless edited again meanwhile — that goes out with the next publish).
            if (code == 200 && s->_localGen == gen) {
                [CLDSettings.shared setObject:sent forKey:kSharedMap];
                [CLDSettings.shared setObject:sentFrames forKey:kSharedFrames];
                [s->_db removeObjectForKey:kUIDMap];
                [s->_db removeObjectForKey:kLocalFrames];
                @synchronized (s) { s->_lastFeed = nil; }
            }
            [NSNotificationCenter.defaultCenter postNotificationName:CLDSettingsDidChangeNotification object:nil];
            if (done) done(code == 200, status);
        });
    }] resume];
}

#pragma mark - own display choice

- (BOOL)isBadgeHidden:(NSString *)bid {
    NSArray *h = [_db arrayForKey:[self scopedKey:kHidden]];
    return bid && [h containsObject:bid];
}

- (void)setBadge:(NSString *)bid hidden:(BOOL)hidden {
    if (!bid) return;
    NSString *key = [self scopedKey:kHidden];
    NSMutableArray *h = [[_db arrayForKey:key] ?: @[] mutableCopy];
    [h removeObject:bid];
    if (hidden) [h addObject:bid];
    [CLDSettings.shared setObject:h forKey:key];
}

- (NSString *)pickedGradient {
    id n = [_db objectForKey:[self scopedKey:kGradPick]];
    return [n isKindOfClass:NSString.class] && [(NSString *)n length] ? n : nil;
}

- (void)setPickedGradient:(NSString *)bid {
    double now = NSDate.date.timeIntervalSince1970;
    NSString *me = [self currentUID];
    if (me.length) {
        for (CLDBadgeDef *d in [self badgeDefsForUID:me]) {
            double gt = d.grantedAt.timeIntervalSince1970;
            if (gt + 1.0 > now) now = gt + 1.0;
        }
        [CLDSettings.shared setQuietObject:@(!bid.length) forKey:[@"social.gpCleared." stringByAppendingString:me]];
    }
    [_db setObject:@(now) forKey:[self scopedKey:kGradPickAt]];
    [CLDSettings.shared setObject:bid ?: @"" forKey:[self scopedKey:kGradPick]];
}

- (BOOL)nickGradientOn {
    NSString *key = [self scopedKey:kGradOn];
    return [_db objectForKey:key] ? [_db boolForKey:key] : YES;
}
- (void)setNickGradientOn:(BOOL)on { [CLDSettings.shared setBool:on forKey:[self scopedKey:kGradOn]]; }

#pragma mark - styles

- (CLDUserStyle *)styleForUser:(id)user {
    NSString *uid = [self uidFromUser:user];
    CLDUserStyle *s = [self styleForUID:uid handle:[self usernameFromUser:user]];
    if (s) [self learnUser:user];
    return s;
}

- (CLDUserStyle *)styleForUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    // The logged-in owner is recognised by handle even before his uid was stored.
    NSString *handle = (uid && [uid isEqualToString:[self currentUID]]) ? [self currentUsername] : nil;
    return [self styleForUID:uid handle:handle];
}

- (CLDUserStyle *)styleForUID:(NSString *)uid handle:(NSString *)handle {
    uid = [CLDRegistry normalizeUID:uid];
    NSDictionary *e = [self entryForUID:uid handle:handle];
    NSDictionary *me = CLDSocialMe(uid), *rec = CLDSocialRec(uid);
    NSArray<CLDBadgeDef *> *peer = CLDPeerDefs(uid);   // 0.98: another mod's badges, after MeowTok's
    NSArray<NSNumber *> *mgGrad = CLDPeerGradient(uid);  // 2.1.7: the reference's nick colours
    if (!e && !me && !rec && !peer.count && !mgGrad.count) return nil;
    NSMutableArray<CLDBadgeDef *> *all = [NSMutableArray array];
    for (NSString *bid in e ? [self validIDsIn:e uid:uid] : @[]) [all addObject:[self defFor:bid entry:e]];
    // 0.45: the holder's own words for their custom badge (server-checked to be theirs).
    NSDictionary *own = [me[@"custom"] isKindOfClass:NSDictionary.class] ? me[@"custom"] : nil;
    for (CLDBadgeDef *d in all) {
        NSDictionary *c = d.custom ? own[d.bid] : nil;
        if (![c isKindOfClass:NSDictionary.class]) continue;
        if ([c[@"title"] length]) d.title = c[@"title"];
        if ([c[@"desc"] isKindOfClass:NSString.class]) d.desc = c[@"desc"];
        NSString *img = CLDSocialImageURL(c[@"img"]);
        if (img) d.imageURL = img;
        // 2.1.4: the holder's own two-colour gradient.
        NSArray *g = [c[@"grad"] isKindOfClass:NSArray.class] ? c[@"grad"] : nil;
        if (g.count == 2 && [g[0] isKindOfClass:NSString.class] && [g[1] isKindOfClass:NSString.class] && [g[0] length] == 7 && [g[1] length] == 7) {
            d.c1 = (uint32_t)strtoul([g[0] UTF8String] + 1, NULL, 16);
            d.c2 = (uint32_t)strtoul([g[1] UTF8String] + 1, NULL, 16);
        }
    }
    // 2.1.29: the creator badge in the two colours its holder chose (server-checked to be theirs)
    NSArray *og = [me[@"ownerGrad"] isKindOfClass:NSArray.class] ? me[@"ownerGrad"] : nil;
    if (og.count == 2 && [og[0] isKindOfClass:NSString.class] && [og[1] isKindOfClass:NSString.class] && [og[0] length] == 7 && [og[1] length] == 7)
        for (CLDBadgeDef *d in all) if ([d.bid isEqualToString:@"owner"] && !d.external) {
            d.c1 = (uint32_t)strtoul([og[0] UTF8String] + 1, NULL, 16);
            d.c2 = (uint32_t)strtoul([og[1] UTF8String] + 1, NULL, 16);
        }
    // 0.45: the order the user chose for their badges.
    NSArray *order = [me[@"order"] isKindOfClass:NSArray.class] ? me[@"order"] : nil;
    if (order.count) {
        [all sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(CLDBadgeDef *a, CLDBadgeDef *b) {
            NSUInteger ia = [order indexOfObject:a.bid], ib = [order indexOfObject:b.bid];
            return ia == ib ? NSOrderedSame : ia < ib ? NSOrderedAscending : NSOrderedDescending;
        }];
    }
    [all addObjectsFromArray:peer];
    NSString *colorHex = [me[@"color"] isKindOfClass:NSString.class] ? me[@"color"] : nil;
    if (!all.count && !colorHex && !rec && !mgGrad.count) return nil;

    BOOL mine = uid && [uid isEqualToString:[self currentUID]];
    CLDUserStyle *s = [CLDUserStyle new];
    s.uid = uid;
    NSMutableArray *shown = [NSMutableArray array], *ids = [NSMutableArray array];
    BOOL strict = [order containsObject:@"_v"];   // 0.73: the owner of the badges chose exactly these
    for (CLDBadgeDef *d in all) {
        if (mine && [self isBadgeHidden:d.bid]) continue;
        if (!mine && strict && !d.external && ![order containsObject:d.bid]) continue;
        [shown addObject:d]; [ids addObject:d.bid];
    }
    s.badges = shown;
    s.badgeIDs = ids;

    // Gradient: the badge granted most recently, unless this user picked another one
    // after that grant (a new badge's gradient takes over by default).
    CLDBadgeDef *newest = nil;
    for (CLDBadgeDef *d in all)
        if (!d.external && (!newest || [d.grantedAt ?: NSDate.distantPast compare:newest.grantedAt ?: NSDate.distantPast] != NSOrderedAscending)) newest = d;
    CLDBadgeDef *grad = newest;
    if (mine) {
        if (![self nickGradientOn]) grad = nil;
        else {
            NSString *pick = [self pickedGradient];
            double pickAt = [_db doubleForKey:[self scopedKey:kGradPickAt]];
            for (CLDBadgeDef *d in all) {
                if (!d.external && [d.bid isEqualToString:pick]) {
                    // Explicit user pick always wins unless a DIFFERENT badge was granted strictly later (>30s after pick)
                    double newestAt = newest.grantedAt.timeIntervalSince1970;
                    if (pickAt <= 0 || newest == d || newestAt <= pickAt + 30.0) {
                        grad = d;
                    }
                    break;
                }
            }
        }
    } else if ([me[@"gp"] isKindOfClass:NSString.class] && [(NSString *)me[@"gp"] length]) {
        NSString *remotePick = me[@"gp"];
        for (CLDBadgeDef *d in all) {
            if (!d.external && [d.bid isEqualToString:remotePick]) { grad = d; break; }
        }
    }
    // A plain colour anyone may set for themselves (0.45); a badge gradient wins unless its owner
    // turned the gradient off ("grad": false).
    BOOL gradOff = mine ? ![self nickGradientOn] : [me[@"grad"] isKindOfClass:NSNumber.class] && ![me[@"grad"] boolValue];
    if (gradOff) grad = nil;
    if (grad) { s.hasNickColor = YES; s.nickHex = grad.c1; s.nickHex2 = grad.c2; s.nickGradient = grad.c1 != grad.c2; }
    if (colorHex.length == 7 && !grad) {
        unsigned hex = 0;
        [[NSScanner scannerWithString:[colorHex substringFromIndex:1]] scanHexInt:&hex];
        s.hasNickColor = YES; s.nickHex = hex; s.nickHex2 = hex; s.nickGradient = NO;
    }
    // 2.1.7: no colour of their own in MeowTok → the reference's (one stop: a plain colour; two: our «paint»; more: all stops).
    if (!s.hasNickColor && mgGrad.count && !(mine && ![self nickGradientOn] && mgGrad.count > 1)) {
        uint32_t first = mgGrad.firstObject.unsignedIntValue, last = mgGrad.lastObject.unsignedIntValue;
        s.hasNickColor = YES;
        s.nickHex = first;
        s.nickHex2 = mgGrad.count > 1 ? last : first;
        s.nickGradient = mgGrad.count > 1;
        s.nickStops = mgGrad.count > 2 ? mgGrad : nil;
    }
    // «Рекомендуемый» is a plate in the profile since 0.48 (CLDRecPlaque.x), not a badge.
    return s;
}

@end
