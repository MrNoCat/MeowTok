// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
//
// «Сохранить в Яндекс Музыке» и «Сохранить в Spotify» на странице трека TikTok 47.9.0
// (TikTokMusicDetailNewHeaderViewV2 / TTKMusicDetailMainOperationView / TikTokMusicPlatformAndFavoriteView)
// и в быстром меню MeowTok «Это видео».
//   • Яндекс Музыка: находит точный трек через публичный поиск api.music.yandex.net и открывает
//     сразу в приложении Яндекс Музыки (yandexmusic://album/{aid}/track/{tid} -> Universal Link -> поиск).
//   • Spotify: использует прямой Spotify Track ID из TikTok externalMusicModels (если есть),
//     иначе сразу открывает поиск в приложении Spotify (spotify:search: -> Universal Link).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDSafeKV.h"
#import "CLDLoc.h"
#import "CLDLogger.h"

#pragma mark - Track metadata extraction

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

static void CLDExtractTrackDetails(id musicModel, NSArray *externalModels,
                                   NSString **outQuery, NSString **outDisplay,
                                   NSString **outSpotifyID, NSString **outSpotifyURL, NSString **outYandexURL) {
    NSString *title = @"";
    NSString *artist = @"";

    // 1. Prefer TikTok's matched official song (e.g. «Содержит: Ooh Ahh (My Life Be Like) [feat. Tobymac]»)
    id pgc = musicModel ? CLDSafeKV(musicModel, @"matchedPGCSound") : nil;
    if (pgc) {
        title = CLDFirstNonEmpty(pgc, @[@"mixedTitle", @"title", @"musicName", @"songTitle"]);
        artist = CLDFirstNonEmpty(pgc, @[@"mixedAuthor", @"author", @"authorName", @"artistName"]);
    }
    // 2. Fall back to main AWEMusicModel fields
    if (!title.length && musicModel) {
        title = CLDFirstNonEmpty(musicModel, @[@"musicShowName", @"title", @"musicName", @"UGCMusicTitle"]);
    }
    if (!artist.length && musicModel) {
        artist = CLDFirstNonEmpty(musicModel, @[@"authorShowName", @"authorName", @"ownerNickname"]);
    }

    // Build clean search query without duplicating artist if title already contains it
    NSString *query = title;
    if (artist.length) {
        if (!query.length) query = artist;
        else if ([query.lowercaseString rangeOfString:artist.lowercaseString].location == NSNotFound) {
            query = [NSString stringWithFormat:@"%@ %@", query, artist];
        }
    }
    NSString *display = title.length ? (artist.length && [title.lowercaseString rangeOfString:artist.lowercaseString].location == NSNotFound
                                        ? [NSString stringWithFormat:@"%@ — %@", title, artist] : title) : artist;

    // 3. Extract direct Spotify / Yandex IDs or URLs if TikTok attached externalMusicModels
    NSMutableArray *exts = [NSMutableArray array];
    if ([externalModels isKindOfClass:NSArray.class]) [exts addObjectsFromArray:externalModels];
    if (musicModel) {
        id m1 = CLDSafeKV(musicModel, @"externalMusicModelArray");
        if ([m1 isKindOfClass:NSArray.class]) [exts addObjectsFromArray:m1];
        id m2 = CLDSafeKV(musicModel, @"externalMusicModels");
        if ([m2 isKindOfClass:NSArray.class]) [exts addObjectsFromArray:m2];
    }
    NSString *spID = nil, *spURL = nil, *ymURL = nil;
    for (id ex in exts) {
        NSString *key = [CLDFirstNonEmpty(ex, @[@"externalMusicKey", @"partnerName"]) lowercaseString];
        NSString *url = CLDFirstNonEmpty(ex, @[@"externalURL", @"jumpURL"]);
        NSString *pid = CLDFirstNonEmpty(ex, @[@"thirdPlatformMusicID", @"partnerSongId"]);
        if ([key containsString:@"spotify"] || [url.lowercaseString containsString:@"spotify.com"]) {
            if (!spID.length && pid.length) spID = pid;
            if (!spURL.length && url.length) spURL = url;
        }
        if ([key containsString:@"yandex"] || [url.lowercaseString containsString:@"music.yandex"]) {
            if (!ymURL.length && url.length) ymURL = url;
        }
    }
    // Extract Spotify track ID from open.spotify.com/track/<id> if needed
    if (!spID.length && spURL.length) {
        NSRange r = [spURL rangeOfString:@"/track/"];
        if (r.location != NSNotFound) {
            NSString *tail = [spURL substringFromIndex:NSMaxRange(r)];
            NSRange q = [tail rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"?#/&"]];
            spID = q.location != NSNotFound ? [tail substringToIndex:q.location] : tail;
        }
    }

    if (outQuery) *outQuery = query ?: @"";
    if (outDisplay) *outDisplay = display ?: @"";
    if (outSpotifyID) *outSpotifyID = spID;
    if (outSpotifyURL) *outSpotifyURL = spURL;
    if (outYandexURL) *outYandexURL = ymURL;
}

id CLDMusicModelFromAweme(id aweme) {
    if (!aweme) return nil;
    return CLDSafeKV(aweme, @"music");
}

NSString *CLDMusicDisplayTitleFromAweme(id aweme) {
    id m = CLDMusicModelFromAweme(aweme);
    if (!m) return @"";
    NSString *disp = nil;
    CLDExtractTrackDetails(m, nil, nil, &disp, nil, nil, nil);
    return disp ?: @"";
}

#pragma mark - Open / Save in Yandex Music & Spotify

static void CLDOpenWithFallback(NSURL *primary, NSURL *fallback) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIApplication *app = UIApplication.sharedApplication;
        if (primary) {
            [app openURL:primary options:@{} completionHandler:^(BOOL ok) {
                if (!ok && fallback) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [app openURL:fallback options:@{} completionHandler:nil];
                    });
                }
            }];
        } else if (fallback) {
            [app openURL:fallback options:@{} completionHandler:nil];
        }
    });
}

static NSString *CLDEncodeQueryValue(NSString *s) {
    static NSCharacterSet *cs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *m = [NSCharacterSet.URLQueryAllowedCharacterSet mutableCopy];
        [m removeCharactersInString:@"&+=#?/"];
        cs = [m copy];
    });
    return [s stringByAddingPercentEncodingWithAllowedCharacters:cs] ?: @"";
}

void CLDMusicOpenInYandex(id musicModel, NSArray *externalModels, NSString *fallbackQuery, void (^done)(void)) {
    NSString *query = nil, *ymURL = nil;
    CLDExtractTrackDetails(musicModel, externalModels, &query, nil, nil, nil, &ymURL);
    if (!query.length) query = CLDCleanMusicPiece(fallbackQuery);
    if (ymURL.length) {
        NSURL *u = [NSURL URLWithString:ymURL];
        CLDOpenWithFallback(u, u);
        if (done) done();
        return;
    }
    if (!query.length) {
        CLDOpenWithFallback([NSURL URLWithString:@"yandexmusic://"], [NSURL URLWithString:@"https://music.yandex.ru"]);
        if (done) done();
        return;
    }

    NSString *enc = CLDEncodeQueryValue(query);
    NSURL *searchFallback = [NSURL URLWithString:[NSString stringWithFormat:@"https://music.yandex.ru/search?text=%@", enc]];
    NSURL *apiURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://api.music.yandex.net/search?text=%@&type=track&page=0", enc]];
    if (!apiURL) {
        CLDOpenWithFallback(searchFallback, nil);
        if (done) done();
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:apiURL];
    req.timeoutInterval = 3.5;
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15" forHTTPHeaderField:@"User-Agent"];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, __unused NSURLResponse *r, NSError *e) {
        NSURL *deep = nil, *web = nil;
        if (!e && d.length) {
            id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
            NSDictionary *res = [obj isKindOfClass:NSDictionary.class] ? obj[@"result"] : nil;
            NSDictionary *tracks = [res isKindOfClass:NSDictionary.class] ? res[@"tracks"] : nil;
            NSArray *list = [tracks isKindOfClass:NSDictionary.class] ? tracks[@"results"] : nil;
            NSDictionary *first = ([list isKindOfClass:NSArray.class] && list.count && [list[0] isKindOfClass:NSDictionary.class]) ? list[0] : nil;
            if (first) {
                NSString *tid = [first[@"id"] description];
                NSArray *albs = [first[@"albums"] isKindOfClass:NSArray.class] ? first[@"albums"] : nil;
                NSString *aid = (albs.count && [albs[0] isKindOfClass:NSDictionary.class] && albs[0][@"id"]) ? [albs[0][@"id"] description] : nil;
                if (tid.length && aid.length) {
                    deep = [NSURL URLWithString:[NSString stringWithFormat:@"yandexmusic://album/%@/track/%@", aid, tid]];
                    web = [NSURL URLWithString:[NSString stringWithFormat:@"https://music.yandex.ru/album/%@/track/%@", aid, tid]];
                } else if (tid.length) {
                    deep = [NSURL URLWithString:[NSString stringWithFormat:@"yandexmusic://track/%@", tid]];
                    web = [NSURL URLWithString:[NSString stringWithFormat:@"https://music.yandex.ru/track/%@", tid]];
                }
            }
        }
        if (deep || web) CLDOpenWithFallback(deep, web);
        else CLDOpenWithFallback(searchFallback, nil);
        if (done) dispatch_async(dispatch_get_main_queue(), done);
    }] resume];
}

void CLDMusicOpenInSpotify(id musicModel, NSArray *externalModels, NSString *fallbackQuery, void (^done)(void)) {
    NSString *query = nil, *spID = nil, *spURL = nil;
    CLDExtractTrackDetails(musicModel, externalModels, &query, nil, &spID, &spURL, nil);
    if (!query.length) query = CLDCleanMusicPiece(fallbackQuery);

    if (spID.length) {
        NSURL *appURL = [NSURL URLWithString:[NSString stringWithFormat:@"spotify:track:%@", spID]];
        NSURL *webURL = [NSURL URLWithString:(spURL.length ? spURL : [NSString stringWithFormat:@"https://open.spotify.com/track/%@", spID])];
        CLDOpenWithFallback(appURL, webURL);
        if (done) done();
        return;
    }
    if (spURL.length) {
        NSURL *u = [NSURL URLWithString:spURL];
        CLDOpenWithFallback(u, u);
        if (done) done();
        return;
    }
    if (!query.length) {
        CLDOpenWithFallback([NSURL URLWithString:@"spotify:"], [NSURL URLWithString:@"https://open.spotify.com"]);
        if (done) done();
        return;
    }
    NSString *enc = CLDEncodeQueryValue(query);
    NSURL *appURL = [NSURL URLWithString:[NSString stringWithFormat:@"spotify:search:%@", enc]];
    NSURL *webURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://open.spotify.com/search/%@", enc]];
    CLDOpenWithFallback(appURL, webURL);
    if (done) done();
}

#pragma mark - Crisp Vector Platform Icons (zero external assets!)

static UIImage *CLDYandexMusicIcon(CGFloat sz) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(sz, sz)];
    return [[r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        CGRect b = CGRectMake(0, 0, sz, sz);
        [[UIColor colorWithRed:1.0 green:0.80 blue:0.0 alpha:1.0] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:b] fill];

        // Bold dark music note inside the iconic Yandex Music yellow circle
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

        // Three iconic curved Spotify waves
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
                                action:@selector(tapYandex)];
        _spBtn = [self makePillWithIcon:CLDSpotifyIcon(20)
                                  title:@"Spotify"
                                  tint:[UIColor colorWithRed:0.114 green:0.725 blue:0.329 alpha:1.0]
                                action:@selector(tapSpotify)];
        [self addSubview:_ymBtn];
        [self addSubview:_spBtn];
    }
    return self;
}

- (UIButton *)makePillWithIcon:(UIImage *)icon title:(NSString *)title tint:(UIColor *)tint action:(SEL)sel {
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

- (NSString *)scrapeVisibleHeaderTitle {
    // Fallback if TikTok didn't expose musicModel directly yet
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
    CLDMusicOpenInYandex(self.musicModel, self.externalModels, [self scrapeVisibleHeaderTitle], ^{
        ws.ymBtn.userInteractionEnabled = YES;
        ws.ymBtn.alpha = 1.0;
    });
}

- (void)tapSpotify {
    [[UIImpactFeedbackGenerator new] impactOccurred];
    CLDMusicOpenInSpotify(self.musicModel, self.externalModels, [self scrapeVisibleHeaderTitle], nil);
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

    // Pull latest musicModel + externalMusicModels from entryView or parent header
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

    // Expanded 2-row mode (buttonHeight:externalModels: added +50 pt cleanly!)
    if (H >= origH + 44.0) {
        // Keep top row ([Сохранить]) at its original height so it doesn't stretch vertically!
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
        // Compact single-row fallback (e.g. folded layout where height wasn't expanded):
        // Place [Сохранить] on left 36%, [Я.Музыка] + [Spotify] on right 62%!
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
