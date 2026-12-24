// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.30 (owner: TikTok closes when a video is published; the system's crash list is a long way down in Settings): when
// the app ends on an uncaught exception or a fatal signal, what happened is written to Library/Caches/meowtok-crashes
// (the last 5 files): the versions, the reason, the call stack as image + offset, and the mod's last log lines. The next
// start notes it in the log, and «Логи» / «Отчёт для разработчика» carry the files. Nothing leaves the phone.
// The handlers that were there before (TikTok's own crash reporting, the system's) still run: ours writes and then
// hands the crash to the previous one. A signal that turns out not to be fatal (some runtimes catch their own faults)
// leaves no file: a watcher sees the app still running, removes it and puts the handlers back.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <signal.h>
#include <stdatomic.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <unistd.h>
#include <time.h>
#include <string.h>
#include <sys/sysctl.h>
#include <sys/ucontext.h>
#import "CLDLogger.h"
#import "CLDVersion.h"

void CLDLogTailWrite(int fd);
BOOL CLDModDisabled(void);

static const int kSignals[] = { SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGTRAP, SIGFPE };
#define CLD_NSIG (sizeof kSignals / sizeof kSignals[0])
static struct sigaction gOld[CLD_NSIG];
static char gDir[900];
static char gHead[300];
static char gFile[1000];          // the file the last signal wrote
static _Atomic int gIn = 0;       // 0 = idle, 1 = writing, 2 = armed for survivor watcher
static _Atomic int gReturned = 0;
static _Atomic long gWhen = 0;
static NSUncaughtExceptionHandler *gPrevExc;

#pragma mark - writing without Objective-C (signal context)

static void CLDPut(int fd, const char *s) { if (s) write(fd, s, strlen(s)); }
static void CLDHex(int fd, uintptr_t v) {
    char b[20]; int i = 19; b[i] = 0;
    do { b[--i] = "0123456789abcdef"[v & 15]; v >>= 4; } while (v && i > 2);
    b[--i] = 'x'; b[--i] = '0';
    CLDPut(fd, b + i);
}
static void CLDDec(int fd, long v) {
    char b[24]; int i = 23; b[i] = 0; BOOL neg = v < 0; unsigned long u = neg ? (unsigned long)-v : (unsigned long)v;
    do { b[--i] = (char)('0' + u % 10); u /= 10; } while (u && i > 1);
    if (neg) b[--i] = '-';
    CLDPut(fd, b + i);
}
static void CLDCat(char *dst, size_t cap, const char *src) {
    size_t n = strlen(dst);
    while (*src && n + 1 < cap) dst[n++] = *src++;
    dst[n] = 0;
}
// Async-signal-safe frame output: avoid dladdr() inside signal handlers (acquires dyld lock -> deadlock risk).
static void CLDFrame(int fd, uintptr_t addr) {
    CLDHex(fd, addr);
    CLDPut(fd, "\n");
}
static int CLDOpenNew(const char *kind) {
    if (!gDir[0]) return -1;
    char name[64] = "crash-";
    char num[24]; int i = 23; num[i] = 0; unsigned long t = (unsigned long)time(NULL);
    do { num[--i] = (char)('0' + t % 10); t /= 10; } while (t && i > 0);
    CLDCat(name, sizeof name, num + i);
    CLDCat(name, sizeof name, "-");
    CLDCat(name, sizeof name, kind);
    CLDCat(name, sizeof name, ".txt");
    gFile[0] = 0;
    CLDCat(gFile, sizeof gFile, gDir);
    CLDCat(gFile, sizeof gFile, "/");
    CLDCat(gFile, sizeof gFile, name);
    return open(gFile, O_WRONLY | O_CREAT | O_TRUNC, 0600);
}
static void CLDWriteTail(int fd) {
    CLDPut(fd, "\n---- last lines of the mod's log ----\n");
    CLDLogTailWrite(fd);
}

static const char *CLDSignalName(int sig) {
    switch (sig) {
        case SIGSEGV: return "SIGSEGV"; case SIGBUS: return "SIGBUS"; case SIGABRT: return "SIGABRT";
        case SIGILL: return "SIGILL"; case SIGTRAP: return "SIGTRAP"; case SIGFPE: return "SIGFPE";
    }
    return "signal";
}

static void CLDRestoreOld(void) {
    for (size_t i = 0; i < CLD_NSIG; i++) sigaction(kSignals[i], &gOld[i], NULL);
}

static void CLDOnSignal(int sig, siginfo_t *si, void *ucv) {
    int expected = 0;
    if (!atomic_compare_exchange_strong_explicit(&gIn, &expected, 1, memory_order_acq_rel, memory_order_acquire)) {
        // Re-entered: either a second fault while writing, abort() after CLDOnException, or previous handler looping back.
        signal(sig, SIG_DFL);
        if (sig == SIGABRT) raise(SIGABRT);
        return;
    }
    atomic_store_explicit(&gReturned, 0, memory_order_release);
    int fd = CLDOpenNew("signal");
    if (fd >= 0) {
        CLDPut(fd, gHead);
        CLDPut(fd, "signal "); CLDPut(fd, CLDSignalName(sig)); CLDPut(fd, " ("); CLDDec(fd, sig);
        CLDPut(fd, "), code "); CLDDec(fd, si ? si->si_code : 0);
        CLDPut(fd, ", address "); CLDHex(fd, si ? (uintptr_t)si->si_addr : 0); CLDPut(fd, "\n");
#if defined(__arm64__)
        ucontext_t *uc = (ucontext_t *)ucv;
        if (uc && uc->uc_mcontext) {
            CLDPut(fd, "pc: "); CLDFrame(fd, (uintptr_t)__darwin_arm_thread_state64_get_pc(uc->uc_mcontext->__ss));
            CLDPut(fd, "lr: "); CLDFrame(fd, (uintptr_t)__darwin_arm_thread_state64_get_lr(uc->uc_mcontext->__ss));
        }
#endif
        CLDWriteTail(fd);
        close(fd);
    }
    atomic_store_explicit(&gWhen, (long)time(NULL), memory_order_release);
    atomic_store_explicit(&gIn, 2, memory_order_release);
    // Hand the crash on: the handler that was there before ours (TikTok's reporter), or the system's default.
    size_t k = 0;
    while (k < CLD_NSIG && kSignals[k] != sig) k++;
    CLDRestoreOld();
    if (k < CLD_NSIG) {
        struct sigaction *o = &gOld[k];
        if ((o->sa_flags & SA_SIGINFO) && o->sa_sigaction &&
            o->sa_sigaction != (void *)SIG_DFL && o->sa_sigaction != (void *)SIG_IGN) {
            o->sa_sigaction(sig, si, ucv);
        } else if (!(o->sa_flags & SA_SIGINFO) && o->sa_handler != SIG_DFL && o->sa_handler != SIG_IGN) {
            o->sa_handler(sig);
        } else if (sig == SIGABRT) {
            signal(SIGABRT, SIG_DFL);
            raise(SIGABRT);
        }
    }
    // A fault re-runs the instruction and lands in the handler now installed; abort() raises again by default.
    atomic_store_explicit(&gReturned, 1, memory_order_release);
}

static void CLDInstallSignals(BOOL replaceOld) {
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_sigaction = CLDOnSignal;
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
    sigemptyset(&sa.sa_mask);
    for (size_t i = 0; i < CLD_NSIG; i++) {
        struct sigaction cur;
        if (sigaction(kSignals[i], NULL, &cur) != 0) continue;
        if ((cur.sa_flags & SA_SIGINFO) && cur.sa_sigaction == CLDOnSignal) continue;   // ours is on top already
        if (replaceOld || !gOld[i].sa_handler) gOld[i] = cur;
        sigaction(kSignals[i], &sa, NULL);
    }
}

// A stack of its own for the handler, so a stack overflow can still be written down.
static void CLDAltStack(void) {
    static char *stack;
    if (stack) return;
    stack = malloc(64 * 1024);
    if (!stack) return;
    stack_t ss = { .ss_sp = stack, .ss_size = 64 * 1024, .ss_flags = 0 };
    sigaltstack(&ss, NULL);
}

#pragma mark - uncaught Objective-C exceptions

static void CLDOnException(NSException *e) {
    static _Atomic int depth = 0;
    if (atomic_fetch_add_explicit(&depth, 1, memory_order_acq_rel) != 0) {
        // Prevent infinite recursion if a chained crash SDK calls back into our handler.
        NSSetUncaughtExceptionHandler(NULL);
        return;
    }
    atomic_store_explicit(&gIn, 1, memory_order_release);   // writing state: prevents watcher race
    @try {
        int fd = CLDOpenNew("exception");
        if (fd >= 0) {
            NSMutableString *s = [NSMutableString stringWithUTF8String:gHead];
            [s appendFormat:@"exception %@: %@\n---- stack ----\n", e.name, e.reason];
            NSArray<NSNumber *> *addrs = e.callStackReturnAddresses;
            NSArray<NSString *> *syms = e.callStackSymbols;
            const char *utf8 = s.UTF8String;
            if (utf8) (void)write(fd, utf8, strlen(utf8));
            for (NSUInteger i = 0; i < addrs.count && i < 64; i++) CLDFrame(fd, addrs[i].unsignedLongValue);
            if (!addrs.count) for (NSString *l in syms) { CLDPut(fd, l.UTF8String); CLDPut(fd, "\n"); }
            CLDWriteTail(fd);
            close(fd);
        }
    } @catch (__unused NSException *x) {}
    atomic_store_explicit(&gWhen, (long)time(NULL), memory_order_release);
    atomic_store_explicit(&gReturned, 0, memory_order_release);
    atomic_store_explicit(&gIn, 2, memory_order_release);   // the abort() that follows is the same crash: no second file
    NSUncaughtExceptionHandler *prev = gPrevExc;
    NSSetUncaughtExceptionHandler(prev != CLDOnException ? prev : NULL);
    if (prev && prev != CLDOnException) prev(e);
}

static void CLDInstallException(void) {
    NSUncaughtExceptionHandler *cur = NSGetUncaughtExceptionHandler();
    if (cur == CLDOnException) return;
    gPrevExc = cur;
    NSSetUncaughtExceptionHandler(CLDOnException);
}

#pragma mark - reading them back

static NSString *CLDCrashDir(void) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    return caches ? [caches stringByAppendingPathComponent:@"meowtok-crashes"] : nil;
}
static NSArray<NSString *> *CLDCrashFiles(void) {
    NSString *dir = CLDCrashDir();
    NSArray *names = dir ? [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil] : nil;
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *n in names) if ([n hasPrefix:@"crash-"] && [n hasSuffix:@".txt"]) [out addObject:[dir stringByAppendingPathComponent:n]];
    // crash-<unix time>-…: newest first
    [out sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [b.lastPathComponent compare:a.lastPathComponent options:NSNumericSearch]; }];
    return out;
}

// The newest crash files as text (newest first), nil when there are none. Used by the log report.
NSString *CLDCrashReportText(NSUInteger maxFiles) {
    NSArray *files = CLDCrashFiles();
    if (!files.count) return nil;
    NSMutableString *r = [NSMutableString string];
    for (NSUInteger i = 0; i < files.count && i < maxFiles; i++) {
        NSString *t = [NSString stringWithContentsOfFile:files[i] encoding:NSUTF8StringEncoding error:nil];
        if (!t) {
            NSData *d = [NSData dataWithContentsOfFile:files[i]];
            t = d ? [[NSString alloc] initWithData:d encoding:NSISOLatin1StringEncoding] : nil;
        }
        if (t.length) [r appendFormat:@"== %@ ==\n%@\n", [files[i] lastPathComponent], t];
    }
    return r.length ? r : nil;
}

// A signal the app lived through (its runtime handled it) is no crash: its file goes, our handlers come back.
static void CLDWatchSurvivors(void) {
    static dispatch_source_t timer;
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), 10 * NSEC_PER_SEC, 2 * NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{
        // Only act once crash metadata is fully published (state == 2), never while handler is writing (state == 1).
        if (atomic_load_explicit(&gIn, memory_order_acquire) != 2) return;
        long ago = (long)time(NULL) - atomic_load_explicit(&gWhen, memory_order_acquire);
        if (!(atomic_load_explicit(&gReturned, memory_order_acquire) && ago >= 8) && ago < 40) return;
        if (gFile[0]) unlink(gFile);
        gFile[0] = 0;
        CLDLog(@"crash: a signal was handled by TikTok itself, the app lives on (not a crash)");
        atomic_store_explicit(&gReturned, 0, memory_order_release);
        atomic_store_explicit(&gIn, 0, memory_order_release);
        CLDInstallSignals(YES);
    });
    dispatch_resume(timer);
}

__attribute__((constructor)) static void CLDCrashCatchInit(void) {
    if (CLDModDisabled()) return;
    @autoreleasepool {
        NSString *dir = CLDCrashDir();
        if (!dir) return;
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        strlcpy(gDir, dir.fileSystemRepresentation, sizeof gDir);
        NSArray *files = CLDCrashFiles();
        for (NSUInteger i = 5; i < files.count; i++) [NSFileManager.defaultManager removeItemAtPath:files[i] error:nil];

        char model[64] = "?"; size_t len = sizeof model;
        sysctlbyname("hw.machine", model, &len, NULL, 0);
        NSDictionary *info = NSBundle.mainBundle.infoDictionary;
        NSString *head = [NSString stringWithFormat:@"MeowTok %@ (%d) · TikTok %@ · iOS %@ · %s\n", CLD_VERSION, CLD_BUILD,
                          info[@"CFBundleShortVersionString"] ?: @"?", NSProcessInfo.processInfo.operatingSystemVersionString, model];
        strlcpy(gHead, head.UTF8String ?: "MeowTok\n", sizeof gHead);

        // What the last run left behind: one line in this run's log.
        NSString *last = files.firstObject;
        NSDictionary *attrs = last ? [NSFileManager.defaultManager attributesOfItemAtPath:last error:nil] : nil;
        NSDate *when = attrs.fileModificationDate;
        NSDate *mark = [NSUserDefaults.standardUserDefaults objectForKey:@"cld.crash.seen"];
        if (when && (![mark isKindOfClass:NSDate.class] || [when compare:mark] == NSOrderedDescending)) {
            NSArray *lines = [[NSString stringWithContentsOfFile:last encoding:NSUTF8StringEncoding error:nil] componentsSeparatedByString:@"\n"];
            CLDLog(@"crash: the last run ended in a crash (%@): %@", last.lastPathComponent, lines.count > 1 ? lines[1] : @"?");
            [NSUserDefaults.standardUserDefaults setObject:when forKey:@"cld.crash.seen"];
        }
    }
    CLDAltStack();
    CLDInstallSignals(NO);
    CLDInstallException();
    // TikTok's own reporter sets its handlers up after launch; ours go on top of them then (and pass crashes on).
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDWatchSurvivors();
        if (atomic_load_explicit(&gIn, memory_order_acquire)) return;
        CLDInstallSignals(YES);
        CLDInstallException();
        CLDLog(@"crash: catcher ready");
    });
}
