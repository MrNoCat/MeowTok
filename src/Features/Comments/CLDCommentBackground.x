// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Свой фон комментариев» (comments.bg, 2.1.4, owner: «фото, видео или GIF на фоне комментариев, можно в меню мода
// поставить»). The file the user picked lives in Documents/meowtok/background/ (comments.bg = its name). In the
// comment panel (TTKCommentPanelViewController) it is laid under the list inside TikTok's sheet
// (TTKCommentArchContainerView): a picture, an animated GIF (its own frames), or a muted looping video — with a
// veil in the theme's colour so the text stays readable. The list and its rows become see-through over it; with no
// background set nothing of this runs.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDFiles.h"
#import "CLDLogger.h"

static NSURL *CLDCommentBGURL(void) {
    id n = [CLDSettings.shared objectForKey:@"comments.bg"];
    if (![n isKindOfClass:NSString.class] || ![n length]) return nil;
    NSURL *u = [CLDFilesDir(@"background") URLByAppendingPathComponent:n];
    return [NSFileManager.defaultManager fileExistsAtPath:u.path] ? u : nil;
}

@interface CLDCommentBGView : UIView
@property (nonatomic, copy) NSString *loaded;
@property (nonatomic, strong) UIImageView *image;
@property (nonatomic, strong) AVQueuePlayer *player;
@property (nonatomic, strong) AVPlayerLooper *looper;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) UIView *veil;
@end

@implementation CLDCommentBGView
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;
        self.image = [[UIImageView alloc] initWithFrame:self.bounds];
        self.image.contentMode = UIViewContentModeScaleAspectFill;
        self.image.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:self.image];
        self.veil = [[UIView alloc] initWithFrame:self.bounds];
        self.veil.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:self.veil];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.playerLayer.frame = self.bounds;
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    self.veil.backgroundColor = dark ? [UIColor colorWithWhite:0 alpha:0.5] : [UIColor colorWithWhite:1 alpha:0.6];
}
- (void)loadURL:(NSURL *)u {
    if ([self.loaded isEqualToString:u.lastPathComponent]) return;
    self.loaded = u.lastPathComponent;
    [self.player pause];
    [self.playerLayer removeFromSuperlayer];
    self.player = nil; self.looper = nil; self.playerLayer = nil;
    self.image.image = nil;
    NSString *ext = u.pathExtension.lowercaseString;
    if ([@[@"mp4", @"mov", @"m4v"] containsObject:ext]) {
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:u];
        self.player = [AVQueuePlayer queuePlayerWithItems:@[]];
        self.player.muted = YES;
        self.player.preventsDisplaySleepDuringVideoPlayback = NO;
        self.looper = [AVPlayerLooper playerLooperWithPlayer:self.player templateItem:item];
        self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
        self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        self.playerLayer.frame = self.bounds;
        [self.layer insertSublayer:self.playerLayer above:self.image.layer];
        [self.player play];
        return;
    }
    // Pictures and GIFs off the main thread (a long GIF is many frames), downscaled to the panel.
    NSString *key = u.lastPathComponent;
    CGFloat maxSide = MAX(UIScreen.mainScreen.bounds.size.width, UIScreen.mainScreen.bounds.size.height) * UIScreen.mainScreen.scale;
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *img = nil;
        CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)u, NULL);
        if (src) {
            size_t n = CGImageSourceGetCount(src);
            NSDictionary *opts = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @(MIN(maxSide, 1400)),
                                    (id)kCGImageSourceCreateThumbnailWithTransform: @YES };
            if (n > 1) {
                NSDictionary *gifOpts = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @(MIN(maxSide, 640)),
                                           (id)kCGImageSourceCreateThumbnailWithTransform: @YES };
                NSMutableArray *frames = [NSMutableArray array];
                double total = 0;
                size_t step = n > 45 ? (n + 44) / 45 : 1;   // bounded <= 45 frames @ <= 640 px to prevent jetsam OOM
                for (size_t i = 0; i < n; i += step) {
                    CGImageRef f = CGImageSourceCreateThumbnailAtIndex(src, i, (__bridge CFDictionaryRef)gifOpts);
                    if (!f) continue;
                    [frames addObject:[UIImage imageWithCGImage:f]];
                    CGImageRelease(f);
                    NSDictionary *p = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, i, NULL));
                    NSDictionary *g = p[(id)kCGImagePropertyGIFDictionary] ?: p[(id)kCGImagePropertyPNGDictionary] ?: p[@"{WebP}"];
                    double d = [g[@"UnclampedDelayTime"] doubleValue] ?: [g[@"DelayTime"] doubleValue];
                    total += (d > 0.01 ? d : 0.1) * step;
                }
                if (frames.count) img = [UIImage animatedImageWithImages:frames duration:MAX(total, 0.1)];
            } else {
                CGImageRef f = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
                if (f) { img = [UIImage imageWithCGImage:f]; CGImageRelease(f); }
            }
            CFRelease(src);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(ws) ss = ws;
            if (!ss || ![ss.loaded isEqualToString:key]) return;
            ss.image.image = img;
        });
    });
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self.player play]; else [self.player pause];
}
@end

static const void *kBGKey = &kBGKey;
static const void *kClearedKey = &kClearedKey;
static const void *kClearedViewsKey = &kClearedViewsKey;

static void CLDRestoreClearedViews(id owner) {
    NSHashTable<UIView *> *set = objc_getAssociatedObject(owner, kClearedViewsKey);
    for (UIView *v in set.allObjects) {
        id orig = objc_getAssociatedObject(v, kClearedKey);
        if (orig) {
            v.backgroundColor = [orig isKindOfClass:UIColor.class] ? orig : nil;
            objc_setAssociatedObject(v, kClearedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    [set removeAllObjects];
}

static UIView *CLDFindArch(UIView *root, int depth) {
    if ([NSStringFromClass(root.class) containsString:@"CommentArchContainer"]) return root;
    if (depth <= 0) return nil;
    for (UIView *s in root.subviews) { UIView *f = CLDFindArch(s, depth - 1); if (f) return f; }
    return nil;
}

static BOOL gBGActive = NO;   // cached: the rows ask on every layout
static BOOL CLDBGActive(void) { return gBGActive; }

%hook TTKCommentPanelViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try {
        UIViewController *vc = (UIViewController *)self;
        UIView *arch = CLDFindArch(vc.view, 8);
        CLDCommentBGView *bg = objc_getAssociatedObject(self, kBGKey);
        NSURL *u = CLDCommentBGURL();
        if (!u || !arch) {
            if (bg) {
                [bg.player pause];
                bg.image.image = nil;
                [bg removeFromSuperview];
                objc_setAssociatedObject(self, kBGKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            CLDRestoreClearedViews(self);
            return;
        }
        if (!bg) {
            bg = [[CLDCommentBGView alloc] initWithFrame:arch.bounds];
            bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            objc_setAssociatedObject(self, kBGKey, bg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (bg.superview != arch) [arch insertSubview:bg atIndex:0];
        bg.frame = arch.bounds;
        [bg loadURL:u];
        // TikTok's own fills between the sheet and the rows give way (once per view, saving original for restore).
        NSHashTable<UIView *> *cleared = objc_getAssociatedObject(self, kClearedViewsKey);
        if (!cleared) {
            cleared = [NSHashTable weakObjectsHashTable];
            objc_setAssociatedObject(self, kClearedViewsKey, cleared, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:arch.subviews];
        for (int k = 0; q.count && k < 80; k++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v == bg) continue;
            if ([v isKindOfClass:UIScrollView.class] || [NSStringFromClass(v.class) containsString:@"Passthrough"]) {
                if (!objc_getAssociatedObject(v, kClearedKey)) {
                    objc_setAssociatedObject(v, kClearedKey, v.backgroundColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    v.backgroundColor = UIColor.clearColor;
                }
                [cleared addObject:v];
                if ([v isKindOfClass:UITableView.class]) continue;   // rows clear themselves below
            }
            [q addObjectsFromArray:v.subviews];
        }
    } @catch (__unused NSException *e) {}
}
%end

// Rows see-through while a background is set.
%hook AWECommentPanelBaseCell
- (void)layoutSubviews {
    %orig;
    if (!CLDBGActive()) return;
    UITableViewCell *c = (UITableViewCell *)self;
    c.backgroundColor = UIColor.clearColor;
    c.contentView.backgroundColor = UIColor.clearColor;
}
%end
%hook _TtC17TikTokCommentImpl18TTKCommentItemView
- (void)layoutSubviews {
    %orig;
    if (!CLDBGActive()) return;
    ((UIView *)self).backgroundColor = UIColor.clearColor;
    UIView *cell = ((UIView *)self).superview;
    for (int i = 0; cell && i < 3; i++, cell = cell.superview)
        if ([cell isKindOfClass:UITableViewCell.class] || [cell isKindOfClass:UICollectionViewCell.class]) {
            cell.backgroundColor = UIColor.clearColor;
            if ([cell respondsToSelector:@selector(contentView)]) [(id)cell contentView].backgroundColor = UIColor.clearColor;
            break;
        }
}
%end

// The menu: copy the picked file in BEFORE deleting the old one (atomic swap), or clear it.
NSString *CLDCommentBGSet(NSURL *src) {
    NSURL *dir = CLDFilesDir(@"background");
    if (!src) {
        for (NSURL *old in [NSFileManager.defaultManager contentsOfDirectoryAtURL:dir includingPropertiesForKeys:nil options:0 error:nil])
            [NSFileManager.defaultManager removeItemAtURL:old error:nil];
        [CLDSettings.shared setObject:nil forKey:@"comments.bg"];
        return nil;
    }
    NSString *ext = src.pathExtension.lowercaseString.length ? src.pathExtension.lowercaseString : @"jpg";
    NSString *name = [NSString stringWithFormat:@"comments-%@.%@", NSUUID.UUID.UUIDString, ext];
    NSURL *dst = [dir URLByAppendingPathComponent:name];
    BOOL scoped = [src startAccessingSecurityScopedResource];
    NSError *err = nil;
    BOOL copied = [NSFileManager.defaultManager copyItemAtURL:src toURL:dst error:&err];
    if (scoped) [src stopAccessingSecurityScopedResource];
    if (!copied || err) { CLDLog(@"comments bg: copy failed %@", err.localizedDescription); return nil; }
    for (NSURL *old in [NSFileManager.defaultManager contentsOfDirectoryAtURL:dir includingPropertiesForKeys:nil options:0 error:nil]) {
        if (![old.lastPathComponent isEqualToString:name]) [NSFileManager.defaultManager removeItemAtURL:old error:nil];
    }
    [CLDSettings.shared setObject:name forKey:@"comments.bg"];
    return name;
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (!objc_getClass("TTKCommentPanelViewController")) return;
    %init;
    gBGActive = CLDCommentBGURL() != nil;
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { gBGActive = CLDCommentBGURL() != nil; }];
}
