// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDFiles.h"
#import "CLDLogger.h"

static NSURL *CLDDocs(void) {
    return [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
}

// Moves every item of `from` into `to` (an item already there is kept, the old one stays put),
// then removes `from` if it ended up empty.
static NSUInteger CLDMoveAll(NSURL *from, NSURL *to, NSSet<NSString *> *skip) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray *items = [fm contentsOfDirectoryAtPath:from.path error:nil];
    if (!items.count) return 0;
    [fm createDirectoryAtURL:to withIntermediateDirectories:YES attributes:nil error:nil];
    NSUInteger n = 0;
    for (NSString *name in items) {
        if ([skip containsObject:name.lowercaseString]) continue;
        NSURL *src = [from URLByAppendingPathComponent:name];
        NSDictionary *attrs = [fm attributesOfItemAtPath:src.path error:nil];
        if ([attrs[NSFileType] isEqualToString:NSFileTypeSymbolicLink]) continue;
        NSURL *dst = [to URLByAppendingPathComponent:name];
        if ([fm fileExistsAtPath:dst.path]) continue;
        if ([fm moveItemAtURL:src toURL:dst error:nil]) n++;
    }
    return n;
}

static void CLDRemoveIfEmpty(NSURL *dir) {
    NSArray *left = [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir.path error:nil];
    if (left && !left.count) [NSFileManager.defaultManager removeItemAtURL:dir error:nil];
}

static void CLDMigrateOnce(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *docs = CLDDocs();
    NSURL *root = [docs URLByAppendingPathComponent:@"meowtok" isDirectory:YES];
    [fm createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *marker = [root URLByAppendingPathComponent:@".layout2"];
    if ([fm fileExistsAtPath:marker.path]) return;
    NSUInteger moved = 0;
    // Old top-level folders.
    NSURL *oldFonts = [docs URLByAppendingPathComponent:@"CLDFonts" isDirectory:YES];
    moved += CLDMoveAll(oldFonts, [root URLByAppendingPathComponent:@"fonts" isDirectory:YES], nil);
    CLDRemoveIfEmpty(oldFonts);
    NSURL *oldKonata = [docs URLByAppendingPathComponent:@"CLDKonata" isDirectory:YES];
    moved += CLDMoveAll(oldKonata, [root URLByAppendingPathComponent:@"konata" isDirectory:YES], nil);
    CLDRemoveIfEmpty(oldKonata);
    // Inside meowtok/: the old report copies go (owner 0.58: no silent copies), loose files go to import/.
    for (NSString *old in @[@"meowtok-report.txt", @"meowtok-log.txt", @"meowtok-ui.txt"])
        [fm removeItemAtURL:[root URLByAppendingPathComponent:old] error:nil];
    NSSet *keep = [NSSet setWithArray:@[@"fonts", @"konata", @"import", @".layout2"]];
    moved += CLDMoveAll(root, [root URLByAppendingPathComponent:@"import" isDirectory:YES], keep);
    [@"2" writeToURL:marker atomically:YES encoding:NSUTF8StringEncoding error:nil];
    CLDLog(@"files: tidied Documents/meowtok (moved %lu item(s))", (unsigned long)moved);
}

NSURL *CLDFilesDir(NSString *sub) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        @try { CLDMigrateOnce(); } @catch (__unused NSException *e) {}
        // 0.68: the hang detector is gone, and its records with it.
        [NSFileManager.defaultManager removeItemAtURL:[CLDDocs() URLByAppendingPathComponent:@"meowtok/hangs" isDirectory:YES] error:nil];
    });
    NSURL *root = [[CLDDocs() URLByAppendingPathComponent:@"meowtok" isDirectory:YES] URLByStandardizingPath];
    NSURL *dir = root;
    if (sub.length && ![sub containsString:@".."] && ![sub containsString:@"/"] && ![sub containsString:@"\\"]) {
        NSURL *cand = [[root URLByAppendingPathComponent:sub isDirectory:YES] URLByStandardizingPath];
        if ([cand.path hasPrefix:[root.path stringByAppendingString:@"/"]]) {
            dir = cand;
        }
    }
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES
                                            attributes:@{ NSFileProtectionKey: NSFileProtectionCompleteUntilFirstUserAuthentication }
                                                 error:nil];
    return dir;
}
