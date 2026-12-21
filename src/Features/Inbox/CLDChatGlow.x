// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Chat list rows: the green «online» dot is kept whole (owner 0.42, photo 18).
// The avatar glow («Подсветка аватарок», inbox.avatarGlow) was removed entirely in 0.57 (owner).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

extern void CLDAvatarClearMask(UIView *v);

// The green «online» dot cut off by the avatar's round clip (owner 0.42, photo 18: rows with a
// story ring). The dot — a small green round view, or one named *Online* / *Active* — is
// freed from any clipping container it sticks out of; that container's pictures keep their
// round clip on themselves, so the avatar still looks the same.
static BOOL CLDIsOnlineDot(UIView *v) {
    CGSize s = v.bounds.size;
    if (s.width < 6 || s.width > 22 || fabs(s.width - s.height) > 2 || v.hidden) return NO;
    NSString *n = NSStringFromClass(v.class);
    if ([n containsString:@"Online"] || [n containsString:@"ActiveStatus"]) return YES;
    CGFloat h = 0, sat = 0, b = 0, a = 0;
    UIColor *c = v.backgroundColor;
    if (!c && [v.layer isKindOfClass:CAShapeLayer.class]) {
        CGColorRef fc = ((CAShapeLayer *)v.layer).fillColor;
        if (fc) c = [UIColor colorWithCGColor:fc];
    }
    if (![c getHue:&h saturation:&sat brightness:&b alpha:&a]) return NO;
    return a > 0.8 && sat > 0.45 && b > 0.5 && h > 0.22 && h < 0.45;
}

static void CLDFreeDot(UIView *dot, UIView *stop) {
    UIView *child = dot;
    for (UIView *up = dot.superview; up && up != stop; child = up, up = up.superview) {
        CGRect r = [dot convertRect:dot.bounds toView:up];
        // Our avatar-shape mask on a wrapper (the picture inside keeps its own) — off.
        if ([up.layer.mask.name isEqualToString:@"cld.mask"] && !CGRectContainsRect(CGRectInset(up.bounds, 2, 2), r) &&
            ![up isKindOfClass:UIImageView.class]) CLDAvatarClearMask(up);
        BOOL clips = up.layer.masksToBounds || up.clipsToBounds;
        if (!clips || up.bounds.size.width < 1 || CGRectContainsRect(up.bounds, r)) continue;
        CGFloat radius = up.layer.cornerRadius;
        up.clipsToBounds = NO;
        up.layer.masksToBounds = NO;
        for (UIView *sv in up.subviews) {
            if (![sv isKindOfClass:UIImageView.class] || sv == dot || sv.bounds.size.width < 1) continue;
            sv.layer.cornerRadius = radius > 0 ? radius : sv.bounds.size.width / 2;
            sv.layer.masksToBounds = YES;
        }
    }
}

static void CLDFindDots(UIView *root, UIView *cell, int depth) {
    for (UIView *v in root.subviews) {
        if (CLDIsOnlineDot(v)) { CLDFreeDot(v, cell); continue; }
        if (depth > 0) CLDFindDots(v, cell, depth - 1);
    }
}

%hook AWEIMInboxChatCollectionViewCell
- (void)layoutSubviews {
    %orig;
    @try { CLDFindDots((UIView *)self, (UIView *)self, 8); } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
