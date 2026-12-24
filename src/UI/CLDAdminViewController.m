// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDAdminViewController.h"
#import "CLDRegistry.h"
#import "CLDBadgeView.h"
#import "CLDTheme.h"
#import "CLDSheet.h"
#import "CLDLoc.h"
#import "CLDSettings.h"

NSDictionary *CLDSocialRec(NSString *uid);
NSArray<NSString *> *CLDSocialRecUIDs(void);
void CLDSocialSetRec(NSString *uid, BOOL on, NSString *reason, void (^done)(BOOL ok, NSString *msg));
void CLDSocialRefresh(void);
void CLDPickPhoto(UIViewController *host, void (^done)(UIImage *img));

static NSString * const kRecFilter = @"_rec";
static NSString * const kFrameFilter = @"_frame";
extern UIImage *CLDCustomFramePreview(NSString *style, NSString *c1Hex, NSString *c2Hex, CGFloat size);

static NSString *CLDFrameStyleName(NSString *style) {
    if ([style isEqualToString:@"cat"])       return CLDL(@"Кошка (ушки и усы)");
    if ([style isEqualToString:@"bunny"])     return CLDL(@"Зайка (ушки)");
    if ([style isEqualToString:@"devil"])     return CLDL(@"Демон (рожки)");
    if ([style isEqualToString:@"crown"])     return CLDL(@"Корона");
    if ([style isEqualToString:@"angel"])     return CLDL(@"Крылья ангела");
    if ([style isEqualToString:@"butterfly"]) return CLDL(@"Бабочки");
    if ([style isEqualToString:@"sakura"])    return CLDL(@"Сакура");
    if ([style isEqualToString:@"hearts"])    return CLDL(@"Сердечки");
    if ([style isEqualToString:@"frost"])     return CLDL(@"Мороз и снежинки");
    if ([style isEqualToString:@"fire"])      return CLDL(@"Пламя");
    if ([style isEqualToString:@"cyber"])     return CLDL(@"Киберпанк");
    if ([style isEqualToString:@"aurora"])    return CLDL(@"Северное сияние");
    if ([style isEqualToString:@"dragon"])    return CLDL(@"Молнии и энергия");
    if ([style isEqualToString:@"halo"])      return CLDL(@"Сияние");
    if ([style isEqualToString:@"ring"])      return CLDL(@"Градиентное кольцо");
    if ([style isEqualToString:@"neon"])      return CLDL(@"Неон");
    if ([style isEqualToString:@"sparks"])    return CLDL(@"Искры и звёзды");
    return CLDL(@"Лучи");
}

static NSArray<NSArray *> *CLDFrameColorPresets(void) {
    return @[
        @[CLDL(@"Рубин"), @"#FF2E54"],
        @[CLDL(@"Малиновый"), @"#F43F5E"],
        @[CLDL(@"Роза"), @"#FF7EB3"],
        @[CLDL(@"Золото"), @"#FFD65A"],
        @[CLDL(@"Закат"), @"#FB923C"],
        @[CLDL(@"Пламя"), @"#FF5E1A"],
        @[CLDL(@"Изумруд"), @"#34D399"],
        @[CLDL(@"Мята"), @"#2DD4BF"],
        @[CLDL(@"Бирюза"), @"#06B6D4"],
        @[CLDL(@"Лёд"), @"#7DD3FC"],
        @[CLDL(@"Синий неон"), @"#3B82F6"],
        @[CLDL(@"Аметист"), @"#A78BFA"],
        @[CLDL(@"Лаванда"), @"#C084FC"],
        @[CLDL(@"Белый свет"), @"#FFF5E4"],
        @[CLDL(@"Свой HEX…"), @""],
    ];
}

// Interactive custom frame builder (live preview + name + 18 styles + 2 colors + rotation).
@interface CLDFrameEditorVC : UITableViewController
@property (nonatomic, copy) NSString *editFID;   // nil = create new (admin studio mode)
@property (nonatomic, copy) void (^onSaved)(NSString *fid);
@property (nonatomic) BOOL personalMode;         // YES = user editing their own personal frame from «Профиль»
@property (nonatomic, copy) NSDictionary *initialDef;
@property (nonatomic, copy) void (^onPersonalSaved)(NSDictionary *def);   // nil = deleted
@end

@implementation CLDFrameEditorVC {
    NSString *_title;
    NSString *_style;
    NSString *_c1;
    NSString *_c2;
    BOOL _spin;
    BOOL _saving;
    UIImageView *_previewImg;
}
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.overrideUserInterfaceStyle = t.nothingLight ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    self.tableView.backgroundColor = t.bg;
    self.tableView.separatorColor = t.hairline;
    NSDictionary *ex = self.personalMode ? self.initialDef : (self.editFID ? [CLDRegistry.shared frameDefForID:self.editFID] : nil);
    _title = ex[@"title"] ?: (self.personalMode ? CLDL(@"Своя рамка") : CLDL(@"Новая рамка"));
    _style = ex[@"style"] ?: @"cat";
    _c1 = ex[@"c1"] ?: @"#7DD3FC";
    _c2 = ex[@"c2"] ?: @"#A78BFA";
    _spin = ex ? [ex[@"spin"] boolValue] : NO;
    self.title = self.personalMode ? CLDL(@"Моя рамка") : (ex ? CLDL(@"Редактировать рамку") : CLDL(@"Создать рамку"));
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Сохранить")
                                                                              style:UIBarButtonItemStyleDone target:self action:@selector(saveFrame)];
    // Live preview header
    UIView *hdr = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 152)];
    hdr.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UIView *av = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 68, 68)];
    av.center = CGPointMake(hdr.bounds.size.width / 2, 76);
    av.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    av.backgroundColor = t.surface2;
    av.layer.cornerRadius = 34;
    UIImageView *person = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"person.fill"]];
    person.tintColor = t.textMuted;
    person.contentMode = UIViewContentModeScaleAspectFit;
    person.frame = CGRectInset(av.bounds, 18, 18);
    [av addSubview:person];
    _previewImg = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 128, 128)];
    _previewImg.center = av.center;
    _previewImg.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    _previewImg.contentMode = UIViewContentModeScaleAspectFit;
    [hdr addSubview:_previewImg];
    [hdr addSubview:av];
    self.tableView.tableHeaderView = hdr;
    [self refreshPreview];
}
- (void)syncPreviewArt {
    _previewImg.image = CLDCustomFramePreview(_style, _c1, _c2, 136);
    [_previewImg.layer removeAnimationForKey:@"cld.prevSpin"];
    if (_spin) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        a.fromValue = @0; a.toValue = @(M_PI * 2); a.duration = 12; a.repeatCount = HUGE_VALF;
        a.removedOnCompletion = NO;
        [_previewImg.layer addAnimation:a forKey:@"cld.prevSpin"];
    }
}
- (void)refreshPreview {
    [self syncPreviewArt];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv {
    return (self.editFID || (self.personalMode && self.initialDef.count)) ? 2 : 1;
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s == 0 ? 5 : 1; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDTheme *t = CLDTheme.shared;
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    c.backgroundColor = t.surface;
    c.textLabel.textColor = t.textPrimary;
    c.textLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    c.detailTextLabel.textColor = t.textMuted;
    c.imageView.tintColor = t.accentBright;
    if (ip.section == 1) {
        c.textLabel.text = CLDL(@"Удалить рамку");
        c.textLabel.textColor = UIColor.systemRedColor;
        c.imageView.image = [UIImage systemImageNamed:@"trash"];
        c.imageView.tintColor = UIColor.systemRedColor;
        return c;
    }
    if (ip.row == 0) {
        c.textLabel.text = CLDL(@"Название");
        c.detailTextLabel.text = _title;
        c.imageView.image = [UIImage systemImageNamed:@"textformat"];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (ip.row == 1) {
        c.textLabel.text = CLDL(@"Стиль");
        c.detailTextLabel.text = CLDFrameStyleName(_style);
        c.imageView.image = [UIImage systemImageNamed:@"sparkles"];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (ip.row == 2 || ip.row == 3) {
        NSString *hex = ip.row == 2 ? _c1 : _c2;
        c.textLabel.text = ip.row == 2 ? CLDL(@"Основной цвет") : CLDL(@"Второй цвет");
        c.detailTextLabel.text = hex;
        unsigned int v = 0;
        [[NSScanner scannerWithString:[hex stringByReplacingOccurrencesOfString:@"#" withString:@""]] scanHexInt:&v];
        UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 22, 22)];
        dot.layer.name = @"cld.swatch";
        dot.backgroundColor = [CLDTheme colorFromHex:v];
        dot.layer.cornerRadius = 11;
        dot.layer.borderWidth = 1;
        dot.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
        c.accessoryView = dot;
        c.imageView.image = [UIImage systemImageNamed:@"paintpalette.fill"];
    } else {
        c.textLabel.text = CLDL(@"Плавное вращение");
        c.imageView.image = [UIImage systemImageNamed:@"arrow.triangle.2.circlepath"];
        UISwitch *sw = [UISwitch new];
        sw.onTintColor = t.accentBright;
        sw.on = _spin;
        [sw addTarget:self action:@selector(spinChanged:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return c;
}
- (void)spinChanged:(UISwitch *)sw { _spin = sw.on; [self syncPreviewArt]; }
- (void)pickColor:(BOOL)first {
    __weak typeof(self) ws = self;
    NSArray<NSArray *> *ps = CLDFrameColorPresets();
    NSMutableArray *names = [NSMutableArray array];
    NSMutableArray *swatches = [NSMutableArray array];
    NSString *curHex = (first ? _c1 : _c2).uppercaseString;
    NSInteger selIdx = -1;
    for (NSUInteger idx = 0; idx < ps.count; idx++) {
        NSArray *p = ps[idx];
        [names addObject:p[0]];
        NSString *h = p[1];
        if (h.length) {
            if ([h.uppercaseString isEqualToString:curHex]) selIdx = (NSInteger)idx;
            unsigned int v = 0;
            [[NSScanner scannerWithString:[h stringByReplacingOccurrencesOfString:@"#" withString:@""]] scanHexInt:&v];
            [swatches addObject:[CLDTheme colorFromHex:v]];
        } else {
            [swatches addObject:CLDTheme.shared.accentBright];
        }
    }
    [CLDSheet showOptionsFrom:self title:(first ? CLDL(@"Основной цвет") : CLDL(@"Второй цвет"))
                      options:names swatches:swatches selected:selIdx onPick:^(NSInteger i) {
        CLDFrameEditorVC *ss = ws;
        if (!ss || i < 0 || i >= (NSInteger)ps.count) return;
        NSString *h = ps[(NSUInteger)i][1];
        if (h.length) {
            if (first) ss->_c1 = h; else ss->_c2 = h;
            [ss refreshPreview];
        } else {
            [CLDSheet showTextFieldFrom:ss title:CLDL(@"Цвет в формате HEX") placeholder:@"#7DD3FC" text:(first ? ss->_c1 : ss->_c2) onDone:^(NSString *tx) {
                CLDFrameEditorVC *s2 = ws;
                if (!s2) return;
                NSString *s = [[tx stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] uppercaseString];
                if (![s hasPrefix:@"#"] && s.length == 6) s = [@"#" stringByAppendingString:s];
                unsigned int v = 0;
                NSScanner *sc = s.length == 7 ? [NSScanner scannerWithString:[s substringFromIndex:1]] : nil;
                if (sc && [sc scanHexInt:&v] && sc.isAtEnd) {
                    if (first) s2->_c1 = s; else s2->_c2 = s;
                    [s2 refreshPreview];
                } else {
                    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
                    [CLDSheet showActionsFrom:s2 title:CLDL(@"Неверный HEX") subtitle:CLDL(@"Введи 6 символов, например #7DD3FC")
                                      actions:@[CLDL(@"Ок")] symbols:@[@"xmark"] destructive:-1 onPick:^(__unused NSInteger k) {}];
                }
            }];
        }
    }];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    __weak typeof(self) ws = self;
    if (ip.section == 1 && (self.editFID || (self.personalMode && self.initialDef.count))) {
        NSString *msg = self.personalMode ? CLDL(@"Своя рамка будет удалена с вашего профиля.") : CLDL(@"Рамка также снимется у всех, кому она выдана.");
        [CLDSheet showConfirmFrom:self title:CLDL(@"Удалить эту рамку?") message:msg
                     confirmTitle:CLDL(@"Удалить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
            if (ws.personalMode) {
                if (ws.onPersonalSaved) ws.onPersonalSaved(nil);
            } else {
                [CLDRegistry.shared deleteCustomFrame:ws.editFID];
                if (ws.onSaved) ws.onSaved(nil);
            }
            [ws.navigationController popViewControllerAnimated:YES];
        }];
        return;
    }
    if (ip.row == 0) {
        [CLDSheet showTextFieldFrom:self title:CLDL(@"Название рамки") placeholder:CLDL(@"до 32 символов") text:_title onDone:^(NSString *tx) {
            CLDFrameEditorVC *ss = ws;
            NSString *t = [tx stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (t.length && ss) { ss->_title = t; [ss refreshPreview]; }
        }];
    } else if (ip.row == 1) {
        NSArray *keys = @[@"cat", @"bunny", @"devil", @"crown", @"angel", @"butterfly", @"sakura", @"hearts", @"frost", @"fire", @"cyber", @"aurora", @"dragon", @"rays", @"halo", @"ring", @"neon", @"sparks"];
        NSMutableArray *opts = [NSMutableArray array];
        for (NSString *k in keys) [opts addObject:CLDFrameStyleName(k)];
        NSInteger cur = (NSInteger)[keys indexOfObject:_style];
        [CLDSheet showOptionsFrom:self title:CLDL(@"Стиль рамки") options:opts swatches:nil selected:(cur == NSNotFound ? 0 : cur) onPick:^(NSInteger i) {
            CLDFrameEditorVC *ss = ws;
            if (ss && i >= 0 && i < (NSInteger)keys.count) {
                NSString *st = keys[(NSUInteger)i];
                ss->_style = st;
                // Directional frames default to upright (non-spinning), radial ones spin smoothly!
                BOOL upright = ([st isEqualToString:@"cat"] || [st isEqualToString:@"bunny"] || [st isEqualToString:@"devil"] ||
                                [st isEqualToString:@"crown"] || [st isEqualToString:@"angel"] || [st isEqualToString:@"butterfly"]);
                ss->_spin = !upright;
                [ss refreshPreview];
            }
        }];
    } else if (ip.row == 2) {
        [self pickColor:YES];
    } else if (ip.row == 3) {
        [self pickColor:NO];
    }
}
- (void)saveFrame {
    if (_saving) return;
    _saving = YES;
    self.navigationItem.rightBarButtonItem.enabled = NO;
    if (self.personalMode) {
        NSString *cleanTitle = [_title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!cleanTitle.length) cleanTitle = CLDL(@"Своя рамка");
        NSDictionary *def = @{
            @"title": [cleanTitle substringToIndex:MIN(cleanTitle.length, (NSUInteger)32)],
            @"style": _style.length ? _style : @"rays",
            @"c1": _c1.length ? _c1 : @"#7DD3FC",
            @"c2": _c2.length ? _c2 : @"#A78BFA",
            @"spin": @(_spin),
        };
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        if (self.onPersonalSaved) self.onPersonalSaved(def);
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    NSString *fid = nil;
    if (self.editFID) {
        BOOL ok = [CLDRegistry.shared updateCustomFrame:self.editFID title:_title style:_style c1:_c1 c2:_c2 spin:_spin];
        fid = ok ? self.editFID : nil;
    } else {
        fid = [CLDRegistry.shared createCustomFrameTitled:_title style:_style c1:_c1 c2:_c2 spin:_spin];
    }
    [[UINotificationFeedbackGenerator new] notificationOccurred:fid ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
    if (!fid) {
        _saving = NO;
        self.navigationItem.rightBarButtonItem.enabled = YES;
        [CLDSheet showActionsFrom:self title:CLDL(@"Не получилось") subtitle:CLDL(@"Проверь права или токен сервера.")
                          actions:@[CLDL(@"Ок")] symbols:@[@"xmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    if (self.onSaved) self.onSaved(fid);
    [self.navigationController popViewControllerAnimated:YES];
}
@end

UIViewController *CLDMakePersonalFrameEditor(NSDictionary *existing, void (^onSaved)(NSDictionary *def)) {
    CLDFrameEditorVC *ed = [CLDFrameEditorVC new];
    ed.personalMode = YES;
    ed.initialDef = existing;
    ed.onPersonalSaved = onSaved;
    return ed;
}

// Frames Studio list: manage all built-in + custom frames and grant them to users.
@interface CLDFramesStudioVC : UITableViewController
@property (nonatomic, copy) void (^changed)(void);
@end

@implementation CLDFramesStudioVC {
    NSArray<NSDictionary *> *_frames;
    NSDictionary<NSString *, NSNumber *> *_wearerCounts;
}
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.overrideUserInterfaceStyle = t.nothingLight ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    self.tableView.backgroundColor = t.bg;
    self.tableView.separatorColor = t.hairline;
    self.title = CLDL(@"Студия рамок");
    if (CLDRegistry.shared.canCreateCustom) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                               target:self action:@selector(createFrame)];
    }
    [self reloadNotify:NO];
}
- (void)reload { [self reloadNotify:YES]; }
- (void)reloadNotify:(BOOL)notify {
    CLDRegistry *r = CLDRegistry.shared;
    _frames = r.allFrames;
    NSMutableDictionary<NSString *, NSNumber *> *counts = [NSMutableDictionary dictionary];
    for (NSString *u in r.allUIDs) {
        for (NSString *fid in [r grantedFrameIDsForUID:u]) {
            counts[fid] = @([counts[fid] integerValue] + 1);
        }
    }
    _wearerCounts = counts;
    [self.tableView reloadData];
    if (notify && self.changed) self.changed();
}
- (NSInteger)wearerCountFor:(NSString *)fid {
    return fid.length ? [_wearerCounts[fid] integerValue] : 0;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return CLDRegistry.shared.canCreateCustom ? 2 : 1; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (CLDRegistry.shared.canCreateCustom && s == 0) return 1;
    return (NSInteger)_frames.count;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if (CLDRegistry.shared.canCreateCustom && s == 0) return nil;
    return CLDL(@"Доступные рамки");
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDTheme *t = CLDTheme.shared;
    if (CLDRegistry.shared.canCreateCustom && ip.section == 0) {
        UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        c.backgroundColor = t.surface;
        c.textLabel.text = CLDL(@"Создать новую рамку");
        c.textLabel.textColor = t.accentBright;
        c.textLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
        c.imageView.image = [UIImage systemImageNamed:@"plus.circle.fill"];
        c.imageView.tintColor = t.accentBright;
        return c;
    }
    NSDictionary *f = _frames[(NSUInteger)ip.row];
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"frame"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"frame"];
    c.backgroundColor = t.surface;
    c.textLabel.textColor = t.textPrimary;
    c.textLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    c.detailTextLabel.textColor = t.textMuted;
    c.detailTextLabel.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
    c.textLabel.text = f[@"title"] ?: f[@"id"];
    NSInteger cnt = [self wearerCountFor:f[@"id"]];
    c.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@ · %ld %@",
                              CLDFrameStyleName(f[@"style"]), [f[@"spin"] boolValue] ? CLDL(@"вращается") : CLDL(@"статична"),
                              (long)cnt, CLDL(@"чел.")];
    c.imageView.image = CLDCustomFramePreview(f[@"style"], f[@"c1"], f[@"c2"], 44);
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return c;
}
- (void)createFrame {
    CLDFrameEditorVC *ed = [CLDFrameEditorVC new];
    __weak typeof(self) ws = self;
    ed.onSaved = ^(__unused NSString *fid) { [ws reload]; };
    [self.navigationController pushViewController:ed animated:YES];
}
- (void)grantFrame:(NSString *)fid title:(NSString *)title {
    __weak typeof(self) ws = self;
    NSMutableArray *acts = [NSMutableArray array];
    NSMutableArray *syms = [NSMutableArray array];
    NSDictionary *seen = CLDRegistry.shared.lastViewed;
    if (seen[@"uid"]) {
        NSString *who = seen[@"name"] ? [@"@" stringByAppendingString:seen[@"name"]] : seen[@"uid"];
        [acts addObject:[CLDL(@"Последний открытый: ") stringByAppendingString:who]];
        [syms addObject:@"person.crop.circle.badge.plus"];
    }
    [acts addObjectsFromArray:@[CLDL(@"По @юзернейму"), CLDL(@"По UID"), CLDL(@"Себе")]];
    [syms addObjectsFromArray:@[@"at", @"number", @"person.crop.circle"]];
    [CLDSheet showActionsFrom:self title:[CLDL(@"Выдать рамку: ") stringByAppendingString:title ?: fid] subtitle:nil
                      actions:acts symbols:syms destructive:-1 onPick:^(NSInteger i) {
        if (!ws) return;
        NSInteger off = seen[@"uid"] ? 1 : 0;
        void (^apply)(NSString *, NSString *) = ^(NSString *uid, NSString *name) {
            if (!uid.length) return;
            BOOL ok = [CLDRegistry.shared setFrame:fid forUID:uid name:name];
            [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
            [ws reload];
        };
        if (off && i == 0) { apply(seen[@"uid"], seen[@"name"]); }
        else if (i == off) {
            [CLDSheet showTextFieldFrom:ws title:CLDL(@"@юзернейм") placeholder:CLDL(@"например @m3owmeres") text:nil onDone:^(NSString *tx) {
                NSString *u = [CLDRegistry.shared uidForUsername:tx];
                if (u) apply(u, [CLDRegistry.shared nameForUID:u] ?: [CLDRegistry normalizeUsername:tx]);
                else {
                    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
                    [CLDSheet showActionsFrom:ws title:CLDL(@"Не нашёл такого юзернейма") subtitle:CLDL(@"Открой его профиль в TikTok или выдай по UID.")
                                      actions:@[CLDL(@"Ок")] symbols:@[@"xmark"] destructive:-1 onPick:^(__unused NSInteger k) {}];
                }
            }];
        } else if (i == off + 1) {
            [CLDSheet showTextFieldFrom:ws title:CLDL(@"UID аккаунта TikTok") placeholder:@"6912345678901234567" text:nil onDone:^(NSString *tx) {
                NSString *u = [CLDRegistry normalizeUID:tx];
                if (u.length >= 5) apply(u, [CLDRegistry.shared nameForUID:u]);
                else [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
            }];
        } else if (i == off + 2) {
            apply(CLDRegistry.shared.currentUID, CLDRegistry.shared.currentUsername);
        }
    }];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (CLDRegistry.shared.canCreateCustom && ip.section == 0) { [self createFrame]; return; }
    NSDictionary *f = _frames[(NSUInteger)ip.row];
    BOOL builtin = [f[@"builtin"] boolValue];
    __weak typeof(self) ws = self;
    NSMutableArray *acts = [NSMutableArray arrayWithObject:CLDL(@"Выдать человеку")];
    NSMutableArray *syms = [NSMutableArray arrayWithObject:@"person.badge.plus"];
    if (!builtin && CLDRegistry.shared.canCreateCustom) {
        [acts addObjectsFromArray:@[CLDL(@"Редактировать"), CLDL(@"Удалить рамку")]];
        [syms addObjectsFromArray:@[@"pencil", @"trash"]];
    }
    [CLDSheet showActionsFrom:self title:f[@"title"] subtitle:CLDFrameStyleName(f[@"style"])
                      actions:acts symbols:syms destructive:(!builtin && CLDRegistry.shared.canCreateCustom ? 2 : -1) onPick:^(NSInteger i) {
        if (!ws) return;
        if (i == 0) [ws grantFrame:f[@"id"] title:f[@"title"]];
        else if (i == 1 && !builtin) {
            CLDFrameEditorVC *ed = [CLDFrameEditorVC new];
            ed.editFID = f[@"id"];
            ed.onSaved = ^(__unused NSString *fid) { [ws reload]; };
            [ws.navigationController pushViewController:ed animated:YES];
        } else if (i == 2 && !builtin) {
            [CLDSheet showConfirmFrom:ws title:CLDL(@"Удалить эту рамку?")
                              message:CLDL(@"Рамка также снимется у всех, кому она выдана.")
                         confirmTitle:CLDL(@"Удалить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
                [CLDRegistry.shared deleteCustomFrame:f[@"id"]];
                [ws reload];
            }];
        }
    }];
}
@end

typedef NS_ENUM(NSInteger, CLDAdminSort) { CLDAdminSortRecent = 0, CLDAdminSortName, CLDAdminSortBadges };

// «3 дн.» / «5 мин.» — how long ago.
static NSString *CLDAgo(NSDate *d) {
    if (!d) return nil;
    NSTimeInterval s = MAX(0, -d.timeIntervalSinceNow);
    if (s < 3600) return [NSString stringWithFormat:CLDL(@"%ld мин."), (long)MAX(1, s / 60)];
    if (s < 86400) return [NSString stringWithFormat:CLDL(@"%ld ч."), (long)(s / 3600)];
    if (s < 86400 * 60) return [NSString stringWithFormat:CLDL(@"%ld дн."), (long)(s / 86400)];
    return [NSString stringWithFormat:CLDL(@"%ld мес."), (long)(s / (86400 * 30))];
}

// A round picture with the person's first letter, coloured from the uid.
static UIImage *CLDInitialImage(NSString *text, NSString *uid) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 150; });
    NSString *key = [NSString stringWithFormat:@"%@|%@", text, uid];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    NSUInteger h = uid.hash;
    UIColor *c = [UIColor colorWithHue:(h % 360) / 360.0 saturation:0.45 brightness:0.85 alpha:1];
    NSString *letter = text.length ? [[text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:0].length] uppercaseString] : @"?";
    CGFloat side = 40;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        [c setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, side, side)] fill];
        NSDictionary *a = @{ NSFontAttributeName: [UIFont systemFontOfSize:18 weight:UIFontWeightBold], NSForegroundColorAttributeName: UIColor.whiteColor };
        CGSize s = [letter sizeWithAttributes:a];
        [letter drawAtPoint:CGPointMake((side - s.width) / 2, (side - s.height) / 2) withAttributes:a];
    }];
    [cache setObject:img forKey:key];
    return img;
}

#pragma mark - A person's page

void CLDSocialAdminEditCustom(NSString *uid, NSString *cid, NSString *title, NSString *desc, NSData *png, void (^done)(BOOL ok, NSString *msg));
void CLDSocialResetBinding(NSString *uid, void (^done)(BOOL ok, NSString *msg));

@interface CLDAdminUserViewController : UITableViewController
@property (nonatomic, copy) NSString *uid;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) void (^changed)(void);
@end

BOOL CLDSocialRecIsBad(NSDictionary *rec);
void CLDSocialSetRecKind(NSString *uid, BOOL on, NSString *reason, BOOL bad, void (^done)(BOOL ok, NSString *msg));
@implementation CLDAdminUserViewController {
    NSArray<NSString *> *_grantable;   // catalog badges this account may toggle
    NSArray<CLDBadgeDef *> *_customs;
    NSDictionary<NSString *, CLDBadgeDef *> *_heldByID;
    BOOL _busy;
}

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.overrideUserInterfaceStyle = t.nothingLight ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    self.tableView.backgroundColor = t.bg;
    self.tableView.separatorColor = t.hairline;
    self.title = self.name ? [@"@" stringByAppendingString:self.name] : (self.uid ?: @"—");
    [self reload];
}

- (void)reload {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSString *bid in CLDRegistry.shared.catalogIDs) if ([CLDRegistry.shared canGrant:bid]) [ids addObject:bid];
    _grantable = ids;
    NSMutableArray *cs = [NSMutableArray array];
    NSMutableDictionary<NSString *, CLDBadgeDef *> *held = [NSMutableDictionary dictionary];
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:self.uid]) {
        if (d.bid) held[d.bid] = d;
        if (d.custom) [cs addObject:d];
    }
    _heldByID = held;
    _customs = cs;
    [self.tableView reloadData];
}

- (void)notify {
    if (self.changed) self.changed();
    [self reload];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 5; }

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[CLDL(@"Аккаунт"), CLDL(@"Бейджи"), CLDL(@"Кастомные бейджи"), CLDL(@"Рамка аватара"), CLDL(@"Действия")][(NSUInteger)s];
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == 1) return CLDRegistry.shared.canCreateCustom ? CLDL(@"Градиент ника приходит вместе с бейджем. Изменения сразу публикуются, если задан токен сервера.")
                                                          : CLDL(@"Developer не выдаёт Owner, Developer и кастомные бейджи.");
    return nil;
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    BOOL owner = CLDRegistry.shared.canCreateCustom;
    switch (s) {
        case 0: return 3;
        case 1: return (NSInteger)_grantable.count;
        case 2: return owner ? (NSInteger)_customs.count + 1 : (NSInteger)_customs.count;
        case 3: return owner ? 3 : 1;
        default: return owner ? 5 : 2;
    }
}

- (UITableViewCell *)cell:(UITableView *)tv style:(UITableViewCellStyle)style {
    NSString *rid = [NSString stringWithFormat:@"c%ld", (long)style];
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:rid] ?: [[UITableViewCell alloc] initWithStyle:style reuseIdentifier:rid];
    CLDTheme *t = CLDTheme.shared;
    c.backgroundColor = t.surface;
    c.textLabel.textColor = t.textPrimary;
    c.textLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    c.detailTextLabel.textColor = t.textMuted;
    c.detailTextLabel.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
    c.detailTextLabel.numberOfLines = 2;
    c.textLabel.numberOfLines = 1;
    c.imageView.image = nil;
    c.imageView.tintColor = t.accentBright;
    c.accessoryView = nil;
    c.accessoryType = UITableViewCellAccessoryNone;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    c.detailTextLabel.text = nil;
    return c;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDTheme *t = CLDTheme.shared;
    if (ip.section == 0) {
        UITableViewCell *c = [self cell:tv style:UITableViewCellStyleValue1];
        NSString *nick = [CLDRegistry.shared nickForUID:self.uid];
        NSArray *titles = @[@"@", CLDL(@"Ник"), @"UID"];
        NSArray *vals = @[self.name ?: [CLDRegistry.shared nameForUID:self.uid] ?: @"—", nick ?: @"—", self.uid ?: @"—"];
        c.textLabel.text = titles[(NSUInteger)ip.row];
        c.detailTextLabel.text = vals[(NSUInteger)ip.row];
        c.detailTextLabel.numberOfLines = 1;
        c.imageView.image = [UIImage systemImageNamed:@[@"at", @"textformat", @"number"][(NSUInteger)ip.row]];
        return c;
    }
    if (ip.section == 1) {
        UITableViewCell *c = [self cell:tv style:UITableViewCellStyleSubtitle];
        NSString *bid = _grantable[(NSUInteger)ip.row];
        CLDBadgeDef *d = [CLDRegistry.shared badgeForID:bid];
        CLDBadgeDef *held = _heldByID[bid];
        c.textLabel.text = d.title ?: bid;
        if (held.grantedBy) c.detailTextLabel.text = [NSString stringWithFormat:CLDL(@"выдал @%@ %@"), held.grantedBy, held.grantedAt ? [CLDAgo(held.grantedAt) stringByAppendingString:CLDL(@" назад")] : @""];
        else c.detailTextLabel.text = d.desc;
        UIImage *g = CLDBadgeSymbol(d, 20);
        c.imageView.image = g;
        c.imageView.tintColor = [CLDTheme colorFromHex:d.c1];
        UISwitch *sw = [UISwitch new];
        sw.onTintColor = t.accentBright;
        sw.on = held != nil;
        sw.tag = ip.row;
        [sw addTarget:self action:@selector(badgeSwitched:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    if (ip.section == 2) {
        UITableViewCell *c = [self cell:tv style:UITableViewCellStyleSubtitle];
        if (ip.row < (NSInteger)_customs.count) {
            CLDBadgeDef *d = _customs[(NSUInteger)ip.row];
            c.textLabel.text = d.title;
            c.detailTextLabel.text = d.desc.length ? d.desc : CLDL(@"без описания");
            c.imageView.image = [UIImage systemImageNamed:d.imageURL ? @"photo.fill" : @"seal.fill"];
            c.accessoryType = CLDRegistry.shared.canCreateCustom ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
        } else {
            c.textLabel.text = CLDL(@"Создать кастомный бейдж");
            c.textLabel.textColor = t.accentBright;
            c.imageView.image = [UIImage systemImageNamed:@"plus.circle.fill"];
        }
        return c;
    }
    if (ip.section == 3) {
        UITableViewCell *c = [self cell:tv style:UITableViewCellStyleSubtitle];
        if (ip.row == 0) {
            NSArray<NSString *> *granted = [CLDRegistry.shared grantedFrameIDsForUID:self.uid];
            NSDictionary *info = [CLDRegistry.shared frameInfoForUID:self.uid];
            if (granted.count || info) {
                NSDictionary *visInfo = info ?: (granted.count ? [CLDRegistry.shared frameDefForID:granted.firstObject] : nil);
                NSString *rawTitle = visInfo[@"title"];
                NSString *rawFID = visInfo[@"frame"];
                NSString *mainTitle = (rawTitle.length && ![rawTitle isEqualToString:@"_own"]) ? rawTitle
                    : (rawFID.length && ![rawFID isEqualToString:@"_own"] ? rawFID : CLDL(@"Своя рамка"));
                c.textLabel.text = granted.count > 1
                    ? [NSString stringWithFormat:@"%@ (+%lu)", mainTitle, (unsigned long)(granted.count - 1)]
                    : mainTitle;
                NSMutableArray *names = [NSMutableArray array];
                for (NSString *fid in granted) {
                    NSDictionary *d = [CLDRegistry.shared frameDefForID:fid];
                    if (d[@"title"]) [names addObject:d[@"title"]];
                }
                c.detailTextLabel.text = names.count
                    ? [NSString stringWithFormat:CLDL(@"Выдано (%lu): %@"), (unsigned long)names.count, [names componentsJoinedByString:@", "]]
                    : CLDFrameStyleName(visInfo[@"style"]);
                c.imageView.image = CLDCustomFramePreview(visInfo[@"style"], visInfo[@"c1"], visInfo[@"c2"], 36);
            } else {
                c.textLabel.text = CLDL(@"Нет рамок");
                c.detailTextLabel.text = CLDRegistry.shared.canCreateCustom ? CLDL(@"Нажми, чтобы выдать одну или несколько рамок") : nil;
                c.imageView.image = [UIImage systemImageNamed:@"circle.dashed"];
            }
            c.accessoryType = CLDRegistry.shared.canCreateCustom ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
        } else if (ip.row == 1) {
            c.textLabel.text = CLDL(@"Создать новую рамку и выдать");
            c.textLabel.textColor = t.accentBright;
            c.imageView.image = [UIImage systemImageNamed:@"wand.and.stars"];
        } else {
            c.textLabel.text = CLDL(@"Доступ к своей рамке");
            c.detailTextLabel.text = CLDL(@"сможет сам настроить рамку в «Профиль»");
            c.imageView.image = [UIImage systemImageNamed:@"paintbrush.pointed.fill"];
            UISwitch *sw = [UISwitch new];
            sw.onTintColor = t.accentBright;
            sw.on = [CLDRegistry.shared canCreateOwnFrameForUID:self.uid];
            [sw addTarget:self action:@selector(customFrameAccessSwitched:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = sw;
            c.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        return c;
    }
    UITableViewCell *c = [self cell:tv style:UITableViewCellStyleDefault];
    if (ip.row == 4) {
        BOOL bad = CLDSocialRecIsBad(CLDSocialRec(self.uid));
        c.textLabel.text = bad ? CLDL(@"Снять «Не рекомендовано»") : CLDL(@"Не рекомендовать");
        c.imageView.image = [UIImage systemImageNamed:bad ? @"minus.circle.fill" : @"minus.circle"];
        c.imageView.tintColor = UIColor.systemRedColor;
        return c;
    }
    BOOL rec = CLDSocialRec(self.uid) != nil && !CLDSocialRecIsBad(CLDSocialRec(self.uid));
    NSArray *titles = @[rec ? CLDL(@"Убрать рекомендацию") : CLDL(@"Рекомендовать"), CLDL(@"Скопировать UID"), CLDL(@"Сбросить привязку устройства"), CLDL(@"Удалить всё")];
    NSArray *syms = @[rec ? @"checkmark.seal.fill" : @"checkmark.seal", @"doc.on.doc", @"iphone.slash", @"trash"];
    c.textLabel.text = titles[(NSUInteger)ip.row];
    c.imageView.image = [UIImage systemImageNamed:syms[(NSUInteger)ip.row]] ?: [UIImage systemImageNamed:@"iphone"];
    if (ip.row == 3) { c.textLabel.textColor = UIColor.systemRedColor; c.imageView.tintColor = UIColor.systemRedColor; }
    return c;
}

- (void)report:(BOOL)ok msg:(NSString *)msg {
    [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
    [CLDSheet showActionsFrom:self title:(ok ? CLDL(@"Готово") : CLDL(@"Не получилось")) subtitle:ok ? nil : msg actions:@[CLDL(@"Ок")]
                      symbols:@[ok ? @"checkmark" : @"xmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
    [self notify];
}

- (void)customFrameAccessSwitched:(UISwitch *)sw {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (![CLDRegistry.shared setCanCreateOwnFrame:sw.on forUID:self.uid name:self.name]) {
        sw.on = !sw.on;
        return;
    }
    [self notify];
}

- (void)badgeSwitched:(UISwitch *)sw {
    if (sw.tag < 0 || sw.tag >= (NSInteger)_grantable.count) return;
    NSString *bid = _grantable[(NSUInteger)sw.tag];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    // 0.84 (owner): «Фишка-дел» is granted like the recommendation — with the feature's name; the
    // description becomes «Выдаётся за идею фишки «…», которая была реализована в MeowTok.»
    if ([bid isEqualToString:@"idea"] && sw.on) {
        sw.on = NO;
        __weak typeof(self) ws = self;
        [CLDSheet showTextFieldFrom:self title:CLDL(@"Название фишки") placeholder:CLDL(@"например: Папки чатов") text:nil onDone:^(NSString *text) {
            NSString *t = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!t.length || !ws) return;
            [CLDRegistry.shared setBadge:@"idea" granted:YES forUID:ws.uid name:ws.name nick:nil note:t];
            [ws notify];
        }];
        return;
    }
    if (![CLDRegistry.shared setBadge:bid granted:sw.on forUID:self.uid name:self.name nick:nil]) {
        sw.on = !sw.on;
        return;
    }
    [self notify];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    __weak typeof(self) ws = self;
    if (ip.section == 0) {
        NSString *val = ip.row == 2 ? self.uid : [tv cellForRowAtIndexPath:ip].detailTextLabel.text;
        if (val.length && ![val isEqualToString:@"—"]) {
            UIPasteboard.generalPasteboard.string = val;
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        }
        return;
    }
    if (ip.section == 2) {
        if (!CLDRegistry.shared.canCreateCustom) return;
        if (ip.row < (NSInteger)_customs.count) {
            CLDBadgeDef *d = _customs[(NSUInteger)ip.row];
            // 0.84 (owner: «через админ-панель полностью менять кастом бейдж людям: картинку / описание / название»).
            [CLDSheet showActionsFrom:self title:d.title subtitle:d.desc
                              actions:@[CLDL(@"Название"), CLDL(@"Описание"), CLDL(@"Картинка бейджа"), CLDL(@"Забрать бейдж")]
                              symbols:@[@"textformat", @"text.alignleft", @"photo", @"trash"] destructive:3 onPick:^(NSInteger i) {
                if (i == 0 || i == 1) [ws editCustom:d field:i];
                else if (i == 2) [ws pickPictureFor:d.bid];
                else if (i == 3) {
                    [CLDSheet showConfirmFrom:ws title:CLDL(@"Забрать кастомный бейдж?") message:d.title
                                 confirmTitle:CLDL(@"Забрать") cancelTitle:CLDL(@"Отмена") onConfirm:^{
                        [CLDRegistry.shared setBadge:d.bid granted:NO forUID:ws.uid name:ws.name nick:nil];
                        [ws notify];
                    }];
                }
            }];
        } else [self createCustom];
        return;
    }
    if (ip.section == 3) {
        if (!CLDRegistry.shared.canCreateCustom) return;
        if (ip.row == 0) {
            NSArray<NSDictionary *> *frames = CLDRegistry.shared.allFrames;
            NSSet<NSString *> *granted = [NSSet setWithArray:[CLDRegistry.shared grantedFrameIDsForUID:self.uid]];
            NSMutableArray<NSString *> *items = [NSMutableArray array];
            NSMutableArray<UIView *> *leads = [NSMutableArray array];
            NSMutableArray<NSNumber *> *states = [NSMutableArray array];
            for (NSDictionary *f in frames) {
                NSString *fid = f[@"id"];
                [items addObject:[NSString stringWithFormat:@"%@ (%@)", f[@"title"] ?: fid, CLDFrameStyleName(f[@"style"])]];
                [states addObject:@([granted containsObject:fid])];
                UIImageView *iv = [[UIImageView alloc] initWithImage:CLDCustomFramePreview(f[@"style"], f[@"c1"], f[@"c2"], 30)];
                iv.contentMode = UIViewContentModeScaleAspectFit;
                iv.translatesAutoresizingMaskIntoConstraints = NO;
                [iv.widthAnchor constraintEqualToConstant:30].active = YES;
                [iv.heightAnchor constraintEqualToConstant:30].active = YES;
                [leads addObject:iv];
            }
            [CLDSheet showSwitchListFrom:self title:CLDL(@"Выдать рамки")
                                subtitle:CLDL(@"можно выбрать несколько — пользователь сможет переключать их в «Профиль»")
                                   items:items leads:leads states:states emptyText:CLDL(@"Нет доступных рамок")
                                onToggle:^(NSInteger i, BOOL on) {
                if (!ws || i < 0 || i >= (NSInteger)frames.count) return;
                NSString *fid = frames[(NSUInteger)i][@"id"];
                if (!on && [fid isEqualToString:@"rays"] && [[CLDRegistry.shared badgesForUID:ws.uid] containsObject:@"supporter"]) {
                    [CLDSheet showActionsFrom:ws title:CLDL(@"Ангельское свечение")
                                     subtitle:CLDL(@"Эта рамка выдаётся автоматически вместе со значком Supporter. Сначала сними значок Supporter, чтобы убрать её.")
                                      actions:@[CLDL(@"Понятно")] symbols:@[@"info.circle"] destructive:-1 onPick:^(__unused NSInteger k) {}];
                    [ws notify];
                    return;
                }
                [CLDRegistry.shared setFrame:fid granted:on forUID:ws.uid name:ws.name];
                [ws notify];
            }];
        } else if (ip.row == 1) {
            CLDFrameEditorVC *ed = [CLDFrameEditorVC new];
            ed.onSaved = ^(NSString *fid) {
                if (fid.length && ws) {
                    [CLDRegistry.shared setFrame:fid granted:YES forUID:ws.uid name:ws.name];
                    [ws notify];
                }
            };
            [self.navigationController pushViewController:ed animated:YES];
        }
        return;
    }
    if (ip.section == 4) {
        if (ip.row == 4) { [self toggleRecBad:YES]; return; }
        if (ip.row == 0) [self toggleRec];
        else if (ip.row == 1) { UIPasteboard.generalPasteboard.string = self.uid; [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess]; }
        else if (ip.row == 2) {
            // 0.84 (owner: «uid owned by another device»): the next device that writes for this account owns it.
            [CLDSheet showConfirmFrom:self title:CLDL(@"Сбросить привязку устройства?") message:CLDL(@"Человек сможет снова менять свой цвет ника, рамку и кастомный бейдж с любого устройства — первое, с которого он это сделает, станет новым.") confirmTitle:CLDL(@"Сбросить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
                CLDAdminUserViewController *s = ws;
                if (!s || s->_busy) return;
                s->_busy = YES;
                CLDSocialResetBinding(s.uid, ^(BOOL ok, NSString *msg) {
                    CLDAdminUserViewController *s2 = ws;
                    if (s2) s2->_busy = NO;
                    [s2 report:ok msg:msg];
                });
            }];
        }
        else {
            [CLDSheet showConfirmFrom:self title:CLDL(@"Удалить все бейджи этого человека?") message:nil confirmTitle:CLDL(@"Удалить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
                [CLDRegistry.shared removeUID:ws.uid];
                if (ws.changed) ws.changed();
                [ws.navigationController popViewControllerAnimated:YES];
            }];
        }
    }
}

- (void)toggleRec { [self toggleRecBad:NO]; }
- (void)toggleRecBad:(BOOL)bad {
    if (_busy) return;
    if (!CLDRegistry.shared.hasPublishToken) {
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
        [CLDSheet showActionsFrom:self title:CLDL(@"Нет токена сервера") subtitle:CLDL(@"Задай токен записи сервера в разделе «Сервер».")
                          actions:@[CLDL(@"Ок")] symbols:@[@"xmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    __weak typeof(self) ws = self;
    void (^done)(BOOL, NSString *) = ^(BOOL ok, NSString *msg) {
        CLDAdminUserViewController *s = ws;
        if (s) s->_busy = NO;
        [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
        if (!ok) [CLDSheet showActionsFrom:s title:CLDL(@"Не получилось") subtitle:msg actions:@[CLDL(@"Ок")] symbols:@[@"xmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        [s notify];
    };
    NSDictionary *cur = CLDSocialRec(self.uid);
    if (cur && CLDSocialRecIsBad(cur) == bad) { _busy = YES; CLDSocialSetRec(self.uid, NO, nil, done); return; }   // the same mark: taken off
    [CLDSheet showTextFieldFrom:self title:bad ? CLDL(@"Причина «не рекомендовано»") : CLDL(@"Причина рекомендации")
                    placeholder:bad ? CLDL(@"например: спамит, обманывает") : CLDL(@"например: делает классные видео") text:nil onDone:^(NSString *reason) {
        CLDAdminUserViewController *s = ws;
        if (!s || s->_busy) return;
        s->_busy = YES;
        CLDSocialSetRecKind(s.uid, YES, reason, bad, done);
    }];
}

- (void)editCustom:(CLDBadgeDef *)d field:(NSInteger)field {
    if (_busy) return;
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:field == 0 ? CLDL(@"Название бейджа") : CLDL(@"Описание")
                    placeholder:field == 0 ? CLDL(@"до 32 символов") : CLDL(@"за что выдан") text:field == 0 ? d.title : d.desc onDone:^(NSString *text) {
        CLDAdminUserViewController *s = ws;
        NSString *t = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!s || s->_busy || (field == 0 && !t.length)) return;
        s->_busy = YES;
        NSString *title = field == 0 ? t : d.title, *desc = field == 1 ? t : (d.desc ?: @"");
        // Validate & persist to me.json on the server first so badges.json and me.json never desync on 400 rejection.
        CLDSocialAdminEditCustom(s.uid, d.bid, title, desc, nil, ^(BOOL ok, NSString *msg) {
            CLDAdminUserViewController *s2 = ws;
            if (!s2) return;
            s2->_busy = NO;
            if (ok) [CLDRegistry.shared setCustomBadge:d.bid title:title desc:desc forUID:s2.uid];
            [s2 report:ok msg:msg];
        });
    }];
}

- (void)createCustom {
    __weak typeof(self) ws = self;
    // 0.84 (owner: «при выдаче кастом бейджа выдать его пустым, чтобы его сами настроили»).
    [CLDSheet showActionsFrom:self title:CLDL(@"Кастомный бейдж") subtitle:nil
                      actions:@[CLDL(@"Пустой — человек настроит сам"), CLDL(@"Настроить сейчас")]
                      symbols:@[@"wand.and.stars", @"pencil"] destructive:-1 onPick:^(NSInteger i) {
        if (!ws) return;
        if (i == 0) {
            NSString *cid = [CLDRegistry.shared createCustomBadgeTitled:CLDL(@"Свой бейдж") desc:@"" forUID:ws.uid name:ws.name nick:nil];
            [ws report:cid != nil msg:CLDL(@"Не удалось выдать бейдж")];
            return;
        }
        [ws createCustomFilled];
    }];
}

- (void)createCustomFilled {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Название бейджа") placeholder:CLDL(@"до 32 символов") text:nil onDone:^(NSString *title) {
        NSString *tt = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!tt.length || !ws) return;
        [CLDSheet showTextFieldFrom:ws title:CLDL(@"Описание") placeholder:CLDL(@"за что выдан") text:nil onDone:^(NSString *desc) {
            NSString *cid = [CLDRegistry.shared createCustomBadgeTitled:tt desc:desc forUID:ws.uid name:ws.name nick:nil];
            [ws notify];
            if (cid) [ws pickPictureFor:cid];
        }];
    }];
}

- (void)pickPictureFor:(NSString *)cid {
    if (_busy) return;
    __weak typeof(self) ws = self;
    CLDPickPhoto(self, ^(UIImage *img) {
        CLDAdminUserViewController *s = ws;
        if (!img || !s || s->_busy) return;
        s->_busy = YES;
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale = 1.0;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(96, 96) format:fmt];
        CGFloat iw = MAX(1, img.size.width), ih = MAX(1, img.size.height);
        CGFloat sc = 96.0 / MIN(iw, ih);
        CGRect dr = CGRectMake((96.0 - iw * sc) / 2.0, (96.0 - ih * sc) / 2.0, iw * sc, ih * sc);
        NSData *png = [r PNGDataWithActions:^(__unused UIGraphicsImageRendererContext *x) { [img drawInRect:dr]; }];
        // Publish badges.json first so the server recognises newly created custom badge IDs before PUT /me/<uid>,
        // and upload the 96x96 PNG once (avoiding duplicate orphaned KV uploads).
        void (^sendSocial)(void) = ^{
            CLDAdminUserViewController *s2 = ws;
            if (!s2) return;
            CLDBadgeDef *d = nil;
            for (CLDBadgeDef *x in [CLDRegistry.shared customDefsForUID:s2.uid]) if ([x.bid isEqualToString:cid]) d = x;
            CLDSocialAdminEditCustom(s2.uid, cid, d.title ?: CLDL(@"Свой бейдж"), d.desc ?: @"", png, ^(BOOL ok2, NSString *msg2) {
                CLDAdminUserViewController *s3 = ws;
                if (!s3) return;
                s3->_busy = NO;
                [s3 report:ok2 msg:msg2];
            });
        };
        if (CLDRegistry.shared.hasPublishToken) {
            [CLDRegistry.shared publishNowWithCompletion:^(__unused BOOL pubOK, __unused NSString *pubStatus) {
                sendSocial();
            }];
        } else {
            [CLDRegistry.shared setImage:img forCustomBadge:cid uid:s.uid done:^(BOOL ok, NSString *msg) {
                CLDAdminUserViewController *s2 = ws;
                if (!s2) return;
                s2->_busy = NO;
                [s2 report:ok msg:msg];
            }];
        }
    });
}

@end

#pragma mark - The list

@interface CLDAdminViewController () <UISearchResultsUpdating>
@end

@implementation CLDAdminViewController {
    UISearchController *_search;
    NSArray<NSString *> *_all;        // every uid with badges
    NSArray<NSString *> *_shown;      // after search / filter / sort
    NSString *_filter;                // badge id, kRecFilter, or nil = everyone
    CLDAdminSort _sort;
    UIScrollView *_chips;
    NSDictionary<NSString *, NSNumber *> *_counts;
    // In-memory snapshot rebuilt once per -reload (eliminates O(N*M) NSUserDefaults reads on filter/sort/scroll).
    NSDictionary<NSString *, NSString *> *_snapNames;
    NSDictionary<NSString *, NSString *> *_snapNicks;
    NSDictionary<NSString *, NSArray<NSString *> *> *_snapBadgeIDs;
    NSDictionary<NSString *, NSArray<CLDBadgeDef *> *> *_snapBadgeDefs;
    NSDictionary<NSString *, NSDictionary *> *_snapFrames;
    NSDictionary<NSString *, NSDictionary *> *_snapRecs;
    NSDictionary<NSString *, NSString *> *_snapHay;
    NSDictionary<NSString *, NSString *> *_snapGranters;
    NSDictionary<NSString *, NSDate *> *_snapLastGrants;
}

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (BOOL)searching { return _search.searchBar.text.length > 0; }

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.overrideUserInterfaceStyle = t.nothingLight ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    self.title = CLDL(@"Админ-панель");
    self.tableView.backgroundColor = t.bg;
    self.tableView.separatorColor = t.hairline;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.allowsMultipleSelectionDuringEditing = YES;
    self.tableView.estimatedRowHeight = 64;
    _search = [[UISearchController alloc] initWithSearchResultsController:nil];
    _search.searchResultsUpdater = self;
    _search.obscuresBackgroundDuringPresentation = NO;
    _search.searchBar.placeholder = CLDL(@"@ник, имя, UID или бейдж");
    _search.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _search.searchBar.autocorrectionType = UITextAutocorrectionTypeNo;
    self.navigationItem.searchController = _search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    _sort = (CLDAdminSort)[CLDSettings.shared integerForKey:@"admin.sort"];
    [self updateBarButtons];
    self.refreshControl = [UIRefreshControl new];
    [self.refreshControl addTarget:self action:@selector(pullRefresh) forControlEvents:UIControlEventValueChanged];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onRemoteChanged) name:@"CLDSocialChanged" object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onRemoteChanged) name:CLDRegistryNamesChangedNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onRemoteChanged) name:CLDSettingsDidChangeNotification object:nil];
    [self reload];
}
- (void)onRemoteChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.view.window) [self reload];
    });
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.editing) [self setEditing:NO animated:NO];
    [self.navigationController setToolbarHidden:YES animated:animated];
}

- (void)pullRefresh {
    [CLDRegistry.shared refreshShared];
    CLDSocialRefresh();
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [ws.refreshControl endRefreshing];
        [ws reload];
    });
}

- (void)updateBarButtons {
    NSArray *sortNames = @[CLDL(@"Сначала новые"), CLDL(@"По имени"), CLDL(@"По числу бейджей")];
    NSMutableArray *acts = [NSMutableArray array];
    __weak typeof(self) ws = self;
    for (NSUInteger i = 0; i < sortNames.count; i++) {
        UIAction *a = [UIAction actionWithTitle:sortNames[i] image:nil identifier:nil handler:^(__unused UIAction *x) {
            CLDAdminViewController *s = ws;
            if (!s) return;
            s->_sort = (CLDAdminSort)i;
            [CLDSettings.shared setObject:@(i) forKey:@"admin.sort"];
            [s updateBarButtons];
            [s reload];
        }];
        a.state = (NSInteger)i == _sort ? UIMenuElementStateOn : UIMenuElementStateOff;
        [acts addObject:a];
    }
    UIBarButtonItem *sort = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.up.arrow.down"] menu:[UIMenu menuWithTitle:CLDL(@"Сортировка") children:acts]];
    UIBarButtonItem *sel = [[UIBarButtonItem alloc] initWithTitle:self.editing ? CLDL(@"Готово") : CLDL(@"Выбрать")
                                                            style:self.editing ? UIBarButtonItemStyleDone : UIBarButtonItemStylePlain
                                                           target:self action:@selector(toggleSelect)];
    self.navigationItem.rightBarButtonItems = @[sel, sort];
}

- (void)toggleSelect {
    BOOL on = !self.editing;
    [self setEditing:on animated:YES];
    [self updateBarButtons];
    if (on) {
        UIBarButtonItem *grant = [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Выдать бейдж") style:UIBarButtonItemStylePlain target:self action:@selector(bulkGrant)];
        UIBarButtonItem *take = [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Забрать бейдж") style:UIBarButtonItemStylePlain target:self action:@selector(bulkTake)];
        UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
        self.toolbarItems = @[grant, flex, take];
    }
    [self.navigationController setToolbarHidden:!on animated:YES];
    [self.tableView reloadData];
}

#pragma mark Data

- (void)reload {
    CLDRegistry *r = CLDRegistry.shared;
    NSMutableArray *all = [r.allUIDs mutableCopy];
    NSMutableSet *seen = [NSMutableSet setWithArray:all];
    for (NSString *u in CLDSocialRecUIDs()) {
        if (![seen containsObject:u]) { [all addObject:u]; [seen addObject:u]; }
    }
    _all = all;
    NSMutableDictionary *counts = [NSMutableDictionary dictionary];
    NSMutableDictionary *names = [NSMutableDictionary dictionaryWithCapacity:all.count];
    NSMutableDictionary *nicks = [NSMutableDictionary dictionaryWithCapacity:all.count];
    NSMutableDictionary *badgeIDs = [NSMutableDictionary dictionaryWithCapacity:all.count];
    NSMutableDictionary *badgeDefs = [NSMutableDictionary dictionaryWithCapacity:all.count];
    NSMutableDictionary *frames = [NSMutableDictionary dictionaryWithCapacity:all.count];
    NSMutableDictionary *recs = [NSMutableDictionary dictionary];
    NSMutableDictionary *hay = [NSMutableDictionary dictionaryWithCapacity:all.count];
    NSMutableDictionary *granters = [NSMutableDictionary dictionaryWithCapacity:all.count];
    NSMutableDictionary *lastGrants = [NSMutableDictionary dictionaryWithCapacity:all.count];
    NSInteger framed = 0, goodRecs = 0;
    for (NSString *u in _all) {
        NSArray<NSString *> *bids = [r badgesForUID:u] ?: @[];
        NSArray<CLDBadgeDef *> *defs = [r badgeDefsForUID:u] ?: @[];
        NSString *nm = [r nameForUID:u];
        NSString *nk = [r nickForUID:u];
        NSDictionary *fi = [r frameInfoForUID:u];
        if (!fi) {
            NSArray<NSString *> *gids = [r grantedFrameIDsForUID:u];
            if (gids.count) fi = [r frameDefForID:gids.firstObject];
            else fi = [r ownFrameForUID:u];
        }
        NSDictionary *rec = CLDSocialRec(u);
        NSString *by = [r granterSummaryForUID:u];
        NSDate *at = [r lastGrantForUID:u];
        badgeIDs[u] = bids;
        badgeDefs[u] = defs;
        if (nm) names[u] = nm;
        if (nk) nicks[u] = nk;
        if (by) granters[u] = by;
        if (at) lastGrants[u] = at;
        if (fi) { frames[u] = fi; framed++; }
        if (rec) {
            recs[u] = rec;
            if (!CLDSocialRecIsBad(rec)) goodRecs++;
        }
        for (NSString *b in bids) counts[b] = @([counts[b] integerValue] + 1);
        NSMutableString *hs = [NSMutableString stringWithFormat:@"%@ %@ %@", u, nm ?: @"", nk ?: @""];
        for (CLDBadgeDef *d in defs) [hs appendFormat:@" %@ %@", d.title ?: @"", d.bid ?: @""];
        if (fi) [hs appendFormat:@" %@ рамка", fi[@"title"] ?: fi[@"frame"] ?: @""];
        if (rec) [hs appendString:CLDSocialRecIsBad(rec) ? CLDL(@" не рекомендовано") : CLDL(@" рекомендуемый")];
        hay[u] = hs.lowercaseString;
    }
    counts[kFrameFilter] = @(framed);
    counts[kRecFilter] = @(goodRecs);
    _counts = counts;
    _snapNames = names;
    _snapNicks = nicks;
    _snapBadgeIDs = badgeIDs;
    _snapBadgeDefs = badgeDefs;
    _snapFrames = frames;
    _snapRecs = recs;
    _snapHay = hay;
    _snapGranters = granters;
    _snapLastGrants = lastGrants;
    [self applyFilter];
}

- (void)applyFilter {
    NSString *q = [[_search.searchBar.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] lowercaseString];
    while ([q hasPrefix:@"@"]) q = [q substringFromIndex:1];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:_all.count];
    for (NSString *u in _all) {
        if (_filter) {
            if ([_filter isEqualToString:kRecFilter]) {
                NSDictionary *rec = _snapRecs[u];
                if (!rec || CLDSocialRecIsBad(rec)) continue;
            } else if ([_filter isEqualToString:kFrameFilter]) {
                if (!_snapFrames[u]) continue;
            } else if (![_snapBadgeIDs[u] containsObject:_filter]) continue;
        }
        if (q.length && [_snapHay[u] rangeOfString:q].location == NSNotFound) continue;
        [out addObject:u];
    }
    NSDictionary *sn = _snapNames;
    NSDictionary *sb = _snapBadgeIDs;
    if (_sort == CLDAdminSortName) {
        [out sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            NSString *na = sn[a] ?: a, *nb = sn[b] ?: b;
            return [na localizedCaseInsensitiveCompare:nb];
        }];
    } else if (_sort == CLDAdminSortBadges) {
        [out sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            NSUInteger ca = [sb[a] count], cb = [sb[b] count];
            return ca == cb ? NSOrderedSame : ca > cb ? NSOrderedAscending : NSOrderedDescending;
        }];
    }
    _shown = out;
    [self.tableView reloadData];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)sc { [self applyFilter]; }

#pragma mark Filter chips

- (UIView *)chipsView {
    CLDTheme *t = CLDTheme.shared;
    CGPoint keep = _chips ? _chips.contentOffset : CGPointZero;
    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 52)];
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:wrap.bounds];
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    sv.showsHorizontalScrollIndicator = NO;
    [wrap addSubview:sv];
    NSMutableArray<NSArray *> *items = [NSMutableArray arrayWithObject:@[@"", [NSString stringWithFormat:CLDL(@"Все %lu"), (unsigned long)_all.count]]];
    for (NSString *bid in CLDRegistry.shared.catalogIDs) {
        NSInteger n = [_counts[bid] integerValue];
        if (!n && ![_filter isEqualToString:bid]) continue;
        [items addObject:@[bid, [NSString stringWithFormat:@"%@ %ld", [CLDRegistry.shared badgeForID:bid].title ?: bid, (long)n]]];
    }
    if ([_counts[kFrameFilter] integerValue] || [_filter isEqualToString:kFrameFilter])
        [items addObject:@[kFrameFilter, [NSString stringWithFormat:CLDL(@"С рамкой %ld"), (long)[_counts[kFrameFilter] integerValue]]]];
    if ([_counts[kRecFilter] integerValue] || [_filter isEqualToString:kRecFilter])
        [items addObject:@[kRecFilter, [NSString stringWithFormat:CLDL(@"Рекомендованные %ld"), (long)[_counts[kRecFilter] integerValue]]]];
    CGFloat x = 16;
    for (NSArray *it in items) {
        BOOL on = ([it[0] length] == 0 && !_filter) || [_filter isEqualToString:it[0]];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:it[1] forState:UIControlStateNormal];
        b.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
        [b setTitleColor:on ? t.accentPillFg : t.textPrimary forState:UIControlStateNormal];
        b.backgroundColor = on ? t.accentPillBg : t.surface2;
        b.contentEdgeInsets = UIEdgeInsetsMake(7, 14, 7, 14);
        b.accessibilityIdentifier = it[0];
        [b sizeToFit];
        b.frame = CGRectMake(x, 10, b.bounds.size.width, 32);
        b.layer.cornerRadius = 16;
        [b addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [sv addSubview:b];
        x += b.bounds.size.width + 8;
    }
    sv.contentSize = CGSizeMake(x + 8, 52);
    keep.x = MIN(keep.x, MAX(0, sv.contentSize.width - wrap.bounds.size.width));
    sv.contentOffset = keep;
    _chips = sv;
    return wrap;
}

- (void)chipTapped:(UIButton *)b {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    NSString *f = b.accessibilityIdentifier;
    _filter = f.length ? f : nil;
    CGPoint off = self.tableView.contentOffset;
    [self applyFilter];
    [self.tableView layoutIfNeeded];
    CGFloat maxY = MAX(-self.tableView.adjustedContentInset.top, self.tableView.contentSize.height - self.tableView.bounds.size.height + self.tableView.adjustedContentInset.bottom);
    off.y = MIN(off.y, maxY);
    [self.tableView setContentOffset:off animated:NO];
}

#pragma mark Table

// 0 quick actions, 1 server, 2 people (only the people while searching / selecting).
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }

- (BOOL)compact { return [self searching] || self.editing; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (s == 0) return [self compact] ? 0 : (NSInteger)[self quickRows].count;
    if (s == 1) return [self compact] ? 0 : 5;
    return MAX(1, (NSInteger)_shown.count);
}

- (NSArray<NSArray *> *)quickRows {
    NSMutableArray *rows = [NSMutableArray array];
    NSDictionary *seen = CLDRegistry.shared.lastViewed;
    if (seen[@"uid"]) {
        NSString *who = seen[@"name"] ? [@"@" stringByAppendingString:seen[@"name"]] : seen[@"uid"];
        [rows addObject:@[@"seen", [CLDL(@"Последний открытый: ") stringByAppendingString:who], @"person.crop.circle.badge.plus"]];
    }
    [rows addObject:@[@"user", CLDL(@"Найти по @юзернейму"), @"at"]];
    [rows addObject:@[@"uid", CLDL(@"Найти или добавить по UID"), @"number"]];
    if (CLDRegistry.shared.canCreateCustom) {
        NSUInteger fc = CLDRegistry.shared.allFrames.count;
        [rows addObject:@[@"frames", [NSString stringWithFormat:CLDL(@"Студия рамок (%lu)"), (unsigned long)fc], @"sparkles"]];
    }
    NSString *me = CLDRegistry.shared.currentUID;
    if (me.length) [rows addObject:@[@"me", CLDL(@"Мой аккаунт"), @"person.crop.circle"]];
    return rows;
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if (s == 0) return [self compact] ? nil : CLDL(@"Быстро");
    if (s == 1) return [self compact] ? nil : CLDL(@"Сервер");
    return nil;
}

- (UIView *)tableView:(UITableView *)tv viewForHeaderInSection:(NSInteger)s {
    return s == 2 ? [self chipsView] : nil;
}

- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)s {
    if (s == 2) return 52;
    return [self compact] ? CGFLOAT_MIN : UITableViewAutomaticDimension;
}

- (CGFloat)tableView:(UITableView *)tv heightForFooterInSection:(NSInteger)s {
    return [self compact] && s < 2 ? CGFLOAT_MIN : UITableViewAutomaticDimension;
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == 2 && _shown.count) return [NSString stringWithFormat:CLDL(@"Показано: %lu из %lu"), (unsigned long)_shown.count, (unsigned long)_all.count];
    return nil;
}

- (UITableViewCell *)plainCell:(UITableView *)tv style:(UITableViewCellStyle)style {
    NSString *rid = [NSString stringWithFormat:@"p%ld", (long)style];
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:rid] ?: [[UITableViewCell alloc] initWithStyle:style reuseIdentifier:rid];
    CLDTheme *t = CLDTheme.shared;
    c.backgroundColor = t.surface;
    c.textLabel.textColor = t.textPrimary;
    c.textLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    c.detailTextLabel.textColor = t.textMuted;
    c.detailTextLabel.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
    c.imageView.image = nil;
    c.imageView.tintColor = t.accentBright;
    c.accessoryView = nil;
    c.accessoryType = UITableViewCellAccessoryNone;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    c.detailTextLabel.text = nil;
    c.textLabel.numberOfLines = 1;
    return c;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDTheme *t = CLDTheme.shared;
    CLDRegistry *r = CLDRegistry.shared;
    if (ip.section == 0) {
        NSArray *row = [self quickRows][(NSUInteger)ip.row];
        UITableViewCell *c = [self plainCell:tv style:UITableViewCellStyleDefault];
        c.textLabel.text = row[1];
        c.imageView.image = [UIImage systemImageNamed:row[2]];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    }
    if (ip.section == 1) {
        UITableViewCell *c = [self plainCell:tv style:UITableViewCellStyleSubtitle];
        NSArray *titles = @[CLDL(@"Сервер значков"), CLDL(@"Токен сервера"), CLDL(@"Опубликовать сейчас"), CLDL(@"Обновить с сервера"), CLDL(@"Экспорт JSON")];
        NSArray *syms = @[@"server.rack", @"key", @"icloud.and.arrow.up", @"arrow.clockwise", @"square.and.arrow.up"];
        NSString *sub = nil;
        if (ip.row == 0) sub = r.serverURL.length ? r.serverURL : CLDL(@"не задан — значки только локально");
        if (ip.row == 1) sub = r.hasPublishToken ? [CLDL(@"автопубликация: ") stringByAppendingString:r.publishStatus ?: CLDL(@"включена")] : CLDL(@"без него изменения видны только тебе");
        if (ip.row == 4) sub = CLDL(@"общий список в буфер обмена");
        c.textLabel.text = titles[(NSUInteger)ip.row];
        c.detailTextLabel.text = sub;
        c.imageView.image = [UIImage systemImageNamed:syms[(NSUInteger)ip.row]];
        return c;
    }
    if (!_shown.count) {
        UITableViewCell *c = [self plainCell:tv style:UITableViewCellStyleDefault];
        c.textLabel.text = [self searching] || _filter ? CLDL(@"Никого не нашлось.") : CLDL(@"Пока никому не выдано.");
        c.textLabel.textColor = t.textMuted;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    NSString *u = _shown[(NSUInteger)ip.row];
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"person"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"person"];
    c.backgroundColor = t.surface;
    c.textLabel.textColor = t.textPrimary;
    c.textLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    c.detailTextLabel.textColor = t.textMuted;
    c.detailTextLabel.font = [t bodyFontOfSize:12.5 weight:UIFontWeightRegular];
    c.detailTextLabel.numberOfLines = 2;
    NSString *name = _snapNames[u], *nick = _snapNicks[u];
    c.textLabel.text = name ? [@"@" stringByAppendingString:name] : u;
    NSMutableArray *parts = [NSMutableArray array];
    if (nick.length && ![nick.lowercaseString isEqualToString:name.lowercaseString]) [parts addObject:nick];
    NSString *by = _snapGranters[u];
    NSDate *at = _snapLastGrants[u];
    if (by) [parts addObject:at ? [NSString stringWithFormat:@"%@ · %@", by, CLDAgo(at)] : by];
        NSDictionary *fi = _snapFrames[u];
        if (fi) {
            NSString *ft = fi[@"title"];
            if (!ft.length || [ft isEqualToString:@"_own"]) {
                NSString *ff = fi[@"frame"];
                ft = (ff.length && ![ff isEqualToString:@"_own"]) ? ff : CLDL(@"Своя рамка");
            }
            [parts addObject:[NSString stringWithFormat:@"✦ %@", ft]];
        }
    NSDictionary *rec = _snapRecs[u];
    if (rec) [parts addObject:CLDSocialRecIsBad(rec) ? CLDL(@"не рекомендовано") : CLDL(@"рекомендуемый")];
    if (!parts.count) [parts addObject:u];
    c.detailTextLabel.text = [parts componentsJoinedByString:@" · "];
    c.imageView.image = CLDInitialImage(name ?: nick ?: u, u);
    NSArray<CLDBadgeDef *> *defs = _snapBadgeDefs[u];
    CLDBadgeView *bv = [c.accessoryView isKindOfClass:CLDBadgeView.class] ? (CLDBadgeView *)c.accessoryView : [CLDBadgeView new];
    [bv applyBadges:defs];
    CGFloat w = defs.count ? [bv widthForHeight:20 maxWidth:110] : 0;
    bv.frame = CGRectMake(0, 0, w, 20);
    bv.userInteractionEnabled = NO;
    c.accessoryView = defs.count ? bv : nil;
    c.accessoryType = defs.count || self.editing ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
    return c;
}

- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip { return ip.section == 2 && _shown.count > 0; }

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section != 2 || !_shown.count || !CLDRegistry.shared.canCreateCustom) return nil;
    NSString *u = _shown[(NSUInteger)ip.row];
    __weak typeof(self) ws = self;
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:CLDL(@"Удалить")
                                                                    handler:^(__unused UIContextualAction *a, __unused UIView *v, void (^done)(BOOL)) {
        done(YES);
        CLDAdminViewController *s = ws;
        if (!s) return;
        NSString *nm = s->_snapNames[u];
        [CLDSheet showConfirmFrom:s title:CLDL(@"Удалить все бейджи этого человека?") message:(nm ? [@"@" stringByAppendingString:nm] : u)
                     confirmTitle:CLDL(@"Удалить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
            [CLDRegistry.shared removeUID:u];
            [ws reload];
        }];
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[del]];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (self.editing) return;   // multi-select: the toolbar acts on the selection
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0) {
        NSString *what = [self quickRows][(NSUInteger)ip.row][0];
        if ([what isEqualToString:@"seen"]) { NSDictionary *s = CLDRegistry.shared.lastViewed; [self openUID:s[@"uid"] name:s[@"name"]]; }
        else if ([what isEqualToString:@"frames"]) {
            CLDFramesStudioVC *st = [CLDFramesStudioVC new];
            __weak typeof(self) ws = self;
            st.changed = ^{ [ws reload]; };
            [self.navigationController pushViewController:st animated:YES];
        }
        else if ([what isEqualToString:@"me"]) [self openUID:CLDRegistry.shared.currentUID name:CLDRegistry.shared.currentUsername];
        else if ([what isEqualToString:@"user"]) [self askUsername];
        else [self askUID];
        return;
    }
    if (ip.section == 1) { [self serverRow:ip.row]; return; }
    if (!_shown.count) return;
    NSString *u = _shown[(NSUInteger)ip.row];
    [self openUID:u name:[CLDRegistry.shared nameForUID:u]];
}

- (void)openUID:(NSString *)uid name:(NSString *)name {
    if (!uid.length) return;
    CLDAdminUserViewController *p = [CLDAdminUserViewController new];
    p.uid = uid;
    p.name = name;
    __weak typeof(self) ws = self;
    p.changed = ^{ [ws reload]; };
    [self.navigationController pushViewController:p animated:YES];
}

// 0.84 (owner: «выдача бейджей по юзернейму; после смены юзера они остаются, и в админ-панели он тоже
// меняется»): the handle leads to the uid (grants stay keyed by uid, so a rename keeps them).
- (void)askUsername {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"@юзернейм") placeholder:CLDL(@"например @m3owmeres") text:nil onDone:^(NSString *text) {
        NSString *uid = [CLDRegistry.shared uidForUsername:text];
        if (uid) { [ws openUID:uid name:[CLDRegistry.shared nameForUID:uid] ?: [CLDRegistry normalizeUsername:text]]; return; }
        [CLDSheet showActionsFrom:ws title:CLDL(@"Не нашёл такого юзернейма") subtitle:CLDL(@"Его знает только тот, у кого стоит MeowTok и кто открывал его недавно, или тот, чей профиль ты открыл в TikTok. Открой его профиль и вернись сюда — он будет в «Последний открытый». Или введи UID.")
                          actions:@[CLDL(@"Ввести UID"), CLDL(@"Ок")] symbols:@[@"number", @"checkmark"] destructive:-1 onPick:^(NSInteger i) {
            if (i == 0) [ws askUID];
        }];
    }];
}

- (void)askUID {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"UID аккаунта TikTok") placeholder:CLDL(@"например 6912345678901234567") text:nil onDone:^(NSString *text) {
        NSString *uid = [CLDRegistry normalizeUID:text];
        if (uid.length >= 5) {
            [ws openUID:uid name:[CLDRegistry.shared nameForUID:uid]];
        } else {
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
        }
    }];
}

- (void)serverRow:(NSInteger)row {
    __weak typeof(self) ws = self;
    CLDRegistry *r = CLDRegistry.shared;
    if (row == 0) {
        [CLDSheet showTextFieldFrom:self title:CLDL(@"Сервер значков") placeholder:@"https://meowtok-badges.egorillarionov69.workers.dev/badges.json" text:r.serverURL onDone:^(NSString *text) {
            [CLDRegistry.shared setServerURL:text];
            [ws reload];
        }];
    } else if (row == 1) {
        [CLDSheet showTextFieldFrom:self title:CLDL(@"Токен записи сервера") placeholder:CLDL(@"токен из WRITE_TOKENS — пусто, чтобы удалить") text:nil onDone:^(NSString *text) {
            [CLDRegistry.shared setPublishToken:text];
            [ws reload];
        }];
    } else if (row == 2) {
        [r publishNowWithCompletion:^(BOOL ok, __unused NSString *status) {
            [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
            [ws reload];
        }];
    } else if (row == 3) {
        [self pullRefresh];
    } else {
        UIPasteboard.generalPasteboard.string = [r exportJSON];
        [CLDSheet showActionsFrom:self title:CLDL(@"Экспорт") subtitle:r.hasPublishToken
            ? CLDL(@"JSON скопирован. Автопубликация включена — вручную ничего делать не нужно.")
            : CLDL(@"JSON скопирован. Загрузи его на сервер значков — у всех обновится при следующем запуске.")
                          actions:@[CLDL(@"Готово")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
    }
}

#pragma mark Bulk

- (NSArray<NSString *> *)selectedUIDs {
    NSMutableArray *out = [NSMutableArray array];
    for (NSIndexPath *ip in self.tableView.indexPathsForSelectedRows)
        if (ip.section == 2 && ip.row < (NSInteger)_shown.count) [out addObject:_shown[(NSUInteger)ip.row]];
    return out;
}

- (void)bulk:(BOOL)grant {
    NSArray<NSString *> *uids = [self selectedUIDs];
    if (!uids.count) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Никто не выбран") subtitle:CLDL(@"Отметь людей в списке, потом выбери бейдж или рамку.") actions:@[CLDL(@"Понятно")]
                          symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    __weak typeof(self) ws = self;
    void (^pickBadge)(void) = ^{
        NSMutableArray<NSString *> *ids = [NSMutableArray array], *names = [NSMutableArray array];
        for (NSString *bid in CLDRegistry.shared.catalogIDs) {
            if (![CLDRegistry.shared canGrant:bid]) continue;
            [ids addObject:bid];
            [names addObject:[CLDRegistry.shared badgeForID:bid].title ?: bid];
        }
        NSString *title = [NSString stringWithFormat:grant ? CLDL(@"Выдать бейдж (%lu чел.)") : CLDL(@"Забрать бейдж (%lu чел.)"), (unsigned long)uids.count];
        [CLDSheet showOptionsFrom:ws title:title options:names swatches:nil selected:-1 onPick:^(NSInteger i) {
            if (i < 0 || i >= (NSInteger)ids.count) return;
            for (NSString *u in uids)
                [CLDRegistry.shared setBadge:ids[(NSUInteger)i] granted:grant forUID:u name:[CLDRegistry.shared nameForUID:u] nick:nil];
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            CLDAdminViewController *s = ws;
            if (!s) return;
            if (s.editing) [s toggleSelect];
            [s reload];
        }];
    };
    if (!CLDRegistry.shared.canCreateCustom) { pickBadge(); return; }
    [CLDSheet showActionsFrom:self title:[NSString stringWithFormat:grant ? CLDL(@"Выдать (%lu чел.)") : CLDL(@"Забрать (%lu чел.)"), (unsigned long)uids.count]
                      subtitle:nil actions:@[CLDL(@"Бейдж"), grant ? CLDL(@"Рамку аватара") : CLDL(@"Снять рамку аватара")]
                      symbols:@[@"star.circle.fill", @"sparkles"] destructive:-1 onPick:^(NSInteger kind) {
        if (!ws) return;
        if (kind == 0) { pickBadge(); return; }
        if (!grant) {
            for (NSString *u in uids) [CLDRegistry.shared setFrame:nil forUID:u name:[CLDRegistry.shared nameForUID:u]];
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            if (ws.editing) [ws toggleSelect];
            [ws reload];
            return;
        }
        NSArray<NSDictionary *> *frames = CLDRegistry.shared.allFrames;
        NSMutableArray *names = [NSMutableArray array];
        for (NSDictionary *f in frames) [names addObject:[NSString stringWithFormat:@"%@ (%@)", f[@"title"] ?: f[@"id"], CLDFrameStyleName(f[@"style"])]];
        [CLDSheet showOptionsFrom:ws title:[NSString stringWithFormat:CLDL(@"Выдать рамку (%lu чел.)"), (unsigned long)uids.count]
                          options:names swatches:nil selected:-1 onPick:^(NSInteger i) {
            if (!ws || i < 0 || i >= (NSInteger)frames.count) return;
            NSString *fid = frames[(NSUInteger)i][@"id"];
            for (NSString *u in uids) [CLDRegistry.shared setFrame:fid forUID:u name:[CLDRegistry.shared nameForUID:u]];
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            if (ws.editing) [ws toggleSelect];
            [ws reload];
        }];
    }];
}
- (void)bulkGrant { [self bulk:YES]; }
- (void)bulkTake { [self bulk:NO]; }

@end
