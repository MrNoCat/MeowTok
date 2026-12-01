// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
// Использует код SkyTok — © @nebeesny (небесный). См. LICENSE.
#import "CLDUpdate.h"
#import "CLDLoc.h"
#import "CLDVersion.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDSheet.h"
#import "CLDDownloader.h"

static NSString * const kDefaultFeed = @"https://api.github.com/repos/MrNoCat/MeowTok/releases";
static NSString * const kLatestKey = @"update.latest";
static NSString * const kNotifiedKey = @"update.notified";
static NSString * const kLatestBuildKey = @"update.latestBuild";

static NSString *CLDFeedURL(void) {
    NSString *custom = [NSUserDefaults.standardUserDefaults stringForKey:@"meowtok.feedURL"];
    return (custom.length > 8 && [custom hasPrefix:@"https://"]) ? custom : kDefaultFeed;
}

static NSString *CLDCleanVersion(NSString *tag) {
    if (![tag isKindOfClass:NSString.class]) return nil;
    if ([tag hasPrefix:@"v"]) tag = [tag substringFromIndex:1];
    return [tag componentsSeparatedByString:@"-"].firstObject;
}

NSString *CLDUpdateAvailable(void) {
    NSString *latest = [CLDSettings.shared objectForKey:kLatestKey];
    if (![latest isKindOfClass:NSString.class] || !latest.length) return nil;
    id build = [CLDSettings.shared objectForKey:kLatestBuildKey];
    if ([build respondsToSelector:@selector(integerValue)] && [build integerValue] > 0) return [build integerValue] > CLD_BUILD ? latest : nil;
    return [latest compare:CLDVersionString() options:NSNumericSearch] == NSOrderedDescending ? latest : nil;
}

static void CLDAnnounce(void) {
    NSString *v = CLDUpdateAvailable();
    if (!v || [[CLDSettings.shared objectForKey:kNotifiedKey] isEqual:v]) return;
    id on = [CLDSettings.shared objectForKey:@"update.notify"];
    if (on && ![on boolValue]) return;
    UIViewController *top = [CLDDownloader topViewController];
    if (!top) return;
    [CLDSettings.shared setObject:v forKey:kNotifiedKey];
    [CLDSheet showActionsFrom:top title:[NSString stringWithFormat:CLDL(@"Вышла MeowTok %@"), v]
                     subtitle:[NSString stringWithFormat:CLDL(@"У тебя %@. Обнови через Meow Patcher."), CLDVersionString()]
                      actions:@[CLDL(@"Понятно")] symbols:@[@"arrow.down.circle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
}

static void CLDUpdateCheck(void) {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:CLDFeedURL()]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [req setValue:@"MeowTok" forHTTPHeaderField:@"User-Agent"];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        id json = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSDictionary *first = [json isKindOfClass:NSArray.class] ? [(NSArray *)json firstObject] : nil;
        NSString *v = [first isKindOfClass:NSDictionary.class] ? CLDCleanVersion(first[@"tag_name"]) : nil;
        if (!v.length) { CLDLog(@"update: feed not read (%@)", e); return; }
        id mb = first[@"mod_build"];
        NSNumber *build = [mb respondsToSelector:@selector(integerValue)] && [mb integerValue] > 0 ? @([mb integerValue]) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![[CLDSettings.shared objectForKey:kLatestKey] isEqual:v]) [CLDSettings.shared setQuietObject:v forKey:kLatestKey];
            [CLDSettings.shared setQuietObject:build forKey:kLatestBuildKey];
            CLDLog(@"update: feed %@, this build %@%@", v, CLDVersionString(), CLDUpdateAvailable() ? @" → update available" : @"");
            CLDAnnounce();
        });
    }] resume];
}

void CLDUpdateStart(void) {
    static dispatch_source_t timer;
    if (timer) return;
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), 6 * 3600 * NSEC_PER_SEC, 60 * NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{ CLDUpdateCheck(); });
    dispatch_resume(timer);
}
