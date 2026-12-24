// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// The streak's «Что отправлять» (2.1.6, owner: «в огоньке должен открываться интерфейс для выбора одного стикера, который
// будет скидываться, из твоих избранных; убери эти «стикер 1, 2»; должен быть мини-предпросмотр стикера»). A sheet: the
// chosen sticker large on top (what the friends will get), the favourites as a grid of their own pictures under it, a
// «Текст» tile first. One tap chooses; the choice is marked with an accent ring and a tick.
#import <UIKit/UIKit.h>
#import "CLDStreak.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDPickerHost.h"

// 2.1.10 (owner: «стикеры в выборе огонька не рисуются»): the saved favourites keep "" for a missing link, and
// `staticURL ?: animateURL` took that empty string, so nothing was loaded; TikTok's picture links also stop working
// after a while (they are signed). Now every non-empty link is tried in turn and a picture that loaded once is kept on
// disk under the sticker's id, so it shows even after its link has expired.
static NSCache<NSString *, UIImage *> *CLDStickerThumbCache(void) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 120; });
    return cache;
}
static NSString *CLDStickerDir(void) {
    static NSString *dir;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"meowtok-stickers"];
    });
    return dir;
}
static NSString *CLDThumbFile(NSString *sid) {
    if (!sid.length) return nil;
    NSCharacterSet *bad = [[NSCharacterSet alphanumericCharacterSet] invertedSet];
    NSString *safe = [[sid componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@"_"];
    return [CLDStickerDir() stringByAppendingPathComponent:[safe stringByAppendingString:@".png"]];
}
static NSArray<NSString *> *CLDStickerURLs(CLDStreakStickerCandidate *c, BOOL animatedFirst) {
    NSMutableArray *out = [NSMutableArray array];
    NSArray *order = animatedFirst ? @[c.animateURL ?: @"", c.staticURL ?: @""] : @[c.staticURL ?: @"", c.animateURL ?: @""];
    for (NSString *u in order) if (u.length && ![out containsObject:u]) [out addObject:u];
    return out;
}
static void CLDLoadFrom(NSArray<NSString *> *urls, NSUInteger i, void (^done)(UIImage *img)) {
    if (i >= urls.count) { dispatch_async(dispatch_get_main_queue(), ^{ done(nil); }); return; }
    NSURL *u = [NSURL URLWithString:urls[i]];
    if (!u) { CLDLoadFrom(urls, i + 1, done); return; }
    [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 200;
        UIImage *img = d.length && code < 400 ? [UIImage imageWithData:d] : nil;
        if (!img) { CLDLoadFrom(urls, i + 1, done); return; }
        dispatch_async(dispatch_get_main_queue(), ^{ done(img); });
    }] resume];
}
static void CLDLoadSticker(CLDStreakStickerCandidate *c, BOOL animatedFirst, void (^done)(UIImage *img)) {
    NSCache<NSString *, UIImage *> *thumbs = CLDStickerThumbCache();
    NSString *key = c.stickerID.length ? c.stickerID : (c.staticURL.length ? c.staticURL : c.animateURL);
    if (!key.length) { done(nil); return; }
    UIImage *hit = [thumbs objectForKey:key];
    if (hit) { done(hit); return; }
    NSString *file = CLDThumbFile(c.stickerID);
    NSArray *urls = CLDStickerURLs(c, animatedFirst);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *disk = file ? [UIImage imageWithContentsOfFile:file] : nil;
        if (disk) {
            dispatch_async(dispatch_get_main_queue(), ^{ [thumbs setObject:disk forKey:key]; done(disk); });
            return;
        }
        CLDLoadFrom(urls, 0, ^(UIImage *img) {
            if (img) {
                [thumbs setObject:img forKey:key];
                if (file) {
                    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                        static dispatch_once_t dirOnce;
                        dispatch_once(&dirOnce, ^{
                            [NSFileManager.defaultManager createDirectoryAtPath:CLDStickerDir() withIntermediateDirectories:YES attributes:nil error:nil];
                        });
                        NSData *png = UIImagePNGRepresentation(img);
                        if (png.length && png.length < 2 * 1024 * 1024) [png writeToFile:file atomically:YES];
                    });
                }
            }
            done(img);
        });
    });
}

// 2.1.14 (owner: «когда выбираешь стикер для продления огонька, к некоторым из них цвет акцента применяется»): the
// accent tint (CLDAccentTint.x) turns small one-colour pictures into accent icons and spares artwork by the names of the
// views it lies in. The cells were spared («Sticker»), the big preview on top was not: it now lies in a view so named.
@interface CLDStickerStage : UIView
@end
@implementation CLDStickerStage
@end

@interface CLDStickerCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *image;
@property (nonatomic, strong) UILabel *text;
@property (nonatomic, strong) UIImageView *tick;
@property (nonatomic, copy) NSString *url;
@end
@implementation CLDStickerCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        self.contentView.backgroundColor = t.surface2;
        self.contentView.layer.cornerRadius = 18;
        self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
        _image = [[UIImageView alloc] initWithFrame:CGRectInset(self.contentView.bounds, 10, 10)];
        _image.contentMode = UIViewContentModeScaleAspectFit;
        _image.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.contentView addSubview:_image];
        _text = [[UILabel alloc] initWithFrame:self.contentView.bounds];
        _text.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _text.textAlignment = NSTextAlignmentCenter;
        _text.font = [t displayFontOfSize:22 weight:UIFontWeightBold];
        _text.textColor = t.textPrimary;
        [self.contentView addSubview:_text];
        _tick = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill"]];
        _tick.tintColor = t.accentBright;
        _tick.backgroundColor = t.bg;
        _tick.layer.cornerRadius = 10;
        _tick.frame = CGRectMake(f.size.width - 24, 4, 20, 20);
        [self.contentView addSubview:_tick];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _tick.frame = CGRectMake(self.contentView.bounds.size.width - 24, 4, 20, 20);
}
- (void)setPicked:(BOOL)on {
    self.contentView.layer.borderWidth = on ? 2.5 : 0;
    self.contentView.layer.borderColor = CLDTheme.shared.accentBright.CGColor;
    self.tick.hidden = !on;
}
@end

@interface CLDStickerPickerVC : UIViewController <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, copy) NSArray<CLDStreakStickerCandidate *> *items;
@property (nonatomic, copy) void (^onDone)(void);
@end
@implementation CLDStickerPickerVC {
    UICollectionView *_grid;
    UIImageView *_big;
    UILabel *_bigText, *_caption, *_hint;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Что отправлять");
    title.font = [t displayFontOfSize:22 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *stage = [CLDStickerStage new];
    stage.backgroundColor = t.surface;
    stage.layer.cornerRadius = 28;
    stage.layer.cornerCurve = kCACornerCurveContinuous;
    stage.translatesAutoresizingMaskIntoConstraints = NO;
    _big = [UIImageView new];
    _big.contentMode = UIViewContentModeScaleAspectFit;
    _big.translatesAutoresizingMaskIntoConstraints = NO;
    _bigText = [UILabel new];
    _bigText.font = [t displayFontOfSize:40 weight:UIFontWeightBold];
    _bigText.textColor = t.textPrimary;
    _bigText.textAlignment = NSTextAlignmentCenter;
    _bigText.adjustsFontSizeToFitWidth = YES;
    _bigText.minimumScaleFactor = 0.4;
    _bigText.translatesAutoresizingMaskIntoConstraints = NO;
    _caption = [UILabel new];
    _caption.font = [t bodyFontOfSize:13 weight:UIFontWeightMedium];
    _caption.textColor = t.textMuted;
    _caption.textAlignment = NSTextAlignmentCenter;
    _caption.translatesAutoresizingMaskIntoConstraints = NO;
    for (UIView *v in @[_big, _bigText, _caption]) [stage addSubview:v];
    UICollectionViewFlowLayout *lay = [UICollectionViewFlowLayout new];
    lay.minimumInteritemSpacing = 8;
    lay.minimumLineSpacing = 8;
    lay.sectionInset = UIEdgeInsetsMake(4, 16, 24, 16);
    _grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:lay];
    _grid.backgroundColor = UIColor.clearColor;
    _grid.dataSource = self;
    _grid.delegate = self;
    [_grid registerClass:CLDStickerCell.class forCellWithReuseIdentifier:@"s"];
    _grid.translatesAutoresizingMaskIntoConstraints = NO;
    _hint = [UILabel new];
    _hint.numberOfLines = 0;
    _hint.font = [t bodyFontOfSize:14 weight:UIFontWeightRegular];
    _hint.textColor = t.textMuted;
    _hint.textAlignment = NSTextAlignmentCenter;
    _hint.text = CLDL(@"Избранных стикеров пока нет. Открой стикеры в любом чате TikTok один раз, и избранные появятся здесь сами.");
    _hint.translatesAutoresizingMaskIntoConstraints = NO;
    for (UIView *v in @[title, stage, _grid, _hint]) [self.view addSubview:v];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:g.topAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [stage.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:14],
        [stage.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [stage.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [stage.heightAnchor constraintEqualToConstant:170],
        [_big.centerXAnchor constraintEqualToAnchor:stage.centerXAnchor],
        [_big.topAnchor constraintEqualToAnchor:stage.topAnchor constant:16],
        [_big.widthAnchor constraintEqualToConstant:110],
        [_big.heightAnchor constraintEqualToConstant:110],
        [_bigText.centerXAnchor constraintEqualToAnchor:_big.centerXAnchor],
        [_bigText.centerYAnchor constraintEqualToAnchor:_big.centerYAnchor],
        [_bigText.widthAnchor constraintEqualToAnchor:stage.widthAnchor constant:-40],
        [_caption.topAnchor constraintEqualToAnchor:_big.bottomAnchor constant:10],
        [_caption.leadingAnchor constraintEqualToAnchor:stage.leadingAnchor constant:16],
        [_caption.trailingAnchor constraintEqualToAnchor:stage.trailingAnchor constant:-16],
        [_grid.topAnchor constraintEqualToAnchor:stage.bottomAnchor constant:16],
        [_grid.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_grid.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_grid.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_hint.topAnchor constraintGreaterThanOrEqualToAnchor:stage.bottomAnchor constant:20],
        [_hint.bottomAnchor constraintLessThanOrEqualToAnchor:g.bottomAnchor constant:-12],
        [_hint.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:32],
        [_hint.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-32],
    ]];
    NSLayoutConstraint *hintPreferredTop = [_hint.topAnchor constraintEqualToAnchor:stage.bottomAnchor constant:110];
    hintPreferredTop.priority = UILayoutPriorityDefaultHigh;
    hintPreferredTop.active = YES;
    [self showChoice];
    __weak typeof(self) ws = self;
    [CLDStreak.shared loadFavoritesWithCompletion:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDStickerPickerVC *s = ws;
            if (!s) return;
            s.items = CLDStreak.shared.ownStickers;
            [s reload];
        });
    }];
}
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [coordinator animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> ctx) {
        [self->_grid.collectionViewLayout invalidateLayout];
    } completion:nil];
}
- (void)reload { [_grid reloadData]; [self showChoice]; }
- (BOOL)textChosen { return CLDStreak.shared.contentType != CLDStreakContentTypeSticker; }
- (CLDStreakStickerCandidate *)chosen {
    if ([self textChosen]) return nil;
    for (CLDStreakStickerCandidate *c in self.items) if ([c.stickerID isEqualToString:CLDStreak.shared.selectedStickerID]) return c;
    return nil;
}
// The stage: what will actually be sent.
- (void)showChoice {
    _hint.hidden = self.items.count > 0;
    if ([self textChosen]) {
        _big.image = nil;
        NSString *txt = CLDStreak.shared.customText.length ? CLDStreak.shared.customText : @"🔥";
        _bigText.text = [txt componentsSeparatedByString:@"|"].firstObject;
        _caption.text = CLDL(@"Будет отправлен текст");
        return;
    }
    CLDStreakStickerCandidate *c = [self chosen];
    if (!c) {
        _big.image = nil;
        _bigText.text = nil;
        _caption.text = CLDL(@"Выбери стикер ниже");
        return;
    }
    _bigText.text = nil;
    _caption.text = c.displayName.length ? c.displayName : CLDL(@"Будет отправлен этот стикер");
    __weak typeof(self) ws = self;
    __weak UIImageView *wb = _big;
    NSString *sid = c.stickerID;
    CLDLoadSticker(c, YES, ^(UIImage *img) {
        CLDStickerPickerVC *s = ws;
        if (s && [[s chosen].stickerID isEqualToString:sid]) wb.image = img;
    });
}
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return (NSInteger)self.items.count + 1; }
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip {
    CGFloat w = MAX(44, floor((cv.bounds.size.width - 32 - 8 * 3) / 4));
    return CGSizeMake(w, w);
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    CLDStickerCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"s" forIndexPath:ip];
    if (ip.item == 0) {
        cell.image.image = nil;
        cell.text.text = CLDL(@"Аа");
        cell.url = nil;
        [cell setPicked:[self textChosen]];
        cell.accessibilityLabel = CLDL(@"Текст");
        return cell;
    }
    CLDStreakStickerCandidate *c = self.items[(NSUInteger)ip.item - 1];
    cell.text.text = nil;
    cell.image.image = nil;
    NSString *url = c.stickerID.length ? c.stickerID : (c.staticURL.length ? c.staticURL : c.animateURL);
    cell.url = url;
    __weak CLDStickerCell *wc = cell;
    CLDLoadSticker(c, NO, ^(UIImage *img) { if ([wc.url isEqualToString:url]) wc.image.image = img; });
    [cell setPicked:![self textChosen] && [c.stickerID isEqualToString:CLDStreak.shared.selectedStickerID]];
    cell.accessibilityLabel = c.displayName.length ? c.displayName : CLDL(@"Стикер");
    return cell;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (ip.item == 0) CLDStreak.shared.contentType = CLDStreakContentTypeText;
    else {
        CLDStreak.shared.selectedStickerID = self.items[(NSUInteger)ip.item - 1].stickerID;
        CLDStreak.shared.contentType = CLDStreakContentTypeSticker;
    }
    [cv reloadData];
    [self showChoice];
    // the stage answers with a small bounce: this is now what goes out
    _big.transform = CGAffineTransformMakeScale(0.85, 0.85);
    _bigText.transform = _big.transform;
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.6 options:0 animations:^{
        self->_big.transform = CGAffineTransformIdentity;
        self->_bigText.transform = CGAffineTransformIdentity;
    } completion:nil];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed && self.onDone) {
        void (^cb)(void) = self.onDone;
        self.onDone = nil;
        cb();
    }
}
@end

void CLDShowStickerPicker(UIViewController *host, void (^done)(void)) {
    CLDStickerPickerVC *vc = [CLDStickerPickerVC new];
    vc.items = CLDStreak.shared.ownStickers;
    vc.onDone = done;
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sh = vc.sheetPresentationController;
        sh.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        sh.prefersGrabberVisible = YES;
        sh.preferredCornerRadius = 32;
    }
    [CLDPickerHost present:vc from:host];
}
