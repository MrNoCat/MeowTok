// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Точное время сообщений» (chat.exactTime, 2.1.17, owner: «добавь функцию, которая в лс отображает точное время сообщений»,
// photo: «23:01:45» under each message). Every message in a chat gets its time to the second under it, on its own side.
// TikTok measures a message's row in -[AWEIMMessageBaseCellView calculateCellHeight]: the row is made one line taller
// there, and the time sits in that line, so nothing overlaps the next message.
// 2.1.20 (owner: «в чатах время сообщений съезжает, скопируй с маргиТ»): placed as the reference does it — in the room
// added under the message itself (20 pt), right under the bubble: an incoming one from the bubble's left edge (not the
// avatar's), your own at the bubble's right edge. 11 pt, 65 %, white on a dark chat and near-black on a light one.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDSafeKV.h"
#import "CLDLogger.h"

static const CGFloat kTimeLine = 20;
static const void *kTimeKey = &kTimeKey;
static const void *kTimePassKey = &kTimePassKey;

static BOOL CLDTimeOn(void) { return [CLDSettings.shared boolForKey:@"chat.exactTime"]; }

// The message's time in seconds since 1970 (TikTok keeps it in seconds or in milliseconds), 0 when it has none.
static NSTimeInterval CLDMessageTime(id msg) {
    if (!msg) return 0;
    for (NSString *k in @[@"createTimeInterval", @"createTime", @"serverCreateTime", @"timestamp"]) {
        id v = CLDSafeKV(msg, k);
        double t = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0;
        if (t > 1e15) t /= 1e6;        // microseconds
        else if (t > 1e12) t /= 1e3;   // milliseconds
        if (t > 1e9) return t;
    }
    return 0;
}

static NSDateFormatter *gTimeFmt;
static NSString *CLDTimeText(NSTimeInterval t) {
    if (!gTimeFmt) {
        gTimeFmt = [NSDateFormatter new];
        gTimeFmt.dateFormat = @"HH:mm:ss";
        gTimeFmt.timeZone = NSTimeZone.localTimeZone;
    }
    return [gTimeFmt stringFromDate:[NSDate dateWithTimeIntervalSince1970:t]];
}

// The message's bubble in the row: TikTok's «…Bubble…» view if there is one (the biggest), else the biggest box that is
// neither the row's own width nor an avatar-sized square, matching the sender side (`mine`).
static CGRect CLDBubbleIn(UIView *row, UIView *skip, BOOL hasSide, BOOL mine) {
    CGFloat W = row.bounds.size.width;
    CGRect named = CGRectNull, any = CGRectNull;
    CGFloat namedArea = 0, anyArea = 0;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithArray:row.subviews];
    for (int d = 0; d < 5 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v == skip || v.hidden || v.alpha < 0.05) continue;
            CGSize z = v.bounds.size;
            if (z.width < 24 || z.height < 18) { [next addObjectsFromArray:v.subviews]; continue; }
            CGRect f = [v convertRect:v.bounds toView:row];
            BOOL wide = f.size.width >= W - 2;
            BOOL avatarish = fabs(z.width - z.height) < 2 && z.width <= 56;
            BOOL sideOK = !hasSide || (mine ? CGRectGetMidX(f) >= W * 0.35 : CGRectGetMidX(f) <= W * 0.72);
            CGFloat area = z.width * z.height;
            if (!wide && sideOK && [NSStringFromClass(v.class) containsString:@"Bubble"] && area > namedArea) { namedArea = area; named = f; }
            if (!wide && !avatarish && sideOK && d <= 2 && area > anyArea) { anyArea = area; any = f; }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return !CGRectIsNull(named) ? named : any;
}

// 2.1.31 (owner: «время сообщений полностью у маргиТ возьми: они баганно расположены, и у системных уведомлений они не
// должны показываться»). As the reference: only a message someone sent gets its time (its bubble rows), never the
// chat's own notices (dates, «… joined», streak, recall, intro …).
static BOOL CLDIsPersonMessage(id cell) {
    static Class user, reply;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ user = objc_getClass("AWEIMUserMessageCellView"); reply = objc_getClass("AWEIMCommonReplyMessageCellView"); });
    return (user && [cell isKindOfClass:user]) || (reply && [cell isKindOfClass:reply]);
}

// The reference's «content left»: from the row, down to four levels, always into the biggest visible child; where that
// chain lands is the message itself (not the avatar beside it). Its left and right edges in the row.
static CGRect CLDContentIn(UIView *row, UIView *skip) {
    UIView *node = row;
    CGRect out = CGRectNull;
    for (int d = 0; d < 4; d++) {
        UIView *best = nil;
        CGFloat area = 0;
        for (UIView *c in node.subviews) {
            if (c == skip || c.hidden || c.alpha < 0.05) continue;
            CGFloat a = c.bounds.size.width * c.bounds.size.height;
            if (a > area) { area = a; best = c; }
        }
        if (!best) break;
        CGRect f = [best convertRect:best.bounds toView:row];
        if (f.size.width < row.bounds.size.width - 2) out = f;   // a child narrower than the row: the message's box
        node = best;
    }
    return out;
}

static BOOL gTaller;   // the row height hook is in: there is a line for the time under the message
%group TimeHeight
%hook AWEIMMessageBaseCellView
- (CGFloat)calculateCellHeight {
    CGFloat h = %orig;
    if (!CLDTimeOn() || h <= 0 || !CLDIsPersonMessage(self)) return h;
    id msg = CLDSafeKV(self, @"message");
    return CLDMessageTime(msg) > 0 ? h + kTimeLine : h;
}
%end
%end

// 2.1.40 (owner: «время на сообщениях всё так же баганное, я же попросил скопировать из маргиТ»). The reference, exactly:
//  • the side is who sent it (the message's own sender), never where its bubble happens to lie;
//  • the time sits right under the message: in the 20 pt added to the row, at its top, under the bubble and what TikTok
//    hangs under it (reactions, «seen»), not at the row's foot (there it read as the next message's time);
//  • an incoming message's time starts at its bubble's left edge (not the avatar's), your own ends at its right edge;
//  • 11 pt, 65 %, white on a dark chat and #161823 on a light one, to the second.
static UIView *CLDMainBubble(UIView *cell) {
    id b = CLDSafeKV(cell, @"mainBubbleView");
    return [b isKindOfClass:UIView.class] && !((UIView *)b).hidden && [(UIView *)b isDescendantOfView:cell] ? b : nil;
}
static BOOL CLDSentByMe(id msg, UIView *cell, CGRect bubble) {
    id v = CLDSafeKV(msg, @"sendFromMe");
    if ([v respondsToSelector:@selector(boolValue)]) return [v boolValue];
    return !CGRectIsNull(bubble) && CGRectGetMidX(bubble) > cell.bounds.size.width / 2;
}

static BOOL CLDMsgViewIsDark(UIView *v) {
    for (UIView *u = v; u; u = u.superview) {
        UIColor *bg = u.backgroundColor;
        if (!bg) continue;
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([bg getRed:&r green:&g blue:&b alpha:&a] && a > 0.7) {
            CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
            return lum < 0.5;
        }
    }
    return v.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
}

static BOOL CLDInChatList(UIView *v) {
    for (UIView *u = v.superview; u; u = u.superview) {
        if ([u isKindOfClass:UICollectionView.class] || [u isKindOfClass:UITableView.class]) return YES;
    }
    return NO;
}

static void CLDLayoutTimeInCell(UIView *me) {
    if (!me || !me.superview) return;
    @try {
        UILabel *l = objc_getAssociatedObject(me, kTimeKey);
        // Hide timestamp when the cell is lifted/cloned into a long-press reaction preview overlay.
        if (!CLDInChatList(me)) { l.hidden = YES; return; }
        id msg = CLDTimeOn() && gTaller && CLDIsPersonMessage(me) ? CLDSafeKV(me, @"message") : nil;
        NSTimeInterval t = msg ? CLDMessageTime(msg) : 0;
        if (t <= 0) { l.hidden = YES; return; }
        if (!l) {
            l = [UILabel new];
            l.userInteractionEnabled = NO;
            l.textAlignment = NSTextAlignmentCenter;
            l.layer.zPosition = 24;
            l.layer.cornerCurve = kCACornerCurveContinuous;
            l.clipsToBounds = YES;
            objc_setAssociatedObject(me, kTimeKey, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (l.superview != me) [me addSubview:l];
        l.hidden = NO;
        NSString *text = CLDTimeText(t);
        if (![l.text isEqualToString:text]) l.text = text;
        BOOL dark = CLDMsgViewIsDark(me);
        CGFloat W = me.bounds.size.width, H = me.bounds.size.height;
        if (W < 40 || H < 10) return;
        id fromMeVal = CLDSafeKV(msg, @"sendFromMe");
        BOOL hasSide = [fromMeVal respondsToSelector:@selector(boolValue)];
        BOOL mineHint = hasSide ? [fromMeVal boolValue] : NO;
        UIView *bv = CLDMainBubble(me);
        CGRect bubble = CGRectNull;
        if (bv && bv.bounds.size.width >= 24 && bv.bounds.size.height >= 18) {
            CGRect bf = [bv convertRect:bv.bounds toView:me];
            if (!hasSide || (mineHint ? CGRectGetMidX(bf) >= W * 0.30 : CGRectGetMidX(bf) <= W * 0.75)) bubble = bf;
        }
        if (CGRectIsNull(bubble)) bubble = CLDBubbleIn(me, l, hasSide, mineHint);
        if (CGRectIsNull(bubble)) bubble = CLDContentIn(me, l);

        // Detect:
        //  1) Real reaction emoji pills (❤️ etc.) hanging over the bubble's bottom edge:
        //     must actually overlap bubbleMaxY (minY < bubbleMaxY - 2) AND protrude >= 9 pt below it
        //     (so decorative bubble borders / custom theme frames protruding 2-5 pt NEVER trigger false positives!).
        //  2) Under-cell status label («Просмотрено» / «Seen») sitting cleanly below bubbleMaxY.
        CGFloat bubbleMaxY = CGRectIsNull(bubble) ? H - kTimeLine : CGRectGetMaxY(bubble);
        CGRect statusRect = CGRectNull;
        CGRect reactionRect = CGRectNull;
        UIView *cellContainer = (me.superview && ![me.superview isKindOfClass:UIScrollView.class] && fabs(me.superview.bounds.size.height - H) < 44) ? me.superview : nil;
        NSArray<UIView *> *kvHosts = cellContainer ? @[me, cellContainer] : @[me];
        for (UIView *host in kvHosts) {
            for (NSString *k in @[@"emojiReplyView", @"bigAImojiReactionView", @"reactionView", @"reactionListView", @"propertyView", @"diggView"]) {
                UIView *u = CLDSafeKV(host, k);
                if (![u isKindOfClass:UIView.class] || u == me || u == bv || u == l || u.hidden || u.alpha < 0.05 || u.bounds.size.height < 14) continue;
                if (!u.window && !u.superview) continue;
                CGRect f = [u convertRect:u.bounds toView:me];
                if (CGRectGetMaxY(f) > bubbleMaxY + 9 && CGRectGetMinY(f) >= bubbleMaxY - 34 && CGRectGetMinY(f) < bubbleMaxY - 2
                    && CGRectGetMaxY(f) <= H + 24 && f.size.width >= 16 && f.size.width <= W * 0.72 && f.size.height <= 56) {
                    reactionRect = CGRectIsNull(reactionRect) ? f : CGRectUnion(reactionRect, f);
                }
            }
        }
        if (!CGRectIsNull(bubble)) {
            NSMutableArray<UIView *> *level = [NSMutableArray arrayWithArray:me.subviews];
            if (cellContainer) {
                for (UIView *sib in cellContainer.subviews) {
                    if (sib != me) [level addObject:sib];
                }
            }
            for (int d = 0; d < 6 && level.count; d++) {
                NSMutableArray *next = [NSMutableArray array];
                for (UIView *v in level) {
                    if (v == l || v == me || v.hidden || v.alpha < 0.05) continue;
                    // Descend into mainBubbleView's children without treating bv itself as a reaction/status.
                    if (v == bv) { [next addObjectsFromArray:v.subviews]; continue; }
                    CGRect f = [v convertRect:v.bounds toView:me];
                    if (f.size.height < 6 || f.size.width < 6) continue;
                    // Full-width wrappers (like underCellView) must be traversed to find the actual narrow label/pill inside.
                    if (f.size.height >= H - kTimeLine - 1 || f.size.width >= W * 0.78) {
                        if (v.subviews.count) [next addObjectsFromArray:v.subviews];
                        continue;
                    }
                    // Skip avatar circles strictly to the left of the bubble.
                    BOOL isAvatar = fabs(f.size.width - f.size.height) < 3 && f.size.width >= 24 && f.size.width <= 48 && CGRectGetMaxX(f) <= CGRectGetMinX(bubble) + 4;
                    if (isAvatar) continue;

                    NSString *cn = NSStringFromClass(v.class);
                    BOOL isBubbleDecor = [cn containsString:@"Bubble"] || [cn containsString:@"Theme"] || [cn containsString:@"Shadow"]
                        || [cn containsString:@"Background"] || [cn containsString:@"Decor"] || [cn containsString:@"Border"] || [cn containsString:@"Mask"];
                    BOOL looksReaction = !isBubbleDecor && ([cn containsString:@"Reaction"] || [cn containsString:@"Emoji"]
                        || [cn containsString:@"Property"] || [cn containsString:@"Digg"]);
                    BOOL isTextNode = [v isKindOfClass:UILabel.class] || [cn containsString:@"Label"] || [cn containsString:@"ReadState"] || [cn containsString:@"Status"];
                    BOOL nearBubbleX = CGRectGetMaxX(f) >= CGRectGetMinX(bubble) - 20 && CGRectGetMinX(f) <= CGRectGetMaxX(bubble) + 20;

                    // 1) Status label («Просмотрено» / «Seen»): narrow text node sitting cleanly below bubbleMaxY.
                    if (isTextNode && !looksReaction && CGRectGetMinY(f) >= bubbleMaxY - 2 && CGRectGetMaxY(f) <= H + 8
                        && f.size.height <= 22 && f.size.width >= 20 && f.size.width < W * 0.55) {
                        BOOL hasStr = YES;
                        if ([v isKindOfClass:UILabel.class]) {
                            UILabel *lb = (UILabel *)v;
                            hasStr = (lb.text.length > 0 || lb.attributedText.length > 0);
                        }
                        if (hasStr) {
                            statusRect = CGRectIsNull(statusRect) ? f : CGRectUnion(statusRect, f);
                            continue;
                        }
                    }

                    // 2) Reaction emoji pill: overlaps bottom edge of bubble AND protrudes >= 9 pt below bubbleMaxY.
                    BOOL isReactionPill = looksReaction
                        || ([v isKindOfClass:UICollectionView.class] && f.size.height >= 18 && f.size.height <= 50)
                        || (!isBubbleDecor && ([v isKindOfClass:UIImageView.class] || [v isKindOfClass:UIButton.class]
                            || (v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.15))
                            && f.size.height >= 18 && f.size.height <= 46 && f.size.width >= 18 && f.size.width <= 150);

                    if (isReactionPill && nearBubbleX && CGRectGetMaxY(f) > bubbleMaxY + 9
                        && CGRectGetMinY(f) >= bubbleMaxY - 34 && CGRectGetMinY(f) < bubbleMaxY - 2
                        && CGRectGetMaxY(f) <= H + 24) {
                        reactionRect = CGRectIsNull(reactionRect) ? f : CGRectUnion(reactionRect, f);
                    } else if (v.subviews.count) {
                        [next addObjectsFromArray:v.subviews];
                    }
                }
                level = next;
            }
        }

        BOOL mine = CLDSentByMe(msg, me, bubble);
        UIColor *mutedCol = dark ? UIColor.whiteColor : [UIColor colorWithRed:0x16 / 255.0 green:0x18 / 255.0 blue:0x23 / 255.0 alpha:1];
        l.font = [UIFont monospacedDigitSystemFontOfSize:10.5 weight:UIFontWeightRegular];
        l.backgroundColor = UIColor.clearColor;
        l.layer.cornerRadius = 0;
        l.textColor = mutedCol;
        l.alpha = 0.58;
        CGSize ts = [l sizeThatFits:CGSizeMake(200, kTimeLine)];

        CGRect f = CGRectZero;
        // Tier A: Real reaction emoji pill (❤️ etc.) hanging off the bottom edge ->
        // place timestamp neatly beside the reaction pill on the same row.
        if (!CGRectIsNull(reactionRect) && ((!mine && W - CGRectGetMaxX(reactionRect) >= ts.width + 14) || (mine && CGRectGetMinX(reactionRect) >= ts.width + 14))) {
            CGFloat x = mine ? (CGRectGetMinX(reactionRect) - ts.width - 8) : (CGRectGetMaxX(reactionRect) + 8);
            CGFloat y = MAX(bubbleMaxY + 3, CGRectGetMidY(reactionRect) - ts.height / 2.0);
            if (H - ts.height - 1 >= bubbleMaxY + 2) y = MIN(y, H - ts.height - 1);
            f = CGRectMake(MAX(4, MIN(W - ts.width - 4, x)), round(y), ts.width, ts.height);
        }
        // Tier B: «Просмотрено» / «Seen» below an outgoing bubble -> place timestamp inline right beside it («02:24:27  Просмотрено»).
        else if (!CGRectIsNull(statusRect) && statusRect.origin.x > ts.width + 14) {
            CGFloat x = statusRect.origin.x - ts.width - 8;
            CGFloat y = CGRectGetMidY(statusRect) - ts.height / 2.0;
            f = CGRectMake(MAX(4, MIN(W - ts.width - 4, x)), round(y), ts.width, ts.height);
        }
        // Tier C (Unified default for ALL messages): ALWAYS neatly below the bubble,
        // flush-left with incoming bubbles and flush-right with outgoing bubbles (never sideways beside bubbles!).
        else {
            me.clipsToBounds = NO;
            CGFloat x = CGRectIsNull(bubble)
                ? (mine ? W - 16 - ts.width : 16)
                : (mine ? CGRectGetMaxX(bubble) - ts.width - 4 : CGRectGetMinX(bubble) + 4);
            CGFloat y = CGRectIsNull(bubble) ? MAX(2, H - ts.height - 2) : (bubbleMaxY + 3);
            if (!CGRectIsNull(reactionRect)) y = CGRectGetMaxY(reactionRect) + 3;
            f = CGRectMake(MAX(4, MIN(W - ts.width - 4, x)), round(y), ts.width, ts.height);
        }
        if (!CGRectEqualToRect(l.frame, f)) l.frame = f;
    } @catch (__unused NSException *e) {}
}

%hook AWEIMMessageBaseCellView
- (void)layoutSubviews {
    %orig;
    UIView *me = (UIView *)self;
    CLDLayoutTimeInCell(me);
    // Subclasses (AWEIMUserMessageCellView / text/media cells) often lay out reaction emoji pills AFTER
    // calling [super layoutSubviews]; run one coalesced pass on the next main-queue turn to reposition beside them.
    if (!objc_getAssociatedObject(me, kTimePassKey)) {
        objc_setAssociatedObject(me, kTimePassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *wme = me;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIView *strongMe = wme;
            if (!strongMe) return;
            objc_setAssociatedObject(strongMe, kTimePassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDLayoutTimeInCell(strongMe);
        });
    }
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    Class c = objc_getClass("AWEIMMessageBaseCellView");
    if (!c) return;
    %init;
    // only when TikTok measures the row with a double, as written against (else no room, and no time)
    Method m = class_getInstanceMethod(c, @selector(calculateCellHeight));
    char rt[4] = {0};
    if (m) method_getReturnType(m, rt, sizeof rt);
    if (m && rt[0] == 'd' && method_getNumberOfArguments(m) == 2) { %init(TimeHeight); gTaller = YES; }
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:NSSystemTimeZoneDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        if (gTimeFmt) gTimeFmt.timeZone = NSTimeZone.localTimeZone;
    }];
    [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
                for (NSUInteger i = 0; i < q.count && i < 2000; i++) {
                    UIView *v = q[i];
                    if ([v isKindOfClass:c]) { [v setNeedsLayout]; continue; }
                    [q addObjectsFromArray:v.subviews];
                }
            }
        }
    }];
}
