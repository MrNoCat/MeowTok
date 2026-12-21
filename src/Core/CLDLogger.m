// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDLogger.h"
#import <os/log.h>
#include <stdatomic.h>
#include <unistd.h>

static const NSUInteger kRingCap = 500;

// 2.1.30: the last lines also go to a plain byte ring, so the crash catcher (CLDCrashCatch.m) can write them out from a
// signal handler, where no Objective-C may run.
static char gTail[12288];
static _Atomic size_t gTailPos = 0;
static _Atomic int gTailFull = 0;
static void CLDTailPut(const char *s, size_t n) {
    const size_t cap = sizeof gTail;
    if (n >= cap) { s += n - (cap - 1); n = cap - 1; }
    size_t pos = atomic_load_explicit(&gTailPos, memory_order_relaxed);
    size_t first = n < cap - pos ? n : cap - pos;
    memcpy(gTail + pos, s, first);
    memcpy(gTail, s + first, n - first);
    if (pos + n >= cap) atomic_store_explicit(&gTailFull, 1, memory_order_release);
    atomic_store_explicit(&gTailPos, (pos + n) % cap, memory_order_release);
}
void CLDLogTailWrite(int fd) {
    size_t pos = atomic_load_explicit(&gTailPos, memory_order_acquire);
    int full = atomic_load_explicit(&gTailFull, memory_order_acquire);
    if (pos > sizeof gTail) pos = 0;
    if (full && pos < sizeof gTail) (void)write(fd, gTail + pos, sizeof gTail - pos);
    if (pos > 0) (void)write(fd, gTail, pos);
}

@implementation CLDLogger

+ (os_log_t)log_ {
    static os_log_t l;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ l = os_log_create("com.claudetok.ios", "mod"); });
    return l;
}

+ (NSMutableArray<NSString *> *)ring_ {
    static NSMutableArray *r;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ r = [NSMutableArray arrayWithCapacity:kRingCap]; });
    return r;
}

+ (NSDateFormatter *)stamp_ {
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [NSDateFormatter new];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        f.dateFormat = @"HH:mm:ss.SSS";
    });
    return f;
}

+ (void)log:(NSString *)format, ... {
    if (!format) return;
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    os_log(self.log_, "[meowtok] %{private}@", msg);

    NSMutableArray *ring = self.ring_;
    @synchronized (ring) {
        // NSDateFormatter is thread-safe on iOS 7+; the lock only guards the array.
        NSString *line = [NSString stringWithFormat:@"%@ %@", [self.stamp_ stringFromDate:NSDate.date], msg];
        [ring addObject:line];
        const char *c = line.UTF8String;
        if (c) { CLDTailPut(c, strlen(c)); CLDTailPut("\n", 1); }
        if (ring.count > kRingCap) [ring removeObjectsInRange:NSMakeRange(0, ring.count - kRingCap)];
    }
}

+ (NSString *)dump {
    NSMutableArray *ring = self.ring_;
    @synchronized (ring) { return [ring componentsJoinedByString:@"\n"]; }
}

+ (void)clear {
    NSMutableArray *ring = self.ring_;
    @synchronized (ring) {
        [ring removeAllObjects];
        atomic_store_explicit(&gTailFull, 0, memory_order_release);
        atomic_store_explicit(&gTailPos, 0, memory_order_release);
        memset(gTail, 0, sizeof gTail);
    }
}

@end
