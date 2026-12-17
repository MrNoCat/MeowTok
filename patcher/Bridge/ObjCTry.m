// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "ObjCTry.h"

NSString * _Nullable ct_try_objc(NS_NOESCAPE void (^block)(void)) {
    @try {
        if (block) {
            block();
        }
        return nil;
    } @catch (NSException *exception) {
        NSString *name = exception.name ?: @"NSException";
        NSString *reason = exception.reason ?: @"unknown";
        return [NSString stringWithFormat:@"%@: %@", name, reason];
    }
}

void ct_secure_zero(void * _Nullable ptr, size_t len) {
    if (!ptr || len == 0) return;
    volatile unsigned char *p = (volatile unsigned char *)ptr;
    while (len--) {
        *p++ = 0;
    }
    __asm__ __volatile__("" : : "r"(ptr) : "memory");
}
