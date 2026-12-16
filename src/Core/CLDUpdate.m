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
    if (custom.length > 8 && custom.length < 512) {
        NSURL *u = [NSURL URLWithString:custom];
        if (CLDIsSafeHTTPSURL(u) && [u.host.lowercaseString isEqualToString:@"api.github.com"]) {
            return custom;
        }
    }
    return kDefaultFeed;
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
    extern BOOL CLDSystemSheetUp(void);
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || CLDSystemSheetUp()) return;
    NSString *v = CLDUpdateAvailable();
    if (!v) return;
    id b = [CLDSettings.shared objectForKey:kLatestBuildKey];
    NSString *sig = ([b respondsToSelector:@selector(integerValue)] && [b integerValue] > 0)
        ? [NSString stringWithFormat:@"%@#%@", v, b] : v;
    if ([[CLDSettings.shared objectForKey:kNotifiedKey] isEqual:sig]) return;
    if (![CLDSettings.shared boolForKey:@"update.notify"]) return;
    UIViewController *top = [CLDDownloader topViewController];
    if (!top) return;
    [CLDSettings.shared setQuietObject:sig forKey:kNotifiedKey];
    NSString *title = [NSString stringWithFormat:CLDL(@"Вышла meowtok %@"), v];
    title = [title stringByReplacingOccurrencesOfString:@"meowtok" withString:@"MeowTok"];
    [CLDSheet showActionsFrom:top title:title
                     subtitle:[NSString stringWithFormat:CLDL(@"У тебя %@. Обнови через Meow Patcher."), CLDVersionString()]
                      actions:@[CLDL(@"Понятно")] symbols:@[@"arrow.down.circle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
}

static void CLDUpdateCheck(void) {
    if (![CLDSettings.shared boolForKey:@"update.notify"]) return;
    NSURL *url = [NSURL URLWithString:CLDFeedURL()];
    if (!CLDIsSafeHTTPSURL(url)) return;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [req setValue:@"MeowTok" forHTTPHeaderField:@"User-Agent"];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        if (code != 200 || !d || d.length > (2 * 1024 * 1024)) { CLDLog(@"update: HTTP %ld (%@)", (long)code, e); return; }
        id json = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        NSDictionary *first = nil;
        if ([json isKindOfClass:NSArray.class]) {
            for (id item in (NSArray *)json) {
                if (![item isKindOfClass:NSDictionary.class]) continue;
                id dr = item[@"draft"], pr = item[@"prerelease"];
                if (([dr respondsToSelector:@selector(boolValue)] && [dr boolValue]) ||
                    ([pr respondsToSelector:@selector(boolValue)] && [pr boolValue])) continue;
                first = item;
                break;
            }
        }
        NSString *v = first ? CLDCleanVersion(first[@"tag_name"]) : nil;
        if (!v.length || v.length > 32) { CLDLog(@"update: feed not read (%@)", e); return; }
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
