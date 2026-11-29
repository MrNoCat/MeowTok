// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «MeowTok для Safari» (2.1.8): the native side of the Safari web extension that opens tiktok.com links in MeowTok.
// Everything happens in web/content.js (a tiktok.com page → meowtok://open?url=…, handled by the mod in
// Features/Links/CLDSafariLinks.x). The extension sends the app no messages, so every request is simply answered.
#import <Foundation/Foundation.h>

@interface MWTSafariHandler : NSObject <NSExtensionRequestHandling>
@end

@implementation MWTSafariHandler
- (void)beginRequestWithExtensionContext:(NSExtensionContext *)context {
    [context completeRequestReturningItems:@[] completionHandler:nil];
}
@end
