// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Прочитать всё» (feature.readAll): a long press on the «Входящие» tab asks for confirmation,
// then reads everything with TikTok's own mark-read paths (class-dump 47.5.0):
//   notices  -[TTKNoticeUnreadCountManager markReadForFilter:(long long)] for every inbox filter
//            TikTok itself knows (its countService.inboxFilterGroupsDict / …Array) — the same
//            call TikTok makes when you open a filter; no filter number is guessed
//   chats    -[TIMMessageMarkAsReadOperator clientMarkAllConversationsAsReadWithSendToServer:YES]
//            (the IM SDK's own "read all"), else the conversation-list flow's
//            -markAllReadWithCompletion:; the ghost mode stands aside while this runs
//   badge    -[TTKInboxEntranceUnreadCountItem markReadAllCount]
// Nothing runs without the explicit long press + «Прочитать». Works on TikTok's tab button and
// on the M3 capsule's inbox item.
#import <UIKit/UIKit.h>
#import "CLDSafeKV.h"
#import "CLDLoc.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDSheet.h"
#import "CLDDownloadHUD.h"
#import "CLDDownloader.h"

extern void CLDGhostPause(double seconds);
extern id CLDGhostReadOperator(void);

static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

static BOOL CLDReadAllOn(void) { return [CLDSettings.shared boolForKey:@"feature.readAll"]; }

#pragma mark - TikTok's objects

// The conversation-list flow (Swift, called through its ObjC protocol): kept when TikTok uses it.
static os_unfair_lock gListFlowLock = OS_UNFAIR_LOCK_INIT;
static __weak id gListFlow;

static void CLDSetListFlow(id flow) {
    os_unfair_lock_lock(&gListFlowLock);
    gListFlow = flow;
    os_unfair_lock_unlock(&gListFlowLock);
}
static id CLDGetListFlow(void) {
    os_unfair_lock_lock(&gListFlowLock);
    id flow = gListFlow;
    os_unfair_lock_unlock(&gListFlowLock);
    return flow;
}

%hook TTKIMFlowConversationListFlowAdapter
- (id)makeDataControllerWithConfiguration:(id)configuration {
    CLDSetListFlow(self);
    return %orig;
}
- (void)firstWithConfiguration:(id)configuration completion:(id)completion {
    CLDSetListFlow(self);
    %orig;
}
- (void)globalUnreadCountWithCompletion:(id)completion {
    CLDSetListFlow(self);
    %orig;
}
%end

static id CLDShared(NSString *cls) {
    Class c = NSClassFromString(cls);
    SEL s = @selector(sharedInstance);
    return [c respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(c, s) : nil;
}

// Every inbox filter number TikTok has: keys of inboxFilterGroupsDict, and the filter types of
// inboxFilterGroupsArray (numbers or items with a `filterType`).
static NSOrderedSet<NSNumber *> *CLDNoticeFilters(id manager) {
    NSMutableOrderedSet<NSNumber *> *out = [NSMutableOrderedSet orderedSet];
    id service = CLDKV(manager, @"countService");
    id dict = CLDKV(service, @"inboxFilterGroupsDict");
    if ([dict isKindOfClass:NSDictionary.class]) {
        for (id k in (NSDictionary *)dict) {
            if ([k isKindOfClass:NSNumber.class]) [out addObject:k];
            else if ([k isKindOfClass:NSString.class] && [k length] && [[NSScanner scannerWithString:k] scanInteger:NULL])
                [out addObject:@([k integerValue])];
        }
    }
    id arr = CLDKV(service, @"inboxFilterGroupsArray");
    if ([arr isKindOfClass:NSArray.class]) {
        for (id o in (NSArray *)arr) {
            id f = [o isKindOfClass:NSNumber.class] ? o : CLDKV(o, @"filterType");
            if ([f isKindOfClass:NSNumber.class]) [out addObject:f];
        }
    }
    return out;
}

#pragma mark - read

static void CLDReadAllNow(void) {
    CLDGhostPause(8.0);
    NSMutableArray<NSString *> *done = [NSMutableArray array];

    // Notices (activity, followers, system…).
    id manager = CLDShared(@"TTKNoticeUnreadCountManager");
    SEL markFilter = @selector(markReadForFilter:);
    NSOrderedSet<NSNumber *> *filters = CLDNoticeFilters(manager);
    if (manager && [manager respondsToSelector:markFilter] && filters.count) {
        for (NSNumber *f in filters) {
            @try { ((void (*)(id, SEL, long long))objc_msgSend)(manager, markFilter, f.longLongValue); }
            @catch (__unused NSException *e) {}
        }
        [done addObject:[NSString stringWithFormat:CLDL(@"уведомления (%lu)"), (unsigned long)filters.count]];
    }

    // Every notice group with something unread (0.42, owner: «Активность» and «Новые
    // подписчики» stayed unread): TikTok's per-group read, the call its own lists make.
    id service = CLDKV(manager, @"countService");
    id groupsDict = CLDKV(service, @"countModelDict");
    SEL markGroup = @selector(markReadNotice:), unreadOf = @selector(getNoticeUnreadCountWithGroup:);
    if ([groupsDict isKindOfClass:NSDictionary.class] && [manager respondsToSelector:markGroup]) {
        int n = 0;
        for (id k in [(NSDictionary *)groupsDict allKeys]) {
            long long g = [k isKindOfClass:NSNumber.class] ? [k longLongValue]
                        : [k isKindOfClass:NSString.class] && [[NSScanner scannerWithString:k] scanLongLong:NULL] ? [k longLongValue] : -1;
            if (g < 0) continue;
            long long unread = 1;
            if ([service respondsToSelector:unreadOf])
                @try { unread = ((long long (*)(id, SEL, long long))objc_msgSend)(service, unreadOf, g); } @catch (__unused NSException *e) {}
            if (unread <= 0) continue;
            @try { ((void (*)(id, SEL, long long))objc_msgSend)(manager, markGroup, g); n++; } @catch (__unused NSException *e) {}
        }
        if (n) [done addObject:[NSString stringWithFormat:CLDL(@"группы уведомлений (%d)"), n]];
    }

    // 0.91 (owner: «прочитать всё должно читать и тех, кто подписался»): the inbox «entrances» — «Новые
    // подписчики», «Активность» and the like are separate rows with their own counters, read with
    // -[TTKNoticeUnreadCountManager markReadEntranceID:(long long) subEntranceKey:(NSString *)] (47.7),
    // the call TikTok makes when such a row is opened; every entrance model TikTok holds is read.
    id entranceDict = CLDKV(service, @"entranceCountModelDict");
    SEL markEntrance = NSSelectorFromString(@"markReadEntranceID:subEntranceKey:");
    if ([entranceDict isKindOfClass:NSDictionary.class] && [manager respondsToSelector:markEntrance]) {
        NSMutableArray *models = [NSMutableArray array];
        for (id v in [(NSDictionary *)entranceDict allValues]) {
            if ([v isKindOfClass:NSDictionary.class]) [models addObjectsFromArray:[(NSDictionary *)v allValues]];
            else if ([v isKindOfClass:NSArray.class]) [models addObjectsFromArray:v];
            else if (v) [models addObject:v];
        }
        int n = 0;
        NSMutableSet *seen = [NSMutableSet set];
        for (id m in models) {
            id eid = CLDKV(m, @"entranceID") ?: CLDKV(m, @"entranceId");
            if (![eid isKindOfClass:NSNumber.class]) continue;
            id sub = CLDKV(m, @"subEntranceKey");
            if (![sub isKindOfClass:NSString.class]) sub = nil;
            NSString *key = [NSString stringWithFormat:@"%@|%@", eid, sub ?: @""];
            if ([seen containsObject:key]) continue;
            [seen addObject:key];
            id unread = CLDKV(m, @"unreadCount");
            if ([unread isKindOfClass:NSNumber.class] && [unread longLongValue] <= 0) continue;
            @try { ((void (*)(id, SEL, long long, id))objc_msgSend)(manager, markEntrance, [eid longLongValue], sub); n++; }
            @catch (__unused NSException *e) {}
        }
        if (n) [done addObject:[NSString stringWithFormat:CLDL(@"разделы входящих (%d)"), n]];
    }
    // The cached «new followers» / activity notices TikTok preloads for those rows.
    for (NSString *cn in @[@"TTKInboxNewFollowersPreloadManager", @"TTKInboxActivityPreloadManager"]) {
        Class c = NSClassFromString(cn);
        id pm = [c respondsToSelector:@selector(sharedManager)] ? ((id (*)(id, SEL))objc_msgSend)(c, @selector(sharedManager)) : nil;
        SEL mr = NSSelectorFromString(@"markReadForCachedNoticeIfNeeded");
        if ([pm respondsToSelector:mr]) @try { ((void (*)(id, SEL))objc_msgSend)(pm, mr); } @catch (__unused NSException *e) {}
    }

    // 2.1.17 (owner: «прочитать всё не работает, не читает чаты»): the chats were read only through TikTok's read operator,
    // which the mod has only after a chat was opened in this launch (and «client mark… send to server» left some unread on
    // the server). Now every conversation with something unread is taken from TikTok's IM SDK
    // ([[IESIMIMSDKInstanceManager sharedInstance] currentSDK].sdkProxy -conversationsWithInboxes:) and read on the server
    // in one batch (-[AWEIMMessageAddedReadManager batchMarkConversationsAsReadWithConversationIDs:completion:]).
    {
        Class im = NSClassFromString(@"IESIMIMSDKInstanceManager");
        id mgr = [im respondsToSelector:@selector(sharedInstance)] ? ((id (*)(id, SEL))objc_msgSend)(im, @selector(sharedInstance)) : nil;
        id sdk = CLDKV(mgr, @"currentSDK");
        id proxy = CLDKV(sdk, @"sdkProxy");
        SEL list = NSSelectorFromString(@"conversationsWithInboxes:");
        NSMutableOrderedSet<NSString *> *ids = [NSMutableOrderedSet orderedSet];
        if ([proxy respondsToSelector:list]) {
            for (NSArray *boxes in @[@[@0], @[@0, @1, @2]]) {
                id all = nil;
                @try { all = ((id (*)(id, SEL, id))objc_msgSend)(proxy, list, boxes); } @catch (__unused NSException *e) {}
                if (![all isKindOfClass:NSArray.class]) continue;
                for (id c in (NSArray *)all) {
                    id cid = CLDKV(c, @"identifier") ?: CLDKV(c, @"conversationID") ?: CLDKV(c, @"conversationId");
                    id unread = CLDKV(c, @"unreadCount");
                    if ([cid isKindOfClass:NSString.class] && [cid length] && (![unread respondsToSelector:@selector(longLongValue)] || [unread longLongValue] > 0))
                        [ids addObject:cid];
                }
            }
        }
        Class rm = NSClassFromString(@"AWEIMMessageAddedReadManager");
        id reader = [rm respondsToSelector:@selector(sharedInstance)] ? ((id (*)(id, SEL))objc_msgSend)(rm, @selector(sharedInstance)) : nil;
        SEL batch = NSSelectorFromString(@"batchMarkConversationsAsReadWithConversationIDs:completion:");
        if (ids.count && [reader respondsToSelector:batch]) {
            @try {
                ((void (*)(id, SEL, id, id))objc_msgSend)(reader, batch, ids.array, ^{ CLDLog(@"read all: batch of chats read"); });
                [done addObject:[NSString stringWithFormat:CLDL(@"непрочитанные чаты (%lu)"), (unsigned long)ids.count]];
            } @catch (__unused NSException *e) {}
        }
        CLDLog(@"read all: IM sdk %d proxy %d · unread chats %lu · batch reader %d", sdk != nil, proxy != nil, (unsigned long)ids.count, reader != nil);
    }

    // Chats.
    id op = CLDGhostReadOperator();
    SEL allSel = NSSelectorFromString(@"clientMarkAllConversationsAsReadWithSendToServer:");
    SEL flowSel = NSSelectorFromString(@"markAllReadWithCompletion:");
    id flow = CLDGetListFlow();
    if (op && [op respondsToSelector:allSel]) {
        long long n = 0;
        @try { n = ((long long (*)(id, SEL, BOOL))objc_msgSend)(op, allSel, YES); } @catch (__unused NSException *e) {}
        [done addObject:[NSString stringWithFormat:CLDL(@"чаты (%lld)"), n]];
    } else if (flow && [flow respondsToSelector:flowSel]) {
        @try {
            ((void (*)(id, SEL, id))objc_msgSend)(flow, flowSel, ^{ CLDLog(@"read all: chat list flow finished"); });
            [done addObject:CLDL(@"чаты")];
        } @catch (__unused NSException *e) {}
    }

    // The tab's badge.
    id entrance = CLDShared(@"TTKInboxEntranceUnreadCountItem");
    if ([entrance respondsToSelector:@selector(markReadAllCount)]) {
        @try { ((void (*)(id, SEL))objc_msgSend)(entrance, @selector(markReadAllCount)); [done addObject:CLDL(@"значок")]; }
        @catch (__unused NSException *e) {}
    }

    CLDLog(@"read all: entrances=%lu", (unsigned long)([CLDKV(service, @"entranceCountModelDict") isKindOfClass:NSDictionary.class] ? [CLDKV(service, @"entranceCountModelDict") count] : 0));
    CLDLog(@"read all: notices manager=%d filters=%@ · read operator=%d list flow=%d · done: %@",
           manager != nil, [filters.array componentsJoinedByString:@","], op != nil, flow != nil,
           [done componentsJoinedByString:@", "]);
    CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
    if (done.count) [hud finishWithTitle:CLDL(@"Всё прочитано") subtitle:[done componentsJoinedByString:@" · "]];
    else [hud failWithTitle:CLDL(@"TikTok ещё не загрузил входящие — откройте их и повторите")];
}

static void CLDAskReadAll(void) {
    UIViewController *top = [CLDDownloader topViewController];
    if (!top || !CLDReadAllOn()) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [CLDSheet showConfirmFrom:top title:CLDL(@"Прочитать все?")
                      message:CLDL(@"Число на кнопке пропадёт и вернётся, когда придёт что-то новое.")
                 confirmTitle:CLDL(@"Прочитать") cancelTitle:CLDL(@"Отмена") onConfirm:^{
        CLDLog(@"read all: confirmed");
        // After the sheet is gone: the HUD goes to the key window, which the closing sheet
        // still covered (owner 0.42, M3 bar: «ничего не происходит»).
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            @try { CLDReadAllNow(); } @catch (NSException *e) { CLDLog(@"read all failed: %@", e.reason); }
        });
    }];
}

#pragma mark - long press on the inbox tab

@interface CLDReadAllPress : NSObject
@end
@implementation CLDReadAllPress
+ (instancetype)shared {
    static CLDReadAllPress *p;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ p = [CLDReadAllPress new]; });
    return p;
}
- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) CLDAskReadAll();
}
@end

static const void *kPressKey = &kPressKey;   // our recogniser on a tab view

static NSString *CLDTabTitleOf(UIView *btn) {
    id l = CLDKV(CLDKV(btn, @"contentView"), @"textLabel");
    NSString *t = [l isKindOfClass:UILabel.class] ? ((UILabel *)l).text : nil;
    if (!t.length && [btn isKindOfClass:UIButton.class]) t = ((UIButton *)btn).titleLabel.text;
    if (!t.length) {
        for (UIView *s in btn.subviews)
            for (UIView *x in s.subviews)
                if ([x isKindOfClass:UILabel.class] && ((UILabel *)x).text.length > 2) { t = ((UILabel *)x).text; break; }
    }
    return t.lowercaseString ?: @"";
}

static BOOL CLDIsInboxTab(UIView *btn) {
    NSString *t = CLDTabTitleOf(btn);
    return [t hasPrefix:@"вход"] || [t hasPrefix:@"inbox"];
}

// Any label text inside, depth-first (the system tab buttons nest their title deeper).
static NSString *CLDDeepTitle(UIView *v, int depth) {
    if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length > 2) return ((UILabel *)v).text;
    if (depth <= 0) return nil;
    for (UIView *s in v.subviews) { NSString *t = CLDDeepTitle(s, depth - 1); if (t) return t; }
    return nil;
}

static void CLDSetPress(UIView *v, BOOL on) {
    UILongPressGestureRecognizer *lp = objc_getAssociatedObject(v, kPressKey);
    if (!lp) {
        if (!on) return;
        lp = [[UILongPressGestureRecognizer alloc] initWithTarget:CLDReadAllPress.shared action:@selector(pressed:)];
        lp.minimumPressDuration = 0.5;
        [v addGestureRecognizer:lp];
        objc_setAssociatedObject(v, kPressKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    lp.enabled = on;
}

static void CLDReadAllAttach(UIView *bar) {
    BOOL on = CLDReadAllOn();
    static Class itemCls;
    if (!itemCls) itemCls = NSClassFromString(@"CLDM3Item");
    for (UIView *v in bar.subviews) {
        NSString *n = NSStringFromClass(v.class);
        if ([n containsString:@"TabBarButton"] && ![n containsString:@"Plus"] && CLDIsInboxTab(v)) CLDSetPress(v, on);
        // The M3 capsule: its items sit over TikTok's (invisible) buttons and take the touches.
        for (UIView *it in v.subviews) {
            if (!itemCls || ![it isKindOfClass:itemCls]) continue;
            UIView *src = CLDKV(it, @"source");
            if ([src isKindOfClass:UIView.class] && CLDIsInboxTab(src)) CLDSetPress(it, on);
        }
    }
}

%hook TTKTabBar
- (void)layoutSubviews {
    %orig;
    @try { CLDReadAllAttach((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// The system (iOS 26 «Liquid Glass») tab bar TikTok shows with the M3 bar off: _UITabButton
// views inside TTKFakeTabBar (owner 0.42: no long press there at all).
static void CLDReadAllAttachSystem(UIView *root, int depth) {
    static Class tabBtn;
    if (!tabBtn) tabBtn = NSClassFromString(@"_UITabButton");
    if (tabBtn && [root isKindOfClass:tabBtn]) {
        NSString *t = (CLDDeepTitle(root, 5) ?: root.accessibilityLabel ?: @"").lowercaseString;
        if ([t hasPrefix:@"вход"] || [t hasPrefix:@"inbox"]) CLDSetPress(root, CLDReadAllOn());
        return;
    }
    if (depth <= 0) return;
    for (UIView *s in root.subviews) CLDReadAllAttachSystem(s, depth - 1);
}

%hook TTKFakeTabBar
- (void)layoutSubviews {
    %orig;
    @try { CLDReadAllAttachSystem((UIView *)self, 6); } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
