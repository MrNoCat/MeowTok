// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// 2.1.47 (owner: «мод нагревает телефон … не убирай анимации»): endless decorative animations ask for no more frames
// than they need. A slow turn or glide looks the same at 60 Hz as at 120, a fade the same at 30; the screen can then
// run at the video's rate instead of 120 Hz whenever such a layer is visible.
#pragma once
#import <QuartzCore/QuartzCore.h>

static inline void CLDCapRate(CAAnimation *a, float hz) {
    if (!a) return;
    if (@available(iOS 15.0, *)) a.preferredFrameRateRange = CAFrameRateRangeMake(hz / 2, hz, hz);
}
