// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// Использует код SkyTok — © @nebeesny (небесный). См. LICENSE.
// MeowTok version shown in the menu and the log. Keep CLD_VERSION equal to `Version:` in
// src/control (the release tag comes from there); CLD_BUILD counts published releases.
#define CLD_VERSION @"1.3.39"
#define CLD_BUILD 69

// Update display name (shown in Meow Patcher and the mod's menu footer), creator @m3owmeres.
#define CLD_UPDATE_NAME @"Meow Edition"
// Base TikTok version this build is adapted to.
#define CLD_TIKTOK_VERSION @"48.0.0"
#define CLD_OWNER @"@m3owmeres"

#import <Foundation/Foundation.h>
static inline NSString *CLDVersionString(void) {
    id v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"MeowTokDisplayVersion"];
    return [v isKindOfClass:NSString.class] && [(NSString *)v length] && [(NSString *)v length] < 24 ? v : CLD_VERSION;
}
static inline NSString *CLDUpdateName(void) {
    id v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"MeowTokUpdateName"];
    return [v isKindOfClass:NSString.class] && [(NSString *)v length] && [(NSString *)v length] < 60 ? v : CLD_UPDATE_NAME;
}
