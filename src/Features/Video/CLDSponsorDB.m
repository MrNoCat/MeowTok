// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// TikTokBlock local SQLite database (non-blocking serial queue, deduplicated skip events).
#import "CLDSponsorDB.h"
#import "CLDLogger.h"
#import <sqlite3.h>
#import <os/lock.h>
#import <string.h>
#import <time.h>

@implementation CLDSponsorSegment
- (id)copyWithZone:(NSZone *)zone {
    CLDSponsorSegment *c = [CLDSponsorSegment new];
    c.segmentID = self.segmentID;
    c.videoID = self.videoID;
    c.start = self.start;
    c.end = self.end;
    c.category = self.category;
    c.categories = self.categories;
    c.source = self.source;
    c.language = self.language;
    c.confidence = self.confidence;
    c.verified = self.verified;
    return c;
}
@end

@implementation CLDSponsorStats
@end

@implementation CLDSponsorDB {
    sqlite3 *_db;
    dispatch_queue_t _q;
    os_unfair_lock _cacheLock;
    CLDSponsorStats *_cachedStats;
    NSString *_cachedDay;
    NSInteger _cachedSegCount;
    BOOL _hasSegCount;
    uint64_t _segGen;
    uint64_t _statsGen;
}

+ (instancetype)shared {
    static CLDSponsorDB *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [CLDSponsorDB new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _cacheLock = OS_UNFAIR_LOCK_INIT;
        _q = dispatch_queue_create("com.meowtok.tiktokblock.db", DISPATCH_QUEUE_SERIAL);
        dispatch_async(_q, ^{
            [self openDB];
            [self reloadCacheOnQueue];
        });
    }
    return self;
}

- (BOOL)checkIntegrityAndMigrate {
    if (!_db) return NO;
    BOOL healthy = NO;
    sqlite3_stmt *qst = NULL;
    if (sqlite3_prepare_v2(_db, "PRAGMA quick_check(1);", -1, &qst, NULL) == SQLITE_OK) {
        if (sqlite3_step(qst) == SQLITE_ROW) {
            const unsigned char *res = sqlite3_column_text(qst, 0);
            healthy = (res && strcmp((const char *)res, "ok") == 0);
        }
        sqlite3_finalize(qst);
    }
    return healthy;
}

- (void)openDB {
    if (_db) return;
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject ?: NSTemporaryDirectory();
    NSString *dir = [docs stringByAppendingPathComponent:@"meowtok"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES
                                             attributes:@{ NSFileProtectionKey: NSFileProtectionCompleteUntilFirstUserAuthentication }
                                                  error:nil];
    NSString *path = [dir stringByAppendingPathComponent:@"tiktokblock.sqlite"];
    int flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX | SQLITE_OPEN_FILEPROTECTION_COMPLETEUNTILFIRSTUSERAUTHENTICATION;
    if (sqlite3_open_v2(path.UTF8String, &_db, flags, NULL) != SQLITE_OK) {
        CLDLog(@"tiktokblock db: open failed");
        if (_db) { sqlite3_close(_db); _db = NULL; }
        return;
    }
    sqlite3_busy_timeout(_db, 3000);
    if (![self checkIntegrityAndMigrate]) {
        CLDLog(@"tiktokblock db: corruption detected, recreating database");
        sqlite3_close(_db);
        _db = NULL;
        for (NSString *suf in @[@"", @"-wal", @"-shm"]) {
            [NSFileManager.defaultManager removeItemAtPath:[path stringByAppendingString:suf] error:nil];
        }
        if (sqlite3_open_v2(path.UTF8String, &_db, flags, NULL) != SQLITE_OK) {
            if (_db) { sqlite3_close(_db); _db = NULL; }
            return;
        }
        sqlite3_busy_timeout(_db, 3000);
    }
    // Exclude viewing-history cache DB from iCloud/iTunes backups.
    [[NSURL fileURLWithPath:path] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    const char *schema =
        "PRAGMA journal_mode=WAL;"
        "CREATE TABLE IF NOT EXISTS segments ("
        "  video_id TEXT NOT NULL,"
        "  start_sec REAL NOT NULL,"
        "  end_sec REAL NOT NULL,"
        "  category TEXT NOT NULL,"
        "  source TEXT NOT NULL,"
        "  language TEXT NOT NULL,"
        "  confidence REAL NOT NULL,"
        "  verified INTEGER NOT NULL DEFAULT 0,"
        "  created_at REAL NOT NULL,"
        "  segment_id TEXT DEFAULT ''"
        ");"
        "CREATE INDEX IF NOT EXISTS idx_segments_vid ON segments(video_id);"
        "CREATE TABLE IF NOT EXISTS skip_events ("
        "  id INTEGER PRIMARY KEY AUTOINCREMENT,"
        "  video_id TEXT NOT NULL,"
        "  seg_key TEXT NOT NULL UNIQUE,"
        "  category TEXT NOT NULL,"
        "  saved_sec REAL NOT NULL,"
        "  is_manual INTEGER NOT NULL DEFAULT 0,"
        "  day_key TEXT NOT NULL,"
        "  created_at REAL NOT NULL"
        ");"
        "CREATE INDEX IF NOT EXISTS idx_skip_events_day ON skip_events(day_key);";
    if (sqlite3_exec(_db, schema, NULL, NULL, NULL) != SQLITE_OK) {
        CLDLog(@"tiktokblock db: schema init error");
    }
    // Schema migration v2 (MeowTok 1.3.0): add segment_id column & purge legacy <3.5s / old subtitle false positives.
    int uver = 0;
    sqlite3_stmt *vst = NULL;
    if (sqlite3_prepare_v2(_db, "PRAGMA user_version;", -1, &vst, NULL) == SQLITE_OK) {
        if (sqlite3_step(vst) == SQLITE_ROW) uver = sqlite3_column_int(vst, 0);
        sqlite3_finalize(vst);
    }
    if (uver < 2) {
        sqlite3_exec(_db, "ALTER TABLE segments ADD COLUMN segment_id TEXT DEFAULT '';", NULL, NULL, NULL);
        sqlite3_exec(_db, "DELETE FROM segments WHERE source = 'subtitles' OR (source != 'manual_user' AND (end_sec - start_sec) < 3.5);", NULL, NULL, NULL);
        sqlite3_exec(_db, "PRAGMA user_version = 2;", NULL, NULL, NULL);
    }
}

// Thread-safe, locale/calendar-independent YYYY-MM-DD key (avoids Buddhist/Japanese calendar & NSDateFormatter overhead).
static NSString *CLDDayKeyNow(void) {
    time_t t = time(NULL);
    struct tm lt;
    memset(&lt, 0, sizeof(lt));
    if (!localtime_r(&t, &lt)) return @"1970-01-01";
    char buf[16];
    snprintf(buf, sizeof(buf), "%04d-%02d-%02d", lt.tm_year + 1900, lt.tm_mon + 1, lt.tm_mday);
    return [NSString stringWithUTF8String:buf];
}

- (void)loadSegmentsForVideoID:(NSString *)videoID completion:(void (^)(NSArray<CLDSponsorSegment *> *))completion {
    if (!videoID.length) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(nil); });
        return;
    }
    NSString *vid = [videoID copy];
    dispatch_async(_q, ^{
        [self openDB];
        if (!self->_db) {
            if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(nil); });
            return;
        }
        NSMutableArray<CLDSponsorSegment *> *out = [NSMutableArray array];
        sqlite3_stmt *st = NULL;
        const char *sql = "SELECT start_sec, end_sec, category, source, language, confidence, verified, COALESCE(segment_id, '') FROM segments WHERE video_id = ? ORDER BY start_sec ASC;";
        if (sqlite3_prepare_v2(self->_db, sql, -1, &st, NULL) == SQLITE_OK) {
            sqlite3_bind_text(st, 1, vid.UTF8String, -1, SQLITE_TRANSIENT);
            while (sqlite3_step(st) == SQLITE_ROW) {
                CLDSponsorSegment *seg = [CLDSponsorSegment new];
                seg.videoID = vid;
                seg.start = sqlite3_column_double(st, 0);
                seg.end = sqlite3_column_double(st, 1);
                const unsigned char *cat = sqlite3_column_text(st, 2);
                const unsigned char *src = sqlite3_column_text(st, 3);
                const unsigned char *lng = sqlite3_column_text(st, 4);
                seg.category = cat ? [NSString stringWithUTF8String:(const char *)cat] : @"generic";
                seg.categories = @[seg.category];
                seg.source = src ? [NSString stringWithUTF8String:(const char *)src] : @"database";
                seg.language = lng ? [NSString stringWithUTF8String:(const char *)lng] : @"ru";
                seg.confidence = sqlite3_column_double(st, 5);
                seg.verified = sqlite3_column_int(st, 6) != 0;
                const unsigned char *sid = sqlite3_column_text(st, 7);
                if (sid && sid[0]) seg.segmentID = [NSString stringWithUTF8String:(const char *)sid];
                [out addObject:seg];
            }
            sqlite3_finalize(st);
        }
        NSArray *res = out.count ? [out copy] : nil;
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(res); });
    });
}

- (void)saveSegments:(NSArray<CLDSponsorSegment *> *)segments forVideoID:(NSString *)videoID {
    if (!videoID.length) return;
    NSString *vid = [videoID copy];
    NSArray<CLDSponsorSegment *> *copy = [[NSArray alloc] initWithArray:segments copyItems:YES];
    os_unfair_lock_lock(&_cacheLock);
    uint64_t gen = _segGen;
    os_unfair_lock_unlock(&_cacheLock);
    dispatch_async(_q, ^{
        [self openDB];
        if (!self->_db) return;
        if (sqlite3_exec(self->_db, "BEGIN IMMEDIATE TRANSACTION;", NULL, NULL, NULL) != SQLITE_OK) return;
        BOOL txOK = YES;
        sqlite3_stmt *del = NULL;
        if (sqlite3_prepare_v2(self->_db, "DELETE FROM segments WHERE video_id = ?;", -1, &del, NULL) == SQLITE_OK) {
            sqlite3_bind_text(del, 1, vid.UTF8String, -1, SQLITE_TRANSIENT);
            if (sqlite3_step(del) != SQLITE_DONE) txOK = NO;
            sqlite3_finalize(del);
        } else {
            txOK = NO;
        }
        if (txOK && copy.count) {
            sqlite3_stmt *ins = NULL;
            const char *sql = "INSERT INTO segments(video_id, start_sec, end_sec, category, source, language, confidence, verified, created_at, segment_id) VALUES(?,?,?,?,?,?,?,?,?,?);";
            if (sqlite3_prepare_v2(self->_db, sql, -1, &ins, NULL) == SQLITE_OK) {
                double now = NSDate.date.timeIntervalSince1970;
                for (CLDSponsorSegment *s in copy) {
                    sqlite3_reset(ins);
                    sqlite3_bind_text(ins, 1, vid.UTF8String, -1, SQLITE_TRANSIENT);
                    sqlite3_bind_double(ins, 2, s.start);
                    sqlite3_bind_double(ins, 3, s.end);
                    sqlite3_bind_text(ins, 4, (s.category ?: @"generic").UTF8String, -1, SQLITE_TRANSIENT);
                    sqlite3_bind_text(ins, 5, (s.source ?: @"subtitles").UTF8String, -1, SQLITE_TRANSIENT);
                    sqlite3_bind_text(ins, 6, (s.language ?: @"ru").UTF8String, -1, SQLITE_TRANSIENT);
                    sqlite3_bind_double(ins, 7, s.confidence);
                    sqlite3_bind_int(ins, 8, s.verified ? 1 : 0);
                    sqlite3_bind_double(ins, 9, now);
                    sqlite3_bind_text(ins, 10, (s.segmentID ?: @"").UTF8String, -1, SQLITE_TRANSIENT);
                    if (sqlite3_step(ins) != SQLITE_DONE) { txOK = NO; break; }
                }
                sqlite3_finalize(ins);
            } else {
                txOK = NO;
            }
        }
        // Keep cache bounded to the latest ~2000 segment rows.
        if (txOK) {
            sqlite3_exec(self->_db, "DELETE FROM segments WHERE rowid NOT IN (SELECT rowid FROM segments ORDER BY created_at DESC LIMIT 2000);", NULL, NULL, NULL);
            if (sqlite3_exec(self->_db, "COMMIT;", NULL, NULL, NULL) != SQLITE_OK) {
                sqlite3_exec(self->_db, "ROLLBACK;", NULL, NULL, NULL);
            }
        } else {
            sqlite3_exec(self->_db, "ROLLBACK;", NULL, NULL, NULL);
        }
        [self reloadSegmentCountOnQueueForGen:gen];
    });
}

- (void)removeSegmentForVideoID:(NSString *)videoID nearStart:(double)start {
    if (!videoID.length) return;
    NSString *vid = [videoID copy];
    os_unfair_lock_lock(&_cacheLock);
    uint64_t gen = _segGen;
    os_unfair_lock_unlock(&_cacheLock);
    dispatch_async(_q, ^{
        [self openDB];
        if (!self->_db) return;
        sqlite3_stmt *del = NULL;
        if (sqlite3_prepare_v2(self->_db, "DELETE FROM segments WHERE video_id = ? AND ABS(start_sec - ?) <= 3.0;", -1, &del, NULL) == SQLITE_OK) {
            sqlite3_bind_text(del, 1, vid.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_double(del, 2, start);
            sqlite3_step(del);
            sqlite3_finalize(del);
        }
        [self reloadSegmentCountOnQueueForGen:gen];
    });
}

- (void)recordSkipForVideoID:(NSString *)videoID start:(double)start category:(NSString *)category savedSec:(double)savedSec manual:(BOOL)manual {
    if (savedSec < 0.5 || savedSec > 120) return;
    NSString *vid = videoID.length ? [videoID copy] : @"unknown";
    NSString *cat = category.length ? [category copy] : @"generic";
    // Deduplication key: same video + same segment bucket (~2 s tolerance) never counts twice.
    NSString *segKey = [NSString stringWithFormat:@"%@|%ld", vid, (long)llround(start / 2.0)];
    NSString *dayKey = CLDDayKeyNow();
    double now = NSDate.date.timeIntervalSince1970;
    os_unfair_lock_lock(&_cacheLock);
    uint64_t gen = _statsGen;
    os_unfair_lock_unlock(&_cacheLock);
    dispatch_async(_q, ^{
        [self openDB];
        if (!self->_db) return;
        sqlite3_stmt *st = NULL;
        const char *sql = "INSERT OR IGNORE INTO skip_events(video_id, seg_key, category, saved_sec, is_manual, day_key, created_at) VALUES(?,?,?,?,?,?,?);";
        if (sqlite3_prepare_v2(self->_db, sql, -1, &st, NULL) == SQLITE_OK) {
            sqlite3_bind_text(st, 1, vid.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(st, 2, segKey.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(st, 3, cat.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_double(st, 4, savedSec);
            sqlite3_bind_int(st, 5, manual ? 1 : 0);
            sqlite3_bind_text(st, 6, dayKey.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_double(st, 7, now);
            sqlite3_step(st);
            sqlite3_finalize(st);
        }
        // Keep skip_events bounded to latest 10,000 rows to prevent unbounded growth.
        sqlite3_exec(self->_db, "DELETE FROM skip_events WHERE id NOT IN (SELECT id FROM skip_events ORDER BY id DESC LIMIT 10000);", NULL, NULL, NULL);
        [self reloadStatsOnQueueForGen:gen];
    });
}

- (void)reloadSegmentCountOnQueueForGen:(uint64_t)expectedGen {
    if (!_db) return;
    NSInteger count = 0;
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(_db, "SELECT COUNT(*) FROM segments;", -1, &st, NULL) == SQLITE_OK) {
        if (sqlite3_step(st) == SQLITE_ROW) count = sqlite3_column_int(st, 0);
        sqlite3_finalize(st);
    }
    os_unfair_lock_lock(&_cacheLock);
    if (expectedGen == _segGen) {
        _cachedSegCount = count;
        _hasSegCount = YES;
    }
    os_unfair_lock_unlock(&_cacheLock);
}

- (void)reloadSegmentCountOnQueue {
    os_unfair_lock_lock(&_cacheLock);
    uint64_t gen = _segGen;
    os_unfair_lock_unlock(&_cacheLock);
    [self reloadSegmentCountOnQueueForGen:gen];
}

- (void)reloadStatsOnQueueForGen:(uint64_t)expectedGen {
    if (!_db) return;
    CLDSponsorStats *res = [CLDSponsorStats new];
    NSString *today = CLDDayKeyNow();
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(_db, "SELECT COUNT(*), COALESCE(SUM(saved_sec),0), COALESCE(SUM(CASE WHEN is_manual=0 THEN 1 ELSE 0 END),0), COALESCE(SUM(CASE WHEN is_manual=1 THEN 1 ELSE 0 END),0) FROM skip_events;", -1, &st, NULL) == SQLITE_OK) {
        if (sqlite3_step(st) == SQLITE_ROW) {
            res.totalCount = sqlite3_column_int(st, 0);
            res.totalSec = (NSInteger)llround(sqlite3_column_double(st, 1));
            res.autoCount = sqlite3_column_int(st, 2);
            res.manualCount = sqlite3_column_int(st, 3);
        }
        sqlite3_finalize(st);
    }
    if (sqlite3_prepare_v2(_db, "SELECT COUNT(*), COALESCE(SUM(saved_sec),0) FROM skip_events WHERE day_key = ?;", -1, &st, NULL) == SQLITE_OK) {
        sqlite3_bind_text(st, 1, today.UTF8String, -1, SQLITE_TRANSIENT);
        if (sqlite3_step(st) == SQLITE_ROW) {
            res.todayCount = sqlite3_column_int(st, 0);
            res.todaySec = (NSInteger)llround(sqlite3_column_double(st, 1));
        }
        sqlite3_finalize(st);
    }
    NSMutableDictionary *byCat = [NSMutableDictionary dictionary];
    if (sqlite3_prepare_v2(_db, "SELECT category, COUNT(*), COALESCE(SUM(saved_sec),0) FROM skip_events GROUP BY category;", -1, &st, NULL) == SQLITE_OK) {
        while (sqlite3_step(st) == SQLITE_ROW) {
            const unsigned char *c = sqlite3_column_text(st, 0);
            NSString *cat = c ? [NSString stringWithUTF8String:(const char *)c] : @"generic";
            byCat[cat] = @[@(sqlite3_column_int(st, 1)), @((NSInteger)llround(sqlite3_column_double(st, 2)))];
        }
        sqlite3_finalize(st);
    }
    res.byCategory = [byCat copy];
    os_unfair_lock_lock(&_cacheLock);
    if (expectedGen == _statsGen) {
        _cachedStats = res;
        _cachedDay = [today copy];
    }
    os_unfair_lock_unlock(&_cacheLock);
}

- (void)reloadStatsOnQueue {
    os_unfair_lock_lock(&_cacheLock);
    uint64_t gen = _statsGen;
    os_unfair_lock_unlock(&_cacheLock);
    [self reloadStatsOnQueueForGen:gen];
}

- (void)reloadCacheOnQueue {
    [self reloadSegmentCountOnQueue];
    [self reloadStatsOnQueue];
}

- (CLDSponsorStats *)statsSnapshot {
    NSString *today = CLDDayKeyNow();
    os_unfair_lock_lock(&_cacheLock);
    CLDSponsorStats *hit = (_cachedStats && [_cachedDay isEqualToString:today]) ? _cachedStats : nil;
    uint64_t gen = _statsGen;
    os_unfair_lock_unlock(&_cacheLock);
    if (hit) return hit;

    dispatch_sync(_q, ^{
        [self openDB];
        [self reloadStatsOnQueueForGen:gen];
    });
    os_unfair_lock_lock(&_cacheLock);
    hit = _cachedStats ?: [CLDSponsorStats new];
    os_unfair_lock_unlock(&_cacheLock);
    return hit;
}

- (NSInteger)cachedSegmentCount {
    os_unfair_lock_lock(&_cacheLock);
    BOOL has = _hasSegCount;
    NSInteger val = _cachedSegCount;
    uint64_t gen = _segGen;
    os_unfair_lock_unlock(&_cacheLock);
    if (has) return val;

    dispatch_sync(_q, ^{
        [self openDB];
        [self reloadSegmentCountOnQueueForGen:gen];
    });
    os_unfair_lock_lock(&_cacheLock);
    val = _cachedSegCount;
    os_unfair_lock_unlock(&_cacheLock);
    return val;
}

- (void)clearSegmentCache {
    os_unfair_lock_lock(&_cacheLock);
    uint64_t gen = ++_segGen;
    _cachedSegCount = 0;
    _hasSegCount = YES;
    os_unfair_lock_unlock(&_cacheLock);
    dispatch_async(_q, ^{
        [self openDB];
        if (!self->_db) return;
        sqlite3_exec(self->_db, "DELETE FROM segments;", NULL, NULL, NULL);
        [self reloadSegmentCountOnQueueForGen:gen];
    });
}

- (void)resetStatistics {
    CLDSponsorStats *empty = [CLDSponsorStats new];
    empty.byCategory = @{};
    NSString *today = CLDDayKeyNow();
    os_unfair_lock_lock(&_cacheLock);
    uint64_t gen = ++_statsGen;
    _cachedStats = empty;
    _cachedDay = [today copy];
    os_unfair_lock_unlock(&_cacheLock);
    dispatch_async(_q, ^{
        [self openDB];
        if (!self->_db) return;
        sqlite3_exec(self->_db, "DELETE FROM skip_events;", NULL, NULL, NULL);
        [self reloadStatsOnQueueForGen:gen];
    });
}
@end
