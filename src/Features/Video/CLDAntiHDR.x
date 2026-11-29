// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Анти-HDR» (video.antiHDR, 2.1.6, owner: «если видео в рекомендациях HDR, оно показывается как обычное, без бешеной
// яркости»). An HDR video reaches the screen in three steps, and each is answered «no» while the switch is on:
//   1. TikTok's player picks the HDR stream when it has one (-[TTVideoEngine setPreferSpdl4HDR:]) — it is asked for the
//      ordinary one;
//   2. TikTok's HDR component (TTKMediaHDRComponent) puts the player into its HDR mode and turns the screen's brightness
//      up while it plays — neither happens;
//   3. what is still HDR is drawn without the extended range (EDR): Metal layers and layers asking for extended dynamic
//      range are kept to the standard one, HDR pictures in image views to their standard version (iOS 17+).
// Off: TikTok's own behaviour, untouched.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL CLDAntiHDROn(void) { return [CLDSettings.shared boolForKey:@"video.antiHDR"]; }

%group AntiHDREngine
%hook TTVideoEngine
- (void)setPreferSpdl4HDR:(BOOL)prefer {
    %orig(CLDAntiHDROn() ? NO : prefer);
}
%end
%end

%group AntiHDRComponent
%hook TTKMediaHDRComponent
- (void)setEnablePlayHDRMode {
    if (CLDAntiHDROn()) { static int n; if (n++ < 2) CLDLog(@"anti-HDR: TikTok's HDR mode skipped"); return; }
    %orig;
}
- (void)p_adjustBrightnessWhenPlayed {
    if (CLDAntiHDROn()) return;   // the screen keeps the brightness the user set
    %orig;
}
%end
%end

%group AntiHDRMetal
%hook CAMetalLayer
- (void)setWantsExtendedDynamicRangeContent:(BOOL)on {
    %orig(CLDAntiHDROn() ? NO : on);
}
%end
%end

%group AntiHDRLayer
%hook CALayer
- (void)setWantsExtendedDynamicRangeContent:(BOOL)on {
    %orig(CLDAntiHDROn() ? NO : on);
}
%end
%end

%group AntiHDRImages
%hook UIImageView
- (void)setPreferredImageDynamicRange:(NSInteger)range {
    %orig(CLDAntiHDROn() ? 0 : range);   // 0 = UIImageDynamicRangeStandard
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    SEL edr = NSSelectorFromString(@"setWantsExtendedDynamicRangeContent:");
    if (objc_getClass("TTVideoEngine") && class_getInstanceMethod(objc_getClass("TTVideoEngine"), NSSelectorFromString(@"setPreferSpdl4HDR:"))) %init(AntiHDREngine);
    if (objc_getClass("TTKMediaHDRComponent")) %init(AntiHDRComponent);
    if (class_getInstanceMethod(CAMetalLayer.class, edr)) %init(AntiHDRMetal);
    if (class_getInstanceMethod(CALayer.class, edr)) %init(AntiHDRLayer);
    if (class_getInstanceMethod(UIImageView.class, NSSelectorFromString(@"setPreferredImageDynamicRange:"))) %init(AntiHDRImages);
}
