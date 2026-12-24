// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Вибрация в такт» (vibe.beat, 2.1.4, owner: «телефон вибрирует в бит звука видео»).
// TikTok's player does not hand its audio to anyone, so the beats are found in the post's own sound file:
//   1. the video on screen (AWEPlayInteractionAuthorElement -containerWillDisplay) → aweme.music.playURL (an m4a,
//      usually a few hundred KB; the original sound of the video when it has one), downloaded once per sound
//      (≤ 8 MB, cached in memory for the last 12 sounds);
//   2. decoded with AVAssetReader to 8 kHz mono, energy per 32 ms frame, onsets = jumps of the log energy above a
//      moving threshold, at least 0.22 s apart → a sorted list of beat times with a strength each;
//   3. the play position comes from TikTok's own seek bar (AWEFeedPlayerBottomProgressBar value × the video's
//      duration); each time it passes a beat the Taptic Engine taps, harder for stronger beats.
// Off: nothing is downloaded or hooked into the timing.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDSafeKV.h"

static BOOL CLDBeatOn(void) { return [CLDSettings.shared boolForKey:@"vibe.beat"]; }

@interface CLDBeatTrack : NSObject
@property (nonatomic, copy) NSArray<NSNumber *> *times, *power;
@end
@implementation CLDBeatTrack @end

static NSCache<NSString *, CLDBeatTrack *> *gTracks;
static NSMutableSet<NSString *> *gLoading;
static NSString *gCurrentKey;        // the sound of the video on screen
static double gCurrentDuration = 0;  // its length, s
static double gLastT = -1;
static NSUInteger gNext = 0;

static CLDBeatTrack *CLDAnalyse(NSURL *file) {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:file options:nil];
    AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!track) return nil;
    NSError *err = nil;
    AVAssetReader *r = [AVAssetReader assetReaderWithAsset:asset error:&err];
    if (!r) return nil;
    NSDictionary *fmt = @{ AVFormatIDKey: @(kAudioFormatLinearPCM), AVSampleRateKey: @8000, AVNumberOfChannelsKey: @1,
                           AVLinearPCMBitDepthKey: @16, AVLinearPCMIsFloatKey: @NO, AVLinearPCMIsBigEndianKey: @NO, AVLinearPCMIsNonInterleaved: @NO };
    AVAssetReaderTrackOutput *out = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:fmt];
    if (![r canAddOutput:out]) return nil;
    [r addOutput:out];
    if (![r startReading]) return nil;
    const int frame = 256;                     // 32 ms at 8 kHz
    NSMutableData *energy = [NSMutableData data];
    double acc = 0; int cnt = 0;
    NSMutableData *pcmScratch = nil;
    CMSampleBufferRef sb;
    while ((sb = [out copyNextSampleBuffer])) {
        CMBlockBufferRef bb = CMSampleBufferGetDataBuffer(sb);
        if (bb) {
            size_t totalLen = CMBlockBufferGetDataLength(bb);
            const int16_t *s = NULL;
            if (totalLen >= sizeof(int16_t)) {
                size_t chunkLen = 0; char *ptr = NULL;
                if (CMBlockBufferIsRangeContiguous(bb, 0, totalLen) &&
                    CMBlockBufferGetDataPointer(bb, 0, &chunkLen, NULL, &ptr) == kCMBlockBufferNoErr &&
                    ptr && chunkLen >= totalLen) {
                    s = (const int16_t *)ptr;
                } else {
                    if (!pcmScratch) pcmScratch = [NSMutableData dataWithLength:totalLen];
                    else if (pcmScratch.length < totalLen) pcmScratch.length = totalLen;
                    if (CMBlockBufferCopyDataBytes(bb, 0, totalLen, pcmScratch.mutableBytes) == kCMBlockBufferNoErr) {
                        s = (const int16_t *)pcmScratch.bytes;
                    }
                }
            }
            if (s) {
                for (size_t i = 0; i < totalLen / 2; i++) {
                    double v = s[i] / 32768.0;
                    acc += v * v;
                    if (++cnt == frame) { float e = (float)log10(1e-6 + acc / frame); [energy appendBytes:&e length:sizeof e]; acc = 0; cnt = 0; }
                }
            }
        }
        CFRelease(sb);
        if (energy.length / sizeof(float) > 8000 * 240 / frame) { [r cancelReading]; break; }   // 4 min is plenty
    }
    NSUInteger n = energy.length / sizeof(float);
    if (n < 16) return nil;
    const float *e = energy.bytes;
    NSMutableArray *times = [NSMutableArray array], *power = [NSMutableArray array];
    double lastBeat = -1;
    const int win = 24;   // ~0.8 s of context
    for (NSUInteger i = 1; i < n; i++) {
        double flux = MAX(0, e[i] - e[i - 1]);
        double mean = 0, sq = 0; int k = 0;
        for (NSInteger j = (NSInteger)i - win; j <= (NSInteger)i + win; j++) {
            if (j < 1 || j >= (NSInteger)n) continue;
            double f = MAX(0, e[j] - e[j - 1]); mean += f; sq += f * f; k++;
        }
        mean /= MAX(1, k);
        double sd = sqrt(MAX(0, sq / MAX(1, k) - mean * mean));
        double t = i * (double)frame / 8000.0;
        if (flux > mean + 1.4 * sd && flux > 0.12 && t - lastBeat >= 0.22) {
            [times addObject:@(t)];
            [power addObject:@(MIN(1.0, flux / (mean + 3 * sd + 1e-6)))];
            lastBeat = t;
        }
    }
    CLDBeatTrack *bt = [CLDBeatTrack new];
    bt.times = times; bt.power = power;
    return bt;
}

@interface CLDBeatDownloadDelegate : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, copy) NSString *key;
@property (nonatomic, assign) BOOL finished;
@end
@implementation CLDBeatDownloadDelegate
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest * _Nullable))completionHandler {
    if (!CLDIsSafeHTTPSURL(request.URL)) {
        completionHandler(nil);
        [task cancel];
        return;
    }
    completionHandler(request);
}
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask didWriteData:(int64_t)bytesWritten totalBytesWritten:(int64_t)totalBytesWritten totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    if (totalBytesWritten > 4 * 1024 * 1024 ||
        (totalBytesExpectedToWrite > 0 && totalBytesExpectedToWrite > 4 * 1024 * 1024)) {
        [downloadTask cancel];
    }
}
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask didFinishDownloadingToURL:(NSURL *)loc {
    self.finished = YES;
    NSURLResponse *resp = downloadTask.response;
    NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
    unsigned long long actualSize = loc ? [[NSFileManager.defaultManager attributesOfItemAtPath:loc.path error:nil] fileSize] : 0;
    CLDBeatTrack *bt = nil;
    if (loc && code >= 200 && code < 300 && actualSize > 0 && actualSize <= 4ULL * 1024ULL * 1024ULL) {
        NSURL *tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"cld-beat-%@.m4a", NSUUID.UUID.UUIDString]]];
        [NSFileManager.defaultManager removeItemAtURL:tmp error:nil];
        if ([NSFileManager.defaultManager copyItemAtURL:loc toURL:tmp error:nil]) {
            @try { bt = CLDAnalyse(tmp); } @catch (__unused NSException *e) {}
            [NSFileManager.defaultManager removeItemAtURL:tmp error:nil];
        }
    }
    NSString *key = self.key;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (key) [gLoading removeObject:key];
        if (bt && key) { [gTracks setObject:bt forKey:key]; static int n; if (n++ < 4) CLDLog(@"beat: %lu beats found", (unsigned long)bt.times.count); }
    });
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(__unused NSError *)error {
    if (!self.finished) {
        NSString *key = self.key;
        dispatch_async(dispatch_get_main_queue(), ^{ if (key) [gLoading removeObject:key]; });
    }
    [session finishTasksAndInvalidate];
}
@end

static CFTimeInterval gLiveBeatAt;
static void CLDBeatPrepare(id aweme) {
    if (!CLDBeatOn() || !aweme) return;
    // Live audio beat detection from TTVideoEngine costs 0 bytes of extra traffic — never download the track file
    // if live audio is working!
    if (gLiveBeatAt > 0 && CACurrentMediaTime() - gLiveBeatAt < 60.0) return;
    id music = CLDSafeKV(aweme, @"music");
    id video = CLDSafeKV(aweme, @"video");
    NSString *url = nil;
    NSArray *urlList = CLDSafeKV(CLDSafeKV(music, @"playURL"), @"URLList");
    for (id u in [urlList isKindOfClass:NSArray.class] ? urlList : @[]) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) { url = u; break; }
    double dur = 0;
    id durObj = CLDSafeKV(video, @"duration");
    if ([durObj respondsToSelector:@selector(doubleValue)]) {
        double rawD = [durObj doubleValue];
        dur = rawD > 500.0 ? rawD / 1000.0 : rawD;
    }
    NSString *key = url;
    gCurrentKey = key;
    gCurrentDuration = dur;
    gLastT = -1; gNext = 0;
    if (!url || [gTracks objectForKey:key] || [gLoading containsObject:key]) return;
    if (!gTracks) { gTracks = [NSCache new]; gTracks.countLimit = 12; gLoading = [NSMutableSet set]; }
    // Debounce 2.5 s so quick swipes and live-audio playback download ZERO extra bytes.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!CLDBeatOn() || ![gCurrentKey isEqualToString:key]) return;
        if (gLiveBeatAt > 0 && CACurrentMediaTime() - gLiveBeatAt < 6.0) return;
        if ([gTracks objectForKey:key] || [gLoading containsObject:key]) return;
        NSURL *safeU = [NSURL URLWithString:url];
        if ([safeU.scheme.lowercaseString isEqualToString:@"http"]) {
            NSURLComponents *cc = [NSURLComponents componentsWithURL:safeU resolvingAgainstBaseURL:NO];
            cc.scheme = @"https";
            if (cc.URL) safeU = cc.URL;
        }
        if (!CLDIsSafeHTTPSURL(safeU)) return;
        [gLoading addObject:key];
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:safeU];
        req.timeoutInterval = 12.0;
        [req setValue:@"com.ss.iphone.ugc.Ame/TikTok" forHTTPHeaderField:@"User-Agent"];
        CLDBeatDownloadDelegate *del = [CLDBeatDownloadDelegate new];
        del.key = key;
        NSURLSessionConfiguration *cfg = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        cfg.timeoutIntervalForRequest = 12.0;
        cfg.timeoutIntervalForResource = 20.0;
        NSURLSession *sess = [NSURLSession sessionWithConfiguration:cfg delegate:del delegateQueue:nil];
        NSURLSessionDownloadTask *t = [sess downloadTaskWithRequest:req];
        t.priority = NSURLSessionTaskPriorityLow;
        [t resume];
    });
}

static UIImpactFeedbackGenerator *gTapLight, *gTapMed, *gTapHeavy;
static CFTimeInterval gLastFireAt = 0;

static void CLDFireBeat(double power) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - gLastFireAt < 0.22) return;   // prevent jittery double-taps
    if (power < 0.30) return;
    gLastFireAt = now;
    UIImpactFeedbackGenerator *gen = nil;
    if (power >= 0.75) {
        if (!gTapHeavy) gTapHeavy = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy];
        gen = gTapHeavy;
    } else if (power >= 0.48) {
        if (!gTapMed) gTapMed = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        gen = gTapMed;
    } else {
        if (!gTapLight) gTapLight = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        gen = gTapLight;
    }
    [gen impactOccurredWithIntensity:MIN(1.0, MAX(0.35, power))];
    [gen prepare];
}

// Called with the play position (s) of the video on screen.
static void CLDBeatTick(double t) {
    if (!CLDBeatOn() || !gCurrentKey) return;
    CLDBeatTrack *bt = [gTracks objectForKey:gCurrentKey];
    if (!bt.times.count) return;
    if (gLastT < 0 || t < gLastT || t - gLastT > 0.6) {   // first tick, loop or a seek: find our place again
        gNext = 0;
        while (gNext < bt.times.count && bt.times[gNext].doubleValue < t) gNext++;
        gLastT = t;
        return;
    }
    double bestPower = 0;
    while (gNext < bt.times.count && bt.times[gNext].doubleValue <= t) {
        if (t - bt.times[gNext].doubleValue <= 0.25) {
            bestPower = MAX(bestPower, bt.power[gNext].doubleValue);
        }
        gNext++;
    }
    if (bestPower > 0) CLDFireBeat(bestPower);
    gLastT = t;
}

static void CLDBeatFromSlider(UISlider *s) {
    if (!CLDBeatOn() || gCurrentDuration <= 0 || !s.window) return;
    if (CACurrentMediaTime() - gLiveBeatAt < 4) return;   // the live sound is being felt (2.1.6)
    float span = s.maximumValue - s.minimumValue;
    if (span <= 0) return;
    CLDBeatTick((s.value - s.minimumValue) / span * gCurrentDuration);
}

%hook AWEPlayInteractionAuthorElement
- (void)containerWillDisplay {
    %orig;
    if (!CLDBeatOn()) return;
    @try {
        id s = self;
        UIView *v = [s respondsToSelector:@selector(view)] ? CLDSafeKV(s, @"view") : ([s isKindOfClass:UIView.class] ? (UIView *)s : nil);
        id model = CLDSafeKV(CLDSafeKV(s, @"viewModel"), @"model");
        if (!model) return;
        if ([v isKindOfClass:UIView.class]) {
            if (!v.window || !v.window.isKeyWindow) return;
            CGRect r = [v convertRect:v.bounds toView:v.window];
            if (!CGRectIntersectsRect(v.window.bounds, r)) return;
        }
        CLDBeatPrepare(model);
    } @catch (__unused NSException *e) {}
}
%end

%hook AWEFeedPlayerBottomProgressBar
- (void)setValue:(float)value {
    %orig;
    CLDBeatFromSlider((UISlider *)self);
}
- (void)setValue:(float)value animated:(BOOL)animated {
    %orig;
    CLDBeatFromSlider((UISlider *)self);
}
%end

// 2.1.6: the taps come from the sound that is playing (CLDSponsorAudio.m: CLDBeatAudioRun). The file analysis above
// stays only as a fallback for a player whose output the mod cannot hear (no beat for 4 s while a video plays).
void CLDBeatAudioRun(BOOL on, void (^onBeat)(double power));
static void CLDBeatLiveSync(void) {
    CLDBeatAudioRun(CLDBeatOn(), ^(double power) {
        gLiveBeatAt = CACurrentMediaTime();
        CLDFireBeat(power);
    });
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        static BOOL was;
        was = CLDBeatOn();
        if (was) CLDBeatLiveSync();
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            BOOL on = CLDBeatOn();
            if (on != was) { was = on; CLDBeatLiveSync(); }
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            if (was) CLDBeatAudioRun(NO, nil);
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            if (CLDBeatOn()) CLDBeatLiveSync();
        }];
    });
}
