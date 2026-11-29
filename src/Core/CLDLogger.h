// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDLogger — single logging entry point for the whole mod.
// Lines also go to an in-memory ring (last 500) so the user can copy them
// from the mod menu during development (Дополнительно → Логи).
#import <Foundation/Foundation.h>

#define CLDLog(fmt, ...)  [CLDLogger log:(fmt), ##__VA_ARGS__]

@interface CLDLogger : NSObject
+ (void)log:(NSString *)format, ... NS_FORMAT_FUNCTION(1,2);
+ (NSString *)dump;   // ring contents, oldest first, one line per entry
+ (void)clear;
@end
