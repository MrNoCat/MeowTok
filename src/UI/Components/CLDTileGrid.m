// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDTileGrid.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import <objc/runtime.h>

static NSString * const kOrderKey = @"menu.order";
static NSString * const kSizesKey = @"menu.sizes";
static BOOL gEditing = NO;
// MeowTok Bento Grid: floating rounded cards with clean breathing space (distinct from SkyTok's connected M3 list).
static const CGFloat kGap = 10;
#define kOuterR (CLDTheme.shared.design == CLDDesignGlass ? 28.0 : 22.0)
#define kInnerR (CLDTheme.shared.design == CLDDesignGlass ? 28.0 : 22.0)

static NSInteger CLDUnits(NSInteger size) { return size == 0 ? 2 : size == 2 ? 6 : 3; }
static CGFloat CLDTileH(NSInteger size) { return size == 0 ? 100 : size == 2 ? 76 : 134; }

// Expanding hit area for the 26pt tile resize badge (HIG 44pt target).
@interface CLDSizeBadgeButton : UIButton
@end
@implementation CLDSizeBadgeButton
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -10, -10), point);
}
@end

@implementation CLDTileGrid {
    NSMutableArray<NSString *> *_keys;
    NSMutableDictionary<NSString *, UIView *> *_tiles;
    NSMutableDictionary<NSString *, UIButton *> *_sizeButtons;
    NSMutableDictionary<NSString *, NSNumber *> *_sizes;
    CGFloat _height;
    NSString *_dragKey;
    CGPoint _dragOffset;
    UILongPressGestureRecognizer *_press;
    __weak UIScrollView *_lockedScroll;
}

- (void)willMoveToSuperview:(UIView *)newSuperview {
    [super willMoveToSuperview:newSuperview];
    if (!newSuperview && _lockedScroll) { _lockedScroll.scrollEnabled = YES; _lockedScroll = nil; }
}
- (void)dealloc {
    if (_lockedScroll) { _lockedScroll.scrollEnabled = YES; _lockedScroll = nil; }
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (_editing && !self.hidden && self.alpha > 0.01) {
        for (UIButton *b in _sizeButtons.allValues) {
            if (!b.superview || b.hidden) continue;
            CGPoint bp = [b convertPoint:point fromView:self];
            if ([b pointInside:bp withEvent:event]) return b;
        }
    }
    return [super hitTest:point withEvent:event];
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

// MeowTok Bento Grid defaults to 2-column floating cards (size 1); users can still long-press to resize or reorder.
- (NSInteger)sizeOfKey:(NSString *)key {
    NSNumber *n = _sizes[key];
    NSInteger s = [n respondsToSelector:@selector(integerValue)] ? n.integerValue : 1;
    return s >= 0 && s <= 2 ? s : 1;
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
        b = [CLDSizeBadgeButton buttonWithType:UIButtonTypeSystem];
        b.accessibilityIdentifier = key;
        b.layer.cornerRadius = 13;
        b.layer.shadowColor = UIColor.blackColor.CGColor;
        b.layer.shadowOpacity = 0.3;
        b.layer.shadowRadius = 3;
        b.layer.shadowOffset = CGSizeMake(0, 1);
        b.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 26, 26) cornerRadius:13].CGPath;
        [b addTarget:self action:@selector(sizeTapped:) forControlEvents:UIControlEventTouchUpInside];
        _sizeButtons[key] = b;
    }
    b.backgroundColor = CLDTheme.shared.controlOn;
    b.tintColor = CLDTheme.shared.controlOnFg;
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
            if (self->_editing) {
                UIButton *b = [self sizeButtonFor:k];
                b.frame = CGRectMake(CGRectGetMaxX(f) - 22, CGRectGetMinY(f) - 6, 26, 26);
            }
        }
    };
    if (animated) [UIView animateWithDuration:0.38 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.3
                                     options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                                  animations:apply completion:nil];
    else apply();
    for (NSString *k in _keys) {
        if (_editing) {
            UIButton *b = [self sizeButtonFor:k];
            if (b.superview != self) [self addSubview:b];
            [self bringSubviewToFront:b];
        } else {
            [_sizeButtons[k] removeFromSuperview];
        }
        [self jiggle:[self tileFor:k] on:_editing && ![k isEqualToString:_dragKey]];
    }
    if (_dragKey) [self bringSubviewToFront:[self tileFor:_dragKey]];
}

// Fast native continuous corner radius (no offscreen CAShapeLayer mask per tile!).
- (void)shapeTiles:(NSDictionary<NSString *, NSValue *> *)frames rows:(NSArray<NSArray<NSString *> *> *)rows {
    (void)frames; (void)rows;
    CGFloat baseR = kOuterR;
    for (NSString *k in _keys) {
        UIView *t = [self tileFor:k];
        CGFloat r = (_editing || [k isEqualToString:_dragKey]) ? 22.0 : baseR;
        if (t.layer.mask) t.layer.mask = nil;
        if (fabs(t.layer.cornerRadius - r) > 0.1) t.layer.cornerRadius = r;
        t.layer.cornerCurve = kCACornerCurveContinuous;
        if (!t.clipsToBounds) t.clipsToBounds = YES;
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
    a.removedOnCompletion = NO;
    a.beginTime = CACurrentMediaTime() + arc4random_uniform(100) / 1000.0;
    if (@available(iOS 15.0, *)) a.preferredFrameRateRange = CAFrameRateRangeMake(24, 30, 30);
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

static const void * const kDragBorderKey = &kDragBorderKey;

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
            _lockedScroll = scroll;
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
            [UIView animateWithDuration:0.2 animations:^{
                t.transform = CGAffineTransformMakeScale(1.06, 1.06);
                t.alpha = 0.94;
            }];
            objc_setAssociatedObject(t, kDragBorderKey, @[
                @(t.layer.borderWidth),
                t.layer.borderColor ? [UIColor colorWithCGColor:t.layer.borderColor] : (id)NSNull.null
            ], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            t.layer.borderWidth = 1.5;
            t.layer.borderColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:0.7].CGColor;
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
                    if (ny != top) {
                        scroll.contentOffset = CGPointMake(0, ny);
                        t.center = CGPointMake(t.center.x, t.center.y + (ny - top));
                        own.center = CGPointMake(CGRectGetMaxX(t.frame) - 9, CGRectGetMinY(t.frame) + 7);
                    }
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
            if (_lockedScroll) { _lockedScroll.scrollEnabled = YES; _lockedScroll = nil; }
            [CLDSettings.shared setObject:[_keys copy] forKey:kOrderKey];
            CGFloat h = 0;
            CGRect f = [self framesForWidth:self.bounds.size.width height:&h][k].CGRectValue;
            UIButton *own = [self sizeButtonFor:k];
            NSArray *savedBorder = objc_getAssociatedObject(t, kDragBorderKey);
            objc_setAssociatedObject(t, kDragBorderKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0.3 options:0 animations:^{
                t.transform = CGAffineTransformIdentity;
                t.frame = f;
                t.alpha = 1;
                own.frame = CGRectMake(CGRectGetMaxX(f) - 22, CGRectGetMinY(f) - 6, 26, 26);
            } completion:^(__unused BOOL done) {
                if (savedBorder.count == 2) {
                    t.layer.borderWidth = [savedBorder[0] doubleValue];
                    t.layer.borderColor = savedBorder[1] == NSNull.null ? NULL : ((UIColor *)savedBorder[1]).CGColor;
                } else {
                    t.layer.borderWidth = 0;
                }
                [self place:NO];
            }];
            break;
        }
    }
}
@end
