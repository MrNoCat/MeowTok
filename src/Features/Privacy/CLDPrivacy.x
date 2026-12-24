// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// Privacy (2.1.4, owner's list 22.11):
//  • «Защита данных телефона» (privacy.protect): TikTok does not see the contacts, the location or which apps are
//    installed. Contacts — CNContactStore answers «denied» and never shows the system prompt; location —
//    CLLocationManager reports «denied», never starts updates, has no location; installed apps — canOpenURL: says NO
//    for every scheme but the web / phone / mail / App Store / TikTok's own (sharing to another app by its button
//    may then be missing from TikTok's share panel — that is exactly the list TikTok would otherwise read).
//  • «Пароль на TikTok» (privacy.lock): a password asked at every launch and when TikTok comes back after 30 s or
//    more in the background. Forgotten — the code word set with it resets the lock (or reinstalling the mod).
//    Stored as salted SHA-256 hashes only.
//  • «Чаты под паролем» (privacy.lockedChats, @handles): opening such a chat asks the same password first.
#import <UIKit/UIKit.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonCrypto.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <AVFoundation/AVFoundation.h>
#import <stdatomic.h>
#import <string.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDSafeKV.h"

static BOOL CLDProtectOn(void) { return [CLDSettings.shared boolForKey:@"privacy.protect"]; }

#pragma mark - data protection

%group PrivacyContacts
%hook CNContactStore
+ (NSInteger)authorizationStatusForEntityType:(NSInteger)type {
    if (CLDProtectOn()) return 2;   // CNAuthorizationStatusDenied
    return %orig;
}
- (void)requestAccessForEntityType:(NSInteger)type completionHandler:(void (^)(BOOL, NSError *))done {
    if (CLDProtectOn()) { if (done) done(NO, nil); return; }
    %orig;
}
%end
%end

%group PrivacyLocation
%hook CLLocationManager
+ (int)authorizationStatus { return CLDProtectOn() ? 2 : %orig; }      // kCLAuthorizationStatusDenied
- (int)authorizationStatus { return CLDProtectOn() ? 2 : %orig; }
+ (BOOL)locationServicesEnabled { return CLDProtectOn() ? NO : %orig; }
- (void)startUpdatingLocation { if (!CLDProtectOn()) %orig; }
- (void)requestLocation { if (!CLDProtectOn()) %orig; }
- (void)startMonitoringSignificantLocationChanges { if (!CLDProtectOn()) %orig; }
- (void)requestWhenInUseAuthorization { if (!CLDProtectOn()) %orig; }
- (void)requestAlwaysAuthorization { if (!CLDProtectOn()) %orig; }
- (id)location { return CLDProtectOn() ? nil : %orig; }
%end
%end

static BOOL CLDSchemeAllowed(NSString *scheme) {
    static NSSet *ok;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ok = [NSSet setWithArray:@[@"http", @"https", @"tel", @"telprompt", @"mailto", @"sms", @"facetime", @"itms", @"itms-apps",
                                   @"itms-appss", @"app-settings", @"tiktok", @"snssdk1233", @"snssdk1180", @"musically", @"meowtok"]];
    });
    return [ok containsObject:scheme.lowercaseString];
}

%group PrivacyApps
%hook UIApplication
- (BOOL)canOpenURL:(NSURL *)url {
    if (CLDProtectOn() && url.scheme.length && !CLDSchemeAllowed(url.scheme)) return NO;
    return %orig;
}
%end
%end

#pragma mark - passwords (PBKDF2-HMAC-SHA256 + Keychain-only storage + progressive lockout)

static const uint32_t kCLDPBKDF2Rounds = 200000;
static NSMutableDictionary *gLockStore;
static BOOL gLockLoaded = NO;

static NSArray<NSString *> *CLDLockKeys(void) {
    return @[@"cld.lock.salt", @"cld.lock.pass", @"cld.lock.kind", @"cld.lock.len", @"cld.lock.word", @"cld.lock.fails", @"cld.lock.until"];
}

static NSDictionary *CLDLockKeychainQuery(void) {
    return @{ (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService: @"meowtok.lock",
              (__bridge id)kSecAttrAccount: @"lock" };
}

static BOOL CLDConstTimeEqual(NSString *a, NSString *b) {
    if (!a.length || !b.length) return NO;
    NSData *da = [a dataUsingEncoding:NSUTF8StringEncoding];
    NSData *db = [b dataUsingEncoding:NSUTF8StringEncoding];
    if (!da.length || da.length != db.length) return NO;
    const uint8_t *pa = da.bytes, *pb = db.bytes;
    uint8_t diff = 0;
    for (NSUInteger i = 0; i < da.length; i++) diff |= (pa[i] ^ pb[i]);
    return diff == 0;
}

static NSString *CLDLegacySHA256(NSString *salt, NSString *text) {
    if (!salt.length || !text.length) return nil;
    NSData *d = [[salt stringByAppendingString:text] dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t md[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, md);
    NSMutableString *h = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [h appendFormat:@"%02x", md[i]];
    return h;
}

static NSString *CLDHashPBKDF2(NSString *salt, NSString *text) {
    if (!salt.length || !text.length) return nil;
    NSData *pw = [text dataUsingEncoding:NSUTF8StringEncoding];
    NSData *s = [salt dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t dk[CC_SHA256_DIGEST_LENGTH];
    int rc = CCKeyDerivationPBKDF(kCCPBKDF2, (const char *)pw.bytes, pw.length,
                                  (const uint8_t *)s.bytes, s.length,
                                  kCCPRFHmacAlgSHA256, kCLDPBKDF2Rounds, dk, sizeof dk);
    if (rc != kCCSuccess) return nil;
    NSMutableString *h = [NSMutableString stringWithString:@"pbkdf2$"];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [h appendFormat:@"%02x", dk[i]];
    volatile uint8_t *vp = dk;
    for (size_t i = 0; i < sizeof dk; i++) vp[i] = 0;
    return h;
}

static NSString *CLDNewSalt(void) {
    uint8_t raw[16];
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof raw, raw) != errSecSuccess) {
        arc4random_buf(raw, sizeof raw);
    }
    NSMutableString *hex = [NSMutableString stringWithCapacity:32];
    for (int i = 0; i < 16; i++) [hex appendFormat:@"%02x", raw[i]];
    return hex;
}

static BOOL CLDLockSaveDictToKeychain(NSDictionary *dict) {
    NSDictionary *q = CLDLockKeychainQuery();
    if (!dict || ![dict[@"cld.lock.pass"] length]) {
        OSStatus delSt = SecItemDelete((__bridge CFDictionaryRef)q);
        return delSt == errSecSuccess || delSt == errSecItemNotFound;
    }
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:dict format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    if (!data) return NO;
    NSDictionary *upd = @{
        (__bridge id)kSecValueData: data,
        (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    };
    OSStatus st = SecItemUpdate((__bridge CFDictionaryRef)q, (__bridge CFDictionaryRef)upd);
    if (st == errSecItemNotFound) {
        NSMutableDictionary *add = [q mutableCopy];
        add[(__bridge id)kSecValueData] = data;
        add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
        st = SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    }
    return st == errSecSuccess;
}

static BOOL CLDLockSaveToKeychain(void) {
    return CLDLockSaveDictToKeychain(gLockStore);
}

static void CLDLockPurgeDefaults(void) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    BOOL dirty = NO;
    for (NSString *k in CLDLockKeys()) {
        if ([d objectForKey:k]) { [d removeObjectForKey:k]; dirty = YES; }
    }
    if (dirty) [d synchronize];
}

static void CLDLockEnsureLoaded(void) {
    if (gLockLoaded) return;
    if (!gLockStore) gLockStore = [NSMutableDictionary dictionary];
    NSMutableDictionary *q = [CLDLockKeychainQuery() mutableCopy];
    q[(__bridge id)kSecReturnData] = @YES;
    q[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef out = NULL;
    OSStatus st = SecItemCopyMatching((__bridge CFDictionaryRef)q, &out);
    if (st == errSecSuccess && out) {
        gLockLoaded = YES;
        NSData *data = (__bridge_transfer NSData *)out;
        NSDictionary *m = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:nil];
        if ([m isKindOfClass:NSDictionary.class] && [m[@"cld.lock.pass"] length]) {
            [gLockStore removeAllObjects];
            [gLockStore addEntriesFromDictionary:m];
            CLDLockPurgeDefaults();
            return;
        }
    } else if (st == errSecItemNotFound) {
        gLockLoaded = YES;
    } else {
        // Transient Keychain error (e.g. device locked during prewarm): retry next call instead of latching empty.
        return;
    }
    // One-time transparent migration from legacy plaintext NSUserDefaults into Keychain.
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if ([[d stringForKey:@"cld.lock.pass"] length]) {
        for (NSString *k in CLDLockKeys()) {
            id v = [d objectForKey:k];
            if (v) gLockStore[k] = v;
        }
        if (CLDLockSaveToKeychain()) CLDLockPurgeDefaults();
    }
}

static BOOL CLDVerifyStoredHash(NSString *stored, NSString *input, BOOL *wasLegacy) {
    if (wasLegacy) *wasLegacy = NO;
    NSString *salt = gLockStore[@"cld.lock.salt"];
    if (!stored.length || !salt.length || !input.length) return NO;
    if ([stored hasPrefix:@"pbkdf2$"]) {
        return CLDConstTimeEqual(CLDHashPBKDF2(salt, input), stored);
    }
    BOOL ok = CLDConstTimeEqual(CLDLegacySHA256(salt, input), stored);
    if (ok && wasLegacy) *wasLegacy = YES;
    return ok;
}

static NSTimeInterval CLDLockRemainingCooldown(void) {
    CLDLockEnsureLoaded();
    double until = [gLockStore[@"cld.lock.until"] doubleValue];
    double now = CFAbsoluteTimeGetCurrent();
    return until > now ? (until - now) : 0;
}

static void CLDLockRecordAttempt(BOOL success) {
    CLDLockEnsureLoaded();
    if (success) {
        if (gLockStore[@"cld.lock.fails"] || gLockStore[@"cld.lock.until"]) {
            [gLockStore removeObjectForKey:@"cld.lock.fails"];
            [gLockStore removeObjectForKey:@"cld.lock.until"];
            CLDLockSaveToKeychain();
        }
        return;
    }
    NSInteger fails = [gLockStore[@"cld.lock.fails"] integerValue] + 1;
    gLockStore[@"cld.lock.fails"] = @(fails);
    if (fails >= 5) {
        NSTimeInterval wait = fails >= 10 ? 300.0 : (fails >= 8 ? 60.0 : 15.0);
        gLockStore[@"cld.lock.until"] = @(CFAbsoluteTimeGetCurrent() + wait);
    }
    CLDLockSaveToKeychain();
}

BOOL CLDLockIsSet(void) {
    CLDLockEnsureLoaded();
    return [gLockStore[@"cld.lock.pass"] length] > 0;
}

void CLDLockSet(NSString *password, NSString *codeWord) {
    CLDLockEnsureLoaded();
    if (!password.length) {
        if (!CLDLockSaveDictToKeychain(nil)) {
            CLDLog(@"lock: keychain delete failed — keeping existing lock state");
            return;
        }
        [gLockStore removeAllObjects];
        gLockLoaded = YES;
        CLDLockPurgeDefaults();
        [CLDSettings.shared setBool:NO forKey:@"privacy.lock"];
        return;
    }
    NSString *salt = CLDNewSalt();
    NSString *hash = CLDHashPBKDF2(salt, password);
    if (!hash.length) return;
    NSMutableDictionary *next = [NSMutableDictionary dictionary];
    next[@"cld.lock.salt"] = salt;
    next[@"cld.lock.pass"] = hash;
    // 2.1.6: a digits-only code of 4–8 is asked on the keypad, anything else in a field.
    BOOL digits = password.length >= 4 && password.length <= 8 &&
                  [password rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
    next[@"cld.lock.kind"] = digits ? @"digits" : @"text";
    next[@"cld.lock.len"] = @((NSInteger)password.length);
    NSString *w = [codeWord.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (w.length) {
        NSString *wh = CLDHashPBKDF2(salt, w);
        if (wh.length) next[@"cld.lock.word"] = wh;
    }
    if (!CLDLockSaveDictToKeychain(next)) {
        CLDLog(@"lock: keychain save failed — password change aborted");
        return;
    }
    gLockStore = next;
    gLockLoaded = YES;
    [CLDSettings.shared setBool:YES forKey:@"privacy.lock"];
    CLDLockPurgeDefaults();
}

static BOOL CLDCheckPass(NSString *p) {
    CLDLockEnsureLoaded();
    if (!p.length || CLDLockRemainingCooldown() > 0) return NO;
    BOOL legacy = NO;
    BOOL ok = CLDVerifyStoredHash(gLockStore[@"cld.lock.pass"], p, &legacy);
    if (ok && legacy) {
        // Transparently upgrade legacy SHA-256 hash to PBKDF2-HMAC-SHA256.
        NSString *salt = gLockStore[@"cld.lock.salt"];
        NSString *upgraded = CLDHashPBKDF2(salt, p);
        if (upgraded.length) {
            gLockStore[@"cld.lock.pass"] = upgraded;
            CLDLockSaveToKeychain();
        }
    }
    CLDLockRecordAttempt(ok);
    return ok;
}

static BOOL CLDCheckWord(NSString *w) {
    CLDLockEnsureLoaded();
    if (CLDLockRemainingCooldown() > 0) return NO;
    w = [w.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *stored = gLockStore[@"cld.lock.word"];
    BOOL legacy = NO;
    BOOL ok = w.length && stored.length && CLDVerifyStoredHash(stored, w, &legacy);
    CLDLockRecordAttempt(ok);
    return ok;
}

#pragma mark - nothing plays while locked

// While the lock is up (or about to be, at launch / after 30 s away), TikTok's videos do not start and what played is
// paused; they go on once the password is right.
static _Atomic BOOL gMediaHeld = NO;
static NSHashTable *gHeldEngines;
static void CLDLockHoldMedia(void) {
    @synchronized(CLDSettings.class) {
        if (atomic_load_explicit(&gMediaHeld, memory_order_acquire)) return;
        atomic_store_explicit(&gMediaHeld, YES, memory_order_release);
    }
    extern id CLDPlayingEngine(void);
    id e = CLDPlayingEngine();
    if (e && [e respondsToSelector:@selector(pause)]) {
        @synchronized(CLDSettings.class) {
            if (!gHeldEngines) gHeldEngines = [NSHashTable weakObjectsHashTable];
            [gHeldEngines addObject:e];
        }
        ((void (*)(id, SEL))objc_msgSend)(e, @selector(pause));
    }
}
static void CLDLockReleaseMedia(void) {
    NSArray *engines = nil;
    @synchronized(CLDSettings.class) {
        if (!atomic_load_explicit(&gMediaHeld, memory_order_acquire)) return;
        atomic_store_explicit(&gMediaHeld, NO, memory_order_release);
        engines = gHeldEngines.allObjects;
        [gHeldEngines removeAllObjects];
    }
    for (id e in engines) if ([e respondsToSelector:@selector(play)]) ((void (*)(id, SEL))objc_msgSend)(e, @selector(play));
}

%group LockEngine
%hook TTVideoEngine
- (void)play {
    BOOL held = NO;
    @synchronized(CLDSettings.class) {
        held = atomic_load_explicit(&gMediaHeld, memory_order_acquire);
        if (held) {
            if (!gHeldEngines) gHeldEngines = [NSHashTable weakObjectsHashTable];
            [gHeldEngines addObject:self];
        }
    }
    if (held) return;
    %orig;
}
%end
%end
%group LockAV
%hook AVPlayer
- (void)play {
    if (atomic_load_explicit(&gMediaHeld, memory_order_acquire)) return;
    %orig;
}
%end
%end

#pragma mark - the lock screen

// 2.1.6 (owner: «для создания пароля ты там реально как будто пароль вводишь», «если у тебя стоит пароль, пока ты его
// введёшь, не должны появляться ни звук, ни реки, ничего»). The lock is a passcode screen of its own: a digit code is
// typed on a round keypad with a row of dots (as on the iPhone's own lock), a letters password in a field of dots. The
// screen is opaque — nothing of TikTok shows under it — and while it is up no video of TikTok plays (CLDLockHoldsMedia).
// Creating a code uses the same screen: «Придумайте код», then «Повторите код».
typedef NS_ENUM(NSInteger, CLDLockMode) { CLDLockUnlock = 0, CLDLockCreate, CLDLockRepeat, CLDLockWord };
static BOOL CLDStoredIsDigits(void) { CLDLockEnsureLoaded(); return [gLockStore[@"cld.lock.kind"] isEqualToString:@"digits"]; }
static NSUInteger CLDStoredLen(void) { CLDLockEnsureLoaded(); NSInteger n = [gLockStore[@"cld.lock.len"] integerValue]; return n >= 4 && n <= 8 ? (NSUInteger)n : 6; }

@interface CLDLockWindow : UIWindow <UITextFieldDelegate>
@property (nonatomic, strong) UITextField *field;
@property (nonatomic, strong) UILabel *title, *hint;
@property (nonatomic, strong) UIButton *forgot, *cancel, *switchKind;
@property (nonatomic, strong) UIStackView *dots, *pad;
@property (nonatomic, strong) NSLayoutConstraint *kindUnderPad, *kindUnderField;
@property (nonatomic, strong) NSLayoutConstraint *iconTopConstraint, *dotsTopConstraint, *padTopConstraint;
@property (nonatomic, strong) NSArray<UIView *> *keyViews;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *keySizeConstraints;
@property (nonatomic, strong) CAGradientLayer *glowLayer;
@property (nonatomic) CGFloat lastLayoutHeight;
@property (nonatomic, strong) NSMutableString *typed;
@property (nonatomic) CLDLockMode mode;
@property (nonatomic) BOOL digits;
@property (nonatomic) BOOL closing;
@property (nonatomic) NSUInteger modeToken;
@property (nonatomic) NSUInteger length;
@property (nonatomic, copy) NSString *first;   // create: the code typed the first time
@property (nonatomic, copy) void (^unlocked)(void);
@property (nonatomic, copy) void (^cancelled)(void);
@property (nonatomic, copy) void (^created)(NSString *code);
@property (nonatomic) BOOL cancellable;
@end

static CLDLockWindow *gLock;

@implementation CLDLockWindow
- (UIButton *)keyFor:(NSString *)digit letters:(NSString *)letters {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    b.layer.cornerRadius = 39;
    UILabel *d = [UILabel new];
    d.tag = 9101;
    d.text = digit;
    d.font = [UIFont systemFontOfSize:34 weight:UIFontWeightRegular];
    d.textColor = UIColor.whiteColor;
    UILabel *l = [UILabel new];
    l.text = letters;
    l.font = [UIFont systemFontOfSize:10 weight:UIFontWeightBold];
    l.textColor = [UIColor colorWithWhite:1 alpha:0.75];
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:letters.length ? @[d, l] : @[d]];
    st.axis = UILayoutConstraintAxisVertical;
    st.alignment = UIStackViewAlignmentCenter;
    st.spacing = -2;
    st.userInteractionEnabled = NO;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [b addSubview:st];
    [NSLayoutConstraint activateConstraints:@[[st.centerXAnchor constraintEqualToAnchor:b.centerXAnchor], [st.centerYAnchor constraintEqualToAnchor:b.centerYAnchor]]];
    b.accessibilityLabel = digit;
    [b addTarget:self action:@selector(keyDown:) forControlEvents:UIControlEventTouchDown];
    [b addTarget:self action:@selector(keyUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [b addTarget:self action:@selector(keyTapped:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)keyDown:(UIButton *)b {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [UIView animateWithDuration:0.06 animations:^{ b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.42]; }];
}
- (void)keyUp:(UIButton *)b {
    [UIView animateWithDuration:0.4 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12]; } completion:nil];
}
- (void)build {
    CLDTheme *t = CLDTheme.shared;
    UIViewController *vc = [UIViewController new];
    self.rootViewController = vc;
    vc.view.backgroundColor = [UIColor colorWithWhite:0.03 alpha:1];   // opaque: nothing of TikTok under it
    CAGradientLayer *glow = [CAGradientLayer layer];
    glow.type = kCAGradientLayerRadial;
    glow.startPoint = CGPointMake(0.5, 0.0);
    glow.endPoint = CGPointMake(1.3, 0.75);
    UIColor *ac = t.accentBright ?: UIColor.systemBlueColor;
    glow.colors = @[ (id)[ac colorWithAlphaComponent:0.28].CGColor, (id)UIColor.clearColor.CGColor ];
    glow.frame = self.bounds.size.width > 0 ? self.bounds : UIScreen.mainScreen.bounds;
    [vc.view.layer addSublayer:glow];
    self.glowLayer = glow;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightSemibold]]];
    icon.tintColor = UIColor.whiteColor;
    self.title = [UILabel new];
    self.title.font = [UIFont systemFontOfSize:20 weight:UIFontWeightSemibold];
    self.title.textColor = UIColor.whiteColor;
    self.title.textAlignment = NSTextAlignmentCenter;
    self.hint = [UILabel new];
    self.hint.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
    self.hint.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    self.hint.textAlignment = NSTextAlignmentCenter;
    self.hint.numberOfLines = 0;
    self.dots = [UIStackView new];
    self.dots.spacing = 22;
    self.dots.alignment = UIStackViewAlignmentCenter;
    self.field = [UITextField new];
    self.field.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    self.field.textColor = UIColor.whiteColor;
    self.field.tintColor = t.accentBright;
    self.field.layer.cornerRadius = 26;
    self.field.layer.cornerCurve = kCACornerCurveContinuous;
    self.field.textAlignment = NSTextAlignmentCenter;
    self.field.font = [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold];
    self.field.returnKeyType = UIReturnKeyGo;
    self.field.autocorrectionType = UITextAutocorrectionTypeNo;
    self.field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.field.delegate = self;
    // The keypad: 1–9 with their letters, then 0; «⌫» to its right.
    NSArray *letters = @[@"", @"ABC", @"DEF", @"GHI", @"JKL", @"MNO", @"PQRS", @"TUV", @"WXYZ"];
    self.pad = [UIStackView new];
    self.pad.axis = UILayoutConstraintAxisVertical;
    self.pad.spacing = 16;
    self.pad.alignment = UIStackViewAlignmentCenter;
    NSMutableArray<UIView *> *allKeys = [NSMutableArray arrayWithCapacity:12];
    NSMutableArray<NSLayoutConstraint *> *keySizes = [NSMutableArray arrayWithCapacity:24];
    for (int r = 0; r < 4; r++) {
        UIStackView *row = [UIStackView new];
        row.spacing = 26;
        for (int c = 0; c < 3; c++) {
            UIView *k = nil;
            if (r < 3) k = [self keyFor:[NSString stringWithFormat:@"%d", r * 3 + c + 1] letters:letters[r * 3 + c]];
            else if (c == 1) k = [self keyFor:@"0" letters:@""];
            else if (c == 2) {
                UIButton *del = [UIButton buttonWithType:UIButtonTypeSystem];
                [del setImage:[UIImage systemImageNamed:@"delete.left" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];
                del.tintColor = UIColor.whiteColor;
                del.accessibilityLabel = CLDL(@"Стереть");
                [del addTarget:self action:@selector(deleteTapped) forControlEvents:UIControlEventTouchUpInside];
                k = del;
            } else k = [UIView new];
            NSLayoutConstraint *wc = [k.widthAnchor constraintEqualToConstant:78];
            NSLayoutConstraint *hc = [k.heightAnchor constraintEqualToConstant:78];
            wc.active = YES;
            hc.active = YES;
            [allKeys addObject:k];
            [keySizes addObject:wc];
            [keySizes addObject:hc];
            [row addArrangedSubview:k];
        }
        [self.pad addArrangedSubview:row];
    }
    self.keyViews = allKeys;
    self.keySizeConstraints = keySizes;
    self.forgot = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.forgot setTitle:CLDL(@"Забыли пароль?") forState:UIControlStateNormal];
    [self.forgot setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.forgot.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    [self.forgot addTarget:self action:@selector(forgotTapped) forControlEvents:UIControlEventTouchUpInside];
    self.cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.cancel setTitle:CLDL(@"Отмена") forState:UIControlStateNormal];
    [self.cancel setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.cancel.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    [self.cancel addTarget:self action:@selector(cancelTapped) forControlEvents:UIControlEventTouchUpInside];
    self.switchKind = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.switchKind setTitleColor:t.accentBright forState:UIControlStateNormal];
    self.switchKind.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [self.switchKind addTarget:self action:@selector(switchKindTapped) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[icon, self.title, self.hint, self.dots, self.field, self.pad, self.forgot, self.cancel, self.switchKind]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [vc.view addSubview:v];
    }
    UILayoutGuide *g = vc.view.safeAreaLayoutGuide;
    self.iconTopConstraint = [icon.topAnchor constraintEqualToAnchor:g.topAnchor constant:36];
    self.dotsTopConstraint = [self.dots.topAnchor constraintEqualToAnchor:self.hint.bottomAnchor constant:24];
    self.padTopConstraint  = [self.pad.topAnchor constraintEqualToAnchor:self.dots.bottomAnchor constant:36];
    [NSLayoutConstraint activateConstraints:@[
        [icon.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        self.iconTopConstraint,
        [self.title.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:12],
        [self.title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:24],
        [self.title.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-24],
        [self.hint.topAnchor constraintEqualToAnchor:self.title.bottomAnchor constant:6],
        [self.hint.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:32],
        [self.hint.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-32],
        self.dotsTopConstraint,
        [self.dots.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [self.dots.heightAnchor constraintEqualToConstant:16],
        [self.field.topAnchor constraintEqualToAnchor:self.hint.bottomAnchor constant:20],
        [self.field.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:40],
        [self.field.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-40],
        [self.field.heightAnchor constraintEqualToConstant:50],
        [self.pad.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        self.padTopConstraint,
        [self.switchKind.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [self.forgot.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:28],
        [self.forgot.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-12],
        [self.cancel.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-28],
        [self.cancel.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-12],
    ]];
    self.kindUnderPad = [self.switchKind.topAnchor constraintEqualToAnchor:self.pad.bottomAnchor constant:14];
    self.kindUnderField = [self.switchKind.topAnchor constraintEqualToAnchor:self.field.bottomAnchor constant:14];
    if (self.mode == CLDLockCreate) { self.digits = YES; self.length = 6; }
    else { self.digits = CLDStoredIsDigits(); self.length = CLDStoredLen(); }
    [self showMode:self.mode];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.width <= 0 || self.bounds.size.height <= 0) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.glowLayer.frame = self.bounds;
    [CATransaction commit];

    UIEdgeInsets sa = self.safeAreaInsets;
    CGFloat availH = self.bounds.size.height - sa.top - sa.bottom;
    if (availH <= 0 || fabs(availH - self.lastLayoutHeight) < 1.0) return;
    self.lastLayoutHeight = availH;

    // Adapt keypad & vertical rhythm smoothly across Pro Max (800+ pt), standard iPhones, SE (548..627 pt), & landscape!
    CGFloat keySz = 76.0, rowGap = 15.0, colGap = 24.0, iconTop = 34.0, dotsTop = 22.0, padTop = 32.0, kindTop = 14.0;
    if (availH < 480.0) {
        keySz = MAX(42.0, floor((availH - 180.0) / 4.3));
        rowGap = 6.0; colGap = 16.0; iconTop = 6.0; dotsTop = 8.0; padTop = 10.0; kindTop = 6.0;
    } else if (availH < 660.0) {
        keySz = MAX(56.0, MIN(68.0, floor((availH - 235.0) / 4.45)));
        rowGap = 10.0; colGap = 20.0; iconTop = 14.0; dotsTop = 14.0; padTop = 18.0; kindTop = 10.0;
    } else if (availH < 730.0) {
        keySz = 72.0;
        rowGap = 13.0; colGap = 22.0; iconTop = 24.0; dotsTop = 18.0; padTop = 24.0; kindTop = 12.0;
    }
    self.pad.spacing = rowGap;
    for (UIView *rv in self.pad.arrangedSubviews) {
        if ([rv isKindOfClass:UIStackView.class]) ((UIStackView *)rv).spacing = colGap;
    }
    for (NSLayoutConstraint *c in self.keySizeConstraints) c.constant = keySz;
    CGFloat digitFontSz = MAX(20.0, round(keySz * 0.43));
    for (UIView *kv in self.keyViews) {
        if ([kv isKindOfClass:UIButton.class]) {
            kv.layer.cornerRadius = keySz * 0.5;
            UILabel *dl = (UILabel *)[kv viewWithTag:9101];
            if ([dl isKindOfClass:UILabel.class]) dl.font = [UIFont systemFontOfSize:digitFontSz weight:UIFontWeightRegular];
        }
    }
    self.iconTopConstraint.constant = iconTop;
    self.dotsTopConstraint.constant = dotsTop;
    self.padTopConstraint.constant = padTop;
    self.kindUnderPad.constant = kindTop;
}
- (void)layoutDots {
    for (UIView *v in self.dots.arrangedSubviews) { [self.dots removeArrangedSubview:v]; [v removeFromSuperview]; }
    for (NSUInteger i = 0; i < self.length; i++) {
        UIView *d = [UIView new];
        d.layer.cornerRadius = 7;
        d.layer.borderWidth = 1.5;
        d.layer.borderColor = UIColor.whiteColor.CGColor;
        [d.widthAnchor constraintEqualToConstant:14].active = YES;
        [d.heightAnchor constraintEqualToConstant:14].active = YES;
        [self.dots addArrangedSubview:d];
    }
}
- (void)fillDots {
    NSUInteger n = self.typed.length;
    for (NSUInteger i = 0; i < self.dots.arrangedSubviews.count; i++) {
        UIView *d = self.dots.arrangedSubviews[i];
        BOOL on = i < n;
        BOOL was = d.backgroundColor != nil && ![d.backgroundColor isEqual:UIColor.clearColor];
        d.backgroundColor = on ? UIColor.whiteColor : UIColor.clearColor;
        if (on && !was) {   // the dot that just filled pops
            d.transform = CGAffineTransformMakeScale(1.35, 1.35);
            [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0.5 options:0 animations:^{ d.transform = CGAffineTransformIdentity; } completion:nil];
        }
    }
}
- (void)showMode:(CLDLockMode)mode {
    self.mode = mode;
    self.typed = [NSMutableString string];
    BOOL word = mode == CLDLockWord;
    BOOL pad = self.digits && !word;
    switch (mode) {
        case CLDLockUnlock: self.title.text = CLDL(@"Введите пароль"); self.hint.text = CLDL(@"TikTok защищён паролем MeowTok"); break;
        case CLDLockCreate: self.title.text = CLDL(@"Придумайте код"); self.hint.text = pad ? [NSString stringWithFormat:CLDL(@"%lu цифр, его спросят при каждом входе в TikTok"), (unsigned long)self.length] : CLDL(@"не меньше 4 символов"); break;
        case CLDLockRepeat: self.title.text = CLDL(@"Повторите код"); self.hint.text = CLDL(@"ещё раз, чтобы не ошибиться"); break;
        case CLDLockWord: self.title.text = CLDL(@"Кодовое слово"); self.hint.text = CLDL(@"Правильное кодовое слово снимет пароль с TikTok"); break;
    }
    self.dots.hidden = !pad;
    self.pad.hidden = !pad;
    self.field.hidden = pad;
    self.field.text = @"";
    self.modeToken++;
    self.field.secureTextEntry = !word;
    self.field.placeholder = word ? CLDL(@"кодовое слово") : CLDL(@"пароль");
    CLDLockEnsureLoaded();
    self.forgot.hidden = mode != CLDLockUnlock || ![gLockStore[@"cld.lock.word"] length];
    self.cancel.hidden = !self.cancellable && mode == CLDLockUnlock;
    self.switchKind.hidden = mode != CLDLockCreate;
    [self.switchKind setTitle:self.digits ? CLDL(@"Пароль из букв и цифр") : CLDL(@"Код из 6 цифр") forState:UIControlStateNormal];
    // «Пароль из букв» sits under the keypad, or under the field (above the keyboard) in the letters mode.
    self.kindUnderPad.active = pad;
    self.kindUnderField.active = !pad;
    if (pad) { [self layoutDots]; [self fillDots]; [self.field resignFirstResponder]; }
    else [self.field becomeFirstResponder];
}
- (void)switchKindTapped {
    self.digits = !self.digits;
    [self showMode:CLDLockCreate];
}
- (void)keyTapped:(UIButton *)b {
    if (self.closing || self.typed.length >= self.length) return;
    [self.typed appendString:b.accessibilityLabel ?: @""];
    [self fillDots];
    if (self.typed.length == self.length) {
        NSString *code = [self.typed copy];
        NSUInteger tok = self.modeToken;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!self.closing && self.modeToken == tok) [self submit:code];
        });
    }
}
- (void)deleteTapped {
    if (self.closing || !self.typed.length) return;
    [self.typed deleteCharactersInRange:NSMakeRange(self.typed.length - 1, 1)];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self fillDots];
}
- (void)submit:(NSString *)code {
    if (self.closing) return;
    if (self.mode == CLDLockUnlock || self.mode == CLDLockWord) {
        NSTimeInterval wait = CLDLockRemainingCooldown();
        if (wait > 0) {
            self.hint.text = [NSString stringWithFormat:CLDL(@"Подожди %.0f с перед следующей попыткой"), ceil(wait)];
            [self shake];
            return;
        }
    }
    switch (self.mode) {
        case CLDLockUnlock:
            if (CLDCheckPass(code)) [self closeUnlocked:YES];
            else {
                NSTimeInterval wait = CLDLockRemainingCooldown();
                if (wait > 0) self.hint.text = [NSString stringWithFormat:CLDL(@"Подожди %.0f с перед следующей попыткой"), ceil(wait)];
                [self shake];
            }
            break;
        case CLDLockCreate:
            if (code.length < 4) { [self shake]; break; }
            self.first = code;
            [self showMode:CLDLockRepeat];
            break;
        case CLDLockRepeat:
            if ([code isEqualToString:self.first]) {
                [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                void (^created)(NSString *) = self.created;
                self.created = nil;
                [self closeUnlocked:YES];
                if (created) created(code);
            } else {
                [self shake];
                self.first = nil;
                NSUInteger tok = self.modeToken;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    if (!self.closing && self.modeToken == tok) [self showMode:CLDLockCreate];
                });
            }
            break;
        case CLDLockWord:
            if (CLDCheckWord(code)) { CLDLockSet(nil, nil); CLDLog(@"lock: reset by the code word"); [self closeUnlocked:YES]; }
            else {
                NSTimeInterval wait = CLDLockRemainingCooldown();
                if (wait > 0) self.hint.text = [NSString stringWithFormat:CLDL(@"Подожди %.0f с перед следующей попыткой"), ceil(wait)];
                [self shake];
            }
            break;
    }
}
- (void)forgotTapped { if (!self.closing) [self showMode:CLDLockWord]; }
- (void)cancelTapped { if (self.closing) return; if (self.mode == CLDLockWord) { [self showMode:CLDLockUnlock]; return; } [self closeUnlocked:NO]; }
- (void)shake {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    a.values = @[@0, @-18, @16, @-10, @6, @0];
    a.duration = 0.42;
    [(self.dots.hidden ? (UIView *)self.field : self.dots).layer addAnimation:a forKey:@"shake"];
    self.field.text = @"";
    self.typed = [NSMutableString string];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self fillDots]; });
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [self submit:tf.text ?: @""];
    return NO;
}
- (void)closeUnlocked:(BOOL)ok {
    if (self.closing) return;
    self.closing = YES;
    self.modeToken++;
    self.userInteractionEnabled = NO;
    [self.field resignFirstResponder];
    void (^done)(void) = ok ? self.unlocked : self.cancelled;
    if (!ok && self.mode == CLDLockCreate) done = self.cancelled;
    self.unlocked = nil;
    self.cancelled = nil;
    self.created = nil;
    [UIView animateWithDuration:0.25 animations:^{ self.alpha = 0; self.transform = CGAffineTransformMakeScale(1.04, 1.04); } completion:^(__unused BOOL f) {
        self.hidden = YES;
        self.rootViewController = nil;
        self.windowScene = nil;
        if (gLock == self) gLock = nil;
        if (!self.cancellable) CLDLockReleaseMedia();
        if (done) done();
    }];
}
@end

static BOOL CLDShowLockMode(CLDLockMode mode, BOOL cancellable, void (^unlocked)(void), void (^cancelled)(void), void (^created)(NSString *)) {
    if (gLock) {
        // Upgrade an existing cancellable/create prompt into a mandatory app lock so returning from
        // background after grace period can never be bypassed via Cancel or leave gMediaHeld stuck.
        if (mode == CLDLockUnlock && !cancellable && (gLock.cancellable || gLock.mode != CLDLockUnlock) && !gLock.closing) {
            gLock.cancellable = NO;
            gLock.unlocked = nil;
            gLock.cancelled = nil;
            gLock.created = nil;
            gLock.digits = CLDStoredIsDigits();
            gLock.length = CLDStoredLen();
            [gLock showMode:CLDLockUnlock];
            CLDLockHoldMedia();
            return YES;
        }
        return NO;
    }
    UIWindowScene *scene = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene *)sc; if (sc.activationState == UISceneActivationStateForegroundActive) break; }
    if (!scene) {
        if (!cancellable) CLDLockReleaseMedia();
        return NO;
    }
    CLDLockWindow *w = [[CLDLockWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 950;
    w.cancellable = cancellable;
    w.mode = mode;
    w.unlocked = unlocked;
    w.cancelled = cancelled;
    w.created = created;
    [w build];
    w.hidden = NO;
    [w makeKeyAndVisible];
    gLock = w;
    if (mode == CLDLockUnlock && !cancellable) CLDLockHoldMedia();
    return YES;
}
static BOOL CLDShowLock(BOOL cancellable, void (^unlocked)(void), void (^cancelled)(void)) {
    return CLDShowLockMode(CLDLockUnlock, cancellable, unlocked, cancelled, nil);
}

BOOL CLDAppLockOn(void) {
    if (![CLDSettings.shared boolForKey:@"privacy.lock"]) return NO;
    CLDLockEnsureLoaded();
    return !gLockLoaded || [gLockStore[@"cld.lock.pass"] length] > 0;
}
static CFAbsoluteTime gLeftAt = 0;
// 2.1.45 (owner: «пароль запрашивается слишком часто, даже когда шторку смахнул»): asked again only after TikTok has been
// away (in the background, not just behind a shade or Control Center) for more than a minute; a chat opened with the
// password stays open until then, however often TikTok builds its screen anew.
static const CFTimeInterval kLockGrace = 60;
static NSMutableSet<NSString *> *gChatsOpened;   // handles of chats opened with the password since TikTok was last away

// 2.1.45 (owner: «сделай, что пароль для чата задаётся по зажатию, как и добавление в папку; в меню мода убери это»)
static NSArray<NSString *> *CLDLockedHandles(void) {
    id list = [CLDSettings.shared objectForKey:@"privacy.lockedChats"];
    return [list isKindOfClass:NSArray.class] ? list : @[];
}
BOOL CLDChatIsLocked(NSString *handle) { return handle.length && [CLDLockedHandles() containsObject:handle.lowercaseString]; }

#pragma mark - chats under the password

static NSString *CLDPeerHandleOfChatVC(UIViewController *vc) {
    NSArray<NSArray<NSString *> *> *paths = @[
        @[@"viewModel", @"chat", @"peerUser"],
        @[@"chatModel", @"peerUser"],
        @[@"conversation", @"peerUser"],
        @[@"viewModel", @"conversationModel", @"peerUser"],
        @[@"chat", @"peerUser"],
        @[@"viewModel", @"peerUser"],
    ];
    for (NSArray<NSString *> *chain in paths) {
        id u = vc;
        for (NSString *step in chain) {
            u = CLDSafeKV(u, step);
            if (!u) break;
        }
        if (!u) continue;
        for (NSString *k in @[@"uniqueID", @"customID", @"uniqueId"]) {
            id h = CLDSafeKV(u, k);
            if ([h isKindOfClass:NSString.class] && [h length]) return [(NSString *)h lowercaseString];
        }
    }
    return nil;
}

static const void *kChatLockCoverKey = &kChatLockCoverKey;

static UIView *CLDChatLockHost(UIViewController *vc) {
    if (!vc) return nil;
    UIViewController *p = vc.parentViewController;
    if (p && ![p isKindOfClass:UINavigationController.class] && ![p isKindOfClass:UITabBarController.class] && p.view) {
        return p.view;
    }
    return vc.view;
}
static void CLDRemoveChatLockCover(UIViewController *vc) {
    if (!vc) return;
    UIView *cover = objc_getAssociatedObject(vc, kChatLockCoverKey);
    if (cover) {
        [cover removeFromSuperview];
        objc_setAssociatedObject(vc, kChatLockCoverKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

%group PrivacyChats
%hook AWEIMMessageListViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    @try {
        id list = [CLDSettings.shared objectForKey:@"privacy.lockedChats"];
        if (![list isKindOfClass:NSArray.class] || ![list count] || !CLDLockIsSet()) return;
        NSString *h = CLDPeerHandleOfChatVC((UIViewController *)self);
        if (!h || ![list containsObject:h] || [gChatsOpened containsObject:h]) return;
        UIViewController *vc = (UIViewController *)self;
        UIView *host = CLDChatLockHost(vc);
        if (!objc_getAssociatedObject(self, kChatLockCoverKey) && host) {
            UIView *cover = [[UIView alloc] initWithFrame:host.bounds];
            cover.backgroundColor = UIColor.blackColor;
            cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [host addSubview:cover];
            objc_setAssociatedObject(self, kChatLockCoverKey, cover, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    } @catch (__unused NSException *e) {}
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try {
        id list = [CLDSettings.shared objectForKey:@"privacy.lockedChats"];
        if (![list isKindOfClass:NSArray.class] || ![list count] || !CLDLockIsSet()) return;
        NSString *h = CLDPeerHandleOfChatVC((UIViewController *)self);
        if (!h || ![list containsObject:h]) return;
        UIViewController *vc = (UIViewController *)self;
        UIView *cover = objc_getAssociatedObject(vc, kChatLockCoverKey);
        if ([gChatsOpened containsObject:h]) {
            CLDRemoveChatLockCover(vc);
            return;
        }
        __weak UIViewController *ws = vc;
        if (!cover) {
            UIView *host = CLDChatLockHost(vc);
            if (host) {
                cover = [[UIView alloc] initWithFrame:host.bounds];
                cover.backgroundColor = UIColor.blackColor;
                cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                [host addSubview:cover];
                objc_setAssociatedObject(vc, kChatLockCoverKey, cover, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        BOOL shown = CLDShowLock(YES, ^{
            CLDRemoveChatLockCover(ws);
            if (!gChatsOpened) gChatsOpened = [NSMutableSet set];
            [gChatsOpened addObject:h];
        }, ^{   // cancelled: remove cover and back out of the chat
            CLDRemoveChatLockCover(ws);
            UINavigationController *nav = ws.navigationController ?: ws.parentViewController.navigationController;
            if (nav && nav.viewControllers.count > 1) {
                [nav popViewControllerAnimated:YES];
            } else if (ws.presentingViewController) {
                [ws dismissViewControllerAnimated:YES completion:nil];
            }
        });
        if (!shown) {
            CLDRemoveChatLockCover(vc);
            UINavigationController *nav = vc.navigationController ?: vc.parentViewController.navigationController;
            if (nav && nav.viewControllers.count > 1) {
                [nav popViewControllerAnimated:NO];
            } else if (vc.presentingViewController) {
                [vc dismissViewControllerAnimated:NO completion:nil];
            }
        }
        static int n; if (n++ < 3) CLDLog(@"lock: locked chat requested authentication");
    } @catch (__unused NSException *e) {}
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    UIViewController *vc = (UIViewController *)self;
    if (vc.isMovingFromParentViewController || vc.isBeingDismissed || !vc.view.window) {
        CLDRemoveChatLockCover(vc);
    }
}
%end
%end

static UIViewController *CLDFindMessageListVC(UIViewController *vc, int depth) {
    if (!vc || depth > 12) return nil;
    if ([NSStringFromClass(vc.class) containsString:@"MessageListViewController"]) return vc;
    if (vc.presentedViewController) {
        UIViewController *found = CLDFindMessageListVC(vc.presentedViewController, depth + 1);
        if (found) return found;
    }
    if ([vc isKindOfClass:UINavigationController.class]) {
        UIViewController *vis = ((UINavigationController *)vc).visibleViewController;
        UIViewController *found = CLDFindMessageListVC(vis, depth + 1);
        if (found) return found;
    } else if ([vc isKindOfClass:UITabBarController.class]) {
        UIViewController *sel = ((UITabBarController *)vc).selectedViewController;
        UIViewController *found = CLDFindMessageListVC(sel, depth + 1);
        if (found) return found;
    }
    for (UIViewController *child in vc.childViewControllers) {
        UIViewController *found = CLDFindMessageListVC(child, depth + 1);
        if (found) return found;
    }
    return nil;
}

// The chat stays covered if the password sheet was cancelled: back out of it (even inside child container VCs).
static void CLDLeaveLockedChats(void) {
    id list = [CLDSettings.shared objectForKey:@"privacy.lockedChats"];
    if (![list isKindOfClass:NSArray.class] || ![list count]) return;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            UIViewController *vis = CLDFindMessageListVC(w.rootViewController, 0);
            if (!vis) continue;
            NSString *h = CLDPeerHandleOfChatVC(vis);
            if (!h || [gChatsOpened containsObject:h] || ![list containsObject:h]) continue;
            CLDRemoveChatLockCover(vis);
            UINavigationController *nav = vis.navigationController ?: vis.parentViewController.navigationController;
            if (nav && nav.viewControllers.count > 1) {
                [nav popViewControllerAnimated:NO];
            } else if (vis.presentingViewController) {
                [vis dismissViewControllerAnimated:NO completion:nil];
            }
        }
    }
}

static UIWindow *gSwitcherCover;
static void CLDSetSwitcherCover(BOOL show) {
    if (!show) {
        if (gSwitcherCover) {
            gSwitcherCover.hidden = YES;
            gSwitcherCover.rootViewController = nil;
            gSwitcherCover.windowScene = nil;
            gSwitcherCover = nil;
        }
        return;
    }
    if (gSwitcherCover || gLock) return;
    BOOL needCover = CLDAppLockOn() || (CLDLockIsSet() && CLDLockedHandles().count > 0);
    if (!needCover) return;
    UIWindowScene *scene = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene *)sc; break; }
    if (!scene) return;
    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 900;
    UIViewController *vc = [UIViewController new];
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    blur.frame = vc.view.bounds;
    blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [vc.view addSubview:blur];
    w.rootViewController = vc;
    w.hidden = NO;
    gSwitcherCover = w;
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("CNContactStore")) %init(PrivacyContacts);
    if (objc_getClass("CLLocationManager")) %init(PrivacyLocation);
    %init(PrivacyApps);
    if (objc_getClass("AWEIMMessageListViewController")) %init(PrivacyChats);
    if (objc_getClass("TTVideoEngine")) %init(LockEngine);
    %init(LockAV);
    // 2.1.6: locked from the very first moment — nothing plays until the password is right.
    if (CLDAppLockOn()) atomic_store_explicit(&gMediaHeld, YES, memory_order_release);
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *n) { CLDSetSwitcherCover(YES); }];
    [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *n) { gLeftAt = CFAbsoluteTimeGetCurrent(); CLDSetSwitcherCover(YES); }];
    [nc addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *n) {
        BOOL away = gLeftAt > 0 && CFAbsoluteTimeGetCurrent() - gLeftAt > kLockGrace;
        if (away) [gChatsOpened removeAllObjects];
        if (CLDAppLockOn() && away) CLDLockHoldMedia();
    }];
    void (^showIfDue)(NSNotification *) = ^(__unused NSNotification *n) {
        static BOOL first = YES;
        BOOL due = first || (gLeftAt > 0 && CFAbsoluteTimeGetCurrent() - gLeftAt > kLockGrace);
        BOOL wantLock = CLDAppLockOn();
        if (due && wantLock) {
            if (gLockLoaded) {
                gLeftAt = 0;
                CLDShowLock(NO, nil, nil);
                if (gLock) first = NO;
            }
        } else if (gLockLoaded || ![CLDSettings.shared boolForKey:@"privacy.lock"]) {
            gLeftAt = 0;
            first = NO;
        }
        CLDSetSwitcherCover(NO);
        if (!gLock) CLDLeaveLockedChats();
    };
    [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:showIfDue];
    // As soon as TikTok's first window is on screen (before its feed starts), not only once the app is active.
    [nc addObserverForName:UIWindowDidBecomeKeyNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        static BOOL done;
        if (done || [n.object isKindOfClass:CLDLockWindow.class]) return;
        BOOL wantLock = CLDAppLockOn();
        if (wantLock && !gLockLoaded) return;   // Keychain transiently unavailable — retry on next key window / active
        done = YES;
        if (wantLock) CLDShowLock(NO, nil, nil);
    }];
}

// The menu asks these.
void CLDLockPrompt(void (^unlocked)(void)) { CLDShowLock(YES, unlocked, nil); }
// 2.1.6: creating the code on the same passcode screen; `done` gets it (nil when cancelled).
void CLDLockCreateCode(void (^done)(NSString *code)) {
    CLDShowLockMode(CLDLockCreate, YES, nil, ^{ if (done) done(nil); }, ^(NSString *code) { if (done) done(code); });
}

// 2.1.45: a chat's password from its long-press menu (CLDChatFolders.x): on asks for the code (made first if there is none),
// off asks for the password.
void CLDToggleChatLock(NSString *handle) {
    NSString *h = handle.lowercaseString;
    if (!h.length) return;
    NSMutableArray *list = [CLDLockedHandles() mutableCopy];
    BOOL locked = [list containsObject:h];
    void (^save)(BOOL) = ^(BOOL lock) {
        NSMutableArray *now = [CLDLockedHandles() mutableCopy];
        [now removeObject:h];
        if (lock) [now addObject:h];
        [CLDSettings.shared setObject:now forKey:@"privacy.lockedChats"];
        if (lock) { if (!gChatsOpened) gChatsOpened = [NSMutableSet set]; [gChatsOpened addObject:h]; }   // the open chat stays open
        else [gChatsOpened removeObject:h];
        CLDLog(@"lock: chat lock %@", lock ? @"enabled" : @"disabled");
    };
    if (locked) { CLDShowLock(YES, ^{ save(NO); }, nil); return; }
    if (CLDLockIsSet()) { save(YES); return; }
    CLDShowLockMode(CLDLockCreate, YES, nil, nil, ^(NSString *code) {
        if (!code.length) return;
        BOOL appLock = [CLDSettings.shared boolForKey:@"privacy.lock"];
        CLDLockSet(code, nil);   // the password itself (it also turns the app's lock on: put back as it was)
        if (!appLock) [CLDSettings.shared setBool:NO forKey:@"privacy.lock"];
        save(YES);
    });
}
