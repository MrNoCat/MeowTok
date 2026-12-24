// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Анимация листания» (feed.scrollAnim, 2.1.6, owner: «анимация скролла видео: стопка (след. видео ложится сверху), куб
// (видео поворачиваются гранями) — как твик на iOS для перелистывания рабочих столов»). The feed (AWENewFeedTableView,
// one video per page) keeps scrolling exactly as TikTok scrolls it; only how its pages LOOK on the way changes, from each
// page's place relative to the screen (p: 0 on screen, −1 one page up, +1 one page down):
//   • Стопка — the page being left stays where it is, sinks a little and dims, and the next one slides over it;
//   • Куб — the two pages are faces of a cube turning about their shared edge, the face turning away in shade.
// Only layer transforms of the cells: TikTok's layout, touches and playback are untouched; at rest every page is flat.
//
// 2.1.25 (owner: «анимации листания вообще не работают»): it was tied to one feed class (AWENewFeedTableView); a feed
// TikTok scrolls with another view (a collection, its own pager) got nothing. Now any vertical, page-by-page scroll view
// as tall as most of the screen, on a feed screen, is the feed: its pages are its visible cells (a table or a
// collection) or, for a plain pager, its page-sized children.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"

static NSInteger CLDScrollMode(void) {
    NSInteger m = [CLDSettings.shared integerForKey:@"feed.scrollAnim"];
    return m >= 0 && m <= 2 ? m : 0;
}

static const void *kShadeKey = &kShadeKey;   // on a cell: our dimming layer
static CALayer *CLDShade(UIView *cell) {
    CALayer *s = objc_getAssociatedObject(cell, kShadeKey);
    if (!s) {
        s = [CALayer layer];
        s.backgroundColor = UIColor.blackColor.CGColor;
        s.opacity = 0;
        s.name = @"cld.scrollShade";
        s.zPosition = 1000;
        objc_setAssociatedObject(cell, kShadeKey, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (s.superlayer != cell.layer) [cell.layer addSublayer:s];
    s.frame = cell.layer.bounds;
    return s;
}

static NSHashTable<UIView *> *gBentCells;

static void CLDFlat(UIView *cell) {
    if (!CATransform3DIsIdentity(cell.layer.transform)) cell.layer.transform = CATransform3DIdentity;
    if (cell.layer.zPosition != 0) cell.layer.zPosition = 0;
    CALayer *s = objc_getAssociatedObject(cell, kShadeKey);
    if (s && s.opacity != 0) s.opacity = 0;
    [gBentCells removeObject:cell];
}

static void CLDFlattenAllBent(void) {
    if (!gBentCells.count) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (UIView *c in gBentCells.allObjects) CLDFlat(c);
    [gBentCells removeAllObjects];
    [CATransaction commit];
}

// The pages on screen: a table's / collection's visible cells, or a plain pager's page-tall children.
static NSArray<UIView *> *CLDPages(UIScrollView *sv) {
    if ([sv isKindOfClass:UITableView.class]) return ((UITableView *)sv).visibleCells;
    if ([sv isKindOfClass:UICollectionView.class]) return ((UICollectionView *)sv).visibleCells;
    NSMutableArray *out = [NSMutableArray array];
    CGFloat H = sv.bounds.size.height;
    for (UIView *v in sv.subviews) if (!v.hidden && fabs(v.bounds.size.height - H) < 2 && v.bounds.size.width > sv.bounds.size.width * 0.9) [out addObject:v];
    return out;
}
static const void *kFeedKey = &kFeedKey;   // on a scroll view: @YES / @NO once known
static BOOL CLDIsFeed(UIScrollView *sv) {
    NSNumber *known = objc_getAssociatedObject(sv, kFeedKey);
    if (known) return known.boolValue;
    CGSize b = sv.bounds.size;
    if (!sv.window || b.height < 100) return NO;   // not decided yet
    BOOL feed = NO;
    // until it is page-tall with more than one page loaded it is not judged (a feed opens with no videos yet)
    if (b.height < UIScreen.mainScreen.bounds.size.height * 0.6 || sv.contentSize.width > b.width + 1 || sv.contentSize.height < b.height * 1.5) return NO;
    {
        NSString *cn = NSStringFromClass(sv.class);
        if ([cn containsString:@"Feed"] && ([cn containsString:@"Table"] || [cn containsString:@"Collection"] || [cn containsString:@"Scroll"])) feed = YES;
        else if (sv.isPagingEnabled) {
            for (UIResponder *r = sv.nextResponder; r; r = r.nextResponder)
                if ([r isKindOfClass:UIViewController.class]) { feed = [NSStringFromClass(r.class) containsString:@"Feed"]; break; }
        }
        // never the comments, a profile grid or a horizontal pager inside a video
        if ([cn containsString:@"Comment"] || [cn containsString:@"Profile"] || [cn containsString:@"Live"]) feed = NO;
        // 2.1.45 (owner's video 2: «при анимации «Стопка» видео багается», a photo post with a tall screenshot): a post's own
        // vertical scroller (a long picture paged inside its page) was taken for the feed, and its slices were stacked.
        // The feed is never inside another vertical, screen-tall scroller (the feed itself); a horizontal pager around
        // it (TikTok's «Подписки / Рекомендации») is fine.
        CGFloat screenH = UIScreen.mainScreen.bounds.size.height;
        for (UIView *up = sv.superview; up && feed; up = up.superview) {
            if (![up isKindOfClass:UIScrollView.class]) continue;
            UIScrollView *o = (UIScrollView *)up;
            if (o.bounds.size.height >= screenH * 0.6 && o.contentSize.height > o.bounds.size.height * 1.5) feed = NO;
        }
    }
    objc_setAssociatedObject(sv, kFeedKey, @(feed), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return feed;
}

static void CLDScrollApply(UIScrollView *tv) {
    NSInteger mode = CLDScrollMode();
    CGFloat H = tv.bounds.size.height;
    if (H < 100) return;
    // 2.1.16 (owner: «куб в конце дёргается», «анимация «стопка» не работает»): after the finger is lifted TikTok glides the
    // feed to the page with an animation of its own, which never calls -setContentOffset: on the way — the pages stood
    // still there and jumped flat at the end, and the stack (most of it happens in that glide) was not seen at all. The
    // offset is read from what is on screen now (the layer's presentation), every frame while the feed moves.
    CALayer *shown = tv.isDragging ? nil : tv.layer.presentationLayer;
    CGFloat y = shown ? shown.bounds.origin.y : tv.contentOffset.y;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    NSArray<UIView *> *pages = CLDPages(tv);
    if (gBentCells.count) {
        for (UIView *old in gBentCells.allObjects) {
            if (![pages containsObject:old]) CLDFlat(old);
        }
    }
    for (UIView *cell in pages) {
        if (mode == 0 || NO /* 2.1.31: Reduce Motion does not change the mod (owner) */) { CLDFlat(cell); continue; }
        // Use untransformed center/bounds (cell.frame includes layer.transform and would strobe every frame).
        CGFloat origY = cell.center.y - cell.bounds.size.height * 0.5;
        CGFloat p = (origY - y) / H;
        if (fabs(p) < 0.003 || fabs(p) >= 1) { CLDFlat(cell); continue; }
        if (!gBentCells) gBentCells = [NSHashTable weakObjectsHashTable];
        [gBentCells addObject:cell];
        if (mode == 1) {
            // Stack: the page above (p < 0) is the one being covered — held in place, sinking and dimming.
            if (p < 0) {
                CGFloat k = -p;
                CATransform3D t = CATransform3DMakeTranslation(0, k * H, 0);
                t = CATransform3DScale(t, 1 - 0.08 * k, 1 - 0.08 * k, 1);
                cell.layer.transform = t;
                cell.layer.zPosition = -1;
                CLDShade(cell).opacity = 0.55 * k;
            } else {
                cell.layer.transform = CATransform3DIdentity;
                cell.layer.zPosition = 1;
                CLDShade(cell).opacity = 0;
            }
        } else {
            // Cube: each page turns about the edge it shares with its neighbour; the turning-away face darkens.
            CGFloat pivot = p < 0 ? H / 2 : -H / 2;
            CATransform3D t = CATransform3DIdentity;
            t.m34 = -1.0 / (H * 2.2);
            t = CATransform3DTranslate(t, 0, pivot, 0);
            t = CATransform3DRotate(t, -p * M_PI_2, 1, 0, 0);
            t = CATransform3DTranslate(t, 0, -pivot, 0);
            cell.layer.transform = t;
            cell.layer.zPosition = 0;
            CLDShade(cell).opacity = 0.6 * fabs(p);
        }
    }
    [CATransaction commit];
}

// Every frame while the feed moves (and a little after the last move: the glide to the page).
static CADisplayLink *gScrollLink;
static __weak UIScrollView *gScrollTV;
static CFTimeInterval gScrollUntil;
@interface CLDScrollTicker : NSObject
@end
@implementation CLDScrollTicker
+ (void)tick:(CADisplayLink *)l {
    UIScrollView *tv = gScrollTV;
    BOOL moving = tv.layer.animationKeys.count > 0 || tv.isDragging || tv.isDecelerating;
    if (!tv.window || (!moving && CACurrentMediaTime() > gScrollUntil)) {
        [l invalidate];
        gScrollLink = nil;
        @try { if (tv) CLDScrollApply(tv); } @catch (__unused NSException *e) {}
        return;
    }
    @try { CLDScrollApply(tv); } @catch (__unused NSException *e) {}
}
@end
static void CLDScrollKick(UIScrollView *tv) {
    if (CLDScrollMode() == 0) return;
    UIScrollView *prev = gScrollTV;
    if (prev && prev != tv) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        for (UIView *c in CLDPages(prev)) CLDFlat(c);
        [CATransaction commit];
    }
    gScrollTV = tv;
    gScrollUntil = CACurrentMediaTime() + 0.7;
    if (gScrollLink) return;
    gScrollLink = [CADisplayLink displayLinkWithTarget:CLDScrollTicker.class selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) gScrollLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    [gScrollLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

static const void *kTouchedKey = &kTouchedKey;   // pages were bent here once (set back flat when the mode is turned off)
static void CLDFeedMoved(UIScrollView *sv, BOOL animated) {
    NSInteger mode = CLDScrollMode();
    if (mode == 0) {
        if (objc_getAssociatedObject(sv, kTouchedKey)) {
            objc_setAssociatedObject(sv, kTouchedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            for (UIView *c in CLDPages(sv)) CLDFlat(c);
        }
        CLDFlattenAllBent();
        return;
    }
    if (!CLDIsFeed(sv)) return;
    objc_setAssociatedObject(sv, kTouchedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!animated) CLDScrollApply(sv);
    CLDScrollKick(sv);
}
%hook UIScrollView
- (void)setContentOffset:(CGPoint)o {
    %orig;
    @try { CLDFeedMoved((UIScrollView *)self, NO); } @catch (__unused NSException *e) {}
}
- (void)setContentOffset:(CGPoint)o animated:(BOOL)animated {
    %orig;
    @try { CLDFeedMoved((UIScrollView *)self, animated); } @catch (__unused NSException *e) {}
}
%end
// The classic feed lays its cells out again on its own: they are bent back right away.
%hook AWENewFeedTableView
- (void)layoutSubviews {
    %orig;
    @try { if (CLDScrollMode() && CLDIsFeed((UIScrollView *)self)) CLDScrollApply((UIScrollView *)self); } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init(AWENewFeedTableView = objc_getClass("AWENewFeedTableView") ?: objc_getClass("UITableView"));
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        if (gScrollLink) { [gScrollLink invalidate]; gScrollLink = nil; }
        UIScrollView *tv = gScrollTV;
        if (tv) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            for (UIView *c in CLDPages(tv)) CLDFlat(c);
            [CATransaction commit];
        }
        CLDFlattenAllBent();
    }];
}
