// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// 0.45 batch (owner's list 0.42):
//  • «Офлайн-видео» (offline.count: 0 = TikTok's own choice, else 1000 / 2500 / 5000 / 100000):
//    TikTok's offline mode keeps its target in +[AWEOfflineVideoConfigUtils shouldDownloadCount]
//    and clamps through +getFinalCountWithCount:; with our count set both answer it. How many
//    videos really arrive is still up to TikTok's downloader and server.
//  • PiP that survives scrolling (pip.keep): TikTok enters picture-in-picture through
//    +[AWEAwemeInteractionManager pictureInPicture:enterFrom:enterMethod:panelSource:completion:]
//    and stops it when the next video plays. When PiP was on and TikTok itself stopped it
//    (-[AVPictureInPictureController stopPictureInPicture]), the next video shown in the feed
//    re-enters PiP with the same parameters. Closing PiP with its own ✕ (not a programmatic
//    stop) ends it for good.
//  • «Удалить все репосты» (Развлечения, double confirmation, cancellable): on the own
//    profile's «Репосты» tab the loaded videos go one by one to TikTok's own
//    -[TTKRepostDeleter deleteWithModel:], scrolling the list to make TikTok load more.
#import <UIKit/UIKit.h>
#import <AVKit/AVKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDLoc.h"
#import "CLDSheet.h"
#import "CLDDownloadHUD.h"
#import "CLDDownloader.h"
#import "CLDTheme.h"
#import "CLDRegistry.h"

static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

#pragma mark - offline count

static long long CLDOfflineCount(void) {
    long long n = [[CLDSettings.shared objectForKey:@"offline.count"] longLongValue];
    return n >= 1000 ? n : 0;
}

%hook AWEOfflineVideoConfigUtils
+ (long long)shouldDownloadCount {
    long long n = CLDOfflineCount();
    return n ?: %orig;
}
+ (int)getFinalCountWithCount:(int)count {
    long long n = CLDOfflineCount();
    return n ? (int)MIN(n, (long long)INT_MAX) : %orig;
}
%end

void CLDOfflineApply(long long n) {
    // Do not overwrite TikTok's persistent store via setShouldDownloadCount:, so resetting to 0 ("Как в TikTok")
    // cleanly falls back to TikTok's original count via %orig.
    [CLDSettings.shared setQuietObject:@(n) forKey:@"offline.count"];
    CLDLog(@"offline: target %lld videos", n);
}

#pragma mark - PiP that keeps going

static BOOL gPipWanted = NO;
static CFAbsoluteTime gPipStoppedByApp = 0;
static id gPipFrom, gPipMethod, gPipSource;
static __weak id gPipAweme;

static void CLDPipReset(void) {
    gPipWanted = NO;
    gPipStoppedByApp = 0;
    gPipAweme = nil;
    gPipFrom = nil;
    gPipMethod = nil;
    gPipSource = nil;
}

%hook AWEAwemeInteractionManager
+ (void)pictureInPicture:(id)aweme enterFrom:(id)from enterMethod:(id)method panelSource:(id)source completion:(id)completion {
    %orig;
    if (![CLDSettings.shared boolForKey:@"pip.keep"]) { CLDPipReset(); return; }
    gPipWanted = YES;
    gPipStoppedByApp = 0;
    gPipAweme = aweme;
    gPipFrom = from; gPipMethod = method; gPipSource = source;
}
%end

%hook AVPictureInPictureController
- (void)stopPictureInPicture {
    if (gPipWanted) gPipStoppedByApp = CFAbsoluteTimeGetCurrent();
    %orig;
}
- (void)startPictureInPicture {
    gPipStoppedByApp = 0;
    %orig;
}
%end

static void CLDPipFollow(id aweme) {
    if (![CLDSettings.shared boolForKey:@"pip.keep"]) { if (gPipWanted) CLDPipReset(); return; }
    if (!gPipWanted || !aweme || aweme == gPipAweme) return;
    // Only after TikTok closed PiP itself (the scroll) — not after the user's ✕.
    if (gPipStoppedByApp == 0 || CFAbsoluteTimeGetCurrent() - gPipStoppedByApp > 4.0) {
        CLDPipReset();
        return;
    }
    gPipStoppedByApp = 0;
    gPipAweme = aweme;
    __weak id wa = aweme;
    id from = gPipFrom, method = gPipMethod, source = gPipSource;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        id a = wa;
        if (!gPipWanted || a != gPipAweme) return;
        Class c = NSClassFromString(@"AWEAwemeInteractionManager");
        SEL s = NSSelectorFromString(@"pictureInPicture:enterFrom:enterMethod:panelSource:completion:");
        if (!a || ![c respondsToSelector:s]) return;
        @try { ((void (*)(id, SEL, id, id, id, id, id))objc_msgSend)(c, s, a, from, method, source, nil); }
        @catch (NSException *e) { CLDLog(@"pip: re-enter failed %@", e.reason); }
        CLDLog(@"pip: followed to the next video");
    });
}

%hook AWEPlayInteractionAuthorElement
- (void)containerWillDisplay {
    %orig;
    @try { CLDPipFollow(CLDKV(CLDKV(self, @"viewModel"), @"model")); } @catch (__unused NSException *e) {}
}
%end

#pragma mark - delete all reposts

static BOOL gDeleting = NO, gCancel = NO;
static NSUInteger gRepostGen = 0;

static UICollectionView *CLDFindRepostList(UIView *root, int depth) {
    if ([root isKindOfClass:UICollectionView.class] && root.window) {
        for (UIView *c in ((UICollectionView *)root).visibleCells) {
            NSString *n = NSStringFromClass(c.class);
            if ([n containsString:@"Repost"] || [n containsString:@"UserWork"]) return (UICollectionView *)root;
        }
    }
    if (depth <= 0) return nil;
    for (UIView *s in root.subviews) { UICollectionView *cv = CLDFindRepostList(s, depth - 1); if (cv) return cv; }
    return nil;
}

static id CLDAwemeOfCell(UIView *cell) {
    for (NSString *k in @[@"aweme", @"awemeModel", @"model", @"viewModel"]) {
        id v = CLDKV(cell, k);
        if ([v isKindOfClass:NSClassFromString(@"AWEAwemeModel")]) return v;
        id inner = CLDKV(v, @"aweme") ?: CLDKV(v, @"model");
        if ([inner isKindOfClass:NSClassFromString(@"AWEAwemeModel")]) return inner;
    }
    return nil;
}

// 2.1.1 (owner: «удаление репостов не работает. Должно серверно, постепенно по одному удалять репосты. При нажатии
// открывай окно с процессом удаления и предупреждением «не выходите из этого окна, иначе всё приостановится». Если
// возможно, удаляй пачками и очень быстро»).
// Why it did nothing: in 47.x TikTok's deleter (-[<TTKRepostDeleterProtocol> deleteWithModel:]) takes a
// TTKUpvoteDataControllerDeleteModel {upvote: TTKUpvoteModel, awemeModel}, not the video — the video went in and
// was silently ignored. Now: the deleter of TTKUpvoteService (TikTok's own, then TTKRepostDeleter.shared), a real
// delete model (my upvote from the video's upvote data controller, or one built from the video id and me), no
// TikTok toast per item, the server's answer counted. Up to 4 requests in flight, the next batch when they answer.
// A full-screen window shows the progress; leaving the app pauses, coming back resumes.
@interface CLDRepostWindow : UIWindow
@property (nonatomic, strong) UILabel *count, *status;
@property (nonatomic, strong) UIButton *stop;
@end
@implementation CLDRepostWindow
@end

static CLDRepostWindow *gRepostWin;
static NSUInteger gRepostOK = 0, gRepostFail = 0, gInFlight = 0;
static BOOL gPaused = NO;

static void CLDRepostUI(NSString *status) {
    gRepostWin.count.text = [NSString stringWithFormat:@"%lu", (unsigned long)gRepostOK];
    if (status) gRepostWin.status.text = status;
}

static void CLDRepostFinish(NSString *title) {
    gDeleting = NO;
    CLDRepostUI(title);
    [gRepostWin.stop setTitle:CLDL(@"Закрыть") forState:UIControlStateNormal];
    CLDLog(@"reposts: %@ — deleted %lu, failed %lu", title, (unsigned long)gRepostOK, (unsigned long)gRepostFail);
}

static id CLDRepostDeleter(void) {
    Class svc = NSClassFromString(@"TTKUpvoteService");
    id service = [svc respondsToSelector:@selector(sharedService)] ? ((id (*)(id, SEL))objc_msgSend)(svc, @selector(sharedService)) : nil;
    id d = [service respondsToSelector:@selector(repostDeleter)] ? ((id (*)(id, SEL))objc_msgSend)(service, @selector(repostDeleter)) : nil;
    if (!d) {
        Class dc = NSClassFromString(@"TTKRepostDeleter");
        if ([dc respondsToSelector:@selector(shared)]) d = ((id (*)(id, SEL))objc_msgSend)(dc, @selector(shared));
    }
    return [d respondsToSelector:NSSelectorFromString(@"deleteWithModel:")] ? d : nil;
}

static id CLDUpvoteFromManager(NSString *aid);
static id CLDMyUpvoteFor(id aweme, NSString *aid) {
    id fromList = CLDUpvoteFromManager(aid);
    if (fromList) return fromList;
    Class svc = NSClassFromString(@"TTKUpvoteService");
    id service = [svc respondsToSelector:@selector(sharedService)] ? ((id (*)(id, SEL))objc_msgSend)(svc, @selector(sharedService)) : nil;
    SEL get = NSSelectorFromString(@"getUpvoteDataControllerWithAwemeId:");
    id dc = [service respondsToSelector:get] ? ((id (*)(id, SEL, id))objc_msgSend)(service, get, aid) : nil;
    id mine = CLDKV(dc, @"myUpvote");
    if (mine) return mine;
    // 2.1.12 (owner: «удаление репостов всех — ошибка»; the reference takes each repost back with the ids the repost list gave):
    // a repost model made up here had no upvoteID, and the server refused it. Without TikTok's own model there is
    // nothing to send.
    return nil;
}
static BOOL CLDHasRepostID(id upvote) {
    id u = CLDKV(upvote, @"upvoteID");
    return [u isKindOfClass:NSString.class] && [(NSString *)u length] > 0;
}

static NSUInteger gRefusedInRow = 0;   // 2.1.12: three answers missing in a row → TikTok has stopped taking them
static NSUInteger gSkipped = 0;        // reposts TikTok gave no repost id for
static BOOL CLDDeleteWith(id deleter, id aweme, NSString *aid, id up);
static BOOL CLDDeleteOne(id deleter, id aweme, NSString *aid) {
    id up = CLDMyUpvoteFor(aweme, aid);
    if (!up || !CLDHasRepostID(up)) { gSkipped++; return NO; }
    return CLDDeleteWith(deleter, aweme, aid, up);
}
// 2.1.16 (owner: «удаление репостов должно работать всегда, принцип работы из эталон бери»). the reference takes each repost's
// own id from the list (item, repost id, carrier) and takes them back one by one. Here a video whose repost model TikTok
// had not loaded yet was skipped. Now its repost data is loaded first — TikTok's own data controller of the video
// (+[TTKUpvoteDataController dataControllerWithAwemeId:], -refreshWithInsertId:completion:) — and your repost read from it.
static void CLDFetchMyUpvote(NSString *aid, void (^done)(id up)) {
    id up = CLDUpvoteFromManager(aid);
    if (up && CLDHasRepostID(up)) { done(up); return; }
    Class dcc = NSClassFromString(@"TTKUpvoteDataController");
    SEL mk = NSSelectorFromString(@"dataControllerWithAwemeId:");
    id dc = nil;
    @try { dc = [dcc respondsToSelector:mk] ? ((id (*)(id, SEL, id))objc_msgSend)(dcc, mk, aid) : nil; } @catch (__unused NSException *e) {}
    id mine = CLDKV(dc, @"myUpvote");
    if (mine && CLDHasRepostID(mine)) { done(mine); return; }
    SEL rf = NSSelectorFromString(@"refreshWithInsertId:completion:");
    if (![dc respondsToSelector:rf]) { done(nil); return; }
    __block BOOL answered = NO;
    void (^fin)(void) = ^{
        if (answered) return;
        answered = YES;
        id m = CLDKV(dc, @"myUpvote");
        done(CLDHasRepostID(m) ? m : nil);
    };
    void (^cb)(void) = ^{ dispatch_async(dispatch_get_main_queue(), fin); };   // its arguments are not needed
    @try { ((void (*)(id, SEL, id, id))objc_msgSend)(dc, rf, nil, cb); } @catch (__unused NSException *e) { fin(); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), fin);
}
static BOOL CLDDeleteWith(id deleter, id aweme, NSString *aid, id up) {
    Class mc = NSClassFromString(@"TTKUpvoteDataControllerDeleteModel");
    if (!mc || !up) return NO;
    id m = [mc new];
    BOOL counted = NO;
    NSUInteger gen = gRepostGen;
    @try {
        [m setValue:up forKey:@"upvote"];
        [m setValue:aweme forKey:@"awemeModel"];
        [m setValue:@YES forKey:@"notShowToast"];
        // The repost's carrier type (video, photo, comment…) goes with it, as TikTok's own undo sends it.
        id carrier = CLDKV(up, @"carrierType");
        if ([carrier respondsToSelector:@selector(integerValue)]) @try { [m setValue:@([carrier integerValue]) forKey:@"upvoteType"]; } @catch (__unused NSException *e) {}
        Class tc = NSClassFromString(@"TTKUpvoteTrackContext");
        if (tc) @try { [m setValue:[tc new] forKey:@"trackerContext"]; } @catch (__unused NSException *e) {}
        __block BOOL finished = NO;
        void (^settle)(BOOL) = ^(BOOL answered) {
            if (finished || gen != gRepostGen) return;
            finished = YES;
            if (gInFlight) gInFlight--;
            if (answered) { gRepostOK++; gRefusedInRow = 0; }
            else { gRepostFail++; gRefusedInRow++; }
            CLDRepostUI(nil);
        };
        void (^done)(void) = ^{ dispatch_async(dispatch_get_main_queue(), ^{ settle(YES); }); };
        [m setValue:done forKey:@"completion"];
        gInFlight++;
        counted = YES;
        ((void (*)(id, SEL, id))objc_msgSend)(deleter, NSSelectorFromString(@"deleteWithModel:"), m);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ settle(NO); });
        return YES;
    } @catch (NSException *e) {
        CLDLog(@"reposts: delete failed %@", e.reason);
        if (counted && gen == gRepostGen && gInFlight) gInFlight--;
        if (gen == gRepostGen) gRepostFail++;
        return NO;
    }
}

static void CLDDeleteStep(UICollectionView *cv, NSMutableSet *done, int idle) {
    if (gCancel) { CLDRepostFinish(CLDL(@"Остановлено")); return; }
    NSUInteger gen = gRepostGen;
    if (gPaused || gInFlight >= 4) {   // waiting: the app left the screen, or the batch is still with the server
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gen == gRepostGen) CLDDeleteStep(cv, done, idle);
        });
        return;
    }
    if (!cv.window) { CLDRepostFinish(CLDL(@"Список репостов закрыт — остановлено")); return; }
    id deleter = CLDRepostDeleter();
    if (!deleter) { CLDRepostFinish(CLDL(@"В этой версии TikTok удаление недоступно")); return; }
    NSUInteger started = 0;
    for (UIView *c in cv.visibleCells) {
        if (gInFlight >= 4) break;
        id a = CLDAwemeOfCell(c);
        NSString *aid = [CLDKV(a, @"awemeId") description] ?: [CLDKV(a, @"awemeID") description];
        if (!a || !aid.length || [done containsObject:aid]) continue;
        [done addObject:aid];
        if (CLDDeleteOne(deleter, a, aid)) started++;
    }
    if (!started) {
        if (idle >= 4) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (gen != gRepostGen) return;
                CLDLog(@"reposts: finished (ok=%lu fail=%lu skipped=%lu)", (unsigned long)gRepostOK, (unsigned long)gRepostFail, (unsigned long)gSkipped);
                CLDRepostFinish([NSString stringWithFormat:CLDL(@"Готово · не удалось: %lu"), (unsigned long)gRepostFail]);
            });
            return;
        }
        // Scroll on: TikTok loads the next page of the list.
        CGFloat maxY = MAX(0, cv.contentSize.height - cv.bounds.size.height);
        [cv setContentOffset:CGPointMake(0, MIN(maxY, cv.contentOffset.y + cv.bounds.size.height)) animated:NO];
        CLDRepostUI(CLDL(@"Загружаю следующие…"));
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gen == gRepostGen) CLDDeleteStep(cv, done, idle + 1);
        });
        return;
    }
    CLDRepostUI(CLDL(@"Удаляю…"));
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen == gRepostGen) CLDDeleteStep(cv, done, 0);
    });
}

@interface NSObject (CLDRepostInit)
- (instancetype)initWithUserID:(NSString *)uid;
@end

// 2.1.6 (owner: «удалить репосты не работает, вылезает ошибка «открой …» (не видно, что открыть)»). It needed the
// profile's «Репосты» tab to be on screen under the mod's menu, and said so in a one-line toast that was cut off. Now
// the list is loaded by TikTok's own repost list data manager (TTKUserProfileUpvoteItemListDataManager for your uid,
// the same one the tab uses), page by page, wherever you start it; each video's own upvote data controller gives the
// delete model. The visible list is only a fallback, and every message is shown in full in the progress window.
// 2.1.47 (owner: «удаления репостов должно работать даже без захода во вкладку»): the manager was never made, because
// +[AWEUserModel currentUser] is not in TikTok 47.9, so every run fell back to the list on screen. The uid now comes
// from the registry (the logged-in account), and a new manager is made after an account switch.
static id CLDRepostManager(void) {
    static id mgr;
    static NSString *mgrUID;
    NSString *uid = [CLDRegistry.shared currentUID];
    if (mgr && (!uid.length || [uid isEqualToString:mgrUID])) return mgr;
    Class c = NSClassFromString(@"TTKUserProfileUpvoteItemListDataManager");
    SEL init = NSSelectorFromString(@"initWithUserID:");
    if (!c || !uid.length || ![c instancesRespondToSelector:init]) {
        CLDLog(@"reposts: no list manager (class %d, uid %d)", c != nil, uid.length > 0);
        return nil;
    }
    mgr = [[c alloc] initWithUserID:uid];
    if (!mgr) return nil;
    mgrUID = uid;
    @try {
        [mgr setValue:@YES forKey:@"isCurrentUser"];
        [mgr setValue:@YES forKey:@"isProfile"];
        [mgr setValue:@30 forKey:@"pageSize"];
    } @catch (__unused NSException *e) {}
    return mgr;
}

static id CLDAwemeOfItem(id item) {
    Class am = NSClassFromString(@"AWEAwemeModel");
    if ([item isKindOfClass:am]) return item;
    for (NSString *k in @[@"aweme", @"awemeModel", @"item", @"model"]) {
        id v = CLDKV(item, k);
        if ([v isKindOfClass:am]) return v;
    }
    return nil;
}

// One page from the manager: refresh (the first, or again once a page is through: the deleted ones are gone from it),
// or the next page. `done` gets the videos the manager now holds, or nil when it never answered.
static void CLDRepostLoad(BOOL more, void (^done)(NSArray *awemes)) {
    id mgr = CLDRepostManager();
    SEL sel = NSSelectorFromString(more ? @"loadMoreWithCompletion:" : @"refreshWithCompletion:");
    if (![mgr respondsToSelector:sel]) { done(nil); return; }
    __block BOOL answered = NO;
    void (^finish)(void) = ^{
        if (answered) return;
        answered = YES;
        NSMutableArray *out = [NSMutableArray array];
        id src = CLDKV(mgr, @"dataSource");
        if ([src isKindOfClass:NSArray.class]) for (id it in (NSArray *)src) { id a = CLDAwemeOfItem(it); if (a) [out addObject:a]; }
        CLDLog(@"reposts: %@ gave %lu videos (%lu items)", more ? @"next page" : @"refresh", (unsigned long)out.count,
               (unsigned long)([src isKindOfClass:NSArray.class] ? [(NSArray *)src count] : 0));
        done(out);
    };
    // The completion's arguments differ between builds: the block takes none (extra ones are ignored by the calling
    // convention) and reads the manager's own state afterwards.
    void (^cb)(void) = ^{ dispatch_async(dispatch_get_main_queue(), finish); };
    @try { ((void (*)(id, SEL, id))objc_msgSend)(mgr, sel, cb); } @catch (NSException *e) { CLDLog(@"reposts: load failed %@", e.reason); }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (answered) return;
        answered = YES;
        done(nil);
    });
}

static id CLDUpvoteFromManager(NSString *aid) {
    id mgr = CLDRepostManager();
    SEL s = NSSelectorFromString(@"dataControllerWithAwemeID:");
    id dc = [mgr respondsToSelector:s] ? ((id (*)(id, SEL, id))objc_msgSend)(mgr, s, aid) : nil;
    return CLDKV(dc, @"myUpvote");
}

static void CLDRepostRun(NSMutableSet *done, int emptyRounds, BOOL more);
static void CLDRepostDeleteBatch(NSArray *awemes, NSUInteger i, NSMutableSet *done, BOOL hasMore) {
    if (gCancel) { CLDRepostFinish(CLDL(@"Остановлено")); return; }
    // 2.1.12 (the reference's manners): one repost at a time, a pause between two, and a stop when TikTok stops answering.
    if (gRefusedInRow >= 3) {
        CLDRepostFinish([NSString stringWithFormat:CLDL(@"TikTok перестал отвечать. Удалено: %lu. Подожди немного и запусти ещё раз."), (unsigned long)gRepostOK]);
        return;
    }
    if (gPaused || gInFlight >= 1) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDRepostDeleteBatch(awemes, i, done, hasMore); });
        return;
    }
    id deleter = CLDRepostDeleter();
    if (!deleter) { CLDRepostFinish(CLDL(@"В этой версии TikTok удаление репостов недоступно.")); return; }
    while (i < awemes.count) {
        id a = awemes[i];
        NSString *aid = [CLDKV(a, @"awemeId") description] ?: [CLDKV(a, @"awemeID") description];
        if (aid.length && ![done containsObject:aid]) break;
        i++;
    }
    if (i < awemes.count) {
        id a = awemes[i];
        NSString *aid = [CLDKV(a, @"awemeId") description] ?: [CLDKV(a, @"awemeID") description];
        [done addObject:aid];
        NSUInteger gen = gRepostGen;
        gInFlight++;   // the repost data is being loaded: nothing else starts meanwhile
        CLDFetchMyUpvote(aid, ^(id up) {
            if (gen != gRepostGen) return;
            if (gInFlight) gInFlight--;
            if (gCancel) { CLDRepostFinish(CLDL(@"Остановлено")); return; }
            BOOL sent = up ? CLDDeleteWith(deleter, a, aid, up) : NO;
            if (!up) gSkipped++;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((sent ? 1.5 : 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (gen == gRepostGen) CLDRepostDeleteBatch(awemes, i + 1, done, hasMore);
            });
        });
        return;
    }
    CLDRepostUI(CLDL(@"Удаляю…"));
    // The page is through: wait for its answers, then the next page (or the first one again).
    NSUInteger gen = gRepostGen;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen == gRepostGen) CLDRepostRun(done, 0, hasMore);
    });
}

static void CLDRepostRun(NSMutableSet *done, int emptyRounds, BOOL more) {
    if (gCancel) { CLDRepostFinish(CLDL(@"Остановлено")); return; }
    NSUInteger gen = gRepostGen;
    if (gPaused || gInFlight > 0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gen == gRepostGen) CLDRepostRun(done, emptyRounds, more);
        });
        return;
    }
    CLDRepostUI(CLDL(@"Загружаю список репостов…"));
    CLDRepostLoad(more, ^(NSArray *awemes) {
        if (gen != gRepostGen) return;
        if (gCancel) { CLDRepostFinish(CLDL(@"Остановлено")); return; }
        if (!awemes) {
            if (gRepostOK) { CLDRepostFinish([NSString stringWithFormat:CLDL(@"Готово · не удалось: %lu"), (unsigned long)gRepostFail]); return; }
            CLDRepostFinish(CLDL(@"TikTok не отдал список репостов. Проверь интернет и запусти ещё раз."));
            return;
        }
        NSMutableArray *fresh = [NSMutableArray array];
        for (id a in awemes) {
            NSString *aid = [CLDKV(a, @"awemeId") description] ?: [CLDKV(a, @"awemeID") description];
            if (aid.length && ![done containsObject:aid]) [fresh addObject:a];
        }
        BOOL hasMore = [CLDKV(CLDRepostManager(), @"loadmoreHasMore") boolValue] || [CLDKV(CLDRepostManager(), @"refreshHasMore") boolValue];
        if (!fresh.count) {
            if (hasMore && emptyRounds < 3) { CLDRepostRun(done, emptyRounds + 1, YES); return; }
            if (!more && emptyRounds < 1) { CLDRepostRun(done, emptyRounds + 1, NO); return; }   // once more from the top
            CLDRepostFinish(gRepostOK ? [NSString stringWithFormat:CLDL(@"Готово · удалено: %lu"), (unsigned long)gRepostOK] : CLDL(@"Репостов нет"));
            return;
        }
        CLDRepostDeleteBatch(fresh, 0, done, hasMore);
    });
}

@interface CLDRepostTarget : NSObject
@end
@implementation CLDRepostTarget
+ (void)stopTapped {
    if (gDeleting) { gCancel = YES; return; }
    UIWindow *w = gRepostWin;
    [UIView animateWithDuration:0.25 animations:^{ w.alpha = 0; } completion:^(__unused BOOL f) {
        w.hidden = YES;
        w.windowScene = nil;
        if (gRepostWin == w) gRepostWin = nil;
    }];
}
@end

static void CLDShowRepostWindow(void) {
    if (gRepostWin) {
        gRepostWin.hidden = YES;
        gRepostWin.windowScene = nil;
        gRepostWin = nil;
    }
    UIWindowScene *scene = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene *)sc; if (sc.activationState == UISceneActivationStateForegroundActive) break; }
    if (!scene) return;
    CLDRepostWindow *w = [[CLDRepostWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 20;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = [UIColor colorWithWhite:0.04 alpha:0.96];
    w.rootViewController = vc;
    UILabel *(^label)(CGFloat, UIFontWeight, UIColor *) = ^UILabel *(CGFloat size, UIFontWeight wt, UIColor *c) {
        UILabel *l = [UILabel new];
        l.translatesAutoresizingMaskIntoConstraints = NO;
        l.font = [UIFont systemFontOfSize:size weight:wt];
        l.textColor = c;
        l.textAlignment = NSTextAlignmentCenter;
        l.numberOfLines = 0;
        [vc.view addSubview:l];
        return l;
    };
    UILabel *title = label(20, UIFontWeightBold, UIColor.whiteColor);
    title.text = CLDL(@"Удаление репостов");
    w.count = label(64, UIFontWeightHeavy, CLDTheme.shared.accentBright);
    w.count.text = @"0";
    UILabel *sub = label(15, UIFontWeightMedium, [UIColor colorWithWhite:0.75 alpha:1]);
    sub.text = CLDL(@"удалено");
    w.status = label(15, UIFontWeightRegular, [UIColor colorWithWhite:0.75 alpha:1]);
    w.status.text = CLDL(@"Начинаю…");
    UILabel *warn = label(14, UIFontWeightSemibold, UIColor.systemOrangeColor);
    warn.text = CLDL(@"Не выходите из этого окна, иначе всё приостановится");
    w.stop = [UIButton buttonWithType:UIButtonTypeSystem];
    w.stop.translatesAutoresizingMaskIntoConstraints = NO;
    [w.stop setTitle:CLDL(@"Остановить") forState:UIControlStateNormal];
    w.stop.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [w.stop setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    w.stop.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    w.stop.layer.cornerRadius = 26;
    [w.stop addTarget:CLDRepostTarget.class action:@selector(stopTapped) forControlEvents:UIControlEventTouchUpInside];
    [vc.view addSubview:w.stop];
    UILayoutGuide *g = vc.view.safeAreaLayoutGuide;
    NSMutableArray *cs = [NSMutableArray array];
    for (UIView *v in @[title, w.count, sub, w.status, warn]) {
        [cs addObject:[v.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:28]];
        [cs addObject:[v.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-28]];
    }
    [cs addObjectsFromArray:@[
        [w.count.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor constant:-40],
        [title.bottomAnchor constraintEqualToAnchor:w.count.topAnchor constant:-18],
        [sub.topAnchor constraintEqualToAnchor:w.count.bottomAnchor constant:2],
        [w.status.topAnchor constraintEqualToAnchor:sub.bottomAnchor constant:18],
        [warn.bottomAnchor constraintEqualToAnchor:w.stop.topAnchor constant:-18],
        [w.stop.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-20],
        [w.stop.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:24],
        [w.stop.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-24],
        [w.stop.heightAnchor constraintEqualToConstant:52],
    ]];
    [NSLayoutConstraint activateConstraints:cs];
    w.hidden = NO;
    gRepostWin = w;
    static BOOL observing;
    if (!observing) {
        observing = YES;
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { if (gDeleting) { gPaused = YES; CLDRepostUI(CLDL(@"Пауза — вернись в TikTok")); } }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { if (gPaused) { gPaused = NO; CLDRepostUI(CLDL(@"Продолжаю…")); } }];
    }
}

void CLDDeleteAllReposts(UIViewController *host) {
    if (gDeleting) { gCancel = YES; return; }   // a second tap while it runs = stop
    [CLDSheet showConfirmFrom:host title:CLDL(@"Удалить все репосты?")
                      message:CLDL(@"Мод удалит все твои репосты на сервере TikTok, пачками. Вернуть их нельзя.")
                 confirmTitle:CLDL(@"Удалить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gDeleting) return;
            gRepostGen++;
            gDeleting = YES;
            gCancel = NO;
            gPaused = NO;
            gRepostOK = gRepostFail = gInFlight = 0;
            gRefusedInRow = gSkipped = 0;
            CLDShowRepostWindow();
            if (!gRepostWin) { gDeleting = NO; return; }
            if (CLDRepostManager()) { CLDRepostRun([NSMutableSet set], 0, NO); return; }
            // No list manager in this TikTok: the visible «Репосты» tab, if it is open.
            UIViewController *top = [CLDDownloader topViewController];
            UICollectionView *cv = CLDFindRepostList(top.view.window ?: top.view, 30);
            if (!cv) { CLDRepostFinish(CLDL(@"Не нашёл список репостов. Открой свой профиль, вкладку «Репосты», и запусти удаление оттуда.")); return; }
            CLDDeleteStep(cv, [NSMutableSet set], 0);
        });
    }];
}

// TikTok's own «Видео офлайн» screen (owner 0.47: «нету выбора в менюшке»; 0.54: сделать по
// дизайну как в оригинале — прокрути ниже вариантов TikTok, там карточка MeowTok, и убрать это из
// меню мода). We add a native-looking section as the table's footer, so it scrolls in right
// under TikTok's own rows.
#import "CLDTheme.h"

static NSString *CLDOfflineRowText(long long c) {
    if (!c) return CLDL(@"Как в TikTok");
    double mb = c * 10.0 / 3.0;
    NSString *size = mb >= 1000 ? [NSString stringWithFormat:CLDL(@"%.1f ГБ"), mb / 1000.0]
                                : [NSString stringWithFormat:CLDL(@"%.0f МБ"), mb];
    return [NSString stringWithFormat:CLDL(@"%lld видео · ~%@"), c, size];
}

@interface CLDOfflineFooter : UIView
@property (nonatomic) CGFloat w;
@end
@implementation CLDOfflineFooter {
    NSArray<NSNumber *> *_counts;
}
- (instancetype)initWithWidth:(CGFloat)w {
    if ((self = [super initWithFrame:CGRectMake(0, 0, w, 10)])) {
        _counts = @[@0, @1000, @2500, @5000, @100000];
        _w = w;
        [self build];
    }
    return self;
}
- (void)setWidth:(CGFloat)w { if (fabs(w - _w) < 0.5) return; _w = w; [self build]; }
- (void)build {
    for (UIView *v in self.subviews) [v removeFromSuperview];
    CGFloat w = _w, y = 22;
    UILabel *head = [UILabel new];
    head.text = CLDL(@"MEOWTOK · БОЛЬШЕ ВИДЕО ОФЛАЙН");
    head.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    head.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.9];
    head.frame = CGRectMake(20, y, w - 40, 16);
    [self addSubview:head];
    y += 24;
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    card.layer.cornerRadius = 14;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    long long cur = CLDOfflineCount();
    CGFloat rh = 52, cw = w - 32;
    for (NSUInteger i = 0; i < _counts.count; i++) {
        long long c = _counts[i].longLongValue;
        UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
        row.frame = CGRectMake(0, rh * i, cw, rh);
        row.tag = (NSInteger)i;
        [row addTarget:self action:@selector(tapRow:) forControlEvents:UIControlEventTouchUpInside];
        UILabel *t = [UILabel new];
        t.text = CLDOfflineRowText(c);
        t.font = [UIFont systemFontOfSize:16];
        t.textColor = UIColor.labelColor;
        t.frame = CGRectMake(16, 0, cw - 60, rh);
        [row addSubview:t];
        UIImageView *chk = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"]];
        chk.tintColor = CLDTheme.shared.accentBright;
        chk.contentMode = UIViewContentModeScaleAspectFit;
        chk.frame = CGRectMake(cw - 42, rh / 2 - 11, 22, 22);
        chk.hidden = (c != cur);
        [row addSubview:chk];
        if (i) {
            UIView *sep = [UIView new];
            sep.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
            sep.frame = CGRectMake(16, rh * i, cw - 16, 0.5);
            [card addSubview:sep];
        }
        [card addSubview:row];
    }
    card.frame = CGRectMake(16, y, cw, rh * _counts.count);
    [self addSubview:card];
    y += rh * _counts.count + 10;
    UILabel *note = [UILabel new];
    note.text = CLDL(@"Сколько видео реально скачается — решает TikTok и сеть.");
    note.font = [UIFont systemFontOfSize:12];
    note.textColor = UIColor.tertiaryLabelColor;
    note.numberOfLines = 0;
    note.frame = CGRectMake(20, y, w - 40, [note sizeThatFits:CGSizeMake(w - 40, 80)].height);
    [self addSubview:note];
    y += note.frame.size.height + 22;
    // Keep the position the table gave the footer (0.58, owner's photo: after a tap the card
    // jumped to the top of the list, over TikTok's own rows — build reset the origin to 0,0).
    CGRect fr = self.frame;
    BOOL grew = fabs(fr.size.height - y) > 0.5;
    fr.size = CGSizeMake(w, y);
    self.frame = fr;
    if (grew) {
        UIView *t = self.superview;
        while (t && ![t isKindOfClass:UITableView.class]) t = t.superview;
        if ([t isKindOfClass:UITableView.class] && ((UITableView *)t).tableFooterView == self) ((UITableView *)t).tableFooterView = self;
    }
}
- (void)tapRow:(UIButton *)b {
    CLDOfflineApply(_counts[(NSUInteger)b.tag].longLongValue);
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self build];   // refresh the checkmarks in place (same height)
}
@end

static const void *kOfflineFooterKey = &kOfflineFooterKey;

%hook AWEOfflineVideoSettingViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try {
        UITableView *tv = CLDKV(self, @"tableView");
        if (![tv isKindOfClass:UITableView.class]) return;
        CGFloat w = tv.bounds.size.width;
        if (w < 1) return;
        CLDOfflineFooter *f = objc_getAssociatedObject(self, kOfflineFooterKey);
        if (!f) {
            f = [[CLDOfflineFooter alloc] initWithWidth:w];
            objc_setAssociatedObject(self, kOfflineFooterKey, f, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            tv.tableFooterView = f;
        } else if (fabs(f.w - w) > 0.5) {
            [f setWidth:w];
            tv.tableFooterView = f;   // re-assign so the table re-measures its height
        } else if (tv.tableFooterView != f) {
            tv.tableFooterView = f;
        }
        // 0.57 (owner: «чтобы выбрать вариант, нужно пролистать вниз, а оно не листается»):
        // TikTok's table here fits its own few rows and does not scroll, so our card below them
        // was out of reach. Scrolling on, a bottom inset that clears the tab bar capsule, and the
        // table reaching the screen's bottom if TikTok made it only as tall as its rows.
        UIView *root = ((UIViewController *)self).view;
        if (!tv.scrollEnabled) tv.scrollEnabled = YES;
        tv.alwaysBounceVertical = YES;
        CGFloat bottom = root.safeAreaInsets.bottom + 96;
        if (tv.contentInset.bottom < bottom) {
            UIEdgeInsets in = tv.contentInset;
            in.bottom = bottom;
            tv.contentInset = in;
        }
        for (UIView *up = tv.superview; up && up != root; up = up.superview)
            if ([up isKindOfClass:UIScrollView.class] && !((UIScrollView *)up).scrollEnabled) ((UIScrollView *)up).scrollEnabled = YES;
    } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
