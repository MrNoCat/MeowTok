// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.31 (owner: «сделай, чтобы огонёк продлевался и без входа в TikTok, если это возможно»). The reference wakes its own
// process at the chosen minute with Android's exact alarm; iOS gives an app nothing like that. What iOS does give TikTok
// (its Info.plist asks for «fetch» and «remote-notification»): background fetch, when iOS decides and «Обновление
// контента» is on for TikTok, and the silent pushes TikTok's servers send. On every such wake the day's round is checked
// exactly as on opening TikTok (due and not done yet → it runs, to the people chosen in «Огонёк»), inside a background
// task so iOS lets it finish. TikTok's own handler still runs; its completion is passed back when the round is over or
// after 25 s, whichever comes first, so iOS never waits past its limit. A swiped-away TikTok is not woken by iOS at all.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDStreak.h"
#import "CLDLogger.h"

@interface CLDStreak (Wake)
- (void)evaluateScheduleTriggerWithReason:(NSString *)reason;
@end

static void CLDStreakWakeRun(NSString *why, void (^done)(BOOL expired)) {
    __block BOOL finished = NO;
    __block UIBackgroundTaskIdentifier task = UIBackgroundTaskInvalid;
    void (^finish)(BOOL) = ^(BOOL expired) {
        dispatch_block_t end = ^{
            if (finished) return;
            finished = YES;
            if (done) done(expired);
            if (task != UIBackgroundTaskInvalid) { [UIApplication.sharedApplication endBackgroundTask:task]; task = UIBackgroundTaskInvalid; }
        };
        if (NSThread.isMainThread) end(); else dispatch_async(dispatch_get_main_queue(), end);
    };
    if (!CLDStreak.shared.isEnabled) { finish(NO); return; }
    task = [UIApplication.sharedApplication beginBackgroundTaskWithName:@"meowtok.streak" expirationHandler:^{ finish(YES); }];
    if (finished && task != UIBackgroundTaskInvalid) {
        [UIApplication.sharedApplication endBackgroundTask:task];
        task = UIBackgroundTaskInvalid;
    }
    static int said;
    if (said++ < 6) CLDLog(@"streak wake: %@ (app %ld)", why, (long)UIApplication.sharedApplication.applicationState);
    @try { [CLDStreak.shared evaluateScheduleTriggerWithReason:why]; } @catch (__unused NSException *e) {}
    // Keep background fetch/push wake short enough to avoid iOS throttling while giving streak sends time to complete.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ finish(NO); });
}

%group WakeFetch
%hook AppDelegate
- (void)application:(UIApplication *)app performFetchWithCompletionHandler:(void (^)(UIBackgroundFetchResult))completion {
    __block UIBackgroundFetchResult theirs = UIBackgroundFetchResultNoData;
    __block BOOL theirsDone = NO, oursDone = NO, passed = NO;
    void (^maybe)(void) = ^{ if (theirsDone && oursDone && !passed) { passed = YES; if (completion) completion(theirs); } };
    %orig(app, ^(UIBackgroundFetchResult r) { dispatch_async(dispatch_get_main_queue(), ^{ theirs = r; theirsDone = YES; maybe(); }); });
    CLDStreakWakeRun(@"фоновое обновление iOS", ^(BOOL expired) {
        oursDone = YES;
        if (expired && !passed) { passed = YES; if (completion) completion(theirs); return; }
        maybe();
    });
}
%end
%end

%group WakePush
%hook HTSBootAppDelegate
- (void)application:(UIApplication *)app didReceiveRemoteNotification:(NSDictionary *)info fetchCompletionHandler:(void (^)(UIBackgroundFetchResult))completion {
    if (app.applicationState != UIApplicationStateBackground) { %orig; return; }
    __block UIBackgroundFetchResult theirs = UIBackgroundFetchResultNoData;
    __block BOOL theirsDone = NO, oursDone = NO, passed = NO;
    void (^maybe)(void) = ^{ if (theirsDone && oursDone && !passed) { passed = YES; if (completion) completion(theirs); } };
    %orig(app, info, ^(UIBackgroundFetchResult r) { dispatch_async(dispatch_get_main_queue(), ^{ theirs = r; theirsDone = YES; maybe(); }); });
    CLDStreakWakeRun(@"пуш в фоне", ^(BOOL expired) {
        oursDone = YES;
        if (expired && !passed) { passed = YES; if (completion) completion(theirs); return; }
        maybe();
    });
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    Class ad = objc_getClass("AppDelegate"), boot = objc_getClass("HTSBootAppDelegate");
    if (ad && class_getInstanceMethod(ad, @selector(application:performFetchWithCompletionHandler:))) %init(WakeFetch);
    if (boot && class_getInstanceMethod(boot, @selector(application:didReceiveRemoteNotification:fetchCompletionHandler:))) %init(WakePush);
    // A launch straight into the background (iOS woke a closed TikTok for a fetch or a push): checked once it is up.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) CLDStreakWakeRun(@"запуск в фоне", nil);
        // ask iOS to wake TikTok for background fetch as often as it allows, while the streak is on
        if (CLDStreak.shared.isEnabled) [UIApplication.sharedApplication setMinimumBackgroundFetchInterval:UIApplicationBackgroundFetchIntervalMinimum];
    });
}
