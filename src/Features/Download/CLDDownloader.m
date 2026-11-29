// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDDownloader.h"
#import <AVFoundation/AVFoundation.h>
#import "CLDLoc.h"
#import "Claudetok.h"
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDDownloadHUD.h"
#import "CLDPickerHost.h"
#import <Photos/Photos.h>
#import <objc/runtime.h>

@interface CLDDownloader () <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) CLDDownloadHUD *hud;
@property (nonatomic, assign) long long expectedBytes;   // fallback when server omits length
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, copy)   NSString *audioFileName;   // non-nil = this download is the sound
@property (nonatomic, strong) NSMutableArray<NSString *> *videoFallbacks;   // 2.1.1: next URLs if a file has no sound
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
            NSArray *models = [(id)v valueForKey:@"bitrateModels"];
            id best = nil; double bestRate = -1;
            for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) {
                double rate = [[m valueForKey:@"bitrate"] doubleValue];
                id addr = [m valueForKey:@"playAddr"];
                NSArray *list = [addr valueForKey:@"URLList"];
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
    NSInteger best = 0;
    for (NSString *part in [gear componentsSeparatedByCharactersInSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet]) {
        NSInteger v = part.integerValue;
        if (v >= 240 && v <= 4320) best = MAX(best, v);
    }
    return best;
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
            NSArray *models = [v respondsToSelector:NSSelectorFromString(@"bitrateModels")] ? [(id)v valueForKey:@"bitrateModels"] : nil;
            for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) {
                NSArray *list = [[m valueForKey:@"playAddr"] valueForKey:@"URLList"];
                if (![list isKindOfClass:NSArray.class]) continue;
                NSString *gear = [m respondsToSelector:NSSelectorFromString(@"gearName")] ? [m valueForKey:@"gearName"] : nil;
                NSInteger fps = [m respondsToSelector:NSSelectorFromString(@"fps")] ? [[m valueForKey:@"fps"] integerValue] : 0;
                for (id u in list) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) {
                    [rated addObject:@{ @"r": @([[m valueForKey:@"bitrate"] doubleValue]), @"u": u, @"h": @(CLDGearHeight(gear)), @"f": @(fps) }];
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
            if (rate == 2) return [@(ra) compare:@(rb)];
            if (rate == 1) return [@(fabs(ra - median)) compare:@(fabs(rb - median))];
            return [@(rb) compare:@(ra)];
        }];
        for (NSDictionary *r in rated) [out addObject:r[@"u"]];
        if (rated.count) {
            NSDictionary *f = rated.firstObject;
            CLDLog(@"download: picked %ldp %ld fps %.0f kbps (res %ld fps %ld rate %ld)", (long)[f[@"h"] integerValue], (long)[f[@"f"] integerValue],
                   [f[@"r"] doubleValue] / 1000, (long)res, (long)fpsPick, (long)rate);
        }
        for (AWEURLModel *m in @[ v.downloadNoWatermarkURL ?: (id)NSNull.null, v.h264URL ?: (id)NSNull.null, v.playURL ?: (id)NSNull.null ]) {
            if ([m isKindOfClass:NSNull.class]) continue;
            for (NSString *u in m.URLList) if ([u hasPrefix:@"http"]) { [out addObject:u]; break; }
        }
    } @catch (NSException *e) { CLDLog(@"resolve urls failed: %@", e.reason); }
    return out.array;
}

- (void)downloadVideoFromAweme:(AWEAwemeModel *)aweme {
    if (self.busy) { return; }
    NSMutableArray<NSString *> *all = [[CLDDownloader videoURLCandidatesForAweme:aweme] mutableCopy];
    NSString *urlStr = all.firstObject ?: [CLDDownloader noWatermarkURLForAweme:aweme];
    if (!urlStr) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Нет ссылки на видео")]; return; }
    if (all.count) [all removeObjectAtIndex:0];
    self.videoFallbacks = all.count > 3 ? [[all subarrayWithRange:NSMakeRange(0, 3)] mutableCopy] : all;
    self.audioFileName = nil;
    [self startURL:urlStr expected:[CLDDownloader expectedSizeForAweme:aweme] title:CLDL(@"Видео") subtitle:CLDL(@"без водяного знака")];
}

- (void)downloadAudioFromAweme:(AWEAwemeModel *)aweme {
    if (self.busy) { return; }
    NSString *urlStr = nil, *name = nil;
    long long size = 0;
    @try {
        AWEMusicModel *m = aweme.music;
        for (NSString *u in m.playURL.URLList) { if ([u hasPrefix:@"http"]) { urlStr = u; break; } }
        name = m.musicName;
        size = m.playURL.remoteFileSize;
    } @catch (NSException *e) { CLDLog(@"resolve audio failed: %@", e.reason); }
    if (!urlStr) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:@"Нет ссылки на звук"]; return; }

    NSString *ext = [NSURL URLWithString:urlStr].pathExtension.lowercaseString;
    if (![@[@"mp3", @"m4a", @"aac", @"wav"] containsObject:ext]) ext = @"m4a";
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:?%*|\"<>\n\r"];
    NSString *base = [[(name.length ? name : @"TikTok sound") componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@" "];
    if (base.length > 60) base = [base substringToIndex:60];
    self.audioFileName = [NSString stringWithFormat:@"%@.%@", base, ext];
    [self startURL:urlStr expected:size title:CLDL(@"Аудио") subtitle:name.length ? name : CLDL(@"звук из видео")];
}

- (void)startURL:(NSString *)urlStr expected:(long long)expected title:(NSString *)title subtitle:(NSString *)subtitle {
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Некорректная ссылка")]; return; }

    self.busy = YES;
    self.expectedBytes = expected;
    self.hud = [CLDDownloadHUD showInKeyWindow];
    [self.hud setTitle:title subtitle:subtitle];

    if (!self.session) {
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.HTTPAdditionalHeaders = @{ @"User-Agent": @"com.ss.iphone.ugc.Ame/TikTok",
                                       @"Referer": @"https://www.tiktok.com/" };
        self.session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
    }
    [[self.session downloadTaskWithURL:url] resume];
    CLDLog(@"download started: %@", url.host);
}

- (void)finishBusy { self.busy = NO; self.hud = nil; self.videoFallbacks = nil; }

#pragma mark - Photo posts

// AWEAwemeModel.photoAlbum.photos → AWEPhotoAlbumPhoto (class-dump 47.5.0): originPhotoURL
// is the clean picture; userWatermarkedPhotoURL / ownerWatermarkedPhotoURL (what TikTok's
// own download saves) carry the watermark and are never used.
+ (NSArray<NSArray<NSString *> *> *)photoURLsForAweme:(AWEAwemeModel *)aweme {
    NSMutableArray *out = [NSMutableArray array];
    @try {
        NSArray *photos = [[(id)aweme valueForKey:@"photoAlbum"] valueForKey:@"photos"];
        if (![photos isKindOfClass:NSArray.class]) return nil;
        for (id p in photos) {
            NSMutableArray *urls = [NSMutableArray array];
            // 2.1.19 (owner: «иногда у людей не скачиваются фотки»): when the original picture's links fail, TikTok's own
            // ranked copies of the same clean picture (photoRankedURLModels, 47.x) come next, the thumbnail last.
            NSMutableArray *models = [NSMutableArray array];
            for (NSString *key in @[@"originPhotoURL", @"photoRankedURLModels", @"thumbnailPhotoURL"]) {
                id m = nil;
                if (![p respondsToSelector:NSSelectorFromString(key)]) continue;
                @try { m = [p valueForKey:key]; } @catch (__unused NSException *e) {}
                if ([m isKindOfClass:NSArray.class]) [models addObjectsFromArray:[(NSArray *)m subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)4, [(NSArray *)m count]))]];
                else if (m) [models addObject:m];
            }
            for (id m in models) {
                id list = nil;
                @try {
                    if ([m respondsToSelector:NSSelectorFromString(@"originURLList")]) list = [m valueForKey:@"originURLList"];
                    if (![list isKindOfClass:NSArray.class] || ![(NSArray *)list count]) list = [m respondsToSelector:NSSelectorFromString(@"URLList")] ? [m valueForKey:@"URLList"] : nil;
                } @catch (__unused NSException *e) {}
                for (id u in [list isKindOfClass:NSArray.class] ? list : @[])
                    if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"] && ![urls containsObject:u]) [urls addObject:u];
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
    [self fetchURLs:photos[i] index:0 done:^(UIImage *img) {
        void (^next)(BOOL) = ^(BOOL ok) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self fetchPhoto:i + 1 of:photos saved:saved + (ok ? 1 : 0)]; });
        };
        if (!img) { next(NO); return; }
        // 2.1.22 (owner: «скачал фото, написало, что сохранилось в галерею, хотя ничего не случилось»): the UIKit fallback
        // was counted as saved without asking whether it was. Now a picture counts only when Photos says it is saved; the
        // fallback reports its own result.
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            [PHAssetChangeRequest creationRequestForAssetFromImage:img];
        } completionHandler:^(BOOL ok, NSError *err) {
            if (ok) { next(YES); return; }
            CLDLog(@"photos: image save failed (%@), trying the plain way", err.localizedDescription);
            dispatch_async(dispatch_get_main_queue(), ^{ [CLDImageSaver save:img done:^(BOOL saved) { next(saved); }]; });
        }];
    }];
}

- (void)fetchURLs:(NSArray<NSString *> *)urls index:(NSUInteger)k done:(void (^)(UIImage *))done {
    if (k >= urls.count) { done(nil); return; }
    NSURL *url = [NSURL URLWithString:urls[k]];
    if (!url) { [self fetchURLs:urls index:k + 1 done:done]; return; }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:url];
    [r setValue:@"com.ss.iphone.ugc.Ame/TikTok" forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"https://www.tiktok.com/" forHTTPHeaderField:@"Referer"];
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        UIImage *img = (d && code < 400) ? [UIImage imageWithData:d] : nil;
        if (img) done(img);
        else { CLDLog(@"photo: %ld %@ — next url", (long)code, err.localizedDescription ?: @""); [self fetchURLs:urls index:k + 1 done:done]; }
    }] resume];
}

#pragma mark - NSURLSessionDownloadDelegate

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
                                           didWriteData:(int64_t)bytesWritten
                                      totalBytesWritten:(int64_t)total
                              totalBytesExpectedToWrite:(int64_t)expected {
    int64_t denom = expected > 0 ? expected : self.expectedBytes;
    double frac = denom > 0 ? (double)total / (double)denom : 0.0;
    dispatch_async(dispatch_get_main_queue(), ^{ [self.hud setProgress:frac]; });
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
                              didFinishDownloadingToURL:(NSURL *)location {
    NSInteger status = [task.response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)task.response).statusCode : 200;
    if (status >= 400) {
        CLDLog(@"download http %ld", (long)status);
        dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:[NSString stringWithFormat:CLDL(@"Сервер ответил %ld"), (long)status]]; [self finishBusy]; });
        return;
    }
    // Move into tmp under a real extension (location is deleted when this returns).
    NSString *name = self.audioFileName ?: [NSString stringWithFormat:@"meowtok_%.0f.mp4", NSDate.date.timeIntervalSince1970];
    NSURL *dst = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
    NSError *moveErr = nil;
    [NSFileManager.defaultManager moveItemAtURL:location toURL:dst error:&moveErr];
    if (moveErr) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:CLDL(@"Ошибка файла")]; [self finishBusy]; });
        return;
    }
    if (self.audioFileName) { [self shareAudioFile:dst]; return; }
    // 2.1.1: a picture-only stream → the next URL (the HUD stays; the user just sees it take a little longer).
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:dst options:nil];
    BOOL hasAudio = [asset tracksWithMediaType:AVMediaTypeAudio].count > 0;
    if (!hasAudio && self.videoFallbacks.count) {
        NSString *next = self.videoFallbacks.firstObject;
        [self.videoFallbacks removeObjectAtIndex:0];
        [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
        CLDLog(@"download: the file has no sound — trying the next quality (%lu left)", (unsigned long)self.videoFallbacks.count);
        NSURL *u = [NSURL URLWithString:next];
        if (u) { [[self.session downloadTaskWithURL:u] resume]; return; }
    }
    [self saveVideoToPhotos:dst];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (error) {
        CLDLog(@"download failed: %@", error.localizedDescription);
        dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:CLDL(@"Ошибка загрузки")]; [self finishBusy]; });
    }
}

#pragma mark - Save

// Photos can't store audio: hand the file to the share sheet («Сохранить в Файлы»).
- (void)shareAudioFile:(NSURL *)fileURL {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.hud finishWithTitle:CLDL(@"Готово") subtitle:CLDL(@"выберите, куда сохранить")];
        [self finishBusy];
        UIViewController *top = [CLDDownloader topViewController];
        if (!top) { CLDLog(@"audio: no presenter"); return; }
        UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[ fileURL ] applicationActivities:nil];
        avc.completionWithItemsHandler = ^(__unused UIActivityType type, __unused BOOL done, __unused NSArray *items, __unused NSError *err) {
            [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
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

// Shallow ivar scan of one object for an instance of `cls`.
+ (id)scanObject:(id)obj forClass:(Class)cls {
    if (!obj) return nil;
    unsigned int n = 0;
    Ivar *ivars = class_copyIvarList(object_getClass(obj), &n);
    id result = nil;
    for (unsigned int i = 0; i < n && !result; i++) {
        const char *enc = ivar_getTypeEncoding(ivars[i]);
        if (!enc || enc[0] != '@') continue;         // objects only
        @try {
            id val = object_getIvar(obj, ivars[i]);
            if ([val isKindOfClass:cls]) result = val;
        } @catch (__unused NSException *e) {}
    }
    free(ivars);
    return result;
}

@end
