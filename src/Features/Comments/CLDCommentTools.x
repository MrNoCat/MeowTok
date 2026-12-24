// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Comment tools: «Перевести все», copy without the "@author: " prefix, saving a
// comment's picture.
//
// Translate all — TikTok already ships batch comment translation
// (AWECommentsTranslationController, target = the app language from TikTok's own
// settings); only its button is behind an experiment. A button is added to the comment
// panel header (TTKCommentHeaderIconStackView, next to ✕). While it is on, every
// comment row that appears (scrolling loads more) is queued and sent to TikTok's
// translator in small batches; tapping again shows the originals.
//
// Copy without @ (comments.copyNoAt): when TikTok copies a comment, a leading "@name" /
// "Author:" is trimmed off before it reaches the pasteboard (see the section below).
// Mentions inside the text are left alone.
//
// Comment pictures: long-press a photo in a comment → «Сохранить фото» saves the
// original image (the CDN source the picture view loaded, at full size).
//
// VERIFY ON DEVICE: the private translator selector types are checked at run time
// (@ B B @); on a mismatch the button says so instead of calling it.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import "CLDSafeKV.h"
#import "CLDLoc.h"
#import <Photos/Photos.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDTheme.h"

static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

static void CLDToast(NSString *text) {
    UIWindow *win = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class])
            for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) win = w;
    if (!win) return;
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    l.textColor = UIColor.whiteColor;
    l.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.88];
    l.textAlignment = NSTextAlignmentCenter;
    l.layer.cornerRadius = 18;
    l.clipsToBounds = YES;
    CGSize sz = [l sizeThatFits:CGSizeMake(win.bounds.size.width - 64, 36)];
    l.frame = CGRectMake((win.bounds.size.width - sz.width - 32) / 2.0, win.safeAreaInsets.top + 12, sz.width + 32, 36);
    l.alpha = 0;
    l.transform = CGAffineTransformMakeTranslation(0, -12);
    [win addSubview:l];
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.4 options:0 animations:^{
        l.alpha = 1; l.transform = CGAffineTransformIdentity;
    } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.25 delay:1.6 options:0 animations:^{ l.alpha = 0; } completion:^(__unused BOOL f2) { [l removeFromSuperview]; }];
    }];
}

#pragma mark - Translate all

static __weak id gTranslator;              // the comment panel's AWECommentsTranslationController
static BOOL gTranslateAll = NO;
static NSMutableSet<NSString *> *gSent;    // comment ids already sent this panel session
static NSMutableArray *gQueue;
static BOOL gFlushScheduled;

static BOOL CLDTranslatorUsable(id t, SEL sel) {
    if (![t respondsToSelector:sel]) return NO;
    NSMethodSignature *sig = [t methodSignatureForSelector:sel];
    if (sig.numberOfArguments != 6) return NO;
    const char *a = [sig getArgumentTypeAtIndex:2], *b = [sig getArgumentTypeAtIndex:3],
               *c = [sig getArgumentTypeAtIndex:4], *d = [sig getArgumentTypeAtIndex:5];
    return a[0] == '@' && (b[0] == 'B' || b[0] == 'c') && (c[0] == 'B' || c[0] == 'c') && d[0] == '@';
}

static void CLDFlushTranslate(void) {
    gFlushScheduled = NO;
    id t = gTranslator;
    SEL sel = NSSelectorFromString(@"_translateComments:skipRefresh:forceTranslate:extraParams:");
    if (!gTranslateAll || !gQueue.count || !CLDTranslatorUsable(t, sel)) { [gQueue removeAllObjects]; return; }
    NSArray *batch = [gQueue copy];
    [gQueue removeAllObjects];
    @try {
        ((void (*)(id, SEL, id, BOOL, BOOL, id))objc_msgSend)(t, sel, batch, NO, YES, nil);
        CLDLog(@"translate-all: sent %lu comments", (unsigned long)batch.count);
    } @catch (NSException *e) { CLDLog(@"translate-all failed: %@", e.reason); }
}

static void CLDQueueComment(id comment) {
    if (!gTranslateAll || !comment) return;
    NSString *cid = [CLDKV(comment, @"commentID") description] ?: [CLDKV(comment, @"cid") description];
    if (!cid.length || [gSent containsObject:cid]) return;
    if (!gSent) gSent = [NSMutableSet set];
    if (!gQueue) gQueue = [NSMutableArray array];
    [gSent addObject:cid];
    [gQueue addObject:comment];
    if (gFlushScheduled) return;
    gFlushScheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDFlushTranslate(); });
}

// Comment rows of both kinds: the Swift TTKCommentItemView (`comment`) and the older
// AWECommentPanelCell (`commentModel`) — the owner's panel (UI dump 0.13) is all of the
// latter, so «Перевести все» found nothing to send.
static id CLDCommentOfRow(UIView *v) {
    static Class itemCls, cellCls;
    if (!itemCls) itemCls = NSClassFromString(@"_TtC17TikTokCommentImpl18TTKCommentItemView");
    if (!cellCls) cellCls = NSClassFromString(@"AWECommentPanelBaseCell");   // comments and replies
    if (itemCls && [v isKindOfClass:itemCls]) return CLDKV(v, @"comment") ?: NSNull.null;
    if (cellCls && [v isKindOfClass:cellCls]) return CLDKV(v, @"commentModel") ?: NSNull.null;
    return nil;
}

static void CLDCollectComments(UIView *v, int depth) {
    id c = CLDCommentOfRow(v);
    if (c) { if (c != NSNull.null) CLDQueueComment(c); return; }
    if (depth <= 0) return;
    for (UIView *s in v.subviews) CLDCollectComments(s, depth - 1);
}

// The panel's translator when its init was not seen (built through another initializer):
// the rows and the list's delegate keep it as `translationController`.
static id CLDFindTranslator(UIView *root, int depth) {
    if (CLDCommentOfRow(root)) {
        id t = CLDKV(root, @"translationController");
        if (!t && [root isKindOfClass:UITableViewCell.class]) {
            UIView *table = root.superview;
            while (table && ![table isKindOfClass:UITableView.class]) table = table.superview;
            t = CLDKV(((UITableView *)table).delegate, @"translationController");
        }
        return t;
    }
    if (depth <= 0) return nil;
    for (UIView *s in root.subviews) { id t = CLDFindTranslator(s, depth - 1); if (t) return t; }
    return nil;
}

%hook AWECommentsTranslationController
- (id)initWithCommentPanelStyle:(NSInteger)style referString:(id)refer awemeModel:(id)aweme {
    id r = %orig;
    gTranslator = r;
    gTranslateAll = NO;
    [gSent removeAllObjects];
    return r;
}
- (id)initWithCommentPanelStyle:(NSInteger)style referString:(id)refer {
    id r = %orig;
    gTranslator = r;
    gTranslateAll = NO;
    [gSent removeAllObjects];
    return r;
}
%end

// 0.90 (owner: «кнопку перевода всех комментариев чуток вправо сдвинь»): drawn 7 pt to the right of its
// slot in TikTok's header stack (a transform, so TikTok's own icons keep their places; the tap area moves too).
static CGAffineTransform CLDTranslateBase(void) { return CGAffineTransformMakeTranslation(7, 0); }

@interface CLDTranslateButton : UIButton
@end
@implementation CLDTranslateButton
// Minimal round button matching TikTok's ✕ next to it: grey circle + small glyph; on →
// accent circle, white glyph.
- (void)cldRestyle {
    BOOL on = self.selected;
    self.backgroundColor = on ? CLDTheme.shared.accentBright
                              : [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
                                    return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.12]
                                                                                             : [UIColor colorWithWhite:0 alpha:0.05]; }];
    self.tintColor = on ? UIColor.whiteColor : UIColor.labelColor;
}
- (void)cldTap {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    id t = gTranslator;
    if (!t) gTranslator = t = CLDFindTranslator(self.window, 40);
    BOOL usable = CLDTranslatorUsable(t, NSSelectorFromString(@"_translateComments:skipRefresh:forceTranslate:extraParams:"));
    CLDLog(@"translate-all: tap, translator=%@ usable=%d", t ? NSStringFromClass([t class]) : @"нет", usable);
    if (!usable) {
        CLDToast(@"Перевод недоступен в этой версии TikTok");
        return;
    }
    gTranslateAll = !gTranslateAll;
    self.selected = gTranslateAll;
    [UIView animateWithDuration:0.12 animations:^{ self.transform = CGAffineTransformScale(CLDTranslateBase(), 0.86, 0.86); }
                     completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:0
                         animations:^{ self.transform = CLDTranslateBase(); [self cldRestyle]; } completion:nil];
    }];
    if (gTranslateAll) {
        [gSent removeAllObjects];
        CLDCollectComments(self.window, 40);
        CLDToast(@"Перевожу комментарии…");
    } else {
        // TikTok's own toggle restores originals for what it translated.
        SEL show = NSSelectorFromString(@"_showOriginalContentForCommentIDs:skipRefresh:");
        if ([t respondsToSelector:show] && gSent.count)
            @try { ((void (*)(id, SEL, id, BOOL))objc_msgSend)(t, show, gSent.allObjects, NO); } @catch (__unused NSException *e) {}
        [gSent removeAllObjects];
        CLDToast(@"Показаны оригиналы");
    }
}
@end

static const void *kTranslateBtnKey = &kTranslateBtnKey;

%hook TTKCommentHeaderIconStackView
- (void)didMoveToWindow {
    %orig;
    UIStackView *st = (UIStackView *)self;
    if (!st.window || objc_getAssociatedObject(st, kTranslateBtnKey)) return;
    CLDTranslateButton *b = [CLDTranslateButton buttonWithType:UIButtonTypeCustom];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold];
    UIImage *glyph = [UIImage systemImageNamed:@"translate" withConfiguration:cfg] ?: [UIImage systemImageNamed:@"character.bubble" withConfiguration:cfg];
    glyph = [glyph imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    [b setImage:glyph forState:UIControlStateNormal];
    [b setImage:glyph forState:UIControlStateSelected];
    b.adjustsImageWhenHighlighted = NO;
    b.layer.cornerRadius = 14;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.accessibilityLabel = CLDL(@"Перевести все комментарии");
    b.selected = gTranslateAll;
    [b cldRestyle];
    [b addTarget:b action:@selector(cldTap) forControlEvents:UIControlEventTouchUpInside];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b.widthAnchor constraintEqualToConstant:28].active = YES;
    [b.heightAnchor constraintEqualToConstant:28].active = YES;
    [st insertArrangedSubview:b atIndex:0];
    b.transform = CLDTranslateBase();
    objc_setAssociatedObject(st, kTranslateBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
%end

#pragma mark - Rows: translate new ones, remember authors for copy, picture long-press

static os_unfair_lock gRecentAuthorsLock = OS_UNFAIR_LOCK_INIT;
static NSMutableArray<NSString *> *gRecentAuthors;   // display names of comment rows seen lately

static void CLDNoteAuthor(id comment) {
    id author = CLDKV(comment, @"author");
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *k in @[@"nickname", @"customID"]) {
        id n = CLDKV(author, k);
        if ([n isKindOfClass:NSString.class] && [(NSString *)n length]) [names addObject:n];
    }
    if (!names.count) return;
    os_unfair_lock_lock(&gRecentAuthorsLock);
    if (!gRecentAuthors) gRecentAuthors = [NSMutableArray array];
    for (NSString *n in names) { [gRecentAuthors removeObject:n]; [gRecentAuthors addObject:n]; }
    while (gRecentAuthors.count > 200) [gRecentAuthors removeObjectAtIndex:0];
    os_unfair_lock_unlock(&gRecentAuthorsLock);
}

static NSArray<NSString *> *CLDRecentAuthorsSnapshot(void) {
    os_unfair_lock_lock(&gRecentAuthorsLock);
    NSArray<NSString *> *snap = gRecentAuthors ? [gRecentAuthors copy] : @[];
    os_unfair_lock_unlock(&gRecentAuthorsLock);
    return snap;
}

@interface CLDPhotoSaver : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@end

static const void *kSaverKey = &kSaverKey;

// The older comment cell: queued while «Перевести все» is on (rows that scroll in).
@class CLDPhotoSaver;
static BOOL CLDHasPlayer(UIView *v) {
    for (CALayer *l in v.layer.sublayers) if ([l isKindOfClass:AVPlayerLayer.class]) return YES;
    return NO;
}
// Big picture views in a comment row are comment photos / stickers; a playing video sticker is
// a view with an AVPlayerLayer (0.46) — both get the save menu on a long press.
static void CLDAttachSavers(UIView *root) {
    NSMutableArray<UIView *> *level = [root.subviews mutableCopy];
    for (int d = 0; d < 7 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *s in level) {
            BOOL big = s.bounds.size.width >= 60 && s.bounds.size.height >= 60;
            if (big && ([s isKindOfClass:UIImageView.class] || CLDHasPlayer(s)) && !objc_getAssociatedObject(s, kSaverKey)) {
                UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:(id)NSClassFromString(@"CLDPhotoSaver") action:NSSelectorFromString(@"pressShared:")];
                lp.delegate = (id)[NSClassFromString(@"CLDPhotoSaver") valueForKey:@"shared"];
                s.userInteractionEnabled = YES;
                [s addGestureRecognizer:lp];
                objc_setAssociatedObject(s, kSaverKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            [next addObjectsFromArray:s.subviews];
        }
        level = next;
    }
}

// «Полные комменты» (comments.expandAll):
// 1) Force model unfold flags (both getters AND setters so direct ivar reads see YES too).
// 2) Do NOT lie in +isCommentTruncatedWhenCollapsed: (returning NO there caused TikTok 48.0.0
//    to keep the collapsed 4-line cell height while hiding «…ещё», clipping long comments).
// 3) If TikTok's Swift TTKCommentItemView still renders a collapsed «ещё» / «more» button,
//    trigger its native expand action once per comment so TikTok recalculates the full height.
static inline BOOL CLDExpandAllCommentsOn(void) {
    return [CLDSettings.shared boolForKey:@"comments.expandAll"];
}

static void CLDForceUnfoldModel(id model) {
    if (!model || !CLDExpandAllCommentsOn()) return;
    SEL s1 = NSSelectorFromString(@"setUi_hasUnFold:");
    if ([model respondsToSelector:s1]) ((void (*)(id, SEL, BOOL))objc_msgSend)(model, s1, YES);
    SEL s2 = NSSelectorFromString(@"setIsExpanded:");
    if ([model respondsToSelector:s2]) ((void (*)(id, SEL, BOOL))objc_msgSend)(model, s2, YES);
    SEL s3 = NSSelectorFromString(@"setHasExpanded:");
    if ([model respondsToSelector:s3]) ((void (*)(id, SEL, BOOL))objc_msgSend)(model, s3, YES);
}

static BOOL CLDIsExpandButtonTitle(NSString *raw) {
    if (![raw isKindOfClass:NSString.class] || !raw.length || raw.length > 18) return NO;
    NSString *s = [[raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
    while ([s hasPrefix:@"."] || [s hasPrefix:@"…"] || [s hasPrefix:@" "]) s = [s substringFromIndex:1];
    static NSSet<NSString *> *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        words = [NSSet setWithArray:@[@"ещё", @"еще", @"more", @"see more", @"развернуть", @"ще", @"больше", @"більше"]];
    });
    return [words containsObject:s];
}

static UIButton *CLDFindExpandButton(UIView *root, int depth) {
    if (!root || root.hidden || root.alpha < 0.05) return nil;
    if ([root isKindOfClass:UIButton.class]) {
        UIButton *b = (UIButton *)root;
        NSString *t = [b titleForState:UIControlStateNormal] ?: b.currentTitle ?: b.titleLabel.text;
        if (CLDIsExpandButtonTitle(t)) return b;
    }
    if (depth <= 0) return nil;
    for (UIView *sub in root.subviews) {
        UIButton *found = CLDFindExpandButton(sub, depth - 1);
        if (found) return found;
    }
    return nil;
}

static NSMutableSet<NSString *> *gAutoExpandedCIDs;
static const void *kAutoExpandedObjKey = &kAutoExpandedObjKey;
static const void *kAutoExpandPendingKey = &kAutoExpandPendingKey;

static void CLDAutoExpandRowIfNeeded(UIView *row, id comment) {
    if (!CLDExpandAllCommentsOn() || !row) return;
    CLDForceUnfoldModel(comment);

    NSString *cid = comment ? ([CLDKV(comment, @"commentID") description] ?: [CLDKV(comment, @"cid") description]) : nil;
    if (cid.length && [gAutoExpandedCIDs containsObject:cid]) return;
    if (comment && objc_getAssociatedObject(comment, kAutoExpandedObjKey)) return;

    UIButton *btn = CLDFindExpandButton(row, 6);
    if (!btn) return;
    if (!comment && objc_getAssociatedObject(btn, kAutoExpandedObjKey)) return;
    if (objc_getAssociatedObject(btn, kAutoExpandPendingKey)) return;
    objc_setAssociatedObject(btn, kAutoExpandPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    __weak UIButton *wbtn = btn;
    __weak UIView *wrow = row;
    __weak id wComment = comment;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIButton *sb = wbtn;
        UIView *sr = wrow;
        id sc = wComment;
        if (sb) objc_setAssociatedObject(sb, kAutoExpandPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!sb || !sr || !sb.window || sb.hidden || sb.alpha < 0.05 || ![sb isDescendantOfView:sr]) return;
        // Re-read the row's current comment to verify the cell wasn't recycled before tapping.
        id liveComment = CLDCommentOfRow(sr);
        if (liveComment == NSNull.null) liveComment = nil;
        if (sc && liveComment && liveComment != sc) {
            NSString *liveCID = [CLDKV(liveComment, @"commentID") description] ?: [CLDKV(liveComment, @"cid") description];
            if (!cid.length || ![liveCID isEqualToString:cid]) return;
        }
        if (cid.length && [gAutoExpandedCIDs containsObject:cid]) return;
        if (sc && objc_getAssociatedObject(sc, kAutoExpandedObjKey)) return;
        if (!gAutoExpandedCIDs) gAutoExpandedCIDs = [NSMutableSet set];
        if (gAutoExpandedCIDs.count > 500) [gAutoExpandedCIDs removeAllObjects];
        if (cid.length) [gAutoExpandedCIDs addObject:cid];
        if (sc) objc_setAssociatedObject(sc, kAutoExpandedObjKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        else objc_setAssociatedObject(sb, kAutoExpandedObjKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { [sb sendActionsForControlEvents:UIControlEventTouchUpInside]; } @catch (__unused NSException *e) {}
    });
}

// Base class (0.42): replies are AWECommentPanelSubCell, a sibling of AWECommentPanelCell —
// the owner's «Перевести все» left every reply untranslated.
%hook AWECommentPanelBaseCell
- (void)layoutSubviews {
    %orig;
    @try {
        id cm = CLDKV(self, @"commentModel");
        CLDNoteAuthor(cm);
        if (gTranslateAll) CLDQueueComment(cm);
        CLDAutoExpandRowIfNeeded((UIView *)self, cm);
    } @catch (__unused NSException *e) {}
    @try { CLDAttachSavers(((UITableViewCell *)self).contentView); } @catch (__unused NSException *e) {}
}
+ (BOOL)isCommentTruncatedWhenCollapsed:(double)width commentModel:(id)model attributedContent:(id)content {
    if (CLDExpandAllCommentsOn()) CLDForceUnfoldModel(model);
    return %orig;
}
%end

%hook AWECommentModel
- (BOOL)ui_hasUnFold {
    if (CLDExpandAllCommentsOn()) return YES;
    return %orig;
}
- (void)setUi_hasUnFold:(BOOL)unfold {
    if (CLDExpandAllCommentsOn()) { %orig(YES); return; }
    %orig;
}
- (BOOL)isExpanded {
    if (CLDExpandAllCommentsOn()) return YES;
    return %orig;
}
- (void)setIsExpanded:(BOOL)expanded {
    if (CLDExpandAllCommentsOn()) { %orig(YES); return; }
    %orig;
}
%end

%hook _TtC17TikTokCommentImpl18TTKCommentItemView
- (void)layoutSubviews {
    %orig;
    @try {
        id comment = CLDKV(self, @"comment");
        CLDNoteAuthor(comment);
        CLDQueueComment(comment);
        CLDAutoExpandRowIfNeeded((UIView *)self, comment);
        CLDAttachSavers((UIView *)self);
    } @catch (__unused NSException *e) {}
}
%end

@implementation CLDPhotoSaver
+ (instancetype)shared { static CLDPhotoSaver *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [CLDPhotoSaver new]; }); return s; }

// Ours wins over the row's own long-press menu while the finger is on a picture.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return [other isKindOfClass:UILongPressGestureRecognizer.class];
}

// A video sticker plays in an AVPlayerLayer inside the row (0.46, owner: video stickers still
// came out as photos — their model gives only a still): its player's own file / URL.
static NSURL *CLDPlayerURLIn(CALayer *l, int depth) {
    if ([l isKindOfClass:AVPlayerLayer.class]) {
        AVAsset *a = ((AVPlayerLayer *)l).player.currentItem.asset;
        if ([a isKindOfClass:AVURLAsset.class]) return ((AVURLAsset *)a).URL;
    }
    if (depth <= 0) return nil;
    for (CALayer *s in l.sublayers) { NSURL *u = CLDPlayerURLIn(s, depth - 1); if (u) return u; }
    return nil;
}

// The animated file of the row's sticker (video stickers, GIF / WebP stickers), if any.
static NSURL *CLDStickerURLNear(UIView *v) {
    for (UIView *up = v; up; up = up.superview) {
        if (!CLDCommentOfRow(up)) continue;
        NSURL *u = CLDPlayerURLIn(up.layer, 12);
        if (u && ([u.scheme hasPrefix:@"http"] || u.isFileURL)) return u;
        break;
    }
    id comment = nil;
    for (UIView *up = v; up && !comment; up = up.superview) {
        id c = CLDCommentOfRow(up);
        if (c && c != NSNull.null) comment = c;
    }
    id data = CLDKV(comment, @"stickerData");
    // 0.83: only the ANIMATED file — the still (staticUrl) made «save as video» a photo.
    for (NSString *which in @[@"animatedUrl"]) {
        id st = CLDKV(data, which);
        for (NSString *res in @[@"highResolutionURL", @"midResolutionURL", @"lowResolutionURL"]) {
            id list = CLDKV(CLDKV(st, res), @"originURLList");
            id first = [list isKindOfClass:NSArray.class] ? [(NSArray *)list firstObject] : nil;
            if ([first isKindOfClass:NSString.class] && [first length]) return [NSURL URLWithString:first];
        }
    }
    // 2.1.1 (owner: «анимированные стикеры в комментариях скачиваются как фото»): GIF stickers (search / GIPHY) are not
    // stickerData — they come as the comment's picture (imageList → AWECommentImageData.originUrl), and the menu only
    // offered «Сохранить фото». An animated-looking file there is offered as video / GIF too (the saver sniffs it).
    id images = CLDKV(comment, @"imageList");
    if ([images isKindOfClass:NSArray.class]) {
        for (id img in (NSArray *)images) {
            for (NSString *k in @[@"originUrl", @"cropUrl"]) {
                id m = CLDKV(img, k);
                NSMutableArray *urls = [NSMutableArray array];
                for (NSString *lk in @[@"originURLList", @"URLList"]) { id l = CLDKV(m, lk); if ([l isKindOfClass:NSArray.class]) [urls addObjectsFromArray:l]; }
                for (id u in urls) {
                    if (![u isKindOfClass:NSString.class]) continue;
                    NSString *low = [(NSString *)u lowercaseString];
                    if ([low containsString:@"gif"] || [low containsString:@"webp"] || [low containsString:@"anim"] || [low containsString:@".mp4"])
                        return [NSURL URLWithString:u];
                }
            }
        }
    }
    return nil;
}

extern void CLDStickerSave(NSURL *url, BOOL asVideo, void (^done)(BOOL ok));
extern void CLDStickerSaveFrames(NSArray<UIImage *> *frames, NSArray<NSNumber *> *delays, BOOL asVideo, void (^done)(BOOL ok));

// The frames an animated-image view near the pressed one is playing (TikTok's BDImageView with an
// animated BDImage, or a UIImageView with an animated image), with per-frame delays.
NSArray<UIImage *> *CLDFramesOfImage(id img, NSArray<NSNumber *> **delays);
static NSArray<UIImage *> *CLDFramesOf(UIView *v, NSArray<NSNumber *> **delays) {
    // TikTok's BDImageView (animateImage / image), YYAnimatedImageView / SDAnimatedImageView (image),
    // a plain UIImageView with an animated image.
    for (NSString *k in @[@"animateImage", @"animatedImage", @"image"]) {
        id img = CLDSafeKV(v, k);
        NSArray *f = CLDFramesOfImage(img, delays);
        if (f.count > 1) return f;
    }
    return nil;
}

static NSArray<UIImage *> *CLDFramesNear(UIView *v, NSArray<NSNumber *> **delays) {
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:v];
    for (int d = 0; d < 4 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *x in level) {
            NSArray *f = CLDFramesOf(x, delays);
            if (f) return f;
            [next addObjectsFromArray:x.subviews];
        }
        level = next;
    }
    return nil;
}

+ (void)pressShared:(UILongPressGestureRecognizer *)g { [CLDPhotoSaver.shared press:g]; }

- (void)press:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIImageView *iv = (UIImageView *)g.view;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    // A sticker (owner 0.42: a video sticker came out as a still photo): video or GIF.
    NSArray<NSNumber *> *frameDelays = nil;
    NSArray<UIImage *> *frames = CLDFramesNear(iv, &frameDelays);
    if (!frames) {   // the row's sticker view may sit beside the pressed picture
        UIView *row = iv.superview.superview ?: iv.superview;
        if (row) frames = CLDFramesNear(row, &frameDelays);
    }
    NSURL *sticker = CLDStickerURLNear(iv);
    CLDLog(@"sticker press: %lu frames on screen, file %@", (unsigned long)frames.count, sticker.lastPathComponent ?: @"-");
    // 0.83: what the view animates first (TikTok's own decoder already read it), the file second.
    if (frames.count > 1 && !(sticker && [CLDPlayerURLIn(iv.layer, 12) isEqual:sticker])) {
        for (NSNumber *video in @[@YES, @NO]) {
            [ac addAction:[UIAlertAction actionWithTitle:video.boolValue ? CLDL(@"Сохранить как видео") : CLDL(@"Сохранить как GIF")
                                                   style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                CLDToast(@"Сохраняю…");
                CLDStickerSaveFrames(frames, frameDelays, video.boolValue, ^(BOOL ok) {
                    CLDToast(ok ? (video.boolValue ? CLDL(@"Видео сохранено") : CLDL(@"GIF сохранён")) : CLDL(@"Не удалось сохранить"));
                });
            }]];
        }
        sticker = nil;   // offered once
    }
    if (sticker) {
        for (NSNumber *video in @[@YES, @NO]) {
            [ac addAction:[UIAlertAction actionWithTitle:video.boolValue ? CLDL(@"Сохранить как видео") : CLDL(@"Сохранить как GIF")
                                                   style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                CLDToast(@"Сохраняю…");
                CLDStickerSave(sticker, video.boolValue, ^(BOOL ok) {
                    CLDToast(ok ? (video.boolValue ? CLDL(@"Видео сохранено") : CLDL(@"GIF сохранён")) : CLDL(@"Не удалось сохранить"));
                });
            }]];
        }
    }
    if ([iv isKindOfClass:UIImageView.class]) {
        [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Сохранить фото") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [self saveFrom:iv];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.sourceView = iv;
    UIViewController *top = iv.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:ac animated:YES completion:nil];
}

- (void)saveImage:(UIImage *)img {
    if (!img) {
        dispatch_async(dispatch_get_main_queue(), ^{ CLDToast(@"Не удалось получить фото"); });
        return;
    }
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
        if (st != PHAuthorizationStatusAuthorized && st != PHAuthorizationStatusLimited) {
            dispatch_async(dispatch_get_main_queue(), ^{ CLDToast(@"Нет доступа к Фото"); });
            return;
        }
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{ [PHAssetChangeRequest creationRequestForAssetFromImage:img]; }
                                        completionHandler:^(BOOL ok, __unused NSError *e) {
            dispatch_async(dispatch_get_main_queue(), ^{ CLDToast(ok ? CLDL(@"Фото сохранено") : CLDL(@"Не удалось сохранить")); });
        }];
    }];
}

// The source the picture view loaded (BDWebImage), downloaded again at full size;
// the on-screen bitmap is the fallback.
- (void)saveFrom:(UIImageView *)iv {
    NSURL *url = CLDImageURLOf(iv);   // 2.1.38
    UIImage *shown = iv.image;
    if ([url isKindOfClass:NSURL.class] && [url.scheme.lowercaseString isEqualToString:@"http"]) {
        NSURLComponents *c = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
        c.scheme = @"https";
        url = c.URL;
    }
    if (!CLDIsSafeHTTPSURL(url)) { [self saveImage:shown]; return; }
    NSURLRequest *req = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:20.0];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        UIImage *img = (!e && code >= 200 && code < 300 && data.length && data.length <= 25U * 1024 * 1024) ? [UIImage imageWithData:data] : nil;
        [self saveImage:img ?: shown];
    }] resume];
}
@end

#pragma mark - Copy without "@author: "

// TikTok copies a comment through +[TTKCommentCopyOperation copyContent:(tokenText:)identifier:]
// (with a rich "token" copy for mentions, so it never reaches -setString:). The content is
// trimmed there, before anything is written: a leading "@handle" (+ ":" / spaces), or a
// leading "Name:" when Name is the author of a comment row on screen. Mentions later in
// the text stay.
static NSCharacterSet *CLDSepSet(void) {
    static NSCharacterSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ set = [NSCharacterSet characterSetWithCharactersInString:@" :：\n ​,"]; });
    return set;
}

static __thread int tCopyDepth = 0;            // current thread: inside TikTok's comment copy
static __thread BOOL tCopyAlreadyStripped = NO;

static NSString *CLDStripAuthorPrefix(NSString *s) {
    if (![s isKindOfClass:NSString.class] || !s.length || ![CLDSettings.shared boolForKey:@"comments.copyNoAt"]) return s;
    NSUInteger i = 0;
    while (i < s.length && [NSCharacterSet.whitespaceAndNewlineCharacterSet characterIsMember:[s characterAtIndex:i]]) i++;
    BOOL at = i < s.length && ([s characterAtIndex:i] == '@' || [s characterAtIndex:i] == 0xFF20);
    NSString *body = [s substringFromIndex:i + (at ? 1 : 0)];
    NSArray<NSString *> *authors = CLDRecentAuthorsSnapshot();
    // "@Лобанов лобовой: text" — a display name may hold spaces, so after "@" the first ": "
    // on the first line ends the name ONLY if it is a known author, a single handle (no spaces),
    // or we are inside TikTok's own comment-copy op (avoids stripping "@friend check this: cool").
    if (at) {
        NSRange line = [body rangeOfString:@"\n"];
        NSUInteger lim = MIN(line.location == NSNotFound ? body.length : line.location, (NSUInteger)64);
        for (NSUInteger k = 1; k < lim; k++) {
            unichar c = [body characterAtIndex:k];
            if (c != ':' && c != 0xFF1A) continue;
            NSString *cand = [body substringToIndex:k];
            BOOL okCand = [authors containsObject:cand]
                       || ([cand rangeOfCharacterFromSet:NSCharacterSet.whitespaceCharacterSet].location == NSNotFound)
                       || (tCopyDepth > 0 && [cand componentsSeparatedByString:@" "].count <= 3);
            if (okCand) {
                NSUInteger j = k + 1;
                while (j < body.length && [CLDSepSet() characterIsMember:[body characterAtIndex:j]]) j++;
                if (j < body.length && j > k + 1) return [body substringFromIndex:j];
            }
            break;
        }
    }
    NSUInteger cut = NSNotFound;
    for (NSString *n in authors)   // longest author name the text starts with
        if ([body hasPrefix:n] && (cut == NSNotFound || n.length > cut)) cut = n.length;
    BOOL known = cut != NSNotFound;
    if (!known && at) {
        NSRange sep = [body rangeOfCharacterFromSet:CLDSepSet()];
        if (sep.location != NSNotFound && sep.location > 0 && sep.location <= 40) cut = sep.location;
    }
    if (cut == NSNotFound || cut >= body.length) return s;
    if (![CLDSepSet() characterIsMember:[body characterAtIndex:cut]]) return s;   // a longer word, not the name
    NSUInteger j = cut;
    BOOL colon = NO;
    while (j < body.length && [CLDSepSet() characterIsMember:[body characterAtIndex:j]]) {
        unichar c = [body characterAtIndex:j++];
        if (c == ':' || c == 0xFF1A) colon = YES;
    }
    if (j >= body.length) return s;                // nothing but the name: keep it
    // Only strip unknown @prefix when it has an explicit colon (never strip a real @mention at start of comment!)
    if (!known && !colon) return s;
    if (!at && !(known && colon)) return s;       // "Name text…" may just be a sentence
    return [body substringFromIndex:j];
}

static id CLDStripAny(id v) {
    if ([v isKindOfClass:NSString.class]) return CLDStripAuthorPrefix(v);
    if (![v isKindOfClass:NSAttributedString.class]) return v;
    NSAttributedString *a = v;
    NSString *t = CLDStripAuthorPrefix(a.string);
    if (t == a.string || t.length > a.length) return v;
    return [a attributedSubstringFromRange:NSMakeRange(a.length - t.length, t.length)];
}

// Outside the copy operation (another copy path): "@Name: text" where Name is the author of a
// comment row seen lately.
static BOOL CLDLooksLikeCommentCopy(NSString *s) {
    if (![s isKindOfClass:NSString.class] || s.length < 4 || [s characterAtIndex:0] != '@') return NO;
    NSRange c = [s rangeOfString:@": "];
    if (c.location == NSNotFound || c.location < 2 || c.location > 64) return NO;
    return [CLDRecentAuthorsSnapshot() containsObject:[s substringWithRange:NSMakeRange(1, c.location - 1)]];
}

static void CLDCopyNote(NSString *how, id in, id out) {
    static int n;
    if (n++ >= 4) return;
    NSUInteger a = [in respondsToSelector:@selector(length)] ? [in length] : 0, b = [out respondsToSelector:@selector(length)] ? [out length] : 0;
    CLDLog(@"copy-no-at: %@ %lu → %lu chars", how, (unsigned long)a, (unsigned long)b);
}

%hook UIPasteboard
- (void)setString:(NSString *)string {
    NSString *use = string;
    @try {
        if (!tCopyAlreadyStripped && (tCopyDepth > 0 || (NSThread.isMainThread && CLDLooksLikeCommentCopy(string)))) {
            use = CLDStripAuthorPrefix(string);
            CLDCopyNote(tCopyDepth > 0 ? @"pasteboard (op)" : @"pasteboard", string, use);
        }
    } @catch (__unused NSException *e) {}
    %orig(use);
}
- (void)setItems:(NSArray *)items {
    NSArray *use = items;
    if (!tCopyAlreadyStripped && tCopyDepth > 0 && [items isKindOfClass:NSArray.class]) {
        NSMutableArray *out = [NSMutableArray array];
        for (id item in items) {
            if (![item isKindOfClass:NSDictionary.class]) { [out addObject:item]; continue; }
            NSMutableDictionary *d = [item mutableCopy];
            for (id k in [item allKeys]) d[k] = CLDStripAny(d[k]);
            [out addObject:d];
        }
        use = out;
    }
    %orig(use);
}
%end

static IMP gCopy2, gCopy3;

static void CLDInstallCopyHooks(void) {
    Class meta = object_getClass(NSClassFromString(@"TTKCommentCopyOperation"));
    if (!meta) { CLDLog(@"copy-no-at: TTKCommentCopyOperation not found"); return; }
    Method m2 = class_getInstanceMethod(meta, NSSelectorFromString(@"copyContent:identifier:"));
    Method m3 = class_getInstanceMethod(meta, NSSelectorFromString(@"copyContent:tokenText:identifier:"));
    // Only plain object arguments and a void return are forwarded (checked from the encodings).
    BOOL (^ok)(Method, unsigned) = ^BOOL(Method m, unsigned nargs) {
        if (!m || method_getNumberOfArguments(m) != nargs) return NO;
        char t[16] = {0};
        method_getReturnType(m, t, sizeof t);
        if (t[0] != 'v') return NO;
        for (unsigned i = 2; i < nargs; i++) { method_getArgumentType(m, i, t, sizeof t); if (t[0] != '@') return NO; }
        return YES;
    };
    if (ok(m2, 4)) {
        gCopy2 = method_setImplementation(m2, imp_implementationWithBlock(^(id cls, id content, id ident) {
            BOOL prevStripped = tCopyAlreadyStripped;
            tCopyDepth++;
            id stripped = prevStripped ? content : CLDStripAny(content);
            tCopyAlreadyStripped = prevStripped || (stripped != content);
            @try {
                CLDCopyNote(@"op", content, stripped);
                ((void (*)(id, SEL, id, id))gCopy2)(cls, NSSelectorFromString(@"copyContent:identifier:"), stripped, ident);
            } @finally { tCopyDepth--; tCopyAlreadyStripped = prevStripped; }
        }));
    }
    if (ok(m3, 5)) {
        gCopy3 = method_setImplementation(m3, imp_implementationWithBlock(^(id cls, id content, id token, id ident) {
            BOOL prevStripped = tCopyAlreadyStripped;
            tCopyDepth++;
            id c = prevStripped ? content : CLDStripAny(content);
            id tk = (prevStripped || c == content) ? token : CLDStripAny(token);
            CLDCopyNote(@"op+token", content, c);
            tCopyAlreadyStripped = prevStripped || (c != content);
            @try {
                ((void (*)(id, SEL, id, id, id))gCopy3)(cls, NSSelectorFromString(@"copyContent:tokenText:identifier:"), c, tk, ident);
            } @finally { tCopyDepth--; tCopyAlreadyStripped = prevStripped; }
        }));
    }
    CLDLog(@"copy-no-at: hooks %d/%d", gCopy2 != NULL, gCopy3 != NULL);
}

#pragma mark - Experiment getters (TikTok's own features, A/B gated)

// Some TikTok features sit behind experiment getters read through +[TTKABTest …] and each
// Swift module's *GeneratedABTestKeys object. Forcing one answers "on": YES for BOOL
// getters, 1 for integer variants; other return types are left alone (type encoding).
//
// Comment reposts are NOT forced any more (0.14): their «Репост» cell is gated by Swift
// globals (ABTestRegister / Libra, CommentLongPressPanelShareExtension 0x446e8b4) that
// Swift reads past objc_msgSend, so the ObjC getters never reached it (device log 0.13:
// tt_comment_repost=0 after forcing) — while the forced repost-interaction getters of
// TikTokRepostImpl are the prime suspect for the «Репосты» sheet crash (owner's video, 0.13).
static void CLDForceABOn(Class cls, NSString *sel) {
    Method m = cls ? class_getInstanceMethod(cls, NSSelectorFromString(sel)) : NULL;
    if (!m || method_getNumberOfArguments(m) != 2) return;   // instance getters; the TTKABTest metaclass gives class ones
    char ret[8] = {0};
    method_getReturnType(m, ret, sizeof ret);
    if (ret[0] == 'B' || ret[0] == 'c')
        method_setImplementation(m, imp_implementationWithBlock(^BOOL(__unused id s) { return YES; }));
    else if (ret[0] == 'q' || ret[0] == 'Q' || ret[0] == 'i' || ret[0] == 'l')
        method_setImplementation(m, imp_implementationWithBlock(^long(__unused id s) { return 1; }));
    else { CLDLog(@"ab force: %@ %@ returns '%s', left alone", cls, sel, ret); return; }
    CLDLog(@"ab force: %@ %@ → on", cls, sel);
}

// Every place an experiment getter is read from: +[TTKABTest …] (class side), the shared
// ABTestCodeGen and each Swift module's *GeneratedABTestKeys.
static NSArray *CLDABClasses(void) {
    NSMutableArray *classes = [NSMutableArray array];
    Class abMeta = object_getClass(NSClassFromString(@"TTKABTest"));
    if (abMeta) [classes addObject:abMeta];
    for (NSString *n in @[@"ABTestCodeGen", @"TikTokUserProfileImplGeneratedABTestKeys",
                          @"TikTokProfilePlatformImplGeneratedABTestKeys"]) {
        Class c = NSClassFromString(n);
        if (c) [classes addObject:c];
    }
    return classes;
}

// This %ctor may run before Tweak.x registers defaults: never set = on.
static BOOL CLDOnByDefault(NSString *key) {
    id v = [CLDSettings.shared objectForKey:key];
    return !v || ([v respondsToSelector:@selector(boolValue)] ? [v boolValue] : YES);
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    %init;
    CLDInstallCopyHooks();
    NSArray *classes = CLDABClasses();
    // Profile banner (TikTok's own "profile background"): -[TIKTOKProfileEditMainViewController
    // p_resolveProfileBackgroundSnapshot] returns early unless profileEnableBg (disassembled
    // 47.5.0); the allow-list and the consumption group show banners on profiles. TikTok's
    // own editor and upload then run — the banner is stored on TikTok's side, seen by all.
    if (CLDOnByDefault(@"feature.profileBanner")) {
        for (id c in classes)
            for (NSString *sl in @[@"profileEnableBg", @"profileBgInAllowList", @"profileBgEnableConsumptionGroup"]) CLDForceABOn(c, sl);
    }
}

#pragma mark - Scroll edge bands (iOS 26+)

// iOS 26+ draws a soft "scroll edge effect" at the edges of every scroll view. In the
// comment panel, the comment input and the sticker drawer it is placed where the tab bar
// would be (bottom 133 pt of the screen), so it shows as a grey band across the panel.
// Those scroll views get it switched off; everywhere else it stays.
static void CLDNoEdgeEffects(UIScrollView *sv) {
    for (NSString *k in @[@"topEdgeEffect", @"bottomEdgeEffect"]) {
        if (![sv respondsToSelector:NSSelectorFromString(k)]) return;   // before iOS 26
        id effect = [sv valueForKey:k];
        if ([effect respondsToSelector:@selector(setHidden:)]) [effect setValue:@YES forKey:@"hidden"];
    }
}

static BOOL CLDInCommentPanel(UIView *v) {
    for (int i = 0; v && i < 30; i++, v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        if ([n containsString:@"Comment"] || [n containsString:@"CrossBoard"] || [n containsString:@"Emoticon"]) return YES;
    }
    return NO;
}

%hook UIScrollView
- (void)didMoveToWindow {
    %orig;
    UIScrollView *sv = (UIScrollView *)self;
    if (sv.window && CLDInCommentPanel(sv)) {
        @try { CLDNoEdgeEffects(sv); } @catch (__unused NSException *e) {}
    }
}
// The sticker board is built in the window first and moved under the comment field later
// (no new didMoveToWindow): the band came back "sometimes".
- (void)didMoveToSuperview {
    %orig;
    UIScrollView *sv = (UIScrollView *)self;
    if (sv.window && CLDInCommentPanel(sv)) {
        @try { CLDNoEdgeEffects(sv); } @catch (__unused NSException *e) {}
    }
}
%end

// And on every layout of the sticker board, for scroll views it re-creates (tab switches).
static void CLDNoEdgeEffectsIn(UIView *root, int depth) {
    if ([root isKindOfClass:UIScrollView.class]) CLDNoEdgeEffects((UIScrollView *)root);
    if (depth > 0) for (UIView *s in root.subviews) CLDNoEdgeEffectsIn(s, depth - 1);
}

%hook AWEIMCrossBoardEmoticonSelectPanelView
- (void)layoutSubviews {
    %orig;
    @try { CLDNoEdgeEffectsIn((UIView *)self, 6); } @catch (__unused NSException *e) {}
}
%end
