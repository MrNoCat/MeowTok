// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDDownloader — resolves the watermark-free video URL (or the sound's audio
// URL) from an AWEAwemeModel and downloads it with progress. Video goes to
// Photos; audio (Photos can't hold it) is handed to the share sheet so it can be
// saved to Files. One download at a time.
#import <UIKit/UIKit.h>
@class AWEAwemeModel;

@interface CLDDownloader : NSObject

+ (instancetype)shared;

// Resolve the best no-watermark URL for an aweme (downloadNoWatermarkURL → h264URL → playURL).
+ (NSString *)noWatermarkURLForAweme:(AWEAwemeModel *)aweme;

// Download the aweme's video and save to Photos. Shows a themed HUD.
- (void)downloadVideoFromAweme:(AWEAwemeModel *)aweme;

// Download the aweme's sound (music.playURL) and offer it in the share sheet.
- (void)downloadAudioFromAweme:(AWEAwemeModel *)aweme;

// A photo post's pictures, original quality without TikTok's watermark (one URL list per
// picture, in post order); nil for a video.
+ (NSArray<NSArray<NSString *> *> *)photoURLsForAweme:(AWEAwemeModel *)aweme;

// Download these pictures (one URL list each, first working URL wins) into Photos.
- (void)downloadPhotos:(NSArray<NSArray<NSString *> *> *)photos;

// Walk a view's responder chain / object graph for an AWEAwemeModel (fallback entry).
+ (AWEAwemeModel *)findAwemeFromView:(UIView *)view;

// Top-most presented view controller of the key window.
+ (UIViewController *)topViewController;

@end
