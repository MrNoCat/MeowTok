// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDPreviewArt — live pictures at the top of a menu group (2.1.30, the reference's settings art). Each one reads the
// switches it shows and moves to their new state when one of them changes, while the menu stays open.
#import <UIKit/UIKit.h>

// A phone with the feed as the mod makes it look: a landscape video whose black bars glow (video.ambient), the liked
// heart (like.accent), the author's date and region (feature.videoMeta), the description behind ⓘ (feature.descInfo),
// the bottom bar as a capsule (feature.m3TabBar).
@interface CLDPhoneArt : UIView
@property (nonatomic, strong) UIImage *avatar;   // the author's picture on the right rail
+ (instancetype)art;
@end

// The user's avatar, large: in the shape chosen (avatar.shape, turning with avatar.spin) and in their frame when they
// have one.
@interface CLDAvatarArt : UIView
@property (nonatomic, strong) UIImage *picture;
@property (nonatomic) BOOL framed;   // the «Ангельское свечение» frame around it
+ (instancetype)art;
@end
