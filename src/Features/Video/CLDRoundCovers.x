// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Скруглённые обложки» (feature.roundCovers, radius covers.radius 4–24 pt): video covers in
// profile grids, search results, sound / hashtag pages and other lists get rounded corners.
//
// A cover is recognised by what it shows, not by cell class (TikTok has a dozen grid cells):
// an image view inside a collection-view cell whose picture comes from TikTok's post-image
// CDN buckets (…-p-…, photomode, cropcenter / tplv-tiktokx covers; never "-avt-" avatars),
// portrait-shaped and list-sized (60–260 pt wide; the full-screen player is far wider). When the
// picture fills its cell, the cell's contentView is rounded too, so the overlays on it (play
// count, gradient) are clipped with it.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSafeKV.h"
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL gOn = NO;
static CGFloat gRadius = 12;
static const void *kCoverKey = &kCoverKey;     // on the image view: @YES once it is known to be a cover
static const void *kSavedKey = &kSavedKey;     // on a rounded view: @[radius, masksToBounds] before us
static NSHashTable<UIView *> *gRounded;

static void CLDReadCoverSettings(void) {
    id on = [CLDSettings.shared objectForKey:@"feature.roundCovers"];
    gOn = on ? [on boolValue] : YES;
    id r = [CLDSettings.shared objectForKey:@"covers.radius"];
    gRadius = [r respondsToSelector:@selector(doubleValue)] ? MIN(24, MAX(4, [r doubleValue])) : 12;
}

// 1 a post cover, 0 something else, -1 URL not set yet.
static int CLDCoverURL(UIImageView *iv) {
    if (![iv respondsToSelector:sel_registerName("bd_imageURL")]) return 0;
    NSURL *url = CLDImageURLOf(iv);   // 2.1.38
    if (!url) return -1;
    NSString *p = ((NSURL *)url).path.lowercaseString;
    if ([p containsString:@"-avt-"] || [p containsString:@"/avatar"]) return 0;
    return [p containsString:@"-p-"] || [p containsString:@"photomode"] || [p containsString:@"cropcenter"] ||
           [p containsString:@"tplv-tiktokx"] || [p containsString:@"tplv-dmt"] ? 1 : 0;
}

static UICollectionViewCell *CLDCellOf(UIView *v) {
    for (int i = 0; v && i < 7; i++, v = v.superview)
        if ([v isKindOfClass:UICollectionViewCell.class]) return (UICollectionViewCell *)v;
    return nil;
}

static void CLDRound(UIView *v, BOOL on) {
    NSArray *saved = objc_getAssociatedObject(v, kSavedKey);
    if (!on) {
        if (!saved) return;
        v.layer.cornerRadius = [saved[0] doubleValue];
        v.layer.masksToBounds = [saved[1] boolValue];
        objc_setAssociatedObject(v, kSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!saved) objc_setAssociatedObject(v, kSavedKey, @[@(v.layer.cornerRadius), @(v.layer.masksToBounds)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (v.layer.cornerRadius != gRadius) v.layer.cornerRadius = gRadius;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    if (!v.layer.masksToBounds) v.layer.masksToBounds = YES;
    if (!gRounded) gRounded = [NSHashTable weakObjectsHashTable];
    [gRounded addObject:v];
}

// 2.1.1 (owner: «стикеры иногда закругляются, хотя функция выключена»): chats and comments are collection
// views too, and a portrait sticker / GIF there looked like a cover to the size test (BDImageView path), so it
// got the covers' corners with «Скругление стикеров» off. Covers live in grids — never in a chat or a comment.
static BOOL CLDInChatOrComments(UIView *v) {
    int n = 0;
    for (UIView *x = v.superview; x && n < 14; x = x.superview, n++) {
        NSString *c = NSStringFromClass(x.class);
        if ([c containsString:@"IMMessage"] || [c containsString:@"AWEIM"] || [c containsString:@"TikTokIM"] ||
            [c containsString:@"Comment"] || [c containsString:@"Sticker"] || [c containsString:@"Emoji"]) return YES;
    }
    return NO;
}

static void CLDShapeCover(UIView *iv) {
    if (!gOn) return;
    CGSize s = iv.bounds.size;
    if (s.width < 60 || s.width > 260) return;
    CGFloat ratio = s.height / MAX(1, s.width);
    if (ratio < 1.12 || ratio > 2.0) return;   // covers are portrait (3:4 … 9:16)
    UICollectionViewCell *cell = CLDCellOf(iv);
    if (!cell) return;
    if (CLDInChatOrComments(cell)) { CLDRound(iv, NO); return; }
    CLDRound(iv, YES);
    CGRect inCell = [iv convertRect:iv.bounds toView:cell.contentView];
    CGSize cs = cell.contentView.bounds.size;
    if (fabs(inCell.size.width - cs.width) < 3 && fabs(inCell.size.height - cs.height) < 3) CLDRound(cell.contentView, YES);
}

%hook UIImageView
- (void)setImage:(UIImage *)image {
    %orig;
    if (!gOn) return;
    @try {
        // Cheap first (0.38): only list-sized pictures are worth reading the URL of.
        CGFloat w = ((UIView *)self).bounds.size.width;
        if (w >= 1 && (w < 60 || w > 260) && !objc_getAssociatedObject(self, kCoverKey)) return;
        int cover = CLDCoverURL((UIImageView *)self);
        if (cover == 1) {
            objc_setAssociatedObject(self, kCoverKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDShapeCover((UIImageView *)self);
        } else if (cover == 0 && (objc_getAssociatedObject(self, kCoverKey) || objc_getAssociatedObject(self, kSavedKey))) {
            // A reused cell now shows something else (an avatar, a sticker): take ours off.
            objc_setAssociatedObject(self, kCoverKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDRound((UIView *)self, NO);
            UICollectionViewCell *cell = CLDCellOf((UIImageView *)self);
            if (cell) CLDRound(cell.contentView, NO);
        }
    } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    if (gOn && objc_getAssociatedObject(self, kCoverKey)) {
        @try { CLDShapeCover((UIImageView *)self); } @catch (__unused NSException *e) {}
    }
}
%end

// Owner's profile dump 0.34: the grid is AWEUserWorkCollectionViewCell → UIView → BDImageView
// (129×171); the URL path above did not catch it. The cell itself is rounded (its content
// view holds the picture, play count and tags), and any BDImageView that turns out to be a
// portrait picture in a list cell (search, sound / hashtag pages, favourites) is too.
%hook AWEUserWorkCollectionViewCell
- (void)layoutSubviews {
    %orig;
    if (!gOn) return;
    @try {
        UIView *cv = ((UICollectionViewCell *)self).contentView;
        CGSize s = cv.bounds.size;
        if (s.width >= 60 && s.height > s.width) CLDRound(cv, YES);
    } @catch (__unused NSException *e) {}
}
%end

%hook BDImageView
- (void)layoutSubviews {
    %orig;
    if (!gOn) return;
    @try {
        int cover = CLDCoverURL((UIImageView *)self);
        if (cover == 0) {
            if (objc_getAssociatedObject(self, kCoverKey) || objc_getAssociatedObject(self, kSavedKey)) {
                objc_setAssociatedObject(self, kCoverKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                CLDRound((UIView *)self, NO);
                for (UIView *v = ((UIView *)self).superview; v; v = v.superview) {
                    if ([v isKindOfClass:UICollectionViewCell.class]) {
                        CLDRound(((UICollectionViewCell *)v).contentView, NO);
                        break;
                    }
                }
            }
            return;
        }
        if (cover == 1) objc_setAssociatedObject(self, kCoverKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDShapeCover((UIView *)self);
    } @catch (__unused NSException *e) {}
}
%end

// «Скругление стикеров» (stickers.round, owner 0.42): stickers and pictures in comments and
// chat messages get the covers' corner radius. Image views ≥ 60 pt inside those rows only
// (avatars there are smaller and already round).
static const void *kStickerRoundKey = &kStickerRoundKey;
static NSHashTable<UIView *> *gRoundedStickers;
static BOOL gStickersOn = NO;
static BOOL gStickersEverRounded = NO;   // off and never on this session: no walk at all
static void CLDRoundStickersIn(UIView *root, int depth, BOOL on) {
    if (!on && !gStickersEverRounded) return;
    for (UIView *v in root.subviews) {
        if ([v isKindOfClass:UIImageView.class] && v.bounds.size.width >= 60 && v.bounds.size.height >= 60) {
            NSArray *saved = objc_getAssociatedObject(v, kStickerRoundKey);
            CGFloat minSide = MIN(v.bounds.size.width, v.bounds.size.height);
            // Skip circular avatars (e.g. shared profile cards in DM whose avatar is >= 60 pt).
            if (v.layer.cornerRadius >= minSide * 0.45 && fabs(v.layer.cornerRadius - gRadius) > 0.5) {
                if (saved) objc_setAssociatedObject(v, kStickerRoundKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                continue;
            }
            if (on) {
                gStickersEverRounded = YES;
                if (!saved) objc_setAssociatedObject(v, kStickerRoundKey, @[@(v.layer.cornerRadius), @(v.layer.masksToBounds)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (v.layer.cornerRadius != gRadius) v.layer.cornerRadius = gRadius;
                v.layer.cornerCurve = kCACornerCurveContinuous;
                v.layer.masksToBounds = YES;
                if (!gRoundedStickers) gRoundedStickers = [NSHashTable weakObjectsHashTable];
                [gRoundedStickers addObject:v];
            } else if (saved) {   // 2.1.1: switched off — a reused row gives its corners back
                v.layer.cornerRadius = [saved[0] doubleValue];
                v.layer.masksToBounds = [saved[1] boolValue];
                objc_setAssociatedObject(v, kStickerRoundKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            continue;
        }
        if (depth > 0) CLDRoundStickersIn(v, depth - 1, on);
    }
}

static BOOL CLDStickersOn(void) { return [CLDSettings.shared boolForKey:@"stickers.round"]; }

%hook _TtC17TikTokCommentImpl18TTKCommentItemView
- (void)layoutSubviews {
    %orig;
    @try { CLDRoundStickersIn((UIView *)self, 6, CLDStickersOn()); } @catch (__unused NSException *e) {}
}
%end

%hook AWECommentPanelBaseCell
- (void)layoutSubviews {
    %orig;
    @try { CLDRoundStickersIn(((UITableViewCell *)self).contentView, 6, CLDStickersOn()); } @catch (__unused NSException *e) {}
}
%end

%hook AWEIMMessageBaseCellView
- (void)layoutSubviews {
    %orig;
    @try { CLDRoundStickersIn((UIView *)self, 6, CLDStickersOn()); } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    %init;
    CLDReadCoverSettings();
    gStickersOn = CLDStickersOn();
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        BOOL was = gOn, wasStickers = gStickersOn; CGFloat r = gRadius;
        CLDReadCoverSettings();
        gStickersOn = CLDStickersOn();
        if (was != gOn || r != gRadius) {
            for (UIView *v in gRounded.allObjects) {
                if (gOn) { v.layer.cornerRadius = gRadius; }
                else CLDRound(v, NO);
            }
            if (!gOn) [gRounded removeAllObjects];
        }
        if (wasStickers != gStickersOn || r != gRadius) {
            for (UIView *v in gRoundedStickers.allObjects) {
                NSArray *saved = objc_getAssociatedObject(v, kStickerRoundKey);
                if (!saved) continue;
                if (gStickersOn) {
                    v.layer.cornerRadius = gRadius;
                } else {
                    v.layer.cornerRadius = [saved[0] doubleValue];
                    v.layer.masksToBounds = [saved[1] boolValue];
                    objc_setAssociatedObject(v, kStickerRoundKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            }
            if (!gStickersOn) [gRoundedStickers removeAllObjects];
        }
    }];
}
