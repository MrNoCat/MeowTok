// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Редактор флагов TikTok» (2.1.4): the experiment keys TikTok asked for in this session (CLDFlagsSeen, filled by the
// BDABTestManager hook in CLDNoticeNames.x) with their values; a search on top. A tap: «Включить» (1), «Выключить» (0),
// «Своё значение…» (a number or text), «Как в TikTok» (the override goes). Changed keys are listed first with a dot;
// most flags are read once at launch, so the change works after a relaunch. «Сбросить всё» drops every override.
#import <UIKit/UIKit.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDSheet.h"
#import "CLDPickerHost.h"

NSDictionary<NSString *, id> *CLDFlagsSeen(void);
BOOL CLDFlagFresh(NSString *key);

@interface CLDFlagsEditor : UITableViewController <UISearchResultsUpdating>
@property (nonatomic, copy) NSArray<NSString *> *keys, *shown;
@property (nonatomic, copy) NSDictionary<NSString *, id> *seenSnap, *ovSnap;
@property (nonatomic, strong) UISearchController *search;
@end

@implementation CLDFlagsEditor
static NSDictionary *CLDOverrides(void) {
    id o = [CLDSettings.shared objectForKey:@"flags.overrides"];
    return [o isKindOfClass:NSDictionary.class] ? o : @{};
}
- (void)applyTheme {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self applyTheme]; });
        return;
    }
    CLDTheme *t = CLDTheme.shared;
    UIUserInterfaceStyle style = t.nothingLight ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    self.overrideUserInterfaceStyle = style;
    self.navigationController.overrideUserInterfaceStyle = style;
    self.tableView.backgroundColor = t.bg;
    self.tableView.separatorColor = t.hairline;
    UINavigationBar *nb = self.navigationController.navigationBar;
    nb.tintColor = t.accentBright;
    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = t.bg;
    ap.titleTextAttributes = @{ NSForegroundColorAttributeName: t.textPrimary };
    nb.standardAppearance = ap;
    nb.scrollEdgeAppearance = ap;
    [self.tableView reloadData];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = CLDL(@"Флаги TikTok");
    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self;
    self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.searchBar.placeholder = CLDL(@"ключ флага");
    self.definesPresentationContext = YES;
    self.navigationItem.searchController = self.search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    // 2.1.7: «＋» adds an override for a key that is not in the list yet (TikTok reads it later).
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Сбросить всё") style:UIBarButtonItemStylePlain target:self action:@selector(resetAll)],
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addKey)],
    ];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applyTheme) name:CLDSettingsDidChangeNotification object:nil];
    [self applyTheme];
    [self reload];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)reload {
    NSDictionary *seen = CLDFlagsSeen();
    NSDictionary *ov = CLDOverrides();
    self.seenSnap = seen;
    self.ovSnap = ov;
    NSMutableSet *all = [NSMutableSet setWithArray:seen.allKeys];
    [all addObjectsFromArray:ov.allKeys];
    self.keys = [all.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        BOOL oa = ov[a] != nil, ob = ov[b] != nil;
        if (oa != ob) return oa ? NSOrderedAscending : NSOrderedDescending;
        return [a compare:b];
    }];
    [self updateSearchResultsForSearchController:self.search];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)sc {
    NSString *q = sc.searchBar.text;
    if (q.length) {
        NSMutableArray<NSString *> *m = [NSMutableArray array];
        for (NSString *k in self.keys) {
            if ([k rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) [m addObject:k];
        }
        self.shown = m;
    } else {
        self.shown = self.keys;
    }
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.shown.count; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return self.keys.count ? CLDL(@"Ключи, которые TikTok запрашивал: «·» значит в этом запуске, остальные из прошлых. Большинство флагов применяется после перезапуска. Неосторожное значение может сломать часть TikTok, «Как в TikTok» возвращает всё.")
                           : CLDL(@"Пока пусто: полистай TikTok и открой этот экран снова.");
}
static id CLDParseValue(NSString *t);

- (void)addKey {
    __weak typeof(self) ws = self;
    UIAlertController *in = [UIAlertController alertControllerWithTitle:CLDL(@"Новый флаг") message:CLDL(@"ключ и значение: число, текст или JSON") preferredStyle:UIAlertControllerStyleAlert];
    [in addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = CLDL(@"ключ"); tf.autocapitalizationType = UITextAutocapitalizationTypeNone; tf.autocorrectionType = UITextAutocorrectionTypeNo; }];
    [in addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = CLDL(@"значение"); tf.autocapitalizationType = UITextAutocapitalizationTypeNone; tf.autocorrectionType = UITextAutocorrectionTypeNo; }];
    [in addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *win = in;
    [in addAction:[UIAlertAction actionWithTitle:CLDL(@"Сохранить") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *b) {
        UIAlertController *al = win;
        NSString *k = [al.textFields[0].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *t = [al.textFields[1].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!k.length || !t.length) return;
        id parsed = CLDParseValue(t);
        if (parsed) [ws setOverride:parsed forKey:k];
    }]];
    UIViewController *host = self.search.isActive ? (UIViewController *)self.search : self;
    [host presentViewController:in animated:YES completion:nil];
}
// Strip NSNull recursively so NSUserDefaults never throws NSInvalidArgumentException.
static id CLDSanitizePlist(id v) {
    if (!v || v == NSNull.null) return nil;
    if ([v isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        for (id k in (NSDictionary *)v) {
            if (![k isKindOfClass:NSString.class]) continue;
            id sv = CLDSanitizePlist(((NSDictionary *)v)[k]);
            if (sv) d[k] = sv;
        }
        return d;
    }
    if ([v isKindOfClass:NSArray.class]) {
        NSMutableArray *a = [NSMutableArray array];
        for (id x in (NSArray *)v) {
            id sv = CLDSanitizePlist(x);
            if (sv) [a addObject:sv];
        }
        return a;
    }
    if ([v isKindOfClass:NSString.class] || [v isKindOfClass:NSNumber.class] || [v isKindOfClass:NSData.class] || [v isKindOfClass:NSDate.class]) return v;
    return [v description];
}
// A typed value: a number, true / false, JSON (an object or a list), else the text itself.
static id CLDParseValue(NSString *t) {
    NSScanner *scInt = [NSScanner scannerWithString:t];
    long long ll = 0;
    if ([scInt scanLongLong:&ll] && scInt.isAtEnd) return @(ll);
    NSScanner *sc = [NSScanner scannerWithString:t];
    double d = 0;
    if ([sc scanDouble:&d] && sc.isAtEnd && isfinite(d)) return @(d);
    if ([t.lowercaseString isEqualToString:@"true"]) return @YES;
    if ([t.lowercaseString isEqualToString:@"false"]) return @NO;
    if ([t hasPrefix:@"{"] || [t hasPrefix:@"["]) {
        id j = [NSJSONSerialization JSONObjectWithData:[t dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        if (j) return CLDSanitizePlist(j);
    }
    return t;
}
static NSString *CLDShow(id v) {
    if (!v || v == NSNull.null) return @"—";
    if ([v isKindOfClass:NSString.class]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    NSData *d = [NSJSONSerialization isValidJSONObject:v] ? [NSJSONSerialization dataWithJSONObject:v options:0 error:nil] : nil;
    NSString *s = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : [v description];
    return s.length > 80 ? [[s substringToIndex:80] stringByAppendingString:@"…"] : s;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"f"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"f"];
    NSString *k = self.shown[(NSUInteger)ip.row];
    id o = self.ovSnap[k], v = self.seenSnap[k];
    c.backgroundColor = CLDTheme.shared.surface;
    c.textLabel.text = o ? [@"● " stringByAppendingString:k] : CLDFlagFresh(k) ? [@"· " stringByAppendingString:k] : k;
    c.textLabel.textColor = o ? CLDTheme.shared.accentBright : CLDTheme.shared.textPrimary;
    c.textLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightMedium];
    c.textLabel.numberOfLines = 2;
    c.detailTextLabel.text = o ? [NSString stringWithFormat:CLDL(@"MeowTok: %@ · TikTok: %@"), CLDShow(o), CLDShow(v)] : CLDShow(v);
    c.detailTextLabel.textColor = CLDTheme.shared.textMuted;
    return c;
}
- (void)setOverride:(id)v forKey:(NSString *)k {
    NSMutableDictionary *m = [CLDOverrides() mutableCopy];
    if (v) m[k] = v; else [m removeObjectForKey:k];
    [CLDSettings.shared setObject:m forKey:@"flags.overrides"];
    [self reload];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSString *k = self.shown[(NSUInteger)ip.row];
    __weak typeof(self) ws = self;
    id seenVal = self.seenSnap[k];
    id curOv = self.ovSnap[k];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:k message:[CLDL(@"Сейчас: ") stringByAppendingString:CLDShow(seenVal)]
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Включить (1)") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [ws setOverride:@1 forKey:k]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Выключить (0)") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [ws setOverride:@0 forKey:k]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Своё значение…") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *in = [UIAlertController alertControllerWithTitle:k message:CLDL(@"число, текст или JSON") preferredStyle:UIAlertControllerStyleAlert];
        // 2.1.7: the current value is in the field to start from (JSON for objects and lists).
        id cur = ws.ovSnap[k] ?: ws.seenSnap[k];
        NSString *curText = nil;
        if ([cur isKindOfClass:NSString.class]) curText = cur;
        else if ([cur isKindOfClass:NSNumber.class]) curText = [cur stringValue];
        else if (cur && cur != NSNull.null && [NSJSONSerialization isValidJSONObject:cur]) {
            NSData *jd = [NSJSONSerialization dataWithJSONObject:cur options:0 error:nil];
            if (jd) curText = [[NSString alloc] initWithData:jd encoding:NSUTF8StringEncoding];
        }
        [in addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = curText; tf.autocapitalizationType = UITextAutocapitalizationTypeNone; tf.autocorrectionType = UITextAutocorrectionTypeNo; }];
        [in addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
        __weak UIAlertController *win = in;
        [in addAction:[UIAlertAction actionWithTitle:CLDL(@"Сохранить") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *b) {
            NSString *t = [win.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!t.length) return;
            id parsed = CLDParseValue(t);
        if (parsed) [ws setOverride:parsed forKey:k];
        }]];
        UIViewController *host2 = ws.search.isActive ? (UIViewController *)ws.search : ws;
        [host2 presentViewController:in animated:YES completion:nil];
    }]];
    if (curOv)
        [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Как в TikTok") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) { [ws setOverride:nil forKey:k]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [tv cellForRowAtIndexPath:ip];
    ac.popoverPresentationController.sourceView = cell;
    ac.popoverPresentationController.sourceRect = cell.bounds;
    UIViewController *host = self.search.isActive ? (UIViewController *)self.search : self;
    [host presentViewController:ac animated:YES completion:nil];
}
- (void)resetAll {
    if (!self.ovSnap.count) return;
    __weak typeof(self) ws = self;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:CLDL(@"Сбросить всё")
                                                                message:CLDL(@"Вернуть все флаги как в TikTok?")
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Сбросить") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        [CLDSettings.shared setObject:nil forKey:@"flags.overrides"];
        [ws reload];
    }]];
    UIViewController *host = self.search.isActive ? (UIViewController *)self.search : self;
    [host presentViewController:ac animated:YES completion:nil];
}
@end

void CLDShowFlagsEditor(UIViewController *from) {
    if (!from || from.presentedViewController) return;
    CLDFlagsEditor *e = [[CLDFlagsEditor alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:e];
    nav.overrideUserInterfaceStyle = CLDTheme.shared.nothingLight ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    [CLDPickerHost present:nav from:from];
}
