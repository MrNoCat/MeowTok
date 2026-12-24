// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Comment stickers to Photos as a video or as a GIF (owner 0.42: «при скачивании видеостикера
// качается фото, а не видео; добавь выбор — видео или гиф»).
//
// The sticker's animated file (AWECommentStickerData.animatedUrl → AWEURLModel.originURLList)
// is downloaded as is and sniffed: MP4/MOV, GIF, animated WebP / PNG. When it already is what
// was asked for it goes to Photos untouched; otherwise its frames are re-encoded — image
// frames (CGImageSource reads GIF / WebP / APNG) into an H.264 MP4 with AVAssetWriter, video
// frames (AVAssetImageGenerator, ≤ 15 fps, ≤ 480 px) into a GIF with CGImageDestination.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDSafeKV.h"
#import <objc/message.h>

// 0.84 (owner: «видео стикеры или даже просто анимированные качаются фотом — пофикси наконец»): the
// sticker files TikTok serves are often in a format iOS reads as ONE picture (its own animated
// WebP / HEIF flavours, decoded by its BDImage) — one frame went out as «the video». Every animated-
// image API TikTok's views and decoders speak is asked now: UIImage.images, BDImage
// (frameCount / frameAtIndex: / allFramesDuration), YYImage / SDAnimatedImage
// (animatedImageFrameCount / animatedImageFrameAtIndex: / animatedImageDurationAtIndex:). Only real
// animation (2+ frames) is saved as video / GIF; a still is reported, never passed off as a video.
NSArray<UIImage *> *CLDFramesOfImage(id img, NSArray<NSNumber *> **delays) {
    if (!img) return nil;
    if ([img isKindOfClass:UIImage.class] && ((UIImage *)img).images.count > 1) {
        NSArray *imgs = ((UIImage *)img).images;
        NSTimeInterval dur = ((UIImage *)img).duration;
        NSMutableArray *ds = [NSMutableArray array];
        for (NSUInteger i = 0; i < imgs.count; i++) [ds addObject:@(dur > 0 ? dur / imgs.count : 0.08)];
        if (delays) *delays = ds;
        return imgs;
    }
    NSUInteger n = 0;
    SEL cntA = NSSelectorFromString(@"animatedImageFrameCount"), cntB = NSSelectorFromString(@"frameCount");
    SEL atA = NSSelectorFromString(@"animatedImageFrameAtIndex:"), atB = NSSelectorFromString(@"frameAtIndex:");
    SEL durA = NSSelectorFromString(@"animatedImageDurationAtIndex:");
    BOOL yy = [img respondsToSelector:cntA] && [img respondsToSelector:atA];
    if (yy) n = ((NSUInteger (*)(id, SEL))objc_msgSend)(img, cntA);
    else if ([img respondsToSelector:cntB] && [img respondsToSelector:atB]) n = ((NSUInteger (*)(id, SEL))objc_msgSend)(img, cntB);
    if (n < 2) return nil;
    double total = 0;
    if (!yy) {
        id durObj = CLDSafeKV(img, @"allFramesDuration");
        if ([durObj respondsToSelector:@selector(doubleValue)]) total = [durObj doubleValue];
    }
    NSMutableArray *frames = [NSMutableArray array], *ds = [NSMutableArray array];
    for (NSUInteger i = 0; i < MIN(n, (NSUInteger)600); i++) {
        @autoreleasepool {
            id f = ((id (*)(id, SEL, NSUInteger))objc_msgSend)(img, yy ? atA : atB, i);
            UIImage *fi = [f isKindOfClass:UIImage.class] ? f : nil;
            double d = 0;
            if (yy && [img respondsToSelector:durA]) d = ((NSTimeInterval (*)(id, SEL, NSUInteger))objc_msgSend)(img, durA, i);
            if (!fi && f) {
                fi = CLDSafeKV(f, @"image");
                id dur = CLDSafeKV(f, @"duration");
                if ([dur respondsToSelector:@selector(doubleValue)]) d = [dur doubleValue];
                if (d <= 0) {
                    id del = CLDSafeKV(f, @"delay");
                    if ([del respondsToSelector:@selector(doubleValue)]) d = [del doubleValue];
                }
            }
            if (![fi isKindOfClass:UIImage.class]) continue;
            [frames addObject:fi];
            [ds addObject:@(d > 0.005 ? d : (total > 0 ? total / n : 0.08))];
        }
    }
    if (delays) *delays = ds;
    return frames.count > 1 ? frames : nil;
}

// A file iOS can't animate: TikTok's own decoder (BDImage), then YYImage, if present.
static NSArray<UIImage *> *CLDDecoderFrames(NSData *d, NSArray<NSNumber *> **delays) {
    for (NSString *cn in @[@"BDImage", @"YYImage", @"SDAnimatedImage"]) {
        Class c = NSClassFromString(cn);
        if (!c || ![c respondsToSelector:@selector(imageWithData:)]) continue;
        id img = nil;
        @try { img = ((id (*)(id, SEL, NSData *))objc_msgSend)(c, @selector(imageWithData:), d); } @catch (__unused NSException *e) {}
        NSArray *f = CLDFramesOfImage(img, delays);
        if (f.count > 1) { CLDLog(@"sticker save: %lu frames via %@", (unsigned long)f.count, cn); return f; }
    }
    return nil;
}

typedef NS_ENUM(int, CLDStickerKind) { CLDStickerUnknown, CLDStickerVideo, CLDStickerGIF, CLDStickerImage };

static CLDStickerKind CLDSniff(NSData *d) {
    if (d.length < 12) return CLDStickerUnknown;
    const uint8_t *b = d.bytes;
    if (!memcmp(b + 4, "ftyp", 4)) {
        if (!memcmp(b + 8, "heic", 4) || !memcmp(b + 8, "heix", 4) || !memcmp(b + 8, "mif1", 4) ||
            !memcmp(b + 8, "msf1", 4) || !memcmp(b + 8, "avif", 4) || !memcmp(b + 8, "avis", 4)) {
            return CLDStickerImage;
        }
        return CLDStickerVideo;
    }
    if (!memcmp(b, "GIF8", 4)) return CLDStickerGIF;
    if (!memcmp(b, "\x89PNG", 4)) return CLDStickerImage;                          // PNG / APNG
    if (b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return CLDStickerImage;     // JPEG
    if (!memcmp(b, "RIFF", 4) && !memcmp(b + 8, "WEBP", 4)) return CLDStickerImage; // WebP
    return CLDStickerUnknown;
}

static NSURL *CLDTmp(NSString *ext) {
    NSString *safeExt = [ext isEqualToString:@"mp4"] ? @"mp4" : @"gif";
    return [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"sticker-%@.%@", NSUUID.UUID.UUIDString, safeExt]]];
}

// Frames + per-frame delays of an image file (one frame for a still picture).
static NSArray<UIImage *> *CLDImageFrames(NSData *d, NSArray<NSNumber *> **delays) {
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)d, NULL);
    if (!src) return nil;
    size_t n = MIN(CGImageSourceGetCount(src), (size_t)600);
    // Bound decoded frames (<= 180) and pixel dimension (<= 720 px) to prevent jetsam OOM on large animated stickers.
    size_t step = n > 180 ? (n + 179) / 180 : 1;
    NSDictionary *thumbOpts = @{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @720,
        (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
    };
    NSMutableArray *frames = [NSMutableArray array], *ds = [NSMutableArray array];
    for (size_t i = 0; i < n; i += step) {
        @autoreleasepool {
            CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, i, (__bridge CFDictionaryRef)thumbOpts);
            if (!cg) continue;
            [frames addObject:[UIImage imageWithCGImage:cg]];
            CGImageRelease(cg);
            double delay = 0.1;
            NSDictionary *p = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, i, NULL));
            for (NSString *k in @[(id)kCGImagePropertyGIFDictionary, (id)kCGImagePropertyPNGDictionary, @"{WebP}"]) {
                NSDictionary *sub = p[k];
                NSNumber *v = sub[@"UnclampedDelayTime"] ?: sub[@"DelayTime"];
                if ([v isKindOfClass:NSNumber.class] && v.doubleValue > 0.005) { delay = v.doubleValue; break; }
            }
            [ds addObject:@(delay * (double)step)];
        }
    }
    CFRelease(src);
    if (delays) *delays = ds;
    return frames;
}

static CVPixelBufferRef CLDPixelBuffer(UIImage *img, CGSize size) {
    CVPixelBufferRef pb = NULL;
    NSDictionary *attrs = @{(id)kCVPixelBufferCGImageCompatibilityKey: @YES, (id)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES};
    if (CVPixelBufferCreate(kCFAllocatorDefault, (size_t)size.width, (size_t)size.height, kCVPixelFormatType_32ARGB,
                            (__bridge CFDictionaryRef)attrs, &pb) != kCVReturnSuccess) return NULL;
    CVPixelBufferLockBaseAddress(pb, 0);
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(pb), (size_t)size.width, (size_t)size.height, 8,
                                             CVPixelBufferGetBytesPerRow(pb), sp, kCGImageAlphaNoneSkipFirst);
    CGColorSpaceRelease(sp);
    if (ctx) {
        CGContextSetFillColorWithColor(ctx, UIColor.whiteColor.CGColor);   // stickers are transparent: a white card
        CGContextFillRect(ctx, CGRectMake(0, 0, size.width, size.height));
        if (img.CGImage) CGContextDrawImage(ctx, CGRectMake(0, 0, size.width, size.height), img.CGImage);
        CGContextRelease(ctx);
    }
    CVPixelBufferUnlockBaseAddress(pb, 0);
    return pb;
}

// Image frames → MP4 (even dimensions, ≤ 720 px; a still picture becomes a 3 s clip).
static void CLDFramesToMP4(NSArray<UIImage *> *frames, NSArray<NSNumber *> *delays, void (^done)(NSURL *)) {
    if (!frames.count) { if (done) done(nil); return; }
    CGSize s = frames.firstObject.size;
    if (s.width <= 0 || s.height <= 0) { if (done) done(nil); return; }
    CGFloat k = MIN(1.0, 720.0 / MAX(s.width, s.height));
    CGSize size = CGSizeMake(MAX(16, floor(s.width * k / 2) * 2), MAX(16, floor(s.height * k / 2) * 2));
    NSURL *out = CLDTmp(@"mp4");
    NSError *err = nil;
    AVAssetWriter *w = [AVAssetWriter assetWriterWithURL:out fileType:AVFileTypeMPEG4 error:&err];
    if (!w) { if (done) done(nil); return; }
    AVAssetWriterInput *in = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecTypeH264, AVVideoWidthKey: @(size.width), AVVideoHeightKey: @(size.height) }];
    AVAssetWriterInputPixelBufferAdaptor *ad = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:in sourcePixelBufferAttributes:nil];
    [w addInput:in];
    if (![w startWriting]) { [NSFileManager.defaultManager removeItemAtURL:out error:nil]; if (done) done(nil); return; }
    [w startSessionAtSourceTime:kCMTimeZero];
    double t = 0;
    NSArray *useFrames = frames.count == 1 ? @[frames[0], frames[0]] : frames;
    NSArray *useDelays = frames.count == 1 ? @[@1.5, @1.5] : delays;
    // Loop short animations up to ~3 s, like they play in the app.
    double one = 0;
    for (NSNumber *dl in useDelays) one += dl.doubleValue;
    int loops = one > 0 ? MAX(1, MIN(10, (int)ceil(3.0 / one))) : 1;
    BOOL aborted = NO;
    for (int l = 0; l < loops && !aborted; l++) {
        for (NSUInteger i = 0; i < useFrames.count; i++) {
            int waitTicks = 0;
            while (!in.readyForMoreMediaData && waitTicks++ < 5000) {
                if (w.status == AVAssetWriterStatusFailed || w.status == AVAssetWriterStatusCancelled) break;
                usleep(2000);
            }
            if (!in.readyForMoreMediaData || w.status == AVAssetWriterStatusFailed || w.status == AVAssetWriterStatusCancelled) { aborted = YES; break; }
            CVPixelBufferRef pb = CLDPixelBuffer(useFrames[i], size);
            if (pb) {
                BOOL okAppend = [ad appendPixelBuffer:pb withPresentationTime:CMTimeMakeWithSeconds(t, 600)];
                CVPixelBufferRelease(pb);
                if (!okAppend) { aborted = YES; break; }
            }
            double step = (i < useDelays.count) ? [useDelays[i] doubleValue] : 0.1;
            t += MAX(step, 1.0 / 60.0);
        }
    }
    if (aborted || w.status != AVAssetWriterStatusWriting) {
        [NSFileManager.defaultManager removeItemAtURL:out error:nil];
        if (done) done(nil);
        return;
    }
    @try {
        [in markAsFinished];
        [w endSessionAtSourceTime:CMTimeMakeWithSeconds(t, 600)];
        [w finishWritingWithCompletionHandler:^{
            BOOL ok = (w.status == AVAssetWriterStatusCompleted);
            if (!ok) [NSFileManager.defaultManager removeItemAtURL:out error:nil];
            if (done) done(ok ? out : nil);
        }];
    } @catch (__unused NSException *e) {
        [NSFileManager.defaultManager removeItemAtURL:out error:nil];
        if (done) done(nil);
    }
}

// Video → GIF (≤ 15 fps, ≤ 480 px, ≤ 10 s).
static NSURL *CLDVideoToGIF(NSURL *video) {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:video options:nil];
    double dur = MIN(10.0, CMTimeGetSeconds(asset.duration));
    if (!(dur > 0)) return nil;
    AVAssetImageGenerator *gen = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
    gen.appliesPreferredTrackTransform = YES;
    gen.maximumSize = CGSizeMake(480, 480);
    gen.requestedTimeToleranceBefore = gen.requestedTimeToleranceAfter = CMTimeMakeWithSeconds(0.03, 600);
    double fps = 15;
    size_t n = MAX(1, (size_t)(dur * fps));
    NSURL *out = CLDTmp(@"gif");
    CGImageDestinationRef dst = CGImageDestinationCreateWithURL((__bridge CFURLRef)out, (__bridge CFStringRef)UTTypeGIF.identifier, n, NULL);
    if (!dst) return nil;
    CGImageDestinationSetProperties(dst, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFLoopCount: @0}});
    NSDictionary *fp = @{(id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFDelayTime: @(1.0 / fps)}};
    size_t added = 0;
    for (size_t i = 0; i < n; i++) {
        CGImageRef cg = [gen copyCGImageAtTime:CMTimeMakeWithSeconds(i / fps, 600) actualTime:NULL error:nil];
        if (!cg) continue;
        CGImageDestinationAddImage(dst, cg, (__bridge CFDictionaryRef)fp);
        CGImageRelease(cg);
        added++;
    }
    BOOL ok = added && CGImageDestinationFinalize(dst);
    CFRelease(dst);
    if (!ok) [NSFileManager.defaultManager removeItemAtURL:out error:nil];
    return ok ? out : nil;
}

// Image frames → GIF.
static NSURL *CLDFramesToGIF(NSArray<UIImage *> *frames, NSArray<NSNumber *> *delays) {
    if (!frames.count) return nil;
    NSURL *out = CLDTmp(@"gif");
    CGImageDestinationRef dst = CGImageDestinationCreateWithURL((__bridge CFURLRef)out, (__bridge CFStringRef)UTTypeGIF.identifier, frames.count, NULL);
    if (!dst) return nil;
    CGImageDestinationSetProperties(dst, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFLoopCount: @0}});
    size_t added = 0;
    for (NSUInteger i = 0; i < frames.count; i++) {
        CGImageRef cg = frames[i].CGImage;
        if (!cg) continue;
        double d = i < delays.count ? delays[i].doubleValue : 0.1;
        CGImageDestinationAddImage(dst, cg, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFDelayTime: @(d)}});
        added++;
    }
    BOOL ok = added && CGImageDestinationFinalize(dst);
    CFRelease(dst);
    if (!ok) [NSFileManager.defaultManager removeItemAtURL:out error:nil];
    return ok ? out : nil;
}

static void CLDToPhotos(NSURL *file, BOOL video, void (^done)(BOOL)) {
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
        if (st == PHAuthorizationStatusDenied) {
            [NSFileManager.defaultManager removeItemAtURL:file error:nil];
            if (done) done(NO);
            return;
        }
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            PHAssetCreationRequest *r = [PHAssetCreationRequest creationRequestForAsset];
            [r addResourceWithType:video ? PHAssetResourceTypeVideo : PHAssetResourceTypePhoto fileURL:file options:nil];
        } completionHandler:^(BOOL ok, NSError *e) {
            [NSFileManager.defaultManager removeItemAtURL:file error:nil];
            if (!ok) CLDLog(@"sticker save: %@", e);
            if (done) done(ok);
        }];
    }];
}

static BOOL CLDIsAllowedLocalCacheFile(NSURL *url) {
    if (!url.isFileURL) return NO;
    NSString *p = url.URLByResolvingSymlinksInPath.path;
    if (!p.length) return NO;
    NSArray<NSString *> *roots = @[
        NSTemporaryDirectory() ?: @"",
        NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: @"",
        NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject ?: @"",
    ];
    for (NSString *r in roots) {
        if (!r.length) continue;
        NSString *real = [NSURL fileURLWithPath:r].URLByResolvingSymlinksInPath.path;
        if (!real.length) continue;
        if (![real hasSuffix:@"/"]) real = [real stringByAppendingString:@"/"];
        if ([p hasPrefix:real]) return YES;
    }
    return NO;
}

// asVideo: MP4 to Photos; else a GIF (Photos keeps it animated).
void CLDStickerSave(NSURL *url, BOOL asVideo, void (^done)(BOOL ok)) {
    void (^finish)(BOOL) = ^(BOOL ok) { dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(ok); }); };
    if (!url) { finish(NO); return; }
    static const NSUInteger kMaxStickerBytes = 25U * 1024 * 1024;
    void (^handle)(NSData *, NSURLResponse *, NSError *) = ^(NSData *data, NSURLResponse *r, NSError *e) {
        @autoreleasepool {
            if (r) {
                NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
                if (e || code < 200 || code >= 300) { finish(NO); return; }
            }
            if (!data.length || data.length > kMaxStickerBytes) { finish(NO); return; }
            CLDStickerKind kind = CLDSniff(data);
            CLDLog(@"sticker save: %lu bytes, kind %d, as %@", (unsigned long)data.length, kind, asVideo ? @"video" : @"gif");
            if (kind == CLDStickerUnknown) { finish(NO); return; }
            if (kind == CLDStickerVideo) {
                NSURL *mp4 = CLDTmp(@"mp4");
                if (![data writeToURL:mp4 atomically:YES]) { finish(NO); return; }
                if (asVideo) { CLDToPhotos(mp4, YES, finish); return; }
                NSURL *gif = CLDVideoToGIF(mp4);
                [NSFileManager.defaultManager removeItemAtURL:mp4 error:nil];
                if (!gif) { finish(NO); return; }
                CLDToPhotos(gif, NO, finish);
                return;
            }
            if (kind == CLDStickerGIF && !asVideo) {
                NSURL *gif = CLDTmp(@"gif");
                if (![data writeToURL:gif atomically:YES]) { finish(NO); return; }
                CLDToPhotos(gif, NO, finish);
                return;
            }
            NSArray<NSNumber *> *delays = nil;
            NSArray<UIImage *> *frames = CLDImageFrames(data, &delays);
            if (frames.count < 2) {
                NSArray<NSNumber *> *d2 = nil;
                NSArray *f2 = CLDDecoderFrames(data, &d2);
                if (f2.count > 1) { frames = f2; delays = d2; }
            }
            CLDLog(@"sticker save: %lu frames in the file", (unsigned long)frames.count);
            if (frames.count < 2) { finish(NO); return; }   // a still: not passed off as a video
            if (!asVideo) {
                NSURL *gif = CLDFramesToGIF(frames, delays);
                if (!gif) { finish(NO); return; }
                CLDToPhotos(gif, NO, finish);
                return;
            }
            CLDFramesToMP4(frames, delays, ^(NSURL *mp4) {
                if (!mp4) { finish(NO); return; }
                CLDToPhotos(mp4, YES, finish);
            });
        }
    };
    // A video sticker's own player file (0.46) is local: only read from sandbox tmp/Caches.
    if (url.isFileURL) {
        if (!CLDIsAllowedLocalCacheFile(url)) { finish(NO); return; }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            unsigned long long sz = [[NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil] fileSize];
            if (sz == 0 || sz > kMaxStickerBytes) { finish(NO); return; }
            handle([NSData dataWithContentsOfURL:url], nil, nil);
        });
        return;
    }
    NSURL *reqURL = url;
    if ([reqURL.scheme.lowercaseString isEqualToString:@"http"]) {
        NSURLComponents *c = [NSURLComponents componentsWithURL:reqURL resolvingAgainstBaseURL:NO];
        c.scheme = @"https";
        reqURL = c.URL;
    }
    if (!CLDIsSafeHTTPSURL(reqURL)) { finish(NO); return; }
    NSURLRequest *req = [NSURLRequest requestWithURL:reqURL cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:20.0];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:handle] resume];
}

// 0.83 (owner: «видео стикеры в комментариях качаются как фото»): TikTok shows them with its own
// animated-image view (BDImageView + BDImage, its own decoder) — no AVPlayer, and the model's file is
// often only the still. The frames the view is ANIMATING are saved instead, as a video or a GIF.
void CLDStickerSaveFrames(NSArray<UIImage *> *frames, NSArray<NSNumber *> *delays, BOOL asVideo, void (^done)(BOOL ok)) {
    void (^finish)(BOOL) = ^(BOOL ok) { dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(ok); }); };
    if (frames.count < 2) { finish(NO); return; }
    CLDLog(@"sticker save: %lu animated frames from the view, as %@", (unsigned long)frames.count, asVideo ? @"video" : @"gif");
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            if (!asVideo) {
                NSURL *gif = CLDFramesToGIF(frames, delays);
                if (!gif) { finish(NO); return; }
                CLDToPhotos(gif, NO, finish);
                return;
            }
            CLDFramesToMP4(frames, delays, ^(NSURL *mp4) {
                if (!mp4) { finish(NO); return; }
                CLDToPhotos(mp4, YES, finish);
            });
        }
    });
}
