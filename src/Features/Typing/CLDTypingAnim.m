// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Typing animation (typing.style: 0 off, 1 «Подъём снизу», 2 «Размытие»; typing.speed ×).
// Every text field / text view in the app (comments, DMs, search, video description, the
// mod's own fields): each typed character appears with the chosen effect, as in the
// owner's reference videos — rising from below while fading in, or from a blur to sharp.
//
// How: on each text change (UITextField/UITextView did-change notifications, so no input
// path of TikTok is hooked) the inserted characters are found by diffing with the text
// before. Their real glyphs are hidden by a hole in a mask over the view that draws the
// text (the caret and the field's background are not under it), and a copy of those
// characters — same attributes — plays the effect above, then the hole closes. Skipped:
// deletions, pastes (> 4 characters), marked (IME) text, secure fields. Any other change
// while an effect runs ends it at once, so text is never left hidden.
#import <UIKit/UIKit.h>
UIFont *CLDFontAdjusted(UIFont *f);
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"

static const void *kPrevTextKey = &kPrevTextKey;
static const void *kPrevAttrKey = &kPrevAttrKey;   // the styled text before the change (deleted glyphs)
static const void *kAnimsKey = &kAnimsKey;     // on the input: NSMutableArray of running CLDTypeAnim
static const void *kSavedMaskKey = &kSavedMaskKey;

@interface CLDTypeAnim : NSObject
@property (nonatomic, weak) UIView *canvas;     // what draws the text (masked)
@property (nonatomic) CGRect hole;              // in canvas coordinates
@property (nonatomic, strong) UIView *ghost;    // the animated copy
@end
@implementation CLDTypeAnim @end

@interface CLDTypingAnim : NSObject
@end

@implementation CLDTypingAnim

+ (NSInteger)style { return [CLDSettings.shared integerForKey:@"typing.style"]; }
// 2.1.9 (owner, video 3): deleted text turns to dust (typing.delete 1, the default) or plays the style backwards (0).
+ (BOOL)dust {
    id v = [CLDSettings.shared objectForKey:@"typing.delete"];
    return v ? ([v respondsToSelector:@selector(boolValue)] && [v boolValue]) : YES;
}
+ (double)speed {
    id v = [CLDSettings.shared objectForKey:@"typing.speed"];
    double s = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 1.0;
    return isfinite(s) && s > 0.2 ? s : 1.0;
}

// The view whose layer draws the glyphs, under the input's textInputView (the view UIKit's
// text geometry is in): TextKit's canvas, else its container view. A UITextField's
// geometry is NOT in the field's own coordinates — 0.15 placed the copy in the field's
// space and masked a view that does not draw the text, so in search the copy flew in
// beside the real letters (owner's video). No canvas found → no effect.
+ (UIView *)canvasOf:(UIView *)space {
    for (NSString *want in @[@"TextLayoutCanvasView", @"TextContainerView", @"TextFieldCanvasView"]) {
        NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:space];
        for (int d = 0; d < 5 && level.count; d++) {
            NSMutableArray *next = [NSMutableArray array];
            for (UIView *v in level) {
                if ([NSStringFromClass(v.class) containsString:want]) return v;
                [next addObjectsFromArray:v.subviews];
            }
            level = next;
        }
    }
    return nil;
}

+ (NSString *)textOf:(UIView *)input {
    id t = [input isKindOfClass:UITextField.class] ? ((UITextField *)input).text : ((UITextView *)input).text;
    return [t isKindOfClass:NSString.class] ? t : @"";
}

+ (NSAttributedString *)attributedOf:(UIView *)input {
    return [input isKindOfClass:UITextField.class] ? ((UITextField *)input).attributedText : ((UITextView *)input).attributedText;
}

+ (void)updateMaskOf:(UIView *)canvas anims:(NSArray<CLDTypeAnim *> *)anims {
    CALayer *layer = canvas.layer;
    NSMutableArray *holes = [NSMutableArray array];
    for (CLDTypeAnim *a in anims) if (a.canvas == canvas) [holes addObject:[NSValue valueWithCGRect:a.hole]];
    if (!holes.count) {
        if (objc_getAssociatedObject(canvas, kSavedMaskKey)) {
            layer.mask = nil;
            objc_setAssociatedObject(canvas, kSavedMaskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    CAShapeLayer *m = objc_getAssociatedObject(canvas, kSavedMaskKey);
    if (!m) {
        m = [CAShapeLayer layer];
        m.fillRule = kCAFillRuleEvenOdd;
        m.fillColor = UIColor.blackColor.CGColor;
        objc_setAssociatedObject(canvas, kSavedMaskKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect b = layer.bounds;
    m.frame = b;
    // Generous outside: a growing text view must not cut its own text off under the mask.
    UIBezierPath *p = [UIBezierPath bezierPathWithRect:CGRectInset(CGRectMake(0, 0, b.size.width, b.size.height), -4000, -4000)];
    for (NSValue *h in holes) {
        CGRect r = h.CGRectValue;
        [p appendPath:[UIBezierPath bezierPathWithRect:CGRectOffset(r, -b.origin.x, -b.origin.y)]];
    }
    m.path = p.CGPath;
    if (layer.mask != m) layer.mask = m;
    [CATransaction commit];
}

+ (void)finish:(CLDTypeAnim *)a of:(UIView *)input {
    NSMutableArray *anims = objc_getAssociatedObject(input, kAnimsKey);
    [a.ghost removeFromSuperview];
    [anims removeObject:a];
    if (a.canvas) [self updateMaskOf:a.canvas anims:anims];
}

+ (void)cancelAllOf:(UIView *)input {
    NSMutableArray *anims = [objc_getAssociatedObject(input, kAnimsKey) copy];
    for (CLDTypeAnim *a in anims) { [a.ghost.layer removeAllAnimations]; [self finish:a of:input]; }
}

// 2.1.19 (owner: «когда на видео добавляешь текст, анимация текста очень дёрганная»): TikTok's video editor animates its
// own text stickers while you type; the mod's copy of the letters fought with that. Inside the editor (its views are
// TikTok's creation kit: ACC…, Studio…, CKE…, text stickers) the typing effect stays off.
BOOL CLDInVideoEditor(UIView *v) {
    for (int d = 0; v && d < 14; d++, v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        if ([n hasPrefix:@"ACC"] || [n hasPrefix:@"CKE"] || [n containsString:@"Studio"] || [n containsString:@"TextSticker"]
            || [n containsString:@"TextEditor"] || [n containsString:@"CoverText"]) return YES;
    }
    return NO;
}

+ (void)changed:(NSNotification *)n {
    UIView *input = n.object;
    if (![input isKindOfClass:UIView.class] || !input.window) return;
    if (CLDInVideoEditor(input)) return;
    BOOL secure = [input respondsToSelector:@selector(isSecureTextEntry)] && [(id)input isSecureTextEntry];
    if (secure) {
        objc_setAssociatedObject(input, kPrevTextKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        objc_setAssociatedObject(input, kPrevAttrKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        return;
    }
    NSInteger style = [self style];
    if (style <= 0) return;
    NSString *now = [self textOf:input];
    NSString *was = objc_getAssociatedObject(input, kPrevTextKey) ?: @"";
    NSAttributedString *wasAttr = objc_getAssociatedObject(input, kPrevAttrKey);
    objc_setAssociatedObject(input, kPrevTextKey, now, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(input, kPrevAttrKey, [self attributedOf:input], OBJC_ASSOCIATION_COPY_NONATOMIC);
    id<UITextInput> ti = (id<UITextInput>)input;
    NSUInteger gone = now.length < was.length ? was.length - now.length : 0;
    if (!ti.markedTextRange && gone > 0 && (gone <= 4 || ([self dust] && gone <= 400))) {
        [self cancelAllOf:input];
        [self deleted:input was:was wasAttr:wasAttr now:now style:style];
        return;
    }
    NSUInteger added = now.length > was.length ? now.length - was.length : 0;
    if (ti.markedTextRange || added == 0 || added > 4) { [self cancelAllOf:input]; return; }
    // Where it went in: after the common prefix; the rest must be the old tail.
    NSUInteger p = 0, max = was.length;
    while (p < max && [now characterAtIndex:p] == [was characterAtIndex:p]) p++;
    if (![[now substringFromIndex:p + added] isEqualToString:[was substringFromIndex:p]]) { [self cancelAllOf:input]; return; }
    NSRange r = [now rangeOfComposedCharacterSequencesForRange:NSMakeRange(p, added)];
    NSString *chars = [now substringWithRange:r];
    if (![chars stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) return;   // spaces: nothing to see

    UITextPosition *a = [ti positionFromPosition:ti.beginningOfDocument offset:(NSInteger)r.location];
    UITextPosition *b = a ? [ti positionFromPosition:a offset:(NSInteger)r.length] : nil;
    UITextRange *tr = (a && b) ? [ti textRangeFromPosition:a toPosition:b] : nil;
    if (!tr) return;
    CGRect rect = [ti firstRectForRange:tr];
    if (CGRectIsNull(rect) || CGRectIsInfinite(rect) || rect.size.width < 1 || rect.size.height < 1) return;
    UIView *space = [ti respondsToSelector:@selector(textInputView)] ? ti.textInputView : input;   // rects are in here
    if (![space isKindOfClass:UIView.class] || ![space isDescendantOfView:input.window]) return;
    UIView *canvas = [self canvasOf:space];
    // The copy lives in the text's own space (0.42, owner: in the video description it jerked
    // — the editor grows and scrolls while a letter plays, and a copy placed in the field's
    // superview stayed where the letter had been).
    UIView *host = space;
    if (canvas && (host == canvas || [host isDescendantOfView:canvas])) host = canvas.superview;   // never under our own mask
    if (!canvas || !host) return;
    if (canvas.layer.mask && !objc_getAssociatedObject(canvas, kSavedMaskKey)) return;   // the app masks it: leave it

    // The copy, laid on the real glyphs' baseline (from the caret, which spans the line's
    // ascender-to-descender box).
    NSAttributedString *full = [self attributedOf:input];
    NSAttributedString *piece = r.location + r.length <= full.length ? [full attributedSubstringFromRange:r] : nil;
    UIFont *font = piece.length ? [piece attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] : nil;
    if (![font isKindOfClass:UIFont.class]) return;
    // 0.84 (owner: «с кастомным шрифтом в самом начале анимации появления буквы шрифт не применяется»):
    // the field hands its letters in its raw face until our hooks restyle it — the copy takes the
    // mod's font itself.
    UIFont *mod = CLDFontAdjusted(font);
    if (mod && mod != font) {
        NSMutableAttributedString *m = [piece mutableCopy];
        [m addAttribute:NSFontAttributeName value:mod range:NSMakeRange(0, m.length)];
        piece = m;
        font = mod;
    }
    UILabel *ghost = [UILabel new];
    ghost.attributedText = piece;
    [ghost sizeToFit];
    CGRect caret = [ti caretRectForPosition:b];
    CGFloat baseline = CGRectIsNull(caret) || caret.size.height < 1 ? CGRectGetMidY(rect) + (font.ascender + font.descender) / 2.0
                                                                     : CGRectGetMaxY(caret) + font.descender;
    CGFloat lead = (ghost.bounds.size.height - font.lineHeight) / 2.0;
    CGRect inInput = CGRectMake(rect.origin.x, baseline - font.ascender - lead, ghost.bounds.size.width, ghost.bounds.size.height);
    ghost.frame = [space convertRect:inInput toView:host];
    ghost.userInteractionEnabled = NO;
    [host addSubview:ghost];

    CLDTypeAnim *anim = [CLDTypeAnim new];
    anim.canvas = canvas;
    anim.hole = CGRectInset([space convertRect:rect toView:canvas], -0.5, 0);
    anim.ghost = ghost;
    NSMutableArray *anims = objc_getAssociatedObject(input, kAnimsKey);
    if (!anims) { anims = [NSMutableArray array]; objc_setAssociatedObject(input, kAnimsKey, anims, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    [anims addObject:anim];
    [self updateMaskOf:canvas anims:anims];

    double dur = (style == 2 ? 0.34 : 0.3) / [self speed];
    __weak UIView *winput = input;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ UIView *i = winput; if (i) [CLDTypingAnim finish:anim of:i]; else [anim.ghost removeFromSuperview]; }];
    if (style == 1) {
        // Rise from below: from half a line down, transparent → in place, opaque.
        CABasicAnimation *rise = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
        rise.fromValue = @(font.lineHeight * 0.55);
        rise.toValue = @0;
        rise.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.9 :0.25 :1.0];
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @0;
        fade.toValue = @1;
        fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        CAAnimationGroup *g = [CAAnimationGroup animation];
        g.animations = @[ rise, fade ];
        g.duration = dur;
        [ghost.layer addAnimation:g forKey:@"cld.type"];
    } else if (style >= 3) {
        [ghost.layer addAnimation:[self extraStyle:style font:font duration:dur appear:YES] forKey:@"cld.type"];
    } else {
        // Blur → sharp (Core Animation's gaussian blur filter), fading in, a touch larger first.
        Class filterCls = NSClassFromString(@"CAFilter");
        SEL make = NSSelectorFromString(@"filterWithType:");
        id blur = [filterCls respondsToSelector:make] ? ((id (*)(id, SEL, id))objc_msgSend)(filterCls, make, @"gaussianBlur") : nil;
        NSMutableArray *parts = [NSMutableArray array];
        @try {
            [blur setValue:@0 forKey:@"inputRadius"];
            [blur setValue:@"cldBlur" forKey:@"name"];
        } @catch (__unused NSException *e) { blur = nil; }
        if (blur) {
            ghost.layer.filters = @[ blur ];
            CABasicAnimation *rad = [CABasicAnimation animationWithKeyPath:@"filters.cldBlur.inputRadius"];
            rad.fromValue = @(MAX(4.0, font.pointSize * 0.33));
            rad.toValue = @0;
            rad.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            [parts addObject:rad];
        }
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @0.15;
        fade.toValue = @1;
        [parts addObject:fade];
        CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        grow.fromValue = @1.12;
        grow.toValue = @1;
        grow.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [parts addObject:grow];
        CAAnimationGroup *g = [CAAnimationGroup animation];
        g.animations = parts;
        g.duration = dur;
        [ghost.layer addAnimation:g forKey:@"cld.type"];
    }
    [CATransaction commit];
}

// Backspace, in the same style played backwards (owner, 0.20): the removed glyphs, drawn from
// the text as it was, leave from where they stood — sink and fade (style 1) or blur away
// (style 2). They are already gone from the field, so nothing is masked.
+ (void)deleted:(UIView *)input was:(NSString *)was wasAttr:(NSAttributedString *)wasAttr now:(NSString *)now style:(NSInteger)style {
    NSUInteger removed = was.length - now.length, p = 0, max = now.length;
    while (p < max && [now characterAtIndex:p] == [was characterAtIndex:p]) p++;
    if (![[was substringFromIndex:p + removed] isEqualToString:[now substringFromIndex:p]]) return;
    NSRange r = [was rangeOfComposedCharacterSequencesForRange:NSMakeRange(p, removed)];
    if (!wasAttr || r.location + r.length > wasAttr.length || ![wasAttr.string isEqualToString:was]) return;
    if (![[[was substringWithRange:r] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] length]) return;
    NSAttributedString *piece = [wasAttr attributedSubstringFromRange:r];
    UIFont *font = [piece attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    if (![font isKindOfClass:UIFont.class]) return;
    id<UITextInput> ti = (id<UITextInput>)input;
    UITextPosition *a = [ti positionFromPosition:ti.beginningOfDocument offset:(NSInteger)MIN(r.location, now.length)];
    if (!a) return;
    CGRect caret = [ti caretRectForPosition:a];
    if (CGRectIsNull(caret) || CGRectIsInfinite(caret) || caret.size.height < 1) return;
    UIView *space = [ti respondsToSelector:@selector(textInputView)] ? ti.textInputView : input;
    UIView *host = space;
    if (![space isKindOfClass:UIView.class] || !host || ![space isDescendantOfView:input.window]) return;
    UILabel *ghost = [UILabel new];
    ghost.attributedText = piece;
    BOOL dust = [self dust];
    if (dust && (piece.length > 4 || [piece.string rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location != NSNotFound)) {
        ghost.numberOfLines = 0;   // a longer piece (a word, all of it) keeps its lines
        ghost.preferredMaxLayoutWidth = MAX(40.0, space.bounds.size.width - caret.origin.x - 4);
        CGSize fit = [ghost sizeThatFits:CGSizeMake(ghost.preferredMaxLayoutWidth, CGFLOAT_MAX)];
        ghost.bounds = CGRectMake(0, 0, fit.width, fit.height);
    } else [ghost sizeToFit];
    ghost.userInteractionEnabled = NO;
    CGFloat baseline = CGRectGetMaxY(caret) + font.descender, lead = (MIN(ghost.bounds.size.height, font.lineHeight * 1.3) - font.lineHeight) / 2.0;
    CGRect inInput = CGRectMake(caret.origin.x, baseline - font.ascender - lead, ghost.bounds.size.width, ghost.bounds.size.height);
    ghost.frame = inInput;
    [host addSubview:ghost];
    if (dust) {
        void CLDDustBurst(UIView *host, UIView *ghost, double speed);
        CLDDustBurst(host, ghost, [self speed]);
        [ghost removeFromSuperview];
        return;
    }
    double dur = (style == 2 ? 0.34 : 0.3) / [self speed];
    NSMutableArray *parts = [NSMutableArray array];
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1;
    fade.toValue = @0;
    fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
    [parts addObject:fade];
    if (style >= 3) {
        CAAnimationGroup *x = [self extraStyle:style font:font duration:dur appear:NO];
        x.fillMode = kCAFillModeForwards;
        x.removedOnCompletion = NO;
        [CATransaction begin];
        [CATransaction setCompletionBlock:^{ [ghost removeFromSuperview]; }];
        [ghost.layer addAnimation:x forKey:@"cld.type"];
        [CATransaction commit];
        return;
    }
    if (style == 1) {
        CABasicAnimation *sink = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
        sink.fromValue = @0;
        sink.toValue = @(font.lineHeight * 0.55);
        sink.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.75 :0 :0.8 :0.1];
        [parts addObject:sink];
    } else {
        Class filterCls = NSClassFromString(@"CAFilter");
        SEL make = NSSelectorFromString(@"filterWithType:");
        id blur = [filterCls respondsToSelector:make] ? ((id (*)(id, SEL, id))objc_msgSend)(filterCls, make, @"gaussianBlur") : nil;
        @try {
            [blur setValue:@0 forKey:@"inputRadius"];
            [blur setValue:@"cldBlur" forKey:@"name"];
        } @catch (__unused NSException *e) { blur = nil; }
        if (blur) {
            ghost.layer.filters = @[ blur ];
            CABasicAnimation *rad = [CABasicAnimation animationWithKeyPath:@"filters.cldBlur.inputRadius"];
            rad.fromValue = @0;
            rad.toValue = @(MAX(4.0, font.pointSize * 0.33));
            rad.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
            [parts addObject:rad];
        }
        CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        grow.fromValue = @1;
        grow.toValue = @1.12;
        grow.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
        [parts addObject:grow];
    }
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = parts;
    g.duration = dur;
    g.fillMode = kCAFillModeForwards;
    g.removedOnCompletion = NO;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [ghost removeFromSuperview]; }];
    [ghost.layer addAnimation:g forKey:@"cld.type"];
    [CATransaction commit];
}

// Styles 3…6 (owner 0.42: «больше стилей печатанья»): 3 spring (pops up from small with an
// overshoot), 4 drop (falls from above and bounces), 5 spin (turns in from a quarter turn),
// 6 typewriter (struck: big and dark, snaps to size). appear:NO plays it backwards.
+ (CAAnimationGroup *)extraStyle:(NSInteger)style font:(UIFont *)font duration:(double)dur appear:(BOOL)appear {
    NSMutableArray *parts = [NSMutableArray array];
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = appear ? @0 : @1;
    fade.toValue = appear ? @1 : @0;
    fade.duration = dur * (appear ? 0.5 : 1);
    [parts addObject:fade];
    CAKeyframeAnimation *k = nil;
    if (style == 3) {
        k = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        k.values = appear ? @[@0.2, @1.3, @0.9, @1.05, @1.0] : @[@1.0, @1.15, @0.2];
    } else if (style == 4) {
        k = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.y"];
        CGFloat h = font.lineHeight;
        k.values = appear ? @[@(-h * 0.9), @0, @(-h * 0.18), @0, @(-h * 0.05), @0] : @[@0, @(-h * 0.2), @(h * 0.9)];
    } else if (style == 5) {
        k = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
        k.values = appear ? @[@(-M_PI_2), @(0.15), @0] : @[@0, @(M_PI_2)];
        CABasicAnimation *sc = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        sc.fromValue = appear ? @0.4 : @1;
        sc.toValue = appear ? @1 : @0.4;
        sc.duration = dur;
        [parts addObject:sc];
    } else {
        k = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        k.values = appear ? @[@1.6, @0.92, @1.0] : @[@1.0, @1.5];
        k.keyTimes = appear ? @[@0, @0.45, @1] : @[@0, @1];
        fade.duration = dur * 0.25;
    }
    k.duration = dur;
    k.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [parts addObject:k];
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = parts;
    g.duration = dur;
    return g;
}

+ (void)began:(NSNotification *)n {
    UIView *input = n.object;
    if (![input isKindOfClass:UIView.class]) return;
    if ([input respondsToSelector:@selector(isSecureTextEntry)] && [(id)input isSecureTextEntry]) {
        objc_setAssociatedObject(input, kPrevTextKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        objc_setAssociatedObject(input, kPrevAttrKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        return;
    }
    objc_setAssociatedObject(input, kPrevTextKey, [self textOf:input], OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(input, kPrevAttrKey, [self attributedOf:input], OBJC_ASSOCIATION_COPY_NONATOMIC);
}

+ (void)ended:(NSNotification *)n {
    if ([n.object isKindOfClass:UIView.class]) {
        [self cancelAllOf:n.object];
        objc_setAssociatedObject(n.object, kPrevTextKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        objc_setAssociatedObject(n.object, kPrevAttrKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
}

+ (void)load {
    dispatch_async(dispatch_get_main_queue(), ^{
        extern BOOL CLDModDisabled(void);
        if (CLDModDisabled()) return;
        NSNotificationCenter *c = NSNotificationCenter.defaultCenter;
        [c addObserver:self selector:@selector(began:) name:UITextFieldTextDidBeginEditingNotification object:nil];
        [c addObserver:self selector:@selector(began:) name:UITextViewTextDidBeginEditingNotification object:nil];
        [c addObserver:self selector:@selector(changed:) name:UITextFieldTextDidChangeNotification object:nil];
        [c addObserver:self selector:@selector(changed:) name:UITextViewTextDidChangeNotification object:nil];
        [c addObserver:self selector:@selector(ended:) name:UITextFieldTextDidEndEditingNotification object:nil];
        [c addObserver:self selector:@selector(ended:) name:UITextViewTextDidEndEditingNotification object:nil];
    });
}

@end
