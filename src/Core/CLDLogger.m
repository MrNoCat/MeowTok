// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDLogger.h"
#import <os/log.h>
#include <unistd.h>

static const NSUInteger kRingCap = 500;

// 2.1.30: the last lines also go to a plain byte ring, so the crash catcher (CLDCrashCatch.m) can write them out from a
// signal handler, where no Objective-C may run.
static char gTail[12288];
static size_t gTailPos;
static int gTailFull;
static void CLDTailPut(const char *s, size_t n) {
    const size_t cap = sizeof gTail;
    if (n >= cap) { s += n - (cap - 1); n = cap - 1; }
    size_t first = n < cap - gTailPos ? n : cap - gTailPos;
    memcpy(gTail + gTailPos, s, first);
    memcpy(gTail, s + first, n - first);
    if (gTailPos + n >= cap) gTailFull = 1;
    gTailPos = (gTailPos + n) % cap;
}
void CLDLogTailWrite(int fd) {
    if (gTailFull) write(fd, gTail + gTailPos, sizeof gTail - gTailPos);
    write(fd, gTail, gTailPos);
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
    dispatch_once(&once, ^{ f = [NSDateFormatter new]; f.dateFormat = @"HH:mm:ss.SSS"; });
    return f;
}

+ (void)log:(NSString *)format, ... {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    os_log(self.log_, "[meowtok] %{public}@", msg);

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
    @synchronized (ring) { [ring removeAllObjects]; }
}

@end
