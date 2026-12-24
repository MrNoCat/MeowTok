// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDFiles.h"
#import "CLDPickerHost.h"
#import "CLDLogger.h"
#import "CLDSheet.h"
#import "CLDLoc.h"
#import <UIKit/UIKit.h>

// 0.62 (owner: «весь хлам с проводником убрать — как в обычном приложении»): a system window is
// presented the plain UIKit way, nothing else — no indicator, no trace, no touch watching. The only
// thing kept: it is shown from the topmost controller once the mod's own sheet finished closing
// (presenting during a transition silently does nothing).
@implementation CLDPickerHost
+ (void)present:(UIViewController *)picker from:(UIViewController *)host {
    dispatch_async(dispatch_get_main_queue(), ^{ [self present:picker from:host attempt:0]; });
}

+ (void)present:(UIViewController *)picker from:(UIViewController *)host attempt:(NSUInteger)attempt {
    UIViewController *top = host;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    if (!top.isViewLoaded || !top.view.window || picker.presentingViewController) return;
    BOOL closingSheet = [top isKindOfClass:CLDSheet.class] && ((CLDSheet *)top).isClosing;   // 0.84: never onto a sheet on its way out
    BOOL busy = closingSheet || top.isBeingDismissed || top.isBeingPresented || top.transitionCoordinator != nil || top.presentedViewController != nil;
    if (busy) {
        if (attempt >= 30) return;
        __weak UIViewController *wh = host;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *h = wh;
            if (h) [self present:picker from:h attempt:attempt + 1];
        });
        return;
    }
    UIPopoverPresentationController *popover = picker.popoverPresentationController;
    if (popover && !popover.sourceView && !popover.barButtonItem) {
        popover.sourceView = top.view;
        popover.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMidY(top.view.bounds), 1, 1);
    }
    [top presentViewController:picker animated:YES completion:nil];
}
@end

static void CLDCollectFiles(NSURL *dir, NSArray<NSString *> *exts, NSMutableArray<NSURL *> *out, int depth) {
    NSArray *items = [NSFileManager.defaultManager contentsOfDirectoryAtURL:dir includingPropertiesForKeys:@[NSURLIsDirectoryKey]
                                                                    options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    for (NSURL *u in items) {
        NSNumber *isDir = nil;
        [u getResourceValue:&isDir forKey:NSURLIsDirectoryKey error:nil];
        if (isDir.boolValue) { if (depth > 0) CLDCollectFiles(u, exts, out, depth - 1); continue; }
        if ([exts containsObject:u.pathExtension.lowercaseString]) [out addObject:u];
    }
}

static BOOL gPickingLocal = NO;

void CLDPickLocalFile(UIViewController *host, NSString *title, NSArray<NSString *> *exts,
                      void (^done)(NSURL *url), void (^system)(void)) {
    if (gPickingLocal) return;
    gPickingLocal = YES;
    __weak UIViewController *wh = host;
    NSArray<NSString *> *extsCopy = [exts copy];
    NSString *titleCopy = [title copy];
    void (^doneCopy)(NSURL *) = [done copy];
    void (^sysCopy)(void) = [system copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        // 0.58 layout: files to import go to meowtok/import (the rest of meowtok is searched too).
        CLDFilesDir(@"import");
        NSMutableArray<NSURL *> *files = [NSMutableArray array];
        CLDCollectFiles(CLDFilesDir(nil), extsCopy, files, 2);
        [files sortUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) { return [a.lastPathComponent compare:b.lastPathComponent]; }];
        NSMutableArray *names = [NSMutableArray arrayWithCapacity:files.count + 1];
        for (NSURL *u in files) [names addObject:u.lastPathComponent];
        if (sysCopy) [names addObject:CLDL(@"Системное окно «Файлы»…")];
        NSString *app = NSBundle.mainBundle.infoDictionary[@"CFBundleDisplayName"] ?: @"TikTok";
        NSString *extStr = extsCopy.count ? [@"." stringByAppendingString:[extsCopy componentsJoinedByString:@", ."]] : @"*";
        NSString *hint = [NSString stringWithFormat:CLDL(@"Положи файл (%@) в приложении «Файлы» → На iPhone → %@ → meowtok → import, и он появится здесь."),
                          extStr, app];
        dispatch_async(dispatch_get_main_queue(), ^{
            gPickingLocal = NO;
            UIViewController *h = wh;
            if (!h) return;
            if (!names.count) {
                [CLDSheet showActionsFrom:h title:titleCopy subtitle:hint actions:@[CLDL(@"Понятно")] symbols:@[@"folder"] destructive:-1 onPick:^(__unused NSInteger i) {}];
                return;
            }
            [CLDSheet showActionsFrom:h title:titleCopy subtitle:hint actions:names symbols:nil destructive:-1 onPick:^(NSInteger i) {
                if (i < 0) return;
                if (i < (NSInteger)files.count) { if (doneCopy) doneCopy(files[(NSUInteger)i]); return; }
                if (sysCopy) sysCopy();
            }];
        });
    });
}
