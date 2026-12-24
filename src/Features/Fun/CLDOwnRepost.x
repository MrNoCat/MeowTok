// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Репост своих видео» (repost.own, 2.1.7, owner: «добавь репост своих же видео, они должны репоститься как и обычные,
// той же кнопкой»). TikTok's «Репост» button (the share panel's TTKUpvoteShareChannel, -prepareWithContext:) asks
// -[TTKUpvoteConfigImpl canCreateRepostWithAvailabilityCheckerModel:] whether this video may be reposted, and for the
// viewer's own video that answer is «no», so the button never shows. For your own video the answer is «yes» here;
// everything after it (the repost itself, its note, undoing it) is TikTok's own flow. Other people's videos keep
// TikTok's answer.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDRegistry.h"
#import "CLDLogger.h"

static BOOL CLDOwnRepostOn(void) {
    id v = [CLDSettings.shared objectForKey:@"repost.own"];
    return !v || ([v respondsToSelector:@selector(boolValue)] ? [v boolValue] : YES);
}

static BOOL CLDIsOwnAweme(id aweme) {
    if (!aweme) return NO;
    @try {
        id author = CLDSafeKV(aweme, @"author");
        NSString *uid = author ? [CLDRegistry.shared uidFromUser:author] : nil;
        NSString *me = CLDRegistry.shared.currentUID;
        return uid.length && me.length && [uid isEqualToString:me];
    } @catch (__unused NSException *e) { return NO; }
}

%hook TTKUpvoteConfigImpl
- (BOOL)canCreateRepostWithAvailabilityCheckerModel:(id)model {
    BOOL r = %orig;
    if (r || !CLDOwnRepostOn()) return r;
    id aweme = nil;
    @try { aweme = CLDSafeKV(model, @"awemeModel"); } @catch (__unused NSException *e) {}
    if (!CLDIsOwnAweme(aweme)) return r;
    static int n; if (n++ < 3) CLDLog(@"own repost: «Репост» allowed for your own video");
    return YES;
}
%end

// 2.1.12 (owner: «механизм репоста своих видео возьми у эталон»): the server says «no» to a self-repost unless TikTok's own
// self-repost experiment is on for the account. the reference switches that experiment on (enable_self_repost = 1); here the same
// key is answered in CLDNoticeNames.x, and TikTok's ObjC getter of it says yes too, so TikTok's own self-repost flow runs.
%group SelfRepostAB
%hook TTKCIShareABExposeRepostButton
+ (BOOL)enableSelfRepost {
    return CLDOwnRepostOn() ? YES : %orig;
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    Class ab = objc_getClass("TTKCIShareABExposeRepostButton");
    Method em = ab ? class_getClassMethod(ab, NSSelectorFromString(@"enableSelfRepost")) : NULL;
    if (em) {
        char et[4] = {0};
        method_getReturnType(em, et, sizeof et);
        if (et[0] == 'B' || et[0] == 'c') %init(SelfRepostAB);
    }
    Class c = objc_getClass("TTKUpvoteConfigImpl");
    Method m = c ? class_getInstanceMethod(c, NSSelectorFromString(@"canCreateRepostWithAvailabilityCheckerModel:")) : NULL;
    if (!m || method_getNumberOfArguments(m) != 3) return;
    char rt[4] = {0};
    method_getReturnType(m, rt, sizeof rt);
    if (rt[0] != 'B' && rt[0] != 'c') return;
    %init;
}
