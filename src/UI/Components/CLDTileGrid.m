// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDTileGrid.h"
#import "CLDSettings.h"
#import "CLDTheme.h"

static NSString * const kOrderKey = @"menu.order";
static NSString * const kSizesKey = @"menu.sizes";
static BOOL gEditing = NO;
// 2.1.6 (owner: «сделай изменение дизайна реальное, как Material 3, все вкладки так соединены чуток», photo 6; «верни
// возможность редактировать меню как раньше, менять размеры разделов»). Material 3 Expressive's connected list: the
// tiles stand 3 pt apart and read as one block — its outer corners large, the inner ones small. While editing every
// tile gets its own large corners (it is lifted out of the block) and the size button is back: small / medium / wide.
static const CGFloat kGap = 3;
// 2.1.8 (owner: «если режим Liquid Glass, разделы должны быть более скруглёнными»): glass gets rounder blocks.
#define kOuterR (CLDTheme.shared.design == CLDDesignGlass ? 40.0 : 26.0)   // 2.1.19: rounder on glass
#define kInnerR (CLDTheme.shared.design == CLDDesignGlass ? 24.0 : 7.0)

static NSInteger CLDUnits(NSInteger size) { return size == 0 ? 2 : size == 2 ? 6 : 3; }
static CGFloat CLDTileH(NSInteger size) { return size == 0 ? 100 : size == 2 ? 78 : 124; }

// A rectangle with its own radius at each corner.
static UIBezierPath *CLDCornerPath(CGRect r, CGFloat tl, CGFloat tr, CGFloat br, CGFloat bl) {
    CGFloat x = r.origin.x, y = r.origin.y, w = r.size.width, h = r.size.height, m = MIN(w, h) / 2;
    tl = MIN(tl, m); tr = MIN(tr, m); br = MIN(br, m); bl = MIN(bl, m);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(x + tl, y)];
    [p addLineToPoint:CGPointMake(x + w - tr, y)];
    [p addArcWithCenter:CGPointMake(x + w - tr, y + tr) radius:tr startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(x + w, y + h - br)];
    [p addArcWithCenter:CGPointMake(x + w - br, y + h - br) radius:br startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(x + bl, y + h)];
    [p addArcWithCenter:CGPointMake(x + bl, y + h - bl) radius:bl startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(x, y + tl)];
    [p addArcWithCenter:CGPointMake(x + tl, y + tl) radius:tl startAngle:M_PI endAngle:1.5 * M_PI clockwise:YES];
    [p closePath];
    return p;
}

@implementation CLDTileGrid {
    NSMutableArray<NSString *> *_keys;
    NSMutableDictionary<NSString *, UIView *> *_tiles;
    NSMutableDictionary<NSString *, UIButton *> *_sizeButtons;
    NSMutableDictionary<NSString *, NSNumber *> *_sizes;
    CGFloat _height;
    NSString *_dragKey;
    CGPoint _dragOffset;
    UILongPressGestureRecognizer *_press;
}

+ (BOOL)editingNow { return gEditing; }
+ (void)resetEditing { gEditing = NO; }

+ (NSArray<NSString *> *)orderedKeys:(NSArray<NSString *> *)keys {
    NSArray *saved = [CLDSettings.shared objectForKey:kOrderKey];
    if (![saved isKindOfClass:NSArray.class]) return keys;
    return [keys sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSUInteger ia = [saved indexOfObject:a], ib = [saved indexOfObject:b];
        if (ia == NSNotFound && ib == NSNotFound) return [@([keys indexOfObject:a]) compare:@([keys indexOfObject:b])];
        return ia == ib ? NSOrderedSame : ia < ib ? NSOrderedAscending : NSOrderedDescending;
    }];
}

- (instancetype)initWithKeys:(NSArray<NSString *> *)keys {
    if ((self = [super initWithFrame:CGRectZero])) {
        _keys = [[CLDTileGrid orderedKeys:keys] mutableCopy];
        _tiles = [NSMutableDictionary dictionary];
        _sizeButtons = [NSMutableDictionary dictionary];
        NSDictionary *saved = [CLDSettings.shared objectForKey:kSizesKey];
        _sizes = [saved isKindOfClass:NSDictionary.class] ? [saved mutableCopy] : [NSMutableDictionary dictionary];
        _editing = gEditing;
        _press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(pressed:)];
        _press.minimumPressDuration = gEditing ? 0.15 : 0.4;
        [self addGestureRecognizer:_press];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(backgroundTap:)];
        tap.cancelsTouchesInView = NO;
        [self addGestureRecognizer:tap];
    }
    return self;
}

// 2.1.4 (owner ТЗ §10, photo 6: «новые разделы — точно как на фото 6; возможность изменять разделы убери, но оставь
// перетаскивание по зажатию»): every section is a full-width row (icon, name, what is inside, chevron); sizes are gone.
- (NSInteger)sizeOfKey:(NSString *)key {
    NSNumber *n = _sizes[key];
    NSInteger s = [n respondsToSelector:@selector(integerValue)] ? n.integerValue : 2;   // wide unless resized (photo 6)
    return s >= 0 && s <= 2 ? s : 2;
}

- (UIView *)tileFor:(NSString *)key {
    UIView *t = _tiles[key];
    if (!t && self.makeTile) {
        t = self.makeTile(key, [self sizeOfKey:key]);
        t.translatesAutoresizingMaskIntoConstraints = YES;
        _tiles[key] = t;
        [self addSubview:t];
    }
    return t;
}

- (UIButton *)sizeButtonFor:(NSString *)key {
    UIButton *b = _sizeButtons[key];
    if (!b) {
        b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.accessibilityIdentifier = key;
        b.backgroundColor = CLDTheme.shared.controlOn;
        b.tintColor = CLDTheme.shared.controlOnFg;
        b.layer.cornerRadius = 13;
        b.layer.shadowColor = UIColor.blackColor.CGColor;
        b.layer.shadowOpacity = 0.3;
        b.layer.shadowRadius = 3;
        b.layer.shadowOffset = CGSizeMake(0, 1);
        [b addTarget:self action:@selector(sizeTapped:) forControlEvents:UIControlEventTouchUpInside];
        _sizeButtons[key] = b;
    }
    NSInteger s = [self sizeOfKey:key];
    NSString *sym = s == 2 ? @"arrow.down.right.and.arrow.up.left" : @"arrow.up.left.and.arrow.down.right";
    [b setImage:[UIImage systemImageNamed:sym withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]]
       forState:UIControlStateNormal];
    b.accessibilityLabel = s == 0 ? @"S" : s == 1 ? @"M" : @"L";
    return b;
}

#pragma mark layout

// Frames for every key in the current order: rows of 6 units (small 2, medium 3, wide 6).
- (NSDictionary<NSString *, NSValue *> *)framesForWidth:(CGFloat)W height:(CGFloat *)outH {
    return [self framesForWidth:W height:outH rows:nil];
}
- (NSDictionary<NSString *, NSValue *> *)framesForWidth:(CGFloat)W height:(CGFloat *)outH rows:(NSMutableArray<NSArray<NSString *> *> *)rows {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    CGFloat unit = (W + kGap) / 6.0;
    __block CGFloat y = 0;
    NSMutableArray<NSString *> *row = [NSMutableArray array];
    NSInteger used = 0;
    void (^flush)(void) = ^{
        if (!row.count) return;
        CGFloat h = 0;
        for (NSString *k in row) h = MAX(h, CLDTileH([self sizeOfKey:k]));
        CGFloat x = 0;
        for (NSString *k in row) {
            CGFloat w = unit * CLDUnits([self sizeOfKey:k]) - kGap;
            out[k] = [NSValue valueWithCGRect:CGRectMake(round(x), y, round(w), h)];
            x += w + kGap;
        }
        y += h + kGap;
        [rows addObject:[row copy]];
        [row removeAllObjects];
    };
    for (NSString *k in _keys) {
        NSInteger u = CLDUnits([self sizeOfKey:k]);
        if (used + u > 6) { flush(); used = 0; }
        [row addObject:k];
        used += u;
    }
    flush();
    if (outH) *outH = MAX(0, y - kGap);
    return out;
}

- (CGSize)intrinsicContentSize {
    CGFloat W = self.bounds.size.width > 10 ? self.bounds.size.width : UIScreen.mainScreen.bounds.size.width - 32;
    CGFloat h = 0;
    [self framesForWidth:W height:&h];
    return CGSizeMake(UIViewNoIntrinsicMetric, h);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self place:NO];
}

- (void)place:(BOOL)animated {
    CGFloat W = self.bounds.size.width;
    if (W < 10) return;
    CGFloat h = 0;
    NSMutableArray<NSArray<NSString *> *> *rows = [NSMutableArray array];
    NSDictionary<NSString *, NSValue *> *frames = [self framesForWidth:W height:&h rows:rows];
    if (fabs(h - _height) > 0.5) { _height = h; [self invalidateIntrinsicContentSize]; }
    [self shapeTiles:frames rows:rows];
    void (^apply)(void) = ^{
        for (NSString *k in self->_keys) {
            UIView *t = [self tileFor:k];
            CGRect f = frames[k].CGRectValue;
            if ([k isEqualToString:self->_dragKey]) continue;   // under the finger
            if (!CGRectEqualToRect(t.frame, f)) t.frame = f;
            UIButton *b = [self sizeButtonFor:k];
            b.frame = CGRectMake(CGRectGetMaxX(f) - 22, CGRectGetMinY(f) - 6, 26, 26);
        }
    };
    if (animated) [UIView animateWithDuration:0.38 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.3
                                     options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                                  animations:apply completion:nil];
    else apply();
    for (NSString *k in _keys) {
        UIButton *b = [self sizeButtonFor:k];
        if (_editing) { if (b.superview != self) [self addSubview:b]; [self bringSubviewToFront:b]; }
        else [b removeFromSuperview];
        [self jiggle:[self tileFor:k] on:_editing && ![k isEqualToString:_dragKey]];
    }
    if (_dragKey) [self bringSubviewToFront:[self tileFor:_dragKey]];
}

// The block's corners: a tile's corner is large where it is an outer corner of the whole block (the first row's top,
// the last row's bottom, a row's end that sticks out past the row above / below it), small inside.
- (void)shapeTiles:(NSDictionary<NSString *, NSValue *> *)frames rows:(NSArray<NSArray<NSString *> *> *)rows {
    CGFloat (^rowEnd)(NSInteger) = ^CGFloat(NSInteger r) {
        if (r < 0 || r >= (NSInteger)rows.count) return -1;
        return CGRectGetMaxX(frames[rows[(NSUInteger)r].lastObject].CGRectValue);
    };
    for (NSInteger r = 0; r < (NSInteger)rows.count; r++) {
        NSArray<NSString *> *row = rows[(NSUInteger)r];
        for (NSUInteger i = 0; i < row.count; i++) {
            NSString *k = row[i];
            UIView *t = [self tileFor:k];
            CGRect f = frames[k].CGRectValue;
            BOOL first = i == 0, last = i == row.count - 1;
            CGFloat tl = kInnerR, tr = kInnerR, br = kInnerR, bl = kInnerR;
            if (_editing || [k isEqualToString:_dragKey]) tl = tr = br = bl = 22;
            else {
                if (r == 0 && first) tl = kOuterR;
                if (last && (r == 0 || rowEnd(r - 1) < CGRectGetMaxX(f) - 1)) tr = kOuterR;
                if (last && (r == (NSInteger)rows.count - 1 || rowEnd(r + 1) < CGRectGetMaxX(f) - 1)) br = kOuterR;
                if (r == (NSInteger)rows.count - 1 && first) bl = kOuterR;
            }
            CAShapeLayer *m = [t.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)t.layer.mask : [CAShapeLayer layer];
            m.frame = CGRectMake(0, 0, f.size.width, f.size.height);
            m.path = CLDCornerPath(m.frame, tl, tr, br, bl).CGPath;
            t.layer.mask = m;
        }
    }
}

- (void)jiggle:(UIView *)v on:(BOOL)on {
    if (!on) { [v.layer removeAnimationForKey:@"cld.jiggle"]; return; }
    if ([v.layer animationForKey:@"cld.jiggle"]) return;
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    CGFloat r = 0.022;
    a.values = @[@(-r), @(r), @(-r)];
    a.duration = 0.26 + (arc4random_uniform(60) / 1000.0);
    a.repeatCount = HUGE_VALF;
    a.beginTime = CACurrentMediaTime() + arc4random_uniform(100) / 1000.0;
    [v.layer addAnimation:a forKey:@"cld.jiggle"];
}

#pragma mark editing

- (void)setEditing:(BOOL)editing animated:(BOOL)animated {
    if (_editing == editing) return;
    _editing = editing;
    gEditing = editing;
    _press.minimumPressDuration = editing ? 0.15 : 0.4;
    if (editing) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    for (NSString *k in _keys) {
        UIView *t = [self tileFor:k];
        if ([t isKindOfClass:UIControl.class]) ((UIControl *)t).enabled = YES;
    }
    [self place:animated];
    for (UIButton *b in _sizeButtons.allValues) {
        if (!editing) continue;
        b.transform = CGAffineTransformMakeScale(0.2, 0.2);
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0.5 options:0
                         animations:^{ b.transform = CGAffineTransformIdentity; } completion:nil];
    }
    if (self.onEditing) self.onEditing(editing);
}

- (void)backgroundTap:(UITapGestureRecognizer *)g {
    if (!_editing) return;
    CGPoint p = [g locationInView:self];
    for (NSString *k in _keys) if (CGRectContainsPoint([self tileFor:k].frame, p)) return;
    [self setEditing:NO animated:YES];
}

- (void)sizeTapped:(UIButton *)b {
    NSString *k = b.accessibilityIdentifier;
    if (!k) return;
    NSInteger s = ([self sizeOfKey:k] + 1) % 3;   // small → medium → wide → small
    _sizes[k] = @(s);
    [CLDSettings.shared setObject:[_sizes copy] forKey:kSizesKey];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    UIView *old = _tiles[k];
    CGRect from = old.frame;
    [old removeFromSuperview];
    [_tiles removeObjectForKey:k];
    UIView *t = [self tileFor:k];
    t.frame = from;
    t.alpha = 0;
    [UIView animateWithDuration:0.25 animations:^{ t.alpha = 1; }];
    [self place:YES];
}

- (NSString *)keyAt:(CGPoint)p {
    for (NSString *k in _keys) if (CGRectContainsPoint([self tileFor:k].frame, p)) return k;
    return nil;
}

- (void)pressed:(UILongPressGestureRecognizer *)g {
    CGPoint p = [g locationInView:self];
    UIScrollView *scroll = nil;
    for (UIView *v = self.superview; v; v = v.superview) if ([v isKindOfClass:UIScrollView.class]) { scroll = (UIScrollView *)v; break; }
    switch (g.state) {
        case UIGestureRecognizerStateBegan: {
            if (!_editing) [self setEditing:YES animated:YES];
            NSString *k = [self keyAt:p];
            if (!k) return;
            _dragKey = k;
            UIView *t = [self tileFor:k];
            _dragOffset = CGPointMake(t.center.x - p.x, t.center.y - p.y);
            [t.layer removeAnimationForKey:@"cld.jiggle"];
            [self bringSubviewToFront:t];
            scroll.scrollEnabled = NO;
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
            [UIView animateWithDuration:0.2 animations:^{
                t.transform = CGAffineTransformMakeScale(1.06, 1.06);
                t.alpha = 0.92;
            }];
            t.layer.shadowColor = UIColor.blackColor.CGColor;
            t.layer.shadowOpacity = 0.35;
            t.layer.shadowRadius = 14;
            t.layer.shadowOffset = CGSizeMake(0, 8);
            UIButton *own = [self sizeButtonFor:k];
            [self bringSubviewToFront:own];   // rides on the picked-up tile (0.71)
            break;
        }
        case UIGestureRecognizerStateChanged: {
            if (!_dragKey) return;
            UIView *t = [self tileFor:_dragKey];
            t.center = CGPointMake(p.x + _dragOffset.x, p.y + _dragOffset.y);
            UIButton *own = [self sizeButtonFor:_dragKey];
            own.center = CGPointMake(CGRectGetMaxX(t.frame) - 9, CGRectGetMinY(t.frame) + 7);
            NSString *over = nil;
            for (NSString *k in _keys) {
                if ([k isEqualToString:_dragKey]) continue;
                if (CGRectContainsPoint([self tileFor:k].frame, p)) { over = k; break; }
            }
            if (over) {
                NSUInteger from = [_keys indexOfObject:_dragKey], to = [_keys indexOfObject:over];
                if (from != NSNotFound && to != NSNotFound && from != to) {
                    [_keys removeObjectAtIndex:from];
                    [_keys insertObject:_dragKey atIndex:to];
                    [[UISelectionFeedbackGenerator new] selectionChanged];
                    [self place:YES];
                }
            }
            // Near the visible edge: the menu scrolls along.
            if (scroll) {
                CGPoint ps = [g locationInView:scroll];
                CGFloat top = scroll.contentOffset.y, bottom = top + scroll.bounds.size.height, dy = 0;
                if (ps.y < top + 70) dy = -10; else if (ps.y > bottom - 70) dy = 10;
                if (dy) {
                    CGFloat maxY = MAX(0, scroll.contentSize.height - scroll.bounds.size.height + scroll.adjustedContentInset.bottom);
                    CGFloat ny = MIN(maxY, MAX(-scroll.adjustedContentInset.top, top + dy));
                    if (ny != top) { scroll.contentOffset = CGPointMake(0, ny); t.center = CGPointMake(t.center.x, t.center.y + (ny - top)); _dragOffset.y += 0; }
                }
            }
            break;
        }
        default: {
            if (!_dragKey) return;
            NSString *k = _dragKey;
            UIView *t = [self tileFor:k];
            _dragKey = nil;
            scroll.scrollEnabled = YES;
            [CLDSettings.shared setObject:[_keys copy] forKey:kOrderKey];
            CGFloat h = 0;
            CGRect f = [self framesForWidth:self.bounds.size.width height:&h][k].CGRectValue;
            UIButton *own = [self sizeButtonFor:k];
            [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0.3 options:0 animations:^{
                t.transform = CGAffineTransformIdentity;
                t.frame = f;
                t.alpha = 1;
                own.frame = CGRectMake(CGRectGetMaxX(f) - 22, CGRectGetMinY(f) - 6, 26, 26);
            } completion:^(__unused BOOL done) {
                t.layer.shadowOpacity = 0;
                [self place:NO];
            }];
            break;
        }
    }
}
@end
