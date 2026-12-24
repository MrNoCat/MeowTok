// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Скрытие интерфейса» (0.93, owner: «скрыть tako, скрывать разделы в верхнем таббаре, не ломая интерфейс;
// в настройках — минималистичное превью с анимацией, как будет выглядеть»).
//
//  hide.tako        TikTok's Tako (AI assistant) button on the feed: kept hidden while on.
//  hide.topTabs     titles (lowercased) of the top feed tabs to hide, plus "live" / "search" for the corner icons.
//  hide.topTabs.known  every title TikTok has shown (for the list in the menu).
//
// The top bar (0.97): a hidden tab is taken out of TikTok's own final tab list, so the bar, the pages and
// the indicator are TikTok's layout of the remaining tabs (see below). «Рекомендации» / «For You» can never
// be hidden, so the feed always has a tab.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"

static NSString * const kHideTako = @"hide.tako";
static NSString * const kHideTabs = @"hide.topTabs";
static NSString * const kKnownTabs = @"hide.topTabs.known";

static BOOL CLDHideTakoOn(void) { return [CLDSettings.shared boolForKey:kHideTako]; }

static NSSet<NSString *> *CLDHiddenTabs(void) {
    id a = [CLDSettings.shared objectForKey:kHideTabs];
    return [a isKindOfClass:NSArray.class] ? [NSSet setWithArray:a] : [NSSet set];
}

static BOOL CLDIsHomeTab(NSString *t) {
    t = t.lowercaseString;
    return [t hasPrefix:@"рекоменд"] || [t isEqualToString:@"for you"] || [t hasPrefix:@"для вас"] || [t hasPrefix:@"рэкамендацыі"] || [t hasPrefix:@"рекомендац"];
}

static NSString *CLDItemTitle(UIView *item) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:item];
    for (int n = 0; q.count && n < 40; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) return ((UILabel *)v).text;
        [q addObjectsFromArray:v.subviews];
    }
    return item.accessibilityLabel;
}

static void CLDRememberTab(NSString *title) {
    if (!title.length || CLDIsHomeTab(title)) return;
    NSString *t = title.lowercaseString;
    NSArray *known = [CLDSettings.shared objectForKey:kKnownTabs];
    if (![known isKindOfClass:NSArray.class]) known = @[];
    if ([known containsObject:t]) return;
    [CLDSettings.shared setObject:[known arrayByAddingObject:t] forKey:kKnownTabs];
}

// Titles for the menu: the tabs TikTok has shown (first letter capitalised), then the two corner icons.
NSArray<NSString *> *CLDTopTabsKnown(void) {
    NSArray *known = [CLDSettings.shared objectForKey:kKnownTabs];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *t in [known isKindOfClass:NSArray.class] ? known : @[]) [out addObject:t];
    if (![out containsObject:@"live"]) [out insertObject:@"live" atIndex:0];
    if (![out containsObject:@"search"]) [out addObject:@"search"];
    return out;
}

static NSArray<UIView *> *CLDTabItems(UIView *control) {
    id list = CLDSafeKV(control, @"itemList");
    NSMutableArray<UIView *> *items = [NSMutableArray array];
    if ([list isKindOfClass:NSArray.class])
        for (id v in list) if ([v isKindOfClass:UIView.class]) [items addObject:v];
    return items;
}

#pragma mark - top bar: hidden tabs leave TikTok's own tab list

// 0.97 (owner: «верхний таббар съезжает, капсула неправильная — просто убирать скрытый раздел, таббар сам
// подстраивается»). Before, the items were moved by hand after TikTok's layout and the indicator was dragged
// after them — that drifted. Now a hidden tab is dropped from TikTok's final tab list
// (TTKMultiTabChannelManager), so TikTok builds the bar, the pages and the indicator for the remaining tabs
// itself. Both final lists (tab IDs and their entrance results) lose the same positions; when the two lists
// do not line up one-to-one nothing is dropped (the tab simply stays), never a mismatch between them.
// Tabs are known by title in the menu; the title → tab ID map is learned from the bar (item i ↔ ID i).

static NSString * const kTabKeys = @"hide.topTabs.keys";   // { lowercased title : TikTok tab ID }

@interface TTKMultiTabChannelManager : NSObject
- (id)p_finalTabsArrayAfterTabEnable;
- (id)p_finalTabsEntranceResultArrayAfterTabEnable;
- (id)finalTabsArray;
- (BOOL)refreshFinalTabs;
- (id)feedContainerDelegate;
@end

static NSHashTable *gManagers;      // weak: every live channel manager
static os_unfair_lock gManagersLock = OS_UNFAIR_LOCK_INIT;
static __thread int gBypass;        // >0: the hooks return TikTok's list untouched (used for the cross-check)

static NSString *CLDTabKey(id e) {
    if ([e isKindOfClass:NSString.class]) return e;
    if ([e isKindOfClass:NSNumber.class]) return [e stringValue];
    for (NSString *sel in @[@"topTabKey", @"itemKey", @"identifier", @"tabID", @"channelID"]) {
        id v = CLDSafeKV(e, sel);
        if ([v isKindOfClass:NSString.class] && [v length]) return v;
        if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    }
    return nil;
}

static NSSet<NSString *> *CLDHiddenKeys(void) {
    NSSet *titles = CLDHiddenTabs();
    if (!titles.count) return nil;
    NSDictionary *map = [CLDSettings.shared objectForKey:kTabKeys];
    if (![map isKindOfClass:NSDictionary.class]) return nil;
    NSMutableSet *keys = [NSMutableSet set];
    for (NSString *t in titles) {
        if (CLDIsHomeTab(t)) continue;
        id k = map[t];
        if ([k isKindOfClass:NSString.class] && [k length]) [keys addObject:k];
    }
    return keys.count ? keys : nil;
}

// Positions of hidden tabs in TikTok's (unfiltered) ID list.
static NSIndexSet *CLDDropIndexes(NSArray *ids, NSSet *hidden) {
    NSMutableIndexSet *drop = [NSMutableIndexSet indexSet];
    [ids enumerateObjectsUsingBlock:^(id e, NSUInteger i, __unused BOOL *stop) {
        NSString *k = CLDTabKey(e);
        if (k && [hidden containsObject:k]) [drop addIndex:i];
    }];
    if (drop.count >= ids.count) return nil;   // never an empty bar
    return drop.count ? drop : nil;
}

static void CLDLogOnce(NSString *what) {
    if (!what) return;
    @synchronized(CLDSettings.class) {
        static NSMutableSet *said;
        if (!said) said = [NSMutableSet set];
        if ([said containsObject:what]) return;
        [said addObject:what];
    }
    CLDLog(@"[hideui] %@", what);
}

// The tab item's own title / key (TikTokFeedTabItemControl.title / .tabKey), falling back to its label.
static NSString *CLDItemKey(UIView *item) {
    id k = CLDSafeKV(item, @"tabKey");
    return [k isKindOfClass:NSString.class] && [k length] ? k : nil;
}
static NSString *CLDItemName(UIView *item) {
    id t = CLDSafeKV(item, @"title");
    return [t isKindOfClass:NSString.class] && [t length] ? t : CLDItemTitle(item);
}
static BOOL CLDItemIsHidden(UIView *item, NSSet *hidden) {
    if (!hidden.count) return NO;
    NSString *t = CLDItemName(item).lowercaseString;
    return t.length && !CLDIsHomeTab(t) && [hidden containsObject:t];
}

// 0.98: title → key comes straight from every item (TikTokFeedTabItemControl.tabKey); 0.97 matched item i with
// final-list entry i, which never happened when TikTok served the bar from its cache (the map stayed empty and
// nothing was hidden — owner: «скрытие интерфейса не работает»).
static void CLDLearnTabKeys(NSArray<UIView *> *items) {
    NSDictionary *old = [CLDSettings.shared objectForKey:kTabKeys];
    NSMutableDictionary *map = [old isKindOfClass:NSDictionary.class] ? [old mutableCopy] : [NSMutableDictionary dictionary];
    BOOL changed = NO;
    for (UIView *it in items) {
        NSString *t = CLDItemName(it).lowercaseString, *k = CLDItemKey(it);
        if (!t.length || !k.length || [map[t] isEqual:k]) continue;
        map[t] = k; changed = YES;
    }
    if (changed) {
        [CLDSettings.shared setObject:map forKey:kTabKeys];
        CLDLog(@"[hideui] tab keys %@", map);
    }
}

// What the bar looks like vs. what is hidden — once per change, so a log shows exactly why a tab stayed.
static void CLDLogBar(NSArray<UIView *> *items, NSSet *hidden) {
    static NSString *last;
    NSMutableArray *parts = [NSMutableArray array];
    for (UIView *it in items) [parts addObject:[NSString stringWithFormat:@"%@=%@%@", CLDItemName(it), CLDItemKey(it) ?: @"?", CLDItemIsHidden(it, hidden) ? @"(hidden)" : @""]];
    NSString *line = [NSString stringWithFormat:@"bar [%@] hide %@", [parts componentsJoinedByString:@", "], hidden.allObjects];
    if ([line isEqualToString:last]) return;
    last = line;
    CLDLog(@"[hideui] %@", line);
}

// A swipe that lands on a hidden tab's page goes on to the next visible tab the same way (only needed when the
// tab could not be taken out of TikTok's list and is merely collapsed in the bar).
static NSInteger gLastIndex = -1;
static void CLDSkipHidden(UIView *control, NSInteger index) {
    NSArray<UIView *> *items = CLDTabItems(control);
    NSSet *hidden = CLDHiddenTabs();
    if (index < 0 || index >= (NSInteger)items.count || !hidden.count) { gLastIndex = index; return; }
    NSInteger from = gLastIndex;
    gLastIndex = index;
    if (!CLDItemIsHidden(items[(NSUInteger)index], hidden)) return;
    NSInteger dir = from >= 0 && from > index ? -1 : 1;
    NSInteger j = index + dir;
    while (j >= 0 && j < (NSInteger)items.count && CLDItemIsHidden(items[(NSUInteger)j], hidden)) j += dir;
    if (j < 0 || j >= (NSInteger)items.count) {
        j = index - dir;
        while (j >= 0 && j < (NSInteger)items.count && CLDItemIsHidden(items[(NSUInteger)j], hidden)) j -= dir;
    }
    if (j < 0 || j >= (NSInteger)items.count) return;
    UIView *target = items[(NSUInteger)j];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([target isKindOfClass:UIControl.class]) [(UIControl *)target sendActionsForControlEvents:UIControlEventTouchUpInside];
    });
}

static const void *kCollapsedKey = &kCollapsedKey;

%group HideTabs
%hook TTKMultiTabChannelManager
- (id)p_finalTabsArrayAfterTabEnable {
    id ids = %orig;
    @try {
        os_unfair_lock_lock(&gManagersLock);
        if (!gManagers) gManagers = [NSHashTable weakObjectsHashTable];
        [gManagers addObject:self];
        os_unfair_lock_unlock(&gManagersLock);
        if (gBypass || ![ids isKindOfClass:NSArray.class]) return ids;
        if ([ids count]) CLDLogOnce([NSString stringWithFormat:@"final tabs: %@ entries, first %@ → key %@", @([ids count]),
                                     NSStringFromClass([[ids firstObject] class]), CLDTabKey([ids firstObject]) ?: @"?"]);
        NSSet *hidden = CLDHiddenKeys();
        NSIndexSet *drop = hidden ? CLDDropIndexes(ids, hidden) : nil;
        if (!drop) return ids;
        gBypass++;
        id ent = nil;
        @try { ent = [self p_finalTabsEntranceResultArrayAfterTabEnable]; } @finally { gBypass--; }
        if (ent && !([ent isKindOfClass:NSArray.class] && [ent count] == [ids count])) {
            CLDLogOnce([NSString stringWithFormat:@"lists differ (%@ ids, %@) — collapsing in the bar instead", @([ids count]), NSStringFromClass([ent class])]);
            return ids;
        }
        CLDLogOnce([NSString stringWithFormat:@"dropping %@ of %@ tabs from TikTok's list", @(drop.count), @([ids count])]);
        NSMutableArray *out = [ids mutableCopy];
        [out removeObjectsAtIndexes:drop];
        return out;
    } @catch (__unused NSException *e) {}
    return ids;
}
- (id)p_finalTabsEntranceResultArrayAfterTabEnable {
    id ent = %orig;
    @try {
        if (gBypass || ![ent isKindOfClass:NSArray.class]) return ent;
        NSSet *hidden = CLDHiddenKeys();
        if (!hidden) return ent;
        gBypass++;
        id ids = nil;
        @try { ids = [self p_finalTabsArrayAfterTabEnable]; } @finally { gBypass--; }
        if (![ids isKindOfClass:NSArray.class] || [ids count] != [ent count]) return ent;
        NSIndexSet *drop = CLDDropIndexes(ids, hidden);
        if (!drop) return ent;
        NSMutableArray *out = [ent mutableCopy];
        [out removeObjectsAtIndexes:drop];
        return out;
    } @catch (__unused NSException *e) {}
    return ent;
}
%end

%hook TikTokFeedTabControl
// Fallback when the tab is still in TikTok's list: TikTok measures it as zero wide, so ITS layout closes the row
// and its indicator follows the real frames — nothing of ours moves items around (the 0.93 drift).
- (CGSize)p_tabItemSizeWithTabItem:(id)item fontSize:(unsigned long long)size contentEdgeInsets:(UIEdgeInsets)insets widthPercent:(double)percent {
    CGSize s = %orig;
    @try {
        if ([item isKindOfClass:UIView.class] && CLDItemIsHidden((UIView *)item, CLDHiddenTabs())) return CGSizeMake(0, s.height);
    } @catch (__unused NSException *e) {}
    return s;
}
- (void)layoutSubviews {
    %orig;
    @try {
        NSArray<UIView *> *items = CLDTabItems((UIView *)self);
        NSSet *hidden = CLDHiddenTabs();
        for (UIView *it in items) {
            CLDRememberTab(CLDItemName(it));
            BOOL hide = CLDItemIsHidden(it, hidden);
            BOOL was = [objc_getAssociatedObject(it, kCollapsedKey) boolValue];
            if (hide) {
                if (it.alpha != 0) it.alpha = 0;
                it.userInteractionEnabled = NO;
                if (!was) objc_setAssociatedObject(it, kCollapsedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            } else if (was) {
                it.alpha = 1;
                it.userInteractionEnabled = YES;
                objc_setAssociatedObject(it, kCollapsedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        CLDLearnTabKeys(items);
        if (hidden.count) CLDLogBar(items, hidden);
    } @catch (__unused NSException *e) {}
}
- (void)selectedItemAtIndex:(NSInteger)index transitionType:(NSInteger)type completion:(id)completion {
    %orig;
    @try { CLDSkipHidden((UIView *)self, index); } @catch (__unused NSException *e) {}
}
%end

// 0.106 (owner: «пофикси скрытие верхних вкладок»): a collapsed tab came back — TikTok's own selection / colour
// animations set the item's alpha again after our layout pass. A hidden tab's item stays at alpha 0, whoever asks.
%hook TikTokFeedTabItemControl
- (void)setAlpha:(CGFloat)a {
    @try { if (a > 0 && CLDItemIsHidden((UIView *)self, CLDHiddenTabs())) a = 0; } @catch (__unused NSException *e) {}
    %orig(a);
}
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        BOOL hide = CLDItemIsHidden(me, CLDHiddenTabs());
        BOOL was = [objc_getAssociatedObject(me, kCollapsedKey) boolValue];
        if (hide) {
            if (me.alpha != 0) me.alpha = 0;
            me.userInteractionEnabled = NO;
            if (!was) objc_setAssociatedObject(me, kCollapsedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (was) {
            me.alpha = 1;
            me.userInteractionEnabled = YES;
            objc_setAssociatedObject(me, kCollapsedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    } @catch (__unused NSException *e) {}
}
%end

// The corner icons (LIVE on the left, search on the right).
// 2.1.1 (owner: «эфиры в верхней строке при скрытии то появляются, то снова пропадают»): as with the tabs (0.106),
// TikTok's own fade animations set the corner's alpha back between our layout passes. The decision is kept on the
// view and every later alpha TikTok asks for is held at 0.
static const void *kCornerHiddenKey = &kCornerHiddenKey;
%hook TTKFeedTabCornerItemView
- (void)setAlpha:(CGFloat)a {
    if (a > 0 && [objc_getAssociatedObject(self, kCornerHiddenKey) boolValue]) a = 0;
    %orig(a);
}
- (void)setHidden:(BOOL)h {
    %orig(h || [objc_getAssociatedObject(self, kCornerHiddenKey) boolValue]);
}
- (void)layoutSubviews {
    %orig;
    @try {
        NSSet *h = CLDHiddenTabs();
        UIView *me = (UIView *)self;
        BOOL live = NO, search = NO, tako = NO;
        // 0.106 (owner: «пофикси скрытие Tako»): in 47.7 Tako also sits in a CORNER of the top bar (FeedTabCornerTakoItem,
        // beside LIVE / search) — only the old feed button was hidden. Any corner holding a Tako view goes with «Скрыть Tako».
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:me.subviews];
        for (int k = 0; q.count && k < 60; k++) {
            UIView *s = q.firstObject; [q removeObjectAtIndex:0];
            NSString *n = NSStringFromClass(s.class);
            if ([n containsString:@"Live"]) live = YES;
            if ([n containsString:@"Search"]) search = YES;
            if ([n rangeOfString:@"Tako" options:NSCaseInsensitiveSearch].location != NSNotFound) tako = YES;
            [q addObjectsFromArray:s.subviews];
        }
        if (!tako) {
            if ((me.accessibilityLabel && [me.accessibilityLabel rangeOfString:@"tako" options:NSCaseInsensitiveSearch].location != NSNotFound) ||
                (me.accessibilityIdentifier && [me.accessibilityIdentifier rangeOfString:@"tako" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
                tako = YES;
            }
        }
        BOOL hide = (live && [h containsObject:@"live"]) || (search && [h containsObject:@"search"]) || (tako && CLDHideTakoOn());
        BOOL was = [objc_getAssociatedObject(me, kCornerHiddenKey) boolValue];
        objc_setAssociatedObject(me, kCornerHiddenKey, hide ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (hide && me.alpha != 0) me.alpha = 0;
        else if (!hide && was) { me.alpha = 1; me.hidden = NO; }
        me.userInteractionEnabled = !hide;
    } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - Tako

// 2.1.1 (owner: «скрытие тако не работает: должно скрывать его во всём TikTok»): every view whose class is Tako's
// (the TikTokTakoImpl module, or an entry point named …Tako… in another module: feed corner, right rail, search,
// comments) is hidden wherever it appears. The answer is cached per class — this runs on every view.
static BOOL CLDIsTakoClass(Class cls) {
    if (!cls) return NO;
    static NSMapTable<Class, NSNumber *> *cache;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    os_unfair_lock_lock(&lock);
    if (!cache) cache = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality valueOptions:NSPointerFunctionsStrongMemory];
    NSNumber *v = [cache objectForKey:cls];
    os_unfair_lock_unlock(&lock);
    if (v) return v.boolValue;
    const char *n = class_getName(cls);
    BOOL tako = n && (strcasestr(n, "tako") != NULL) && !strstr(n, "CLD");
    os_unfair_lock_lock(&lock);
    [cache setObject:@(tako) forKey:cls];
    os_unfair_lock_unlock(&lock);
    return tako;
}

static const void *kTakoHiddenKey = &kTakoHiddenKey;

// Tako's guide pop-ups and tips over the feed («спроси Tako») go with it.
%group HideTakoTips
%hook UIView
- (void)didMoveToWindow {
    %orig;
    if (!CLDHideTakoOn() || !((UIView *)self).window) return;
    static Class a, b, c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = objc_getClass("_TtC14TikTokTakoImpl22TakoEntranceGuidePopup");
        b = objc_getClass("_TtC14TikTokTakoImpl25TakoEntranceGuideTipsView");
        c = objc_getClass("_TtC14TikTokTakoImpl21TakoShortcutGuideView");
    });
    if ((a && [self isKindOfClass:a]) || (b && [self isKindOfClass:b]) || (c && [self isKindOfClass:c]) || CLDIsTakoClass(object_getClass(self))) {
        UIView *me = (UIView *)self;
        objc_setAssociatedObject(me, kTakoHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        me.hidden = YES;
        me.userInteractionEnabled = NO;
    }
}
// TikTok shows its entry points again on its own (setHidden:NO): a Tako view stays hidden while the switch is on.
- (void)setHidden:(BOOL)h {
    if (!h && CLDHideTakoOn() && CLDIsTakoClass(object_getClass(self))) {
        objc_setAssociatedObject(self, kTakoHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        h = YES;
    }
    %orig(h);
}
%end
%end

static BOOL CLDIsTakoChat(id chat) {
    if (!chat) return NO;
    id botV = CLDSafeKV(chat, @"isBotChat");
    BOOL bot = [botV respondsToSelector:@selector(boolValue)] && [botV boolValue];
    id n = CLDSafeKV(chat, @"name");
    NSString *name = [n isKindOfClass:NSString.class] ? n : nil;
    if (!name) {
        id u = CLDSafeKV(chat, @"peerUser");
        id nn = CLDSafeKV(u, @"nickname");
        if ([nn isKindOfClass:NSString.class]) name = nn;
    }
    return bot && name && [name rangeOfString:@"tako" options:NSCaseInsensitiveSearch].location != NSNotFound;
}
// 2.1.4 (owner: «фильтры Входящих»): group chats can be left out of the inbox too (inbox.hideGroups).
static BOOL CLDIsGroupChat(id chat) {
    if (!chat) return NO;
    for (NSString *k in @[@"isGroupChat", @"isGroup"]) {
        id v = CLDSafeKV(chat, k);
        if ([v respondsToSelector:@selector(boolValue)] && [v boolValue]) return YES;
    }
    return NO;
}
static id CLDWithoutTako(id list) {
    BOOL groups = [CLDSettings.shared boolForKey:@"inbox.hideGroups"];
    if ((!CLDHideTakoOn() && !groups) || ![list isKindOfClass:NSArray.class]) return list;
    NSIndexSet *idx = [(NSArray *)list indexesOfObjectsPassingTest:^BOOL(id o, __unused NSUInteger i, __unused BOOL *st) {
        return (CLDHideTakoOn() && CLDIsTakoChat(o)) || (groups && CLDIsGroupChat(o));
    }];
    if (!idx.count) return list;
    NSMutableArray *m = [list mutableCopy];
    [m removeObjectsAtIndexes:idx];
    CLDLogOnce(@"Tako chat left out of the inbox");
    return m;
}
%group HideTakoInbox
%hook AWEIMInboxDataManager
- (id)getChatModelsWithPageID:(id)pid { return CLDWithoutTako(%orig); }
- (id)getGeneralPageChatModels { return CLDWithoutTako(%orig); }
- (id)getAllChatModelsWithType:(long long)type { return CLDWithoutTako(%orig); }
- (id)getRecentChatModelsWithLimitCount:(long long)count { return CLDWithoutTako(%orig); }
%end
%hook AWEIMInboxChatCollectionViewCell
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        static const void *kCLDTakoHiddenKey = &kCLDTakoHiddenKey;
        BOOL tako = CLDHideTakoOn() && CLDIsTakoChat(CLDSafeKV(self, @"chat"));
        if (tako) {
            objc_setAssociatedObject(me, kCLDTakoHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!me.hidden) me.hidden = YES;
            me.userInteractionEnabled = NO;
        } else if (objc_getAssociatedObject(me, kCLDTakoHiddenKey)) {
            objc_setAssociatedObject(me, kCLDTakoHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            me.hidden = NO;
            me.userInteractionEnabled = YES;
        }
    } @catch (__unused NSException *e) {}
}
%end
%end

%group HideTako
%hook TTKFeedTakoEntranceButton
- (void)setHidden:(BOOL)hidden { %orig(CLDHideTakoOn() ? YES : hidden); }
- (void)didMoveToWindow { %orig; if (CLDHideTakoOn()) ((UIView *)self).hidden = YES; }
- (void)layoutSubviews { %orig; if (CLDHideTakoOn() && !((UIView *)self).hidden) ((UIView *)self).hidden = YES; }
%end
%end

#pragma mark - animated mini previews for the menu

// The top bar in miniature: a chip per visible tab, the selection pill flowing between them (hidden tabs
// fade out of the row, the rest close up).
UIView *CLDTopTabsPreview(void) {
    CLDTheme *t = CLDTheme.shared;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 62, 26)];
    v.userInteractionEnabled = NO;
    NSSet *hidden = CLDHiddenTabs();
    NSArray *known = CLDTopTabsKnown();
    NSInteger shown = 1;   // «Рекомендации» always
    for (NSString *k in known) if (![k isEqualToString:@"live"] && ![k isEqualToString:@"search"] && ![hidden containsObject:k]) shown++;
    shown = MAX(1, MIN(shown, 4));
    CGFloat w = 11, gap = 3, total = shown * w + (shown - 1) * gap, x0 = (62 - total) / 2;
    CALayer *pill = [CALayer layer];
    pill.backgroundColor = [t.accentBright colorWithAlphaComponent:0.35].CGColor;
    pill.cornerRadius = 4;
    pill.frame = CGRectMake(x0 - 2, 9, w + 4, 8);
    [v.layer addSublayer:pill];
    for (NSInteger i = 0; i < shown; i++) {
        CALayer *c = [CALayer layer];
        c.backgroundColor = [t.textMuted colorWithAlphaComponent:0.6].CGColor;
        c.cornerRadius = 1.5;
        c.frame = CGRectMake(x0 + i * (w + gap), 11.5, w, 3);
        [v.layer addSublayer:c];
    }
    BOOL liveOn = ![hidden containsObject:@"live"], searchOn = ![hidden containsObject:@"search"];
    for (int side = 0; side < 2; side++) {
        if ((side == 0 && !liveOn) || (side == 1 && !searchOn)) continue;
        CALayer *d = [CALayer layer];
        d.backgroundColor = [t.textMuted colorWithAlphaComponent:0.5].CGColor;
        d.cornerRadius = 2.5;
        d.frame = CGRectMake(side == 0 ? 1 : 56, 10.5, 5, 5);
        [v.layer addSublayer:d];
    }
    if (shown > 1) {
        CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
        NSMutableArray *vals = [NSMutableArray array];
        for (NSInteger i = shown - 1; i >= 0; i--) [vals addObject:@(x0 + i * (w + gap) + w / 2)];
        for (NSInteger i = 1; i < shown; i++) [vals addObject:@(x0 + i * (w + gap) + w / 2)];
        a.values = vals;
        a.duration = 0.9 * vals.count;
        a.repeatCount = HUGE_VALF;
        a.calculationMode = kCAAnimationCubic;
        [pill addAnimation:a forKey:@"cld.flow"];
    }
    return v;
}

// The feed's right column in miniature; Tako (the lowest bubble) breathes when shown, is gone when hidden.
UIView *CLDTakoPreview(void) {
    CLDTheme *t = CLDTheme.shared;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 44, 26)];
    v.userInteractionEnabled = NO;
    for (int i = 0; i < 3; i++) {
        CALayer *c = [CALayer layer];
        c.backgroundColor = [t.textMuted colorWithAlphaComponent:0.55].CGColor;
        c.cornerRadius = 2.5;
        c.frame = CGRectMake(30, 2 + i * 6.5, 5, 5);
        [v.layer addSublayer:c];
    }
    CALayer *tako = [CALayer layer];
    tako.backgroundColor = t.accentBright.CGColor;
    tako.cornerRadius = 3.5;
    tako.frame = CGRectMake(29, 19, 7, 7);
    [v.layer addSublayer:tako];
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    if (CLDHideTakoOn()) {
        a.fromValue = @0.9; a.toValue = @0; a.duration = 1.4; a.repeatCount = HUGE_VALF;
        tako.opacity = 0;
    } else {
        a.fromValue = @0.45; a.toValue = @1; a.duration = 0.9; a.autoreverses = YES; a.repeatCount = HUGE_VALF;
    }
    [tako addAnimation:a forKey:@"cld.tako"];
    return v;
}

static void CLDHideRefresh(UIView *v, int depth, BOOL tabsChanged) {
    NSString *n = NSStringFromClass(v.class);
    if (tabsChanged && [n isEqualToString:@"TikTokFeedTabControl"]) {
        // TikTok measures the items again (a hidden one comes out zero wide, a shown one gets its width back).
        if ([v respondsToSelector:NSSelectorFromString(@"forceUpdateLayout")]) ((void (*)(id, SEL))objc_msgSend)(v, NSSelectorFromString(@"forceUpdateLayout"));
        [v setNeedsLayout];
    }
    if ([n isEqualToString:@"TTKFeedTabCornerItemView"]) [v setNeedsLayout];   // LIVE / search / Tako corners
    BOOL hideTako = CLDHideTakoOn();
    if ([n isEqualToString:@"TTKFeedTakoEntranceButton"] || CLDIsTakoClass(v.class)) {
        if (hideTako) {
            objc_setAssociatedObject(v, kTakoHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            v.hidden = YES;
            v.userInteractionEnabled = NO;
        } else if (objc_getAssociatedObject(v, kTakoHiddenKey)) {
            objc_setAssociatedObject(v, kTakoHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            v.hidden = NO;
            v.userInteractionEnabled = YES;
        }
    }
    if (depth > 0) for (UIView *s in v.subviews) CLDHideRefresh(s, depth - 1, tabsChanged);
}

// A change of the hidden tabs: TikTok rebuilds its final tab list (its own refresh, the same one it runs when
// the server changes the tabs). YES when the set changed since the last call.
static BOOL CLDRefreshTabsIfChanged(void) {
    static NSSet *last;
    NSSet *now = CLDHiddenTabs();
    if (!last) { last = now; return NO; }
    if ([now isEqualToSet:last]) return NO;
    last = now;
    os_unfair_lock_lock(&gManagersLock);
    NSArray *mgrs = gManagers.allObjects;
    os_unfair_lock_unlock(&gManagersLock);
    for (TTKMultiTabChannelManager *m in mgrs) {
        @try {
            if ([m respondsToSelector:@selector(refreshFinalTabs)]) {
                BOOL changed = [m refreshFinalTabs];
                CLDLog(@"[hideui] refreshFinalTabs -> %d", changed);
            }
        } @catch (NSException *e) { CLDLog(@"[hideui] refresh failed: %@", e.reason); }
    }
    return YES;
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    // A change in the menu shows at once (the corner icons re-lay out; Tako comes back only when switched off).
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        BOOL tabs = CLDRefreshTabsIfChanged();
        for (UIWindow *w in UIApplication.sharedApplication.windows) CLDHideRefresh(w, 22, tabs);
    }];
    dispatch_async(dispatch_get_main_queue(), ^{ (void)CLDRefreshTabsIfChanged(); });   // remember the starting set
    if (objc_getClass("TikTokFeedTabControl") && objc_getClass("TTKFeedTabCornerItemView") && objc_getClass("TTKMultiTabChannelManager")) %init(HideTabs);
    Class tako = objc_getClass("TTKFeedTakoEntranceButton");
    if (tako) %init(HideTako);
    if (objc_getClass("AWEIMInboxDataManager") && objc_getClass("AWEIMInboxChatCollectionViewCell")) %init(HideTakoInbox);
    %init(HideTakoTips);   // 2.1.1: every Tako view, not only the guides (they exist in every 47.x)
}
