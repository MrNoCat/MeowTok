// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Claudetok.h — prototypes of the TikTok classes we touch.
// We do not have TikTok headers; these declare only the members we use,
// taken from the static class dump (docs/01, docs/_sig-settings.txt).
// Signatures verified against MusicallyCore 47.5.0. Magic enum values are
// flagged where they must be confirmed on-device.
#import <UIKit/UIKit.h>

// ---- Settings model (classic AWESetting* machinery) ----

@interface AWESettingItemModel : NSObject
- (instancetype)initWithIdentifier:(NSString *)identifier;
@property (nonatomic, copy)   NSString *identifier;
@property (nonatomic, assign) NSInteger type;        // row kind (q)
@property (nonatomic, assign) NSInteger cellType;    // visual cell kind (q)
@property (nonatomic, copy)   NSString *title;
@property (nonatomic, copy)   NSString *subTitle;
@property (nonatomic, copy)   NSString *detail;
@property (nonatomic, copy)   NSString *iconImageName;
@property (nonatomic, assign) BOOL isSwitchOn;
@property (nonatomic, assign) BOOL isEnable;
@property (nonatomic, copy)   void (^cellTappedBlock)(void);
@property (nonatomic, copy)   void (^switchChangedBlock)(void);
@end

@interface AWESettingSectionModel : NSObject
@property (nonatomic, assign) NSInteger type;
@property (nonatomic, copy)   NSString *sectionHeaderTitle;
@property (nonatomic, assign) CGFloat   sectionHeaderHeight;
@property (nonatomic, strong) NSArray  *itemArray;
@end

@interface AWESettingBaseViewModel : NSObject
@property (nonatomic, strong) NSArray *sectionDataArray;   // of AWESettingSectionModel
- (void)refreshSectionDataArray;
@end

@interface AWESettingBaseViewController : UIViewController
@property (nonatomic, strong, readonly) AWESettingBaseViewModel *viewModel;
@property (nonatomic, strong) UITableView *tableView;
@end

// ---- Video model (download) — from docs/_sig-video.txt ----

@interface AWEURLModel : NSObject
@property (nonatomic, copy) NSArray<NSString *> *URLList;       // CDN urls to try
@property (nonatomic, copy) NSArray<NSString *> *originURLList;
@property (nonatomic, assign) long long remoteFileSize;        // bytes, for progress total
@end

@interface AWEVideoModel : NSObject
@property (nonatomic, strong) AWEURLModel *downloadNoWatermarkURL; // preferred (no watermark)
@property (nonatomic, strong, readonly) AWEURLModel *h264URL;      // no-watermark fallback
@property (nonatomic, strong) AWEURLModel *playURL;               // in-app stream (no watermark)
@property (nonatomic, strong, readonly) AWEURLModel *downloadURL;  // WATERMARKED — avoid
@property (nonatomic, strong) NSNumber *width;
@property (nonatomic, strong) NSNumber *height;
@property (nonatomic, strong, readonly) NSNumber *duration;
@end

@interface AWEMusicModel : NSObject
@property (nonatomic, strong) AWEURLModel *playURL;   // the sound's audio track
@property (nonatomic, copy)   NSString *musicName;
@property (nonatomic, copy)   NSString *authorName;
@end

@interface AWEAwemeModel : NSObject
@property (nonatomic, strong) AWEVideoModel *video;
@property (nonatomic, strong) AWEMusicModel *music;
@property (nonatomic, strong) id author;            // AWEUser (KVC only)
@property (nonatomic, copy)   NSString *shareURL;
@property (nonatomic, copy)   NSString *descriptionString;
@property (nonatomic, assign) BOOL isAds;          // paid ad
@property (nonatomic, assign) NSInteger awemeType; // content kind
@property (nonatomic, strong) id promoteTagInfo;    // "Promoted"/"Реклама" label
@property (nonatomic, assign) NSUInteger promoteEntryType;
@property (nonatomic, strong) id commerceModel;
@end

// ---- Share sheet (Share → Download) ----

@interface AWEShareContext : NSObject
@property (nonatomic, strong) id target;            // the shared AWEAwemeModel for video shares
@end

@interface AWEShareBaseChannel : NSObject
@property (nonatomic, strong, readonly) AWEShareContext *context;
@property (nonatomic, strong, readonly) id shareView;  // <AWEShareView>: dismissAnimated:completion:
- (void)shareWithCompletion:(id)completion;
@end

@interface AWEMediaDownloadOptions : NSObject
@property (nonatomic, strong) AWEAwemeModel *awemeModel;
@property (nonatomic, assign) BOOL allowDownloadWithoutWatermark;
@end

@interface AWEDownloadShareChannel : AWEShareBaseChannel
@end

// ---- Modern settings page ("Settings and privacy") ----

@interface TTKSettingsBaseViewController : UIViewController
- (UICollectionView *)collectionView;
@end

@interface TTKSettingsViewController : TTKSettingsBaseViewController
@end
