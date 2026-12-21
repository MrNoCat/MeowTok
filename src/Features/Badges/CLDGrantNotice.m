// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.19 (owner: «сделай, что когда тебе выдают рекомендовано, не рекомендовано или значок, тебе приходит уведомление»).
// The logged-in account's badges and its «рекомендовано» / «не рекомендовано» are compared with what this phone saw last
// (kept in the settings, per account). Something new: a card in the mod's style while TikTok is open, a notification
// from TikTok when it is in the background. The first look at an account only remembers what it has, so nobody gets a
// pile of notices for badges they already had. Checked every 30 s while TikTok is open (dictionary lookups only).
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import "CLDRegistry.h"
#import "CLDSettings.h"
#import "CLDInfoCard.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDLogger.h"

NSDictionary *CLDSocialRec(NSString *uid);
BOOL CLDSocialRecIsBad(NSDictionary *rec);
BOOL CLDModDisabled(void);

static NSString *CLDRecState(NSDictionary *rec) {
    if (![rec isKindOfClass:NSDictionary.class]) return @"none";
    return CLDSocialRecIsBad(rec) ? @"bad" : @"good";
}

static CFTimeInterval gLaunchTime = 0;

static void CLDTellUser(NSString *title, NSString *body, NSString *symbol, UIColor *tint) {
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
        [CLDInfoCard showWithIcon:[UIImage systemImageNamed:symbol] tint:tint title:title body:body details:nil];
        return;
    }
    UNMutableNotificationContent *c = [UNMutableNotificationContent new];
    c.title = title;
    c.body = body ?: @"";
    UNNotificationRequest *r = [UNNotificationRequest requestWithIdentifier:[@"meowtok.grant." stringByAppendingString:NSUUID.UUID.UUIDString]
                                                                    content:c trigger:nil];
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:r withCompletionHandler:nil];
}

static void CLDGrantCheck(void) {
    CLDRegistry *reg = CLDRegistry.shared;
    NSString *uid = reg.currentUID;
    if (!uid.length) return;
    NSArray<NSString *> *now = [reg badgesForUID:uid] ?: @[];
    NSDictionary *rec = CLDSocialRec(uid);
    NSString *recNow = CLDRecState(rec);
    NSString *key = [@"notice.seen." stringByAppendingString:uid];
    NSDictionary *seen = [CLDSettings.shared objectForKey:key];
    if (![seen isKindOfClass:NSDictionary.class]) {
        // the first look at this account: remember only (the lists may still be loading: wait for some data)
        if (!now.count && !rec && (CACurrentMediaTime() - gLaunchTime) < 40.0) return;
        [CLDSettings.shared setQuietObject:@{ @"badges": now, @"rec": recNow } forKey:key];
        return;
    }
    NSArray *had = [seen[@"badges"] isKindOfClass:NSArray.class] ? seen[@"badges"] : @[];
    NSString *recHad = [seen[@"rec"] isKindOfClass:NSString.class] ? seen[@"rec"] : @"none";
    BOOL changed = NO;
    for (NSString *bid in now) {
        if ([had containsObject:bid]) continue;
        changed = YES;
        CLDBadgeDef *d = nil;
        for (CLDBadgeDef *x in [reg badgeDefsForUID:uid]) if ([x.bid isEqualToString:bid]) { d = x; break; }
        if (!d) d = [reg badgeForID:bid];
        NSString *name = d.title.length ? d.title : bid;
        CLDLog(@"grant notice: new badge %@", bid);
        CLDTellUser([NSString stringWithFormat:CLDL(@"Тебе выдали бейдж «%@»"), name], d.desc,
                    d.symbol.length ? d.symbol : @"star.circle.fill", CLDTheme.shared.accentBright);
    }
    if (had.count != now.count) changed = YES;
    if (![recNow isEqualToString:recHad]) {
        changed = YES;
        NSString *reason = [rec[@"reason"] isKindOfClass:NSString.class] ? rec[@"reason"] : @"";
        if ([recNow isEqualToString:@"good"])
            CLDTellUser(CLDL(@"Тебе дали «Рекомендовано»"), reason.length ? [NSString stringWithFormat:CLDL(@"Причина: %@"), reason] : CLDL(@"Администрация MeowTok отметила этот аккаунт как хороший."),
                        @"checkmark.seal.fill", CLDTheme.shared.accentBright);
        else if ([recNow isEqualToString:@"bad"])
            CLDTellUser(CLDL(@"Тебе поставили «Не рекомендовано»"), reason.length ? [NSString stringWithFormat:CLDL(@"Причина: %@"), reason] : CLDL(@"Администрация MeowTok отметила этот аккаунт как плохой."),
                        @"minus.circle.fill", UIColor.systemRedColor);
        CLDLog(@"grant notice: rec %@ → %@", recHad, recNow);
    }
    if (changed) [CLDSettings.shared setQuietObject:@{ @"badges": now, @"rec": recNow } forKey:key];
}

@interface CLDGrantClock : NSObject
@end
@implementation CLDGrantClock
+ (void)tick:(__unused NSTimer *)t { @try { CLDGrantCheck(); } @catch (__unused NSException *e) {} }
@end

static NSTimer *gGrantTimer;
static void CLDGrantSyncTimer(BOOL active) {
    if (active && !gGrantTimer) {
        gGrantTimer = [NSTimer timerWithTimeInterval:30 target:CLDGrantClock.class selector:@selector(tick:) userInfo:nil repeats:YES];
        gGrantTimer.tolerance = 5;
        [NSRunLoop.mainRunLoop addTimer:gGrantTimer forMode:NSRunLoopCommonModes];
    } else if (!active && gGrantTimer) {
        [gGrantTimer invalidate];
        gGrantTimer = nil;
    }
}

__attribute__((constructor)) static void CLDGrantNoticeInit(void) {
    gLaunchTime = CACurrentMediaTime();
    dispatch_async(dispatch_get_main_queue(), ^{
        if (CLDModDisabled()) return;
        CLDGrantSyncTimer(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            CLDGrantSyncTimer(NO);
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            CLDGrantSyncTimer(YES);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [CLDGrantClock tick:nil]; });
        }];
    });
}
