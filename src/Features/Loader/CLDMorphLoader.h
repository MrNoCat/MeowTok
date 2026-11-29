// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDMorphLoader — Material-3-Expressive-style loading indicator: one filled shape that
// morphs soft pentagon → oval → 8-point burst → rounded square → 9-point cookie → …
// while it spins. The colour follows the background it sits on: a light tone of the
// mod's accent on dark backgrounds, a deep tone on light ones.
#import <UIKit/UIKit.h>

@interface CLDMorphLoader : UIView
- (void)startAnimating;
- (void)stopAnimating;
- (void)refreshColor;   // re-read the background under the view
@end
