// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Запоминать скорость» (speed.remember, 2.1.4, owner: «поставил 0.5, листаешь дальше — и там тоже 0.5»).
// TikTok's players take the rate through -setPlaybackRate: / -setPlaybackSpeed: (AWEVideoPlayerController, IESOwnPlayer-
// Wrapper, TTVideoEnginePlayer — which one plays depends on the build / A/B). A rate set on a player that has been
// playing for a while is the user's choice and is remembered; every player that starts playing later gets it.
// A new player starting at 1× without a call is what TikTok does on the next video — that is what we undo.
// The argument type (float or double) is read from the method itself, so the value always arrives intact.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <stdatomic.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL CLDSpeedOn(void) { return [CLDSettings.shared boolForKey:@"speed.remember"]; }
static double CLDSpeedWanted(void) {
    id v = [CLDSettings.shared objectForKey:@"speed.last"];
    double r = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 1.0;
    return r >= 0.25 && r <= 4.0 ? r : 1.0;
}

static const void *kStartedKey = &kStartedKey;   // when this player last started playing
static __thread BOOL gApplying = NO;

typedef struct {
    Class cls;
    SEL set;
    _Atomic(IMP) orig;
    char type;
    SEL play;
    _Atomic(IMP) origPlay;
    _Atomic(IMP) origStop;
    _Atomic(IMP) origPrepare;
} CLDSpeedHook;
static CLDSpeedHook gHooks[6];
static _Atomic int gHookCount = 0;

// 2.1.9 (owner: «в ленте видео загружаются, но не показываются, просто зависают»): the hook is found by the player's
// class, never by the selector. TikTok 47.8 swaps -[TTVideoEngine play] with its own -perf_play after the mod hooked it,
// so the mod's IMP is then called as «perf_play»: a lookup by `_cmd` found nothing and the original -play never ran.
static CLDSpeedHook *CLDHookFor(id obj) {
    int count = atomic_load_explicit(&gHookCount, memory_order_acquire);
    CLDSpeedHook *best = NULL;
    for (int i = 0; i < count; i++)
        if ([obj isKindOfClass:gHooks[i].cls] && (!best || [gHooks[i].cls isSubclassOfClass:best->cls])) best = &gHooks[i];
    return best;
}

static void CLDNoteRate(id self, double r) {
    if (gApplying || !CLDSpeedOn() || r < 0.25 || r > 4.0) return;
    NSNumber *t = objc_getAssociatedObject(self, kStartedKey);
    if (!t || CACurrentMediaTime() - t.doubleValue < 0.8) return;   // TikTok setting up a fresh player — not a choice
    if (fabs(r - CLDSpeedWanted()) < 0.001) return;
    [CLDSettings.shared setQuietObject:@(r) forKey:@"speed.last"];
    CLDLog(@"speed: remembered %.2f×", r);
}

static void cld_setRateF(id self, SEL _cmd, float r) {
    CLDSpeedHook *h = CLDHookFor(self);
    CLDNoteRate(self, r);
    IMP orig = h ? atomic_load_explicit(&h->orig, memory_order_acquire) : NULL;
    if (orig) ((void (*)(id, SEL, float))orig)(self, _cmd, r);
}
static void cld_setRateD(id self, SEL _cmd, double r) {
    CLDSpeedHook *h = CLDHookFor(self);
    CLDNoteRate(self, r);
    IMP orig = h ? atomic_load_explicit(&h->orig, memory_order_acquire) : NULL;
    if (orig) ((void (*)(id, SEL, double))orig)(self, _cmd, r);
}

static void CLDApplyRate(id self, CLDSpeedHook *h) {
    double r = CLDSpeedWanted();
    if (!CLDSpeedOn() || fabs(r - 1.0) < 0.001 || !h) return;
    IMP orig = atomic_load_explicit(&h->orig, memory_order_acquire);
    if (!orig) return;
    BOOL prev = gApplying;
    gApplying = YES;
    @try {
        if (h->type == 'f') ((void (*)(id, SEL, float))orig)(self, h->set, (float)r);
        else ((void (*)(id, SEL, double))orig)(self, h->set, r);
    } @catch (__unused NSException *e) {}
    gApplying = prev;
}

static void cld_play(id self, SEL _cmd) {
    CLDSpeedHook *h = CLDHookFor(self);
    objc_setAssociatedObject(self, kStartedKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN);
    IMP origPlay = h ? atomic_load_explicit(&h->origPlay, memory_order_acquire) : NULL;
    if (origPlay) ((void (*)(id, SEL))origPlay)(self, _cmd);
    if (h) CLDApplyRate(self, h);
}

static void cld_stop(id self, SEL _cmd) {
    // Clear started timestamp on stop/reuse so TikTok resetting speed to 1.0x before next play is not saved as user choice.
    objc_setAssociatedObject(self, kStartedKey, nil, OBJC_ASSOCIATION_RETAIN);
    CLDSpeedHook *h = CLDHookFor(self);
    IMP origStop = h ? atomic_load_explicit(&h->origStop, memory_order_acquire) : NULL;
    if (origStop) ((void (*)(id, SEL))origStop)(self, _cmd);
}

static void cld_prepare(id self, SEL _cmd) {
    objc_setAssociatedObject(self, kStartedKey, nil, OBJC_ASSOCIATION_RETAIN);
    CLDSpeedHook *h = CLDHookFor(self);
    IMP origPrep = h ? atomic_load_explicit(&h->origPrepare, memory_order_acquire) : NULL;
    if (origPrep) ((void (*)(id, SEL))origPrep)(self, _cmd);
}

// Our IMP on THIS class only (an inherited method gets an override, the superclass stays untouched).
static IMP CLDReplace(Class c, SEL s, IMP n) {
    Method m = class_getInstanceMethod(c, s);
    IMP old = method_getImplementation(m);
    if (!class_addMethod(c, s, n, method_getTypeEncoding(m))) old = method_setImplementation(m, n);
    return old;
}

static void CLDHookPlayer(NSString *clsName, NSString *setName) {
    int idx = atomic_load_explicit(&gHookCount, memory_order_relaxed);
    if (idx >= 6) return;
    Class c = NSClassFromString(clsName);
    SEL set = NSSelectorFromString(setName), play = @selector(play);
    Method ms = c ? class_getInstanceMethod(c, set) : NULL;
    Method mp = c ? class_getInstanceMethod(c, play) : NULL;
    if (!ms || !mp) return;
    // Skip if this class shares an inheritance relation with an already hooked class (prevents [super play] recursion).
    for (int i = 0; i < idx; i++) {
        if ([c isSubclassOfClass:gHooks[i].cls] || [gHooks[i].cls isSubclassOfClass:c]) return;
    }
    char t[8] = {0};
    method_getArgumentType(ms, 2, t, sizeof t);
    if (t[0] != 'f' && t[0] != 'd') { CLDLog(@"speed: %@ -%@ takes '%s' — not hooked", clsName, setName, t); return; }
    CLDSpeedHook *h = &gHooks[idx];
    h->cls = c; h->set = set; h->type = t[0]; h->play = play;
    atomic_store_explicit(&h->orig, method_getImplementation(ms), memory_order_relaxed);
    atomic_store_explicit(&h->origPlay, method_getImplementation(mp), memory_order_relaxed);
    Method mStop = class_getInstanceMethod(c, @selector(stop));
    Method mPrep = class_getInstanceMethod(c, @selector(prepareToPlay));
    if (mStop) atomic_store_explicit(&h->origStop, method_getImplementation(mStop), memory_order_relaxed);
    if (mPrep) atomic_store_explicit(&h->origPrepare, method_getImplementation(mPrep), memory_order_relaxed);
    atomic_store_explicit(&gHookCount, idx + 1, memory_order_release);
    IMP oldSet = CLDReplace(c, set, t[0] == 'f' ? (IMP)cld_setRateF : (IMP)cld_setRateD);
    atomic_store_explicit(&h->orig, oldSet, memory_order_release);
    IMP oldPlay = CLDReplace(c, play, (IMP)cld_play);
    atomic_store_explicit(&h->origPlay, oldPlay, memory_order_release);
    if (mStop) {
        IMP oldStop = CLDReplace(c, @selector(stop), (IMP)cld_stop);
        atomic_store_explicit(&h->origStop, oldStop, memory_order_release);
    }
    if (mPrep) {
        IMP oldPrep = CLDReplace(c, @selector(prepareToPlay), (IMP)cld_prepare);
        atomic_store_explicit(&h->origPrepare, oldPrep, memory_order_release);
    }
}

BOOL CLDModDisabled(void);
__attribute__((constructor)) static void CLDRememberSpeedInit(void) {
    if (CLDModDisabled()) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDHookPlayer(@"AWEVideoPlayerController", @"setPlaybackRate:");
        CLDHookPlayer(@"IESOwnPlayerWrapper", @"setPlaybackRate:");
        CLDHookPlayer(@"TTVideoEnginePlayer", @"setPlaybackSpeed:");
        // 2.1.8 (owner: «сохранять скорость воспроизведения не работает»): TikTok 47.8 plays through its TTKMedia stack,
        // which ends in the engine itself — -[TTVideoEngine setPlaybackSpeed:] / -play — none of the players above.
        CLDHookPlayer(@"TTVideoEngine", @"setPlaybackSpeed:");
        CLDLog(@"speed: %d player(s) hooked", atomic_load_explicit(&gHookCount, memory_order_relaxed));
    });
}
