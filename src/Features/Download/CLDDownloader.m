// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDDownloader.h"
#import <AVFoundation/AVFoundation.h>
#import "CLDLoc.h"
#import "Claudetok.h"
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDDownloadHUD.h"
#import "CLDPickerHost.h"
#import "CLDSafeKV.h"
#import <Photos/Photos.h>
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>
#import <objc/message.h>

static NSString *const kCLDMobileUA = @"TikTok 48.3.0 rv:483034 (iPhone; iOS 18.0; en_US) Cronet";
static const uint64_t kCLDMaxImagePixels = 64000000ULL;

/// Multi-tier image decoder supporting JPEG, PNG, HEIC, WebP, AVIF, and TikTok's BDImage/YYImage formats.
static UIImage *CLDDecodeImageData(NSData *d) {
    if (d.length < 32) return nil;
    // Tier 1: ImageIO (handles JPEG, PNG, HEIC, WebP on iOS 14+, AVIF on iOS 16+)
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)d, NULL);
    if (src) {
        // Reject image decompression bombs before allocating full RGBA pixel buffers.
        CFDictionaryRef props = CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
        if (props) {
            NSDictionary *p = (__bridge NSDictionary *)props;
            NSInteger pw = [p[(__bridge id)kCGImagePropertyPixelWidth] integerValue];
            NSInteger ph = [p[(__bridge id)kCGImagePropertyPixelHeight] integerValue];
            CFRelease(props);
            if (pw <= 0 || ph <= 0 || pw > 16384 || ph > 16384 || ((uint64_t)pw * (uint64_t)ph) > kCLDMaxImagePixels) {
                CFRelease(src);
                return nil;
            }
        }
        CGImageRef cg = CGImageSourceCreateImageAtIndex(src, 0, NULL);
        CFRelease(src);
        if (cg) {
            UIImage *img = [UIImage imageWithCGImage:cg];
            CGImageRelease(cg);
            if (img.size.width > 0 && img.size.height > 0) return img;
        }
    }
    // Tier 2: UIKit standard decoder
    UIImage *uImg = [UIImage imageWithData:d];
    if (uImg.size.width > 0 && uImg.size.height > 0 &&
        uImg.size.width * uImg.scale <= 16384 && uImg.size.height * uImg.scale <= 16384) return uImg;
    // Tier 3: TikTok's bundled BDImage / YYImage decoders (handles custom ByteDance HEIF/WebP variants)
    for (NSString *clsName in @[@"BDImage", @"YYImage"]) {
        Class c = objc_getClass(clsName.UTF8String);
        if (c && [c respondsToSelector:@selector(imageWithData:)]) {
            @try {
                UIImage *bi = ((UIImage *(*)(id, SEL, NSData *))objc_msgSend)(c, @selector(imageWithData:), d);
                if ([bi isKindOfClass:UIImage.class] && bi.size.width > 0 && bi.size.height > 0) return bi;
            } @catch (__unused NSException *e) {}
        }
    }
    return nil;
}

/// Bounded streaming photo fetcher: validates HTTPS redirects and cancels immediately if body exceeds maxBytes.
@interface CLDBoundedPhotoFetch : NSObject <NSURLSessionDataDelegate>
+ (void)fetchRequest:(NSURLRequest *)req maxBytes:(NSUInteger)maxBytes
          completion:(void (^)(NSData * _Nullable data, NSInteger statusCode, NSError * _Nullable error))completion;
@end

@implementation CLDBoundedPhotoFetch {
    NSUInteger _maxBytes;
    NSMutableData *_buf;
    NSInteger _statusCode;
    BOOL _overflowed;
    void (^_completion)(NSData *, NSInteger, NSError *);
}

+ (void)fetchRequest:(NSURLRequest *)req maxBytes:(NSUInteger)maxBytes
          completion:(void (^)(NSData * _Nullable, NSInteger, NSError * _Nullable))completion {
    CLDBoundedPhotoFetch *f = [CLDBoundedPhotoFetch new];
    f->_maxBytes = maxBytes;
    f->_buf = [NSMutableData data];
    f->_completion = [completion copy];
    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    cfg.timeoutIntervalForRequest = 18.0;
    cfg.timeoutIntervalForResource = 45.0;
    NSURLSession *s = [NSURLSession sessionWithConfiguration:cfg delegate:f delegateQueue:nil];
    [[s dataTaskWithRequest:req] resume];
    [s finishTasksAndInvalidate];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
        willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request
        completionHandler:(void (^)(NSURLRequest * _Nullable))completionHandler {
    if (!CLDIsSafeHTTPSURL(request.URL)) { completionHandler(nil); return; }
    NSMutableURLRequest *next = [request mutableCopy];
    if (![request.URL.host.lowercaseString isEqualToString:task.originalRequest.URL.host.lowercaseString]) {
        [next setValue:nil forHTTPHeaderField:@"Referer"];
    }
    completionHandler(next);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask
        didReceiveResponse:(NSURLResponse *)response
        completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    if ([response isKindOfClass:NSHTTPURLResponse.class]) {
        _statusCode = ((NSHTTPURLResponse *)response).statusCode;
    }
    if (response.expectedContentLength > 0 && (uint64_t)response.expectedContentLength > (uint64_t)_maxBytes) {
        _overflowed = YES;
        completionHandler(NSURLSessionResponseCancel);
        return;
    }
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    if (_overflowed) return;
    if (_buf.length + data.length > _maxBytes) {
        _overflowed = YES;
        [_buf setLength:0];
        [dataTask cancel];
        return;
    }
    [_buf appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    void (^cb)(NSData *, NSInteger, NSError *) = _completion;
    _completion = nil;
    if (!cb) return;
    if (_overflowed || error) {
        cb(nil, _statusCode, error ?: [NSError errorWithDomain:@"meowtok.photo" code:413 userInfo:nil]);
    } else {
        cb([_buf copy], _statusCode, nil);
    }
}
@end

@interface CLDDownloader () <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) CLDDownloadHUD *hud;
@property (nonatomic, assign) long long expectedBytes;   // fallback when server omits length
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, assign) BOOL abortedForLimit;
@property (nonatomic, copy)   NSString *audioFileName;   // non-nil = this download is the sound
@property (nonatomic, strong) NSMutableArray<NSString *> *videoFallbacks;   // 2.1.1: next URLs if a file has no sound / fails
@property (nonatomic, strong) NSURL *bestVideoURL;       // best valid video seen so far (kept across fallback attempts)
@property (nonatomic, assign) BOOL bestVideoPhotosOK;
@property (nonatomic, assign) BOOL bestVideoHasAudio;
@end

// UIImageWriteToSavedPhotosAlbum with its answer.
@interface CLDImageSaver : NSObject
@property (nonatomic, copy) void (^done)(BOOL saved);
+ (void)save:(UIImage *)img done:(void (^)(BOOL saved))done;
@end
@implementation CLDImageSaver
static NSMutableSet *gSavers;
+ (void)save:(UIImage *)img done:(void (^)(BOOL saved))done {
    CLDImageSaver *s = [CLDImageSaver new];
    s.done = done;
    if (!gSavers) gSavers = [NSMutableSet set];
    [gSavers addObject:s];
    UIImageWriteToSavedPhotosAlbum(img, s, @selector(image:didFinishSavingWithError:contextInfo:), NULL);
}
- (void)image:(UIImage *)image didFinishSavingWithError:(NSError *)error contextInfo:(void *)ctx {
    if (error) CLDLog(@"photos: plain save failed too (%@)", error.localizedDescription);
    void (^d)(BOOL) = self.done;
    [gSavers removeObject:self];
    if (d) d(error == nil);
}
@end

@implementation CLDDownloader

+ (instancetype)shared {
    static CLDDownloader *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [CLDDownloader new]; });
    return s;
}

#pragma mark - URL resolution

+ (NSString *)noWatermarkURLForAweme:(AWEAwemeModel *)aweme {
    @try {
        AWEVideoModel *v = aweme.video;
        if (!v) return nil;
        // 0.84 (owner: «все видео / фото в рекомендациях — в наилучшем качестве»): the best of the
        // qualities TikTok streams (AWEVideoBSModel: bitrate + playAddr) — usually above the
        // «download» file. The highest bitrate wins; the old chain stays the fallback.
        @try {
            NSArray *models = CLDSafeKV(v, @"bitrateModels");
            id best = nil; double bestRate = -1;
            for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) {
                id brObj = CLDSafeKV(m, @"bitrate");
                double rate = [brObj respondsToSelector:@selector(doubleValue)] ? [brObj doubleValue] : 0;
                id addr = CLDSafeKV(m, @"playAddr");
                NSArray *list = CLDSafeKV(addr, @"URLList");
                if (![list isKindOfClass:NSArray.class] || !list.count) continue;
                if (rate > bestRate) { bestRate = rate; best = list; }
            }
            for (id u in (NSArray *)best) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) {
                CLDLog(@"download: best quality %.0f kbps", bestRate / 1000);
                return u;
            }
        } @catch (__unused NSException *e) {}
        NSArray<AWEURLModel *> *candidates = @[ v.downloadNoWatermarkURL ?: (id)NSNull.null,
                                                v.h264URL                ?: (id)NSNull.null,
                                                v.playURL                ?: (id)NSNull.null ];
        for (AWEURLModel *m in candidates) {
            if ([m isKindOfClass:NSNull.class]) continue;
            for (NSString *u in m.URLList) {
                if ([u hasPrefix:@"http"]) return u;
            }
        }
    } @catch (NSException *e) { CLDLog(@"resolve url failed: %@", e.reason); }
    return nil;
}

+ (long long)expectedSizeForAweme:(AWEAwemeModel *)aweme {
    @try { return aweme.video.downloadNoWatermarkURL.remoteFileSize ?: aweme.video.playURL.remoteFileSize; }
    @catch (__unused NSException *e) { return 0; }
}

#pragma mark - Download

// Every clean URL of the post, best first: the stream qualities by bitrate, then TikTok's download / h264 / play
// files. 2.1.1 (owner: «видео иногда скачивается без аудиодорожки»): some stream qualities are picture-only —
// the download that turns out to have no sound is replaced by the next URL.
// 2.1.19 (owner: «можно выбрать битрейт, фпс, разрешение»): the stream qualities are ranked by the choices in the menu
// (download.res: 0 max · 1 1080p · 2 720p · 3 540p; download.fps: 0 as is · 1 60 if there · 2 30; download.bitrate:
// 0 max · 1 middle · 2 economy). A quality above the chosen height goes to the end, never away: a post that has only
// a bigger one still downloads. The height comes from TikTok's gear name («normal_1080_0», «adapt_540_1»).
static NSInteger CLDGearHeight(NSString *gear) {
    if (![gear isKindOfClass:NSString.class]) return 0;
    static const NSInteger kStdHeights[] = { 240, 360, 480, 540, 576, 720, 1080, 1440, 2160 };
    NSInteger stdBest = 0, firstPlausible = 0;
    for (NSString *part in [gear componentsSeparatedByCharactersInSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet]) {
        if (!part.length) continue;
        NSInteger v = part.integerValue;
        for (size_t i = 0; i < sizeof(kStdHeights) / sizeof(kStdHeights[0]); i++) {
            if (v == kStdHeights[i]) stdBest = MAX(stdBest, v);
        }
        if (!firstPlausible && v >= 240 && v <= 2160) firstPlausible = v;
    }
    return stdBest ?: firstPlausible;
}
+ (NSArray<NSString *> *)videoURLCandidatesForAweme:(AWEAwemeModel *)aweme {
    NSMutableOrderedSet<NSString *> *out = [NSMutableOrderedSet orderedSet];
    NSInteger res = [CLDSettings.shared integerForKey:@"download.res"], fpsPick = [CLDSettings.shared integerForKey:@"download.fps"];
    NSInteger rate = [CLDSettings.shared integerForKey:@"download.bitrate"];
    NSInteger cap = res == 1 ? 1080 : res == 2 ? 720 : res == 3 ? 540 : 0;
    @try {
        AWEVideoModel *v = aweme.video;
        NSMutableArray<NSDictionary *> *rated = [NSMutableArray array];
        @try {
            NSArray *models = CLDSafeKV(v, @"bitrateModels");
            for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) {
                NSArray *list = CLDSafeKV(CLDSafeKV(m, @"playAddr"), @"URLList");
                if (![list isKindOfClass:NSArray.class]) continue;
                NSString *gear = CLDSafeKV(m, @"gearName");
                id fpsObj = CLDSafeKV(m, @"fps");
                NSInteger fps = [fpsObj respondsToSelector:@selector(integerValue)] ? [fpsObj integerValue] : 0;
                id brObj = CLDSafeKV(m, @"bitrate");
                double brVal = [brObj respondsToSelector:@selector(doubleValue)] ? [brObj doubleValue] : 0;
                for (id u in list) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) {
                    [rated addObject:@{ @"r": @(brVal), @"u": u, @"h": @(CLDGearHeight(gear)), @"f": @(fps) }];
                    break;
                }
            }
        } @catch (__unused NSException *e) {}
        // the middle bitrate: the one closest to the median of the qualities that pass the height
        NSMutableArray<NSNumber *> *rates = [NSMutableArray array];
        for (NSDictionary *q in rated) if (!cap || ![q[@"h"] integerValue] || [q[@"h"] integerValue] <= cap) [rates addObject:q[@"r"]];
        [rates sortUsingSelector:@selector(compare:)];
        double median = rates.count ? rates[rates.count / 2].doubleValue : 0;
        [rated sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            NSInteger ha = [a[@"h"] integerValue], hb = [b[@"h"] integerValue];
            BOOL fitA = !cap || !ha || ha <= cap, fitB = !cap || !hb || hb <= cap;
            if (fitA != fitB) return fitA ? NSOrderedAscending : NSOrderedDescending;
            if (fpsPick) {
                NSInteger fa = [a[@"f"] integerValue], fb = [b[@"f"] integerValue];
                BOOL okA = fpsPick == 1 ? fa >= 50 : (fa > 0 && fa <= 31), okB = fpsPick == 1 ? fb >= 50 : (fb > 0 && fb <= 31);
                if (okA != okB) return okA ? NSOrderedAscending : NSOrderedDescending;
            }
            if (cap && ha != hb && fitA && fitB) return ha > hb ? NSOrderedAscending : NSOrderedDescending;   // the largest that fits
            double ra = [a[@"r"] doubleValue], rb = [b[@"r"] doubleValue];
            if (rate == 2) {
                double ea = ra > 0 ? ra : 1e18;
                double eb = rb > 0 ? rb : 1e18;
                return [@(ea) compare:@(eb)];
            }
            if (rate == 1) return [@(fabs(ra - median)) compare:@(fabs(rb - median))];
            return [@(rb) compare:@(ra)];
        }];
        for (NSDictionary *r in rated) [out addObject:r[@"u"]];
        if (rated.count) {
            NSDictionary *f = rated.firstObject;
            CLDLog(@"download: picked %ldp %ld fps %.0f kbps (res %ld fps %ld rate %ld)", (long)[f[@"h"] integerValue], (long)[f[@"f"] integerValue],
                   [f[@"r"] doubleValue] / 1000, (long)res, (long)fpsPick, (long)rate);
        }
        // Collect ALL mirrors across downloadNoWatermarkURL, h264URL, playURL so CDN 403/404 or ByteVC1 fallback never runs dry
        for (AWEURLModel *m in @[ v.downloadNoWatermarkURL ?: (id)NSNull.null, v.h264URL ?: (id)NSNull.null, v.playURL ?: (id)NSNull.null ]) {
            if ([m isKindOfClass:NSNull.class]) continue;
            NSArray *lists[2] = {
                CLDSafeKV(m, @"originURLList"),
                m.URLList
            };
            for (int li = 0; li < 2; li++) {
                NSArray *lst = lists[li];
                if (![lst isKindOfClass:NSArray.class]) continue;
                for (id u in lst) {
                    if ([u isKindOfClass:NSString.class] && [(NSString *)u hasPrefix:@"http"]) {
                        [out addObject:u];
                    }
                }
            }
        }
    } @catch (NSException *e) { CLDLog(@"resolve urls failed: %@", e.reason); }
    return out.array;
}

static NSURL *CLDSafeMediaURL(NSString *raw);

- (void)downloadVideoFromAweme:(AWEAwemeModel *)aweme {
    if (self.busy) { return; }
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    for (NSString *cand in [CLDDownloader videoURLCandidatesForAweme:aweme]) {
        if (CLDSafeMediaURL(cand)) [all addObject:cand];
    }
    if (!all.count) {
        NSString *fallback = [CLDDownloader noWatermarkURLForAweme:aweme];
        if (CLDSafeMediaURL(fallback)) [all addObject:fallback];
    }
    NSString *urlStr = all.firstObject;
    if (!urlStr) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Нет ссылки на видео")]; return; }
    [all removeObjectAtIndex:0];
    self.videoFallbacks = all.count > 12 ? [[all subarrayWithRange:NSMakeRange(0, 12)] mutableCopy] : all;
    self.audioFileName = nil;
    [self startURL:urlStr expected:[CLDDownloader expectedSizeForAweme:aweme] title:CLDL(@"Видео") subtitle:CLDL(@"без водяного знака")];
}

static NSURL *CLDSafeMediaURL(NSString *raw) {
    if (![raw isKindOfClass:NSString.class] || !raw.length || raw.length > 4096) return nil;
    NSURL *u = [NSURL URLWithString:raw];
    if (!u) return nil;
    NSString *sc = u.scheme.lowercaseString;
    if ([sc isEqualToString:@"http"]) {
        NSURLComponents *c = [NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO];
        c.scheme = @"https";
        u = c.URL;
    }
    return CLDIsSafeHTTPSURL(u) ? u : nil;
}

static BOOL CLDHasFreeDiskSpace(uint64_t requiredBytes) {
    NSURL *tmp = [NSURL fileURLWithPath:NSTemporaryDirectory()];
    NSNumber *avail = nil;
    if ([tmp getResourceValue:&avail forKey:NSURLVolumeAvailableCapacityForImportantUsageKey error:nil] && avail) {
        return avail.unsignedLongLongValue >= requiredBytes;
    }
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfFileSystemForPath:NSTemporaryDirectory() error:nil];
    NSNumber *freeSize = attrs[NSFileSystemFreeSize];
    return !freeSize || freeSize.unsignedLongLongValue >= requiredBytes;
}

static BOOL CLDHasValidAudioHeader(NSURL *fileURL) {
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingFromURL:fileURL error:nil];
    if (!fh) return NO;
    NSError *readErr = nil;
    NSData *head = [fh readDataUpToLength:16 error:&readErr];
    [fh closeAndReturnError:nil];
    if (readErr || head.length < 12) return NO;
    const uint8_t *b = head.bytes;
    if (!memcmp(b, "ID3", 3)) return YES;                         // MP3 with ID3
    if (b[0] == 0xFF && (b[1] & 0xE0) == 0xE0) return YES;        // MP3 / AAC ADTS frame sync
    if (!memcmp(b + 4, "ftyp", 4)) return YES;                    // M4A / MP4 audio
    if (!memcmp(b, "OggS", 4) || !memcmp(b, "fLaC", 4)) return YES;
    if (!memcmp(b, "RIFF", 4) && !memcmp(b + 8, "WAVE", 4)) return YES;
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:fileURL options:nil];
    return [asset tracksWithMediaType:AVMediaTypeAudio].count > 0;
}

static const int64_t kCLDMaxVideoBytes = 500LL * 1024 * 1024;
static const int64_t kCLDMaxAudioBytes = 50LL * 1024 * 1024;
static const NSUInteger kCLDMaxPhotoBytes = 25U * 1024 * 1024;

- (void)downloadAudioFromAweme:(AWEAwemeModel *)aweme {
    if (self.busy) { return; }
    NSMutableOrderedSet<NSString *> *urls = [NSMutableOrderedSet orderedSet];
    NSString *name = nil;
    long long size = 0;
    @try {
        AWEMusicModel *m = aweme.music;
        NSArray *lists[2] = { CLDSafeKV(m.playURL, @"originURLList"), m.playURL.URLList };
        for (int li = 0; li < 2; li++) {
            NSArray *lst = lists[li];
            if (![lst isKindOfClass:NSArray.class]) continue;
            for (id u in lst) if ([u isKindOfClass:NSString.class] && CLDSafeMediaURL(u)) [urls addObject:u];
        }
        name = m.musicName;
        size = m.playURL.remoteFileSize;
    } @catch (NSException *e) { CLDLog(@"resolve audio failed: %@", e.reason); }
    NSString *urlStr = urls.firstObject;
    if (!urlStr) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:@"Нет ссылки на звук"]; return; }
    NSMutableArray<NSString *> *mirrors = [[urls.array subarrayWithRange:NSMakeRange(1, urls.count - 1)] mutableCopy];
    self.videoFallbacks = mirrors.count > 8 ? [[mirrors subarrayWithRange:NSMakeRange(0, 8)] mutableCopy] : mirrors;

    NSString *ext = [NSURL URLWithString:urlStr].pathExtension.lowercaseString;
    if (![@[@"mp3", @"m4a", @"aac", @"wav"] containsObject:ext]) ext = @"m4a";
    NSMutableCharacterSet *bad = [[NSCharacterSet characterSetWithCharactersInString:@"/\\:?%*|\"<>\n\r\0"] mutableCopy];
    [bad formUnionWithCharacterSet:NSCharacterSet.controlCharacterSet];
    NSString *rawName = name.length ? name : @"TikTok sound";
    NSString *base = [[rawName componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@" "];
    base = [base stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@". "]];
    if (base.length > 60) {
        NSRange rng = [base rangeOfComposedCharacterSequenceAtIndex:60];
        base = [base substringToIndex:rng.location];
    }
    if (!base.length) base = @"TikTok sound";
    self.audioFileName = [NSString stringWithFormat:@"%@.%@", base, ext];
    [self startURL:urlStr expected:size title:CLDL(@"Аудио") subtitle:name.length ? name : CLDL(@"звук из видео")];
}

- (void)startURL:(NSString *)urlStr expected:(long long)expected title:(NSString *)title subtitle:(NSString *)subtitle {
    NSURL *url = CLDSafeMediaURL(urlStr);
    if (!url) { self.videoFallbacks = nil; self.audioFileName = nil; [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Некорректная ссылка")]; return; }
    int64_t limit = self.audioFileName ? kCLDMaxAudioBytes : kCLDMaxVideoBytes;
    if (expected > limit) { self.videoFallbacks = nil; self.audioFileName = nil; [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Файл слишком большой")]; return; }
    uint64_t needSpace = (uint64_t)(expected > 0 ? expected * 2LL : 20LL * 1024 * 1024) + (80ULL * 1024 * 1024);
    if (!CLDHasFreeDiskSpace(needSpace)) { self.videoFallbacks = nil; self.audioFileName = nil; [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Недостаточно места на диске")]; return; }

    self.busy = YES;
    self.abortedForLimit = NO;
    self.expectedBytes = expected;
    self.hud = [CLDDownloadHUD showInKeyWindow];
    [self.hud setTitle:title subtitle:subtitle];

    if (!self.session) {
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.timeoutIntervalForRequest = 25.0;
        cfg.timeoutIntervalForResource = 120.0;
        cfg.HTTPAdditionalHeaders = @{ @"User-Agent": kCLDMobileUA };
        self.session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:NSOperationQueue.mainQueue];
    }
    [[self.session downloadTaskWithURL:url] resume];
    CLDLog(@"download started: %@", url.host);
}

- (BOOL)tryNextVideoFallback {
    while (self.videoFallbacks.count > 0) {
        NSString *next = self.videoFallbacks.firstObject;
        [self.videoFallbacks removeObjectAtIndex:0];
        NSURL *u = CLDSafeMediaURL(next);
        if (u) {
            CLDLog(@"download: trying fallback url (%lu left): %@", (unsigned long)self.videoFallbacks.count, u.host);
            [[self.session downloadTaskWithURL:u] resume];
            return YES;
        }
    }
    return NO;
}

- (void)finishBusy {
    if (self.bestVideoURL) {
        [NSFileManager.defaultManager removeItemAtURL:self.bestVideoURL error:nil];
        self.bestVideoURL = nil;
    }
    self.bestVideoPhotosOK = NO;
    self.bestVideoHasAudio = NO;
    self.busy = NO;
    self.abortedForLimit = NO;
    self.audioFileName = nil;
    self.hud = nil;
    self.videoFallbacks = nil;
}

- (void)exportAndSaveVideo:(NSURL *)dst photosOK:(BOOL)photosOK {
    if (!photosOK) {
        // Last-resort fast transcode for ByteVC1 (hev1) / AV1 streams rejected by Photos
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:dst options:nil];
        AVAssetExportSession *exp = [AVAssetExportSession exportSessionWithAsset:asset presetName:AVAssetExportPresetHighestQuality];
        if (exp) {
            NSURL *compat = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
                             [NSString stringWithFormat:@"meowtok_compat_%@.mp4", NSUUID.UUID.UUIDString]]];
            [NSFileManager.defaultManager removeItemAtURL:compat error:nil];
            exp.outputURL = compat;
            exp.outputFileType = AVFileTypeMPEG4;
            exp.shouldOptimizeForNetworkUse = YES;
            [exp exportAsynchronouslyWithCompletionHandler:^{
                if (exp.status == AVAssetExportSessionStatusCompleted) {
                    [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
                    [self saveVideoToPhotos:compat];
                } else {
                    [NSFileManager.defaultManager removeItemAtURL:compat error:nil];
                    [self saveVideoToPhotos:dst];
                }
            }];
            return;
        }
    }
    [self saveVideoToPhotos:dst];
}

- (BOOL)useBestRetainedVideoIfAny {
    NSURL *best = self.bestVideoURL;
    if (!best) return NO;
    BOOL photosOK = self.bestVideoPhotosOK;
    self.bestVideoURL = nil;
    self.bestVideoPhotosOK = NO;
    self.bestVideoHasAudio = NO;
    CLDLog(@"download: fallbacks exhausted, saving best retained video");
    [self exportAndSaveVideo:best photosOK:photosOK];
    return YES;
}

#pragma mark - Photo posts

// AWEAwemeModel.photoAlbum.photos → AWEPhotoAlbumPhoto (class-dump 47.5.0): originPhotoURL
// is the clean picture; userWatermarkedPhotoURL / ownerWatermarkedPhotoURL (what TikTok's
// own download saves) carry the watermark and are never used.
+ (NSArray<NSArray<NSString *> *> *)photoURLsForAweme:(AWEAwemeModel *)aweme {
    NSMutableArray *out = [NSMutableArray array];
    @try {
        NSArray *photos = nil;
        id album = CLDSafeKV(aweme, @"photoAlbum");
        if (album) photos = CLDSafeKV(album, @"photos");
        if (![photos isKindOfClass:NSArray.class] || !photos.count) {
            photos = CLDSafeKV(aweme, @"imageInfos");
        }
        if (![photos isKindOfClass:NSArray.class]) return nil;
        for (id p in photos) {
            NSMutableArray<NSString *> *urls = [NSMutableArray array];
            // Keep tier priority intact (originPhotoURL first, thumbnailPhotoURL strictly last so
            // carousel thumbnails stay at urls.lastObject and thumbnails never outrank full-res originals).
            for (NSString *key in @[@"originPhotoURL", @"displayImage", @"photoRankedURLModels", @"labelLarge", @"thumbnailPhotoURL"]) {
                id m = CLDSafeKV(p, key);
                NSArray *tierModels = [m isKindOfClass:NSArray.class]
                    ? [(NSArray *)m subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)6, [(NSArray *)m count]))]
                    : (m ? @[m] : @[]);
                NSMutableArray<NSString *> *tierURLs = [NSMutableArray array];
                for (id tm in tierModels) {
                    for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
                        id list = CLDSafeKV(tm, lk);
                        for (id u in [list isKindOfClass:NSArray.class] ? list : @[]) {
                            if ([u isKindOfClass:NSString.class] && [(NSString *)u hasPrefix:@"http"] && ![urls containsObject:u] && ![tierURLs containsObject:u]) {
                                [tierURLs addObject:u];
                            }
                        }
                    }
                }
                if (tierURLs.count > 1) {
                    [tierURLs sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
                        NSString *la = a.lowercaseString, *lb = b.lowercaseString;
                        BOOL aStd = [la containsString:@".jpeg"] || [la containsString:@".jpg"] || [la containsString:@".png"];
                        BOOL bStd = [lb containsString:@".jpeg"] || [lb containsString:@".jpg"] || [lb containsString:@".png"];
                        if (aStd != bStd) return aStd ? NSOrderedAscending : NSOrderedDescending;
                        return NSOrderedSame;
                    }];
                }
                [urls addObjectsFromArray:tierURLs];
            }
            if (urls.count) [out addObject:urls];
        }
    } @catch (NSException *e) { CLDLog(@"photo urls failed: %@", e.reason); }
    return out.count ? out : nil;
}

- (void)downloadPhotos:(NSArray<NSArray<NSString *> *> *)photos {
    if (self.busy || !photos.count) return;
    self.busy = YES;
    self.hud = [CLDDownloadHUD showInKeyWindow];
    NSString *what = photos.count == 1 ? CLDL(@"Фото") : [NSString stringWithFormat:CLDL(@"Фото · %lu шт."), (unsigned long)photos.count];
    [self.hud setTitle:what subtitle:CLDL(@"без водяного знака")];
    void (^go)(void) = ^{ [self fetchPhoto:0 of:photos saved:0]; };
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (st != PHAuthorizationStatusDenied) go();   // 2.1.1: only a real «denied» stops it
            else { [self.hud failWithTitle:CLDL(@"Нет доступа к «Фото»")]; [self finishBusy]; }
        });
    }];
}

// One picture after the other (the HUD's wave fills per picture); a failed URL tries the next.
- (void)fetchPhoto:(NSUInteger)i of:(NSArray<NSArray<NSString *> *> *)photos saved:(NSUInteger)saved {
    if (i >= photos.count) {
        if (saved) [self.hud finishWithTitle:CLDL(@"Готово") subtitle:[NSString stringWithFormat:CLDL(@"сохранено в «Фото»: %lu"), (unsigned long)saved]];
        else [self.hud failWithTitle:CLDL(@"Не удалось скачать фото")];
        [self finishBusy];
        return;
    }
    [self.hud setProgress:(double)i / photos.count];
    [self fetchURLs:photos[i] index:0 withReferer:NO done:^(UIImage *img) {
        void (^next)(BOOL) = ^(BOOL ok) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self fetchPhoto:i + 1 of:photos saved:saved + (ok ? 1 : 0)]; });
        };
        if (!img) { next(NO); return; }
        // Encode to crisp high-quality JPEG so PHPhotoLibrary never rejects WebP/HEIC/AVIF photo data
        NSData *jpegData = UIImageJPEGRepresentation(img, 0.96);
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            if (jpegData.length) {
                PHAssetCreationRequest *req = [PHAssetCreationRequest creationRequestForAsset];
                [req addResourceWithType:PHAssetResourceTypePhoto data:jpegData options:nil];
            } else {
                [PHAssetChangeRequest creationRequestForAssetFromImage:img];
            }
        } completionHandler:^(BOOL ok, NSError *err) {
            if (ok) { next(YES); return; }
            CLDLog(@"photos: image save failed (%@), trying the plain way", err.localizedDescription);
            dispatch_async(dispatch_get_main_queue(), ^{ [CLDImageSaver save:img done:^(BOOL savedOK) { next(savedOK); }]; });
        }];
    }];
}

- (void)fetchURLs:(NSArray<NSString *> *)urls index:(NSUInteger)k withReferer:(BOOL)withRef done:(void (^)(UIImage *))done {
    if (k >= urls.count) { done(nil); return; }
    NSURL *url = CLDSafeMediaURL(urls[k]);
    if (!url) { [self fetchURLs:urls index:k + 1 withReferer:NO done:done]; return; }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:url];
    r.timeoutInterval = 18.0;
    [r setValue:kCLDMobileUA forHTTPHeaderField:@"User-Agent"];
    if (withRef) [r setValue:@"https://www.tiktok.com/" forHTTPHeaderField:@"Referer"];
    [CLDBoundedPhotoFetch fetchRequest:r maxBytes:kCLDMaxPhotoBytes completion:^(NSData *d, NSInteger code, NSError *err) {
        UIImage *img = (d.length > 32 && d.length <= kCLDMaxPhotoBytes && code >= 200 && code < 300) ? CLDDecodeImageData(d) : nil;
        if (img) {
            done(img);
        } else if (!withRef && (code == 403 || code == 401)) {
            [self fetchURLs:urls index:k withReferer:YES done:done];
        } else {
            CLDLog(@"photo: %ld len=%lu %@ — next url", (long)code, (unsigned long)d.length, err.localizedDescription ?: @"");
            [self fetchURLs:urls index:k + 1 withReferer:NO done:done];
        }
    }];
}

#pragma mark - NSURLSessionDownloadDelegate

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
        willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request
        completionHandler:(void (^)(NSURLRequest * _Nullable))completionHandler {
    if (!CLDIsSafeHTTPSURL(request.URL)) {
        CLDLog(@"download: blocked unsafe redirect");
        completionHandler(nil);
        return;
    }
    NSMutableURLRequest *next = [request mutableCopy];
    if (![request.URL.host.lowercaseString isEqualToString:task.originalRequest.URL.host.lowercaseString]) {
        [next setValue:nil forHTTPHeaderField:@"Referer"];
    }
    completionHandler(next);
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
                                           didWriteData:(int64_t)bytesWritten
                                      totalBytesWritten:(int64_t)total
                              totalBytesExpectedToWrite:(int64_t)expected {
    int64_t limit = self.audioFileName ? kCLDMaxAudioBytes : kCLDMaxVideoBytes;
    if (total > limit || (expected > 0 && expected > limit)) {
        CLDLog(@"download aborted: size exceeded cap (%lld / %lld)", total, limit);
        self.abortedForLimit = YES;
        [task cancel];
        return;
    }
    int64_t denom = expected > 0 ? expected : self.expectedBytes;
    double frac = denom > 0 ? (double)total / (double)denom : 0.0;
    [self.hud setProgress:frac];
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
                              didFinishDownloadingToURL:(NSURL *)location {
    NSInteger status = [task.response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)task.response).statusCode : 0;
    if (status < 200 || status >= 300) {
        CLDLog(@"download http %ld", (long)status);
        if ([self tryNextVideoFallback]) return;
        if (!self.audioFileName && [self useBestRetainedVideoIfAny]) return;
        [self.hud failWithTitle:[NSString stringWithFormat:CLDL(@"Сервер ответил %ld"), (long)status]];
        [self finishBusy];
        return;
    }
    // Move into tmp under a unique subdir for audio (prevents overwrite while share sheet is open).
    BOOL isAudio = (self.audioFileName != nil);
    NSURL *dst = nil;
    if (isAudio) {
        NSString *sub = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"meowtok_audio_%@", NSUUID.UUID.UUIDString]];
        [NSFileManager.defaultManager createDirectoryAtPath:sub withIntermediateDirectories:YES attributes:nil error:nil];
        dst = [NSURL fileURLWithPath:[sub stringByAppendingPathComponent:self.audioFileName.lastPathComponent]];
    } else {
        NSString *name = [NSString stringWithFormat:@"meowtok_%@.mp4", NSUUID.UUID.UUIDString];
        dst = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    }
    [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
    NSError *moveErr = nil;
    [NSFileManager.defaultManager moveItemAtURL:location toURL:dst error:&moveErr];
    if (moveErr) {
        if (isAudio) [NSFileManager.defaultManager removeItemAtURL:dst.URLByDeletingLastPathComponent error:nil];
        if ([self tryNextVideoFallback]) return;
        if (!isAudio && [self useBestRetainedVideoIfAny]) return;
        [self.hud failWithTitle:CLDL(@"Ошибка файла")];
        [self finishBusy];
        return;
    }
    unsigned long long fsize = [[NSFileManager.defaultManager attributesOfItemAtPath:dst.path error:nil] fileSize];
    int64_t limit = isAudio ? kCLDMaxAudioBytes : kCLDMaxVideoBytes;
    if (fsize < 4096 || (int64_t)fsize > limit) {
        [NSFileManager.defaultManager removeItemAtURL:(isAudio ? dst.URLByDeletingLastPathComponent : dst) error:nil];
        if ([self tryNextVideoFallback]) return;
        if (!isAudio && [self useBestRetainedVideoIfAny]) return;
        [self.hud failWithTitle:CLDL(@"Пустой файл с сервера")];
        [self finishBusy];
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (isAudio) {
            BOOL validAudio = CLDHasValidAudioHeader(dst);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!validAudio) {
                    [NSFileManager.defaultManager removeItemAtURL:dst.URLByDeletingLastPathComponent error:nil];
                    if ([self tryNextVideoFallback]) return;
                    [self.hud failWithTitle:CLDL(@"Некорректный аудиофайл")];
                    [self finishBusy];
                    return;
                }
                [self shareAudioFile:dst];
            });
            return;
        }
        // Inspect media tracks off the main thread to avoid UI hangs on large MP4s.
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:dst options:nil];
        BOOL hasVideo = [asset tracksWithMediaType:AVMediaTypeVideo].count > 0;
        BOOL hasAudio = [asset tracksWithMediaType:AVMediaTypeAudio].count > 0;
        BOOL photosOK = UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(dst.path);
        dispatch_async(dispatch_get_main_queue(), ^{
            if ((!hasVideo || !hasAudio || !photosOK) && self.videoFallbacks.count > 0) {
                CLDLog(@"download: stream video=%d audio=%d photosOK=%d — trying fallback (%lu left)",
                       hasVideo, hasAudio, photosOK, (unsigned long)self.videoFallbacks.count);
                // Keep the best valid video seen so far instead of deleting a high-res silent/HEVC clip before fallbacks succeed.
                if (hasVideo) {
                    int scoreNew = (hasAudio ? 2 : 0) + (photosOK ? 1 : 0);
                    int scoreOld = self.bestVideoURL ? ((self.bestVideoHasAudio ? 2 : 0) + (self.bestVideoPhotosOK ? 1 : 0)) : -1;
                    if (scoreNew > scoreOld) {
                        if (self.bestVideoURL) [NSFileManager.defaultManager removeItemAtURL:self.bestVideoURL error:nil];
                        self.bestVideoURL = dst;
                        self.bestVideoHasAudio = hasAudio;
                        self.bestVideoPhotosOK = photosOK;
                    } else {
                        [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
                    }
                } else {
                    [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
                }
                if ([self tryNextVideoFallback]) return;
            }
            if (!hasVideo) {
                [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
                if ([self useBestRetainedVideoIfAny]) return;
                [self.hud failWithTitle:CLDL(@"Ошибка файла")];
                [self finishBusy];
                return;
            }
            // Clear any older retained candidate now that we are saving `dst` (or prefer retained if it has audio and `dst` does not).
            if (self.bestVideoURL && self.bestVideoHasAudio && !hasAudio) {
                [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
                [self useBestRetainedVideoIfAny];
                return;
            }
            if (self.bestVideoURL && ![self.bestVideoURL isEqual:dst]) {
                [NSFileManager.defaultManager removeItemAtURL:self.bestVideoURL error:nil];
                self.bestVideoURL = nil;
            }
            [self exportAndSaveVideo:dst photosOK:photosOK];
        });
    });
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (error) {
        CLDLog(@"download failed: %@", error.localizedDescription);
        if (self.abortedForLimit) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:CLDL(@"Файл слишком большой")]; [self finishBusy]; });
            return;
        }
        if ([self tryNextVideoFallback]) return;
        if (!self.audioFileName && [self useBestRetainedVideoIfAny]) return;
        dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:CLDL(@"Ошибка загрузки")]; [self finishBusy]; });
    }
}

#pragma mark - Save

// Photos can't store audio: hand the file to the share sheet («Сохранить в Файлы»).
- (void)shareAudioFile:(NSURL *)fileURL {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.hud finishWithTitle:CLDL(@"Готово") subtitle:CLDL(@"выберите, куда сохранить")];
        [self finishBusy];
        NSURL *cleanupDir = fileURL.URLByDeletingLastPathComponent;
        BOOL ownedDir = [cleanupDir.lastPathComponent hasPrefix:@"meowtok_audio_"];
        UIViewController *top = [CLDDownloader topViewController];
        if (!top) {
            [NSFileManager.defaultManager removeItemAtURL:(ownedDir ? cleanupDir : fileURL) error:nil];
            CLDLog(@"audio: no presenter");
            return;
        }
        UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[ fileURL ] applicationActivities:nil];
        avc.completionWithItemsHandler = ^(__unused UIActivityType type, __unused BOOL done, __unused NSArray *items, __unused NSError *err) {
            [NSFileManager.defaultManager removeItemAtURL:(ownedDir ? cleanupDir : fileURL) error:nil];
        };
        avc.popoverPresentationController.sourceView = top.view;
        avc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMaxY(top.view.bounds), 1, 1);
        [CLDPickerHost present:avc from:top];
    });
}

// 2.1.1 (owner: «иногда пишет «нет доступа к фото», хотя доступ есть»): every failure of the save was shown as «нет
// доступа» — a file Photos refused (format), or an access answer that is not «authorized» on some installs
// (LiveContainer, re-signed apps with «add only»). Now: the system's add-only save is tried whatever the answer,
// with the old UIKit call as a second way in, and only a real «denied» says «нет доступа».
- (void)videoDone:(NSString *)path didFinishSavingWithError:(NSError *)err contextInfo:(void *)ctx {
    [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!err) [self.hud finishWithTitle:CLDL(@"Готово") subtitle:CLDL(@"сохранено в «Фото»")];
        else {
            CLDLog(@"save video failed: %@", err.localizedDescription);
            BOOL denied = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly] == PHAuthorizationStatusDenied;
            [self.hud failWithTitle:denied ? CLDL(@"Нет доступа к «Фото»") : CLDL(@"«Фото» не приняли видео")];
        }
        [self finishBusy];
    });
}

- (void)saveVideoToPhotos:(NSURL *)fileURL {
    void (^fallback)(void) = ^{
        if (UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(fileURL.path))
            UISaveVideoAtPathToSavedPhotosAlbum(fileURL.path, self, @selector(videoDone:didFinishSavingWithError:contextInfo:), NULL);
        else [self videoDone:fileURL.path didFinishSavingWithError:[NSError errorWithDomain:@"meowtok" code:1 userInfo:@{NSLocalizedDescriptionKey: @"incompatible"}] contextInfo:NULL];
    };
    void (^save)(void) = ^{
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            [PHAssetCreationRequest creationRequestForAssetFromVideoAtFileURL:fileURL];
        } completionHandler:^(BOOL success, NSError *err) {
            if (success) { [self videoDone:fileURL.path didFinishSavingWithError:nil contextInfo:NULL]; return; }
            CLDLog(@"photos: video save failed (%@) — UIKit fallback", err.localizedDescription);
            dispatch_async(dispatch_get_main_queue(), fallback);
        }];
    };
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
        if (st == PHAuthorizationStatusDenied) dispatch_async(dispatch_get_main_queue(), ^{ [self videoDone:fileURL.path didFinishSavingWithError:[NSError errorWithDomain:@"meowtok" code:2 userInfo:nil] contextInfo:NULL]; });
        else save();   // authorized / limited / an odd «restricted» / «not determined»: the save itself decides
    }];
}

+ (UIViewController *)topViewController {
    UIWindow *key = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) { if (w.isKeyWindow) { key = w; break; } }
        if (key) break;
    }
    UIViewController *top = key.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}

#pragma mark - Fallback aweme finder (runtime)

+ (AWEAwemeModel *)findAwemeFromView:(UIView *)view {
    Class awemeCls = objc_getClass("AWEAwemeModel");
    if (!awemeCls) return nil;
    UIResponder *r = view;
    int hops = 0;
    while (r && hops++ < 14) {
        AWEAwemeModel *found = [self scanObject:r forClass:awemeCls];
        if (found) return found;
        r = r.nextResponder;
    }
    return nil;
}

// Shallow safe scan of one object for an instance of `cls` (avoids unsafe object_getIvar on Swift / __weak / assign ivars).
+ (id)scanObject:(id)obj forClass:(Class)cls {
    if (!obj || !cls) return nil;
    for (NSString *k in @[@"model", @"awemeModel", @"aweme", @"currentAwemeModel"]) {
        id v = CLDSafeKV(obj, k);
        if ([v isKindOfClass:cls]) return v;
    }
    Class objCls = object_getClass(obj);
    for (Class sc = objCls; sc; sc = class_getSuperclass(sc)) {
        const char *cname = class_getName(sc);
        if (!cname || strstr(cname, "_Tt") || strchr(cname, '.')) return nil;
    }
    unsigned int n = 0;
    Ivar *ivars = class_copyIvarList(objCls, &n);
    id result = nil;
    for (unsigned int i = 0; i < n && !result; i++) {
        const char *enc = ivar_getTypeEncoding(ivars[i]);
        const char *iname = ivar_getName(ivars[i]);
        if (!enc || enc[0] != '@' || !iname) continue;         // objects only
        if (strstr(iname, "delegate") || strstr(iname, "Delegate") || strstr(iname, "weak") || strstr(iname, "Weak") || strstr(iname, "parent") || strstr(iname, "owner")) continue;
        const char *pname = iname[0] == '_' ? iname + 1 : iname;
        objc_property_t prop = class_getProperty(objCls, pname);
        if (!prop) continue;
        char *w = property_copyAttributeValue(prop, "W");
        if (w) { free(w); continue; }
        char *sAttr = property_copyAttributeValue(prop, "&");
        char *cAttr = property_copyAttributeValue(prop, "C");
        BOOL owned = (sAttr != NULL || cAttr != NULL);
        if (sAttr) free(sAttr);
        if (cAttr) free(cAttr);
        if (!owned) continue;
        @try {
            id val = object_getIvar(obj, ivars[i]);
            if ([val isKindOfClass:cls]) result = val;
        } @catch (__unused NSException *e) {}
    }
    free(ivars);
    return result;
}

@end
