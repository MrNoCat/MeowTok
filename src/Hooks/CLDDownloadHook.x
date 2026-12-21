// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Entry point for downloads: Share → «Скачать».
//
// TikTok's share panel runs AWEDownloadShareChannel -shareWithCompletion: when
// the Download tile is tapped. With feature.downloads on we close the panel and
// show our own sheet instead: video without watermark / sound / TikTok's own
// download. The shared aweme comes from the channel's context.target, falling
// back to its prepared downloadOptions.awemeModel (both from the 47.5.0 class-dump).
//
// VERIFY ON DEVICE: that the Download tile routes through -shareWithCompletion:
// (and not only -startDownloadingWithCompletion:), and that context.target is the
// AWEAwemeModel for feed / profile videos.
#import "Claudetok.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDDownloader.h"
#import "CLDDownloadHUD.h"
#import "CLDSheet.h"
#import <objc/runtime.h>
#import "CLDSafeKV.h"
#import <objc/message.h>
#import <Photos/Photos.h>
#import <AVFoundation/AVFoundation.h>

static const void *kCLDPassThroughKey = &kCLDPassThroughKey;

static AWEAwemeModel *CLDSharedAweme(id ch) {
    Class awemeCls = objc_getClass("AWEAwemeModel");
    if (!awemeCls) return nil;
    @try {
        id t = CLDSafeKV(CLDSafeKV(ch, @"context"), @"target");
        if ([t isKindOfClass:awemeCls]) return t;
    } @catch (__unused NSException *e) {}
    @try {
        id a = CLDSafeKV(CLDSafeKV(ch, @"downloadOptions"), @"awemeModel");
        if ([a isKindOfClass:awemeCls]) return a;
    } @catch (__unused NSException *e) {}
    return nil;
}

// Our «Скачать» sheet for one post: photos (several → pick which) or the video, its sound, or
// TikTok's own download (`orig`).
static void CLDShowDownloadMenu(AWEAwemeModel *aweme, void (^orig)(void)) {
    NSArray<NSArray<NSString *> *> *photos = [CLDDownloader photoURLsForAweme:aweme];
    void (^pickPhotos)(void) = ^{
        UIViewController *top = [CLDDownloader topViewController];
        if (photos.count <= 1 || !top) { [CLDDownloader.shared downloadPhotos:photos]; return; }
        // Owner, 0.34: a grid of previews, nothing picked at first (was «Фото 1, Фото 2…», all on).
        // Each entry lists the clean picture first and TikTok's thumbnail last — the preview.
        NSMutableArray<NSString *> *thumbs = [NSMutableArray array];
        for (NSArray<NSString *> *urls in photos) [thumbs addObject:urls.lastObject ?: @""];
        [CLDSheet showPhotoPickerFrom:top title:CLDL(@"Какие фото скачать") subtitle:[NSString stringWithFormat:CLDL(@"в посте %lu фото · нажмите на нужные"), (unsigned long)photos.count]
                            thumbURLs:thumbs doneTitle:CLDL(@"Скачать") onDone:^(NSIndexSet *picked) {
            NSMutableArray *chosen = [NSMutableArray array];
            [picked enumerateIndexesUsingBlock:^(NSUInteger k, BOOL *stop) { if (k < photos.count) [chosen addObject:photos[k]]; }];
            if (chosen.count) [CLDDownloader.shared downloadPhotos:chosen];
        }];
    };
    UIViewController *top = [CLDDownloader topViewController];
    if (!top) return;
    NSMutableArray *actions = [@[ photos.count ? CLDL(@"Фото") : CLDL(@"Видео"), CLDL(@"Аудио") ] mutableCopy];
    NSMutableArray *symbols = [@[ photos.count ? @"photo.on.rectangle" : @"film", @"music.note" ] mutableCopy];
    if (orig) { [actions addObject:CLDL(@"Как в TikTok")]; [symbols addObject:@"arrow.down.circle"]; }
    [CLDSheet showActionsFrom:top title:CLDL(@"Скачать") subtitle:CLDL(@"без водяного знака TikTok")
                      actions:actions symbols:symbols destructive:-1 onPick:^(NSInteger i) {
        if (i == 0) { if (photos.count) pickPhotos(); else [CLDDownloader.shared downloadVideoFromAweme:aweme]; }
        else if (i == 1) [CLDDownloader.shared downloadAudioFromAweme:aweme];
        else if (i == 2 && orig) orig();
    }];
}

// Share → «Скачать» (video posts: AWEDownloadShareChannel; photo posts:
// AWEDownloadPhotoAlbumShareChannel — 0.14–0.19 hooked only the first, so photos from the
// feed went through TikTok's own watermarked download, report 0.19). NO = TikTok handles it.
static BOOL CLDInterceptShare(id ch, id completion) {
    if (objc_getAssociatedObject(ch, kCLDPassThroughKey)) {
        objc_setAssociatedObject(ch, kCLDPassThroughKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return NO;
    }
    if (![CLDSettings.shared boolForKey:@"feature.downloads"]) return NO;
    AWEAwemeModel *aweme = CLDSharedAweme(ch);
    if (!aweme) { CLDLog(@"download: no aweme in %@ context, TikTok handles it", NSStringFromClass([ch class])); return NO; }
    CLDLog(@"download: %@ → our sheet (%lu photos)", NSStringFromClass([ch class]), (unsigned long)[CLDDownloader photoURLsForAweme:aweme].count);
    id strongCh = ch;
    id copied = [completion copy];
    void (^orig)(void) = ^{
        // TikTok's own path; its options are untouched (may add a watermark).
        if (!strongCh) return;
        objc_setAssociatedObject(strongCh, kCLDPassThroughKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ((void (*)(id, SEL, id))objc_msgSend)(strongCh, @selector(shareWithCompletion:), copied);
    };
    id panel = nil;
    @try { panel = CLDSafeKV(ch, @"shareView"); } @catch (__unused NSException *e) {}
    SEL dismiss = sel_registerName("dismissAnimated:completion:");
    void (^show)(void) = ^{ CLDShowDownloadMenu(aweme, orig); };
    if ([panel respondsToSelector:dismiss]) ((void (*)(id, SEL, BOOL, void (^)(void)))objc_msgSend)(panel, dismiss, YES, show);
    else show();
    return YES;
}

%hook AWEDownloadShareChannel
- (void)shareWithCompletion:(id)completion {
    BOOL mine = NO;
    @try { mine = CLDInterceptShare(self, completion); } @catch (__unused NSException *e) {}
    if (!mine) %orig;
}
%end

%hook AWEDownloadPhotoAlbumShareChannel
- (void)shareWithCompletion:(id)completion {
    BOOL mine = NO;
    @try { mine = CLDInterceptShare(self, completion); } @catch (__unused NSException *e) {}
    if (!mine) %orig;
}
%end

// 2.1.19 (owner: «видео скачиваются все равно с водяным знаком»): TikTok's second download tile («Скачать сейчас»,
// TTKDownloadNowShareChannel, there since 47.8) went past the mod and saved TikTok's watermarked file.
%hook TTKDownloadNowShareChannel
- (void)shareWithCompletion:(id)completion {
    BOOL mine = NO;
    @try { mine = CLDInterceptShare(self, completion); } @catch (__unused NSException *e) {}
    if (!mine) %orig;
}
%end

#pragma mark - Story share panel: «Скачать»

// A story's share panel has no download tile (report 0.19: rows «Отправить» / apps / «Жалоба»,
// «Отключить уведомления»). Ours goes right after the last tile of the bottom row, in the
// look of TikTok's own tiles. Only over a story (TTKStory2FeedCollectionView under the panel).
static const void *kStoryTileKey = &kStoryTileKey;

__unused static BOOL CLDHasViewOfClass(UIView *root, Class cls, int budget) {
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    while (level.count && budget > 0) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if ([v isKindOfClass:cls]) return YES;
            if (--budget <= 0) break;
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return NO;
}

static NSArray<UIView *> *CLDShareRows(UIView *root) {
    Class rowCls = objc_getClass("AWENShareRowView");
    NSMutableArray *out = [NSMutableArray array], *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < 12 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (rowCls && [v isKindOfClass:rowCls]) { [out addObject:v]; continue; }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return out;
}

// The post behind the panel: the target of any of its channels (item.delegate is the channel).
static AWEAwemeModel *CLDPanelAweme(NSArray<UIView *> *rows) {
    for (UIView *row in rows) {
        NSArray *items = nil;
        @try { items = CLDSafeKV(row, @"items"); } @catch (__unused NSException *e) {}
        for (id item in [items isKindOfClass:NSArray.class] ? items : @[]) {
            id ch = nil;
            @try { ch = CLDSafeKV(item, @"delegate"); } @catch (__unused NSException *e) {}
            AWEAwemeModel *a = ch ? CLDSharedAweme(ch) : nil;
            if (a) return a;
        }
    }
    return nil;
}

// Does the panel already offer TikTok's own download? 0.70 (owner: «кнопка «Скачать» появляется даже
// там, где скачивание разрешено, и налезает на другую»): its channel may be named …Save… rather than
// …Download…, so the item titles are looked at too — any row, also cells not on screen (items).
static BOOL CLDIsDownloadTitle(NSString *t) {
    NSString *s = t.lowercaseString;
    for (NSString *w in @[@"скачать", @"сохранить видео", @"сохранить", @"download", @"save video", @"завантажити", @"зберегти відео", @"спампаваць", @"захаваць відэа"])
        if ([s hasPrefix:w]) return YES;
    return NO;
}
static BOOL CLDPanelHasDownload(NSArray<UIView *> *rows) {
    for (UIView *row in rows) {
        NSArray *items = nil;
        @try { items = CLDSafeKV(row, @"items"); } @catch (__unused NSException *e) {}
        for (id item in [items isKindOfClass:NSArray.class] ? items : @[]) {
            id ch = nil;
            @try { ch = CLDSafeKV(item, @"delegate"); } @catch (__unused NSException *e) {}
            NSString *cn = ch ? NSStringFromClass([ch class]) : @"";
            if ([cn containsString:@"Download"] || [cn containsString:@"SaveVideo"] || [cn containsString:@"SaveAlbum"] || [cn containsString:@"SaveLocal"]) return YES;
            for (NSString *k in @[@"title", @"name", @"text"]) {
                id tt = nil;
                @try { tt = CLDSafeKV(item, k); } @catch (__unused NSException *e) {}
                if ([tt isKindOfClass:NSString.class] && CLDIsDownloadTitle(tt)) return YES;
            }
        }
        for (UIView *c in row.subviews) {   // what is on screen
            UILabel *l = nil;
            @try { l = CLDSafeKV(c, @"titleLabel"); } @catch (__unused NSException *e) {}
            if ([l isKindOfClass:UILabel.class] && CLDIsDownloadTitle(l.text) && ![c isKindOfClass:objc_getClass("CLDStoryTile")]) return YES;
        }
    }
    return NO;
}

@interface CLDStoryTile : UIControl
@property (nonatomic, strong) AWEAwemeModel *aweme;
@property (nonatomic, weak) UIViewController *panel;
@end
@implementation CLDStoryTile
- (void)tapped {
    AWEAwemeModel *a = self.aweme;
    UIViewController *p = self.panel;
    void (^go)(void) = ^{ CLDShowDownloadMenu(a, nil); };
    if (p.presentingViewController) [p dismissViewControllerAnimated:YES completion:go];
    else go();
}
@end

// 0.69 (owner: «на видео, где нет кнопки «Скачать», мод сам её добавляет»): not only stories — any
// share panel for a post that came without TikTok's own download tile (the author switched
// downloads off) gets ours; tapping it opens the same «Скачать» sheet (video / photos / audio).
static const void *kTileRoomKey = &kTileRoomKey;

static void CLDAddStoryTile(UIViewController *vc) {
    if (![CLDSettings.shared boolForKey:@"feature.downloads"] || !vc.view.window) return;
    NSArray<UIView *> *rows = CLDShareRows(vc.view);
    if (CLDPanelHasDownload(rows)) {   // TikTok's own is there: ours never stays next to it
        UIView *mine = objc_getAssociatedObject(vc, kStoryTileKey);
        UICollectionView *cv = [mine.superview isKindOfClass:UICollectionView.class] ? (UICollectionView *)mine.superview : nil;
        NSNumber *room = cv ? objc_getAssociatedObject(cv, kTileRoomKey) : nil;
        if (cv && room) {
            UIEdgeInsets in = cv.contentInset;
            in.left = MAX(0, in.left - room.doubleValue);
            cv.contentInset = in;
            objc_setAssociatedObject(cv, kTileRoomKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [mine removeFromSuperview];
        objc_setAssociatedObject(vc, kStoryTileKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    UIView *row = nil;
    for (UIView *r in rows) {
        if (!r.window || r.hidden) continue;
        if (!row || [r convertRect:r.bounds toView:nil].origin.y > [row convertRect:row.bounds toView:nil].origin.y) row = r;
    }
    if (!row) return;
    UICollectionViewCell *last = nil;
    for (UIView *c in row.subviews)
        if ([c isKindOfClass:UICollectionViewCell.class] && !c.hidden && (!last || CGRectGetMaxX(c.frame) > CGRectGetMaxX(last.frame))) last = (UICollectionViewCell *)c;
    if (!last) return;
    CLDStoryTile *tile = objc_getAssociatedObject(vc, kStoryTileKey);
    if (!tile) {
        AWEAwemeModel *aweme = CLDPanelAweme(rows);
        if (!aweme) { CLDLog(@"story download: no post behind the share panel"); return; }
        tile = [CLDStoryTile new];
        tile.aweme = aweme;
        tile.panel = vc;
        [tile addTarget:tile action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        UIImageView *ownIcon = nil;
        UILabel *ownTitle = nil;
        @try { ownIcon = CLDSafeKV(last, @"imageView"); ownTitle = CLDSafeKV(last, @"titleLabel"); } @catch (__unused NSException *e) {}
        CGRect iconF = [ownIcon isKindOfClass:UIView.class] ? [ownIcon convertRect:ownIcon.bounds toView:last] : CGRectMake(6, 6, 52, 52);
        UIView *circle = [[UIView alloc] initWithFrame:iconF];
        circle.layer.cornerRadius = iconF.size.width / 2;
        circle.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.22];
        circle.userInteractionEnabled = NO;
        UIImageView *glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.to.line"
                                                                          withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:iconF.size.width * 0.42 weight:UIImageSymbolWeightSemibold]]];
        glyph.tintColor = [ownTitle isKindOfClass:UILabel.class] && ownTitle.textColor ? ownTitle.textColor : UIColor.labelColor;
        glyph.center = CGPointMake(iconF.size.width / 2, iconF.size.height / 2);
        [circle addSubview:glyph];
        [tile addSubview:circle];
        UILabel *title = [UILabel new];
        title.text = CLDL(@"Скачать");
        title.textAlignment = NSTextAlignmentCenter;
        if ([ownTitle isKindOfClass:UILabel.class]) { title.font = ownTitle.font; title.textColor = ownTitle.textColor; }
        CGRect tf = [ownTitle isKindOfClass:UIView.class] ? [ownTitle convertRect:ownTitle.bounds toView:last] : CGRectMake(0, CGRectGetMaxY(iconF) + 4, last.bounds.size.width, 17);
        title.frame = CGRectMake(0, tf.origin.y, last.bounds.size.width, MAX(17, title.font.lineHeight + 2));
        [tile addSubview:title];
        objc_setAssociatedObject(vc, kStoryTileKey, tile, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDLog(@"story download: tile added");
    }
    if ((UIView *)tile == (UIView *)last) return;
    CGFloat gap = 4;
    for (UIView *c in row.subviews) if ([c isKindOfClass:UICollectionViewCell.class] && c != last && fabs(CGRectGetMaxX(c.frame) + 4 - last.frame.origin.x) < 12) gap = last.frame.origin.x - CGRectGetMaxX(c.frame);
    // The REAL end of the row (0.70): the last item's frame from the layout — the last cell on
    // screen is not the last item in a long row, and the tile landed on another button.
    CGRect end = last.frame;
    if ([row isKindOfClass:UICollectionView.class]) {
        UICollectionView *cv = (UICollectionView *)row;
        NSInteger sec = cv.numberOfSections - 1;
        NSInteger n = sec >= 0 ? [cv numberOfItemsInSection:sec] : 0;
        UICollectionViewLayoutAttributes *la = n > 0 ? [cv.collectionViewLayout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:n - 1 inSection:sec]] : nil;
        if (la) end = la.frame;
    }
    if (tile.superview != row) [row addSubview:tile];
    // 2.1.16 (owner: «когда у видео отключено скачивание, надо сильно листать вбок, чтобы кнопка мода появилась»): the
    // tile is the row's FIRST item now — the row's list is moved right by its room (its left inset) and the tile sits in
    // front of TikTok's first item, where it is seen at once.
    if ([row isKindOfClass:UICollectionView.class]) {
        UICollectionView *cv = (UICollectionView *)row;
        CGRect first = end;
        NSInteger sec0 = cv.numberOfSections > 0 && [cv numberOfItemsInSection:0] > 0 ? 0 : -1;
        UICollectionViewLayoutAttributes *fa = sec0 == 0 ? [cv.collectionViewLayout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]] : nil;
        if (fa) first = fa.frame;
        CGFloat w = last.bounds.size.width, room = w + gap;
        CGFloat had = [objc_getAssociatedObject(cv, kTileRoomKey) doubleValue];
        if (fabs(had - room) > 0.5) {
            UIEdgeInsets in = cv.contentInset;
            in.left += room - had;
            cv.contentInset = in;
            if (cv.contentOffset.x <= -in.left + room + 1) cv.contentOffset = CGPointMake(-in.left, cv.contentOffset.y);
            objc_setAssociatedObject(cv, kTileRoomKey, @(room), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        tile.frame = CGRectMake(CGRectGetMinX(first) - room, first.origin.y, w, last.bounds.size.height);
        return;
    }
    tile.frame = CGRectMake(CGRectGetMaxX(end) + gap, end.origin.y, last.bounds.size.width, last.bounds.size.height);
    // A long row scrolls: make room for the tile at its end so it can be reached.
    if ([row isKindOfClass:UIScrollView.class]) {
        UIScrollView *sv = (UIScrollView *)row;
        CGFloat need = CGRectGetMaxX(tile.frame) + gap;
        if (sv.contentSize.width < need) sv.contentSize = CGSizeMake(need, sv.contentSize.height);
    }
}

#ifndef CLD_DOWNLOADS_ON
#define CLD_DOWNLOADS_ON ([CLDSettings.shared boolForKey:@"feature.downloads"])
#endif
// 2.1.6 (owner: «когда зажимаешь экран и через меню зажатия скачиваешь видео, где выключены скачивания, кнопка «Скачать»
// прячется за интерфейсом — надо тянуть меню с действиями влево»): for such a video TikTok adds its download action last,
// past the edge of the row. With «Загрузки» on it goes first, where it is seen at once.
static BOOL CLDIsDownloadItem(id it) {
    NSMutableArray *names = [NSMutableArray arrayWithObject:NSStringFromClass([it class])];
    for (NSString *k in @[@"channel", @"shareChannel", @"item", @"model"]) {
        @try { id v = CLDSafeKV(it, k); if (v) [names addObject:NSStringFromClass([v class])]; } @catch (__unused NSException *e) {}
    }
    for (NSString *n in names) if ([n containsString:@"Download"] || [n containsString:@"SaveVideo"] || [n containsString:@"SaveLocal"]) return YES;
    return NO;
}

%hook TTKNSharePanelViewController
- (void)applyActionRowItems:(NSArray *)items {
    if (CLD_DOWNLOADS_ON && [items isKindOfClass:NSArray.class] && items.count > 1) {
        @try {
            NSUInteger at = [items indexOfObjectPassingTest:^BOOL(id it, __unused NSUInteger i, __unused BOOL *stop) { return CLDIsDownloadItem(it); }];
            if (at != NSNotFound && at > 0) {
                NSMutableArray *m = [items mutableCopy];
                id it = m[at];
                [m removeObjectAtIndex:at];
                [m insertObject:it atIndex:0];
                items = m;
                static int n; if (n++ < 2) CLDLog(@"share panel: download moved to the front (was %lu)", (unsigned long)at);
            }
        } @catch (__unused NSException *e) {}
    }
    %orig(items);
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDAddStoryTile((UIViewController *)self); } @catch (__unused NSException *e) {}
}
- (void)viewDidLayoutSubviews {
    %orig;
    @try { if (objc_getAssociatedObject(self, kStoryTileKey)) CLDAddStoryTile((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end

// Native-button unlock. Lets TikTok's own Share/Download buttons light up for
// videos the app would otherwise block (download-disabled, geo-blocked, flagged
// "prohibited"/"classified"). Same feature.downloads toggle as the sheet above, so
// it stays off by default. When off we fall through to %orig and change nothing.
//
// Selectors are from the 47.4.0 class-dump used by the source we ported from;
// VERIFY ON DEVICE for 47.5.0 — if a getter was renamed the hook is simply a no-op,
// it can't crash. 47.5.0 uses the AWE* classes (AWEAwemeModel is what CLDDownloader
// already resolves), so we hook those only.
#ifndef CLD_DOWNLOADS_ON
#define CLD_DOWNLOADS_ON ([CLDSettings.shared boolForKey:@"feature.downloads"])
#endif

// Logos drops the closing brace of one-line methods — keep each body multi-line.
%hook AWEAwemeModel
- (BOOL)isGeoBlock {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (BOOL)isProhibited {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (BOOL)isContentClassified {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (NSInteger)preventDownloadType {
    return CLD_DOWNLOADS_ON ? 0 : %orig;
}
// 47.5.0: the author's "downloads off" also comes through these (the Share panel then
// leaves out its Download tile) — reported as allowed, so the tile and our sheet show.
- (BOOL)disableDownload {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (BOOL)preventDownload {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
%end

%hook AWELongVideoControlModel
- (BOOL)allowDownload {
    return CLD_DOWNLOADS_ON ? YES : %orig;
}
- (NSInteger)preventDownloadType {
    return CLD_DOWNLOADS_ON ? 0 : %orig;
}
%end

%hook AWEUserModel
- (BOOL)preventDownload {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
%end

%hook AWEAwemeStatusModel
- (BOOL)allowShare {
    return CLD_DOWNLOADS_ON ? YES : %orig;
}
- (BOOL)allowDownload {
    return CLD_DOWNLOADS_ON ? YES : %orig;
}
%end

#pragma mark - comment photos: no watermark, our wave HUD

// Saving a photo from comments runs TikTok's own media download with an
// AWEMediaDownloadConfigCommentImage (class-dump 47.5.0). With feature.downloads on: no
// client / server watermark, never "download forbidden", and TikTok's loading view is
// replaced by the mod's wave HUD, driven by TikTok's own start / success / failure events
// (TTKDownloadTracker). No progress is reported, so the wave eases towards 90 % meanwhile.
static BOOL CLDIsCommentImageConfig(id cfg) {
    static Class c;
    if (!c) c = NSClassFromString(@"AWEMediaDownloadConfigCommentImage");
    return c && [cfg isKindOfClass:c];
}

static CLDDownloadHUD *gPhotoHUD;
static NSTimer *gPhotoTick;

static void CLDPhotoHUDEnd(BOOL ok) {
    [gPhotoTick invalidate];
    gPhotoTick = nil;
    if (ok) [gPhotoHUD finishWithTitle:CLDL(@"Фото сохранено") subtitle:CLDL(@"без водяного знака")];
    else [gPhotoHUD failWithTitle:CLDL(@"Не удалось сохранить фото")];
    gPhotoHUD = nil;
}

%hook AWEMediaDownloadConfigCommentImage
- (BOOL)needClientWaterMark {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (BOOL)isForbidDownload {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
%end

%hook AWEMediaDownloadConfigCommon
- (id)serverWaterMarkURL {
    return CLD_DOWNLOADS_ON && CLDIsCommentImageConfig(self) ? nil : %orig;
}
%end

%hook AWEMediaDownloadLoadingView
- (void)show {
    id cfg = CLDSafeKV(self, @"config");
    if (CLD_DOWNLOADS_ON && CLDIsCommentImageConfig(cfg)) return;   // our HUD instead
    %orig;
}
%end

%hook TTKDownloadTracker
+ (void)trackerDownloadStartWithConfig:(id)config item:(id)item {
    %orig;
    if (!CLD_DOWNLOADS_ON || !CLDIsCommentImageConfig(config)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [gPhotoTick invalidate];
        gPhotoTick = nil;
        if (gPhotoHUD) { [gPhotoHUD dismiss]; gPhotoHUD = nil; }
        gPhotoHUD = [CLDDownloadHUD showInKeyWindow];
        [gPhotoHUD setTitle:CLDL(@"Сохраняю фото") subtitle:CLDL(@"из комментария")];
        __block double p = 0.05;
        __block int ticks = 0;
        gPhotoTick = [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(__unused NSTimer *t) {
            if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;
            if (++ticks > 250) { CLDPhotoHUDEnd(NO); return; }
            p += (0.9 - p) * 0.08;
            [gPhotoHUD setProgress:p];
        }];
    });
}
+ (void)trackerDownloadFinishSuccessWithConfig:(id)config item:(id)item status:(unsigned long long)status {
    %orig;
    if (CLDIsCommentImageConfig(config)) dispatch_async(dispatch_get_main_queue(), ^{ if (gPhotoHUD) CLDPhotoHUDEnd(YES); });
}
+ (void)trackerDownloadFinishFailedWithConfig:(id)config item:(id)item status:(unsigned long long)status errorDesc:(id)desc error:(id)error {
    %orig;
    if (CLDIsCommentImageConfig(config)) dispatch_async(dispatch_get_main_queue(), ^{ if (gPhotoHUD) CLDPhotoHUDEnd(NO); });
}
+ (void)trackerDownloadCancelWithConfig:(id)config downloadPhotoCount:(long long)count isDownloading:(BOOL)downloading {
    %orig;
    if (CLDIsCommentImageConfig(config)) dispatch_async(dispatch_get_main_queue(), ^{ if (gPhotoHUD) CLDPhotoHUDEnd(NO); });
}
%end

#pragma mark - stickers: «Скачать» in the sticker panel

// Tapping a sticker opens TikTok's sticker panel (chats: IMStickerDetailPanelViewController
// / AWEIMStickerPreviewPanelViewController, comments: CommentStickerPreviewPanelView). A
// «Скачать» pill is added to it: it saves the sticker the panel shows (its largest
// picture) to the photo library — an animated one as its GIF / WebP data, a still one as PNG.
static const void *kStickerBtnKey = &kStickerBtnKey;

static UIImageView *CLDLargestImageView(UIView *root) {
    UIImageView *best = nil;
    CGFloat bestArea = 0;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < 14 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden || v.alpha < 0.01) continue;
            CGFloat area = v.bounds.size.width * v.bounds.size.height;
            if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image && area > bestArea) { best = (UIImageView *)v; bestArea = area; }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return best;
}

// 2.1.8 (owner: «вместо видео-стикера при скачивании видео-стикера скачивается фото»): the largest picture of the panel
// is only the video sticker's still. The sticker's own file is looked for first: an http(s) address in the panel's
// controllers and their models (a few levels of their object properties), a video-looking one preferred; it is saved
// by the comment stickers' saver, which tells a video from an animated picture by the data itself.
extern void CLDStickerSave(NSURL *url, BOOL asVideo, void (^done)(BOOL ok));
// 2.1.16 (owner's crash log 23.11 21:30: «когда пытаешься скачать стикер, TikTok крашится»): -valueForKey: was sent to
// TikTok's objects found on the way, some of them pure Swift objects. Those do not know KVC at all, and Swift ends the
// app on an unknown message (no exception @try could catch). Only getters an object really has are called now
// (CLDSafeKV, here and everywhere in this file), and the walk remembers objects by address, neither retaining them
// nor taking weak references to them.
static void CLDCollectURLs(id obj, int depth, NSMutableOrderedSet<NSString *> *out, NSHashTable *seen) {
    if (!obj || depth > 3 || out.count > 40 || [seen containsObject:obj]) return;
    [seen addObject:obj];
    if ([obj isKindOfClass:NSURL.class]) obj = [(NSURL *)obj absoluteString];
    if ([obj isKindOfClass:NSString.class]) { if ([obj hasPrefix:@"http"]) [out addObject:obj]; return; }
    if ([obj isKindOfClass:NSArray.class]) { for (id x in [(NSArray *)obj subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)8, [(NSArray *)obj count]))]) CLDCollectURLs(x, depth + 1, out, seen); return; }
    if ([obj isKindOfClass:UIView.class] || [obj isKindOfClass:NSNumber.class] || [obj isKindOfClass:NSData.class] || [obj isKindOfClass:UIImage.class]) return;
    for (Class c = [obj class]; c && c != NSObject.class && c != UIViewController.class && c != UIResponder.class; c = class_getSuperclass(c)) {
        unsigned n = 0;
        objc_property_t *pl = class_copyPropertyList(c, &n);
        for (unsigned i = 0; i < n && out.count <= 40; i++) {
            const char *attr = property_getAttributes(pl[i]);
            if (!attr || strncmp(attr, "T@", 2) != 0) continue;   // objects only
            NSString *name = @(property_getName(pl[i]));
            if ([name hasPrefix:@"delegate"] || [name containsString:@"Delegate"] || [name containsString:@"parent"] || [name containsString:@"View"] || [name isEqualToString:@"superclass"]) continue;
            const char *g = strstr(attr, ",G");   // a custom getter name
            NSString *getter = name;
            if (g) { g += 2; const char *e = strchr(g, ','); getter = e ? [[NSString alloc] initWithBytes:g length:(NSUInteger)(e - g) encoding:NSUTF8StringEncoding] : @(g); }
            id v = getter.length ? CLDSafeKV(obj, getter) : nil;
            CLDCollectURLs(v, depth + 1, out, seen);
        }
        free(pl);
    }
}
static NSURL *CLDStickerFileURL(UIView *panel) {
    NSMutableOrderedSet<NSString *> *urls = [NSMutableOrderedSet orderedSet];
    NSHashTable *seen = [NSHashTable hashTableWithOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality];
    for (UIResponder *r = panel; r; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) { CLDCollectURLs(r, 0, urls, seen); if (urls.count) break; }
    }
    NSString *video = nil, *any = nil;
    for (NSString *u in urls) {
        NSString *l = u.lowercaseString;
        if ([l containsString:@"avatar"] || [l containsString:@"profile"]) continue;
        if (!video && ([l containsString:@".mp4"] || [l containsString:@"video"] || [l containsString:@"mime_type=video"])) video = u;
        if (!any && ([l containsString:@"sticker"] || [l containsString:@"emoji"] || [l containsString:@"tos-"])) any = u;
    }
    NSString *pick = video ?: any;
    return pick ? [NSURL URLWithString:pick] : nil;
}

static void CLDSaveStickerImage(UIView *panel);
extern void CLDStickerSaveFrames(NSArray<UIImage *> *frames, NSArray<NSNumber *> *delays, BOOL asVideo, void (^done)(BOOL ok));
NSArray<UIImage *> *CLDFramesOfImage(id img, NSArray<NSNumber *> **delays);

// 2.1.30 (owner: «стикеры не скачиваются»): the panel itself is asked first, as the comments' saver does: a video
// sticker's player file, then the frames its largest animated view is playing (TikTok's decoder already read them),
// then the file found in the models, then the still picture. Each try is written to the log («sticker panel: …»).
static NSURL *CLDPanelPlayerURL(CALayer *l, int depth) {
    if ([l isKindOfClass:AVPlayerLayer.class]) {
        AVAsset *a = ((AVPlayerLayer *)l).player.currentItem.asset;
        if ([a isKindOfClass:AVURLAsset.class]) return ((AVURLAsset *)a).URL;
    }
    if (depth <= 0) return nil;
    for (CALayer *s in l.sublayers) { NSURL *u = CLDPanelPlayerURL(s, depth - 1); if (u) return u; }
    return nil;
}
static NSArray<UIImage *> *CLDPanelFrames(UIView *root, NSArray<NSNumber *> **delays, NSString **where) {
    NSArray *best = nil, *bestDelays = nil;
    CGFloat bestArea = 0;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < 14 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden || v.alpha < 0.01) continue;
            [next addObjectsFromArray:v.subviews];
            CGFloat area = v.bounds.size.width * v.bounds.size.height;
            if (area < 40 * 40 || area <= bestArea) continue;
            for (NSString *k in @[@"animateImage", @"animatedImage", @"image"]) {
                SEL sel = NSSelectorFromString(k);
                if (![v respondsToSelector:sel]) continue;
                id img = ((id (*)(id, SEL))objc_msgSend)(v, sel);
                NSArray *ds = nil;
                NSArray *f = CLDFramesOfImage(img, &ds);
                if (f.count > 1) { best = f; bestDelays = ds; bestArea = area; if (where) *where = NSStringFromClass(v.class); break; }
            }
        }
        level = next;
    }
    if (delays) *delays = bestDelays;
    return best;
}

static NSString *CLDPanelName(UIView *panel) {
    id owner = [panel.nextResponder isKindOfClass:UIViewController.class] ? panel.nextResponder : panel;
    return NSStringFromClass([owner class]);
}
static void CLDSaveSticker(UIView *panel) {
    NSURL *player = nil, *file = nil;
    NSArray<UIImage *> *frames = nil;
    NSArray<NSNumber *> *delays = nil;
    NSString *where = nil;
    @try { player = CLDPanelPlayerURL(panel.layer, 14); } @catch (__unused NSException *e) {}
    if (!(player.isFileURL || [player.scheme hasPrefix:@"http"])) player = nil;
    @try { if (!player) frames = CLDPanelFrames(panel, &delays, &where); } @catch (__unused NSException *e) {}
    @try { if (!player && !frames) file = CLDStickerFileURL(panel); } @catch (__unused NSException *e) {}
    UIImageView *iv = CLDLargestImageView(panel);
    CLDLog(@"sticker panel: %@, player %@, %lu frames (%@), file %@%@, picture %@ %.0fx%.0f",
           CLDPanelName(panel), player.lastPathComponent ?: @"-", (unsigned long)frames.count, where ?: @"-",
           file.host ?: @"-", file ? [@"/…" stringByAppendingString:file.lastPathComponent ?: @""] : @"",
           iv ? NSStringFromClass(iv.class) : @"-", iv.bounds.size.width, iv.bounds.size.height);
    __weak UIView *wp = panel;
    void (^still)(void) = ^{ UIView *p = wp; if (p) CLDSaveStickerImage(p); else CLDLog(@"sticker panel: closed before the picture was saved"); };
    if (!player && !frames && !file) { still(); return; }
    CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
    [hud setTitle:CLDL(@"Сохраняю стикер") subtitle:nil];
    [hud setProgress:0.3];
    void (^done)(BOOL) = ^(BOOL ok) {
        if (ok) { [hud finishWithTitle:CLDL(@"Стикер сохранён") subtitle:CLDL(@"в галерее")]; return; }
        // Not a moving sticker after all (or its file did not open): the picture, as before.
        CLDLog(@"sticker panel: the animated sticker did not save, saving its picture");
        [hud dismiss];
        still();
    };
    if (frames) CLDStickerSaveFrames(frames, delays, YES, done);
    else CLDStickerSave(player ?: file, YES, done);
}

static void CLDSaveStickerImage(UIView *panel) {
    UIImageView *iv = CLDLargestImageView(panel);
    UIImage *img = iv.image;
    CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
    [hud setTitle:CLDL(@"Сохраняю стикер") subtitle:nil];
    [hud setProgress:0.3];
    if (!img) { CLDLog(@"sticker panel: no picture found in %@", CLDPanelName(panel)); [hud failWithTitle:CLDL(@"Стикер не найден")]; return; }
    NSData *data = nil;
    SEL animated = NSSelectorFromString(@"animatedImageData");   // YYImage (animated stickers)
    if ([img respondsToSelector:animated]) data = ((id (*)(id, SEL))objc_msgSend)(img, animated);
    if (![data isKindOfClass:NSData.class] || !data.length) data = UIImagePNGRepresentation(img);
    if (!data.length) { [hud failWithTitle:CLDL(@"Не удалось сохранить стикер")]; return; }
    void (^save)(void) = ^{
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            [[PHAssetCreationRequest creationRequestForAsset] addResourceWithType:PHAssetResourceTypePhoto data:data options:nil];
        } completionHandler:^(BOOL ok, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ok) [hud finishWithTitle:CLDL(@"Стикер сохранён") subtitle:CLDL(@"в галерее")];
                else { CLDLog(@"sticker save failed: %@", err); [hud failWithTitle:CLDL(@"Не удалось сохранить стикер")]; }
            });
        }];
    };
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
        if (st != PHAuthorizationStatusDenied) save();
        else dispatch_async(dispatch_get_main_queue(), ^{ [hud failWithTitle:CLDL(@"Нет доступа к галерее")]; });
    }];
}

static void CLDAddStickerButton(UIView *panel) {
    if (!CLD_DOWNLOADS_ON || !panel.window || objc_getAssociatedObject(panel, kStickerBtnKey)) return;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.title = CLDL(@"Скачать");
    c.image = [UIImage systemImageNamed:@"arrow.down.circle.fill"];
    c.imagePadding = 6;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.baseBackgroundColor = [UIColor colorWithWhite:0.12 alpha:0.85];
    c.baseForegroundColor = UIColor.whiteColor;
    b.configuration = c;
    __weak UIView *wp = panel;
    [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { UIView *p = wp; if (p) CLDSaveSticker(p); }]
        forControlEvents:UIControlEventTouchUpInside];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [panel addSubview:b];
    // Top centre: the panel's report flag sits top-left (the pill used to cover it), × top-right.
    [NSLayoutConstraint activateConstraints:@[
        [b.centerXAnchor constraintEqualToAnchor:panel.centerXAnchor],
        [b.topAnchor constraintEqualToAnchor:panel.safeAreaLayoutGuide.topAnchor constant:14],
    ]];
    objc_setAssociatedObject(panel, kStickerBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDLog(@"sticker panel: «Скачать» added to %@", CLDPanelName(panel));
}

%hook _TtC17TikTokIMImplSwift34IMStickerDetailPanelViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDAddStickerButton(((UIViewController *)self).view); } @catch (__unused NSException *e) {}
}
%end

%hook AWEIMStickerPreviewPanelViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDAddStickerButton(((UIViewController *)self).view); } @catch (__unused NSException *e) {}
}
%end

// 2.1.30: TikTok 47.9 opens the stickers people made with AI in a panel of its own.
%hook AWEIMImagineStickerDetailPanelViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDAddStickerButton(((UIViewController *)self).view); } @catch (__unused NSException *e) {}
}
%end

%hook _TtC17TikTokCommentImpl30CommentStickerPreviewPanelView
- (void)didMoveToWindow {
    %orig;
    @try { CLDAddStickerButton((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
