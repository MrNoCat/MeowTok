// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Bundle ID check. Login and session ride on the Keychain group from the signature, which
// follows the bundle id: installed as anything but com.zhiliaoapp.musically, the mod looks
// broken (logged out, lost session). At launch the real id is logged (no sheet since 0.97).
// Nothing is changed or reported — it only reads the id.
#import <UIKit/UIKit.h>
#import "CLDAuthFix.h"
#import "CLDSettings.h"
#import "CLDLogger.h"

extern NSString *CLDInstalledBundleID(void);
extern BOOL CLDBundleIdentityActive(void);

static NSString * const kOriginalID = @"com.zhiliaoapp.musically";

// 0.97 (owner: «убрать предупреждение „другой бандл айди“»): the reinstall sheet is gone; the id is only logged.
void CLDBundleCheckStart(void) {
    NSString *bid = CLDInstalledBundleID() ?: NSBundle.mainBundle.bundleIdentifier ?: @"(нет)";
    if (CLDBundleIdentityActive()) {
        CLDLog(@"bundle id: installed %@, runtime %@; login not verified", bid, kOriginalID);
        return;
    }
    BOOL original = [bid isEqualToString:kOriginalID];
    CLDLog(@"bundle id: %@ (%@)", bid, original ? @"оригинальный" : @"ДРУГОЙ — вход и сессия могут не работать");
}
