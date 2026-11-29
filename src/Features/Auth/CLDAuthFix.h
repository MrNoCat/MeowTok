// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDAuthFix — repairs the app-group storage that re-signing breaks.
//
// WHY: the original app keeps shared state in the app group group.com.zhiliaoapp.shared.
// Installed as com.claudetok.ios and re-signed with the user's own certificate, the
// app is not in that group, so containerURLForSecurityApplicationGroupIdentifier:
// returns nil and callers that assume a real directory crash or lose state. This
// routes that one lookup to a real fallback directory in the app's own container.
//
// This repairs the app's OWN storage. It does not forge credentials, change any
// authentication result, or defeat any server check.
//
// SCOPE NOTE: an earlier version also stripped the inaccessible keychain access
// group MJ797D8U6F.* from SecItem* calls to fix "Too many attempts". That used
// %hookf (inline C-function hooking) which crashes a sideloaded, non-jailbroken
// build at launch, so it was removed — see the .x file. "Too many attempts" can
// also be a pure server-side rate limit that no client change clears.
#import <Foundation/Foundation.h>

void CLDAuthFixInit(void);   // call once at load, after defaults are registered

// Logs the real bundle id (CLDBundleCheck.m; no warning sheet since 0.97).
void CLDBundleCheckStart(void);
