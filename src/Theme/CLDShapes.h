// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDShapes — the signature scalloped "spark" shape used for icon chips,
// verified badges and one of the avatar frames. r(θ) = R·(1 + amp·cos(nθ)).
#import <UIKit/UIKit.h>

@interface CLDShapes : NSObject

// Scalloped path filling `rect` (centred). lobes ~8, amplitude ~0.11 for chips.
+ (UIBezierPath *)sparkPathInRect:(CGRect)rect lobes:(NSInteger)lobes amplitude:(CGFloat)amplitude;

// Convenience: the default chip spark (8 lobes, amp 0.11).
+ (UIBezierPath *)chipSparkInRect:(CGRect)rect;

// Avatar frame paths (centred square in rect). shape: 1 squircle, 2 spark,
// 3 hexagon, 4 rounded square. (0 = circle is "no custom mask", handled by caller.)
+ (UIBezierPath *)avatarPathForShape:(NSInteger)shape inRect:(CGRect)rect;

// The shape for a SPINNING avatar: shapes whose corners reach past the circle (squircle,
// rounded square, heart) shrink so that every angle of the turn stays inside the picture
// (owner 0.46: a turning squircle was cut at its corners).
+ (UIBezierPath *)spinPathForShape:(NSInteger)shape inRect:(CGRect)rect;
// Turn `layer` once per `seconds` (all layers share one phase), or stop it.
+ (void)spinLayer:(CALayer *)layer seconds:(double)seconds on:(BOOL)on;
// `base`: the layer whose clock the spinning layer runs on — for a MASK, the layer it masks (a mask has
// no superlayer of its own, so its time cannot be read from it).
+ (void)spinLayer:(CALayer *)layer seconds:(double)seconds on:(BOOL)on base:(CALayer *)base;

// A filled `side`×`side` preview of a shape (0 circle…4 rounded), for the picker.
+ (UIImage *)avatarPreviewForShape:(NSInteger)shape side:(CGFloat)side color:(UIColor *)color;

@end
