// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Runtime Bundle ID compatibility, active for original and renamed installations (0.96).
// Does not edit Info.plist, the signature, entitlements or security API results.
// Only the main bundle is mapped; framework/extension bundle identities stay intact.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <stdatomic.h>
#import "CLDRebind.h"
#import "CLDLogger.h"

static NSString * const CLDOriginalBundleID = @"com.zhiliaoapp.musically";
static NSBundle *gIdentityBundle;
static CFBundleRef gIdentityCFBundle;
static CFDictionaryRef gIdentityCFInfo;
static NSString *gInstalledBundleID;
// Process-wide atomic refcount (not __thread!): UIKit's setAlternateIconName:completionHandler:
// reads bundleIdentifier/infoDictionary on internal background XPC queues after returning.
static _Atomic int gBypassIdentityCount = 0;
static inline BOOL CLDIdentityBypassed(void) {
    return atomic_load_explicit(&gBypassIdentityCount, memory_order_relaxed) > 0;
}
static CFStringRef (*gBundleIdentifier)(CFBundleRef) = CFBundleGetIdentifier;
static CFTypeRef (*gBundleValue)(CFBundleRef, CFStringRef) = CFBundleGetValueForInfoDictionaryKey;
static CFDictionaryRef (*gBundleInfo)(CFBundleRef) = CFBundleGetInfoDictionary;

NSString *CLDInstalledBundleID(void) { return gInstalledBundleID; }
BOOL CLDBundleIdentityActive(void) { return gIdentityBundle != nil; }
void CLDBundleIdentityBypass(BOOL on) {
    if (on) {
        atomic_fetch_add_explicit(&gBypassIdentityCount, 1, memory_order_relaxed);
    } else {
        int cur = atomic_load_explicit(&gBypassIdentityCount, memory_order_relaxed);
        while (cur > 0 && !atomic_compare_exchange_weak_explicit(&gBypassIdentityCount, &cur, cur - 1,
                                                                 memory_order_relaxed, memory_order_relaxed)) {}
    }
}

static NSDictionary *CLDIdentityInfo(NSDictionary *info) {
    if (!info) return nil;
    // Preserve the original dictionary when it already has the desired ID (e.g. ProMotion
    // updates a mutable main-bundle dictionary during startup). Hooks still remain active.
    if ([info[@"CFBundleIdentifier"] isEqual:CLDOriginalBundleID]) return info;
    NSMutableDictionary *copy = [info mutableCopy];
    copy[@"CFBundleIdentifier"] = CLDOriginalBundleID;
    return copy;
}

static CFStringRef CLDGetBundleIdentifier(CFBundleRef bundle) {
    if (!CLDIdentityBypassed() && bundle == gIdentityCFBundle) return (__bridge CFStringRef)CLDOriginalBundleID;
    return gBundleIdentifier(bundle);
}
static CFTypeRef CLDGetBundleValue(CFBundleRef bundle, CFStringRef key) {
    if (!CLDIdentityBypassed() && bundle == gIdentityCFBundle && key && CFEqual(key, CFSTR("CFBundleIdentifier")))
        return (__bridge CFStringRef)CLDOriginalBundleID;
    return gBundleValue(bundle, key);
}
static CFDictionaryRef CLDGetBundleInfo(CFBundleRef bundle) {
    // Get-rule result: retained for process lifetime, never return a temporary autoreleased copy.
    if (!CLDIdentityBypassed() && bundle == gIdentityCFBundle && gIdentityCFInfo) return gIdentityCFInfo;
    return gBundleInfo(bundle);
}

%group CLDBundleIdentity
%hook NSBundle
- (NSString *)bundleIdentifier {
    if (!CLDIdentityBypassed() && self == gIdentityBundle) return CLDOriginalBundleID;
    return %orig;
}
- (id)objectForInfoDictionaryKey:(NSString *)key {
    if (!CLDIdentityBypassed() && self == gIdentityBundle && [key isEqualToString:@"CFBundleIdentifier"]) return CLDOriginalBundleID;
    return %orig;
}
- (NSDictionary *)infoDictionary {
    NSDictionary *info = %orig;
    return (!CLDIdentityBypassed() && self == gIdentityBundle) ? CLDIdentityInfo(info) : info;
}
- (NSDictionary *)localizedInfoDictionary {
    NSDictionary *info = %orig;
    return (!CLDIdentityBypassed() && self == gIdentityBundle && info) ? CLDIdentityInfo(info) : info;
}
%end
%end

void CLDBundleIdentityInit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSBundle *main = NSBundle.mainBundle;
        // Read the installed identity from disk, not through a hook chain.
        NSDictionary *disk = [NSDictionary dictionaryWithContentsOfFile:[main.bundlePath stringByAppendingPathComponent:@"Info.plist"]];
        gInstalledBundleID = [disk[@"CFBundleIdentifier"] copy];
        if (![gInstalledBundleID isKindOfClass:NSString.class] || !gInstalledBundleID.length ||
            ![disk[@"CFBundleExecutable"] isEqualToString:@"TikTok"]) return;
        gIdentityBundle = main;
        gIdentityCFBundle = CFBundleGetMainBundle();
        NSDictionary *cfInfo = CLDIdentityInfo((__bridge NSDictionary *)gBundleInfo(gIdentityCFBundle));
        if (cfInfo) gIdentityCFInfo = CFBridgingRetain(cfInfo);
        %init(CLDBundleIdentity);
        // Rebind app imports, never inline-hook CoreFoundation/shared-cache executable pages.
        // The originals are initialized above, avoiding lazy resolver stubs as fallback pointers.
        CLDRebinding rb[] = {
            {"CFBundleGetIdentifier", (void *)CLDGetBundleIdentifier, NULL},
            {"CFBundleGetValueForInfoDictionaryKey", (void *)CLDGetBundleValue, NULL},
            {"CFBundleGetInfoDictionary", (void *)CLDGetBundleInfo, NULL},
        };
        int count = CLDRebindSymbols(rb, sizeof(rb)/sizeof(rb[0]), main.bundlePath.fileSystemRepresentation, "MeowTok.dylib");
        CLDLog(@"bundle compatibility: installed=%@ runtime=%@ CF slots=%d; signature unchanged", gInstalledBundleID, CLDOriginalBundleID, count);
    });
}
