// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Пропуск по фразам» by speech (2.1.7, owner: «пропуск рекламы не работает, добавь к нему так же пропуск по фразам»).
// The user's phrases are looked for in TikTok's captions (CLDSponsorSkip.x, an exact block) and, with «Слушать речь» on,
// in the speech of the video itself: the sound the player decodes (CLDSponsorAudio.m) goes to Apple's speech
// recogniser ON THE PHONE (requiresOnDeviceRecognition — nothing leaves the device; where the phone has no on-device
// recogniser for the language, the listener does not run at all). A phrase heard → the hit handler (main queue).
// One recognition request per video, renewed every 50 s and on a new video.
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <Speech/Speech.h>
#import "CLDLogger.h"

size_t CLDSponsorAudioRead(uint64_t *cursor, float *out, size_t max, uint32_t *rate);
void CLDSponsorAudioFlushSpeech(uint64_t *cursor);
void CLDSponsorAudioWantSpeech(BOOL on);

static SFSpeechRecognizer *gRec;
static SFSpeechAudioBufferRecognitionRequest *gReq;
static SFSpeechRecognitionTask *gTask;
static dispatch_source_t gFeed;
static uint64_t gCursor;
static uint32_t gRate;
static CFAbsoluteTime gReqAt;
static NSArray<NSString *> *gPhrases;
static NSMutableDictionary<NSString *, NSNumber *> *gSeen;   // phrase → times already acted on in this request
static void (^gHit)(NSString *phrase);
static BOOL gOn;
static BOOL gWantOn;
static CFAbsoluteTime gSpeechQuietUntil;

static NSString *CLDSpFold(NSString *s) {
    s = [s.lowercaseString stringByReplacingOccurrencesOfString:@"ё" withString:@"е"];
    NSMutableString *o = [NSMutableString string];
    __block BOOL space = NO;
    [s enumerateSubstringsInRange:NSMakeRange(0, s.length) options:NSStringEnumerationByComposedCharacterSequences usingBlock:^(NSString *ch, __unused NSRange r, __unused NSRange e, __unused BOOL *stop) {
        BOOL letter = [ch rangeOfCharacterFromSet:NSCharacterSet.alphanumericCharacterSet].location != NSNotFound;
        if (letter) { [o appendString:ch]; space = NO; }
        else if (!space && o.length) { [o appendString:@" "]; space = YES; }
    }];
    return [o stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
}

static NSUInteger CLDSpCount(NSString *text, NSString *phrase) {
    if (!text.length || !phrase.length) return 0;
    NSString *hay = [NSString stringWithFormat:@" %@ ", text];
    NSString *ndl = [NSString stringWithFormat:@" %@ ", phrase];
    NSUInteger n = 0;
    NSRange r = NSMakeRange(0, hay.length);
    while (r.length >= ndl.length) {
        NSRange f = [hay rangeOfString:ndl options:0 range:r];
        if (f.location == NSNotFound) break;
        n++;
        NSUInteger nextLoc = NSMaxRange(f) - 1;
        r = NSMakeRange(nextLoc, hay.length - nextLoc);
    }
    return n;
}

static void CLDSpStopRequest(void) {
    [gTask cancel];
    gTask = nil;
    [gReq endAudio];
    gReq = nil;
}

static void CLDSpStartRequest(void) {
    CLDSpStopRequest();
    if (!gOn || !gRec.isAvailable) return;
    SFSpeechAudioBufferRecognitionRequest *req = [SFSpeechAudioBufferRecognitionRequest new];
    req.shouldReportPartialResults = YES;
    req.requiresOnDeviceRecognition = YES;   // Guarantee audio never leaves the device.
    if ([req respondsToSelector:NSSelectorFromString(@"setAddsPunctuation:")]) [req setValue:@NO forKey:@"addsPunctuation"];   // iOS 16+
    gReq = req;
    gReqAt = CFAbsoluteTimeGetCurrent();
    gSeen = [NSMutableDictionary dictionary];
    gTask = [gRec recognitionTaskWithRequest:req resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
        if (result) {
            NSString *text = CLDSpFold(result.bestTranscription.formattedString ?: @"");
            dispatch_async(dispatch_get_main_queue(), ^{
                if (gReq != req || CFAbsoluteTimeGetCurrent() < gSpeechQuietUntil) return;
                for (NSString *p in gPhrases) {
                    NSUInteger c = CLDSpCount(text, p);
                    if (c > gSeen[p].unsignedIntegerValue) {
                        gSeen[p] = @(c);
                        static int logged; if (logged++ < 10) CLDLog(@"sponsor phrase: heard «%@»", p);
                        void (^hit)(NSString *) = gHit;
                        if (hit) hit(p);
                    }
                }
            });
        }
        if (error || result.isFinal) {
            if (error) { static int e; if (e++ < 3) CLDLog(@"sponsor phrase: recogniser stopped (%@)", error.localizedDescription); }
            dispatch_async(dispatch_get_main_queue(), ^{ if (gReq == req) { gReq = nil; gTask = nil; } });
        }
    }];
}

static void CLDSpFeed(void) {
    if (!gOn) return;
    if (CFAbsoluteTimeGetCurrent() < gSpeechQuietUntil) {
        CLDSponsorAudioFlushSpeech(&gCursor);
        return;
    }
    static float buf[16384];
    uint32_t rate = 0;
    size_t n = CLDSponsorAudioRead(&gCursor, buf, sizeof buf / sizeof buf[0], &rate);
    if (!n || rate < 8000 || rate > 192000) return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (rate != gRate || (!gReq && now - gReqAt > 1.0) || (gReq && now - gReqAt > 50)) { gRate = rate; CLDSpStartRequest(); gReqAt = now; }
    if (!gReq) return;
    AVAudioFormat *fmt = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:rate channels:1 interleaved:NO];
    if (!fmt) return;
    AVAudioPCMBuffer *pcm = [[AVAudioPCMBuffer alloc] initWithPCMFormat:fmt frameCapacity:(AVAudioFrameCount)n];
    if (!pcm || !pcm.floatChannelData || !pcm.floatChannelData[0]) return;
    memcpy(pcm.floatChannelData[0], buf, n * sizeof(float));
    pcm.frameLength = (AVAudioFrameCount)n;
    [gReq appendAudioPCMBuffer:pcm];
}

// Pick best available on-device recognizer across RU / UK / EN (ТЗ §4.3: never uses microphone, 100% offline).
static SFSpeechRecognizer *CLDPickOnDeviceRecognizer(NSArray<NSString *> *phrases) {
    BOOL hasUk = NO, hasCyr = NO;
    for (NSString *p in phrases) {
        if ([p rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"іїєґІЇЄҐ"]].location != NSNotFound) hasUk = YES;
        if ([p rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0x400, 0x100)]].location != NSNotFound) hasCyr = YES;
    }
    NSArray<NSString *> *order = hasUk ? @[@"uk-UA", @"ru-RU", @"en-US"] : (hasCyr || !phrases.count ? @[@"ru-RU", @"uk-UA", @"en-US"] : @[@"en-US", @"ru-RU", @"uk-UA"]);
    for (NSString *loc in order) {
        SFSpeechRecognizer *r = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:loc]];
        if (r && r.supportsOnDeviceRecognition) return r;
    }
    return nil;
}

// Whether this phone can listen for these phrases without the network (the menu says so).
BOOL CLDSponsorSpeechPossible(NSArray<NSString *> *phrases) {
    return CLDPickOnDeviceRecognizer(phrases) != nil;
}

// Starts / stops the listener (main queue). `phrases` as the user wrote them.
void CLDSponsorSpeechRun(BOOL on, NSArray<NSString *> *phrases, void (^onHit)(NSString *phrase)) {
    gWantOn = on;
    NSMutableArray *folded = [NSMutableArray array];
    for (NSString *p in phrases) { NSString *f = CLDSpFold(p); if (f.length >= 3) [folded addObject:f]; }
    gPhrases = folded;
    gHit = [onHit copy];
    if (on && folded.count) {
        SFSpeechRecognizer *r = CLDPickOnDeviceRecognizer(folded);
        if (!r) {
            CLDLog(@"sponsor phrase: no on-device recogniser (ru/uk/en) on this phone, listener off");
            on = NO;
        } else {
            gRec = r;
            SFSpeechRecognizerAuthorizationStatus st = SFSpeechRecognizer.authorizationStatus;
            if (st == SFSpeechRecognizerAuthorizationStatusNotDetermined) {
                [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus s) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (!gWantOn) return;
                        if (s == SFSpeechRecognizerAuthorizationStatusAuthorized) CLDSponsorSpeechRun(YES, phrases, onHit);
                        else CLDLog(@"sponsor phrase: speech recognition not allowed");
                    });
                }];
                return;
            }
            if (st != SFSpeechRecognizerAuthorizationStatusAuthorized) { CLDLog(@"sponsor phrase: speech recognition not allowed"); on = NO; }
        }
    } else on = NO;
    gOn = on;
    CLDSponsorAudioWantSpeech(on);
    if (on && !gFeed) {
        gFeed = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_timer(gFeed, dispatch_time(DISPATCH_TIME_NOW, 0), (uint64_t)(0.12 * NSEC_PER_SEC), (uint64_t)(0.03 * NSEC_PER_SEC));
        dispatch_source_set_event_handler(gFeed, ^{ CLDSpFeed(); });
        dispatch_resume(gFeed);
        CLDLog(@"sponsor phrase: listening for %lu phrase(s) on the phone", (unsigned long)folded.count);
    } else if (!on) {
        if (gFeed) {
            dispatch_source_cancel(gFeed);
            gFeed = nil;
        }
        CLDSpStopRequest();
        gRec = nil;
        gHit = nil;
    }
}

// A new video: what was heard belongs to the old one.
void CLDSponsorSpeechNewVideo(void) {
    if (!gOn) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        gSpeechQuietUntil = 0;
        CLDSponsorAudioFlushSpeech(&gCursor);
        [gSeen removeAllObjects];
        CLDSpStartRequest();
    });
}

// After a SponsorBlock seek: discard buffered pre-seek ad audio and quiet speech triggers briefly.
void CLDSponsorSpeechAfterSeek(double quietSec) {
    if (!gOn) return;
    double q = MAX(0.3, MIN(5.0, quietSec));
    dispatch_async(dispatch_get_main_queue(), ^{
        gSpeechQuietUntil = CFAbsoluteTimeGetCurrent() + q;
        CLDSponsorAudioFlushSpeech(&gCursor);
        [gSeen removeAllObjects];
        CLDSpStopRequest();
    });
}
