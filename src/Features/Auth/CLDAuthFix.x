// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import <UIKit/UIKit.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDAuthFix.h"

// The earlier SecItem* access-group repair was dropped. It used %hookf — an inline
// hook of Security.framework C functions, which live in the dyld shared cache. On a
// sideloaded, non-jailbroken build those pages cannot be made writable (no jailbreak
// kernel patch, no JIT/shared-cache entitlement), so installing the hook at %ctor
// crashes the launch — right after the splash. ObjC %hook works on sideload (it
// swizzles the method table in __DATA), which is why every other hook is fine.
// A jailed-safe version of the keychain repair would need a fishhook-style symbol
// rebind (rewriting TikTok's own __DATA import stubs, never the shared cache); not
// shipped here because it cannot be verified without a device, and the "Too many
// attempts" cause it targeted was itself only a hypothesis. The app-group container
// fallback below stays — it is a plain ObjC hook and sideload-safe.

// Always on: it only steps in when the real lookup already failed, so there is no
// reason to switch it off (the menu toggle was removed).

// The shared app-group container is unreachable under re-signing, so callers get
// nil and some crash or silently lose state. Give them a real directory inside
// the app's own container instead. Only steps in when the real lookup failed.
%hook NSFileManager
- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)identifier {
    NSURL *url = %orig;
    if (url) return url;
    // Only TikTok's known shared container gets a local fallback. FileProvider
    // and other system clients must receive their real result, including nil.
    if (![identifier isEqualToString:@"group.com.zhiliaoapp.shared"]) return nil;
    @try {
        static NSURL *cachedFallback = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            NSURL *base = [self URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
            if (!base) return;
            NSURL *fallback = [base URLByAppendingPathComponent:@"CLDGroupFallback" isDirectory:YES];
            [self createDirectoryAtURL:fallback withIntermediateDirectories:YES attributes:nil error:nil];
            cachedFallback = fallback;
        });
        return cachedFallback ?: url;
    } @catch (__unused NSException *e) {
        return url;
    }
}
%end

void CLDAuthFixInit(void) {
    CLDLog(@"auth fix init (app-group fallback only, always on)");
}
