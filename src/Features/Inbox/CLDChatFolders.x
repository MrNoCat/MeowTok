// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// Chat folders (2.1.11, owner's photo: «ПАПКИ ЧАТОВ СДЕЛАЙ ТОЖЕ, прям такой же интерфейс делай»; ТЗ 6.7).
// In the Inbox's filter row (TikTokIMImplSwift.DMInboxFilterBarCell) the folders come after TikTok's own filters as
// chips of the same look, the open one in the accent, then «+» for a new folder. An open folder shows TikTok's own chat
// list with only its chats: every other chat gets no height from -[AWEIMInboxDMSectionController
// sizeForItemAtIndex:model:collectionViewSize:], so the rows, avatars, last messages and unread counts are TikTok's.
// A tap on the open folder (or holding any folder) gives its sheet: «Переименовать», «Состав папки», «Удалить папку»
// (the chats stay where they are). «Состав папки» lists the chats TikTok has loaded, a switch each. A tap on one of
// TikTok's filters closes the folder. Folders live in the mod's settings (chat.folders).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDSheet.h"
#import "CLDPanel.h"
#import "CLDLogger.h"
#import "CLDDownloadHUD.h"

BOOL CLDModDisabled(void);
void CLDBadgeImage(NSString *url, void (^cb)(UIImage *img));

static NSString * const kFoldersKey = @"chat.folders";
static NSString *gOpenFolder;                                     // the open folder's id, nil = TikTok's list as is
static NSMutableDictionary<NSString *, NSDictionary *> *gChats;   // key → {name, avatar} of every chat TikTok sized
static NSMutableArray<NSString *> *gChatOrder;                    // in TikTok's order
static __weak id gDMSection;                                      // TikTok's chat list section
static __weak UIView *gBar;                                       // the filter row

#pragma mark - data

static NSArray<NSDictionary *> *CLDFolders(void) {
    id v = [CLDSettings.shared objectForKey:kFoldersKey];
    if (![v isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSDictionary *> *out = nil;
    for (id item in (NSArray *)v) {
        BOOL ok = [item isKindOfClass:NSDictionary.class] &&
                  [((NSDictionary *)item)[@"id"] isKindOfClass:NSString.class] &&
                  [((NSString *)((NSDictionary *)item)[@"id"]) length] > 0 &&
                  [((NSDictionary *)item)[@"name"] isKindOfClass:NSString.class];
        if (!ok) {
            if (!out) {
                out = [NSMutableArray arrayWithCapacity:[(NSArray *)v count]];
                for (id prev in (NSArray *)v) {
                    if (prev == item) break;
                    [out addObject:prev];
                }
            }
        } else if (out) {
            [out addObject:item];
        }
    }
    return out ?: (NSArray<NSDictionary *> *)v;
}
static void CLDSaveFolders(NSArray *f) { [CLDSettings.shared setObject:f forKey:kFoldersKey]; }
static NSDictionary *CLDFolder(NSString *fid) {
    for (NSDictionary *f in CLDFolders()) if ([f[@"id"] isEqual:fid]) return f;
    return nil;
}
static void CLDUpdateFolder(NSString *fid, NSDictionary *(^change)(NSDictionary *f)) {
    NSMutableArray *all = [CLDFolders() mutableCopy];
    for (NSUInteger i = 0; i < all.count; i++) {
        if (![all[i][@"id"] isEqual:fid]) continue;
        NSDictionary *n = change(all[i]);
        if (n) all[i] = n; else [all removeObjectAtIndex:i];
        break;
    }
    CLDSaveFolders(all);
}
static NSArray<NSString *> *CLDMembers(NSString *fid) {
    id m = CLDFolder(fid)[@"members"];
    if (![m isKindOfClass:NSArray.class]) return @[];
    for (id item in (NSArray *)m) {
        if (![item isKindOfClass:NSString.class]) {
            NSMutableArray<NSString *> *clean = [NSMutableArray array];
            for (id x in (NSArray *)m) if ([x isKindOfClass:NSString.class]) [clean addObject:x];
            return clean;
        }
    }
    return (NSArray<NSString *> *)m;
}

// A chat's keys: the other person's id (a one-to-one chat), and the conversation's id. 2.1.45 (owner: «люди просто не
// добавляются в папки»): the chat a long press hands over and the chat the list shows may be different objects, one with
// the person's id and the other with only the conversation's; a chat added under one key was not found under the other.
// Every key a chat has is known now, and a folder holds the chat if it holds any of them.
static NSArray<NSString *> *CLDChatKeys(id model) {
    NSMutableArray *out = [NSMutableArray array];
    id p = CLDSafeKV(model, @"peerID");
    if (![p isKindOfClass:NSString.class] || ![p length]) {
        id u = CLDSafeKV(model, @"peerUser");
        for (NSString *k in @[@"userID", @"uid"]) { id v = CLDSafeKV(u, k); if ([v isKindOfClass:NSString.class] && [v length]) { p = v; break; } }
    }
    if ([p isKindOfClass:NSString.class] && [p length]) [out addObject:p];
    for (id conv in @[CLDSafeKV(model, @"conversation") ?: NSNull.null, model ?: NSNull.null]) {
        if (conv == NSNull.null) continue;
        for (NSString *k in @[@"conversationID", @"conversationId", @"identifier"]) {
            id c = CLDSafeKV(conv, k);
            if ([c isKindOfClass:NSString.class] && [c length]) { NSString *ck = [@"c:" stringByAppendingString:c]; if (![out containsObject:ck]) [out addObject:ck]; break; }
        }
    }
    return out;
}
static NSMutableDictionary<NSString *, NSString *> *gKeyAliases;

static void CLDRecordKeyAliases(NSArray<NSString *> *keys) {
    if (keys.count < 2) return;
    if (!gKeyAliases) gKeyAliases = [NSMutableDictionary dictionary];
    NSString *primary = keys.firstObject;
    for (NSString *k in keys) {
        if (k.length) gKeyAliases[k] = primary;
    }
}
static BOOL CLDFolderHolds(NSString *fid, NSArray<NSString *> *keys) {
    NSArray *m = CLDMembers(fid);
    for (NSString *k in keys) {
        if ([m containsObject:k]) return YES;
        NSString *alias = gKeyAliases[k];
        if (alias && [m containsObject:alias]) return YES;
    }
    for (NSString *mk in m) {
        NSString *ma = gKeyAliases[mk];
        if (ma && [keys containsObject:ma]) return YES;
    }
    return NO;
}
static void CLDNoteChat(id model, NSString *key) {
    if (!key) return;
    if (!gChats) { gChats = [NSMutableDictionary dictionary]; gChatOrder = [NSMutableArray array]; }
    if (gChats[key]) return;
    id user = CLDSafeKV(model, @"peerUser");
    NSString *name = nil;
    for (NSString *k in @[@"customName", @"imDisplayName", @"nickname", @"contactName"]) {
        id n = CLDSafeKV(user, k);
        if ([n isKindOfClass:NSString.class] && [n length]) { name = n; break; }
    }
    if (!name) {
        id conv = CLDSafeKV(model, @"conversation");
        for (NSString *k in @[@"name", @"title", @"displayName"]) {
            id n = CLDSafeKV(conv, k);
            if ([n isKindOfClass:NSString.class] && [n length]) { name = n; break; }
        }
    }
    id list = CLDSafeKV(user, @"avatarURLList");
    NSString *avatar = [list isKindOfClass:NSArray.class] && [[list firstObject] isKindOfClass:NSString.class] ? [list firstObject] : nil;
    gChats[key] = @{ @"name": name ?: CLDL(@"Чат"), @"avatar": avatar ?: @"" };
    [gChatOrder addObject:key];
}

#pragma mark - the list

static void CLDRefreshInbox(void) {
    id sc = gDMSection;
    SEL rel = NSSelectorFromString(@"reloadAnimated:completion:");
    if (sc && [sc respondsToSelector:rel]) {
        @try { ((void (*)(id, SEL, BOOL, id))objc_msgSend)(sc, rel, YES, nil); } @catch (__unused NSException *e) {}
    }
    UIView *bar = gBar;
    for (UIView *v = bar.superview; v; v = v.superview) {
        if ([v isKindOfClass:UICollectionView.class]) { [((UICollectionView *)v).collectionViewLayout invalidateLayout]; break; }
    }
    [bar setNeedsLayout];
}

%group Folders
%hook AWEIMInboxDMSectionController
- (CGSize)sizeForItemAtIndex:(NSInteger)i model:(id)model collectionViewSize:(CGSize)size {
    CGSize r = %orig;
    @try {
        gDMSection = self;
        NSArray<NSString *> *keys = CLDChatKeys(model);
        CLDRecordKeyAliases(keys);
        CLDNoteChat(model, keys.firstObject);
        if (gOpenFolder && !CLDFolderHolds(gOpenFolder, keys)) r.height = 0.01;   // not in the open folder
    } @catch (__unused NSException *e) {}
    return r;
}
%end

%hook AWEIMInboxChatCollectionViewCell
- (void)layoutSubviews {
    %orig;
    UIView *me = (UIView *)self;
    static const void *kHidKey = &kHidKey;
    BOOL tiny = me.bounds.size.height < 2;
    BOOL was = [objc_getAssociatedObject(me, kHidKey) boolValue];
    if (tiny == was) return;
    objc_setAssociatedObject(me, kHidKey, tiny ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    me.alpha = tiny ? 0 : 1;
    me.userInteractionEnabled = !tiny;
}
%end
%end

#pragma mark - chips

@interface CLDFolderChip : UIButton
@property (nonatomic, copy) NSString *folderID;   // nil = «+»
@end
@implementation CLDFolderChip @end

static const void *kChipsKey = &kChipsKey;        // on the filter row's list: NSMutableArray<CLDFolderChip *>
static const void *kInsetKey = &kInsetKey;        // 2.1.27: the left inset we added (room for the folders)

static UIViewController *CLDHostVC(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) return (UIViewController *)r;
    return nil;
}

static void CLDFolderSheet(NSString *fid, UIView *from);
static void CLDCompose(NSString *fid, UIView *from);

// 2.1.27 (owner: «папки… интерфейс ты должен полностью у эталона взять»): the reference's windows (CLDPanel). A new
// folder: its name (up to 24 letters, at most 12 folders), then it is a chip; made from a chat's menu, that chat is the
// first in it.
static void CLDTell(NSString *words) { [[CLDDownloadHUD showInKeyWindow] finishWithTitle:words subtitle:nil]; }
static void CLDNewFolderWith(UIView *from, UIViewController *host, NSString *firstKey, NSString *firstName) {
    (void)from; (void)host;
    CLDPanel *panel = [CLDPanel withTitle:CLDL(@"Новая папка")];
    UITextField *name = [panel field:CLDL(@"Название папки") text:nil];
    __weak CLDPanel *wp = panel;
    [panel primary:CLDL(@"Создать") keepOpen:YES tap:^{
        NSString *text = [name.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!text.length) { [wp setError:CLDL(@"Введите название")]; return; }
        if (CLDFolders().count >= 12) { [wp setError:CLDL(@"Папок может быть не больше 12")]; return; }
        if (text.length > 24) text = [text substringToIndex:24];
        NSMutableArray *all = [CLDFolders() mutableCopy];
        [all addObject:@{ @"id": NSUUID.UUID.UUIDString, @"name": text, @"members": firstKey ? @[firstKey] : @[], @"names": firstKey ? @{ firstKey: firstName ?: @"" } : @{} }];
        CLDSaveFolders(all);
        [wp close];
        CLDRefreshInbox();
        CLDTell(firstKey ? [NSString stringWithFormat:@"%@%@»", CLDL(@"Добавлено в папку «"), text] : [CLDL(@"Папка создана: ") stringByAppendingString:text]);
    }];
    [panel quiet:CLDL(@"Отмена") tap:nil];
    [panel show];
}
static void CLDNewFolder(UIView *from) { CLDNewFolderWith(from, nil, nil, nil); }
// 2.1.20: from the mod's menu too (Функции → Входящие), for when the chat menu's row is not there.
void CLDChatFolderCreate(UIViewController *host) { CLDNewFolderWith(nil, host, nil, nil); }

// «Добавить в папку» from a chat's long-press menu: the folders, each ticked when the chat is in it, and «Новая папка».
static UIViewController *CLDTopVC(void) {
    UIViewController *top = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) top = w.rootViewController;
    }
    while (top.presentedViewController) top = top.presentedViewController;
    return top;
}
// Which folders a chat is in, each to be ticked or not; «Новая папка» under them.
static void CLDFolderPick(NSArray<NSString *> *keys, NSString *name) {
    NSString *primaryKey = keys.firstObject;
    if (!primaryKey.length) return;
    CLDRecordKeyAliases(keys);
    NSArray<NSDictionary *> *all = CLDFolders();
    CLDPanel *panel = [CLDPanel withTitle:CLDL(@"Добавить в папку")];
    if (name.length) [panel subtitle:name];
    for (NSDictionary *f in all) {
        NSString *fid = f[@"id"], *fname = f[@"name"] ?: CLDL(@"Папка");
        BOOL in = CLDFolderHolds(fid, keys);
        [panel option:fname chosen:in stay:NO tap:^{
            CLDUpdateFolder(fid, ^NSDictionary *(NSDictionary *o) {
                NSMutableDictionary *m = [o mutableCopy];
                NSMutableArray *mem = [([o[@"members"] isKindOfClass:NSArray.class] ? o[@"members"] : @[]) mutableCopy];
                NSMutableDictionary *nn = [([o[@"names"] isKindOfClass:NSArray.class] ? @{} : ([o[@"names"] isKindOfClass:NSDictionary.class] ? o[@"names"] : @{})) mutableCopy];
                if (in) {
                    [mem removeObjectsInArray:keys];
                    for (NSString *k in keys) [nn removeObjectForKey:k];
                } else {
                    if (![mem containsObject:primaryKey]) [mem addObject:primaryKey];
                    nn[primaryKey] = name ?: @"";
                }
                m[@"members"] = mem; m[@"names"] = nn;
                return m;
            });
            CLDRefreshInbox();
            CLDTell([NSString stringWithFormat:@"%@%@»", in ? CLDL(@"Убрано из папки «") : CLDL(@"Добавлено в папку «"), fname]);
        }];
    }
    [panel item:@"folder.badge.plus" title:CLDL(@"Новая папка") detail:nil tap:^{ CLDNewFolderWith(nil, nil, primaryKey, name); }];
    [panel quiet:CLDL(@"Закрыть") tap:nil];
    [panel show];
}

// One more entry in TikTok's own long-press menu of a chat, made of the same kind as TikTok's entries: a UIAction, or
// TikTok's own entry class with its words and its handler block set by key. Unknown kinds: nothing added (logged once).
static id CLDFolderMenuEntry(id sample, NSArray<NSString *> *keys, NSString *name) {
    void (^run)(void) = ^{ dispatch_async(dispatch_get_main_queue(), ^{ CLDFolderPick(keys, name); }); };
    if ([sample isKindOfClass:UIAction.class])
        return [UIAction actionWithTitle:CLDL(@"Добавить в папку") image:[UIImage systemImageNamed:@"folder.badge.plus"] identifier:nil
                                 handler:^(__unused UIAction *a) { run(); }];
    Class cls = [sample class];
    if (!cls || ![cls isSubclassOfClass:NSObject.class]) return nil;
    NSString *titleKey = nil, *blockKey = nil, *imageKey = nil;
    for (Class c = cls; c && c != NSObject.class; c = class_getSuperclass(c)) {
        unsigned n = 0;
        objc_property_t *pl = class_copyPropertyList(c, &n);
        for (unsigned i = 0; i < n; i++) {
            NSString *pn = @(property_getName(pl[i])), *lo = pn.lowercaseString;
            const char *at = property_getAttributes(pl[i]);
            if (!at || strstr(at, ",R")) continue;   // read-only: cannot be set
            if (!titleKey && strncmp(at, "T@\"NSString\"", 12) == 0 && ([lo containsString:@"title"] || [lo isEqualToString:@"text"])) titleKey = pn;
            else if (!blockKey && strncmp(at, "T@?", 3) == 0 && ([lo containsString:@"action"] || [lo containsString:@"handler"] || [lo containsString:@"block"] || [lo containsString:@"click"] || [lo containsString:@"tap"])) blockKey = pn;
            else if (!imageKey && strncmp(at, "T@\"UIImage\"", 11) == 0) imageKey = pn;
        }
        free(pl);
    }
    static BOOL said;
    if (!titleKey || !blockKey) { if (!said) { said = YES; CLDLog(@"chat folders: menu entry %@ not understood", NSStringFromClass(cls)); } return nil; }
    id e = nil;
    @try {
        e = [cls new];
        [e setValue:CLDL(@"Добавить в папку") forKey:titleKey];
        [e setValue:[^(void) { run(); } copy] forKey:blockKey];
        if (imageKey) [e setValue:[UIImage systemImageNamed:@"folder.badge.plus"] forKey:imageKey];
    } @catch (__unused NSException *x) { e = nil; }
    return e;
}

@interface CLDChipTarget : NSObject
@end
@implementation CLDChipTarget
+ (void)tap:(CLDFolderChip *)c {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (!c.folderID) { CLDNewFolder(c); return; }
    // 2.1.20 (as in the reference): a tap on the chosen folder goes back to TikTok's list; the long press manages it
    if ([gOpenFolder isEqual:c.folderID]) { gOpenFolder = nil; CLDRefreshInbox(); [gBar setNeedsLayout]; return; }
    gOpenFolder = c.folderID;
    CLDRefreshInbox();
    [gBar setNeedsLayout];
    if (!CLDMembers(c.folderID).count) CLDCompose(c.folderID, c);
}
+ (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    CLDFolderChip *c = (CLDFolderChip *)g.view;
    if (!c.folderID) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    CLDFolderSheet(c.folderID, c);
}
@end

// 2.1.20 (owner: «папки полностью переделай, скопируй с маргиТ всё, визуал, работу»), the reference's way: a folder is
// one more chip in TikTok's own look, right after TikTok's FIRST chip (the strip runs past the screen's edge, and what
// is put at its end would have to be looked for); TikTok's other chips move along to make room. What a chosen chip and a
// plain one look like is learnt from TikTok's chips themselves (the chosen one is the one whose words have another
// colour); while a folder is open, TikTok's chosen chip wears the plain look and the folder the chosen one. A tap on any
// of TikTok's chips leaves the folder; a tap on the open folder too. Folders are made from a chat's long-press menu
// («Добавить в папку» → «Новая папка»).
typedef struct { UIColor *bg, *fg; } CLDChipPaint;
static UIView *CLDChipBox(UICollectionViewCell *cell, UILabel **label) {
    UIView *box = nil; UILabel *t = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:cell.contentView];
    for (int n = 0; q.count && n < 40; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (!box && v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.02 && v.bounds.size.height >= 20) box = v;
        if (!t && [v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) t = (UILabel *)v;
        [q addObjectsFromArray:v.subviews];
    }
    if (label) *label = t;
    return box;
}
static const void *kPaintSavedKey = &kPaintSavedKey;   // on a TikTok chip we dressed down: its own colours

static void CLDLayoutChips(UIView *bar) {
    if (!bar.window) return;
    gBar = bar;
    UICollectionView *cv = nil;
    UIView *content = [bar isKindOfClass:UICollectionViewCell.class] ? ((UICollectionViewCell *)bar).contentView : bar;
    for (UIView *v in content.subviews) if ([v isKindOfClass:UICollectionView.class]) { cv = (UICollectionView *)v; break; }
    if (!cv) for (UIView *v in bar.subviews) if ([v isKindOfClass:UICollectionView.class]) { cv = (UICollectionView *)v; break; }
    if (!cv || cv.bounds.size.height < 20) return;
    NSArray<NSDictionary *> *folders = CLDFolders();
    if (gOpenFolder && !CLDFolder(gOpenFolder)) gOpenFolder = nil;
    // TikTok's chips, left to right (by their item, not by where a shift put them)
    Class tab = NSClassFromString(@"_TtC17TikTokIMImplSwift20DMInboxFilterTabCell");
    NSMutableArray<UICollectionViewCell *> *theirs = [NSMutableArray array];
    for (UICollectionViewCell *cell in cv.visibleCells) if (!tab || [cell isKindOfClass:tab]) [theirs addObject:cell];
    [theirs sortUsingComparator:^NSComparisonResult(UICollectionViewCell *x, UICollectionViewCell *y) {
        NSInteger a1 = [cv indexPathForCell:x].item, b1 = [cv indexPathForCell:y].item;
        return a1 < b1 ? NSOrderedAscending : a1 > b1 ? NSOrderedDescending : NSOrderedSame;
    }];
    if (!theirs.count) return;
    UICollectionViewCell *first = theirs.firstObject;
    NSInteger firstItem = [cv indexPathForCell:first].item;
    // the looks: the chosen chip is the one whose words are not the colour of the others'
    static CLDChipPaint chosenLook, plainLook;
    UIFont *font = nil; CGFloat radius = 0;
    NSMutableArray<UIColor *> *inks = [NSMutableArray array];
    for (UICollectionViewCell *cell in theirs) {
        UILabel *t = nil; UIView *box = CLDChipBox(cell, &t);
        NSArray *saved = objc_getAssociatedObject(cell, kPaintSavedKey);
        UIColor *ink = saved ? (saved[1] == NSNull.null ? nil : saved[1]) : t.textColor;
        [inks addObject:ink ?: UIColor.clearColor];
        if (t && !font) font = t.font;
        if (box && !radius) radius = box.layer.cornerRadius;
    }
    // 2.1.37 (owner: «папки чатов выделены цветом, как будто я в них нахожусь, хотя я в другой вкладке»): the looks were told
    // apart by the one chip whose words differ in colour; with two chips (or two colours) that guess took TikTok's chosen
    // chip for a plain one, and the folders wore the chosen look. TikTok's own selected cell decides now; the colour guess
    // is only the fallback when no cell says it is selected.
    UICollectionViewCell *selCell = nil;
    for (UICollectionViewCell *cell in theirs) if (cell.isSelected) { selCell = cell; break; }
    if (!selCell) {
        NSIndexPath *ip = cv.indexPathsForSelectedItems.firstObject;
        UICollectionViewCell *c = ip ? [cv cellForItemAtIndexPath:ip] : nil;
        if ([theirs containsObject:c]) selCell = c;
    }
    if (!gOpenFolder && selCell && theirs.count >= 2) {
        for (UICollectionViewCell *cell in theirs) {
            UILabel *t = nil; UIView *box = CLDChipBox(cell, &t);
            NSArray *saved = objc_getAssociatedObject(cell, kPaintSavedKey);
            UIColor *bg = saved ? (saved[0] == NSNull.null ? nil : saved[0]) : box.backgroundColor;
            UIColor *fg = saved ? (saved[1] == NSNull.null ? nil : saved[1]) : t.textColor;
            if (cell == selCell) { chosenLook.bg = bg; chosenLook.fg = fg; }
            else { plainLook.bg = bg; plainLook.fg = fg; }
        }
    } else if (!gOpenFolder && theirs.count >= 2) {
        NSInteger odd = -1, oddCount = 0;
        for (NSUInteger i = 0; i < inks.count; i++) {
            NSUInteger same = 0;
            for (UIColor *c in inks) if ([c isEqual:inks[i]]) same++;
            if (same == 1) { odd = (NSInteger)i; oddCount++; }
        }
        for (NSUInteger i = 0; i < theirs.count; i++) {
            UILabel *t = nil; UIView *box = CLDChipBox(theirs[i], &t);
            if ((NSInteger)i == odd && oddCount == 1) { chosenLook.bg = box.backgroundColor; chosenLook.fg = t.textColor; }
            else if (!plainLook.fg || (NSInteger)i != odd) { plainLook.bg = box.backgroundColor; plainLook.fg = t.textColor; }
        }
    }
    // 2.1.45 (owner: «если переходишь в папку, вкладка, в которой ты был, до сих пор горит»): TikTok draws its chosen chip
    // from the cell's own «selected» state too, past the colours below. While a folder is open that cell is not selected
    // (only its look: the list's selection stays, the folder filters TikTok's own list); it is selected again on leaving.
    {
        NSArray<NSIndexPath *> *picked = cv.indexPathsForSelectedItems ?: @[];
        for (UICollectionViewCell *cell in theirs) {
            NSIndexPath *ip = [cv indexPathForCell:cell];
            BOOL listChose = ip && [picked containsObject:ip];
            if (gOpenFolder && cell.isSelected) cell.selected = NO;
            else if (!gOpenFolder && listChose && !cell.isSelected) cell.selected = YES;
        }
    }
    // TikTok's chosen chip, dressed down while a folder is open (its own colours back when it is not)
    for (UICollectionViewCell *cell in theirs) {
        UILabel *t = nil; UIView *box = CLDChipBox(cell, &t);
        NSArray *saved = objc_getAssociatedObject(cell, kPaintSavedKey);
        UIColor *savedInk = saved ? (saved[1] == NSNull.null ? nil : saved[1]) : t.textColor;
        BOOL chosen = chosenLook.fg && [savedInk isEqual:chosenLook.fg];
        if (gOpenFolder && chosen && plainLook.fg) {
            if (!saved) objc_setAssociatedObject(cell, kPaintSavedKey, @[box.backgroundColor ?: (id)NSNull.null, t.textColor ?: (id)NSNull.null], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            box.backgroundColor = plainLook.bg;
            t.textColor = plainLook.fg;
        } else if (saved && !gOpenFolder) {
            box.backgroundColor = saved[0] == NSNull.null ? nil : saved[0];
            t.textColor = saved[1] == NSNull.null ? nil : saved[1];
            objc_setAssociatedObject(cell, kPaintSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    NSMutableArray<CLDFolderChip *> *chips = objc_getAssociatedObject(cv, kChipsKey);
    if (!chips) { chips = [NSMutableArray array]; objc_setAssociatedObject(cv, kChipsKey, chips, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    while (chips.count > folders.count) { [chips.lastObject removeFromSuperview]; [chips removeLastObject]; }
    while (chips.count < folders.count) {
        CLDFolderChip *c = [CLDFolderChip buttonWithType:UIButtonTypeCustom];
        c.layer.cornerCurve = kCACornerCurveContinuous;
        c.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
        [c addTarget:CLDChipTarget.class action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        [c addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:CLDChipTarget.class action:@selector(hold:)]];
        [chips addObject:c];
    }
    // 2.1.27 (owner's dump of 26.11: our chips lay over «Запросы» and «Основные» had gone off the left edge): TikTok's chip
    // row lays its cells out again on its own and wiped the shift we gave them. TikTok's cells are not moved any more: the
    // folders stand at the start of the row, right before «Основные», in room made by the row's left inset (TikTok's
    // layout is untouched, and the row starts scrolled to them).
    CGRect firstFrame = CGRectMake(first.center.x - first.bounds.size.width / 2 - first.transform.tx, first.center.y - first.bounds.size.height / 2,
                                   first.bounds.size.width, first.bounds.size.height);
    // the row's very first chip (it may be scrolled out of sight), from TikTok's own layout
    @try {
        NSIndexPath *ip0 = [NSIndexPath indexPathForItem:0 inSection:0];
        UICollectionViewLayoutAttributes *a0 = [cv numberOfSections] > 0 && [cv numberOfItemsInSection:0] > 0 ? [cv.collectionViewLayout layoutAttributesForItemAtIndexPath:ip0] : nil;
        if (a0 && a0.frame.size.width > 1) firstFrame = a0.frame;
        (void)firstItem;
    } @catch (__unused NSException *e) {}
    CGFloat gap = 8;
    @try {
        UICollectionViewLayoutAttributes *a1 = [cv numberOfItemsInSection:0] > 1 ? [cv.collectionViewLayout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:1 inSection:0]] : nil;
        CGFloat g = a1 ? CGRectGetMinX(a1.frame) - CGRectGetMaxX(firstFrame) : -1;
        if (g >= 0 && g <= 24) gap = g;
    } @catch (__unused NSException *e) {}
    for (UICollectionViewCell *cell in cv.visibleCells)   // 2.1.20–2.1.26 shifted them: back where TikTok put them
        if (!CGAffineTransformIsIdentity(cell.transform)) cell.transform = CGAffineTransformIdentity;
    UIColor *acc = CLDTheme.shared.accentBright;
    CGFloat h = firstFrame.size.height ?: 32, y = firstFrame.origin.y;
    if (!font) font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    NSMutableArray<NSNumber *> *widths = [NSMutableArray array];
    CGFloat room = 0;
    for (NSUInteger i = 0; i < chips.count; i++) {
        CLDFolderChip *c = chips[i];
        c.folderID = folders[i][@"id"];
        BOOL on = [gOpenFolder isEqual:c.folderID];
        [c setImage:nil forState:UIControlStateNormal];
        [c setTitle:folders[i][@"name"] forState:UIControlStateNormal];
        c.accessibilityLabel = folders[i][@"name"];
        c.titleLabel.font = font;
        CLDChipPaint look = on ? chosenLook : plainLook;
        UIColor *fg = look.fg ?: (on ? acc : UIColor.labelColor), *bg = look.bg ?: (on ? [acc colorWithAlphaComponent:0.2] : [UIColor colorWithWhite:0.5 alpha:0.12]);
        [c setTitleColor:fg forState:UIControlStateNormal];
        c.backgroundColor = bg;
        c.layer.cornerRadius = radius > 0 ? radius : h / 2;
        CGFloat w = MIN(180, ceil([c sizeThatFits:CGSizeMake(400, h)].width));
        [widths addObject:@(w)];
        room += w + gap;
    }
    // in the row's content space: left of TikTok's first chip
    CGFloat x = firstFrame.origin.x - room;
    for (NSUInteger i = 0; i < chips.count; i++) {
        CLDFolderChip *c = chips[i];
        if (c.superview != cv) [cv addSubview:c];
        c.frame = CGRectMake(x, y, widths[i].doubleValue, h);
        x += widths[i].doubleValue + gap;
        [cv bringSubviewToFront:c];
    }
    CGFloat had = [objc_getAssociatedObject(cv, kInsetKey) doubleValue];
    if (fabs(had - room) > 0.5 || (room > 0 && cv.contentInset.left < room - 0.5)) {
        UIEdgeInsets in = cv.contentInset;
        BOOL atStart = cv.contentOffset.x <= -in.left + 1;
        CGFloat base = (in.left >= had) ? (in.left - had) : 0;
        in.left = MAX(0, base + room);
        cv.contentInset = in;
        objc_setAssociatedObject(cv, kInsetKey, @(room), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (atStart || room > had) cv.contentOffset = CGPointMake(-in.left, cv.contentOffset.y);
    }
}

%group Bar
%hook DMInboxFilterBarCell
- (void)layoutSubviews {
    %orig;
    @try { CLDLayoutChips((UIView *)self); } @catch (__unused NSException *e) {}
}
%end
%end

%group BarTab
%hook DMInboxFilterTabCell
// TikTok selects its chip again on its own (a reload of the row): not while a folder is open
- (void)setSelected:(BOOL)selected {
    %orig(selected && gOpenFolder ? NO : selected);
}
%end
%end

%group BarSelect
%hook DMInboxFilterBarCell
// A tap on one of TikTok's filters closes the open folder.
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    if (gOpenFolder) { gOpenFolder = nil; dispatch_async(dispatch_get_main_queue(), ^{ CLDRefreshInbox(); }); }
    %orig;
}
%end
%end

#pragma mark - sheets

static void CLDRename(NSString *fid);
static void CLDMembersPanel(NSString *fid);
static void CLDComposeAll(NSString *fid, UIView *from);
// A folder held down (or the open one tapped): what can be done with it.
static void CLDFolderSheet(NSString *fid, UIView *from) {
    NSDictionary *f = CLDFolder(fid);
    if (!f) return;
    CLDPanel *panel = [CLDPanel withTitle:f[@"name"]];
    [panel subtitle:[NSString stringWithFormat:CLDL(@"Чатов в папке: %lu"), (unsigned long)CLDMembers(fid).count]];
    [panel item:@"pencil" title:CLDL(@"Переименовать") detail:nil tap:^{ CLDRename(fid); }];
    [panel item:@"person.2" title:CLDL(@"Состав папки") detail:nil tap:^{ CLDMembersPanel(fid); }];
    [panel danger:@"trash" title:CLDL(@"Удалить папку") detail:CLDL(@"Чаты останутся на месте") tap:^{
        CLDUpdateFolder(fid, ^NSDictionary *(__unused NSDictionary *o) { return nil; });
        if ([gOpenFolder isEqual:fid]) gOpenFolder = nil;
        CLDRefreshInbox();
    }];
    [panel quiet:CLDL(@"Закрыть") tap:nil];
    (void)from;
    [panel show];
}
static void CLDRename(NSString *fid) {
    NSDictionary *f = CLDFolder(fid);
    if (!f) return;
    CLDPanel *panel = [CLDPanel withTitle:CLDL(@"Название папки")];
    UITextField *name = [panel field:CLDL(@"Название папки") text:f[@"name"]];
    __weak CLDPanel *wp = panel;
    [panel primary:CLDL(@"Сохранить") keepOpen:YES tap:^{
        NSString *text = [name.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!text.length) { [wp setError:CLDL(@"Введите название")]; return; }
        if (text.length > 24) text = [text substringToIndex:24];
        CLDUpdateFolder(fid, ^NSDictionary *(NSDictionary *o) { NSMutableDictionary *m = [o mutableCopy]; m[@"name"] = text; return m; });
        [wp close];
        [gBar setNeedsLayout];
    }];
    [panel quiet:CLDL(@"Отмена") tap:nil];
    [panel show];
}
// «Состав папки»: the folder's chats, each ticked; a tap takes it out. 2.1.27: and «Добавить чаты» — the chats the Inbox
// has shown, a switch each (for when TikTok's long-press menu has no «Добавить в папку» row).
static void CLDMembersPanel(NSString *fid) {
    NSDictionary *f = CLDFolder(fid);
    if (!f) return;
    NSArray<NSString *> *members = CLDMembers(fid);
    NSDictionary *names = [f[@"names"] isKindOfClass:NSDictionary.class] ? f[@"names"] : @{};
    CLDPanel *panel = [CLDPanel withTitle:f[@"name"]];
    if (!members.count) [panel text:CLDL(@"В папке нет чатов. Удерживайте диалог в списке и выберите «Добавить в папку».")];
    for (NSString *k in members) {
        id rawName = names[k];
        NSString *savedName = [rawName isKindOfClass:NSString.class] ? rawName : nil;
        NSString *shown = gChats[k][@"name"] ?: savedName;
        if (!shown.length) shown = k;
        [panel option:shown chosen:YES stay:NO tap:^{
            CLDUpdateFolder(fid, ^NSDictionary *(NSDictionary *o) {
                NSMutableDictionary *m = [o mutableCopy];
                NSMutableArray *mem = [([o[@"members"] isKindOfClass:NSArray.class] ? o[@"members"] : @[]) mutableCopy];
                NSMutableDictionary *nn = [([o[@"names"] isKindOfClass:NSDictionary.class] ? o[@"names"] : @{}) mutableCopy];
                [mem removeObject:k]; [nn removeObjectForKey:k];
                m[@"members"] = mem; m[@"names"] = nn;
                return m;
            });
            CLDRefreshInbox();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDMembersPanel(fid); });
        }];
    }
    [panel item:@"person.badge.plus" title:CLDL(@"Добавить чаты") detail:CLDL(@"из тех, что уже видны во «Входящих»") tap:^{ CLDComposeAll(fid, gBar); }];
    [panel quiet:CLDL(@"Закрыть") tap:nil];
    [panel show];
}
static void CLDCompose(NSString *fid, UIView *from) { (void)from; CLDMembersPanel(fid); }
// Every chat TikTok has shown in the Inbox, a switch each.
static void CLDComposeAll(NSString *fid, UIView *from) {
    NSDictionary *f = CLDFolder(fid);
    UIViewController *vc = CLDHostVC(from) ?: CLDTopVC();
    if (!f || !vc) return;
    NSMutableArray<NSString *> *keys = [NSMutableArray arrayWithArray:gChatOrder ?: @[]];
    NSDictionary *names = [f[@"names"] isKindOfClass:NSDictionary.class] ? f[@"names"] : @{};
    for (NSString *k in CLDMembers(fid)) if (![keys containsObject:k]) [keys addObject:k];
    NSMutableArray *items = [NSMutableArray array], *states = [NSMutableArray array], *leads = [NSMutableArray array];
    NSArray *members = CLDMembers(fid);
    for (NSString *k in keys) {
        NSDictionary *c = gChats[k];
        id rawName = names[k];
        NSString *savedName = [rawName isKindOfClass:NSString.class] ? rawName : nil;
        [items addObject:c[@"name"] ?: savedName ?: CLDL(@"Чат")];
        [states addObject:@([members containsObject:k])];
        UIImageView *av = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 32, 32)];
        av.layer.cornerRadius = 16;
        av.clipsToBounds = YES;
        av.contentMode = UIViewContentModeScaleAspectFill;
        av.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.25];
        NSString *url = c[@"avatar"];
        if (url.length) { __weak UIImageView *w = av; CLDBadgeImage(url, ^(UIImage *img) { w.image = img; }); }
        [leads addObject:av];
    }
    [CLDSheet showSwitchListFrom:vc title:CLDL(@"Добавить чаты") subtitle:f[@"name"] items:items leads:leads states:states
                       emptyText:CLDL(@"Открой «Входящие» и пролистай чаты, они появятся здесь.") onToggle:^(NSInteger i, BOOL on) {
        if (i < 0 || i >= (NSInteger)keys.count) return;
        NSString *k = keys[(NSUInteger)i];
        NSString *nm = items[(NSUInteger)i];
        CLDUpdateFolder(fid, ^NSDictionary *(NSDictionary *o) {
            NSMutableDictionary *m = [o mutableCopy];
            NSMutableArray *mem = [([o[@"members"] isKindOfClass:NSArray.class] ? o[@"members"] : @[]) mutableCopy];
            NSMutableDictionary *nn = [([o[@"names"] isKindOfClass:NSDictionary.class] ? o[@"names"] : @{}) mutableCopy];
            if (on && ![mem containsObject:k]) { [mem addObject:k]; nn[k] = nm; }
            if (!on) { [mem removeObject:k]; [nn removeObjectForKey:k]; }
            m[@"members"] = mem; m[@"names"] = nn;
            return m;
        });
        CLDRefreshInbox();
    }];
}

// 2.1.30 (owner's log 27.11: «menu entry TTKInboxMenuAction not understood», photo: no «Добавить в папку»): TikTok 47.9
// makes the chat's menu of its own Swift entries (a kind of entry + a handler), which cannot be made for a new kind, and
// shows them in a TUXMenu. A TUXMenu takes plain entries too (a title, a picture, a handler): the pressed chat is kept
// here for a moment, and the next TUXMenu that opens gets «Добавить в папку» at its end.
static NSArray<NSString *> *gMenuKeys;
static NSString *gMenuName, *gMenuHandle;
static CFTimeInterval gMenuAt;
BOOL CLDChatIsLocked(NSString *handle);      // CLDPrivacy.x (2.1.45)
void CLDToggleChatLock(NSString *handle);
static const void *kTUXFolderKey = &kTUXFolderKey;
static void CLDAddFolderToTUX(UIViewController *menu, BOOL reload) {
    if (!gMenuKeys.count || CACurrentMediaTime() - gMenuAt > 2.5 || objc_getAssociatedObject(menu, kTUXFolderKey)) return;
    Class ac = NSClassFromString(@"_TtC8TUXSwift13TUXMenuAction");
    SEL add = NSSelectorFromString(@"addAction:"), setTitle = NSSelectorFromString(@"setTitle:");
    SEL setHandler = NSSelectorFromString(@"setHandler:"), setLeft = NSSelectorFromString(@"setLeftImage:");
    if (!ac || ![menu respondsToSelector:add] || ![ac instancesRespondToSelector:setTitle] || ![ac instancesRespondToSelector:setHandler]) return;
    NSArray<NSString *> *keys = gMenuKeys;
    NSString *name = gMenuName, *handle = gMenuHandle;
    gMenuKeys = nil; gMenuHandle = nil;
    id a = [ac new];
    ((void (*)(id, SEL, id))objc_msgSend)(a, setTitle, CLDL(@"Добавить в папку"));
    if ([a respondsToSelector:setLeft])
        ((void (*)(id, SEL, id))objc_msgSend)(a, setLeft, [[UIImage systemImageNamed:@"folder.badge.plus"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]);
    // 2.1.45: the choice opens once TikTok's menu has gone (opened while it went, it could be lost with it)
    void (^tap)(id) = ^(__unused id x) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDFolderPick(keys, name); });
    };
    ((void (*)(id, SEL, id))objc_msgSend)(a, setHandler, [tap copy]);
    ((void (*)(id, SEL, id))objc_msgSend)(menu, add, a);
    // 2.1.45 (owner: «пароль для чатов задаётся по зажатию, как и добавление в папки»): the chat's password, on or off
    if (handle.length) {
        BOOL locked = CLDChatIsLocked(handle);
        id lk = [ac new];
        ((void (*)(id, SEL, id))objc_msgSend)(lk, setTitle, locked ? CLDL(@"Убрать пароль с чата") : CLDL(@"Пароль на чат"));
        if ([lk respondsToSelector:setLeft])
            ((void (*)(id, SEL, id))objc_msgSend)(lk, setLeft, [[UIImage systemImageNamed:locked ? @"lock.open" : @"lock"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]);
        void (^lockTap)(id) = ^(__unused id x) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDToggleChatLock(handle); });
        };
        ((void (*)(id, SEL, id))objc_msgSend)(lk, setHandler, [lockTap copy]);
        ((void (*)(id, SEL, id))objc_msgSend)(menu, add, lk);
    }
    objc_setAssociatedObject(menu, kTUXFolderKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL rel = NSSelectorFromString(@"reload");
    if (reload && [menu respondsToSelector:rel]) ((void (*)(id, SEL))objc_msgSend)(menu, rel);
    CLDLog(@"chat folders: «Добавить в папку» added to TikTok's menu%@", reload ? @" (after it loaded)" : @"");
}

%group FolderMenu
%hook AWEIMInboxDMSectionController
- (id)menuActionsFor:(id)chat {
    id orig = %orig;
    @try {
        NSArray<NSString *> *keys = CLDChatKeys(chat);
        NSString *key = keys.firstObject;
        if (![orig isKindOfClass:NSArray.class] || ![(NSArray *)orig count] || !key) return orig;
        id u = CLDSafeKV(chat, @"peerUser");
        NSString *name = [CLDSafeKV(u, @"nickname") description] ?: gChats[key][@"name"];
        NSString *handle = nil;
        for (NSString *k in @[@"uniqueID", @"customID", @"uniqueId"]) {
            id h = CLDSafeKV(u, k);
            if ([h isKindOfClass:NSString.class] && [h length]) { handle = [(NSString *)h lowercaseString]; break; }
        }
        gMenuKeys = keys; gMenuName = name; gMenuHandle = handle; gMenuAt = CACurrentMediaTime();
        id mine = CLDFolderMenuEntry([(NSArray *)orig firstObject], keys, name);
        if (mine) {   // 2.1.20: the fourth row, as in the reference (the end of a long menu was out of sight)
            gMenuKeys = nil;
            NSMutableArray *m = [(NSArray *)orig mutableCopy];
            [m insertObject:mine atIndex:MIN((NSUInteger)3, m.count)];
            return m;
        }
    } @catch (__unused NSException *e) {}
    return orig;
}
%end
%end

%group FolderTUX
%hook TUXMenu
- (void)viewDidLoad {
    @try { CLDAddFolderToTUX((UIViewController *)self, NO); } @catch (__unused NSException *e) {}
    %orig;
}
- (void)viewWillAppear:(BOOL)animated {
    @try { CLDAddFolderToTUX((UIViewController *)self, YES); } @catch (__unused NSException *e) {}
    %orig;
}
%end
%end

%ctor {
    if (CLDModDisabled()) return;
    Class dm = NSClassFromString(@"AWEIMInboxDMSectionController");
    Method size = dm ? class_getInstanceMethod(dm, NSSelectorFromString(@"sizeForItemAtIndex:model:collectionViewSize:")) : NULL;
    const char *enc = size ? method_getTypeEncoding(size) : NULL;
    Class cell = NSClassFromString(@"AWEIMInboxChatCollectionViewCell");
    Class bar = NSClassFromString(@"_TtC17TikTokIMImplSwift20DMInboxFilterBarCell");
    BOOL sizeOK = enc && strncmp(enc, "{CGSize", 7) == 0;
    if (!sizeOK || !cell || !bar) { CLDLog(@"chat folders: off (TikTok's inbox differs: size %d cell %d bar %d)", sizeOK, cell != nil, bar != nil); return; }
    %init(Folders);
    Method mm = class_getInstanceMethod(dm, NSSelectorFromString(@"menuActionsFor:"));
    char mrt[4] = {0};
    if (mm) method_getReturnType(mm, mrt, sizeof mrt);
    if (mm && mrt[0] == '@' && method_getNumberOfArguments(mm) == 3) {
        %init(FolderMenu);
        Class tux = NSClassFromString(@"_TtC8TUXSwift7TUXMenu");
        if (tux && [tux isSubclassOfClass:UIViewController.class]) %init(FolderTUX, TUXMenu = tux);
    }
    %init(Bar, DMInboxFilterBarCell = bar);
    Class tabCell = NSClassFromString(@"_TtC17TikTokIMImplSwift20DMInboxFilterTabCell");
    if (tabCell) %init(BarTab, DMInboxFilterTabCell = tabCell);
    if (class_getInstanceMethod(bar, @selector(collectionView:didSelectItemAtIndexPath:))) %init(BarSelect, DMInboxFilterBarCell = bar);
    CLDLog(@"chat folders: on");
}
