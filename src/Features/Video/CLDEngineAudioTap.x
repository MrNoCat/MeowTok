// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.7: the sound of the video for «Пропуск спонсоров» and «Вибрация в такт», read from TikTok's player itself
// (CLDSponsorAudio.m, «TikTok's player audio processor»). When TikTok gives an engine its own audio processor (its
// loudness meter), the mod's goes in front of it; an engine TikTok gives none gets the mod's alone before it plays,
// while one of those two features is on. The sound is only read.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDLogger.h"

void *CLDSponsorEngineWrap(void *inner);
BOOL CLDSponsorAudioWanted(void);
static const void *kTapKey = &kTapKey;

%hook TTVideoEngine
- (void)setAudioProcessor:(void *)wrapper {
    // 2.1.9: TikTok's processor goes through untouched while no listener runs (ad skip by sound, beat vibration,
    // phrases); an engine TikTok gave one is never given the mod's alone later.
    objc_setAssociatedObject(self, kTapKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!CLDSponsorAudioWanted()) { %orig; return; }
    void *mine = CLDSponsorEngineWrap(wrapper);
    static int n;
    if (n++ < 3) CLDLog(@"sponsor sound: player audio processor %@", wrapper && mine != wrapper ? @"in front of TikTok's" : @"set");
    %orig(mine);
}
- (void)play {
    if (CLDSponsorAudioWanted() && !objc_getAssociatedObject(self, kTapKey)) {
        objc_setAssociatedObject(self, kTapKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        void *mine = CLDSponsorEngineWrap(NULL);
        if (mine) ((void (*)(id, SEL, void *))objc_msgSend)(self, NSSelectorFromString(@"setAudioProcessor:"), mine);
    }
    %orig;
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    Class e = objc_getClass("TTVideoEngine");
    Method m = e ? class_getInstanceMethod(e, NSSelectorFromString(@"setAudioProcessor:")) : NULL;
    if (!m || !class_getInstanceMethod(e, NSSelectorFromString(@"play"))) return;
    // Only the build whose processor is known: one pointer argument (^{EngineAudioWrapper=^?^?^?^?^v}).
    const char *types = method_getTypeEncoding(m);
    if (!types || !strstr(types, "EngineAudioWrapper=^?^?^?^?^v")) { CLDLog(@"sponsor sound: unknown player processor %s, not used", types ?: "?"); return; }
    %init;
}
