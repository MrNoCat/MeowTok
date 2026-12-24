// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// Reads decoded video audio directly from TikTok's TTVideoEngine audio processor for SponsorBlock
// (sound fingerprints + offline speech) and Beat Haptics. Never blocks or alters audio output.
// Fix: only marks an engine as tapped once our wrapper is ACTUALLY installed (prevents pooled
// engines from being skipped forever when created before CLDSponsorAudioRun finishes).
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

void *CLDSponsorEngineWrap(void *inner);
BOOL CLDSponsorAudioWanted(void);
static const void *kTapKey = &kTapKey;
static const void *kForeignProcKey = &kForeignProcKey;

static inline BOOL CLDShouldTapAudio(void) {
    if (CLDSponsorAudioWanted()) return YES;
    return [CLDSettings.shared boolForKey:@"sponsor.skip"] || [CLDSettings.shared boolForKey:@"vibe.beat"];
}

static void CLDEnsureTapInstalled(id engine) {
    if (!CLDShouldTapAudio()) return;
    @synchronized(engine) {
        if (objc_getAssociatedObject(engine, kTapKey) || objc_getAssociatedObject(engine, kForeignProcKey)) return;
        void *mine = CLDSponsorEngineWrap(NULL);
        if (mine) {
            objc_setAssociatedObject(engine, kTapKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ((void (*)(id, SEL, void *))objc_msgSend)(engine, NSSelectorFromString(@"setAudioProcessor:"), mine);
        }
    }
}

%hook TTVideoEngine
- (void)setAudioProcessor:(void *)wrapper {
    @synchronized(self) {
        if (!wrapper) {
            objc_setAssociatedObject(self, kTapKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(self, kForeignProcKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            %orig(NULL);
            return;
        }
        if (!CLDShouldTapAudio()) {
            // Remember TikTok installed its own processor so prepareToPlay/play never clobbers it with NULL-inner.
            objc_setAssociatedObject(self, kForeignProcKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            %orig(wrapper);
            return;
        }
        void *mine = CLDSponsorEngineWrap(wrapper);
        objc_setAssociatedObject(self, kTapKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(self, kForeignProcKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static int n;
        if (n++ < 3) CLDLog(@"sponsor sound: player audio processor %@", wrapper && mine != wrapper ? @"in front of TikTok's" : @"set");
        %orig(mine);
    }
}
- (void)prepareToPlay {
    CLDEnsureTapInstalled(self);
    %orig;
}
- (void)play {
    CLDEnsureTapInstalled(self);
    %orig;
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    Class e = objc_getClass("TTVideoEngine");
    Method m = e ? class_getInstanceMethod(e, NSSelectorFromString(@"setAudioProcessor:")) : NULL;
    if (!m || !class_getInstanceMethod(e, NSSelectorFromString(@"play"))) return;
    const char *types = method_getTypeEncoding(m);
    if (!types || !strstr(types, "EngineAudioWrapper=^?^?^?^?^v")) {
        CLDLog(@"sponsor sound: unknown player processor %s, not used", types ?: "?");
        return;
    }
    %init;
}
