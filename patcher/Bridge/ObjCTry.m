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
