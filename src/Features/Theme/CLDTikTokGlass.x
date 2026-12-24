// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Liquid Glass» design → TikTok's glass sheets + a full-screen feed under MeowTok's glass capsule (0.105; first 0.102, owner's video «ливкид глас.mp4»: the floating glass
// tab bar of iOS 26 with every tab titled, the video running UNDER it with no black strip, the selected tab a lens
// that can be held and dragged; «и так со всеми панелями»).
//
// TikTok 47.7 already ships all of that, behind its server experiments (TikTokTabBarBasic, TTKTabBarLiquidGlassConfig.swift):
//   • the tab bar: experiment «ttk_tabbar_liquid_glass_config» — a dictionary whose keys switch the glass bar on
//     («ttk_tabbar_liquid_glass_enabled»), allow it with the regular (non-full-screen) layout, keep the titles under
//     the icons, scale it on scroll, and list the tabs that keep a FULL black bar under the glass
//     («ttk_tabbar_liquid_glass_full_bar_background_tabs» — the black strip the owner wants gone);
//   • sheets, menus, popovers, dialogs, toasts, modals: TUXExperiments' cached switches (_isLiquidGlass…Enabled).
// The environment checks stay TikTok's (iOS 26+, a full-screen window, not a fold): on an older iOS nothing changes.
//
// With the «Liquid Glass» design chosen in MeowTok, this module answers those experiments as «on» (TikTok's Swift reads
// them through +[BDABTestManager getExperimentValueForKey:withExposure:], as for the comment reposts), forces the
// cached TUX switches, and never lets a tab keep the full bar background. MeowTok's own capsule steps aside while
// TikTok's glass bar is up (CLDM3Hook asks CLDTikTokGlassBarUp) — two bars on top of each other never show.
// TikTok decides its bar at launch: switching the design takes effect after TikTok is restarted.
//
// VERIFY ON DEVICE: that the experiment answers reach TikTok's Swift config (log «glass ab: …»), the drag of the lens
// (UIKit's own on the glass bar), the video under the bar.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL gGlass = NO;   // design «Liquid Glass» at launch, on iOS 26+

BOOL CLDTikTokGlassOn(void) { return gGlass; }

// 0.105 (owner: «стекло не прозрачное, вкладку нельзя зажать и перетащить, видео должно быть на весь экран, таббар без
// чёрной подложки»): TikTok's own glass tab bar is NOT forced any more — what came up was TikTok's chrome (no drag,
// not see-through), or nothing at all. The bar is always MeowTok's capsule (CLDM3Hook: clear glass, a lens held and
// dragged across the tabs). TikTok's glass sheets / menus / toasts stay (TUXGlass below).
BOOL CLDTikTokGlassBarUp(UIView *bar) { (void)bar; return NO; }

// The feed under the bar. TikTok lays its home feed out ABOVE the tab bar (owner's dump: the list 769 pt in an 852 pt
// screen — the black strip under the bar is simply the empty space below the list, the bar's own background is already
// transparent). With «Liquid Glass» the list reaches the bottom of the screen and each page is that tall, so the video
// runs under the glass; the caption / buttons are lifted above the capsule by CLDM3Hook (M3Lift), as in the Friends tab.
static BOOL gGlassFeed = NO;
static BOOL CLDGlassGap(CGFloat gap) { return gap >= 40 && gap <= 130; }

@interface AWENewFeedTableView : UITableView
@end

%group GlassFeed
%hook AWENewFeedTableView
- (void)setFrame:(CGRect)f {
    UIView *sup = ((UIView *)self).superview;
    if (sup && f.origin.y <= 2 && f.size.height > 300 && fabs(f.size.width - sup.bounds.size.width) < 2) {
        CGFloat gap = sup.bounds.size.height - CGRectGetMaxY(f);
        if (CLDGlassGap(gap)) f.size.height = sup.bounds.size.height - f.origin.y;
    }
    CGFloat oldRow = ((UITableView *)self).rowHeight;
    %orig(f);
    UITableView *tv = (UITableView *)self;
    // Pages as tall as the list (TikTok sets the row height to the old, shorter list).
    if (oldRow > 300 && fabs(oldRow - tv.bounds.size.height) > 0.5 && CLDGlassGap(tv.bounds.size.height - oldRow)) tv.rowHeight = tv.bounds.size.height;
}
- (void)didMoveToSuperview {
    %orig;
    UIView *v = (UIView *)self;
    if (v.superview) [v setFrame:v.frame];
}
- (void)setRowHeight:(CGFloat)h {
    UITableView *tv = (UITableView *)self;
    CGFloat H = tv.bounds.size.height, old = tv.rowHeight;
    if (h > 300 && H > h && CLDGlassGap(H - h)) h = H;
    if (fabs(h - old) < 0.5) { %orig(h); return; }
    // The page on screen stays the page on screen.
    NSInteger page = old > 1 ? lround(tv.contentOffset.y / old) : 0;
    %orig(h);
    if (old > 300 && page >= 0) [tv setContentOffset:CGPointMake(tv.contentOffset.x, page * h) animated:NO];
}
%end
%hook AWENewFeedTableViewController
- (double)cellHeight {
    double h = %orig;
    @try {
        UITableView *tv = [(id)self valueForKey:@"tableView"];
        CGFloat H = [tv isKindOfClass:UITableView.class] ? tv.bounds.size.height : 0;
        if (h > 300 && H > h && CLDGlassGap(H - h)) return H;
    } @catch (__unused NSException *e) {}
    return h;
}
%end
%end   // GlassFeed

// Sheets, menus, popovers, dialogs, toasts, modals, in-app pushes: TUXExperiments caches each answer in a stored
// Bool? (nil = not asked yet). Written «true» once the shared object exists; its getters say YES too.
%group TUXGlass
%hook _TtC12TUXSwiftBase14TUXExperiments
- (BOOL)isLiquidGlassButtonEnabled { return YES; }
- (BOOL)isLiquidGlassMenuEnabled { return YES; }
- (BOOL)isLiquidGlassIntroPanelEnabled { return YES; }
- (BOOL)isLiquidGlassToastEnabled { return YES; }
- (BOOL)isLiquidGlassCenterToastEnabled { return YES; }
- (BOOL)isLiquidGlassBottomToastEnabled { return YES; }
- (BOOL)isLiquidGlassFloatingNoticeEnabled { return YES; }
- (BOOL)isLiquidGlassInAppPushEnabled { return YES; }
- (BOOL)isLiquidGlassModalEnabled { return YES; }
- (BOOL)isLiquidGlassPopoverEnabled { return YES; }
- (BOOL)isLiquidGlassSheetEnabled { return YES; }
- (BOOL)isLiquidGlassDialogEnabled { return YES; }
%end
%end

static void CLDForceTUXSwitches(void) {
    Class c = objc_getClass("_TtC12TUXSwiftBase14TUXExperiments");
    SEL sh = sel_registerName("shared");
    if (!c || ![c respondsToSelector:sh]) return;
    Method sm = class_getClassMethod(c, sh);
    if (!sm || method_getNumberOfArguments(sm) != 2) return;
    char ret[16] = {0};
    method_getReturnType(sm, ret, sizeof ret);
    if (ret[0] != '@') return;
    id ex = nil;
    @try { ex = ((id (*)(id, SEL))objc_msgSend)(c, sh); } @catch (__unused NSException *e) {}
    if (!ex || ![ex isKindOfClass:c]) return;
    size_t instSize = class_getInstanceSize(object_getClass(ex));
    if (instSize <= sizeof(Class)) return;
    unsigned n = 0;
    Ivar *ivars = class_copyIvarList(c, &n);
    int set = 0;
    for (unsigned i = 0; i < n; i++) {
        const char *name = ivar_getName(ivars[i]);
        const char *enc = ivar_getTypeEncoding(ivars[i]);
        ptrdiff_t off = ivar_getOffset(ivars[i]);
        if (!name || strncmp(name, "_isLiquidGlass", 14) != 0) continue;
        if (off < (ptrdiff_t)sizeof(Class) || (size_t)off >= instSize) continue;
        BOOL explicitBool = (enc && (enc[0] == 'B' || enc[0] == 'c') && enc[1] == '\0');
        // Swift `Bool?` (Optional<Bool>) ivars carry empty/NULL ObjC type encoding and store 0=false, 1=true, 2=nil.
        BOOL swiftOptBool = (!enc || enc[0] == '\0');
        if (explicitBool) {
            *((uint8_t *)(__bridge void *)ex + off) = 1;
            set++;
        } else if (swiftOptBool) {
            uint8_t cur = *((uint8_t *)(__bridge void *)ex + off);
            if (cur <= 2) {
                *((uint8_t *)(__bridge void *)ex + off) = 1;
                set++;
            }
        }
    }
    free(ivars);
    CLDLog(@"glass: %d TUX glass switches on", set);
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    NSInteger design = [CLDSettings.shared integerForKey:@"design.style"];
    BOOL ios26 = [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){26, 0, 0}];
    // The full-screen feed goes with the glass capsule (the lift that keeps the caption above it lives there).
    // 2.0 (owner's photo: «видео просто спускается вниз, и описание тоже — убери это»): TikTok centres a landscape
    // video in the taller page and keeps its caption at the page's bottom, under the capsule. The full-screen feed is
    // off; the code stays for a later, proper version.
    gGlassFeed = NO && design == 1 && [CLDSettings.shared boolForKey:@"feature.m3TabBar"];
    if (gGlassFeed) { CLDLog(@"glass: full-screen feed under the capsule"); %init(GlassFeed); }
    gGlass = design == 1 && ios26;
    if (!gGlass) return;
    CLDLog(@"glass: TikTok's glass sheets and menus");
    if (objc_getClass("_TtC12TUXSwiftBase14TUXExperiments")) %init(TUXGlass);
    dispatch_async(dispatch_get_main_queue(), ^{ CLDForceTUXSwitches(); });
}
