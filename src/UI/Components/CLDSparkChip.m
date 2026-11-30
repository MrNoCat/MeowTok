// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDSparkChip.h"
#import "CLDTheme.h"
#import "CLDNewYearTheme.h"
#import "CLDShapes.h"

// A row's icon chip (0.85: per design system — the frame never changes):
//  Material 3   — the accent «spark» shape (as before);
//  Liquid Glass — a round accent-tinted lens with a light rim, white glyph;
//  Nothing UI   — no fill: a hairline ring, a monochrome glyph.
@implementation CLDSparkChip {
    CAShapeLayer *_mask;
    CAShapeLayer *_ring;
    UIImageView *_glyph;
}
@synthesize glyph = _glyph;

- (instancetype)initWithSymbol:(NSString *)symbol soft:(BOOL)soft {
    if ((self = [super initWithFrame:CGRectZero])) {
        _soft = soft;
        _mask = [CAShapeLayer layer];
        self.layer.mask = _mask;
        _ring = [CAShapeLayer layer];
        _ring.fillColor = UIColor.clearColor.CGColor;
        _ring.name = @"cld.chipRing";
        [self.layer addSublayer:_ring];
        _glyph = [[UIImageView alloc] init];
        _glyph.contentMode = UIViewContentModeScaleAspectFit;
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithWeight:UIImageSymbolWeightSemibold];
        _glyph.image = [UIImage systemImageNamed:symbol ?: @"circle" withConfiguration:cfg] ?: [UIImage systemImageNamed:symbol ?: @"circle"];
        [self addSubview:_glyph];
        [self applyTheme];
        // 2.1.45 (owner: «формы Material 3 в меню мода часто не под цвет акцента»): the shape took the accent once, when its
        // row was made; a new accent (or the adaptive interface's live one) left it in the old colour. It follows now.
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applyTheme) name:@"CLDSettingsDidChangeNotification" object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applyTheme) name:@"CLDAdaptiveDidChangeNotification" object:nil];
    }
    return self;
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)setSoft:(BOOL)soft { _soft = soft; [self applyTheme]; }
- (void)setShapeKind:(NSInteger)k { _shapeKind = k; [self setNeedsLayout]; }

- (void)applyTheme {
    CLDTheme *t = CLDTheme.shared;
    switch (t.design) {
        case CLDDesignGlass:
            self.backgroundColor = [t.accentBright colorWithAlphaComponent:_soft ? 0.22 : 0.42];
            _glyph.tintColor = UIColor.whiteColor;
            _ring.strokeColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
            _ring.lineWidth = 1;
            break;
        case CLDDesignNothing:
            self.backgroundColor = _soft ? UIColor.clearColor : [t.textPrimary colorWithAlphaComponent:0.06];
            _glyph.tintColor = t.textPrimary;
            _ring.strokeColor = t.hairline.CGColor;
            _ring.lineWidth = 1.2;
            break;
        case CLDDesignNewYear: {
            // Christmas ornament medallion: warm festive bauble with golden rim!
            CLDNewYearPalette pal = CLDNewYearCurrentPalette();
            UIColor *gold = [CLDTheme colorFromHex:pal.accent];
            UIColor *berry = [CLDTheme colorFromHex:pal.secondary];
            self.backgroundColor = _soft ? [berry colorWithAlphaComponent:0.26] : berry;
            _glyph.tintColor = _soft ? gold : [CLDTheme colorFromHex:pal.frost];
            _ring.lineWidth = 1.45;
            _ring.strokeColor = [gold colorWithAlphaComponent:_soft ? 0.62 : 0.90].CGColor;
            break;
        }
        default:
            // MeowTok signature squircle chip: soft tinted fill + subtle glowing accent rim.
            self.backgroundColor = _soft ? [t.accentBright colorWithAlphaComponent:0.18] : t.accentBright;
            _glyph.tintColor     = _soft ?  t.accentBright : t.accentPillFg;
            _ring.lineWidth = _soft ? 1.15 : 0;
            _ring.strokeColor = _soft ? [t.accentBright colorWithAlphaComponent:0.38].CGColor : UIColor.clearColor.CGColor;
            break;
    }
    [self setNeedsLayout];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self applyTheme];   // a row kept from before shows the accent of now
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CLDDesign d = CLDTheme.shared.design;
    UIBezierPath *shape = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.bounds, 2, 2)];
    if (d == CLDDesignMaterial) {
        // MeowTok signature smooth continuous squircle (distinct from SkyTok's M3 scalloped shapes).
        CGRect r = CGRectInset(self.bounds, 1.0, 1.0);
        CGFloat cr = MIN(r.size.width, r.size.height) * 0.32;
        shape = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:cr];
    }
    _mask.path = shape.CGPath;
    _ring.frame = self.bounds;
    if (d == CLDDesignMaterial) {
        CGRect r = CGRectInset(self.bounds, 1.6, 1.6);
        _ring.path = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:MIN(r.size.width, r.size.height) * 0.30].CGPath;
    } else {
        _ring.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.bounds, 2.6, 2.6)].CGPath;
    }
    CGFloat g = self.bounds.size.width * (d == CLDDesignNothing ? 0.44 : d == CLDDesignMaterial ? 0.48 : 0.5);
    _glyph.frame = CGRectMake((self.bounds.size.width - g) / 2, (self.bounds.size.height - g) / 2, g, g);
}
@end
