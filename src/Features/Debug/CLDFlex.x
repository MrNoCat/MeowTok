// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Флекс» (debug.flex, 2.0; owner: «в «Дополнительно» новая функция «флекс»: кружок в интерфейсе — нажал, и при нажатии
// на любую часть интерфейса показан её адрес, чтобы я мог сказать «в профиле у ника <адрес> добавь галочку», и ты сразу
// понимал, что хукать; и логи — что поставились хуки, как сработала функция, что с сетью TikTok»).
//
//  • A small draggable circle floats over everything (its own window). Tap it: inspect mode — the next touch anywhere
//    is NOT delivered to TikTok; the view under it is outlined and a card shows its «address»: the class, frame, the
//    chain of classes up to the screen, the owning screen (view controller), its text / accessibility. «Копировать»
//    puts the whole address on the clipboard, ready to paste into a message; «Выше» walks to the parent view.
//  • Hold the circle: the logs — MeowTok's own log (every hook / feature line, CLDLog) and the network list (method,
//    host and path of each NSURLSession request — queries and bodies are never recorded; TikTok's own API mostly goes
//    through its TTNet stack, which NSURLSession does not see). The log is also kept in NSUserDefaults
//    («cld.flex.lastLog») when TikTok goes to the background, so it survives a crash / relaunch.
// Read-only: nothing here changes what TikTok does or sends.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDTheme.h"

static NSString * const kFlexKey = @"debug.flex";

#pragma mark - network list

static NSMutableArray<NSString *> *gNet;
static void CLDNetNote(NSURLRequest *r) {
    if (!r.URL.host) return;
    NSString *line = [NSString stringWithFormat:@"%@ %@ %@%@", [NSDateFormatter localizedStringFromDate:NSDate.date dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterMediumStyle],
                      r.HTTPMethod ?: @"GET", r.URL.host, r.URL.path ?: @""];
    @synchronized (NSURLSession.class) {
        if (!gNet) gNet = [NSMutableArray array];
        [gNet addObject:line];
        if (gNet.count > 300) [gNet removeObjectsInRange:NSMakeRange(0, gNet.count - 300)];
    }
}
static NSString *CLDNetDump(void) {
    @synchronized (NSURLSession.class) { return gNet.count ? [gNet componentsJoinedByString:@"\n"] : @"(пусто)"; }
}

// -resume of the task classes that implement it themselves (class clusters on iOS).
static void CLDHookResume(Class c) {
    SEL sel = @selector(resume);
    unsigned n = 0;
    Method *ms = class_copyMethodList(c, &n);
    Method own = NULL;
    for (unsigned i = 0; i < n; i++) if (method_getName(ms[i]) == sel) { own = ms[i]; break; }
    free(ms);
    if (!own) return;
    __block IMP orig = method_getImplementation(own);
    IMP mine = imp_implementationWithBlock(^(NSURLSessionTask *task) {
        @try { if ([CLDSettings.shared boolForKey:kFlexKey]) CLDNetNote(task.originalRequest ?: task.currentRequest); } @catch (__unused NSException *e) {}
        ((void (*)(id, SEL))orig)(task, sel);
    });
    method_setImplementation(own, mine);
}

#pragma mark - the address of a view

static UIViewController *CLDOwnerVC(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) return (UIViewController *)r;
    return nil;
}
static NSString *CLDShortClass(id o) {
    NSString *n = NSStringFromClass([o class]);
    // Swift names: _TtC17TikTokCommentImpl20QuickEmojisStackView → TikTokCommentImpl.QuickEmojisStackView
    if ([n hasPrefix:@"_TtC"]) {
        NSScanner *sc = [NSScanner scannerWithString:[n substringFromIndex:4]];
        NSMutableArray *parts = [NSMutableArray array];
        NSInteger len = 0;
        while (!sc.isAtEnd && [sc scanInteger:&len] && len > 0 && sc.scanLocation + len <= sc.string.length) {
            [parts addObject:[sc.string substringWithRange:NSMakeRange(sc.scanLocation, len)]];
            sc.scanLocation += len;
        }
        if (parts.count) return [parts componentsJoinedByString:@"."];
    }
    return n;
}
static NSString *CLDViewText(UIView *v) {
    for (NSString *k in @[@"text", @"title", @"attributedText"]) {
        id t = nil;
        @try { if ([v respondsToSelector:NSSelectorFromString(k)]) t = [v valueForKey:k]; } @catch (__unused NSException *e) {}
        if ([t isKindOfClass:NSAttributedString.class]) t = [t string];
        if ([t isKindOfClass:NSString.class] && [t length]) return [t length] > 60 ? [[t substringToIndex:60] stringByAppendingString:@"…"] : t;
    }
    if ([v isKindOfClass:UIButton.class]) return [(UIButton *)v titleForState:UIControlStateNormal];
    return nil;
}
static NSString *CLDAddress(UIView *v) {
    NSMutableString *s = [NSMutableString string];
    CGRect f = [v convertRect:v.bounds toView:nil];
    [s appendFormat:@"%@  (%.0f,%.0f %.0f×%.0f)", CLDShortClass(v), f.origin.x, f.origin.y, f.size.width, f.size.height];
    NSString *t = CLDViewText(v);
    if (t.length) [s appendFormat:@"\nтекст: «%@»", t];
    if (v.accessibilityLabel.length) [s appendFormat:@"\nax: %@", v.accessibilityLabel];
    if (v.accessibilityIdentifier.length) [s appendFormat:@"\naxid: %@", v.accessibilityIdentifier];
    UIViewController *vc = CLDOwnerVC(v);
    if (vc) [s appendFormat:@"\nэкран: %@", CLDShortClass(vc)];
    NSMutableArray *chain = [NSMutableArray array];
    for (UIView *p = v.superview; p && chain.count < 9; p = p.superview) [chain addObject:CLDShortClass(p)];
    if (chain.count) [s appendFormat:@"\nпуть: %@", [chain componentsJoinedByString:@" ‹ "]];
    return s;
}

#pragma mark - the overlay

@interface CLDFlexWindow : UIWindow
@property (nonatomic, strong) UIButton *dot;
@property (nonatomic, strong) UIView *outline, *card;
@property (nonatomic, strong) UILabel *info;
@property (nonatomic) BOOL inspecting;
@property (nonatomic, weak) UIView *picked;
@end

static CLDFlexWindow *gFlex;

static UIWindow *CLDAppWindow(void) {
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow && w != gFlex) return w;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w != gFlex && !w.hidden && w.windowLevel == UIWindowLevelNormal) return w;
    }
    return nil;
}

@implementation CLDFlexWindow
// 2.1.1 (owner: «флекс должен работать не на одно нажатие после активации, а всё время, пока не нажмёшь на
// кружок ещё раз; и выдавать адрес только той кнопки, которую выделил»):
//  • inspect mode stays on after a pick; the circle switches it off. While it is on, the card's buttons work
//    and every other touch picks (nothing reaches TikTok — the circle's colour and a hint say so);
//  • the pick is the element DRAWN under the finger: the deepest visible view whose frame holds the point,
//    topmost first — not TikTok's hit-test target, which is often a full-screen pass-through container;
//  • off inspect mode the card and outline go away with it, so nothing of ours is left over the tab bar.
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *h = [super hitTest:p withEvent:e];
    BOOL onDot = h && [h isDescendantOfView:self.dot];
    BOOL onCard = h && self.card && !self.card.hidden && [h isDescendantOfView:self.card];
    if (onDot || onCard) return h;
    return self.inspecting ? self : nil;
}
static BOOL CLDFlexVisible(UIView *v) {
    return !v.hidden && v.alpha >= 0.01 && !CGRectIsEmpty(v.bounds) && ![v isKindOfClass:CLDFlexWindow.class];
}
// 2.1.31 (owner: «адрес всех настроек только скопировался, сделай, чтобы флекс мог отдельные кнопки показывать», the pick
// was TikTok's _UITouchPassthroughView over the whole screen): a view that draws nothing of its own (no fill, no
// picture, no text, not a control) is a container — the search goes on through what lies under it, and a container is
// picked only when there is nothing else at that point.
static BOOL CLDFlexDraws(UIView *v) {
    if ([v isKindOfClass:UILabel.class] || [v isKindOfClass:UIImageView.class] || [v isKindOfClass:UIControl.class]
        || [v isKindOfClass:UITextView.class] || [v isKindOfClass:UIVisualEffectView.class]) return YES;
    NSString *n = NSStringFromClass(v.class);
    if ([n containsString:@"Passthrough"] || [n containsString:@"TouchFallback"]) return NO;
    UIColor *bg = v.backgroundColor;
    CGFloat a = 0;
    if (bg && (![bg getRed:NULL green:NULL blue:NULL alpha:&a] || a > 0.02)) return YES;
    CALayer *l = v.layer;
    return l.contents != nil || l.borderWidth > 0 || l.sublayers.count > v.subviews.count;
}
// Deepest visible view that draws under the point (window coordinates), topmost sibling first.
static UIView *CLDFlexDrawnAt(UIView *root, CGPoint pw, int depth, UIView **container) {
    if (depth > 60) return nil;
    for (UIView *sv in root.subviews.reverseObjectEnumerator) {
        if (!CLDFlexVisible(sv)) continue;
        CGPoint lp = [sv convertPoint:pw fromView:nil];
        BOOL inside = CGRectContainsPoint(sv.bounds, lp);
        if (!inside && sv.clipsToBounds) continue;
        UIView *deeper = CLDFlexDrawnAt(sv, pw, depth + 1, container);
        if (deeper) return deeper;
        if (inside) {
            if (CLDFlexDraws(sv)) return sv;
            if (container && !*container) *container = sv;
        }
    }
    return nil;
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!self.inspecting) return;
    CGPoint p = [touches.anyObject locationInView:self];
    if (CGRectContainsPoint(self.dot.frame, p)) return;
    UIWindow *app = CLDAppWindow();
    if (!app) return;
    CGPoint pw = [app convertPoint:p fromWindow:self];
    UIView *v = nil;
    UIView *container = nil;
    @try { v = CLDFlexDrawnAt(app, [app convertPoint:pw toView:nil], 0, &container) ?: container; } @catch (__unused NSException *e) {}
    if (!v) v = [app hitTest:pw withEvent:nil];
    if (!v) return;
    [self pick:v];
}
- (void)pick:(UIView *)v {
    self.picked = v;
    CGRect f = [v convertRect:v.bounds toView:nil];
    self.outline.frame = CGRectInset(f, -1, -1);
    self.outline.hidden = NO;
    self.info.text = CLDAddress(v);
    CLDLog(@"flex: %@", [self.info.text stringByReplacingOccurrencesOfString:@"\n" withString:@" | "]);
    [self layoutCard];
    self.card.hidden = NO;
    [[UISelectionFeedbackGenerator new] selectionChanged];
}
- (void)layoutCard {
    CGFloat W = MIN(self.bounds.size.width - 24, 420);
    CGSize s = [self.info sizeThatFits:CGSizeMake(W - 24, CGFLOAT_MAX)];
    CGFloat H = s.height + 24 + 44;
    CGFloat y = CGRectGetMaxY(self.outline.frame) + 10;
    if (y + H > self.bounds.size.height - 30) y = MAX(50, CGRectGetMinY(self.outline.frame) - H - 10);
    self.card.frame = CGRectMake((self.bounds.size.width - W) / 2, y, W, H);
    self.info.frame = CGRectMake(12, 12, W - 24, s.height);
    CGFloat bw = (W - 24 - 16) / 3;
    NSArray *btns = [self.card.subviews filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"self isKindOfClass: %@", UIButton.class]];
    for (NSUInteger i = 0; i < btns.count; i++) ((UIView *)btns[i]).frame = CGRectMake(12 + i * (bw + 8), H - 44, bw, 34);
}
- (void)restyleDot {
    self.dot.backgroundColor = self.inspecting ? CLDTheme.shared.accentBright : [UIColor colorWithWhite:0.1 alpha:0.75];
    [self.dot setImage:[UIImage systemImageNamed:self.inspecting ? @"scope" : @"hand.point.up.left"] forState:UIControlStateNormal];
}
- (void)dotTapped {
    self.inspecting = !self.inspecting;
    self.card.hidden = YES;
    self.outline.hidden = YES;
    [self restyleDot];
    [self showHint:self.inspecting ? @"Осмотр включён: касание выделяет элемент. Кружок — выключить" : @"Осмотр выключен"];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}
- (void)showHint:(NSString *)text {
    UILabel *l = (UILabel *)[self.rootViewController.view viewWithTag:4711];
    if (!l) {
        l = [UILabel new];
        l.tag = 4711;
        l.numberOfLines = 0;
        l.textAlignment = NSTextAlignmentCenter;
        l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        l.textColor = UIColor.whiteColor;
        l.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.9];
        l.layer.cornerRadius = 12;
        l.clipsToBounds = YES;
        l.userInteractionEnabled = NO;
        [self.rootViewController.view addSubview:l];
    }
    l.text = text;
    CGFloat W = MIN(self.bounds.size.width - 40, 360);
    CGSize s = [l sizeThatFits:CGSizeMake(W - 24, CGFLOAT_MAX)];
    l.frame = CGRectMake((self.bounds.size.width - W) / 2, self.safeAreaInsets.top + 8, W, s.height + 16);
    l.alpha = 1;
    [l.layer removeAllAnimations];
    [UIView animateWithDuration:0.35 delay:2.2 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ l.alpha = 0; } completion:nil];
}
- (void)copyTapped { UIPasteboard.generalPasteboard.string = self.info.text; [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess]; }
- (void)upTapped { if (self.picked.superview) [self pick:self.picked.superview]; }
- (void)closeTapped { self.card.hidden = YES; self.outline.hidden = YES; }
- (void)dragged:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self];
    CGFloat nx = MAX(22, MIN(self.bounds.size.width - 22, self.dot.center.x + t.x));
    CGFloat ny = MAX(self.safeAreaInsets.top + 22, MIN(self.bounds.size.height - self.safeAreaInsets.bottom - 22, self.dot.center.y + t.y));
    self.dot.center = CGPointMake(nx, ny);
    [g setTranslation:CGPointZero inView:self];
}
- (void)held:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIViewController *top = CLDAppWindow().rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!top) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Флекс · логи"
                                                                message:@"Журнал MeowTok (хуки, функции) и запросы NSURLSession (метод, хост, путь)."
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"Скопировать журнал MeowTok" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIPasteboard.generalPasteboard.string = [CLDLogger dump]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Скопировать сеть" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIPasteboard.generalPasteboard.string = CLDNetDump(); }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Журнал прошлого запуска" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIPasteboard.generalPasteboard.string = [NSUserDefaults.standardUserDefaults stringForKey:@"cld.flex.lastLog"] ?: @"(пусто)"; }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    if (ac.popoverPresentationController) {
        ac.popoverPresentationController.sourceView = top.view;
        ac.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMidY(top.view.bounds), 1, 1);
        ac.popoverPresentationController.permittedArrowDirections = 0;
    }
    [top presentViewController:ac animated:YES completion:nil];
}
@end

static UIButton *CLDCardButton(NSString *title, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    b.tintColor = UIColor.whiteColor;
    b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
    b.layer.cornerRadius = 10;
    [b addTarget:gFlex action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

static void CLDFlexShow(BOOL on) {
    if (!on) { gFlex.hidden = YES; gFlex = nil; return; }
    if (gFlex) return;
    UIWindowScene *scene = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if ([sc isKindOfClass:UIWindowScene.class]) {
            scene = (UIWindowScene *)sc;
            if (sc.activationState == UISceneActivationStateForegroundActive) break;
        }
    }
    if (!scene) return;
    gFlex = [[CLDFlexWindow alloc] initWithWindowScene:scene];
    gFlex.windowLevel = UIWindowLevelAlert + 5;
    gFlex.backgroundColor = UIColor.clearColor;
    UIViewController *root = [UIViewController new];
    root.view.backgroundColor = UIColor.clearColor;
    gFlex.rootViewController = root;
    gFlex.hidden = NO;
    UIView *host = root.view;

    gFlex.outline = [UIView new];
    gFlex.outline.userInteractionEnabled = NO;
    gFlex.outline.layer.borderWidth = 2;
    gFlex.outline.layer.borderColor = UIColor.systemPinkColor.CGColor;
    gFlex.outline.backgroundColor = [UIColor.systemPinkColor colorWithAlphaComponent:0.12];
    gFlex.outline.hidden = YES;
    [host addSubview:gFlex.outline];

    gFlex.card = [UIView new];
    gFlex.card.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.94];
    gFlex.card.layer.cornerRadius = 16;
    gFlex.card.hidden = YES;
    gFlex.info = [UILabel new];
    gFlex.info.numberOfLines = 0;
    gFlex.info.textColor = UIColor.whiteColor;
    gFlex.info.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    [gFlex.card addSubview:gFlex.info];
    [gFlex.card addSubview:CLDCardButton(@"Копировать", @selector(copyTapped))];
    [gFlex.card addSubview:CLDCardButton(@"Выше", @selector(upTapped))];
    [gFlex.card addSubview:CLDCardButton(@"Готово", @selector(closeTapped))];
    [host addSubview:gFlex.card];

    gFlex.dot = [UIButton buttonWithType:UIButtonTypeSystem];
    gFlex.dot.frame = CGRectMake(host.bounds.size.width - 62, host.bounds.size.height * 0.62, 46, 46);
    gFlex.dot.layer.cornerRadius = 23;
    gFlex.dot.tintColor = UIColor.whiteColor;
    gFlex.dot.layer.borderWidth = 1;
    gFlex.dot.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
    [gFlex.dot addTarget:gFlex action:@selector(dotTapped) forControlEvents:UIControlEventTouchUpInside];
    [gFlex.dot addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:gFlex action:@selector(dragged:)]];
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:gFlex action:@selector(held:)];
    hold.minimumPressDuration = 0.5;
    [gFlex.dot addGestureRecognizer:hold];
    [host addSubview:gFlex.dot];
    [gFlex restyleDot];
    CLDLog(@"flex: on (tap the circle, then any element; hold the circle for logs)");
}

void CLDFlexApply(void) { CLDFlexShow([CLDSettings.shared boolForKey:kFlexKey]); }

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    for (NSString *cn in @[@"__NSCFLocalSessionTask", @"__NSCFURLSessionTask", @"NSURLSessionTask"]) {
        Class c = objc_getClass(cn.UTF8String);
        if (c) CLDHookResume(c);
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDFlexApply();
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { CLDFlexApply(); }];
        // The log survives a crash / relaunch only when the developer inspector is explicitly enabled.
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            if (![CLDSettings.shared boolForKey:kFlexKey]) {
                if ([NSUserDefaults.standardUserDefaults objectForKey:@"cld.flex.lastLog"]) {
                    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"cld.flex.lastLog"];
                }
                return;
            }
            NSString *d = [CLDLogger dump];
            if (d.length > 200000) d = [d substringFromIndex:d.length - 200000];
            [NSUserDefaults.standardUserDefaults setObject:d forKey:@"cld.flex.lastLog"];
        }];
    });
}
