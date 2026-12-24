// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDSettings — central, persisted settings for every Claudetok feature.
// Backed by an NSUserDefaults suite so all modules read/write one place.
// (App-group migration handled later; a private suite works under sideload.)
#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, CLDAccent) {
    CLDAccentGreen = 0,
    CLDAccentPurple,
    CLDAccentBlue,
    CLDAccentAmber,
    CLDAccentCloud,        // brand palette (cloud logo), default
    CLDAccentCustom,       // any colour from the picker, hex in "accent.custom"
    CLDAccentTheme,        // 0.70: an imported Material 3 theme, "theme.custom" (docs/custom-theme.md)
    CLDAccentGraphite,     // 2.1.4 (owner: «в акценты добавь серый — более чёрный, графитовый»)
};

typedef NS_ENUM(NSInteger, CLDMode) {
    CLDModeMaterial = 0,   // Material You — opaque tonal surfaces
    CLDModeBlur,           // Liquid Blur — translucent blurred surfaces
};

extern NSString * const CLDSettingsDidChangeNotification;
BOOL CLDPerfMode(void);   // 2.1.40: «Режим производительности»

// Secure Keychain storage for secrets (tokens, PIN hashes, session cookies).
// Uses kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly (never included in backups).
NSString *CLDSecretGet(NSString *account);
BOOL CLDSecretSet(NSString *account, NSString *value);   // nil deletes
BOOL CLDSecretDelete(NSString *account);
NSString *CLDSecretMigrateFromDefaults(NSString *account, NSUserDefaults *defaults, NSString *legacyKey);

// Strict HTTPS URL validator (blocks cleartext http://, file://, credentials in URL, loopback/private IPs).
BOOL CLDIsSafeHTTPSURL(NSURL *url);
BOOL CLDIsSafeHost(NSString *host);

@interface CLDSettings : NSObject

+ (instancetype)shared;
- (void)flush;   // write the suite to disk now (before an exit)

// Appearance
@property (nonatomic, assign) CLDMode   mode;
@property (nonatomic, assign) CLDAccent accent;

// Generic feature flags (keyed, default NO unless registered otherwise)
- (BOOL)boolForKey:(NSString *)key;
- (BOOL)storedBoolForKey:(NSString *)key;   // 2.1.40: what the user chose, whatever «Режим производительности» says
- (BOOL)perfMode;                           // 2.1.40: «Режим производительности» is on
- (void)setBool:(BOOL)value forKey:(NSString *)key;
- (NSInteger)integerForKey:(NSString *)key;
- (NSInteger)storedIntegerForKey:(NSString *)key;   // what the user chose, ignoring «Режим производительности»
- (void)setInteger:(NSInteger)value forKey:(NSString *)key;
- (id)objectForKey:(NSString *)key;                  // plist types (string, dict, array); may be nil
- (void)setObject:(id)value forKey:(NSString *)key;  // nil removes
- (void)setQuietObject:(id)value forKey:(NSString *)key;  // a data cache: no change broadcast, skipped when equal

// Register a default so a flag starts enabled before the user ever opens settings.
- (void)registerDefaults:(NSDictionary<NSString *, id> *)defaults;

// Every mod setting as JSON-safe values (journals and caches left out), and back. Import
// takes only known setting keys with JSON values; returns how many were applied.
- (NSDictionary<NSString *, id> *)exportAll;
- (NSUInteger)importAll:(NSDictionary<NSString *, id> *)values;

@end
