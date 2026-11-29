// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDBurnInGuard — OLED anti burn-in: every 20 s drifts all app windows along a
// non-repeating Lissajous path so static elements don't sit on the same pixels.
// Opt-in (feature.oledShift). Amplitude = oled.intensity (points, 1…4).
#import <Foundation/Foundation.h>

@interface CLDBurnInGuard : NSObject
+ (instancetype)shared;
- (void)refresh;   // start or stop based on current settings
// A system window (Files, share, photo picker…) is about to show: every window back to identity
// right now — it is hosted in our window, and a scaled / shifted window leaves it deaf to touches.
- (void)holdForSheet;
@end
