// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// TikTokBlock local SQLite database for ad segments, caching, and deduplicated statistics.
#import <Foundation/Foundation.h>

@interface CLDSponsorSegment : NSObject <NSCopying>
@property (nonatomic, copy) NSString *segmentID;             // server ID (for voting / downvote)
@property (nonatomic, copy) NSString *videoID;
@property (nonatomic) double start;
@property (nonatomic) double end;
@property (nonatomic, copy) NSString *category;
@property (nonatomic, copy) NSArray<NSString *> *categories; // preserves all inner categories when merged
@property (nonatomic, copy) NSString *source;                // "database", "cloud", "subtitles", "speech_recognition", "audio_jingle"
@property (nonatomic, copy) NSString *language;              // "ru", "uk", "en"
@property (nonatomic) double confidence;                     // 0.00 ... 1.00
@property (nonatomic) BOOL verified;
@end

@interface CLDSponsorStats : NSObject
@property (nonatomic) NSInteger totalCount;
@property (nonatomic) NSInteger totalSec;
@property (nonatomic) NSInteger autoCount;
@property (nonatomic) NSInteger manualCount;
@property (nonatomic) NSInteger todayCount;
@property (nonatomic) NSInteger todaySec;
@property (nonatomic, copy) NSDictionary<NSString *, NSArray<NSNumber *> *> *byCategory; // cat -> @[count, sec]
@end

@interface CLDSponsorDB : NSObject
+ (instancetype)shared;
- (void)loadSegmentsForVideoID:(NSString *)videoID completion:(void (^)(NSArray<CLDSponsorSegment *> *segments))completion;
- (void)saveSegments:(NSArray<CLDSponsorSegment *> *)segments forVideoID:(NSString *)videoID;
- (void)removeSegmentForVideoID:(NSString *)videoID nearStart:(double)start;
- (void)recordSkipForVideoID:(NSString *)videoID start:(double)start category:(NSString *)category savedSec:(double)savedSec manual:(BOOL)manual;
- (CLDSponsorStats *)statsSnapshot;
- (NSInteger)cachedSegmentCount;
- (void)clearSegmentCache;
- (void)resetStatistics;
@end
