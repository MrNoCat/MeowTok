// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
//
// Добавление треков из TikTok напрямую в плейлисты Яндекс Музыки и Spotify:
//   • Яндекс Музыка: встроенный вход в Яндекс ID (1 раз) → выбор/создание плейлиста →
//     скачивание аудио с TikTok + ID3v2.3 теги → прямая UGC-загрузка прямо в плейлист.
//   • Spotify: встроенный вход в Spotify (1 раз) → выбор плейлиста / «Любимые треки» →
//     прямое добавление трека через Spotify Web API в 1 нажатие (без файлов и без перекидывания).
//   • Долгое нажатие на любую кнопку открывает настройки (сменить плейлист, аккаунт, скачать MP3).
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDSafeKV.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDSheet.h"
#import "CLDDownloadHUD.h"
#import "CLDPickerHost.h"

static const void *kMusicFallbackVideoURLsKey = &kMusicFallbackVideoURLsKey;

static NSString *const kPrefSpotifyToken         = @"meowtok.music.spotifyToken";
static NSString *const kPrefSpotifyTokenExp      = @"meowtok.music.spotifyTokenExp";
static NSString *const kPrefSpotifyUID           = @"meowtok.music.spotifyUID";
static NSString *const kPrefSpotifyPlaylistID    = @"meowtok.music.spotifyPlaylistID";
static NSString *const kPrefSpotifyPlaylistTitle = @"meowtok.music.spotifyPlaylistTitle";
static NSString *const kSpotifyLikedPlaylistID   = @"__liked__";

static NSString *const kPrefYMToken         = @"meowtok.music.ymToken";
static NSString *const kPrefYMUID           = @"meowtok.music.ymUID";
static NSString *const kPrefYMCookie        = @"meowtok.music.ymCookie";
static NSString *const kPrefYMPlaylistKind  = @"meowtok.music.ymPlaylistKind";
static NSString *const kPrefYMPlaylistTitle = @"meowtok.music.ymPlaylistTitle";

static NSString *const kDesktopSafariUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15";
static NSString *const kYMOAuthURL      = @"https://oauth.yandex.ru/authorize?response_type=token&client_id=23cabbbdc6cd418abb4b39c32c41195d";

static NSString *CLDMusicLoadSecret(NSString *key) {
    return CLDSecretMigrateFromDefaults(key, NSUserDefaults.standardUserDefaults, key);
}
static void CLDMusicSaveSecret(NSString *key, NSString *val) {
    if (!val.length) {
        CLDSecretDelete(key);
        [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
        return;
    }
    if (CLDSecretSet(key, val)) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    } else {
        [NSUserDefaults.standardUserDefaults setObject:val forKey:key];
    }
}
static void CLDMusicDeleteSecret(NSString *key) {
    CLDSecretDelete(key);
    [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
}
static BOOL CLDHostMatchesDomain(NSString *host, NSString *domain) {
    if (!host.length || !domain.length) return NO;
    NSString *h = [host.lowercaseString stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"."]];
    NSString *d = domain.lowercaseString;
    return [h isEqualToString:d] || [h hasSuffix:[@"." stringByAppendingString:d]];
}

#pragma mark - Helpers (Top VC, Query Encoding, Sanitizing)

static UIViewController *CLDMusicRootVC(void) {
    UIWindow *win = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *ws = (UIWindowScene *)s;
        if (ws.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ws.windows) {
            if (w.isKeyWindow && !w.hidden && w.rootViewController) { win = w; break; }
        }
        if (!win) {
            for (UIWindow *w in ws.windows) {
                if (!w.hidden && w.windowLevel == UIWindowLevelNormal && w.rootViewController) { win = w; break; }
            }
        }
        if (win) break;
    }
    return win.rootViewController;
}

static UIViewController *CLDMusicTopVC(void) {
    UIViewController *vc = CLDMusicRootVC();
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
        vc = vc.presentedViewController;
    }
    return vc;
}

static NSString *CLDEncodeQueryValue(NSString *s) {
    static NSCharacterSet *cs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *m = [NSCharacterSet.URLQueryAllowedCharacterSet mutableCopy];
        [m removeCharactersInString:@"&+=#?/%"];
        cs = [m copy];
    });
    return [s stringByAddingPercentEncodingWithAllowedCharacters:cs] ?: @"";
}

static NSString *CLDSanitizeFileStem(NSString *raw) {
    if (!raw.length) return @"TikTok Track";
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|\r\n\t"];
    NSArray<NSString *> *parts = [raw componentsSeparatedByCharactersInSet:bad];
    NSString *clean = [[parts componentsJoinedByString:@" "] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    while ([clean containsString:@"  "]) {
        clean = [clean stringByReplacingOccurrencesOfString:@"  " withString:@" "];
    }
    while ([clean hasPrefix:@"."]) clean = [clean substringFromIndex:1];
    if (clean.length > 90) {
        NSRange r = [clean rangeOfComposedCharacterSequenceAtIndex:90];
        NSUInteger cut = (r.location != NSNotFound) ? r.location : 90;
        clean = [[clean substringToIndex:cut] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    }
    return clean.length ? clean : @"TikTok Track";
}

#pragma mark - Track Metadata & Audio URL Extraction

static NSString *CLDCleanMusicPiece(NSString *raw) {
    if (![raw isKindOfClass:NSString.class]) return @"";
    NSString *s = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!s.length) return @"";
    NSArray<NSString *> *prefixes = @[
        @"Содержит:", @"содержит:", @"Contains:", @"contains:",
        @"Оригинальный звук -", @"оригинальный звук -", @"Оригинальный звук:", @"оригинальный звук:",
        @"Original sound -", @"original sound -", @"Original Sound -",
        @"Звук -", @"звук -",
    ];
    for (NSString *p in prefixes) {
        if ([s hasPrefix:p]) {
            s = [[s substringFromIndex:p.length] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        }
    }
    return s;
}

static BOOL CLDIsGenericOriginalTitle(NSString *s) {
    if (!s.length) return YES;
    NSString *lo = s.lowercaseString;
    return [lo isEqualToString:@"оригинальный звук"]
        || [lo isEqualToString:@"original sound"]
        || [lo isEqualToString:@"оригінальний звук"]
        || [lo isEqualToString:@"звук"]
        || [lo isEqualToString:@"sound"];
}

static NSString *CLDFirstNonEmpty(id obj, NSArray<NSString *> *keys) {
    if (!obj) return @"";
    for (NSString *k in keys) {
        id v = CLDSafeKV(obj, k);
        if ([v isKindOfClass:NSString.class]) {
            NSString *c = CLDCleanMusicPiece((NSString *)v);
            if (c.length) return c;
        }
    }
    return @"";
}

static void CLDExtractTrackMeta(id musicModel, NSString *fallbackTitle,
                                NSString **outTitle, NSString **outArtist, NSString **outFileStem) {
    NSString *title = @"";
    NSString *artist = @"";

    id pgc = musicModel ? CLDSafeKV(musicModel, @"matchedPGCSound") : nil;
    if (pgc) {
        title = CLDFirstNonEmpty(pgc, @[@"mixedTitle", @"title", @"musicName", @"songTitle"]);
        artist = CLDFirstNonEmpty(pgc, @[@"mixedAuthor", @"author", @"authorName", @"artistName"]);
    }
    if (!title.length && musicModel) {
        title = CLDFirstNonEmpty(musicModel, @[@"musicShowName", @"title", @"musicName", @"UGCMusicTitle"]);
    }
    if (!artist.length && musicModel) {
        artist = CLDFirstNonEmpty(musicModel, @[@"authorShowName", @"authorName", @"ownerNickname"]);
    }
    if (!title.length && fallbackTitle.length) {
        title = CLDCleanMusicPiece(fallbackTitle);
    }

    // For «Оригинальный звук» by «Пожиратель вселенных 1000-7», use the author as the track title
    // so files don't collide as «Оригинальный звук.mp3».
    NSString *finalTitle = title;
    NSString *finalArtist = artist;
    if (CLDIsGenericOriginalTitle(finalTitle) && finalArtist.length) {
        finalTitle = finalArtist;
        finalArtist = @"TikTok";
    }
    if (!finalTitle.length) finalTitle = @"TikTok Sound";
    if (!finalArtist.length) finalArtist = @"TikTok";

    NSString *stem = finalTitle;
    if (finalArtist.length && ![finalArtist isEqualToString:@"TikTok"]
        && [finalTitle.lowercaseString rangeOfString:finalArtist.lowercaseString].location == NSNotFound) {
        stem = [NSString stringWithFormat:@"%@ - %@", finalArtist, finalTitle];
    }
    stem = CLDSanitizeFileStem(stem);

    if (outTitle) *outTitle = finalTitle;
    if (outArtist) *outArtist = finalArtist;
    if (outFileStem) *outFileStem = stem;
}

static void CLDCollectURLsFromModel(id urlObj, NSMutableArray<NSURL *> *out, NSMutableSet<NSString *> *seen) {
    if (!urlObj) return;
    if ([urlObj isKindOfClass:NSURL.class]) {
        NSString *abs = [(NSURL *)urlObj absoluteString];
        if (abs.length && ([abs hasPrefix:@"http"] || [(NSURL *)urlObj isFileURL]) && ![seen containsObject:abs]) {
            [seen addObject:abs];
            [out addObject:(NSURL *)urlObj];
        }
        return;
    }
    if ([urlObj isKindOfClass:NSString.class]) {
        NSString *s = (NSString *)urlObj;
        if ([s hasPrefix:@"http"] && ![seen containsObject:s]) {
            NSURL *u = [NSURL URLWithString:s];
            if (u) { [seen addObject:s]; [out addObject:u]; }
        }
        return;
    }
    for (NSString *k in @[@"originURLList", @"URLList", @"urlList"]) {
        id arr = CLDSafeKV(urlObj, k);
        if (![arr isKindOfClass:NSArray.class]) continue;
        for (id item in (NSArray *)arr) {
            if ([item isKindOfClass:NSString.class]) {
                NSString *s = (NSString *)item;
                if ([s hasPrefix:@"http"] && ![seen containsObject:s]) {
                    NSURL *u = [NSURL URLWithString:s];
                    if (u) { [seen addObject:s]; [out addObject:u]; }
                }
            }
        }
    }
}

static NSArray<NSURL *> *CLDExtractAudioURLs(id musicModel, id aweme) {
    NSMutableArray<NSURL *> *audio = [NSMutableArray array];
    NSMutableArray<NSURL *> *video = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];

    NSArray *musicObjs = musicModel ? @[musicModel] : @[];
    id awMusic = aweme ? CLDSafeKV(aweme, @"music") : nil;
    if (awMusic && awMusic != musicModel) musicObjs = [musicObjs arrayByAddingObject:awMusic];

    for (id m in musicObjs) {
        for (NSString *k in @[@"playURL", @"playUrl", @"strongBeatURL", @"audioTrack", @"localURL", @"loaclAssetUrl"]) {
            CLDCollectURLsFromModel(CLDSafeKV(m, k), audio, seen);
        }
        id pgc = CLDSafeKV(m, @"matchedPGCSound");
        if (pgc) {
            for (NSString *k in @[@"playURL", @"playUrl", @"audioTrack"]) {
                CLDCollectURLsFromModel(CLDSafeKV(pgc, k), audio, seen);
            }
        }
    }

    // Prefer direct .mp3 URLs first (ideal for both Yandex Music UGC and Spotify Local Files)
    [audio sortUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        BOOL aMP3 = [a.absoluteString.lowercaseString containsString:@".mp3"];
        BOOL bMP3 = [b.absoluteString.lowercaseString containsString:@".mp3"];
        if (aMP3 != bMP3) return aMP3 ? NSOrderedAscending : NSOrderedDescending;
        BOOL aFile = a.isFileURL, bFile = b.isFileURL;
        if (aFile != bFile) return aFile ? NSOrderedAscending : NSOrderedDescending;
        return NSOrderedSame;
    }];

    // Fallback: extract audio from the video stream if music.playURL wasn't present
    id vid = aweme ? CLDSafeKV(aweme, @"video") : nil;
    if (vid) {
        for (NSString *k in @[@"playURL", @"h264URL", @"downloadNoWatermarkURL", @"playLowBitURL"]) {
            CLDCollectURLsFromModel(CLDSafeKV(vid, k), video, seen);
        }
    }
    if (!video.count && musicModel) {
        NSArray<NSURL *> *cachedVid = objc_getAssociatedObject(musicModel, kMusicFallbackVideoURLsKey);
        if ([cachedVid isKindOfClass:NSArray.class]) {
            for (NSURL *u in cachedVid) {
                if (u.absoluteString.length && ![seen containsObject:u.absoluteString]) {
                    [seen addObject:u.absoluteString];
                    [video addObject:u];
                }
            }
        }
    }

    [audio addObjectsFromArray:video];
    return audio;
}

id CLDMusicModelFromAweme(id aweme) {
    if (!aweme) return nil;
    id m = CLDSafeKV(aweme, @"music");
    if (m) {
        id vid = CLDSafeKV(aweme, @"video");
        if (vid) {
            NSMutableArray<NSURL *> *vurls = [NSMutableArray array];
            NSMutableSet<NSString *> *seen = [NSMutableSet set];
            for (NSString *k in @[@"playURL", @"h264URL", @"downloadNoWatermarkURL", @"playLowBitURL"]) {
                CLDCollectURLsFromModel(CLDSafeKV(vid, k), vurls, seen);
            }
            if (vurls.count) {
                objc_setAssociatedObject(m, kMusicFallbackVideoURLsKey, vurls, OBJC_ASSOCIATION_COPY_NONATOMIC);
            }
        }
    }
    return m;
}

NSString *CLDMusicDisplayTitleFromAweme(id aweme) {
    id m = CLDMusicModelFromAweme(aweme);
    if (!m) return @"";
    NSString *title = nil, *artist = nil;
    CLDExtractTrackMeta(m, nil, &title, &artist, nil);
    if (artist.length && ![artist isEqualToString:@"TikTok"] && ![title isEqualToString:artist]) {
        return [NSString stringWithFormat:@"%@ — %@", title, artist];
    }
    return title ?: @"";
}

#pragma mark - Minimal Valid ID3v2.3 Tagger (for MP3 Title + Artist)

static void CLDAppendID3TextFrame(NSMutableData *frames, const char *frameID, NSString *text) {
    if (!text.length) return;
    NSData *utf16 = [text dataUsingEncoding:NSUTF16LittleEndianStringEncoding];
    if (!utf16.length) return;
    // Frame payload: 1 byte encoding (0x01 = UTF-16 with BOM) + 2 bytes BOM (FF FE) + UTF-16LE bytes
    uint32_t payloadLen = (uint32_t)(1 + 2 + utf16.length);
    uint8_t header[10] = {
        (uint8_t)frameID[0], (uint8_t)frameID[1], (uint8_t)frameID[2], (uint8_t)frameID[3],
        (uint8_t)((payloadLen >> 24) & 0xFF), (uint8_t)((payloadLen >> 16) & 0xFF),
        (uint8_t)((payloadLen >> 8) & 0xFF),  (uint8_t)(payloadLen & 0xFF),
        0x00, 0x00
    };
    uint8_t prefix[3] = { 0x01, 0xFF, 0xFE };
    [frames appendBytes:header length:10];
    [frames appendBytes:prefix length:3];
    [frames appendData:utf16];
}

static NSData *CLDPrependID3v23IfNeeded(NSData *mp3Data, NSString *title, NSString *artist) {
    if (mp3Data.length < 4) return mp3Data;
    const uint8_t *b = (const uint8_t *)mp3Data.bytes;
    // Keep existing ID3 tags untouched if already present
    if (b[0] == 'I' && b[1] == 'D' && b[2] == '3') return mp3Data;
    NSMutableData *frames = [NSMutableData data];
    CLDAppendID3TextFrame(frames, "TIT2", title);
    CLDAppendID3TextFrame(frames, "TPE1", artist);
    if (!frames.length) return mp3Data;

    uint32_t sz = (uint32_t)frames.length;
    uint8_t hdr[10] = {
        'I', 'D', '3', 0x03, 0x00, 0x00,
        (uint8_t)((sz >> 21) & 0x7F),
        (uint8_t)((sz >> 14) & 0x7F),
        (uint8_t)((sz >> 7) & 0x7F),
        (uint8_t)(sz & 0x7F)
    };
    NSMutableData *out = [NSMutableData dataWithCapacity:10 + frames.length + mp3Data.length];
    [out appendBytes:hdr length:10];
    [out appendData:frames];
    [out appendData:mp3Data];
    return out;
}

#pragma mark - Audio Download & Extraction Pipeline

static NSString *CLDDetectAudioExt(NSData *data, NSURL *sourceURL, NSString *mimeType) {
    if (data.length >= 12) {
        const uint8_t *b = (const uint8_t *)data.bytes;
        if (b[0] == 'I' && b[1] == 'D' && b[2] == '3') return @"mp3";
        if (b[0] == 0xFF && (b[1] & 0xE0) == 0xE0) return @"mp3";
        if (b[4] == 'f' && b[5] == 't' && b[6] == 'y' && b[7] == 'p') return @"m4a";
        if (b[0] == 'O' && b[1] == 'g' && b[2] == 'g' && b[3] == 'S') return @"ogg";
        if (b[0] == 'f' && b[1] == 'L' && b[2] == 'a' && b[3] == 'C') return @"flac";
        if (b[0] == 'R' && b[1] == 'I' && b[2] == 'F' && b[3] == 'F') return @"wav";
    }
    NSString *lo = [NSString stringWithFormat:@"%@ %@", sourceURL.absoluteString ?: @"", mimeType ?: @""].lowercaseString;
    if ([lo containsString:@"mpeg"] || [lo containsString:@".mp3"]) return @"mp3";
    if ([lo containsString:@"mp4"] || [lo containsString:@"m4a"] || [lo containsString:@"aac"]) return @"m4a";
    return @"mp3";
}

static NSURL *CLDMusicTempDir(void) {
    NSURL *dir = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"meowtok_music"] isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static BOOL CLDMusicIsAllowedLocalFile(NSURL *u) {
    if (!u.isFileURL) return NO;
    NSString *rp = u.URLByResolvingSymlinksInPath.path;
    if (!rp.length) return NO;
    NSString *tmp = [NSURL fileURLWithPath:NSTemporaryDirectory()].URLByResolvingSymlinksInPath.path;
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    NSString *rc = caches ? [NSURL fileURLWithPath:caches].URLByResolvingSymlinksInPath.path : nil;
    if (tmp.length && ![tmp hasSuffix:@"/"]) tmp = [tmp stringByAppendingString:@"/"];
    if (rc.length && ![rc hasSuffix:@"/"]) rc = [rc stringByAppendingString:@"/"];
    return (tmp.length && [rp hasPrefix:tmp]) || (rc.length && [rp hasPrefix:rc]);
}

static void CLDFinalizeDownloadedFile(NSURL *rawFile, NSURL *sourceURL, NSString *mimeType,
                                      NSString *title, NSString *artist, NSString *fileStem,
                                      void (^completion)(NSURL *fileURL, NSString *errMsg)) {
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingFromURL:rawFile error:nil];
    NSData *head = fh ? [fh readDataOfLength:32] : nil;
    [fh closeFile];
    NSString *ext = CLDDetectAudioExt(head, sourceURL, mimeType);
    NSURL *dir = CLDMusicTempDir();

    if ([ext isEqualToString:@"mp3"]) {
        NSData *rawData = [NSData dataWithContentsOfURL:rawFile options:NSDataReadingMappedIfSafe error:nil];
        [NSFileManager.defaultManager removeItemAtURL:rawFile error:nil];
        if (!rawData.length) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, CLDL(@"Не удалось сохранить аудио")); });
            return;
        }
        NSData *tagged = CLDPrependID3v23IfNeeded(rawData, title, artist);
        NSURL *dest = [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"%@.mp3", fileStem]];
        [NSFileManager.defaultManager removeItemAtURL:dest error:nil];
        NSError *wErr = nil;
        if ([tagged writeToURL:dest options:NSDataWritingAtomic error:&wErr]) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(dest, nil); });
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, wErr.localizedDescription ?: CLDL(@"Не удалось сохранить аудио")); });
        }
        return;
    }

    NSURL *workRaw = [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"%@_raw_%@.%@", fileStem, NSUUID.UUID.UUIDString, ext]];
    [NSFileManager.defaultManager removeItemAtURL:workRaw error:nil];
    NSError *mErr = nil;
    if (![NSFileManager.defaultManager moveItemAtURL:rawFile toURL:workRaw error:&mErr]) {
        [NSFileManager.defaultManager removeItemAtURL:rawFile error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, mErr.localizedDescription ?: CLDL(@"Не удалось сохранить аудио")); });
        return;
    }

    if ([ext isEqualToString:@"m4a"]) {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:workRaw options:nil];
        NSArray<AVAssetTrack *> *audioTracks = [asset tracksWithMediaType:AVMediaTypeAudio];
        if (audioTracks.count > 0) {
            AVAssetExportSession *exp = [AVAssetExportSession exportSessionWithAsset:asset presetName:AVAssetExportPresetAppleM4A];
            if (exp) {
                NSURL *dest = [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"%@.m4a", fileStem]];
                [NSFileManager.defaultManager removeItemAtURL:dest error:nil];
                exp.outputURL = dest;
                exp.outputFileType = AVFileTypeAppleM4A;
                NSMutableArray<AVMetadataItem *> *meta = [NSMutableArray array];
                if (title.length) {
                    AVMutableMetadataItem *it = [AVMutableMetadataItem metadataItem];
                    it.keySpace = AVMetadataKeySpaceCommon;
                    it.key = AVMetadataCommonKeyTitle;
                    it.value = title;
                    [meta addObject:it];
                }
                if (artist.length) {
                    AVMutableMetadataItem *it = [AVMutableMetadataItem metadataItem];
                    it.keySpace = AVMetadataKeySpaceCommon;
                    it.key = AVMetadataCommonKeyArtist;
                    it.value = artist;
                    [meta addObject:it];
                }
                exp.metadata = meta;
                [exp exportAsynchronouslyWithCompletionHandler:^{
                    if (exp.status == AVAssetExportSessionStatusCompleted) {
                        [NSFileManager.defaultManager removeItemAtURL:workRaw error:nil];
                        dispatch_async(dispatch_get_main_queue(), ^{ completion(dest, nil); });
                    } else {
                        // Fallback: move workRaw directly without holding raw bytes in RAM
                        NSURL *fb = [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"%@.m4a", fileStem]];
                        [NSFileManager.defaultManager removeItemAtURL:fb error:nil];
                        [NSFileManager.defaultManager moveItemAtURL:workRaw toURL:fb error:nil];
                        dispatch_async(dispatch_get_main_queue(), ^{ completion(fb, nil); });
                    }
                }];
                return;
            }
        }
    }

    NSURL *dest = [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", fileStem, ext]];
    [NSFileManager.defaultManager removeItemAtURL:dest error:nil];
    [NSFileManager.defaultManager moveItemAtURL:workRaw toURL:dest error:nil];
    dispatch_async(dispatch_get_main_queue(), ^{ completion(dest, nil); });
}

static const unsigned long long kCLDMusicMaxBytes = 50ULL * 1024ULL * 1024ULL;

static void CLDDownloadAudioFromURLList(NSArray<NSURL *> *urls, NSUInteger idx,
                                        NSString *title, NSString *artist, NSString *fileStem,
                                        CLDDownloadHUD *hud,
                                        void (^completion)(NSURL *fileURL, NSString *errMsg)) {
    if (idx >= urls.count) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(nil, CLDL(@"Не удалось скачать звук из TikTok"));
        });
        return;
    }
    NSURL *u = urls[idx];
    if (u.isFileURL) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            if (CLDMusicIsAllowedLocalFile(u)) {
                unsigned long long sz = [[NSFileManager.defaultManager attributesOfItemAtPath:u.path error:nil] fileSize];
                if (sz > 1024 && sz <= kCLDMusicMaxBytes) {
                    NSURL *staged = [CLDMusicTempDir() URLByAppendingPathComponent:[NSString stringWithFormat:@"local_%@.bin", NSUUID.UUID.UUIDString]];
                    [NSFileManager.defaultManager removeItemAtURL:staged error:nil];
                    if ([NSFileManager.defaultManager copyItemAtURL:u toURL:staged error:nil]) {
                        CLDFinalizeDownloadedFile(staged, u, nil, title, artist, fileStem, completion);
                        return;
                    }
                }
            }
            CLDDownloadAudioFromURLList(urls, idx + 1, title, artist, fileStem, hud, completion);
        });
        return;
    }

    NSURL *safeURL = u;
    if ([safeURL.scheme.lowercaseString isEqualToString:@"http"]) {
        NSURLComponents *cc = [NSURLComponents componentsWithURL:safeURL resolvingAgainstBaseURL:NO];
        cc.scheme = @"https";
        if (cc.URL) safeURL = cc.URL;
    }
    if (!CLDIsSafeHTTPSURL(safeURL)) {
        CLDDownloadAudioFromURLList(urls, idx + 1, title, artist, fileStem, hud, completion);
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:safeURL];
    req.timeoutInterval = 25.0;
    [req setValue:@"TikTok 48.3.0 rv:483034 (iPhone; iOS 18.0; en_US) Cronet" forHTTPHeaderField:@"User-Agent"];
    [[NSURLSession.sharedSession downloadTaskWithRequest:req completionHandler:^(NSURL *loc, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        unsigned long long sz = loc ? [[NSFileManager.defaultManager attributesOfItemAtPath:loc.path error:nil] fileSize] : 0;
        if (!err && loc && code >= 200 && code < 300 && sz > 2048 && sz <= kCLDMusicMaxBytes &&
            (resp.expectedContentLength < 0 || (unsigned long long)resp.expectedContentLength <= kCLDMusicMaxBytes)) {
            NSURL *staged = [CLDMusicTempDir() URLByAppendingPathComponent:[NSString stringWithFormat:@"dl_%@.bin", NSUUID.UUID.UUIDString]];
            [NSFileManager.defaultManager removeItemAtURL:staged error:nil];
            if ([NSFileManager.defaultManager moveItemAtURL:loc toURL:staged error:nil]) {
                dispatch_async(dispatch_get_main_queue(), ^{ [hud setProgress:0.55]; });
                CLDFinalizeDownloadedFile(staged, safeURL, resp.MIMEType, title, artist, fileStem, completion);
                return;
            }
        }
        CLDLog(@"music download failed (%ld, %llu bytes) for %@: %@", (long)code, sz, safeURL.host, err.localizedDescription);
        CLDDownloadAudioFromURLList(urls, idx + 1, title, artist, fileStem, hud, completion);
    }] resume];
}

#pragma mark - Document Picker Helper (Folder Bookmark & File Export)

@interface CLDMusicDocPicker : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) void (^onPick)(NSURL *url);
+ (instancetype)shared;
- (void)pickFolderFrom:(UIViewController *)host completion:(void (^)(NSURL *folderURL))completion;
- (void)exportFile:(NSURL *)fileURL toDirectory:(NSURL *)dirURL from:(UIViewController *)host completion:(void (^)(BOOL saved))completion;
- (void)exportFile:(NSURL *)fileURL from:(UIViewController *)host completion:(void (^)(BOOL saved))completion;
@end

@implementation CLDMusicDocPicker
+ (instancetype)shared {
    static CLDMusicDocPicker *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (void)pickFolderFrom:(UIViewController *)host completion:(void (^)(NSURL *folderURL))completion {
    UIViewController *root = CLDMusicRootVC() ?: host;
    if (!root) { if (completion) completion(nil); return; }
    self.onPick = completion;
    UIDocumentPickerViewController *dp = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder]];
    dp.allowsMultipleSelection = NO;
    dp.delegate = self;
    [CLDPickerHost present:dp from:root];
}

- (void)exportFile:(NSURL *)fileURL toDirectory:(NSURL *)dirURL from:(UIViewController *)host completion:(void (^)(BOOL saved))completion {
    UIViewController *root = CLDMusicRootVC() ?: host;
    if (!root || !fileURL) { if (completion) completion(NO); return; }
    self.onPick = ^(NSURL *u) { if (completion) completion(u != nil); };
    UIDocumentPickerViewController *dp = [[UIDocumentPickerViewController alloc] initForExportingURLs:@[fileURL] asCopy:YES];
    if (dirURL) dp.directoryURL = dirURL;
    dp.delegate = self;
    [CLDPickerHost present:dp from:root];
}

- (void)exportFile:(NSURL *)fileURL from:(UIViewController *)host completion:(void (^)(BOOL saved))completion {
    [self exportFile:fileURL toDirectory:nil from:host completion:completion];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    void (^cb)(NSURL *) = self.onPick;
    self.onPick = nil;
    if (cb) cb(urls.firstObject);
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    void (^cb)(NSURL *) = self.onPick;
    self.onPick = nil;
    if (cb) cb(nil);
}
@end

#pragma mark - Spotify: Built-in Login + Auto Token Refresh + Direct Playlist API (No File Moving)

static void CLDDownloadToFilesOnly(id musicModel, id aweme, NSString *fallbackQuery, void (^done)(void));
static void CLDSpotifyEnsureToken(BOOL forceRefresh, BOOL allowLogin, void (^completion)(NSString *token));
static void CLDSpotifyPickPlaylist(void (^completion)(BOOL ready));
static void CLDSpotifyAddTrackID(NSString *token, NSString *trackID, NSString *trackLabel,
                                 NSString *playlistID, NSString *playlistTitle,
                                 CLDDownloadHUD *hud, BOOL allowRetry);

// Weak proxy to prevent WKUserContentController -> handler retain cycles
@interface CLDWeakScriptHandler : NSObject <WKScriptMessageHandler>
@property (nonatomic, weak) id<WKScriptMessageHandler> target;
+ (instancetype)proxyWithTarget:(id<WKScriptMessageHandler>)target;
@end

@implementation CLDWeakScriptHandler
+ (instancetype)proxyWithTarget:(id<WKScriptMessageHandler>)target {
    CLDWeakScriptHandler *p = [self new];
    p.target = target;
    return p;
}
- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
    [self.target userContentController:userContentController didReceiveScriptMessage:message];
}
@end

static NSString *CLDSpotifyTokenInterceptorJS(void) {
    return
    @"(function(){"
     "if(location.hostname!=='open.spotify.com')return;"
     "if(window.__cldSpHooked)return;"
     "window.__cldSpHooked=true;"
     "function post(tok,exp,anon){"
       "if(!tok||typeof tok!=='string'||tok.length<40)return;"
       "try{window.webkit.messageHandlers.cldSpotify.postMessage({token:tok,exp:(typeof exp==='number'&&exp>0)?exp:0,anon:!!anon});}catch(e){}"
     "}"
     "function checkSessionTag(){"
       "try{"
         "var el=document.getElementById('session');"
         "if(el&&el.textContent){"
           "var j=JSON.parse(el.textContent);"
           "if(j&&j.accessToken){post(j.accessToken,j.accessTokenExpirationTimestampMs||0,j.isAnonymous===true);}"
         "}"
       "}catch(e){}"
     "}"
     "var origFetch=window.fetch;"
     "if(origFetch){"
       "window.fetch=function(input,init){"
         "try{"
           "var h=(init&&init.headers)?init.headers:(input&&input.headers?input.headers:null);"
           "var auth=null;"
           "if(h){"
             "if(typeof h.get==='function'){auth=h.get('authorization')||h.get('Authorization');}"
             "else if(Array.isArray(h)){for(var i=0;i<h.length;i++){if(h[i]&&String(h[i][0]).toLowerCase()==='authorization'){auth=h[i][1];break;}}}"
             "else if(typeof h==='object'){auth=h.authorization||h.Authorization;}"
           "}"
           "if(auth&&typeof auth==='string'&&auth.indexOf('Bearer ')===0){post(auth.slice(7).trim(),0,false);}"
         "}catch(e){}"
         "var p=origFetch.apply(this,arguments);"
         "try{"
           "var url=(typeof input==='string')?input:(input&&input.url?input.url:'');"
           "if(url&&(url.indexOf('/api/token')!==-1||url.indexOf('get_access_token')!==-1)){"
             "p.then(function(res){"
               "try{res.clone().json().then(function(j){"
                 "if(j&&j.accessToken){post(j.accessToken,j.accessTokenExpirationTimestampMs||0,j.isAnonymous===true);}"
               "}).catch(function(){});}catch(e){}"
             "}).catch(function(){});"
           "}"
         "}catch(e){}"
         "return p;"
       "};"
     "}"
     "var origSet=XMLHttpRequest.prototype.setRequestHeader;"
     "if(origSet){"
       "XMLHttpRequest.prototype.setRequestHeader=function(k,v){"
         "try{if(k&&String(k).toLowerCase()==='authorization'&&typeof v==='string'&&v.indexOf('Bearer ')===0){post(v.slice(7).trim(),0,false);}}catch(e){}"
         "return origSet.apply(this,arguments);"
       "};"
     "}"
     "document.addEventListener('DOMContentLoaded',checkSessionTag);"
     "var tries=0;"
     "var iv=setInterval(function(){checkSessionTag();if(++tries>=18)clearInterval(iv);},400);"
    "})();";
}

static void CLDSpotifyHasSessionCookie(void (^cb)(BOOL hasCookie)) {
    WKHTTPCookieStore *store = WKWebsiteDataStore.defaultDataStore.httpCookieStore;
    [store getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
        BOOL found = NO;
        for (NSHTTPCookie *c in cookies) {
            if ([c.name isEqualToString:@"sp_dc"] && c.value.length > 10
                && CLDHostMatchesDomain(c.domain, @"spotify.com")) {
                found = YES;
                break;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (cb) cb(found);
        });
    }];
}

static void CLDSpotifyClearCookies(void (^done)(void)) {
    WKHTTPCookieStore *store = WKWebsiteDataStore.defaultDataStore.httpCookieStore;
    [store getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
        dispatch_group_t grp = dispatch_group_create();
        for (NSHTTPCookie *c in cookies) {
            if (CLDHostMatchesDomain(c.domain, @"spotify.com")) {
                dispatch_group_enter(grp);
                [store deleteCookie:c completionHandler:^{ dispatch_group_leave(grp); }];
            }
        }
        dispatch_group_notify(grp, dispatch_get_main_queue(), ^{
            if (done) done();
        });
    }];
}

static void CLDSpotifyLogout(void (^done)(void)) {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    CLDMusicDeleteSecret(kPrefSpotifyToken);
    [ud removeObjectForKey:kPrefSpotifyTokenExp];
    [ud removeObjectForKey:kPrefSpotifyUID];
    [ud removeObjectForKey:kPrefSpotifyPlaylistID];
    [ud removeObjectForKey:kPrefSpotifyPlaylistTitle];
    CLDSpotifyClearCookies(done);
}

static void CLDSpotifySaveToken(NSString *token, double expMs) {
    if (!token.length) return;
    double now = NSDate.date.timeIntervalSince1970;
    double expSec = (expMs > 1000000000000.0) ? (expMs / 1000.0) : (expMs > now ? expMs : (now + 3000.0));
    if (expSec < now + 120.0) expSec = now + 3000.0;
    CLDMusicSaveSecret(kPrefSpotifyToken, token);
    [NSUserDefaults.standardUserDefaults setDouble:expSec forKey:kPrefSpotifyTokenExp];
}

// Built-in dark Spotify Login sheet (authentic iOS Safari UA on accounts.spotify.com,
// Safari Desktop Mode on open.spotify.com to capture live Web Player Bearer token automatically)
@interface CLDSpotifyAuthVC : UIViewController <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler>
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) UIProgressView *progressView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UIView *errorOverlay;
@property (nonatomic, strong) UILabel *errorDetailLbl;
@property (nonatomic, copy) NSString *capturedToken;
@property (nonatomic, assign) double capturedExpMs;
@property (nonatomic, copy) void (^onFinish)(NSString *token);
@property (nonatomic, assign) BOOL finished;
@property (nonatomic, assign) BOOL awaitingOpenPlayer;
@property (nonatomic, assign) BOOL observingProgress;
@property (nonatomic, assign) NSUInteger loadSeq;
@end

@implementation CLDSpotifyAuthVC
- (void)dealloc {
    if (self.observingProgress) {
        self.observingProgress = NO;
        @try { [self.webView removeObserver:self forKeyPath:@"estimatedProgress"]; } @catch (__unused NSException *e) {}
    }
    @try {
        [self.webView.configuration.userContentController removeScriptMessageHandlerForName:@"cldSpotify"];
    } @catch (__unused NSException *e) {}
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.07 alpha:1.0];

    UIView *header = [UIView new];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.backgroundColor = [UIColor colorWithRed:0.08 green:0.10 blue:0.09 alpha:1.0];
    [self.view addSubview:header];

    UIView *grabber = [UIView new];
    grabber.translatesAutoresizingMaskIntoConstraints = NO;
    grabber.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.24];
    grabber.layer.cornerRadius = 2.0;
    [header addSubview:grabber];

    UIButton *cancelBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    cancelBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [cancelBtn setTitle:CLDL(@"Отмена") forState:UIControlStateNormal];
    [cancelBtn setTitleColor:[UIColor colorWithWhite:0.88 alpha:1.0] forState:UIControlStateNormal];
    cancelBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
    cancelBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    cancelBtn.layer.cornerRadius = 16.0;
    cancelBtn.layer.cornerCurve = kCACornerCurveContinuous;
    cancelBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
    [cancelBtn addTarget:self action:@selector(cancelTap) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:cancelBtn];

    UIButton *reloadBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    reloadBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [reloadBtn setImage:[UIImage systemImageNamed:@"arrow.clockwise"] forState:UIControlStateNormal];
    reloadBtn.tintColor = [UIColor colorWithWhite:0.86 alpha:1.0];
    reloadBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    reloadBtn.layer.cornerRadius = 16.0;
    reloadBtn.layer.cornerCurve = kCACornerCurveContinuous;
    [reloadBtn addTarget:self action:@selector(retryLoginTap) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:reloadBtn];

    UIButton *doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    doneBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [doneBtn setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    [doneBtn setTitleColor:[UIColor colorWithWhite:0.06 alpha:1.0] forState:UIControlStateNormal];
    doneBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    doneBtn.backgroundColor = [UIColor colorWithRed:0.114 green:0.725 blue:0.329 alpha:1.0]; // #1DB954
    doneBtn.layer.cornerRadius = 16.0;
    doneBtn.layer.cornerCurve = kCACornerCurveContinuous;
    doneBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 13, 0, 13);
    [doneBtn addTarget:self action:@selector(doneTap) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:doneBtn];

    UILabel *titleLbl = [UILabel new];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    titleLbl.text = CLDL(@"Вход в Spotify");
    titleLbl.textColor = UIColor.whiteColor;
    titleLbl.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    titleLbl.textAlignment = NSTextAlignmentCenter;
    titleLbl.adjustsFontSizeToFitWidth = YES;
    titleLbl.minimumScaleFactor = 0.75;
    [header addSubview:titleLbl];

    UIView *sep = [UIView new];
    sep.translatesAutoresizingMaskIntoConstraints = NO;
    sep.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    [header addSubview:sep];

    self.progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar];
    self.progressView.translatesAutoresizingMaskIntoConstraints = NO;
    self.progressView.progressTintColor = [UIColor colorWithRed:0.114 green:0.725 blue:0.329 alpha:1.0];
    self.progressView.trackTintColor = UIColor.clearColor;
    self.progressView.progress = 0.08f;
    [self.view addSubview:self.progressView];

    WKWebViewConfiguration *cfg = [WKWebViewConfiguration new];
    cfg.websiteDataStore = WKWebsiteDataStore.defaultDataStore;
    cfg.allowsInlineMediaPlayback = YES;
    cfg.preferences.javaScriptCanOpenWindowsAutomatically = YES;
    // Authentic Mobile Safari UA suffix (no fake macOS UA mismatch on accounts.spotify.com / reCAPTCHA!)
    cfg.applicationNameForUserAgent = @"Version/18.0 Mobile/15E148 Safari/604.1";
    WKUserContentController *ucc = [WKUserContentController new];
    [ucc addScriptMessageHandler:[CLDWeakScriptHandler proxyWithTarget:self] name:@"cldSpotify"];
    // Main-frame only + strictly guarded to open.spotify.com so accounts.spotify.com & reCAPTCHA stay untouched
    [ucc addUserScript:[[WKUserScript alloc] initWithSource:CLDSpotifyTokenInterceptorJS()
                                              injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                           forMainFrameOnly:YES]];
    cfg.userContentController = ucc;

    self.webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:cfg];
    self.webView.translatesAutoresizingMaskIntoConstraints = NO;
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.opaque = NO;
    self.webView.backgroundColor = self.view.backgroundColor;
    [self.webView addObserver:self forKeyPath:@"estimatedProgress" options:NSKeyValueObservingOptionNew context:NULL];
    self.observingProgress = YES;
    [self.view addSubview:self.webView];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.spinner.color = [UIColor colorWithRed:0.114 green:0.725 blue:0.329 alpha:1.0];
    self.spinner.hidesWhenStopped = YES;
    [self.view addSubview:self.spinner];

    // Clear error overlay with Retry & open.spotify.com fallback (never leave a blank dark box on network/VPN failure)
    self.errorOverlay = [UIView new];
    self.errorOverlay.translatesAutoresizingMaskIntoConstraints = NO;
    self.errorOverlay.backgroundColor = self.view.backgroundColor;
    self.errorOverlay.hidden = YES;
    [self.view addSubview:self.errorOverlay];

    UIStackView *errStack = [UIStackView new];
    errStack.translatesAutoresizingMaskIntoConstraints = NO;
    errStack.axis = UILayoutConstraintAxisVertical;
    errStack.alignment = UIStackViewAlignmentCenter;
    errStack.spacing = 12.0;
    [self.errorOverlay addSubview:errStack];

    UIImageView *errIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"wifi.exclamationmark"]];
    errIcon.tintColor = [UIColor colorWithRed:0.114 green:0.725 blue:0.329 alpha:1.0];
    errIcon.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:36 weight:UIImageSymbolWeightMedium];
    [errStack addArrangedSubview:errIcon];

    UILabel *errTitle = [UILabel new];
    errTitle.text = CLDL(@"Не удалось загрузить Spotify");
    errTitle.textColor = UIColor.whiteColor;
    errTitle.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightBold];
    errTitle.textAlignment = NSTextAlignmentCenter;
    [errStack addArrangedSubview:errTitle];

    self.errorDetailLbl = [UILabel new];
    self.errorDetailLbl.textColor = [UIColor colorWithWhite:0.74 alpha:1.0];
    self.errorDetailLbl.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular];
    self.errorDetailLbl.textAlignment = NSTextAlignmentCenter;
    self.errorDetailLbl.numberOfLines = 0;
    [errStack addArrangedSubview:self.errorDetailLbl];

    UIButton *retryBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [retryBtn setTitle:CLDL(@"Повторить") forState:UIControlStateNormal];
    [retryBtn setTitleColor:[UIColor colorWithWhite:0.06 alpha:1.0] forState:UIControlStateNormal];
    retryBtn.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
    retryBtn.backgroundColor = [UIColor colorWithRed:0.114 green:0.725 blue:0.329 alpha:1.0];
    retryBtn.layer.cornerRadius = 21.0;
    retryBtn.layer.cornerCurve = kCACornerCurveContinuous;
    retryBtn.contentEdgeInsets = UIEdgeInsetsMake(11, 28, 11, 28);
    [retryBtn addTarget:self action:@selector(retryLoginTap) forControlEvents:UIControlEventTouchUpInside];
    [errStack addArrangedSubview:retryBtn];

    UIButton *altBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [altBtn setTitle:CLDL(@"Открыть open.spotify.com") forState:UIControlStateNormal];
    [altBtn setTitleColor:[UIColor colorWithWhite:0.90 alpha:1.0] forState:UIControlStateNormal];
    altBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    altBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    altBtn.layer.cornerRadius = 18.0;
    altBtn.layer.cornerCurve = kCACornerCurveContinuous;
    altBtn.contentEdgeInsets = UIEdgeInsetsMake(9, 20, 9, 20);
    [altBtn addTarget:self action:@selector(openPlayerDirectlyTap) forControlEvents:UIControlEventTouchUpInside];
    [errStack addArrangedSubview:altBtn];

    [cancelBtn setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [doneBtn setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [titleLbl setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [header.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [header.heightAnchor constraintEqualToConstant:60.0],

        [grabber.topAnchor constraintEqualToAnchor:header.topAnchor constant:7.0],
        [grabber.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [grabber.widthAnchor constraintEqualToConstant:36.0],
        [grabber.heightAnchor constraintEqualToConstant:4.0],

        [cancelBtn.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:14.0],
        [cancelBtn.centerYAnchor constraintEqualToAnchor:header.centerYAnchor constant:5.0],
        [cancelBtn.heightAnchor constraintEqualToConstant:32.0],

        [reloadBtn.leadingAnchor constraintEqualToAnchor:cancelBtn.trailingAnchor constant:6.0],
        [reloadBtn.centerYAnchor constraintEqualToAnchor:cancelBtn.centerYAnchor],
        [reloadBtn.widthAnchor constraintEqualToConstant:32.0],
        [reloadBtn.heightAnchor constraintEqualToConstant:32.0],

        [doneBtn.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-14.0],
        [doneBtn.centerYAnchor constraintEqualToAnchor:cancelBtn.centerYAnchor],
        [doneBtn.heightAnchor constraintEqualToConstant:32.0],

        [titleLbl.leadingAnchor constraintEqualToAnchor:reloadBtn.trailingAnchor constant:6.0],
        [titleLbl.trailingAnchor constraintEqualToAnchor:doneBtn.leadingAnchor constant:-6.0],
        [titleLbl.centerYAnchor constraintEqualToAnchor:cancelBtn.centerYAnchor],

        [sep.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [sep.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [sep.bottomAnchor constraintEqualToAnchor:header.bottomAnchor],
        [sep.heightAnchor constraintEqualToConstant:0.5],

        [self.progressView.topAnchor constraintEqualToAnchor:header.bottomAnchor],
        [self.progressView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.progressView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.progressView.heightAnchor constraintEqualToConstant:2.5],

        [self.webView.topAnchor constraintEqualToAnchor:self.progressView.bottomAnchor],
        [self.webView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.webView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.webView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [self.spinner.centerXAnchor constraintEqualToAnchor:self.webView.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.webView.centerYAnchor],

        [self.errorOverlay.topAnchor constraintEqualToAnchor:header.bottomAnchor],
        [self.errorOverlay.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.errorOverlay.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.errorOverlay.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [errStack.centerYAnchor constraintEqualToAnchor:self.errorOverlay.centerYAnchor constant:-20.0],
        [errStack.leadingAnchor constraintEqualToAnchor:self.errorOverlay.leadingAnchor constant:28.0],
        [errStack.trailingAnchor constraintEqualToAnchor:self.errorOverlay.trailingAnchor constant:-28.0],
    ]];

    [self loadSpotifyURLString:@"https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F"];
}

- (void)loadSpotifyURLString:(NSString *)urlStr {
    self.loadSeq++;
    NSUInteger seq = self.loadSeq;
    self.errorOverlay.hidden = YES;
    self.progressView.hidden = NO;
    self.progressView.progress = 0.08f;
    [self.spinner startAnimating];

    NSURL *u = [NSURL URLWithString:urlStr];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:20.0];
    [self.webView loadRequest:req];

    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(18.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!ws || ws.finished || ws.loadSeq != seq) return;
        if (ws.webView.isLoading && ws.webView.estimatedProgress < 0.25) {
            [ws showLoadErrorText:CLDL(@"Страница слишком долго не отвечает.\nЕсли вы в РФ — включите VPN для Spotify и нажмите «Повторить».")];
        }
    });
}

- (void)showLoadErrorText:(NSString *)msg {
    [self.spinner stopAnimating];
    self.progressView.hidden = YES;
    self.errorDetailLbl.text = msg;
    self.errorOverlay.hidden = NO;
}

- (void)retryLoginTap {
    [self loadSpotifyURLString:@"https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F"];
}

- (void)openPlayerDirectlyTap {
    [self loadSpotifyURLString:@"https://open.spotify.com/"];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if ([keyPath isEqualToString:@"estimatedProgress"] && object == self.webView) {
        double p = self.webView.estimatedProgress;
        self.progressView.progress = (float)MAX(0.08, p);
        self.progressView.hidden = (p >= 0.99);
        if (p >= 0.65) [self.spinner stopAnimating];
    } else {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (!self.finished && (self.isBeingDismissed || self.presentingViewController == nil)) {
        self.finished = YES;
        @try { [self.webView.configuration.userContentController removeScriptMessageHandlerForName:@"cldSpotify"]; } @catch (__unused NSException *e) {}
        void (^cb)(NSString *) = self.onFinish;
        self.onFinish = nil;
        if (cb) cb(self.capturedToken);
    }
}

- (void)finishWithToken:(NSString *)token {
    if (self.finished) return;
    self.finished = YES;
    if (token.length) CLDSpotifySaveToken(token, self.capturedExpMs);
    @try { [self.webView.configuration.userContentController removeScriptMessageHandlerForName:@"cldSpotify"]; } @catch (__unused NSException *e) {}
    void (^cb)(NSString *) = self.onFinish;
    self.onFinish = nil;
    [self dismissViewControllerAnimated:YES completion:^{
        if (cb) cb(token);
    }];
}

- (void)cancelTap { [self finishWithToken:nil]; }

- (void)doneTap {
    if (self.capturedToken.length) {
        [self finishWithToken:self.capturedToken];
        return;
    }
    __weak typeof(self) ws = self;
    CLDSpotifyHasSessionCookie(^(BOOL hasCookie) {
        if (!ws || ws.finished) return;
        if (!hasCookie) {
            [ws finishWithToken:nil];
            return;
        }
        // User signed in (sp_dc exists) — ensure open.spotify.com mints the Bearer token
        ws.awaitingOpenPlayer = YES;
        [ws loadSpotifyURLString:@"https://open.spotify.com/"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (ws && !ws.finished) [ws finishWithToken:ws.capturedToken];
        });
    });
}

- (void)userContentController:(__unused WKUserContentController *)ucc didReceiveScriptMessage:(WKScriptMessage *)message {
    if (self.finished || ![message.body isKindOfClass:NSDictionary.class]) return;
    WKSecurityOrigin *orig = message.frameInfo.securityOrigin;
    if (!message.frameInfo.isMainFrame ||
        ![orig.protocol.lowercaseString isEqualToString:@"https"] ||
        ![orig.host.lowercaseString isEqualToString:@"open.spotify.com"]) {
        return;
    }
    NSDictionary *d = (NSDictionary *)message.body;
    NSString *tok = [d[@"token"] isKindOfClass:NSString.class] ? d[@"token"] : nil;
    BOOL anon = [d[@"anon"] boolValue];
    double expMs = [d[@"exp"] doubleValue];
    if (!tok.length || anon) return;

    __weak typeof(self) ws = self;
    CLDSpotifyHasSessionCookie(^(BOOL hasCookie) {
        if (!ws || ws.finished || !hasCookie) return;
        ws.capturedToken = tok;
        ws.capturedExpMs = expMs;
        CLDLog(@"spotify auth captured token (len=%lu)", (unsigned long)tok.length);
        [ws finishWithToken:tok];
    });
}

- (void)webView:(WKWebView *)webView
decidePolicyForNavigationAction:(WKNavigationAction *)action
                    preferences:(WKWebpagePreferences *)preferences
                decisionHandler:(void (^)(WKNavigationActionPolicy, WKWebpagePreferences *))decisionHandler {
    NSURL *u = action.request.URL;
    NSString *scheme = u.scheme.lowercaseString ?: @"";
    // Restrict login WebView strictly to HTTPS (allow about:blank for internal WebKit frames).
    if (!([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"about"])) {
        decisionHandler(WKNavigationActionPolicyCancel, preferences);
        return;
    }
    NSString *host = u.host.lowercaseString ?: @"";
    preferences.preferredContentMode = [host isEqualToString:@"open.spotify.com"] ? WKContentModeDesktop : WKContentModeMobile;
    decisionHandler(WKNavigationActionPolicyAllow, preferences);
}

- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(__unused WKWebViewConfiguration *)configuration
    forNavigationAction:(WKNavigationAction *)navigationAction windowFeatures:(__unused WKWindowFeatures *)windowFeatures {
    if (!navigationAction.targetFrame.isMainFrame && navigationAction.request.URL) {
        [webView loadRequest:navigationAction.request];
    }
    return nil;
}

- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
    self.errorOverlay.hidden = YES;
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    [self.spinner stopAnimating];
    self.progressView.hidden = YES;
    if (self.finished) return;
    NSString *host = webView.URL.host.lowercaseString ?: @"";
    if ([host isEqualToString:@"accounts.spotify.com"] && [webView.URL.path containsString:@"/status"]) {
        // Login completed on accounts.spotify.com/status — jump straight to open.spotify.com to mint token
        [self loadSpotifyURLString:@"https://open.spotify.com/"];
    }
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (error.code == NSURLErrorCancelled || error.code == 102) return;
    CLDLog(@"spotify auth nav failed (%ld): %@", (long)error.code, error.localizedDescription);
    NSString *msg = [NSString stringWithFormat:@"%@ (код %ld)\n\n%@",
                     error.localizedDescription ?: CLDL(@"Ошибка сети"), (long)error.code,
                     CLDL(@"Если вы в РФ — включите VPN для Spotify и нажмите «Повторить».")];
    [self showLoadErrorText:msg];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (error.code == NSURLErrorCancelled || error.code == 102) return;
    CLDLog(@"spotify auth provisional failed (%ld): %@", (long)error.code, error.localizedDescription);
    NSString *msg = [NSString stringWithFormat:@"%@ (код %ld)\n\n%@",
                     error.localizedDescription ?: CLDL(@"Нет соединения с Spotify"), (long)error.code,
                     CLDL(@"Если вы в РФ — включите VPN для Spotify и нажмите «Повторить».")];
    [self showLoadErrorText:msg];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    if (!self.finished) {
        CLDLog(@"spotify auth WebContent terminated — reloading");
        [webView reload];
    }
}
@end

// Silent background token refresher using saved sp_dc cookie on open.spotify.com
@interface CLDSpotifyTokenHarvester : NSObject <WKNavigationDelegate, WKScriptMessageHandler>
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) NSMutableArray<void (^)(NSString *)> *callbacks;
@property (nonatomic, assign) BOOL finished;
@property (nonatomic, assign) BOOL sawAnonymousOnly;
@end

static CLDSpotifyTokenHarvester *gSpotifyHarvester = nil;

@implementation CLDSpotifyTokenHarvester
- (void)dealloc {
    @try {
        [self.webView.configuration.userContentController removeScriptMessageHandlerForName:@"cldSpotify"];
    } @catch (__unused NSException *e) {}
    [self.webView removeFromSuperview];
}

+ (void)harvestToken:(void (^)(NSString *token))completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gSpotifyHarvester && !gSpotifyHarvester.finished) {
            if (completion) [gSpotifyHarvester.callbacks addObject:[completion copy]];
            return;
        }
        CLDSpotifyTokenHarvester *h = [CLDSpotifyTokenHarvester new];
        h.callbacks = [NSMutableArray array];
        if (completion) [h.callbacks addObject:[completion copy]];
        gSpotifyHarvester = h;
        [h start];
    });
}

- (void)start {
    WKWebViewConfiguration *cfg = [WKWebViewConfiguration new];
    cfg.websiteDataStore = WKWebsiteDataStore.defaultDataStore;
    cfg.defaultWebpagePreferences.preferredContentMode = WKContentModeDesktop;
    cfg.applicationNameForUserAgent = @"Version/18.0 Safari/605.1.15";
    WKUserContentController *ucc = [WKUserContentController new];
    [ucc addScriptMessageHandler:[CLDWeakScriptHandler proxyWithTarget:self] name:@"cldSpotify"];
    [ucc addUserScript:[[WKUserScript alloc] initWithSource:CLDSpotifyTokenInterceptorJS()
                                              injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                           forMainFrameOnly:YES]];
    cfg.userContentController = ucc;

    self.webView = [[WKWebView alloc] initWithFrame:CGRectMake(0, 0, 2, 2) configuration:cfg];
    self.webView.alpha = 0.01;
    self.webView.userInteractionEnabled = NO;
    self.webView.navigationDelegate = self;
    UIView *hostView = CLDMusicRootVC().view;
    if (hostView) [hostView addSubview:self.webView];

    [self.webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://open.spotify.com/"]]];

    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [ws finishWithToken:nil];
    });
}

- (void)finishWithToken:(NSString *)token {
    if (self.finished) return;
    self.finished = YES;
    @try {
        [self.webView.configuration.userContentController removeScriptMessageHandlerForName:@"cldSpotify"];
    } @catch (__unused NSException *e) {}
    [self.webView stopLoading];
    [self.webView removeFromSuperview];
    self.webView.navigationDelegate = nil;
    self.webView = nil;

    NSArray<void (^)(NSString *)> *cbs = [self.callbacks copy];
    [self.callbacks removeAllObjects];
    if (gSpotifyHarvester == self) gSpotifyHarvester = nil;

    for (void (^cb)(NSString *) in cbs) {
        cb(token);
    }
}

- (void)userContentController:(__unused WKUserContentController *)ucc didReceiveScriptMessage:(WKScriptMessage *)message {
    if (self.finished || ![message.body isKindOfClass:NSDictionary.class]) return;
    if (!message.frameInfo.isMainFrame) return;
    WKSecurityOrigin *org = message.frameInfo.securityOrigin;
    if (![org.protocol.lowercaseString isEqualToString:@"https"] || !CLDHostMatchesDomain(org.host, @"open.spotify.com")) return;
    NSDictionary *d = (NSDictionary *)message.body;
    NSString *tok = [d[@"token"] isKindOfClass:NSString.class] ? d[@"token"] : nil;
    BOOL anon = [d[@"anon"] boolValue];
    double expMs = [d[@"exp"] doubleValue];
    if (anon) {
        self.sawAnonymousOnly = YES;
        return;
    }
    if (!tok.length) return;

    __weak typeof(self) ws = self;
    CLDSpotifyHasSessionCookie(^(BOOL hasCookie) {
        if (!ws || ws.finished) return;
        if (!hasCookie) {
            [ws finishWithToken:nil];
            return;
        }
        CLDSpotifySaveToken(tok, expMs);
        CLDLog(@"spotify harvester refreshed token (len=%lu)", (unsigned long)tok.length);
        [ws finishWithToken:tok];
    });
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSString *scheme = action.request.URL.scheme.lowercaseString;
    if (![scheme isEqualToString:@"https"] && ![scheme isEqualToString:@"about"]) {
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (self.finished) return;
    NSString *host = webView.URL.host.lowercaseString ?: @"";
    if ([host containsString:@"accounts.spotify.com"]) {
        // Redirected to login page — sp_dc expired
        [self finishWithToken:nil];
        return;
    }
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (ws && !ws.finished && ws.sawAnonymousOnly) {
            [ws finishWithToken:nil];
        }
    });
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (error.code != NSURLErrorCancelled) [self finishWithToken:nil];
}
@end

static void CLDSpotifyPresentLogin(BOOL clearExisting, void (^completion)(NSString *token)) {
    void (^openSheet)(void) = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *root = CLDMusicRootVC();
            if (!root) { if (completion) completion(nil); return; }
            CLDSpotifyAuthVC *vc = [CLDSpotifyAuthVC new];
            vc.onFinish = completion;
            vc.modalPresentationStyle = UIModalPresentationPageSheet;
            [CLDPickerHost present:vc from:root];
        });
    };
    if (clearExisting) {
        CLDSpotifyLogout(openSheet);
    } else {
        openSheet();
    }
}

static void CLDSpotifyEnsureToken(BOOL forceRefresh, BOOL allowLogin, void (^completion)(NSString *token)) {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSString *cached = CLDMusicLoadSecret(kPrefSpotifyToken);
    double exp = [ud doubleForKey:kPrefSpotifyTokenExp];
    double now = NSDate.date.timeIntervalSince1970;
    if (!forceRefresh && cached.length > 30 && exp > now + 90.0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(cached);
        });
        return;
    }
    CLDSpotifyHasSessionCookie(^(BOOL hasCookie) {
        if (hasCookie) {
            [CLDSpotifyTokenHarvester harvestToken:^(NSString *fresh) {
                if (fresh.length) {
                    if (completion) completion(fresh);
                } else if (allowLogin) {
                    CLDSpotifyPresentLogin(NO, completion);
                } else {
                    if (completion) completion(nil);
                }
            }];
        } else if (allowLogin) {
            CLDSpotifyPresentLogin(NO, completion);
        } else {
            if (completion) completion(nil);
        }
    });
}

static void CLDSpotifyAPIRequest(NSString *method, NSString *urlStr, NSString *token,
                                 NSDictionary *jsonBody,
                                 void (^completion)(NSInteger status, id json, NSError *err)) {
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url || !token.length) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(0, nil, nil);
        });
        return;
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:15.0];
    req.HTTPMethod = method;
    [req setValue:[NSString stringWithFormat:@"Bearer %@", token] forHTTPHeaderField:@"Authorization"];
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (jsonBody) {
        [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        req.HTTPBody = [NSJSONSerialization dataWithJSONObject:jsonBody options:0 error:nil];
    }
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(code, json, err);
        });
    }] resume];
}

static void CLDSpotifyFetchPlaylists(NSString *token,
                                     void (^completion)(NSString *uid, NSArray<NSDictionary *> *playlists, BOOL authErr)) {
    CLDSpotifyAPIRequest(@"GET", @"https://api.spotify.com/v1/me", token, nil, ^(NSInteger code, id meJSON, __unused NSError *err) {
        if (code == 401 || code == 403) {
            if (completion) completion(nil, nil, YES);
            return;
        }
        NSString *uid = ([meJSON isKindOfClass:NSDictionary.class] && [meJSON[@"id"] isKindOfClass:NSString.class])
                        ? meJSON[@"id"] : ([NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyUID] ?: @"");
        if (uid.length) {
            [NSUserDefaults.standardUserDefaults setObject:uid forKey:kPrefSpotifyUID];
        }
        CLDSpotifyAPIRequest(@"GET", @"https://api.spotify.com/v1/me/playlists?limit=30", token, nil, ^(NSInteger pCode, id pJSON, __unused NSError *pErr) {
            if (pCode == 401 || pCode == 403) {
                if (completion) completion(uid, nil, YES);
                return;
            }
            NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
            NSArray *items = ([pJSON isKindOfClass:NSDictionary.class] && [pJSON[@"items"] isKindOfClass:NSArray.class])
                             ? pJSON[@"items"] : nil;
            for (id it in items) {
                if (![it isKindOfClass:NSDictionary.class]) continue;
                NSString *pid = [it[@"id"] isKindOfClass:NSString.class] ? it[@"id"] : nil;
                NSString *name = [it[@"name"] isKindOfClass:NSString.class] ? it[@"name"] : nil;
                if (!pid.length || !name.length) continue;
                BOOL collab = [it[@"collaborative"] boolValue];
                NSString *ownerID = ([it[@"owner"] isKindOfClass:NSDictionary.class] && [it[@"owner"][@"id"] isKindOfClass:NSString.class])
                                    ? it[@"owner"][@"id"] : @"";
                if (!uid.length || collab || !ownerID.length || [ownerID isEqualToString:uid]) {
                    [out addObject:@{@"id": pid, @"name": name}];
                }
            }
            if (completion) completion(uid, out, NO);
        });
    });
}

static void CLDSpotifyCreatePlaylist(NSString *token, NSString *uid, NSString *title,
                                     void (^completion)(NSString *playlistID, NSString *playlistTitle)) {
    NSString *plName = title.length ? title : @"MeowTok";
    NSDictionary *body = @{@"name": plName, @"public": @NO, @"description": @"Added from TikTok via MeowTok"};
    CLDSpotifyAPIRequest(@"POST", @"https://api.spotify.com/v1/me/playlists", token, body, ^(NSInteger code, id json, __unused NSError *err) {
        NSString *pid = ([json isKindOfClass:NSDictionary.class] && [json[@"id"] isKindOfClass:NSString.class]) ? json[@"id"] : nil;
        if (pid.length) {
            if (completion) completion(pid, plName);
            return;
        }
        if ((code == 404 || code == 405 || code == 400) && uid.length) {
            NSString *legacyURL = [NSString stringWithFormat:@"https://api.spotify.com/v1/users/%@/playlists", CLDEncodeQueryValue(uid)];
            CLDSpotifyAPIRequest(@"POST", legacyURL, token, body, ^(__unused NSInteger c2, id j2, __unused NSError *e2) {
                NSString *pid2 = ([j2 isKindOfClass:NSDictionary.class] && [j2[@"id"] isKindOfClass:NSString.class]) ? j2[@"id"] : nil;
                if (completion) completion(pid2, pid2.length ? plName : nil);
            });
            return;
        }
        if (completion) completion(nil, nil);
    });
}

static void CLDSpotifyLoadPlaylistsAndPick(NSString *tok, CLDDownloadHUD *hud, BOOL allowRefresh, void (^completion)(BOOL ready)) {
    CLDSpotifyFetchPlaylists(tok, ^(NSString *uid, NSArray<NSDictionary *> *playlists, BOOL authErr) {
        if (authErr && allowRefresh) {
            CLDSpotifyEnsureToken(YES, YES, ^(NSString *refreshed) {
                if (refreshed.length) {
                    CLDSpotifyLoadPlaylistsAndPick(refreshed, hud, NO, completion);
                } else {
                    [hud failWithTitle:CLDL(@"Не удалось войти в Spotify")];
                    if (completion) completion(NO);
                }
            });
            return;
        }
        [hud dismiss];
        UIViewController *top = CLDMusicTopVC();
        if (!top) { if (completion) completion(NO); return; }

        NSMutableArray<NSString *> *titles = [NSMutableArray array];
        NSMutableArray<NSString *> *symbols = [NSMutableArray array];
        [titles addObject:CLDL(@"Любимые треки")];
        [symbols addObject:@"heart.fill"];
        [titles addObject:CLDL(@"+ Создать плейлист «MeowTok»")];
        [symbols addObject:@"plus.circle.fill"];

        NSUInteger maxCount = MIN(playlists.count, (NSUInteger)8);
        for (NSUInteger i = 0; i < maxCount; i++) {
            [titles addObject:playlists[i][@"name"]];
            [symbols addObject:@"music.note.list"];
        }

        [CLDSheet showActionsFrom:top
                            title:CLDL(@"Плейлист Spotify")
                         subtitle:CLDL(@"Треки будут добавляться сразу сюда в 1 нажатие")
                          actions:titles
                          symbols:symbols
                      destructive:-1
                           onPick:^(NSInteger idx) {
            if (idx < 0) { if (completion) completion(NO); return; }
            if (idx == 0) {
                [NSUserDefaults.standardUserDefaults setObject:kSpotifyLikedPlaylistID forKey:kPrefSpotifyPlaylistID];
                [NSUserDefaults.standardUserDefaults setObject:CLDL(@"Любимые треки") forKey:kPrefSpotifyPlaylistTitle];
                if (completion) completion(YES);
            } else if (idx == 1) {
                CLDDownloadHUD *h2 = [CLDDownloadHUD showInKeyWindow];
                [h2 setTitle:@"Spotify" subtitle:CLDL(@"Создаю плейлист «MeowTok»…")];
                [h2 setProgress:0.5];
                CLDSpotifyCreatePlaylist(tok, uid, @"MeowTok", ^(NSString *newID, NSString *newTitle) {
                    if (newID.length) {
                        [NSUserDefaults.standardUserDefaults setObject:newID forKey:kPrefSpotifyPlaylistID];
                        [NSUserDefaults.standardUserDefaults setObject:(newTitle ?: @"MeowTok") forKey:kPrefSpotifyPlaylistTitle];
                        [h2 finishWithTitle:CLDL(@"Плейлист создан") subtitle:(newTitle ?: @"MeowTok")];
                        if (completion) completion(YES);
                    } else {
                        [h2 failWithTitle:CLDL(@"Не удалось создать плейлист")];
                        if (completion) completion(NO);
                    }
                });
            } else {
                NSDictionary *pl = playlists[(NSUInteger)(idx - 2)];
                [NSUserDefaults.standardUserDefaults setObject:pl[@"id"] forKey:kPrefSpotifyPlaylistID];
                [NSUserDefaults.standardUserDefaults setObject:pl[@"name"] forKey:kPrefSpotifyPlaylistTitle];
                if (completion) completion(YES);
            }
        } onCancel:^{
            if (completion) completion(NO);
        }];
    });
}

static void CLDSpotifyPickPlaylist(void (^completion)(BOOL ready)) {
    CLDSpotifyEnsureToken(NO, YES, ^(NSString *token) {
        if (!token.length) { if (completion) completion(NO); return; }
        CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
        [hud setTitle:@"Spotify" subtitle:CLDL(@"Загружаю плейлисты…")];
        [hud setProgress:0.35];
        CLDSpotifyLoadPlaylistsAndPick(token, hud, YES, completion);
    });
}

static BOOL CLDSpotifyIsValidTrackID(NSString *s) {
    if (![s isKindOfClass:NSString.class] || s.length != 22) return NO;
    static NSCharacterSet *inv;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inv = [[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"] invertedSet];
    });
    return [s rangeOfCharacterFromSet:inv].location == NSNotFound;
}

static NSString *CLDSpotifyTrackIDFromString(NSString *s) {
    if (![s isKindOfClass:NSString.class] || s.length < 22) return nil;
    NSRange r = [s rangeOfString:@"spotify:track:" options:NSCaseInsensitiveSearch];
    if (r.location != NSNotFound) {
        NSUInteger start = NSMaxRange(r);
        if (start + 22 <= s.length) {
            NSString *cand = [s substringWithRange:NSMakeRange(start, 22)];
            if (CLDSpotifyIsValidTrackID(cand)) return cand;
        }
    }
    NSRange r2 = [s rangeOfString:@"spotify.com/" options:NSCaseInsensitiveSearch];
    if (r2.location != NSNotFound) {
        NSRange tr = [s rangeOfString:@"/track/" options:NSCaseInsensitiveSearch
                                range:NSMakeRange(r2.location, s.length - r2.location)];
        if (tr.location != NSNotFound) {
            NSUInteger start = NSMaxRange(tr);
            if (start + 22 <= s.length) {
                NSString *cand = [s substringWithRange:NSMakeRange(start, 22)];
                if (CLDSpotifyIsValidTrackID(cand)) return cand;
            }
        }
    }
    return nil;
}

static NSString *CLDSpotifyExtractDirectTrackIDFromItem(id item) {
    if (!item) return nil;
    if ([item isKindOfClass:NSString.class]) return CLDSpotifyTrackIDFromString((NSString *)item);
    if ([item isKindOfClass:NSURL.class]) return CLDSpotifyTrackIDFromString([(NSURL *)item absoluteString]);

    for (NSString *k in @[@"h5URL", @"h5Url", @"externalURL", @"externalUrl", @"deepLink", @"universalLink", @"url", @"link", @"uri"]) {
        id v = CLDSafeKV(item, k);
        NSString *tid = nil;
        if ([v isKindOfClass:NSString.class]) tid = CLDSpotifyTrackIDFromString((NSString *)v);
        else if ([v isKindOfClass:NSURL.class]) tid = CLDSpotifyTrackIDFromString([(NSURL *)v absoluteString]);
        if (tid.length) return tid;
    }

    NSString *partner = @"";
    for (NSString *k in @[@"partnerName", @"platformName", @"name", @"source", @"appName"]) {
        id v = CLDSafeKV(item, k);
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length]) {
            partner = [(NSString *)v lowercaseString];
            break;
        }
    }
    if ([partner containsString:@"spotify"]) {
        for (NSString *k in @[@"partnerSongId", @"partnerSongID", @"externalSongKey", @"songId", @"songID", @"trackId", @"trackID", @"id"]) {
            id v = CLDSafeKV(item, k);
            if ([v isKindOfClass:NSString.class]) {
                NSString *sv = (NSString *)v;
                NSString *tid = CLDSpotifyTrackIDFromString(sv) ?: (CLDSpotifyIsValidTrackID(sv) ? sv : nil);
                if (tid.length) return tid;
            }
        }
    }
    return nil;
}

static NSString *CLDSpotifyExtractDirectTrackID(id musicModel, NSArray *externalModels) {
    NSMutableArray *candidates = [NSMutableArray array];
    if ([externalModels isKindOfClass:NSArray.class]) [candidates addObjectsFromArray:externalModels];

    NSArray *models = musicModel ? @[musicModel] : @[];
    id pgc = musicModel ? CLDSafeKV(musicModel, @"matchedPGCSound") : nil;
    if (pgc) models = [models arrayByAddingObject:pgc];

    for (id m in models) {
        NSString *direct = CLDSpotifyExtractDirectTrackIDFromItem(m);
        if (direct.length) return direct;
        for (NSString *k in @[@"externalMusicModels", @"externalSongInfo", @"externalSongInfos", @"musicLinks"]) {
            id arr = CLDSafeKV(m, k);
            if ([arr isKindOfClass:NSArray.class]) [candidates addObjectsFromArray:(NSArray *)arr];
            else if (arr) [candidates addObject:arr];
        }
    }
    for (id item in candidates) {
        NSString *tid = CLDSpotifyExtractDirectTrackIDFromItem(item);
        if (tid.length) return tid;
    }
    return nil;
}

static NSString *CLDSpotifyStripDecorations(NSString *raw) {
    if (!raw.length) return @"";
    NSString *s = raw;
    NSArray<NSString *> *patterns = @[
        @"\\([^)]*(sped\\s*up|slowed|reverb|tiktok|official|lyric|audio|video|remix|edit|version|bass\\s*boosted|nightcore|8d|mashup)[^)]*\\)",
        @"\\[[^\\]]*(sped\\s*up|slowed|reverb|tiktok|official|lyric|audio|video|remix|edit|version|bass\\s*boosted|nightcore|8d|mashup)[^\\]]*\\]",
        @"(?i)\\b(sped\\s*up|slowed\\s*\\+?\\s*reverb|slowed|tiktok\\s*version|official\\s*audio|official\\s*video|lyrics?)\\b"
    ];
    for (NSString *pat in patterns) {
        NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        if (rx) s = [rx stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
    }
    s = [[s componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"|#•·—–"]] componentsJoinedByString:@" "];
    while ([s containsString:@"  "]) s = [s stringByReplacingOccurrencesOfString:@"  " withString:@" "];
    return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static void CLDSpotifySearchTrack(NSString *token, NSArray<NSString *> *queries, NSUInteger idx,
                                  NSString *expectedArtist,
                                  void (^completion)(NSString *trackID, NSString *foundName, NSString *foundArtist, BOOL authErr)) {
    if (idx >= queries.count) {
        if (completion) completion(nil, nil, nil, NO);
        return;
    }
    NSString *q = queries[idx];
    if (!q.length) {
        CLDSpotifySearchTrack(token, queries, idx + 1, expectedArtist, completion);
        return;
    }
    NSString *urlStr = [NSString stringWithFormat:@"https://api.spotify.com/v1/search?q=%@&type=track&limit=5", CLDEncodeQueryValue(q)];
    CLDSpotifyAPIRequest(@"GET", urlStr, token, nil, ^(NSInteger code, id json, __unused NSError *err) {
        if (code == 401 || code == 403) {
            if (completion) completion(nil, nil, nil, YES);
            return;
        }
        NSArray *items = ([json isKindOfClass:NSDictionary.class]
                          && [json[@"tracks"] isKindOfClass:NSDictionary.class]
                          && [json[@"tracks"][@"items"] isKindOfClass:NSArray.class])
                         ? json[@"tracks"][@"items"] : nil;
        if (items.count > 0) {
            NSDictionary *best = [items.firstObject isKindOfClass:NSDictionary.class] ? items.firstObject : nil;
            NSString *loExp = expectedArtist.lowercaseString;
            if (loExp.length >= 2 && ![loExp isEqualToString:@"tiktok"]) {
                for (id it in items) {
                    if (![it isKindOfClass:NSDictionary.class]) continue;
                    NSArray *arts = [it[@"artists"] isKindOfClass:NSArray.class] ? it[@"artists"] : nil;
                    BOOL matched = NO;
                    for (id a in arts) {
                        NSString *an = ([a isKindOfClass:NSDictionary.class] && [a[@"name"] isKindOfClass:NSString.class]) ? [a[@"name"] lowercaseString] : @"";
                        if (an.length && ([an containsString:loExp] || [loExp containsString:an])) { matched = YES; break; }
                    }
                    if (matched) { best = it; break; }
                }
            }
            NSString *tid = [best[@"id"] isKindOfClass:NSString.class] ? best[@"id"] : nil;
            NSString *tName = [best[@"name"] isKindOfClass:NSString.class] ? best[@"name"] : @"";
            NSString *tArtist = @"";
            NSArray *arts = [best[@"artists"] isKindOfClass:NSArray.class] ? best[@"artists"] : nil;
            if (arts.count && [arts.firstObject isKindOfClass:NSDictionary.class] && [arts.firstObject[@"name"] isKindOfClass:NSString.class]) {
                tArtist = arts.firstObject[@"name"];
            }
            if (tid.length) {
                if (completion) completion(tid, tName, tArtist, NO);
                return;
            }
        }
        CLDSpotifySearchTrack(token, queries, idx + 1, expectedArtist, completion);
    });
}

static void CLDSpotifyAddTrackID(NSString *token, NSString *trackID, NSString *trackLabel,
                                 NSString *playlistID, NSString *playlistTitle,
                                 CLDDownloadHUD *hud, BOOL allowRetry) {
    BOOL isLiked = [playlistID isEqualToString:kSpotifyLikedPlaylistID];
    NSString *plDisplay = playlistTitle.length ? playlistTitle : (isLiked ? CLDL(@"Любимые треки") : @"Spotify");
    [hud setTitle:@"Spotify" subtitle:[NSString stringWithFormat:CLDL(@"Добавляю в «%@»…"), plDisplay]];
    [hud setProgress:0.78];

    void (^handleResult)(NSInteger, id, BOOL) = ^(NSInteger code, id json, BOOL isFallback) {
        if (code >= 200 && code < 300) {
            NSString *sub = trackLabel.length
                ? [NSString stringWithFormat:@"%@ → «%@»", trackLabel, plDisplay]
                : [NSString stringWithFormat:CLDL(@"Плейлист «%@»"), plDisplay];
            [hud finishWithTitle:CLDL(@"Добавлено в Spotify") subtitle:sub];
            return;
        }
        if ((code == 401 || code == 403) && allowRetry) {
            CLDSpotifyEnsureToken(YES, YES, ^(NSString *fresh) {
                if (fresh.length) {
                    CLDSpotifyAddTrackID(fresh, trackID, trackLabel, playlistID, playlistTitle, hud, NO);
                } else {
                    [hud failWithTitle:CLDL(@"Нужен повторный вход в Spotify")];
                }
            });
            return;
        }
        if (!isFallback && (code == 404 || code == 405 || code == 410 || code == 400)) {
            // Try modern Spotify Web API alias (/me/library or /playlists/{id}/items) before reporting error
            if (isLiked) {
                NSString *u2 = [NSString stringWithFormat:@"https://api.spotify.com/v1/me/library?uris=%@",
                                CLDEncodeQueryValue([@"spotify:track:" stringByAppendingString:trackID])];
                CLDSpotifyAPIRequest(@"PUT", u2, token, nil, ^(NSInteger c2, id j2, __unused NSError *e2) {
                    if (c2 >= 200 && c2 < 300) {
                        NSString *sub = trackLabel.length
                            ? [NSString stringWithFormat:@"%@ → «%@»", trackLabel, plDisplay]
                            : [NSString stringWithFormat:CLDL(@"Плейлист «%@»"), plDisplay];
                        [hud finishWithTitle:CLDL(@"Добавлено в Spotify") subtitle:sub];
                    } else {
                        CLDLog(@"spotify like fallback failed: HTTP %ld %@", (long)c2, j2);
                        [hud failWithTitle:[NSString stringWithFormat:CLDL(@"Spotify: ошибка HTTP %ld"), (long)c2]];
                    }
                });
                return;
            } else {
                NSString *u2 = [NSString stringWithFormat:@"https://api.spotify.com/v1/playlists/%@/items", CLDEncodeQueryValue(playlistID)];
                NSDictionary *b2 = @{@"uris": @[[@"spotify:track:" stringByAppendingString:trackID]]};
                CLDSpotifyAPIRequest(@"POST", u2, token, b2, ^(NSInteger c2, id j2, __unused NSError *e2) {
                    if (c2 >= 200 && c2 < 300) {
                        NSString *sub = trackLabel.length
                            ? [NSString stringWithFormat:@"%@ → «%@»", trackLabel, plDisplay]
                            : [NSString stringWithFormat:CLDL(@"Плейлист «%@»"), plDisplay];
                        [hud finishWithTitle:CLDL(@"Добавлено в Spotify") subtitle:sub];
                    } else if (c2 == 404 && allowRetry) {
                        // Saved playlist was deleted — prompt user to pick a new one and retry
                        [NSUserDefaults.standardUserDefaults removeObjectForKey:kPrefSpotifyPlaylistID];
                        [NSUserDefaults.standardUserDefaults removeObjectForKey:kPrefSpotifyPlaylistTitle];
                        [hud dismiss];
                        CLDSpotifyPickPlaylist(^(BOOL ready) {
                            if (!ready) return;
                            NSString *npid = [NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyPlaylistID];
                            NSString *npt = [NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyPlaylistTitle];
                            if (npid.length) {
                                CLDSpotifyAddTrackID(token, trackID, trackLabel, npid, npt, [CLDDownloadHUD showInKeyWindow], NO);
                            }
                        });
                    } else {
                        CLDLog(@"spotify playlist items fallback failed: HTTP %ld %@", (long)c2, j2);
                        [hud failWithTitle:[NSString stringWithFormat:CLDL(@"Spotify: ошибка HTTP %ld"), (long)c2]];
                    }
                });
                return;
            }
        }
        CLDLog(@"spotify add failed: HTTP %ld %@", (long)code, json);
        [hud failWithTitle:[NSString stringWithFormat:CLDL(@"Spotify: ошибка HTTP %ld"), (long)code]];
    };

    if (isLiked) {
        CLDSpotifyAPIRequest(@"PUT", @"https://api.spotify.com/v1/me/tracks", token, @{@"ids": @[trackID]}, ^(NSInteger code, id json, __unused NSError *err) {
            handleResult(code, json, NO);
        });
    } else {
        NSString *u = [NSString stringWithFormat:@"https://api.spotify.com/v1/playlists/%@/tracks", CLDEncodeQueryValue(playlistID)];
        NSDictionary *body = @{@"uris": @[[@"spotify:track:" stringByAppendingString:trackID]]};
        CLDSpotifyAPIRequest(@"POST", u, token, body, ^(NSInteger code, id json, __unused NSError *err) {
            handleResult(code, json, NO);
        });
    }
}

static void CLDSpotifyPromptManualOrFallback(NSString *initialQuery, id musicModel, id aweme, NSString *fallbackQuery,
                                             NSString *token, NSString *playlistID, NSString *playlistTitle) {
    UIViewController *top = CLDMusicTopVC();
    if (!top) return;
    NSString *sub = initialQuery.length
        ? [NSString stringWithFormat:CLDL(@"По запросу «%@» трек не найден. Введи название песни или найди в Spotify."), initialQuery]
        : CLDL(@"У этого «Оригинального звука» нет названия трека. Введи название, чтобы добавить прямо в плейлист.");
    [CLDSheet showActionsFrom:top
                        title:CLDL(@"Трек не найден в Spotify")
                     subtitle:sub
                      actions:@[CLDL(@"Ввести название трека"), CLDL(@"Открыть поиск в Spotify"), CLDL(@"Скачать MP3 в Файлы")]
                      symbols:@[@"magnifyingglass", @"arrow.up.forward.app", @"square.and.arrow.down"]
                  destructive:-1
                       onPick:^(NSInteger idx) {
        if (idx == 0) {
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:CLDL(@"Поиск трека в Spotify")
                                                                        message:CLDL(@"Введи исполнителя и название — добавим сразу в плейлист")
                                                                 preferredStyle:UIAlertControllerStyleAlert];
            [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
                tf.placeholder = CLDL(@"Исполнитель — Название");
                tf.text = initialQuery;
                tf.clearButtonMode = UITextFieldViewModeWhileEditing;
            }];
            [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
            __weak UIAlertController *wac = ac;
            [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Добавить") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                NSString *q = [wac.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                if (!q.length) return;
                CLDDownloadHUD *h = [CLDDownloadHUD showInKeyWindow];
                [h setTitle:@"Spotify" subtitle:[NSString stringWithFormat:CLDL(@"Ищу «%@»…"), q]];
                [h setProgress:0.4];
                CLDSpotifySearchTrack(token, @[q], 0, @"", ^(NSString *tid, NSString *fn, NSString *fa, BOOL authErr) {
                    if (authErr) {
                        CLDSpotifyEnsureToken(YES, YES, ^(NSString *fresh) {
                            if (!fresh.length) { [h failWithTitle:CLDL(@"Нужен повторный вход в Spotify")]; return; }
                            CLDSpotifySearchTrack(fresh, @[q], 0, @"", ^(NSString *tid2, NSString *fn2, NSString *fa2, __unused BOOL ae2) {
                                if (tid2.length) {
                                    NSString *lbl = (fa2.length && fn2.length) ? [NSString stringWithFormat:@"%@ — %@", fa2, fn2] : (fn2 ?: q);
                                    CLDSpotifyAddTrackID(fresh, tid2, lbl, playlistID, playlistTitle, h, NO);
                                } else {
                                    [h failWithTitle:CLDL(@"Трек не найден в Spotify")];
                                }
                            });
                        });
                        return;
                    }
                    if (tid.length) {
                        NSString *lbl = (fa.length && fn.length) ? [NSString stringWithFormat:@"%@ — %@", fa, fn] : (fn ?: q);
                        CLDSpotifyAddTrackID(token, tid, lbl, playlistID, playlistTitle, h, YES);
                    } else {
                        [h failWithTitle:CLDL(@"Трек не найден в Spotify")];
                    }
                });
            }]];
            UIViewController *root = CLDMusicRootVC();
            if (root) [CLDPickerHost present:ac from:root];
        } else if (idx == 1) {
            NSString *enc = CLDEncodeQueryValue(initialQuery.length ? initialQuery : (fallbackQuery ?: @""));
            NSURL *appURL = [NSURL URLWithString:[NSString stringWithFormat:@"spotify:search:%@", enc]];
            NSURL *webURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://open.spotify.com/search/%@", enc]];
            [UIApplication.sharedApplication openURL:appURL options:@{} completionHandler:^(BOOL ok) {
                if (!ok) [UIApplication.sharedApplication openURL:webURL options:@{} completionHandler:nil];
            }];
        } else if (idx == 2) {
            CLDDownloadToFilesOnly(musicModel, aweme, fallbackQuery, nil);
        }
    }];
}

static void CLDSpotifyRunSearchAndAdd(NSString *tok, NSArray<NSString *> *queries, NSString *cleanArtist,
                                      NSString *title, id musicModel, id aweme, NSString *fallbackQuery,
                                      NSString *playlistID, NSString *playlistTitle, CLDDownloadHUD *hud,
                                      BOOL allowRefresh, void (^done)(void)) {
    CLDSpotifySearchTrack(tok, queries, 0, cleanArtist, ^(NSString *tid, NSString *fn, NSString *fa, BOOL authErr) {
        if (authErr && allowRefresh) {
            CLDSpotifyEnsureToken(YES, YES, ^(NSString *fresh) {
                if (fresh.length) {
                    CLDSpotifyRunSearchAndAdd(fresh, queries, cleanArtist, title, musicModel, aweme, fallbackQuery, playlistID, playlistTitle, hud, NO, done);
                } else {
                    [hud failWithTitle:CLDL(@"Нужен повторный вход в Spotify")];
                    if (done) done();
                }
            });
            return;
        }
        if (tid.length) {
            NSString *lbl = (fa.length && fn.length) ? [NSString stringWithFormat:@"%@ — %@", fa, fn] : (fn.length ? fn : title);
            CLDSpotifyAddTrackID(tok, tid, lbl, playlistID, playlistTitle, hud, YES);
            if (done) done();
        } else {
            [hud dismiss];
            if (done) done();
            CLDSpotifyPromptManualOrFallback(queries.firstObject ?: title, musicModel, aweme, fallbackQuery, tok, playlistID, playlistTitle);
        }
    });
}

static void CLDSpotifyAddFromTikTok(id musicModel, NSArray *externalModels, id aweme, NSString *fallbackQuery, void (^done)(void)) {
    NSString *title = nil, *artist = nil, *fileStem = nil;
    CLDExtractTrackMeta(musicModel, fallbackQuery, &title, &artist, &fileStem);

    // Detect raw generic «Оригинальный звук» with no matched PGC song
    id pgc = musicModel ? CLDSafeKV(musicModel, @"matchedPGCSound") : nil;
    NSString *pgcTitle = pgc ? CLDFirstNonEmpty(pgc, @[@"mixedTitle", @"title", @"musicName", @"songTitle"]) : @"";
    NSString *rawTitle = musicModel ? CLDFirstNonEmpty(musicModel, @[@"musicShowName", @"title", @"musicName", @"UGCMusicTitle"]) : @"";
    BOOL isUntitledOriginal = (!pgcTitle.length && CLDIsGenericOriginalTitle(rawTitle.length ? rawTitle : fallbackQuery));

    NSString *directTrackID = CLDSpotifyExtractDirectTrackID(musicModel, externalModels);

    void (^proceedWithAuthAndPlaylist)(NSString *, NSString *, NSString *) = ^(NSString *token, NSString *playlistID, NSString *playlistTitle) {
        if (directTrackID.length) {
            CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
            NSString *lbl = (artist.length && ![artist isEqualToString:@"TikTok"])
                ? [NSString stringWithFormat:@"%@ — %@", artist, title] : title;
            CLDSpotifyAddTrackID(token, directTrackID, lbl, playlistID, playlistTitle, hud, YES);
            if (done) done();
            return;
        }

        if (isUntitledOriginal) {
            if (done) done();
            CLDSpotifyPromptManualOrFallback(@"", musicModel, aweme, fallbackQuery, token, playlistID, playlistTitle);
            return;
        }

        NSMutableArray<NSString *> *queries = [NSMutableArray array];
        NSString *cleanTitle = CLDSpotifyStripDecorations(title);
        NSString *cleanArtist = (![artist isEqualToString:@"TikTok"]) ? CLDSpotifyStripDecorations(artist) : @"";
        if (cleanTitle.length && cleanArtist.length
            && [cleanTitle.lowercaseString rangeOfString:cleanArtist.lowercaseString].location == NSNotFound) {
            [queries addObject:[NSString stringWithFormat:@"%@ %@", cleanTitle, cleanArtist]];
        }
        if (cleanTitle.length && ![queries containsObject:cleanTitle]) {
            [queries addObject:cleanTitle];
        }
        if (title.length && ![queries containsObject:title]) {
            [queries addObject:title];
        }

        CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
        [hud setTitle:@"Spotify" subtitle:[NSString stringWithFormat:CLDL(@"Ищу «%@»…"), cleanTitle.length ? cleanTitle : title]];
        [hud setProgress:0.35];

        CLDSpotifyRunSearchAndAdd(token, queries, cleanArtist, title, musicModel, aweme, fallbackQuery, playlistID, playlistTitle, hud, YES, done);
    };

    // Check if we already have token + playlist ready
    NSString *savedPlID = [NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyPlaylistID];
    NSString *savedPlTitle = [NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyPlaylistTitle];
    NSString *cachedTok = CLDMusicLoadSecret(kPrefSpotifyToken);
    double cachedExp = [NSUserDefaults.standardUserDefaults doubleForKey:kPrefSpotifyTokenExp];
    BOOL tokenHot = (cachedTok.length > 30 && cachedExp > NSDate.date.timeIntervalSince1970 + 90.0);

    if (tokenHot && savedPlID.length) {
        proceedWithAuthAndPlaylist(cachedTok, savedPlID, savedPlTitle);
        return;
    }

    CLDDownloadHUD *prepHud = nil;
    if (!tokenHot && savedPlID.length) {
        prepHud = [CLDDownloadHUD showInKeyWindow];
        [prepHud setTitle:@"Spotify" subtitle:CLDL(@"Подключаюсь к Spotify…")];
        [prepHud setProgress:0.2];
    }

    CLDSpotifyEnsureToken(NO, YES, ^(NSString *token) {
        [prepHud dismiss];
        if (!token.length) {
            if (done) done();
            return;
        }
        NSString *plID = [NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyPlaylistID];
        NSString *plTitle = [NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyPlaylistTitle];
        if (plID.length) {
            proceedWithAuthAndPlaylist(token, plID, plTitle);
        } else {
            CLDSpotifyPickPlaylist(^(BOOL ready) {
                if (!ready) { if (done) done(); return; }
                NSString *newPlID = [NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyPlaylistID];
                NSString *newPlTitle = [NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyPlaylistTitle];
                NSString *freshTok = CLDMusicLoadSecret(kPrefSpotifyToken) ?: token;
                if (newPlID.length && freshTok.length) {
                    proceedWithAuthAndPlaylist(freshTok, newPlID, newPlTitle);
                } else {
                    if (done) done();
                }
            });
        }
    });
}

#pragma mark - Yandex Music: Built-in Login (WKWebView) + Playlists + Direct UGC Upload

@interface CLDYandexAuthVC : UIViewController <WKNavigationDelegate>
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, copy) NSString *capturedToken;
@property (nonatomic, assign) BOOL warmingMusicCookies;
@property (nonatomic, copy) void (^onFinish)(BOOL loggedIn);
@property (nonatomic, assign) BOOL finished;
@end

@implementation CLDYandexAuthVC
- (void)dealloc {
    _webView.navigationDelegate = nil;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithRed:0.07 green:0.06 blue:0.10 alpha:1.0];

    // Custom balanced dark header bar (avoids iOS 26 Liquid Glass UINavigationBar pill overflow & misalignment)
    UIView *header = [UIView new];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.backgroundColor = [UIColor colorWithRed:0.09 green:0.08 blue:0.13 alpha:1.0];
    [self.view addSubview:header];

    UIView *grabber = [UIView new];
    grabber.translatesAutoresizingMaskIntoConstraints = NO;
    grabber.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.24];
    grabber.layer.cornerRadius = 2.0;
    [header addSubview:grabber];

    UIButton *cancelBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    cancelBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [cancelBtn setTitle:CLDL(@"Отмена") forState:UIControlStateNormal];
    [cancelBtn setTitleColor:[UIColor colorWithWhite:0.95 alpha:0.92] forState:UIControlStateNormal];
    cancelBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    cancelBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.11];
    cancelBtn.layer.cornerRadius = 16.0;
    cancelBtn.layer.cornerCurve = kCACornerCurveContinuous;
    cancelBtn.layer.borderWidth = 0.7;
    cancelBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
    cancelBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 13, 0, 13);
    [cancelBtn setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [cancelBtn setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [cancelBtn addTarget:self action:@selector(cancelTap) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:cancelBtn];

    UIButton *doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    doneBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [doneBtn setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    [doneBtn setTitleColor:[UIColor colorWithRed:0.09 green:0.08 blue:0.10 alpha:1.0] forState:UIControlStateNormal];
    doneBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
    doneBtn.backgroundColor = [UIColor colorWithRed:1.0 green:0.80 blue:0.0 alpha:1.0];
    doneBtn.layer.cornerRadius = 16.0;
    doneBtn.layer.cornerCurve = kCACornerCurveContinuous;
    doneBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
    [doneBtn setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [doneBtn setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [doneBtn addTarget:self action:@selector(doneTap) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:doneBtn];

    UILabel *titleLbl = [UILabel new];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    titleLbl.text = CLDL(@"Яндекс Музыка");
    titleLbl.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightBold];
    titleLbl.textColor = [UIColor colorWithWhite:0.97 alpha:1.0];
    titleLbl.textAlignment = NSTextAlignmentCenter;
    titleLbl.adjustsFontSizeToFitWidth = YES;
    titleLbl.minimumScaleFactor = 0.80;
    titleLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    [titleLbl setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [header addSubview:titleLbl];

    UIView *divider = [UIView new];
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    divider.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    [header addSubview:divider];

    WKWebViewConfiguration *cfg = [WKWebViewConfiguration new];
    cfg.websiteDataStore = WKWebsiteDataStore.defaultDataStore;
    _webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:cfg];
    _webView.translatesAutoresizingMaskIntoConstraints = NO;
    _webView.navigationDelegate = self;
    _webView.customUserAgent = kDesktopSafariUA;
    _webView.opaque = NO;
    _webView.backgroundColor = self.view.backgroundColor;
    [self.view addSubview:_webView];

    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _spinner.translatesAutoresizingMaskIntoConstraints = NO;
    _spinner.color = UIColor.whiteColor;
    _spinner.hidesWhenStopped = YES;
    [self.view addSubview:_spinner];

    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [header.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [header.heightAnchor constraintEqualToConstant:60.0],

        [grabber.topAnchor constraintEqualToAnchor:header.topAnchor constant:7.0],
        [grabber.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [grabber.widthAnchor constraintEqualToConstant:36.0],
        [grabber.heightAnchor constraintEqualToConstant:4.0],

        [cancelBtn.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16.0],
        [cancelBtn.centerYAnchor constraintEqualToAnchor:header.centerYAnchor constant:5.0],
        [cancelBtn.heightAnchor constraintEqualToConstant:32.0],

        [doneBtn.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-16.0],
        [doneBtn.centerYAnchor constraintEqualToAnchor:cancelBtn.centerYAnchor],
        [doneBtn.heightAnchor constraintEqualToConstant:32.0],

        [titleLbl.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [titleLbl.centerYAnchor constraintEqualToAnchor:cancelBtn.centerYAnchor],
        [titleLbl.leadingAnchor constraintGreaterThanOrEqualToAnchor:cancelBtn.trailingAnchor constant:10.0],
        [titleLbl.trailingAnchor constraintLessThanOrEqualToAnchor:doneBtn.leadingAnchor constant:-10.0],

        [divider.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [divider.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [divider.bottomAnchor constraintEqualToAnchor:header.bottomAnchor],
        [divider.heightAnchor constraintEqualToConstant:0.5],

        [_webView.topAnchor constraintEqualToAnchor:header.bottomAnchor],
        [_webView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_webView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_webView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_spinner.centerYAnchor constraintEqualToAnchor:_webView.centerYAnchor],
    ]];

    [_spinner startAnimating];
    [_webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:kYMOAuthURL]]];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if ((self.isBeingDismissed || self.presentingViewController == nil) && !_finished) {
        _finished = YES;
        void (^cb)(BOOL) = self.onFinish;
        self.onFinish = nil;
        if (cb) cb(NO);
    }
}

- (void)cancelTap {
    if (_finished) return;
    _finished = YES;
    void (^cb)(BOOL) = self.onFinish;
    self.onFinish = nil;
    [self dismissViewControllerAnimated:YES completion:^{ if (cb) cb(NO); }];
}

- (void)doneTap {
    [self captureCookiesAndFinishWithToken:CLDMusicLoadSecret(kPrefYMToken)];
}

- (NSString *)extractAccessTokenFromURL:(NSURL *)url {
    NSString *abs = url.absoluteString;
    if (!abs.length) return nil;
    NSRange r = [abs rangeOfString:@"access_token="];
    if (r.location == NSNotFound) return nil;
    NSString *tail = [abs substringFromIndex:NSMaxRange(r)];
    NSRange amp = [tail rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"&#"]];
    NSString *tok = amp.location != NSNotFound ? [tail substringToIndex:amp.location] : tail;
    return tok.length >= 10 ? tok : nil;
}

- (void)captureCookiesAndFinishWithToken:(NSString *)token {
    if (_finished) return;
    [WKWebsiteDataStore.defaultDataStore.httpCookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
        NSMutableArray<NSString *> *pairs = [NSMutableArray array];
        BOOL hasSession = NO;
        for (NSHTTPCookie *c in cookies) {
            if (CLDHostMatchesDomain(c.domain, @"yandex.ru") || CLDHostMatchesDomain(c.domain, @"yandex.net")) {
                [pairs addObject:[NSString stringWithFormat:@"%@=%@", c.name, c.value]];
                if ([c.name isEqualToString:@"Session_id"]) hasSession = YES;
            }
        }
        if (token.length) CLDMusicSaveSecret(kPrefYMToken, token);
        if (pairs.count) CLDMusicSaveSecret(kPrefYMCookie, [pairs componentsJoinedByString:@"; "]);
        BOOL ok = (token.length > 0);
        (void)hasSession;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.finished) return;
            self.finished = YES;
            void (^cb)(BOOL) = self.onFinish;
            self.onFinish = nil;
            [self dismissViewControllerAnimated:YES completion:^{ if (cb) cb(ok); }];
        });
    }];
}

- (void)beginWarmMusicCookiesForToken:(NSString *)tok {
    if (_finished || _warmingMusicCookies) return;
    _warmingMusicCookies = YES;
    _capturedToken = [tok copy];
    if (tok.length) CLDMusicSaveSecret(kPrefYMToken, tok);
    [_spinner startAnimating];
    // Visit music.yandex.ru briefly so Yandex sets Session_id / yandexuid / _yasc cookies for ugc-upload.jsx
    [_webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://music.yandex.ru/"]]];
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (ws && !ws.finished) [ws captureCookiesAndFinishWithToken:ws.capturedToken];
    });
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *u = navigationAction.request.URL;
    NSString *scheme = u.scheme.lowercaseString ?: @"";
    if (!([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"about"])) {
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }
    if ([scheme isEqualToString:@"https"] &&
        (CLDHostMatchesDomain(u.host, @"yandex.ru") || CLDHostMatchesDomain(u.host, @"yandex.net"))) {
        NSString *tok = [self extractAccessTokenFromURL:u];
        if (tok.length) {
            CLDMusicSaveSecret(kPrefYMToken, tok);
            decisionHandler(WKNavigationActionPolicyCancel);
            [self beginWarmMusicCookiesForToken:tok];
            return;
        }
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    [_spinner stopAnimating];
    NSURL *u = webView.URL;
    BOOL isHttps = [u.scheme.lowercaseString isEqualToString:@"https"];
    NSString *host = u.host.lowercaseString ?: @"";
    if (_warmingMusicCookies) {
        if (isHttps && CLDHostMatchesDomain(host, @"music.yandex.ru")) {
            [self captureCookiesAndFinishWithToken:_capturedToken];
            return;
        }
    }
    if (isHttps && (CLDHostMatchesDomain(host, @"yandex.ru") || CLDHostMatchesDomain(host, @"yandex.net"))) {
        NSString *tok = [self extractAccessTokenFromURL:u];
        if (tok.length) {
            [self beginWarmMusicCookiesForToken:tok];
        }
    }
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [_spinner stopAnimating];
    if (_warmingMusicCookies && _capturedToken.length) {
        [self captureCookiesAndFinishWithToken:_capturedToken];
    }
}
@end

static void CLDFetchYandexCookies(void (^completion)(NSString *cookieHeader)) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [WKWebsiteDataStore.defaultDataStore.httpCookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
            NSMutableArray<NSString *> *pairs = [NSMutableArray array];
            for (NSHTTPCookie *c in cookies) {
                if (CLDHostMatchesDomain(c.domain, @"yandex.ru") || CLDHostMatchesDomain(c.domain, @"yandex.net")) {
                    [pairs addObject:[NSString stringWithFormat:@"%@=%@", c.name, c.value]];
                }
            }
            NSString *hdr = pairs.count ? [pairs componentsJoinedByString:@"; "] : (CLDMusicLoadSecret(kPrefYMCookie) ?: @"");
            if (pairs.count) CLDMusicSaveSecret(kPrefYMCookie, hdr);
            completion(hdr);
        }];
    });
}

static void CLDYandexPresentLogin(void (^completion)(BOOL loggedIn)) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *host = CLDMusicTopVC();
        if (!host) { if (completion) completion(NO); return; }
        CLDYandexAuthVC *vc = [CLDYandexAuthVC new];
        vc.modalPresentationStyle = UIModalPresentationPageSheet;
        vc.onFinish = completion;
        [CLDPickerHost present:vc from:host];
    });
}

static void CLDYandexFetchPlaylists(void (^completion)(NSString *uid, NSArray<NSDictionary *> *playlists, BOOL authError)) {
    NSString *token = CLDMusicLoadSecret(kPrefYMToken) ?: @"";
    if (!token.length) { completion(nil, nil, YES); return; }

    NSMutableURLRequest *stReq = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://api.music.yandex.net/account/status"]];
    stReq.timeoutInterval = 10.0;
    [stReq setValue:[NSString stringWithFormat:@"OAuth %@", token] forHTTPHeaderField:@"Authorization"];
    [[NSURLSession.sharedSession dataTaskWithRequest:stReq completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        if (code == 401 || code == 403) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, YES); });
            return;
        }
        id obj = (!e && d.length) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSDictionary *res = [obj isKindOfClass:NSDictionary.class] ? obj[@"result"] : nil;
        id rawAcc = [res isKindOfClass:NSDictionary.class] ? res[@"account"] : nil;
        NSDictionary *acc = [rawAcc isKindOfClass:NSDictionary.class] ? (NSDictionary *)rawAcc : nil;
        id rawUid = acc[@"uid"];
        NSString *uid = ([rawUid isKindOfClass:NSNumber.class] || [rawUid isKindOfClass:NSString.class]) ? [rawUid description] : [NSUserDefaults.standardUserDefaults stringForKey:kPrefYMUID];
        if (!uid.length || [uid isEqualToString:@"<null>"]) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, YES); });
            return;
        }
        [NSUserDefaults.standardUserDefaults setObject:uid forKey:kPrefYMUID];

        NSURL *plURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://api.music.yandex.net/users/%@/playlists/list", CLDEncodeQueryValue(uid)]];
        if (!plURL) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, YES); });
            return;
        }
        NSMutableURLRequest *plReq = [NSMutableURLRequest requestWithURL:plURL];
        plReq.timeoutInterval = 10.0;
        [plReq setValue:[NSString stringWithFormat:@"OAuth %@", token] forHTTPHeaderField:@"Authorization"];
        [[NSURLSession.sharedSession dataTaskWithRequest:plReq completionHandler:^(NSData *pd, NSURLResponse *pr, NSError *pe) {
            NSInteger pcode = [pr isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)pr).statusCode : 0;
            if (pcode == 401 || pcode == 403) {
                dispatch_async(dispatch_get_main_queue(), ^{ completion(uid, nil, YES); });
                return;
            }
            id pobj = (!pe && pd.length) ? [NSJSONSerialization JSONObjectWithData:pd options:0 error:nil] : nil;
            NSArray *raw = [pobj isKindOfClass:NSDictionary.class] ? pobj[@"result"] : nil;
            NSMutableArray<NSDictionary *> *pls = [NSMutableArray array];
            if ([raw isKindOfClass:NSArray.class]) {
                for (id item in raw) {
                    if (![item isKindOfClass:NSDictionary.class]) continue;
                    NSNumber *kind = item[@"kind"];
                    NSString *title = item[@"title"];
                    // Yandex allows UGC uploads into user playlists (kind >= 1000)
                    if ([kind isKindOfClass:NSNumber.class] && kind.integerValue >= 1000 && [title isKindOfClass:NSString.class] && title.length) {
                        [pls addObject:@{@"kind": kind, @"title": title}];
                    }
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{ completion(uid, pls, NO); });
        }] resume];
    }] resume];
}

static void CLDYandexCreatePlaylist(NSString *uid, NSString *title, void (^completion)(NSNumber *kind, NSString *createdTitle)) {
    NSString *token = CLDMusicLoadSecret(kPrefYMToken) ?: @"";
    if (!uid.length || !token.length) { completion(nil, nil); return; }
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"https://api.music.yandex.net/users/%@/playlists/create", CLDEncodeQueryValue(uid)]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 10.0;
    [req setValue:[NSString stringWithFormat:@"OAuth %@", token] forHTTPHeaderField:@"Authorization"];
    [req setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    NSString *body = [NSString stringWithFormat:@"title=%@&visibility=private", CLDEncodeQueryValue(title)];
    req.HTTPBody = [body dataUsingEncoding:NSUTF8StringEncoding];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, __unused NSURLResponse *r, NSError *e) {
        id obj = (!e && d.length) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSDictionary *res = [obj isKindOfClass:NSDictionary.class] ? obj[@"result"] : nil;
        NSNumber *kind = [res isKindOfClass:NSDictionary.class] ? res[@"kind"] : nil;
        NSString *t = ([res isKindOfClass:NSDictionary.class] && [res[@"title"] isKindOfClass:NSString.class]) ? res[@"title"] : title;
        dispatch_async(dispatch_get_main_queue(), ^{
            completion([kind isKindOfClass:NSNumber.class] ? kind : nil, t);
        });
    }] resume];
}

static void CLDYandexPickPlaylist(void (^completion)(BOOL ready)) {
    CLDYandexFetchPlaylists(^(NSString *uid, NSArray<NSDictionary *> *playlists, BOOL authError) {
        if (authError || !uid.length) {
            CLDYandexPresentLogin(^(BOOL ok) {
                if (ok) CLDYandexPickPlaylist(completion);
                else if (completion) completion(NO);
            });
            return;
        }
        UIViewController *host = CLDMusicTopVC();
        if (!host) { if (completion) completion(NO); return; }

        NSMutableArray<NSString *> *actions = [NSMutableArray array];
        NSMutableArray<NSString *> *symbols = [NSMutableArray array];
        for (NSDictionary *p in playlists) {
            [actions addObject:p[@"title"]];
            [symbols addObject:@"music.note.list"];
        }
        [actions addObject:CLDL(@"+ Создать плейлист «MeowTok»")];
        [symbols addObject:@"plus.circle.fill"];

        [CLDSheet showActionsFrom:host
                            title:CLDL(@"Плейлист Яндекс Музыки")
                         subtitle:CLDL(@"Скачанные треки из TikTok будут загружаться напрямую в выбранный плейлист")
                          actions:actions
                          symbols:symbols
                      destructive:-1
                           onPick:^(NSInteger idx) {
            if (idx < 0) { if (completion) completion(NO); return; }
            if ((NSUInteger)idx < playlists.count) {
                NSDictionary *picked = playlists[(NSUInteger)idx];
                [NSUserDefaults.standardUserDefaults setObject:picked[@"kind"] forKey:kPrefYMPlaylistKind];
                [NSUserDefaults.standardUserDefaults setObject:picked[@"title"] forKey:kPrefYMPlaylistTitle];
                if (completion) completion(YES);
            } else {
                CLDDownloadHUD *h = [CLDDownloadHUD showInKeyWindow];
                [h setTitle:CLDL(@"Яндекс Музыка") subtitle:CLDL(@"Создаю плейлист «MeowTok»…")];
                CLDYandexCreatePlaylist(uid, @"MeowTok", ^(NSNumber *kind, NSString *t) {
                    if (kind) {
                        [NSUserDefaults.standardUserDefaults setObject:kind forKey:kPrefYMPlaylistKind];
                        [NSUserDefaults.standardUserDefaults setObject:(t ?: @"MeowTok") forKey:kPrefYMPlaylistTitle];
                        [h finishWithTitle:CLDL(@"Плейлист создан") subtitle:(t ?: @"MeowTok")];
                        if (completion) completion(YES);
                    } else {
                        [h failWithTitle:CLDL(@"Не удалось создать плейлист")];
                        if (completion) completion(NO);
                    }
                });
            }
        } onCancel:^{
            if (completion) completion(NO);
        }];
    });
}

static NSString *CLDExtractPostTargetFromJSON(id obj) {
    if (![obj isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *d = (NSDictionary *)obj;
    for (NSString *k in @[@"post-target", @"postTarget", @"uploadUrl", @"upload-url", @"url"]) {
        id v = d[k];
        if ([v isKindOfClass:NSString.class]) {
            NSString *s = (NSString *)v;
            if ([s hasPrefix:@"http"] || [s hasPrefix:@"//"]) return s;
        }
    }
    id res = d[@"result"];
    if ([res isKindOfClass:NSDictionary.class]) {
        return CLDExtractPostTargetFromJSON(res);
    }
    return nil;
}

static NSString *CLDExtractErrorFromJSON(id obj) {
    if (![obj isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *d = (NSDictionary *)obj;
    id err = d[@"error"];
    if ([err isKindOfClass:NSString.class] && [(NSString *)err length]) return (NSString *)err;
    if ([err isKindOfClass:NSDictionary.class]) {
        id msg = err[@"message"] ?: err[@"name"];
        if ([msg isKindOfClass:NSString.class] && [(NSString *)msg length]) return (NSString *)msg;
    }
    return nil;
}

/// Offscreen WKWebView helper: executes ugc-upload.jsx directly in music.yandex.ru origin
/// with Safari's authentic cookie jar (including HttpOnly / SameSite cookies).
@interface CLDYMWebFetcher : NSObject <WKNavigationDelegate>
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, copy) NSString *fetchPath;
@property (nonatomic, copy) void (^completion)(NSString *postTarget, NSString *errMsg);
@property (nonatomic, assign) BOOL done;
- (void)finishWithTarget:(NSString *)target error:(NSString *)err;
@end

static CLDYMWebFetcher *gYMWebFetcher = nil;

@implementation CLDYMWebFetcher
- (void)finishWithTarget:(NSString *)target error:(NSString *)err {
    if (_done) return;
    _done = YES;
    [_webView stopLoading];
    [_webView removeFromSuperview];
    _webView.navigationDelegate = nil;
    _webView = nil;
    void (^cb)(NSString *, NSString *) = _completion;
    _completion = nil;
    if (gYMWebFetcher == self) gYMWebFetcher = nil;
    if (cb) cb(target, err);
}

- (void)startWithPath:(NSString *)path completion:(void (^)(NSString *postTarget, NSString *errMsg))completion {
    _fetchPath = [path copy];
    _completion = [completion copy];
    dispatch_async(dispatch_get_main_queue(), ^{
        WKWebViewConfiguration *cfg = [WKWebViewConfiguration new];
        cfg.websiteDataStore = WKWebsiteDataStore.defaultDataStore;
        self.webView = [[WKWebView alloc] initWithFrame:CGRectMake(0, 0, 2, 2) configuration:cfg];
        self.webView.navigationDelegate = self;
        self.webView.customUserAgent = kDesktopSafariUA;
        self.webView.alpha = 0.01;
        self.webView.userInteractionEnabled = NO;
        UIView *hostView = CLDMusicTopVC().view;
        if (hostView) [hostView addSubview:self.webView];
        [self.webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://music.yandex.ru/robots.txt"]]];
        __weak typeof(self) ws = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(9.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [ws finishWithTarget:nil error:@"timeout"];
        });
    });
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (_done) return;
    // Pass path via WKWebView arguments dictionary (never interpolate strings into JS source).
    NSString *js =
        @"return await (async()=>{"
        @"try{"
        @"const r=await fetch(fetchPath,{credentials:'include',headers:{'X-Requested-With':'XMLHttpRequest','X-Retpath-Y':'https://music.yandex.ru'}});"
        @"const t=await r.text();"
        @"return JSON.stringify({code:r.status,body:t});"
        @"}catch(e){return JSON.stringify({code:0,err:String(e)});}"
        @"})();";
    __weak typeof(self) ws = self;
    [webView callAsyncJavaScript:js arguments:@{ @"fetchPath": _fetchPath ?: @"" } inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id result, NSError *error) {
        if (!ws || ws.done) return;
        NSString *raw = [result isKindOfClass:NSString.class] ? (NSString *)result : nil;
        NSDictionary *wrap = raw.length ? [NSJSONSerialization JSONObjectWithData:[raw dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
        NSInteger code = [wrap[@"code"] integerValue];
        NSString *body = [wrap[@"body"] isKindOfClass:NSString.class] ? wrap[@"body"] : @"";
        id obj = body.length ? [NSJSONSerialization JSONObjectWithData:[body dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
        NSString *pt = CLDExtractPostTargetFromJSON(obj);
        if (pt.length) {
            [ws finishWithTarget:pt error:nil];
        } else {
            NSString *eMsg = CLDExtractErrorFromJSON(obj) ?: (error.localizedDescription ?: [NSString stringWithFormat:@"HTTP %ld", (long)code]);
            CLDLog(@"yandex wk fetch failed (HTTP %ld)", (long)code);
            [ws finishWithTarget:nil error:eMsg];
        }
    }];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self finishWithTarget:nil error:error.localizedDescription];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self finishWithTarget:nil error:error.localizedDescription];
}

- (void)dealloc {
    _webView.navigationDelegate = nil;
    [_webView removeFromSuperview];
}
@end

static void CLDYandexUploadMultipart(NSString *postTarget, NSURL *fileURL, NSString *cookieHdr, NSString *token,
                                     void (^completion)(BOOL ok, BOOL needAuth, NSString *errMsg)) {
    NSString *target = [postTarget hasPrefix:@"//"] ? [@"https:" stringByAppendingString:postTarget] : postTarget;
    NSURL *u = [NSURL URLWithString:target];
    // Strict HTTPS + Yandex upload host allowlist so credentials/audio can never be sent to arbitrary hosts.
    BOOL validHost = CLDIsSafeHTTPSURL(u) && (CLDHostMatchesDomain(u.host, @"yandex.net") || CLDHostMatchesDomain(u.host, @"yandex.ru"));
    if (!validHost || !fileURL) {
        if (fileURL) [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, NO, CLDL(@"Некорректный адрес загрузки")); });
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *fileData = [NSData dataWithContentsOfURL:fileURL];
        if (!fileData.length) {
            [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, NO, CLDL(@"Пустой аудиофайл для загрузки")); });
            return;
        }

        NSString *boundary = [NSString stringWithFormat:@"----MeowTokYM%@", NSUUID.UUID.UUIDString];
        NSCharacterSet *hdrBad = [NSCharacterSet characterSetWithCharactersInString:@"\"\\\r\n\0"];
        NSString *rawFN = fileURL.lastPathComponent ?: @"track.mp3";
        NSString *fileName = [[rawFN componentsSeparatedByCharactersInSet:hdrBad] componentsJoinedByString:@"_"];
        if (!fileName.length) fileName = @"track.mp3";
        NSString *mime = [fileName.lowercaseString hasSuffix:@".m4a"] ? @"audio/mp4" : @"audio/mpeg";

        NSMutableData *body = [NSMutableData dataWithCapacity:fileData.length + 512];
        [body appendData:[[NSString stringWithFormat:@"--%@\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
        [body appendData:[[NSString stringWithFormat:@"Content-Disposition: form-data; name=\"file\"; filename=\"%@\"\r\n", fileName] dataUsingEncoding:NSUTF8StringEncoding]];
        [body appendData:[[NSString stringWithFormat:@"Content-Type: %@\r\n\r\n", mime] dataUsingEncoding:NSUTF8StringEncoding]];
        [body appendData:fileData];
        [body appendData:[[NSString stringWithFormat:@"\r\n--%@--\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];

        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u];
        req.HTTPMethod = @"POST";
        req.timeoutInterval = 45.0;
        req.HTTPBody = body;
        [req setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary] forHTTPHeaderField:@"Content-Type"];
        [req setValue:kDesktopSafariUA forHTTPHeaderField:@"User-Agent"];
        [req setValue:@"https://music.yandex.ru" forHTTPHeaderField:@"Origin"];
        [req setValue:@"https://music.yandex.ru/" forHTTPHeaderField:@"Referer"];
        BOOL presigned = [target containsString:@"sign="];
        if (cookieHdr.length && !presigned) [req setValue:cookieHdr forHTTPHeaderField:@"Cookie"];
        if (token.length && !presigned) {
            [req setValue:[NSString stringWithFormat:@"OAuth %@", token] forHTTPHeaderField:@"Authorization"];
        }

        [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
            NSString *respStr = d.length ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : @"";
            if (code == 401 || code == 403) {
                dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, YES, CLDL(@"Нужно войти в Яндекс заново")); });
                return;
            }
            id obj = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            NSString *resVal = [obj isKindOfClass:NSDictionary.class] ? [obj[@"result"] description] : nil;
            NSString *errVal = CLDExtractErrorFromJSON(obj);
            BOOL ok = (!e && code >= 200 && code < 300 && !errVal.length &&
                       (!resVal.length || [resVal isEqualToString:@"CREATED"] || [resVal isEqualToString:@"UPLOADED"] || [respStr containsString:@"CREATED"]));
            if (ok) {
                [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
            } else {
                CLDLog(@"yandex ugc post failed (HTTP %ld): %@", (long)code, e.localizedDescription ?: @"");
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(ok, NO, errVal.length ? errVal : (e.localizedDescription ?: [NSString stringWithFormat:@"HTTP %ld", (long)code]));
            });
        }] resume];
    });
}

static void CLDYandexObtainUploadTarget(NSString *uid, NSNumber *kind, NSString *fileName,
                                        NSString *token, NSString *cookieHdr,
                                        void (^completion)(NSString *postTarget, BOOL needAuth, NSString *errMsg)) {
    NSString *encName = CLDEncodeQueryValue(fileName);
    NSString *webPath = [NSString stringWithFormat:
        @"/handlers/ugc-upload.jsx?filename=%@&kind=%@&visibility=private&lang=ru&external-domain=music.yandex.ru&overembed=false",
        encName, kind];

    void (^tryWebWK)(NSString *) = ^(NSString *prevErr) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gYMWebFetcher) { [gYMWebFetcher finishWithTarget:nil error:@"superseded"]; }
            gYMWebFetcher = [CLDYMWebFetcher new];
            [gYMWebFetcher startWithPath:webPath completion:^(NSString *pt, NSString *wkErr) {
                if (pt.length) {
                    completion(pt, NO, nil);
                } else {
                    NSString *bestErr = prevErr.length ? prevErr : wkErr;
                    BOOL authNeeded = [bestErr containsString:@"401"] || [bestErr containsString:@"403"] || [bestErr containsString:@"no-session"] || [bestErr containsString:@"Unauthorized"];
                    completion(nil, authNeeded, bestErr);
                }
            }];
        });
    };

    void (^tryWebSession)(NSString *) = ^(NSString *prevErr) {
        NSString *webURLStr = [@"https://music.yandex.ru" stringByAppendingString:webPath];
        NSMutableURLRequest *wreq = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:webURLStr]];
        wreq.HTTPMethod = @"GET";
        wreq.timeoutInterval = 15.0;
        [wreq setValue:kDesktopSafariUA forHTTPHeaderField:@"User-Agent"];
        [wreq setValue:@"https://music.yandex.ru/" forHTTPHeaderField:@"Referer"];
        [wreq setValue:@"https://music.yandex.ru" forHTTPHeaderField:@"Origin"];
        [wreq setValue:@"https://music.yandex.ru" forHTTPHeaderField:@"X-Retpath-Y"];
        [wreq setValue:@"XMLHttpRequest" forHTTPHeaderField:@"X-Requested-With"];
        [wreq setValue:@"application/json, text/javascript, */*; q=0.01" forHTTPHeaderField:@"Accept"];
        if (cookieHdr.length) [wreq setValue:cookieHdr forHTTPHeaderField:@"Cookie"];
        [[NSURLSession.sharedSession dataTaskWithRequest:wreq completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
            id obj = (!e && d.length) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            NSString *pt = CLDExtractPostTargetFromJSON(obj);
            if (pt.length) {
                dispatch_async(dispatch_get_main_queue(), ^{ completion(pt, NO, nil); });
                return;
            }
            NSString *err2 = CLDExtractErrorFromJSON(obj) ?: [NSString stringWithFormat:@"HTTP %ld", (long)code];
            CLDLog(@"yandex ugc-upload web failed (%ld): %@", (long)code, err2);
            tryWebWK(prevErr.length ? prevErr : err2);
        }] resume];
    };

    // Tier 1: Official Yandex Music Mobile OAuth API (POST /loader/upload-url — verified live, works with OAuth token alone!)
    if (token.length && uid.length) {
        NSString *encUID = CLDEncodeQueryValue(uid);
        NSString *apiURLStr = [NSString stringWithFormat:
            @"https://api.music.yandex.net/loader/upload-url?uid=%@&playlist-id=%@:%@&path=%@",
            encUID, encUID, kind, encName];
        NSMutableURLRequest *areq = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:apiURLStr]];
        areq.HTTPMethod = @"POST";
        areq.HTTPBody = [NSData data];
        areq.timeoutInterval = 15.0;
        [areq setValue:[NSString stringWithFormat:@"OAuth %@", token] forHTTPHeaderField:@"Authorization"];
        [areq setValue:@"YandexMusicAndroid/24023621" forHTTPHeaderField:@"X-Yandex-Music-Client"];
        [areq setValue:@"application/json" forHTTPHeaderField:@"Accept"];
        [[NSURLSession.sharedSession dataTaskWithRequest:areq completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
            NSString *rawStr = d.length ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : @"";
            id obj = (!e && d.length) ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            NSString *pt = CLDExtractPostTargetFromJSON(obj);
            if (pt.length) {
                dispatch_async(dispatch_get_main_queue(), ^{ completion(pt, NO, nil); });
                return;
            }
            NSString *err1 = CLDExtractErrorFromJSON(obj) ?: (code ? [NSString stringWithFormat:@"API %ld", (long)code] : (e.localizedDescription ?: @"network"));
            CLDLog(@"yandex POST /loader/upload-url failed (%ld): %@", (long)code, rawStr.length > 260 ? [rawStr substringToIndex:260] : rawStr);
            if (code == 401) {
                dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, YES, err1); });
                return;
            }
            tryWebSession(err1);
        }] resume];
        return;
    }

    tryWebSession(nil);
}

static void CLDYandexUploadAudioToPlaylist(NSURL *fileURL, NSNumber *kind, NSString *playlistTitle,
                                           CLDDownloadHUD *hud, BOOL allowRelogin) {
    CLDFetchYandexCookies(^(NSString *cookieHdr) {
        NSString *token = CLDMusicLoadSecret(kPrefYMToken) ?: @"";
        NSString *uid = [NSUserDefaults.standardUserDefaults stringForKey:kPrefYMUID] ?: @"";
        NSString *fileName = fileURL.lastPathComponent ?: @"track.mp3";

        dispatch_async(dispatch_get_main_queue(), ^{
            [hud setTitle:CLDL(@"Яндекс Музыка") subtitle:[NSString stringWithFormat:CLDL(@"Загрузка в «%@»…"), playlistTitle]];
            [hud setProgress:0.72];
        });

        void (^proceedWithUID)(NSString *) = ^(NSString *resolvedUID) {
            CLDYandexObtainUploadTarget(resolvedUID, kind, fileName, token, cookieHdr, ^(NSString *postTarget, BOOL needAuth, NSString *errMsg) {
                if (!postTarget.length) {
                    if (allowRelogin && (needAuth || !cookieHdr.length)) {
                        [hud failWithTitle:CLDL(@"Войди в Яндекс Музыку")];
                        CLDYandexPresentLogin(^(BOOL ok) {
                            if (ok) {
                                CLDDownloadHUD *h2 = [CLDDownloadHUD showInKeyWindow];
                                CLDYandexUploadAudioToPlaylist(fileURL, kind, playlistTitle, h2, NO);
                            } else {
                                [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                            }
                        });
                        return;
                    }
                    NSString *reason = errMsg.length
                        ? [NSString stringWithFormat:CLDL(@"Ответ Яндекса: %@ (проверь сессию или сохрани в Файлы)"), errMsg]
                        : CLDL(@"Не удалось получить ссылку загрузки от Яндекса");
                    [hud failWithTitle:reason];
                    UIViewController *top = CLDMusicTopVC();
                    if (top) {
                        [CLDSheet showActionsFrom:top
                                            title:CLDL(@"Не удалось загрузить в Яндекс")
                                         subtitle:reason
                                          actions:@[CLDL(@"Сохранить аудио в Файлы"), CLDL(@"Сменить плейлист"), CLDL(@"Войти в Яндекс заново")]
                                          symbols:@[@"square.and.arrow.down", @"music.note.list", @"person.crop.circle"]
                                      destructive:-1
                                           onPick:^(NSInteger idx) {
                            if (idx == 0) {
                                [CLDMusicDocPicker.shared exportFile:fileURL from:CLDMusicTopVC() completion:^(__unused BOOL saved) {
                                    [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                                }];
                            } else if (idx == 1) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                CLDYandexPickPlaylist(^(BOOL ok) {
                                    if (ok) {
                                        NSNumber *nk = [NSUserDefaults.standardUserDefaults objectForKey:kPrefYMPlaylistKind];
                                        NSString *nt = [NSUserDefaults.standardUserDefaults stringForKey:kPrefYMPlaylistTitle] ?: @"MeowTok";
                                        CLDYandexUploadAudioToPlaylist(fileURL, nk, nt, [CLDDownloadHUD showInKeyWindow], NO);
                                    } else {
                                        [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                                    }
                                });
                            });
                            else if (idx == 2) CLDYandexPresentLogin(^(BOOL ok) {
                                if (ok) CLDYandexUploadAudioToPlaylist(fileURL, kind, playlistTitle, [CLDDownloadHUD showInKeyWindow], NO);
                                else [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                            });
                            else {
                                [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                            }
                        } onCancel:^{
                            [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                        }];
                    } else {
                        [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                    }
                    return;
                }

                dispatch_async(dispatch_get_main_queue(), ^{ [hud setProgress:0.86]; });
                CLDYandexUploadMultipart(postTarget, fileURL, cookieHdr, token, ^(BOOL ok, BOOL postNeedAuth, NSString *postErr) {
                    if (ok) {
                        [hud finishWithTitle:CLDL(@"Добавлено в Яндекс Музыку")
                                    subtitle:[NSString stringWithFormat:CLDL(@"Плейлист «%@»"), playlistTitle]];
                    } else if (postNeedAuth && allowRelogin) {
                        [hud failWithTitle:CLDL(@"Сессия Яндекса истекла")];
                        CLDYandexPresentLogin(^(BOOL relogOk) {
                            if (relogOk) CLDYandexUploadAudioToPlaylist(fileURL, kind, playlistTitle, [CLDDownloadHUD showInKeyWindow], NO);
                            else [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                        });
                    } else {
                        [hud failWithTitle:postErr ?: CLDL(@"Ошибка загрузки в Яндекс Музыку")];
                        UIViewController *top = CLDMusicTopVC();
                        if (top) {
                            [CLDSheet showActionsFrom:top
                                                title:CLDL(@"Ошибка загрузки в Яндекс")
                                             subtitle:postErr
                                              actions:@[CLDL(@"Сохранить аудио в Файлы")]
                                              symbols:@[@"square.and.arrow.down"]
                                          destructive:-1
                                               onPick:^(NSInteger idx) {
                                if (idx == 0) {
                                    [CLDMusicDocPicker.shared exportFile:fileURL from:CLDMusicTopVC() completion:^(__unused BOOL saved) {
                                        [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                                    }];
                                } else {
                                    [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                                }
                            } onCancel:^{
                                [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                            }];
                        } else {
                            [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                        }
                    }
                });
            });
        };

        if (uid.length || !token.length) {
            proceedWithUID(uid);
        } else {
            // Fetch uid once so Tier 1 OAuth API (/loader/upload-url?playlist-id=uid:kind) always has uid
            CLDYandexFetchPlaylists(^(NSString *fetchedUID, __unused NSArray *pls, __unused BOOL authErr) {
                proceedWithUID(fetchedUID ?: @"");
            });
        }
    });
}

#pragma mark - Public Entry Points (Yandex Music UGC / Direct Spotify API / Optional MP3 Export)

static void CLDDownloadToFilesOnly(id musicModel, id aweme, NSString *fallbackQuery, void (^done)(void)) {
    NSString *title = nil, *artist = nil, *fileStem = nil;
    CLDExtractTrackMeta(musicModel, fallbackQuery, &title, &artist, &fileStem);
    NSArray<NSURL *> *urls = CLDExtractAudioURLs(musicModel, aweme);

    CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
    [hud setTitle:CLDL(@"Скачивание MP3")
         subtitle:[NSString stringWithFormat:CLDL(@"Скачиваю «%@»…"), title]];
    [hud setProgress:0.15];

    if (!urls.count) {
        [hud failWithTitle:CLDL(@"Не найден аудиофайл этого звука")];
        if (done) done();
        return;
    }

    CLDDownloadAudioFromURLList(urls, 0, title, artist, fileStem, hud, ^(NSURL *fileURL, NSString *errMsg) {
        if (done) done();
        if (!fileURL) {
            [hud failWithTitle:errMsg ?: CLDL(@"Не удалось скачать аудио")];
            return;
        }
        [hud dismiss];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [CLDMusicDocPicker.shared exportFile:fileURL from:CLDMusicRootVC() completion:^(BOOL saved) {
                NSString *fname = fileURL.lastPathComponent;
                [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                if (saved) {
                    CLDDownloadHUD *h2 = [CLDDownloadHUD showInKeyWindow];
                    [h2 finishWithTitle:CLDL(@"Аудио сохранено") subtitle:fname];
                }
            }];
        });
    });
}

static void CLDDownloadAndDispatchYandex(id musicModel, id aweme, NSString *fallbackQuery, void (^done)(void)) {
    NSString *title = nil, *artist = nil, *fileStem = nil;
    CLDExtractTrackMeta(musicModel, fallbackQuery, &title, &artist, &fileStem);
    NSArray<NSURL *> *urls = CLDExtractAudioURLs(musicModel, aweme);

    CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
    [hud setTitle:CLDL(@"Яндекс Музыка")
         subtitle:[NSString stringWithFormat:CLDL(@"Скачиваю «%@»…"), title]];
    [hud setProgress:0.15];

    if (!urls.count) {
        [hud failWithTitle:CLDL(@"Не найден аудиофайл этого звука")];
        if (done) done();
        return;
    }

    CLDDownloadAudioFromURLList(urls, 0, title, artist, fileStem, hud, ^(NSURL *fileURL, NSString *errMsg) {
        if (done) done();
        if (!fileURL) {
            [hud failWithTitle:errMsg ?: CLDL(@"Не удалось скачать аудио")];
            return;
        }
        NSNumber *kind = [NSUserDefaults.standardUserDefaults objectForKey:kPrefYMPlaylistKind];
        NSString *plTitle = [NSUserDefaults.standardUserDefaults stringForKey:kPrefYMPlaylistTitle] ?: @"MeowTok";
        NSString *token = CLDMusicLoadSecret(kPrefYMToken) ?: @"";
        if (kind && token.length) {
            CLDYandexUploadAudioToPlaylist(fileURL, kind, plTitle, hud, YES);
        } else {
            [hud finishWithTitle:CLDL(@"Трек скачан") subtitle:CLDL(@"Выбери плейлист Яндекс Музыки")];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                CLDYandexPickPlaylist(^(BOOL ready) {
                    if (!ready) {
                        [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                        return;
                    }
                    NSNumber *nk = [NSUserDefaults.standardUserDefaults objectForKey:kPrefYMPlaylistKind];
                    NSString *nt = [NSUserDefaults.standardUserDefaults stringForKey:kPrefYMPlaylistTitle] ?: @"MeowTok";
                    if (nk) {
                        CLDYandexUploadAudioToPlaylist(fileURL, nk, nt, [CLDDownloadHUD showInKeyWindow], YES);
                    } else {
                        [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
                    }
                });
            });
        }
    });
}

void CLDMusicOpenInYandex(id musicModel, __unused NSArray *externalModels, NSString *fallbackQuery, void (^done)(void)) {
    CLDDownloadAndDispatchYandex(musicModel, nil, fallbackQuery, done);
}

void CLDMusicOpenInSpotify(id musicModel, NSArray *externalModels, NSString *fallbackQuery, void (^done)(void)) {
    CLDSpotifyAddFromTikTok(musicModel, externalModels, nil, fallbackQuery, done);
}

#pragma mark - Crisp Vector Platform Icons

static UIImage *CLDYandexMusicIcon(CGFloat sz) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(sz, sz)];
    return [[r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        CGRect b = CGRectMake(0, 0, sz, sz);
        [[UIColor colorWithRed:1.0 green:0.80 blue:0.0 alpha:1.0] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:b] fill];

        [[UIColor colorWithWhite:0.08 alpha:1.0] setFill];
        CGFloat cx = sz * 0.50, cy = sz * 0.50;
        UIBezierPath *note = [UIBezierPath bezierPath];
        [note appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - sz * 0.20, cy + sz * 0.05, sz * 0.24, sz * 0.19)]];
        [note appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - sz * 0.01, cy - sz * 0.25, sz * 0.09, sz * 0.38) cornerRadius:sz * 0.04]];
        UIBezierPath *flag = [UIBezierPath bezierPath];
        [flag moveToPoint:CGPointMake(cx + sz * 0.02, cy - sz * 0.25)];
        [flag addCurveToPoint:CGPointMake(cx + sz * 0.24, cy - sz * 0.04)
                controlPoint1:CGPointMake(cx + sz * 0.17, cy - sz * 0.23)
                controlPoint2:CGPointMake(cx + sz * 0.25, cy - sz * 0.13)];
        [flag addLineToPoint:CGPointMake(cx + sz * 0.16, cy + sz * 0.01)];
        [flag addCurveToPoint:CGPointMake(cx + sz * 0.02, cy - sz * 0.14)
                controlPoint1:CGPointMake(cx + sz * 0.16, cy - sz * 0.07)
                controlPoint2:CGPointMake(cx + sz * 0.10, cy - sz * 0.13)];
        [flag closePath];
        [note appendPath:flag];
        [note fill];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

static UIImage *CLDSpotifyIcon(CGFloat sz) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(sz, sz)];
    return [[r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        CGRect b = CGRectMake(0, 0, sz, sz);
        [[UIColor colorWithRed:0.114 green:0.725 blue:0.329 alpha:1.0] setFill]; // #1DB954
        [[UIBezierPath bezierPathWithOvalInRect:b] fill];

        [[UIColor colorWithWhite:0.06 alpha:1.0] setStroke];
        CGFloat waves[3][4] = {
            { 0.22f, 0.37f, 0.79f, 0.42f },
            { 0.27f, 0.53f, 0.74f, 0.57f },
            { 0.31f, 0.68f, 0.69f, 0.71f },
        };
        CGFloat widths[3] = { sz * 0.105f, sz * 0.088f, sz * 0.075f };
        for (int i = 0; i < 3; i++) {
            UIBezierPath *p = [UIBezierPath bezierPath];
            p.lineCapStyle = kCGLineCapRound;
            p.lineWidth = widths[i];
            CGPoint s = CGPointMake(sz * waves[i][0], sz * waves[i][1]);
            CGPoint e = CGPointMake(sz * waves[i][2], sz * waves[i][3]);
            CGPoint c = CGPointMake((s.x + e.x) * 0.5f, MIN(s.y, e.y) - sz * 0.11f);
            [p moveToPoint:s];
            [p addQuadCurveToPoint:e controlPoint:c];
            [p stroke];
        }
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

#pragma mark - Music Detail Screen Dual-Button Bar

@interface CLDMusicAppsBar : UIView
@property (nonatomic, strong) id musicModel;
@property (nonatomic, copy) NSArray *externalModels;
@property (nonatomic, copy) NSString *fallbackTitle;
@property (nonatomic, strong) UIButton *ymBtn;
@property (nonatomic, strong) UIButton *spBtn;
- (void)applyCornerRadius:(CGFloat)cr dark:(BOOL)dark;
@end

@implementation CLDMusicAppsBar
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _ymBtn = [self makePillWithIcon:CLDYandexMusicIcon(20)
                                  title:CLDL(@"Яндекс Музыка")
                                   tint:[UIColor colorWithRed:1.0 green:0.80 blue:0.0 alpha:1.0]
                                 action:@selector(tapYandex)
                             longAction:@selector(holdYandex:)];
        _spBtn = [self makePillWithIcon:CLDSpotifyIcon(20)
                                  title:@"Spotify"
                                   tint:[UIColor colorWithRed:0.114 green:0.725 blue:0.329 alpha:1.0]
                                 action:@selector(tapSpotify)
                             longAction:@selector(holdSpotify:)];
        [self addSubview:_ymBtn];
        [self addSubview:_spBtn];
    }
    return self;
}

- (UIButton *)makePillWithIcon:(UIImage *)icon title:(NSString *)title tint:(UIColor *)tint action:(SEL)sel longAction:(SEL)holdSel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.clipsToBounds = YES;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.layer.cornerRadius = 11;
    b.layer.borderWidth = 1.0;
    b.layer.borderColor = [tint colorWithAlphaComponent:0.36].CGColor;
    [b setImage:icon forState:UIControlStateNormal];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.78;
    b.imageEdgeInsets = UIEdgeInsetsMake(0, -5, 0, 5);
    b.titleEdgeInsets = UIEdgeInsetsMake(0, 3, 0, -3);
    [b addTarget:self action:@selector(pressDown:) forControlEvents:UIControlEventTouchDown];
    [b addTarget:self action:@selector(pressUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:holdSel];
    lp.minimumPressDuration = 0.45;
    [b addGestureRecognizer:lp];
    return b;
}

- (void)pressDown:(UIButton *)b {
    [UIView animateWithDuration:0.12 animations:^{ b.transform = CGAffineTransformMakeScale(0.96, 0.96); b.alpha = 0.85; }];
}
- (void)pressUp:(UIButton *)b {
    [UIView animateWithDuration:0.18 animations:^{ b.transform = CGAffineTransformIdentity; b.alpha = 1.0; }];
}

- (void)applyCornerRadius:(CGFloat)cr dark:(BOOL)dark {
    CGFloat r = (cr >= 6 && cr <= 24) ? cr : 12;
    UIColor *bgYM = dark ? [UIColor colorWithRed:0.18 green:0.15 blue:0.06 alpha:0.92]
                         : [UIColor colorWithRed:1.00 green:0.96 blue:0.84 alpha:0.96];
    UIColor *bgSP = dark ? [UIColor colorWithRed:0.06 green:0.16 blue:0.10 alpha:0.92]
                         : [UIColor colorWithRed:0.88 green:0.97 blue:0.91 alpha:0.96];
    UIColor *fg = dark ? UIColor.whiteColor : [UIColor colorWithWhite:0.08 alpha:1.0];
    _ymBtn.layer.cornerRadius = r;
    _spBtn.layer.cornerRadius = r;
    _ymBtn.backgroundColor = bgYM;
    _spBtn.backgroundColor = bgSP;
    [_ymBtn setTitleColor:fg forState:UIControlStateNormal];
    [_spBtn setTitleColor:fg forState:UIControlStateNormal];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    if (W < 20 || H < 20) return;
    CGFloat gap = 8;
    CGFloat bw = floor((W - gap) / 2.0);
    _ymBtn.frame = CGRectMake(0, 0, bw, H);
    _spBtn.frame = CGRectMake(bw + gap, 0, W - bw - gap, H);
    NSString *ymTitle = (bw < 130) ? CLDL(@"Я.Музыка") : CLDL(@"Яндекс Музыка");
    if (![[_ymBtn titleForState:UIControlStateNormal] isEqualToString:ymTitle]) {
        [_ymBtn setTitle:ymTitle forState:UIControlStateNormal];
    }
}

- (id)resolveMusicModel {
    if (self.musicModel) return self.musicModel;
    for (UIResponder *r = self.nextResponder; r; r = r.nextResponder) {
        for (NSString *k in @[@"musicModel", @"audioModel", @"musicInfo", @"music"]) {
            id m = CLDSafeKV(r, k);
            if (m) return m;
        }
        if ([r isKindOfClass:UIViewController.class]) {
            id resp = CLDSafeKV(r, @"responseModel") ?: CLDSafeKV(r, @"model");
            if (resp) {
                id m = CLDSafeKV(resp, @"musicInfo") ?: CLDSafeKV(resp, @"music");
                if (m) return m;
            }
        }
    }
    return nil;
}

- (id)resolveNearbyAweme {
    for (UIResponder *r = self.nextResponder; r; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) {
            id aw = CLDSafeKV(r, @"awemeModel") ?: CLDSafeKV(r, @"firstAweme") ?: CLDSafeKV(r, @"fromAweme");
            if (aw) return aw;
        }
    }
    return nil;
}

- (NSString *)scrapeVisibleHeaderTitle {
    for (UIView *p = self.superview; p; p = p.superview) {
        if ([NSStringFromClass(p.class) containsString:@"HeaderView"]) {
            NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:p];
            for (NSUInteger i = 0; i < q.count && i < 60; i++) {
                UIView *v = q[i];
                if (v == self || v.hidden) continue;
                if ([v isKindOfClass:UILabel.class]) {
                    NSString *t = ((UILabel *)v).text;
                    if (t.length >= 3 && ![t containsString:@"публикац"] && ![t containsString:@"posts"] && ![t isEqualToString:@"Сохранить"]) {
                        return t;
                    }
                }
                [q addObjectsFromArray:v.subviews];
            }
            break;
        }
    }
    return self.fallbackTitle ?: @"";
}

- (void)tapYandex {
    [[UIImpactFeedbackGenerator new] impactOccurred];
    _ymBtn.userInteractionEnabled = NO;
    _ymBtn.alpha = 0.7;
    __weak typeof(self) ws = self;
    CLDDownloadAndDispatchYandex([self resolveMusicModel], [self resolveNearbyAweme], [self scrapeVisibleHeaderTitle], ^{
        ws.ymBtn.userInteractionEnabled = YES;
        ws.ymBtn.alpha = 1.0;
    });
}

- (void)tapSpotify {
    [[UIImpactFeedbackGenerator new] impactOccurred];
    _spBtn.userInteractionEnabled = NO;
    _spBtn.alpha = 0.7;
    __weak typeof(self) ws = self;
    CLDSpotifyAddFromTikTok([self resolveMusicModel], self.externalModels, [self resolveNearbyAweme], [self scrapeVisibleHeaderTitle], ^{
        ws.spBtn.userInteractionEnabled = YES;
        ws.spBtn.alpha = 1.0;
    });
}

- (void)holdYandex:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    UIViewController *top = CLDMusicTopVC();
    if (!top) return;
    NSString *cur = [NSUserDefaults.standardUserDefaults stringForKey:kPrefYMPlaylistTitle];
    NSString *sub = cur.length ? [NSString stringWithFormat:CLDL(@"Текущий плейлист: «%@»"), cur] : CLDL(@"Аккаунт и плейлист ещё не выбраны");
    [CLDSheet showActionsFrom:top
                        title:CLDL(@"Настройки Яндекс Музыки")
                     subtitle:sub
                      actions:@[CLDL(@"Выбрать / создать плейлист"), CLDL(@"Войти в другой аккаунт Яндекса"), CLDL(@"Выйти из Яндекса")]
                      symbols:@[@"music.note.list", @"person.crop.circle.badge.plus", @"rectangle.portrait.and.arrow.right"]
                  destructive:2
                       onPick:^(NSInteger idx) {
        if (idx == 0) CLDYandexPickPlaylist(nil);
        else if (idx == 1) CLDYandexPresentLogin(^(BOOL ok) { if (ok) CLDYandexPickPlaylist(nil); });
        else if (idx == 2) {
            CLDMusicDeleteSecret(kPrefYMToken);
            [NSUserDefaults.standardUserDefaults removeObjectForKey:kPrefYMUID];
            CLDMusicDeleteSecret(kPrefYMCookie);
            [NSUserDefaults.standardUserDefaults removeObjectForKey:kPrefYMPlaylistKind];
            [NSUserDefaults.standardUserDefaults removeObjectForKey:kPrefYMPlaylistTitle];
        }
    }];
}

- (void)holdSpotify:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    UIViewController *top = CLDMusicTopVC();
    if (!top) return;
    NSString *cur = [NSUserDefaults.standardUserDefaults stringForKey:kPrefSpotifyPlaylistTitle];
    NSString *sub = cur.length ? [NSString stringWithFormat:CLDL(@"Текущий плейлист: «%@»"), cur]
                               : CLDL(@"Аккаунт и плейлист Spotify ещё не выбраны");
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:top
                        title:CLDL(@"Настройки Spotify")
                     subtitle:sub
                      actions:@[
                          CLDL(@"Выбрать / создать плейлист"),
                          CLDL(@"Войти в другой аккаунт Spotify"),
                          CLDL(@"Открыть Spotify"),
                          CLDL(@"Скачать MP3 в Файлы"),
                          CLDL(@"Выйти из Spotify")
                      ]
                      symbols:@[
                          @"music.note.list",
                          @"person.crop.circle.badge.plus",
                          @"arrow.up.forward.app",
                          @"square.and.arrow.down",
                          @"rectangle.portrait.and.arrow.right"
                      ]
                  destructive:4
                       onPick:^(NSInteger idx) {
        if (idx == 0) {
            CLDSpotifyPickPlaylist(nil);
        } else if (idx == 1) {
            CLDSpotifyPresentLogin(YES, ^(NSString *tok) {
                if (tok.length) CLDSpotifyPickPlaylist(nil);
            });
        } else if (idx == 2) {
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"spotify:"] options:@{} completionHandler:nil];
        } else if (idx == 3) {
            CLDDownloadToFilesOnly([ws resolveMusicModel], [ws resolveNearbyAweme], [ws scrapeVisibleHeaderTitle], nil);
        } else if (idx == 4) {
            CLDSpotifyLogout(^{
                CLDDownloadHUD *h = [CLDDownloadHUD showInKeyWindow];
                [h finishWithTitle:CLDL(@"Вышли из Spotify") subtitle:CLDL(@"При следующем нажатии откроется вход")];
            });
        }
    }];
}
@end

#pragma mark - TikTok 47.9.0 Music Detail Hooks

static const void *kMusicBarKey = &kMusicBarKey;
static const void *kOrigOpHKey = &kOrigOpHKey;
static const void *kMusicModelKey = &kMusicModelKey;
static const void *kMusicExtKey = &kMusicExtKey;
static const CGFloat kMusicBarExtraH = 50.0;

static BOOL CLDMusicIsDark(UIView *v) {
    for (UIView *u = v; u; u = u.superview) {
        UIColor *bg = u.backgroundColor;
        if (!bg) continue;
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([bg getRed:&r green:&g blue:&b alpha:&a] && a > 0.6) {
            return (0.299 * r + 0.587 * g + 0.114 * b) < 0.5;
        }
    }
    return v.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
}

static CLDMusicAppsBar *CLDEnsureMusicBar(UIView *opView) {
    CLDMusicAppsBar *bar = objc_getAssociatedObject(opView, kMusicBarKey);
    if (!bar) {
        bar = [[CLDMusicAppsBar alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(opView, kMusicBarKey, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (bar.superview != opView) [opView addSubview:bar];
    return bar;
}

static void CLDLayoutMusicBarInOpView(UIView *opView) {
    if (!opView || opView.bounds.size.width < 120 || opView.bounds.size.height < 30) return;
    CLDMusicAppsBar *bar = CLDEnsureMusicBar(opView);

    id entry = CLDSafeKV(opView, @"entryAndFavoriteView");
    UIView *entryView = [entry isKindOfClass:UIView.class] ? (UIView *)entry : nil;
    id cBtn = (entryView ? CLDSafeKV(entryView, @"collectBtn") : nil) ?: CLDSafeKV(opView, @"collectBtn");
    UIView *collectBtn = [cBtn isKindOfClass:UIView.class] ? (UIView *)cBtn : nil;

    if (entryView) {
        id mm = CLDSafeKV(entryView, @"musicModel") ?: objc_getAssociatedObject(entryView, kMusicModelKey);
        id ex = CLDSafeKV(entryView, @"externalMusicModels") ?: objc_getAssociatedObject(entryView, kMusicExtKey);
        if (mm) bar.musicModel = mm;
        if ([ex isKindOfClass:NSArray.class]) bar.externalModels = ex;
    }
    if (!bar.musicModel) {
        for (UIView *p = opView.superview; p; p = p.superview) {
            id mm = CLDSafeKV(p, @"audioModel") ?: CLDSafeKV(p, @"musicModel") ?: objc_getAssociatedObject(p, kMusicModelKey);
            if (mm) { bar.musicModel = mm; break; }
        }
    }

    NSNumber *origHNum = objc_getAssociatedObject(opView, kOrigOpHKey);
    CGFloat origH = origHNum ? origHNum.doubleValue : 44.0;
    if (origH < 34 || origH > 64) origH = 44.0;

    CGFloat W = opView.bounds.size.width;
    CGFloat H = opView.bounds.size.height;
    CGFloat leftX = 16, rightX = W - 16, cr = 12;
    if (collectBtn && !collectBtn.hidden && collectBtn.bounds.size.width > 40) {
        CGRect cf = [collectBtn convertRect:collectBtn.bounds toView:opView];
        if (cf.size.width > W * 0.45 && cf.origin.x >= 0 && CGRectGetMaxX(cf) <= W + 2) {
            leftX = cf.origin.x;
            rightX = CGRectGetMaxX(cf);
        }
        if (collectBtn.layer.cornerRadius >= 6) cr = collectBtn.layer.cornerRadius;
    }

    [bar applyCornerRadius:cr dark:CLDMusicIsDark(opView)];

    if (H >= origH + 44.0) {
        if (entryView && entryView.frame.size.height > origH + 8.0) {
            CGRect ef = entryView.frame;
            ef.size.height = origH;
            entryView.frame = ef;
            if (collectBtn && collectBtn.frame.size.height > origH + 4.0) {
                CGRect bf = collectBtn.frame;
                bf.size.height = origH;
                collectBtn.frame = bf;
            }
        }
        CGFloat barY = origH + 8.0;
        CGFloat barH = MIN(42.0, H - barY);
        bar.frame = CGRectMake(leftX, barY, MAX(120, rightX - leftX), MAX(34.0, barH));
        bar.hidden = NO;
    } else if (collectBtn && !collectBtn.hidden && W >= 260) {
        CGFloat rowH = MIN(42.0, H);
        CGFloat totalW = MAX(180, rightX - leftX);
        CGFloat saveW = floor(totalW * 0.35);
        CGFloat gap = 8;
        CGRect cf = [collectBtn convertRect:collectBtn.bounds toView:opView];
        CGRect newSaveInOp = CGRectMake(leftX, cf.origin.y, saveW, cf.size.height > 24 ? cf.size.height : rowH);
        if (collectBtn.superview) {
            collectBtn.frame = [opView convertRect:newSaveInOp toView:collectBtn.superview];
        }
        bar.frame = CGRectMake(leftX + saveW + gap, newSaveInOp.origin.y, totalW - saveW - gap, newSaveInOp.size.height);
        bar.hidden = NO;
    } else {
        bar.hidden = YES;
    }
    if (opView.subviews.lastObject != bar) [opView bringSubviewToFront:bar];
}

%group MusicDetailOp
%hook TTKMusicDetailMainOperationView
- (CGFloat)buttonHeight:(id)arg1 externalModels:(id)arg2 {
    CGFloat h = %orig;
    if (h > 0) {
        objc_setAssociatedObject((id)self, kOrigOpHKey, @(h), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return h + kMusicBarExtraH;
    }
    return h;
}
- (void)relayoutForContainerWidth:(CGFloat)width {
    %orig;
    @try { CLDLayoutMusicBarInOpView((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    @try { CLDLayoutMusicBarInOpView((UIView *)self); } @catch (__unused NSException *e) {}
}
%end
%end

%group MusicDetailPlatform
%hook TikTokMusicPlatformAndFavoriteView
- (void)configWithMusicModel:(id)musicModel externalMusicModels:(id)externalModels awemeID:(id)awemeID groupID:(id)groupID promoID:(id)promoID ttmTrackDict:(id)dict getUseThisSoundIsHiddenBlock:(id)block {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        if (musicModel) objc_setAssociatedObject(me, kMusicModelKey, musicModel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if ([externalModels isKindOfClass:NSArray.class]) objc_setAssociatedObject(me, kMusicExtKey, externalModels, OBJC_ASSOCIATION_COPY_NONATOMIC);
        for (UIView *p = me.superview; p; p = p.superview) {
            if ([NSStringFromClass(p.class) isEqualToString:@"TTKMusicDetailMainOperationView"]) {
                CLDLayoutMusicBarInOpView(p);
                break;
            }
        }
    } @catch (__unused NSException *e) {}
}
%end
%end

%group MusicDetailHeader
%hook TikTokMusicDetailNewHeaderViewV2
- (void)updateWithModel:(id)model withInfo:(id)info {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        id mm = CLDSafeKV(me, @"audioModel") ?: CLDSafeKV(model, @"musicInfo") ?: CLDSafeKV(model, @"music") ?: model;
        if (mm) objc_setAssociatedObject(me, kMusicModelKey, mm, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIView *op = CLDSafeKV(me, @"mainOperationView");
        if ([op isKindOfClass:UIView.class]) CLDLayoutMusicBarInOpView(op);
    } @catch (__unused NSException *e) {}
}
- (void)configResponseModel:(id)resp withInfo:(id)info hidesIfFollowing:(BOOL)hides {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        id mm = CLDSafeKV(me, @"audioModel") ?: CLDSafeKV(resp, @"musicInfo") ?: CLDSafeKV(resp, @"music");
        if (mm) objc_setAssociatedObject(me, kMusicModelKey, mm, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIView *op = CLDSafeKV(me, @"mainOperationView");
        if ([op isKindOfClass:UIView.class]) CLDLayoutMusicBarInOpView(op);
    } @catch (__unused NSException *e) {}
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("TTKMusicDetailMainOperationView")) %init(MusicDetailOp);
    if (objc_getClass("TikTokMusicPlatformAndFavoriteView")) %init(MusicDetailPlatform);
    if (objc_getClass("TikTokMusicDetailNewHeaderViewV2")) %init(MusicDetailHeader);
}
