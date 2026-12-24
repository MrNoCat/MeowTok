// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Nick colours and badges inside «Активность» rows and the story viewers' list (owner 0.42,
// photos 7 and 15). There TikTok writes the name and the action in ONE label («ибупш понравился
// ваш комментарий.»), so the per-label styling (CLDBadgeHook) never matched. In rows of those
// screens (a cell / view whose class names Notice, Activity or Viewer), a label whose text
// starts with the name of a styled account that meowtok has already met (CLDRegistry learns
// names only from real user models) gets that name coloured with its gradient and the badges
// as small pictures right after it. The rest of the text stays as TikTok wrote it.
#import <UIKit/UIKit.h>
#import <os/lock.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDBadgeView.h"
#import "CLDTheme.h"

static __thread BOOL gInNotice = NO;

// Our badge pictures in a notice row (0.83): told apart from TikTok's own attachments, so a
// restyle (the picture arrived, a new colour) removes the old ones instead of adding a second row.
@interface CLDNoticeAttachment : NSTextAttachment
@end
@implementation CLDNoticeAttachment
@end

// The text without our badge pictures (and the space before each).
static NSMutableAttributedString *CLDWithoutOurBadges(NSAttributedString *a) {
    NSMutableAttributedString *m = [a mutableCopy];
    NSMutableArray<NSValue *> *cut = [NSMutableArray array];
    [m enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0, m.length) options:NSAttributedStringEnumerationReverse
               usingBlock:^(id v, NSRange r, __unused BOOL *stop) {
        if (![v isKindOfClass:CLDNoticeAttachment.class]) return;
        NSRange rr = r;
        if (rr.location > 0 && [m.string characterAtIndex:rr.location - 1] == ' ') { rr.location--; rr.length++; }
        [cut addObject:[NSValue valueWithRange:rr]];
    }];
    for (NSValue *v in cut) [m deleteCharactersInRange:v.rangeValue];   // reverse order: ranges stay valid
    return m;
}
static const void *kNoticeDoneKey = &kNoticeDoneKey;   // the text we styled (do not redo it)
static const void *kNoticeNickKey = &kNoticeNickKey;   // @[range, pattern colour] of the styled name (0.83)
static void CLDStyleNoticeLabel(UIView *l);
static void CLDStyleNoticeLabelLater(UIView *l) {
    __weak UIView *wl = l;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *v = wl; if (v) { @try { CLDStyleNoticeLabel(v); } @catch (__unused NSException *e) {} } });
}

static const void *kNoticeRowKey = &kNoticeRowKey;   // 0.65: the answer, kept per label once it is on screen
static BOOL CLDInNoticeRowWalk(UIView *v);
static BOOL CLDInNoticeRow(UIView *v) {
    NSNumber *known = objc_getAssociatedObject(v, kNoticeRowKey);
    if (known) return known.boolValue;
    BOOL ok = CLDInNoticeRowWalk(v);
    if (v.window) objc_setAssociatedObject(v, kNoticeRowKey, @(ok), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return ok;
}
static BOOL CLDInNoticeRowWalk(UIView *v) {
    for (int i = 0; v && i < 8; i++, v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        // 0.61 (owner: badges also where someone REPOSTED the video — «X репостнул(а)» over the feed / video).
        if ([n containsString:@"Notice"] || [n containsString:@"Activity"] || [n containsString:@"Viewer"] ||
            [n containsString:@"Repost"]) return YES;
    }
    return NO;
}

static UIImage *CLDGradientImage(CGSize size, uint32_t c1, uint32_t c2) {
    if (size.width < 1 || size.height < 1) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGFloat locs[2] = {0, 1};
        // Plain CoreGraphics colours: UIColor factories go through the accent tint (0.69, red nicks).
        CGFloat comps[8] = { ((c1 >> 16) & 0xFF) / 255.0, ((c1 >> 8) & 0xFF) / 255.0, (c1 & 0xFF) / 255.0, 1,
                             ((c2 >> 16) & 0xFF) / 255.0, ((c2 >> 8) & 0xFF) / 255.0, (c2 & 0xFF) / 255.0, 1 };
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColorComponents(sp, comps, locs, 2);
        CGContextDrawLinearGradient(rc.CGContext, g, CGPointZero, CGPointMake(size.width, 0), 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(sp);
    }];
}

// A badge as a small picture: its glyph filled with its gradient.
// 0.83 (owner's inbox photo: a gradient SQUARE instead of the badge): -[UIImage drawInRect:] draws
// with the normal blend mode whatever the context says, so the gradient covered the whole square.
// It is drawn with the blend mode given explicitly now — only where the glyph is.
static UIImage *CLDBadgeGlyph(CLDBadgeDef *d, CGFloat side) {
    UIImage *sym = CLDBadgeSymbol(d, side);
    if (!sym) return nil;
    CGSize sz = CGSizeMake(side, side);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *rc) {
        CGRect r = CGRectMake(0, 0, side, side);
        CGSize s0 = sym.size;
        CGFloat k = MIN(side / MAX(s0.width, 1), side / MAX(s0.height, 1));
        CGRect g = CGRectMake((side - s0.width * k) / 2, (side - s0.height * k) / 2, s0.width * k, s0.height * k);
        [[sym imageWithTintColor:UIColor.blackColor renderingMode:UIImageRenderingModeAlwaysOriginal] drawInRect:g];
        [CLDGradientImage(sz, d.c1, d.c2) drawInRect:r blendMode:kCGBlendModeSourceIn alpha:1];
    }];
}

// A custom badge's own picture, rounded like in the badge row; nil until it is cached.
static UIImage *CLDBadgePicture(CLDBadgeDef *d, CGFloat side, UIView *relayout) {
    if (!d.imageURL.length) return nil;
    __block UIImage *pic = nil;
    __weak UIView *wl = relayout;
    CLDBadgeImage(d.imageURL, ^(UIImage *img) {
        if (!pic) { pic = img; return; }   // cached: this very call
    });
    if (!pic) {
        // Not cached yet: when it arrives the row is styled again with it.
        CLDBadgeImage(d.imageURL, ^(__unused UIImage *img) {
            UIView *l = wl;
            if (!l) return;
            objc_setAssociatedObject(l, kNoticeDoneKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
            CLDStyleNoticeLabelLater(l);
        });
        return nil;
    }
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *rc) {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, side, side) cornerRadius:side * 0.22] addClip];
        [pic drawInRect:CGRectMake(0, 0, side, side)];
    }];
}

static NSString *CLDTextOfAny(UIView *l) {
    id t = nil;
    @try { t = [l valueForKey:@"attributedText"]; } @catch (__unused NSException *e) {}
    if ([t isKindOfClass:NSAttributedString.class]) return [(NSAttributedString *)t string];
    @try { t = [l valueForKey:@"text"]; } @catch (__unused NSException *e) {}
    return [t isKindOfClass:NSString.class] ? t : nil;
}

static void CLDStyleNoticeLabel(UIView *l) {
    if (gInNotice || !l.window || ![CLDSettings.shared boolForKey:@"feature.badges"]) return;
    if (!CLDInNoticeRow(l)) return;   // 0.65: the cheap (cached) place check first, name lookups after
    NSString *text = CLDTextOfAny(l);
    if (text.length < 2 || text.length > 200 || [objc_getAssociatedObject(l, kNoticeDoneKey) isEqualToString:text]) return;
    NSAttributedString *was = nil;
    @try { was = [l valueForKey:@"attributedText"]; } @catch (__unused NSException *e) {}
    NSMutableAttributedString *clean = [was isKindOfClass:NSAttributedString.class] ? CLDWithoutOurBadges(was) : nil;
    if (clean) text = clean.string;
    // The longest leading run of words (≤ 6) that is a styled account's name — a cheap lookup
    // first; the walk up the view tree only when a name matched (0.49 optimisation).
    NSString *name = nil, *uid = nil;
    if ((uid = [CLDRegistry.shared uidForDisplayName:text])) name = text;
    NSArray *words = [text componentsSeparatedByString:@" "];
    for (NSUInteger n = MIN(words.count - 1, (NSUInteger)6); !uid && n >= 1; n--) {
        NSString *cand = [[words subarrayWithRange:NSMakeRange(0, n)] componentsJoinedByString:@" "];
        if ((uid = [CLDRegistry.shared uidForDisplayName:cand])) name = cand;
    }
    if (!uid || !CLDInNoticeRow(l)) {
        objc_setAssociatedObject(l, kNoticeNickKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(l, kNoticeDoneKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        return;
    }
    CLDUserStyle *style = uid ? [CLDRegistry.shared styleForUID:uid] : nil;
    if (!style || (!style.hasNickColor && !style.badges.count)) {
        objc_setAssociatedObject(l, kNoticeNickKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(l, kNoticeDoneKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        return;
    }
    NSMutableAttributedString *out = clean ?: [[NSMutableAttributedString alloc] initWithString:text];
    UIFont *font = [out attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    if (![font isKindOfClass:UIFont.class]) { @try { font = [l valueForKey:@"font"]; } @catch (__unused NSException *e) {} }
    if (![font isKindOfClass:UIFont.class]) font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    NSRange nr = NSMakeRange(0, name.length);
    UIColor *nick = nil;
    if (style.hasNickColor) {
        CGSize sz = [name sizeWithAttributes:@{NSFontAttributeName: font}];
        // The picture reaches past the name (last colour held): a pattern colour repeats, and the
        // label's other lines / a wider text must not show the gradient starting over (0.73 rule).
        UIImage *grad = CLDGradientImage(CGSizeMake(ceil(sz.width) + 600, ceil(MAX(font.lineHeight, l.bounds.size.height))),
                                         style.nickHex, style.nickGradient ? style.nickHex2 : style.nickHex);
        if (grad && style.nickGradient) {
            // Gradient across the NAME only, then held: redraw with the end colour after the name.
            UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
            fmt.opaque = NO;
            CGSize gs = grad.size;
            CGFloat nameW = ceil(sz.width);
            uint32_t c1 = style.nickHex, c2 = style.nickHex2;
            grad = [[[UIGraphicsImageRenderer alloc] initWithSize:gs format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
                CGFloat comps[8] = { ((c1 >> 16) & 0xFF) / 255.0, ((c1 >> 8) & 0xFF) / 255.0, (c1 & 0xFF) / 255.0, 1,
                                     ((c2 >> 16) & 0xFF) / 255.0, ((c2 >> 8) & 0xFF) / 255.0, (c2 & 0xFF) / 255.0, 1 };
                CGFloat locs[2] = {0, 1};
                CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
                CGGradientRef g = CGGradientCreateWithColorComponents(sp, comps, locs, 2);
                CGContextDrawLinearGradient(rc.CGContext, g, CGPointZero, CGPointMake(nameW, 0), kCGGradientDrawsAfterEndLocation);
                CGGradientRelease(g);
                CGColorSpaceRelease(sp);
            }];
        }
        if (grad) {
            nick = [UIColor colorWithPatternImage:grad];
            [out addAttribute:NSForegroundColorAttributeName value:nick range:nr];
        }
    }
    // Badges as pictures after the name (UILabel draws attachments).
    if (style.badges.count && [l isKindOfClass:UILabel.class]) {
        NSMutableAttributedString *row = [NSMutableAttributedString new];
        CGFloat side = round(font.lineHeight * 0.95);
        NSUInteger k = 0;
        for (CLDBadgeDef *d in style.badges) {
            if (k++ >= 4) break;
            UIImage *img = CLDBadgePicture(d, side, l) ?: CLDBadgeGlyph(d, side);
            if (!img) continue;
            NSTextAttachment *a = [CLDNoticeAttachment new];
            a.image = img;
            a.bounds = CGRectMake(0, font.descender * 0.6, side, side);
            [row appendAttributedString:[[NSAttributedString alloc] initWithString:@" "]];
            [row appendAttributedString:[NSAttributedString attributedStringWithAttachment:a]];
        }
        [out insertAttributedString:row atIndex:NSMaxRange(nr)];
    }
    gInNotice = YES;
    @try { [l setValue:out forKey:@"attributedText"]; } @catch (__unused NSException *e) {}
    objc_setAssociatedObject(l, kNoticeDoneKey, CLDTextOfAny(l), OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(l, kNoticeNickKey, nick ? @[[NSValue valueWithRange:nr], nick] : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gInNotice = NO;
}

// 0.83 (owner's inbox photo: the badge stayed, the name's gradient was gone): TikTok sets the row's
// text colour AFTER the text — a label colour paints the whole string, our name colour included
// (the badge pictures survive). The name gets its gradient back right after.
static void CLDKeepNoticeNick(UILabel *l) {
    NSArray *nk = objc_getAssociatedObject(l, kNoticeNickKey);
    if (gInNotice || nk.count != 2) return;
    NSRange r = [nk[0] rangeValue];
    NSAttributedString *a = l.attributedText;
    if (NSMaxRange(r) > a.length) return;
    UIColor *now = [a attribute:NSForegroundColorAttributeName atIndex:r.location effectiveRange:NULL];
    if (now == nk[1]) return;
    NSMutableAttributedString *m = [a mutableCopy];
    [m addAttribute:NSForegroundColorAttributeName value:nk[1] range:r];
    gInNotice = YES;
    @try { l.attributedText = m; } @finally { gInNotice = NO; }
}

%hook UILabel
- (void)didMoveToWindow {
    %orig;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setTextColor:(UIColor *)color {
    %orig;
    if (gInNotice || !objc_getAssociatedObject(self, kNoticeNickKey)) return;
    @try { CLDKeepNoticeNick((UILabel *)self); } @catch (__unused NSException *e) {}
}
- (void)setText:(NSString *)t {
    %orig;
    if (gInNotice) return;
    objc_setAssociatedObject(self, kNoticeNickKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, kNoticeDoneKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (!((UIView *)self).window || t.length < 2) return;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setAttributedText:(NSAttributedString *)t {
    %orig;
    if (gInNotice) return;
    objc_setAssociatedObject(self, kNoticeNickKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, kNoticeDoneKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (!((UIView *)self).window) return;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

%hook YYLabel
- (void)didMoveToWindow {
    %orig;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setText:(NSString *)t {
    %orig;
    if (gInNotice) return;
    objc_setAssociatedObject(self, kNoticeNickKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, kNoticeDoneKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (!((UIView *)self).window || t.length < 2) return;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setAttributedText:(NSAttributedString *)t {
    %orig;
    if (gInNotice) return;
    objc_setAssociatedObject(self, kNoticeNickKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, kNoticeDoneKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (!((UIView *)self).window) return;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// «Репост комментария у всех» (comments.repost; owner 0.42 / 0.98: TikTok gives it only to some accounts).
// The «Репост» cell of a comment's long-press panel is gated (0x446e8b4, PROJECT_CONTEXT) by
//   (tt_comment_repost == 1 && repost_support_reply != 1) || (tt_comment_repost_interaction == 1 && repost_support_reply == 1)
// read from Swift globals that TTKLibraABTestService fills once — past these ObjC getters (device log 0.13).
// 0.98: the values are also answered where the experiment SDK hands them out by key,
// +[BDABTestManager getExperimentValueForKey:withExposure:], which a Swift filler reaches through objc_msgSend.
// Only the first branch is switched on (tt_comment_repost = 1, repost_support_reply = 0); the «interaction»
// flags stay TikTok's — forcing them was the prime suspect of the 0.14 reposts-sheet crash.
%hook TTKABTest
+ (long long)enableCommentRepost {
    return [CLDSettings.shared boolForKey:@"comments.repost"] ? 1 : %orig;
}
+ (BOOL)commentRepostEnabledAnyMode {
    return [CLDSettings.shared boolForKey:@"comments.repost"] ? YES : %orig;
}
%end

@interface BDABTestManager : NSObject
+ (id)getExperimentValueForKey:(id)key withExposure:(BOOL)exposure;
@end

// 2.1.4 «Редактор флагов TikTok» (owner: «включение скрытых функций TikTok через его флаги»): every key TikTok asks
// the experiment SDK for is remembered with its value (CLDFlagsSeen, for the editor), and an override the user set
// (flags.overrides {key: value}) is answered instead. Only keys TikTok really reads — nothing is invented.
static NSMutableDictionary<NSString *, id> *gFlagsSeen;
static NSMutableSet<NSString *> *gFlagsFresh;   // 2.1.7: asked in THIS run (the rest is remembered from earlier runs)
static os_unfair_lock gFlagsLock = OS_UNFAIR_LOCK_INIT;
// 2.1.7 (owner: «добавь встроенный редактор A/B-флагов»): the editor was empty until TikTok had been used for a while in
// this run. The keys and values are kept on disk now (Caches, written when TikTok goes to the background), so the list
// is there at once; keys TikTok asked for in this run are marked.
static NSString *CLDFlagsFile(void) {
    return [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"meowtok-flags.plist"];
}
static void CLDFlagsLoad(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:CLDFlagsFile()];
        os_unfair_lock_lock(&gFlagsLock);
        if (!gFlagsSeen) gFlagsSeen = [NSMutableDictionary dictionary];
        if (!gFlagsFresh) gFlagsFresh = [NSMutableSet set];
        if ([saved isKindOfClass:NSDictionary.class])
            for (NSString *k in saved) if ([k isKindOfClass:NSString.class] && !gFlagsSeen[k]) gFlagsSeen[k] = saved[k];
        os_unfair_lock_unlock(&gFlagsLock);
    });
}
static void CLDFlagsSave(void) {
    os_unfair_lock_lock(&gFlagsLock);
    NSDictionary *snap = [gFlagsSeen copy];
    os_unfair_lock_unlock(&gFlagsLock);
    if (!snap.count) return;
    NSMutableDictionary *out = [NSMutableDictionary dictionaryWithCapacity:snap.count];
    @try {
        for (NSString *k in snap) {
            id v = snap[k];
            // Only what a property list can hold (numbers, strings, plain arrays / dictionaries); NSNull → empty string.
            if (v == NSNull.null) v = @"";
            if (v && [NSPropertyListSerialization propertyList:v isValidForFormat:NSPropertyListBinaryFormat_v1_0]) out[k] = v;
        }
    } @catch (__unused NSException *e) {}
    [out writeToFile:CLDFlagsFile() atomically:YES];
}
NSDictionary<NSString *, id> *CLDFlagsSeen(void) {
    CLDFlagsLoad();
    os_unfair_lock_lock(&gFlagsLock);
    NSDictionary *d = [gFlagsSeen copy] ?: @{};
    os_unfair_lock_unlock(&gFlagsLock);
    return d;
}
BOOL CLDFlagFresh(NSString *key) {
    os_unfair_lock_lock(&gFlagsLock);
    BOOL f = [gFlagsFresh containsObject:key];
    os_unfair_lock_unlock(&gFlagsLock);
    return f;
}
static id CLDFlagOverride(NSString *key) {
    static NSDictionary *cache; static CFTimeInterval at;
    CFTimeInterval now = CACurrentMediaTime();
    os_unfair_lock_lock(&gFlagsLock);
    NSDictionary *local = cache;
    BOOL stale = (!local || now - at > 2);
    os_unfair_lock_unlock(&gFlagsLock);
    if (stale) {
        id o = [CLDSettings.shared objectForKey:@"flags.overrides"];
        local = [o isKindOfClass:NSDictionary.class] ? [o copy] : @{};
        os_unfair_lock_lock(&gFlagsLock);
        cache = local;
        at = now;
        os_unfair_lock_unlock(&gFlagsLock);
    }
    return local.count ? local[key] : nil;
}

%hook BDABTestManager
+ (id)getExperimentValueForKey:(id)key withExposure:(BOOL)exposure {
    id v = %orig;
    @try {
        if ([key isKindOfClass:NSString.class]) {
            os_unfair_lock_lock(&gFlagsLock);
            if (!gFlagsSeen) gFlagsSeen = [NSMutableDictionary dictionary];
            if (!gFlagsFresh) gFlagsFresh = [NSMutableSet set];
            if (gFlagsSeen.count < 8000 || gFlagsSeen[key]) { gFlagsSeen[key] = v ?: NSNull.null; [gFlagsFresh addObject:key]; }
            os_unfair_lock_unlock(&gFlagsLock);
            id o = CLDFlagOverride(key);
            if (o) return o;
            // 2.1.12 (the reference's way): two of the mod's functions are TikTok's own, switched on through its experiments.
            //  enable_self_repost — «Репост своих видео»: TikTok itself offers and makes the repost of your own video;
            //  profile_left_align — «Новый вид профиля»: TikTok's own left-aligned profile header (avatar on the left).
            if ([key isEqualToString:@"enable_self_repost"]) {
                id on = [CLDSettings.shared objectForKey:@"repost.own"];
                if (!on || [on boolValue]) return @1;
            } else if ([key isEqualToString:@"profile_left_align"] && [CLDSettings.shared boolForKey:@"feature.m3Profile"]) {
                return @1;
            }
        }
        if (![key isKindOfClass:NSString.class] || ![CLDSettings.shared boolForKey:@"comments.repost"]) return v;
        static int logged;
        if ([key isEqualToString:@"tt_comment_repost"]) {
            if ([v respondsToSelector:@selector(integerValue)] && [v integerValue] == 1) return v;
            if (logged++ < 6) CLDLog(@"repost ab: tt_comment_repost asked (TikTok: %@) → 1", v);
            return @1;
        }
        if ([key isEqualToString:@"repost_support_reply"] && [v respondsToSelector:@selector(integerValue)] && [v integerValue] == 1) {
            id inter = [self getExperimentValueForKey:@"tt_comment_repost_interaction" withExposure:NO];
            if ([inter respondsToSelector:@selector(integerValue)] && [inter integerValue] == 1) return v;   // TikTok's own path is on
            if (logged++ < 6) CLDLog(@"repost ab: repost_support_reply asked (TikTok: 1, interaction %@) → 0", inter);
            return @0;
        }
    } @catch (__unused NSException *e) {}
    return v;
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil
                                                usingBlock:^(__unused NSNotification *n) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ CLDFlagsLoad(); CLDFlagsSave(); });
    }];
}
