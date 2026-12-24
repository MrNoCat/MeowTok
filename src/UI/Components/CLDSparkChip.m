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
    CAShapeLayer *_ring;
    CAGradientLayer *_nyGloss;   // New Year: subtle 3D glass bauble highlight
    CAShapeLayer *_nyCap;        // New Year: tiny golden ornament crown at top
    UIImageView *_glyph;
    CGRect _lastBounds;
    NSInteger _lastDesign;
    NSString *_lastThemeSig;
}
@synthesize glyph = _glyph;

- (instancetype)initWithSymbol:(NSString *)symbol soft:(BOOL)soft {
    if ((self = [super initWithFrame:CGRectZero])) {
        _soft = soft;
        _lastDesign = -1;
        self.layer.name = @"cld.sparkChip";
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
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
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onThemeNotice) name:@"CLDSettingsDidChangeNotification" object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onThemeNotice) name:@"CLDAdaptiveDidChangeNotification" object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onThemeNotice) name:CLDDesignDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onThemeNotice) name:CLDNewYearDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}
- (void)onThemeNotice {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self onThemeNotice]; });
        return;
    }
    if (!self.window) return;   // didMoveToWindow refreshes when brought back on screen
    [self applyTheme];
}

- (void)setSoft:(BOOL)soft { _soft = soft; [self applyTheme]; }
- (void)setShapeKind:(NSInteger)k { _shapeKind = k; [self setNeedsLayout]; }

- (void)applyTheme {
    CLDTheme *t = CLDTheme.shared;
    CGFloat ar = 0, ag = 0, ab = 0, aa = 1;
    [t.accentBright getRed:&ar green:&ag blue:&ab alpha:&aa];
    NSString *sig = [NSString stringWithFormat:@"%ld|%d|%d|%.2f%.2f%.2f|%ld",
                     (long)t.design, (int)_soft, (int)t.nothingLight, ar, ag, ab,
                     (long)(t.design == CLDDesignNewYear ? CLDNewYearPaletteIndex() : -1)];
    if ([sig isEqualToString:_lastThemeSig]) return;
    _lastThemeSig = sig;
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
            // 3D Christmas ornament medallion: warm festive bauble with specular glass sheen, golden crown & rim
            CLDNewYearPalette pal = CLDNewYearCurrentPalette();
            UIColor *gold = [CLDTheme colorFromHex:pal.accent];
            UIColor *berry = [CLDTheme colorFromHex:pal.secondary];
            self.backgroundColor = _soft ? [berry colorWithAlphaComponent:0.24] : berry;
            _glyph.tintColor = _soft ? gold : [CLDTheme colorFromHex:pal.frost];
            _ring.lineWidth = 1.25;
            _ring.strokeColor = [gold colorWithAlphaComponent:_soft ? 0.56 : 0.88].CGColor;
            if (!_nyGloss) {
                _nyGloss = [CAGradientLayer layer];
                _nyGloss.name = @"cld.nyGloss";
                _nyGloss.startPoint = CGPointMake(0.15, 0.05);
                _nyGloss.endPoint = CGPointMake(0.85, 0.85);
                [self.layer insertSublayer:_nyGloss below:_ring];
            }
            _nyGloss.colors = @[
                (id)[UIColor colorWithWhite:1.0 alpha:_soft ? 0.16 : 0.28].CGColor,
                (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
            ];
            if (!_nyCap) {
                _nyCap = [CAShapeLayer layer];
                _nyCap.name = @"cld.nyCap";
                [self.layer addSublayer:_nyCap];
            }
            _nyCap.fillColor = [gold colorWithAlphaComponent:_soft ? 0.65 : 0.92].CGColor;
            break;
        }
        default:
            [_nyGloss removeFromSuperlayer]; _nyGloss = nil;
            [_nyCap removeFromSuperlayer]; _nyCap = nil;
            // MeowTok signature squircle chip: soft tinted fill + subtle glowing accent rim.
            self.backgroundColor = _soft ? [t.accentBright colorWithAlphaComponent:0.18] : t.accentBright;
            _glyph.tintColor     = _soft ?  t.accentBright : t.accentPillFg;
            _ring.lineWidth = _soft ? 1.15 : 0;
            _ring.strokeColor = _soft ? [t.accentBright colorWithAlphaComponent:0.38].CGColor : UIColor.clearColor.CGColor;
            break;
    }
    if (t.design != CLDDesignNewYear) {
        [_nyGloss removeFromSuperlayer]; _nyGloss = nil;
        [_nyCap removeFromSuperlayer]; _nyCap = nil;
    }
    _lastBounds = CGRectZero;
    [self setNeedsLayout];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self applyTheme];   // a row kept from before shows the accent of now
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CLDDesign d = CLDTheme.shared.design;
    if (CGRectEqualToRect(_lastBounds, self.bounds) && _lastDesign == (NSInteger)d) return;
    _lastBounds = self.bounds;
    _lastDesign = (NSInteger)d;
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    if (side < 2) return;
    if (d == CLDDesignMaterial) {
        // MeowTok signature smooth continuous squircle (zero offscreen layer.mask!)
        self.layer.cornerRadius = side * 0.32;
    } else {
        self.layer.cornerRadius = side * 0.5;
    }
    _ring.frame = self.bounds;
    if (_nyGloss) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _nyGloss.frame = self.bounds;
        if (_nyCap) {
            CGFloat cw = MAX(6.0, self.bounds.size.width * 0.28);
            CGFloat ch = 3.2;
            _nyCap.frame = self.bounds;
            _nyCap.path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake((self.bounds.size.width - cw) * 0.5, 1.5, cw, ch)
                                                     cornerRadius:1.2].CGPath;
        }
        [CATransaction commit];
    }
    if (d == CLDDesignMaterial) {
        CGRect r = CGRectInset(self.bounds, 0.8, 0.8);
        _ring.path = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:MIN(r.size.width, r.size.height) * 0.30].CGPath;
    } else {
        _ring.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.bounds, 0.8, 0.8)].CGPath;
    }
    CGFloat g = self.bounds.size.width * (d == CLDDesignNothing ? 0.44 : d == CLDDesignMaterial ? 0.48 : 0.5);
    _glyph.frame = CGRectMake((self.bounds.size.width - g) / 2, (self.bounds.size.height - g) / 2, g, g);
}
@end
