// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Ghost mode (feature.ghost) and kept deleted messages (feature.keepDeleted).
//
// Ghost — others do not see that you read their messages, watched their story, opened
// their profile, are typing or are online. Each is TikTok's own report call, switched
// off at the call (signatures from the 47.5.0 class-dump; nothing is faked):
//   read        -[TIMMessageMarkAsReadOperator …sendToServer:] → NO: the chat is read here
//               (badge clears), the server — and so the sender's «Просмотрено» — is not told;
//               p_sendBatchMarkReadRequestWithUpdate:… skipped.
//   typing      -[TIM(O)InputStatusManager sendInputStatusWithConversationID:inputStatus:]
//   online      -[AWEIMActivityStatusReportManager] report* / p_enableReportOnlineStatus
//   story       +[TTKStoryNetworkService reportStoryViewedWithStoryID:…] (viewer list)
//   profile     -[TTKProfileViewsVisitor reportProfileView] + its "should report" gates
// Read live: switching it off lets the next read / typing / visit through as usual.
// Trade-off: with ghost on, other devices of this account keep chats unread.
//
// Deleted messages — a message the sender took back ("unsent") stays in the chat, drawn
// at 55 % opacity. TikTok builds a recalled message as a placeholder:
//   +[AWEIMMessageConvertor p_createIMMessageFromContentDict:…isRecalled:YES] (from storage),
//   -[AWEIMMessage setRecalled:YES] (live, while the chat is open).
// Both keep the real message when it still has its content and was not sent by you; its
// id goes into a small persisted set so it stays marked after a relaunch.
//
// VERIFY ON DEVICE: whether the server keeps the content of a recalled message (the log
// says "deleted: kept" / "deleted: no content").
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <stdatomic.h>
#import <os/lock.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDAvatarHook.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDTheme.h"
#import "CLDLoc.h"

// «Прочитать всё» (CLDReadAll) is an explicit request to read on the server: ONLY read-receipts
// stand aside while it runs (online/typing/story/profile stay ghosted).
static _Atomic double gGhostReadPausedUntil = 0.0;
void CLDGhostPause(double seconds) {
    atomic_store_explicit(&gGhostReadPausedUntil, CFAbsoluteTimeGetCurrent() + seconds, memory_order_release);
}

static BOOL CLDGhostOn(void) {
    return [CLDSettings.shared boolForKey:@"feature.ghost"];
}
// 0.83 (owner: «сделай режим призрака более расширенным — выбирать, на что он действует»): every
// kind has its own switch, ghost.<kind>; never set = on (the ghost as it always was).
static BOOL CLDGhostFor(NSString *kind) {
    if (!CLDGhostOn()) return NO;
    if ([kind isEqualToString:@"read"] &&
        CFAbsoluteTimeGetCurrent() < atomic_load_explicit(&gGhostReadPausedUntil, memory_order_acquire)) {
        return NO;
    }
    id v = [CLDSettings.shared objectForKey:[@"ghost." stringByAppendingString:kind]];
    return !v || ([v respondsToSelector:@selector(boolValue)] && [v boolValue]);
}

// The IM SDK's read operator, as last seen at work (weak) — CLDReadAll asks it to mark every
// conversation read (-clientMarkAllConversationsAsReadWithSendToServer:).
static os_unfair_lock gReadOpLock = OS_UNFAIR_LOCK_INIT;
static __weak id gReadOperator;
static void CLDGhostSetReadOperator(id op) {
    os_unfair_lock_lock(&gReadOpLock);
    gReadOperator = op;
    os_unfair_lock_unlock(&gReadOpLock);
}
id CLDGhostReadOperator(void) {
    os_unfair_lock_lock(&gReadOpLock);
    id op = gReadOperator;
    os_unfair_lock_unlock(&gReadOpLock);
    return op;
}
static BOOL CLDKeepDeleted(void) { return [CLDSettings.shared boolForKey:@"feature.keepDeleted"]; }

static void CLDGhostNote(NSString *what) {
    if (!what) return;
    @synchronized(CLDSettings.class) {
        static NSMutableSet *seen;
        if (!seen) seen = [NSMutableSet set];
        if ([seen containsObject:what]) return;   // once per kind per launch
        [seen addObject:what];
    }
    CLDLog(@"ghost: %@ not sent", what);
}

#pragma mark - read

%hook TIMMessageMarkAsReadOperator
- (void)clientMarkConversationAsRead:(id)c sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(c, server);
}
- (void)clientMarkConversationAsRead:(id)c tillMessagePullIndex:(long long)idx serverMessageID:(long long)mid sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(c, idx, mid, server);
}
- (long long)clientMarkAllConversationsAsReadWithSendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read all"); server = NO; }
    return %orig(server);
}
- (void)clientBatchMarkConversationsAsRead:(id)c sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(c, server);
}
- (void)p_clientUpdateReadIndexWithEntry:(id)e context:(id)ctx currentReadIndex:(long long)ri currentContentReadIndex:(long long)cri oldFakeUnreadCount:(long long)n sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(e, ctx, ri, cri, n, server);
}
- (void)p_clientBatchUpdateReadIndexWithUpdate:(id)u context:(id)ctx cidToOldFakeUnreadCountMap:(id)map sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(u, ctx, map, server);
}
- (void)p_sendBatchMarkReadRequestWithUpdate:(id)u context:(id)ctx cidToOldFakeUnreadCountMap:(id)map {
    if (CLDGhostFor(@"read")) { CLDGhostNote(@"read batch"); return; }
    %orig;
}
%end

#pragma mark - typing

%hook TIMInputStatusManager
- (void)sendInputStatusWithConversationID:(id)cid inputStatus:(int)status {
    if (CLDGhostFor(@"typing")) { CLDGhostNote(@"typing"); return; }
    %orig;
}
- (void)sendInputStatusWithConversationID:(id)cid inputStatus:(int)status extra:(id)extra {
    if (CLDGhostFor(@"typing")) { CLDGhostNote(@"typing"); return; }
    %orig;
}
%end

%hook TIMOInputStatusManager
- (void)sendInputStatusWithConversationID:(id)cid inputStatus:(int)status {
    if (CLDGhostFor(@"typing")) { CLDGhostNote(@"typing"); return; }
    %orig;
}
- (void)sendInputStatusWithConversationID:(id)cid inputStatus:(int)status extra:(id)extra {
    if (CLDGhostFor(@"typing")) { CLDGhostNote(@"typing"); return; }
    %orig;
}
%end

%hook TIMXInputStatusManager
- (void)sendInputStatusWithConversationID:(id)cid inputStatus:(int)status {
    if (CLDGhostFor(@"typing")) { CLDGhostNote(@"typing"); return; }
    %orig;
}
- (void)sendInputStatusWithConversationID:(id)cid inputStatus:(int)status extra:(id)extra {
    if (CLDGhostFor(@"typing")) { CLDGhostNote(@"typing"); return; }
    %orig;
}
%end

%hook TIMXMessageMarkAsReadOperator
- (void)clientMarkConversationAsRead:(id)c sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read (TIMX)"); server = NO; }
    %orig(c, server);
}
- (void)clientMarkConversationAsRead:(id)c tillMessagePullIndex:(long long)idx serverMessageID:(long long)mid sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read (TIMX)"); server = NO; }
    %orig(c, idx, mid, server);
}
- (long long)clientMarkAllConversationsAsReadWithSendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read all (TIMX)"); server = NO; }
    return %orig(server);
}
- (void)clientBatchMarkConversationsAsRead:(id)c sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read batch (TIMX)"); server = NO; }
    %orig(c, server);
}
- (void)p_sendBatchMarkReadRequestWithUpdate:(id)u context:(id)ctx cidToOldFakeUnreadCountMap:(id)map {
    if (CLDGhostFor(@"read")) { CLDGhostNote(@"read batch req (TIMX)"); return; }
    %orig;
}
%end

%hook TIMOMessageMarkAsReadOperator
- (void)clientMarkConversationAsRead:(id)c sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read (TIMO)"); server = NO; }
    %orig(c, server);
}
- (long long)clientMarkAllConversationsAsReadWithSendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read all (TIMO)"); server = NO; }
    return %orig(server);
}
- (void)clientBatchMarkConversationsAsRead:(id)c sendToServer:(BOOL)server {
    CLDGhostSetReadOperator(self);
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read batch (TIMO)"); server = NO; }
    %orig(c, server);
}
%end

#pragma mark - online

%hook AWEIMActivityStatusReportManager
- (BOOL)p_enableReportOnlineStatus {
    return CLDGhostFor(@"online") ? NO : %orig;
}
- (void)p_reportOnlineIfNeededWithScene:(unsigned long long)scene {
    if (CLDGhostFor(@"online")) { CLDGhostNote(@"online"); return; }
    %orig;
}
- (void)p_reportActivityStatusIfNeededWithParams:(id)params {
    if (CLDGhostFor(@"online")) { CLDGhostNote(@"online"); return; }
    %orig;
}
- (void)p_reportActivityStatusWithParams:(id)params {
    if (CLDGhostFor(@"online")) { CLDGhostNote(@"online"); return; }
    %orig;
}
- (void)reportActivityStatusForRegularIfNeeded {
    if (CLDGhostFor(@"online")) return;
    %orig;
}
- (void)reportActivityStatusForColdLaunchIfNeeded {
    if (CLDGhostFor(@"online")) return;
    %orig;
}
- (void)reportActivityStatusForSwitchAccountIfNeeded {
    if (CLDGhostFor(@"online")) return;
    %orig;
}
%end

// The request itself (0.42 check): any caller that skips the manager above still stops here.
%hook AWEIMActivityStatusReportNetworkService
+ (void)requestReportCurrentUserActivityStatusWithType:(unsigned long long)type sceneType:(unsigned long long)scene onCompletion:(id)completion {
    if (CLDGhostFor(@"online")) { CLDGhostNote(@"online (request)"); return; }
    %orig;
}
%end

#pragma mark - story views

%hook TTKStoryNetworkService
+ (void)reportStoryViewedWithStoryID:(id)sid uid:(id)uid completion:(id)completion {
    @try { CLDStoryNoteWatched(uid); } @catch (__unused NSException *e) {}   // grey ring in the avatar shape
    if (CLDGhostFor(@"story")) { CLDGhostNote(@"story view"); return; }
    %orig;
}
+ (void)reportStoryViewedWithStoryID:(id)sid uid:(id)uid unlocked:(id)unlocked completion:(id)completion {
    @try { CLDStoryNoteWatched(uid); } @catch (__unused NSException *e) {}   // grey ring in the avatar shape
    if (CLDGhostFor(@"story")) { CLDGhostNote(@"story view"); return; }
    %orig;
}
%end

#pragma mark - profile visits

%hook TTKProfileViewsVisitor
- (BOOL)p_shouldReportProfileView {
    return CLDGhostFor(@"profile") ? NO : %orig;
}
- (BOOL)p_shouldReportHasVeiwedProfileForUser:(id)user {
    return CLDGhostFor(@"profile") ? NO : %orig;
}
- (void)reportProfileView {
    if (CLDGhostFor(@"profile")) { CLDGhostNote(@"profile visit"); return; }
    %orig;
}
%end

#pragma mark - deleted messages

static NSString * const kKeptKey = @"deleted.kept";   // [serverMessageID] kept after the sender took them back
static const void *kKeptMsgKey = &kKeptMsgKey;
static const void *kDimmedKey = &kDimmedKey;
static const void *kDelBubbleKey = &kDelBubbleKey;
static const void *kDelLayerKey = &kDelLayerKey;
static const void *kDelBadgeKey = &kDelBadgeKey;

static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

static NSString *CLDMsgID(id msg) {
    id sid = CLDKV(msg, @"serverMessageID");
    if ([sid respondsToSelector:@selector(longLongValue)] && [sid longLongValue] > 0) return [sid description];
    id mid = CLDKV(msg, @"messageID");
    return [mid isKindOfClass:NSString.class] && [(NSString *)mid length] ? mid : nil;
}

static NSMutableOrderedSet<NSString *> *CLDKeptIDs(void) {
    static NSMutableOrderedSet *set;
    if (!set) {
        NSArray *a = [CLDSettings.shared objectForKey:kKeptKey];
        set = [NSMutableOrderedSet orderedSetWithArray:[a isKindOfClass:NSArray.class] ? a : @[]];
    }
    return set;
}

static void CLDRememberKept(id msg) {
    if (!msg) return;
    objc_setAssociatedObject(msg, kKeptMsgKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *mid = CLDMsgID(msg);
    if (!mid) return;
    if (!NSThread.isMainThread) {   // messages are often built on IM queues; the set lives on main
        dispatch_async(dispatch_get_main_queue(), ^{ CLDRememberKept(msg); });
        return;
    }
    NSMutableOrderedSet *set = CLDKeptIDs();
    if ([set containsObject:mid]) return;
    [set addObject:mid];
    while (set.count > 4000) [set removeObjectAtIndex:0];
    [CLDSettings.shared setQuietObject:set.array forKey:kKeptKey];
}

static BOOL CLDIsKept(id msg) {   // main thread (cell layout)
    if (!msg) return NO;
    if (objc_getAssociatedObject(msg, kKeptMsgKey)) return YES;
    NSMutableOrderedSet *set = CLDKeptIDs();
    if (!set.count) return NO;
    NSString *mid = CLDMsgID(msg);
    if (mid && [set containsObject:mid]) return YES;
    // 2.1.12: a recall that was never marked is remembered by the id the recall command carried (either of the two).
    id cm = CLDKV(msg, @"messageID");
    return [cm isKindOfClass:NSString.class] && [set containsObject:cm];
}
static void CLDRelayoutMessageCells(void) {
    Class cellCls = NSClassFromString(@"AWEIMMessageBaseCellView");
    if (!cellCls) return;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
            for (NSUInteger i = 0; i < q.count && i < 2500; i++) {
                UIView *v = q[i];
                if ([v isKindOfClass:cellCls]) { [v setNeedsLayout]; continue; }
                [q addObjectsFromArray:v.subviews];
            }
        }
    }
}

static void CLDRememberKeptID(NSString *mid) {
    if (!mid.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSMutableOrderedSet *set = CLDKeptIDs();
        if (![set containsObject:mid]) {
            [set addObject:mid];
            while (set.count > 4000) [set removeObjectAtIndex:0];
            [CLDSettings.shared setQuietObject:set.array forKey:kKeptKey];
        }
        CLDRelayoutMessageCells();
    });
}

// Not yours: the sender is someone else (your own unsend stays unsent).
static BOOL CLDFromOther(id msg) {
    NSString *me = [CLDRegistry.shared currentUID];
    id s = CLDKV(msg, @"senderUid");
    NSString *sender = [s respondsToSelector:@selector(stringValue)] ? [s stringValue] : ([s isKindOfClass:NSString.class] ? s : nil);
    return me.length && sender.length && ![sender isEqualToString:me];
}

// Something to show: text, or any non-empty content the placeholder would have replaced.
static BOOL CLDHasContent(id msg) {
    for (NSString *k in @[@"text", @"content", @"contentDict"]) {
        id v = CLDKV(msg, k);
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length]) return YES;
        if ([v isKindOfClass:NSDictionary.class] && [(NSDictionary *)v count]) return YES;
    }
    return NO;
}

%hook AWEIMMessageConvertor
+ (id)p_createIMMessageFromContentDict:(id)dict msgType:(long long)type contentPb:(id)pb scene:(id)scene isViolatedMessage:(BOOL)violated isRecalled:(BOOL)recalled {
    if (!recalled || violated || !CLDKeepDeleted()) return %orig;
    BOOL notRecalled = NO;
    id real = %orig(dict, type, pb, scene, violated, notRecalled);
    BOOL content = [dict isKindOfClass:NSDictionary.class] && [(NSDictionary *)dict count] > 0 && CLDHasContent(real);
    if (real && content && CLDFromOther(real)) {
        static int n = 0;
        if (n++ < 5) CLDLog(@"deleted: kept a message the sender took back (type %lld)", type);
        CLDRememberKept(real);
        return real;
    }
    static int m = 0;
    if (m++ < 5) CLDLog(@"deleted: no content to keep (type %lld, dict keys %lu)", type,
                        (unsigned long)([dict isKindOfClass:NSDictionary.class] ? [(NSDictionary *)dict count] : 0));
    return %orig;
}
%end

%hook AWEIMMessage
- (void)setRecalled:(BOOL)recalled {
    if (recalled && CLDKeepDeleted() && CLDFromOther(self) && CLDHasContent(self)) {
        CLDLog(@"deleted: kept a message unsent while the chat was open");
        CLDRememberKept(self);
        %orig(NO);
        return;
    }
    %orig;
}
%end

// 2.1.1 (owner: «сообщения, у которых отменили отправку, не отображаются»): when a recall arrives the IM SDK
// itself wipes the message in its local store (TIMMessageUpdater -localMarkMessageAsRecalledWith…), so the hooks
// above mostly saw an empty placeholder («deleted: no content»). The SDK has a twin that marks the recall but KEEPS
// the content (…RecalledKeepContentWith…, its own path for other cases): a recall by someone else goes there, so
// the text / picture survive in the chat and are drawn see-through. The ids are passed as they came (raw 64-bit
// values: number or object, whatever this build uses); the recaller is read by the argument's real type.
static NSString *CLDRawUID(id selfObj, SEL sel, NSUInteger argIndex, void *raw) {
    Method m = class_getInstanceMethod(object_getClass(selfObj), sel);
    char t[16] = {0};
    if (m) method_getArgumentType(m, (unsigned)argIndex, t, sizeof t);
    if (t[0] == '@') {
        id o = (__bridge id)raw;
        return [o isKindOfClass:NSString.class] ? o : [o respondsToSelector:@selector(stringValue)] ? [o stringValue] : nil;
    }
    if (t[0] == 'q' || t[0] == 'Q' || t[0] == 'l' || t[0] == 'L') return [NSString stringWithFormat:@"%lld", (long long)(intptr_t)raw];
    return nil;
}

%hook TIMMessageUpdater
// 2.1.12 (owner: «удалённые сообщения — механизм как у эталон»): TikTok deletes nothing when a message is recalled — it
// only marks it, and every screen then shows «unsent a message». A recall by someone else is simply not marked any more:
// the message stays what it was, everywhere, and its id is remembered to draw it see-through. Your own unsend goes the
// usual way (so «Отменить отправку» and editing keep working).
- (void)localMarkMessageAsRecalledWithMessageID:(void *)mid conversationID:(void *)cid recallUID:(void *)uid completion:(id)completion {
    @try {
        if (CLDKeepDeleted()) {
            NSString *by = CLDRawUID((id)self, _cmd, 4, uid), *me = [CLDRegistry.shared currentUID];
            if (by.length && me.length && ![by isEqualToString:me]) {
                NSString *m = CLDRawUID((id)self, _cmd, 2, mid);
                CLDRememberKeptID(m);
                static int n; if (n++ < 5) CLDLog(@"deleted: recall by %@ of %@ — not marked, kept as it was", by, m ?: @"?");
                return;
            }
        }
    } @catch (__unused NSException *e) {}
    %orig;
}
%end

// 2.1.9 (owner: «не работает сохранение удаленных сообщений»): TikTok 47.8 keeps a recalled message's content for a
// while itself (the sender may undo the recall) and then wipes it for good: -permanentlyClearRecalledContentFor…,
// its write-queue twin, and -scanAndCleanupRecalledMessages when the app comes back. The content the mod kept went
// with it. While «Отменённые сообщения» is on, that cleanup does not run (only what is stored on this device stays).
%group RecallCleanup
%hook TIMMessageUpdater
- (void)permanentlyClearRecalledContentForMessageID:(void *)mid conversationID:(void *)cid {
    if (CLDKeepDeleted()) { static int n; if (n++ < 3) CLDLog(@"deleted: TikTok's wipe of a recalled message skipped"); return; }
    %orig;
}
- (void)p_permanentlyClearRecalledContentOnWriteQueue:(void *)mid conversationID:(void *)cid {
    if (CLDKeepDeleted()) return;
    %orig;
}
- (void)scanAndCleanupRecalledMessages {
    if (CLDKeepDeleted()) { static int n; if (n++ < 3) CLDLog(@"deleted: TikTok's recalled-message cleanup skipped"); return; }
    %orig;
}
%end
%end

// Kept messages are drawn with the user's chosen opacity, visual style, color, and optional
// «Удалено» pill badge; a reused cell showing another message is cleanly restored.
static CGFloat CLDDeletedAlpha(void) {
    id v = [CLDSettings.shared objectForKey:@"deleted.alpha"];
    CGFloat a = [v respondsToSelector:@selector(floatValue)] ? [v floatValue] : 0.55f;
    if (a < 0.25f) a = 0.25f;
    if (a > 1.0f) a = 1.0f;
    return a;
}
static NSInteger CLDDeletedStyle(void) {
    NSInteger s = [CLDSettings.shared integerForKey:@"deleted.style"];
    return (s >= 0 && s <= 3) ? s : 0;
}
static BOOL CLDDeletedBadgeEnabled(void) {
    id v = [CLDSettings.shared objectForKey:@"deleted.badge"];
    return !v || [v boolValue];
}
static NSString *CLDDeletedLabelText(void) {
    id v = [CLDSettings.shared objectForKey:@"deleted.labelText"];
    return ([v isKindOfClass:NSString.class] && [(NSString *)v length]) ? (NSString *)v : CLDL(@"Удалено");
}
static UIColor *CLDDeletedTintColor(void) {
    NSInteger idx = [CLDSettings.shared integerForKey:@"deleted.color"];
    switch (idx) {
        case 1: return [CLDTheme colorFromHex:0xFF9F1C];
        case 2: return [CLDTheme colorFromHex:0xA78BFA];
        case 3: return [CLDTheme colorFromHex:0x38BDF8];
        case 4: return [CLDTheme colorFromHex:0x94A3B8];
        case 5: return CLDTheme.shared.accentBright ?: [CLDTheme colorFromHex:0xFF4D6D];
        default: return [CLDTheme colorFromHex:0xFF4D6D];
    }
}
static UIView *CLDDeletedMainBubble(UIView *cell) {
    id b = CLDSafeKV(cell, @"mainBubbleView");
    return [b isKindOfClass:UIView.class] ? (UIView *)b : nil;
}

@interface CLDGhostWeakBox : NSObject
@property (nonatomic, weak) UIView *view;
@end
@implementation CLDGhostWeakBox @end

static void CLDClearKeptDecor(UIView *cell) {
    CLDGhostWeakBox *box = objc_getAssociatedObject(cell, kDelBubbleKey);
    UIView *oldBubble = [box isKindOfClass:CLDGhostWeakBox.class] ? box.view : nil;
    if (oldBubble) oldBubble.alpha = 1.0;
    objc_setAssociatedObject(cell, kDelBubbleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    CAShapeLayer *oldLayer = objc_getAssociatedObject(cell, kDelLayerKey);
    if ([oldLayer isKindOfClass:CALayer.class]) [oldLayer removeFromSuperlayer];
    objc_setAssociatedObject(cell, kDelLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UIView *oldBadge = objc_getAssociatedObject(cell, kDelBadgeKey);
    if ([oldBadge isKindOfClass:UIView.class]) [oldBadge removeFromSuperview];
    objc_setAssociatedObject(cell, kDelBadgeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    cell.alpha = 1.0;
    objc_setAssociatedObject(cell, kDimmedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void CLDDimKept(UIView *cell) {
    BOOL kept = CLDKeepDeleted() && CLDIsKept(CLDKV(cell, @"message"));
    BOOL dimmed = objc_getAssociatedObject(cell, kDimmedKey) != nil;
    if (!kept) {
        if (dimmed) CLDClearKeptDecor(cell);
        return;
    }

    CGFloat targetAlpha = CLDDeletedAlpha();
    NSInteger style = CLDDeletedStyle();
    UIColor *tint = CLDDeletedTintColor();
    BOOL showBadge = CLDDeletedBadgeEnabled();

    UIView *bubble = CLDDeletedMainBubble(cell);
    CLDGhostWeakBox *prevBox = objc_getAssociatedObject(cell, kDelBubbleKey);
    UIView *prevBubble = [prevBox isKindOfClass:CLDGhostWeakBox.class] ? prevBox.view : nil;
    if (prevBubble && prevBubble != bubble) {
        prevBubble.alpha = 1.0;
    }
    if (bubble) {
        cell.alpha = 1.0;
        if (fabs(bubble.alpha - targetAlpha) > 0.01) bubble.alpha = targetAlpha;
        CLDGhostWeakBox *nb = [CLDGhostWeakBox new];
        nb.view = bubble;
        objc_setAssociatedObject(cell, kDelBubbleKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        objc_setAssociatedObject(cell, kDelBubbleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (fabs(cell.alpha - targetAlpha) > 0.01) cell.alpha = targetAlpha;
    }
    if (!dimmed) objc_setAssociatedObject(cell, kDimmedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // Style border / tint overlay on cell.layer (never clipped by bubble.masksToBounds or dimmed by bubble.alpha)
    CAShapeLayer *borderLayer = objc_getAssociatedObject(cell, kDelLayerKey);
    if (bubble && style > 0 && bubble.bounds.size.width > 12 && bubble.bounds.size.height > 12) {
        if (!borderLayer) {
            borderLayer = [CAShapeLayer layer];
            borderLayer.name = @"cld.deletedBorder";
            borderLayer.zPosition = 20;
            objc_setAssociatedObject(cell, kDelLayerKey, borderLayer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (borderLayer.superlayer != cell.layer) {
            [borderLayer removeFromSuperlayer];
            [cell.layer addSublayer:borderLayer];
        }
        CGRect bfCell = [bubble convertRect:bubble.bounds toView:cell];
        CGFloat cr = bubble.layer.cornerRadius > 2 ? bubble.layer.cornerRadius : 16.0;
        CGRect localRect = CGRectMake(0, 0, bfCell.size.width, bfCell.size.height);
        CGRect br = CGRectInset(localRect, 0.75, 0.75);
        UIBezierPath *bp = [UIBezierPath bezierPathWithRoundedRect:br cornerRadius:cr];
        borderLayer.frame = bfCell;
        borderLayer.path = bp.CGPath;
        borderLayer.strokeColor = [tint colorWithAlphaComponent:(style == 3 ? 0.95 : 0.80)].CGColor;
        borderLayer.lineWidth = (style == 1) ? 1.5 : 1.4;
        borderLayer.lineDashPattern = (style == 1) ? @[@5, @3.5] : nil;
        if (style == 2) {
            borderLayer.fillColor = [tint colorWithAlphaComponent:0.14].CGColor;
            borderLayer.shadowOpacity = 0.0;
            borderLayer.shadowPath = nil;
        } else if (style == 3) {
            borderLayer.fillColor = [tint colorWithAlphaComponent:0.10].CGColor;
            borderLayer.shadowColor = tint.CGColor;
            borderLayer.shadowRadius = 6.0;
            borderLayer.shadowOpacity = 0.55;
            borderLayer.shadowOffset = CGSizeZero;
            borderLayer.shadowPath = bp.CGPath;
        } else {
            borderLayer.fillColor = UIColor.clearColor.CGColor;
            borderLayer.shadowOpacity = 0.0;
            borderLayer.shadowPath = nil;
        }
    } else if (borderLayer) {
        [borderLayer removeFromSuperlayer];
        objc_setAssociatedObject(cell, kDelLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // Compact «Удалено» pill badge anchored at the bubble's top-right edge (fixed zPosition avoids layout loop)
    UIView *badge = objc_getAssociatedObject(cell, kDelBadgeKey);
    if (showBadge && bubble && bubble.bounds.size.width > 20 && bubble.bounds.size.height > 16) {
        NSString *labelStr = CLDDeletedLabelText();
        if (!badge) {
            badge = [UIView new];
            badge.userInteractionEnabled = NO;
            badge.layer.name = @"cld.deletedBadge";
            badge.layer.zPosition = 25;
            badge.layer.cornerRadius = 8.5;
            badge.layer.cornerCurve = kCACornerCurveContinuous;
            badge.layer.borderWidth = 0.8;
            UIImageSymbolConfiguration *icCfg = [UIImageSymbolConfiguration configurationWithPointSize:8.5 weight:UIImageSymbolWeightBold];
            UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"trash.slash.fill" withConfiguration:icCfg]];
            ic.tag = 101;
            ic.layer.name = @"cld.deletedIcon";
            ic.contentMode = UIViewContentModeScaleAspectFit;
            UILabel *lbl = [UILabel new];
            lbl.tag = 102;
            lbl.layer.name = @"cld.deletedLabel";
            lbl.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightBold];
            [badge addSubview:ic];
            [badge addSubview:lbl];
            [cell addSubview:badge];
            objc_setAssociatedObject(cell, kDelBadgeKey, badge, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (badge.superview != cell) [cell addSubview:badge];
        badge.backgroundColor = [CLDTheme colorFromHex:0x14171F alpha:0.90];
        badge.layer.borderColor = [tint colorWithAlphaComponent:0.65].CGColor;
        UIImageView *ic = (UIImageView *)[badge viewWithTag:101];
        UILabel *lbl = (UILabel *)[badge viewWithTag:102];
        ic.tintColor = tint;
        lbl.textColor = tint;
        if (![lbl.text isEqualToString:labelStr]) lbl.text = labelStr;
        CGSize textSz = [lbl sizeThatFits:CGSizeMake(140, 14)];
        CGFloat bw = ceil(6 + 10 + 3.5 + MIN(textSz.width, 130) + 6);
        CGFloat bh = 17.0;
        ic.frame = CGRectMake(5.5, (bh - 10.0) * 0.5, 10.0, 10.0);
        lbl.frame = CGRectMake(19.0, 0, bw - 24.5, bh);

        CGRect bf = [bubble convertRect:bubble.bounds toView:cell];
        CGFloat bx = CGRectGetMaxX(bf) - bw + 4.0;
        CGFloat by = CGRectGetMinY(bf) - 7.0;
        if (bx + bw > cell.bounds.size.width - 6.0) bx = cell.bounds.size.width - bw - 6.0;
        if (bx < 6.0) bx = 6.0;
        if (by < 2.0) by = 2.0;
        CGRect targetBadge = CGRectMake(bx, by, bw, bh);
        if (!CGRectEqualToRect(badge.frame, targetBadge)) badge.frame = targetBadge;
    } else if (badge) {
        [badge removeFromSuperview];
        objc_setAssociatedObject(cell, kDelBadgeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

%hook AWEIMMessageBaseCellView
- (void)configWithCellViewModel:(id)model {
    %orig;
    @try { CLDDimKept((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    @try { CLDDimKept((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// Unified wire-level TTNet Ghost filter for TikTok 48.0.0:
// Covers ALL 6 Ghost categories (read, typing, online, story, profile, views) even when TikTok 48.0.0
// Swift services bypass older ObjC manager selectors. Only rewrites the specific telemetry/receipt path
// to a benign non-existent path on the same host; never touches feed, messaging, or auth.
static BOOL CLDGhostShouldDropPath(NSString *lp, NSString **kindOut) {
    if (!lp.length) return NO;
    // 1) Video views
    if (CLDGhostFor(@"views")) {
        if ([lp containsString:@"/aweme/v1/aweme/stats"] ||
            [lp containsString:@"/aweme/v2/aweme/stats"] ||
            [lp containsString:@"/tiktok/v1/aweme/stats"] ||
            [lp containsString:@"/video/view_history"]) {
            if (kindOut) *kindOut = @"video view (TTNet)";
            return YES;
        }
    }
    // 2) Story views (exclude own-story viewer lists)
    if (CLDGhostFor(@"story")) {
        BOOL isList = [lp containsString:@"viewer"] || [lp containsString:@"/list"] || [lp containsString:@"fetch"] || [lp containsString:@"/get"];
        if (!isList && ([lp containsString:@"/story/view"] ||
            [lp containsString:@"/story/viewed"] ||
            [lp containsString:@"/story/mark_read"] ||
            [lp containsString:@"/story/play_report"])) {
            if (kindOut) *kindOut = @"story view (TTNet)";
            return YES;
        }
    }
    // 3) Profile visits (exclude own profile viewers list)
    if (CLDGhostFor(@"profile")) {
        BOOL isRecord = [lp containsString:@"/profile/viewer/record"] || [lp containsString:@"/profile_view/report"];
        BOOL isList = !isRecord && ([lp containsString:@"viewer"] || [lp containsString:@"/list"] || [lp containsString:@"fetch"] || [lp containsString:@"/get"]);
        if (isRecord || (!isList && ([lp containsString:@"/profile/view"] || [lp containsString:@"/user/profile/view"]))) {
            if (kindOut) *kindOut = @"profile visit (TTNet)";
            return YES;
        }
    }
    // 4) Online / activity status (only block reporting own presence, never fetching friends' status)
    if (CLDGhostFor(@"online")) {
        BOOL isFetch = [lp containsString:@"/get"] || [lp containsString:@"fetch"] || [lp containsString:@"/list"] || [lp containsString:@"query"];
        if ([lp containsString:@"/activity_status/report"] ||
            [lp containsString:@"/im/online/report"] ||
            (!isFetch && [lp containsString:@"/im/activity_status"])) {
            if (kindOut) *kindOut = @"online status (TTNet)";
            return YES;
        }
    }
    // 5) Typing indicator
    if (CLDGhostFor(@"typing")) {
        if ([lp containsString:@"/input_status"] ||
            [lp containsString:@"/im/typing"]) {
            if (kindOut) *kindOut = @"typing status (TTNet)";
            return YES;
        }
    }
    // 6) Message read receipts
    if (CLDGhostFor(@"read")) {
        if ([lp containsString:@"/mark_read"] ||
            [lp containsString:@"/mark_conversation_read"] ||
            [lp containsString:@"/read_receipt"] ||
            [lp containsString:@"/set_read_index"]) {
            if (kindOut) *kindOut = @"read receipt (TTNet)";
            return YES;
        }
    }
    return NO;
}

static os_unfair_lock gGhostFilterLock = OS_UNFAIR_LOCK_INIT;
static BOOL gGhostFilterInstalled = NO;
static void CLDInstallGhostNetworkFilter(void) {
    os_unfair_lock_lock(&gGhostFilterLock);
    BOOL already = gGhostFilterInstalled;
    os_unfair_lock_unlock(&gGhostFilterLock);
    if (already) return;
    SEL sAdd = NSSelectorFromString(@"addRequestFilterBlock:");
    id nm = nil;
    for (NSString *cn in @[@"TTNetworkManager", @"TTNetworkManagerChromium"]) {
        Class c = NSClassFromString(cn);
        if (!c) continue;
        for (NSString *sn in @[@"shareInstance", @"sharedInstance"]) {
            SEL sShare = NSSelectorFromString(sn);
            if ([c respondsToSelector:sShare]) {
                id cand = ((id (*)(id, SEL))objc_msgSend)(c, sShare);
                if ([cand respondsToSelector:sAdd]) { nm = cand; break; }
            }
        }
        if (nm) break;
    }
    if (!nm) return;
    os_unfair_lock_lock(&gGhostFilterLock);
    if (gGhostFilterInstalled) { os_unfair_lock_unlock(&gGhostFilterLock); return; }
    gGhostFilterInstalled = YES;
    os_unfair_lock_unlock(&gGhostFilterLock);
    SEL sGetCap = @selector(URL);
    SEL sSetCap = @selector(setURL:);
    SEL sGetLow = NSSelectorFromString(@"url");
    SEL sSetLow = NSSelectorFromString(@"setUrl:");
    void (^filter)(id) = ^(id req) {
        @try {
            if (!CLDGhostOn() || !req) return;
            id rawURL = nil;
            SEL setSel = NULL;
            if ([req respondsToSelector:sGetCap]) {
                rawURL = ((id (*)(id, SEL))objc_msgSend)(req, sGetCap);
                if ([req respondsToSelector:sSetCap]) setSel = sSetCap;
            }
            if (!rawURL && [req respondsToSelector:sGetLow]) {
                rawURL = ((id (*)(id, SEL))objc_msgSend)(req, sGetLow);
                if ([req respondsToSelector:sSetLow]) setSel = sSetLow;
            }
            BOOL isString = [rawURL isKindOfClass:NSString.class];
            NSURL *u = [rawURL isKindOfClass:NSURL.class] ? (NSURL *)rawURL : (isString ? [NSURL URLWithString:(NSString *)rawURL] : nil);
            if (!u || !u.path.length) return;
            NSString *lp = u.path.lowercaseString;
            NSString *kind = nil;
            if (!CLDGhostShouldDropPath(lp, &kind)) return;
            // Sinkhole dropped requests to non-routable loopback with scrubbed query/body/headers
            // so zero telemetry, identifiers, or mod path fingerprints ever leave the device.
            NSURL *sink = [NSURL URLWithString:@"https://127.0.0.1:1/"];
            if (sink && setSel) {
                id sinkVal = isString ? (id)sink.absoluteString : (id)sink;
                ((void (*)(id, SEL, id))objc_msgSend)(req, setSel, sinkVal);
                if ([req respondsToSelector:@selector(setHTTPBody:)]) {
                    @try { [req setHTTPBody:nil]; } @catch (__unused NSException *e) {}
                }
                if ([req respondsToSelector:@selector(setAllHTTPHeaderFields:)]) {
                    @try { [req setAllHTTPHeaderFields:@{}]; } @catch (__unused NSException *e) {}
                }
                CLDGhostNote(kind ?: @"ghost request");
            }
        } @catch (__unused NSException *e) {}
    };
    ((void (*)(id, SEL, id))objc_msgSend)(nm, sAdd, filter);
    CLDLog(@"ghost: unified TTNet filter installed (%@)", NSStringFromClass([nm class]));
}

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    // Only where all three are plain void methods (an unknown return type is left alone).
    Class up = objc_getClass("TIMMessageUpdater");
    BOOL voidAll = up != Nil;
    for (NSString *sel in @[@"permanentlyClearRecalledContentForMessageID:conversationID:",
                            @"p_permanentlyClearRecalledContentOnWriteQueue:conversationID:", @"scanAndCleanupRecalledMessages"]) {
        Method m = up ? class_getInstanceMethod(up, NSSelectorFromString(sel)) : NULL;
        const char *t = m ? method_getTypeEncoding(m) : NULL;
        if (!t || t[0] != 'v') voidAll = NO;
    }
    if (voidAll) %init(RecallCleanup);
    else CLDLog(@"deleted: no recall cleanup to stop in this TikTok");
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification
                                                    object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        CLDRelayoutMessageCells();
    }];
    CLDInstallGhostNetworkFilter();
    for (NSNumber *delay in @[@0.4, @1.8, @4.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            CLDInstallGhostNetworkFilter();
        });
    }
}
