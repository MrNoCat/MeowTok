// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Без фона» for a custom badge picture (0.77): Apple's subject lifting, on the phone.
// VNGenerateForegroundInstanceMaskRequest (Vision, iOS 17+) is public API but newer than the iOS 16.5
// SDK the mod builds with, so it is reached at run time by its documented class and selectors:
//   -[VNImageRequestHandler performRequests:error:] → results.firstObject (VNInstanceMaskObservation)
//   -allInstances, -generateMaskedImageOfInstances:fromRequestHandler:croppedToInstancesExtent:error:
// The result is the subject on a transparent background, cropped to it. nil when Vision finds nothing
// (or on iOS < 17, where the menu does not offer it).
#import <UIKit/UIKit.h>
#import <Vision/Vision.h>
#import <CoreImage/CoreImage.h>
#import <objc/message.h>
#import "CLDLogger.h"

UIImage *CLDLiftSubject(UIImage *img) {
    Class req = NSClassFromString(@"VNGenerateForegroundInstanceMaskRequest");
    if (!req || !img) return nil;
    CVPixelBufferRef pb = NULL;
    CGImageRef cg = NULL;
    @try {
        // Upright pixels first (photos carry an orientation flag), preserving Retina scale up to 2048 px max dimension.
        CGFloat pxW = img.size.width * img.scale;
        CGFloat pxH = img.size.height * img.scale;
        CGFloat maxDim = MAX(pxW, pxH);
        CGFloat scale = (maxDim > 2048.0) ? (2048.0 / maxDim) * img.scale : img.scale;
        UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
        f.scale = MAX(1.0, scale);
        f.opaque = NO;
        UIImage *up = [[[UIGraphicsImageRenderer alloc] initWithSize:img.size format:f] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
            [img drawInRect:CGRectMake(0, 0, img.size.width, img.size.height)];
        }];
        if (!up.CGImage) return nil;
        VNImageRequestHandler *h = [[VNImageRequestHandler alloc] initWithCGImage:up.CGImage options:@{}];
        VNRequest *r = [req new];
        NSError *e = nil;
        if (![h performRequests:@[r] error:&e]) { CLDLog(@"lift: perform failed — %@", e.localizedDescription); return nil; }
        id obs = r.results.firstObject;
        SEL allSel = NSSelectorFromString(@"allInstances");
        SEL gen = NSSelectorFromString(@"generateMaskedImageOfInstances:fromRequestHandler:croppedToInstancesExtent:error:");
        if (!obs || ![obs respondsToSelector:allSel] || ![obs respondsToSelector:gen]) { CLDLog(@"lift: no subject"); return nil; }
        NSIndexSet *all = ((NSIndexSet *(*)(id, SEL))objc_msgSend)(obs, allSel);
        if (!all.count) return nil;
        pb = ((CVPixelBufferRef (*)(id, SEL, id, id, BOOL, NSError **))objc_msgSend)(obs, gen, all, h, YES, &e);
        if (!pb) { CLDLog(@"lift: mask failed — %@", e.localizedDescription); return nil; }
        CIImage *ci = [CIImage imageWithCVPixelBuffer:pb];
        CIContext *ctx = [CIContext contextWithOptions:nil];
        cg = [ctx createCGImage:ci fromRect:ci.extent];
        if (!cg) return nil;
        UIImage *out = [UIImage imageWithCGImage:cg];
        CLDLog(@"lift: subject %.0fx%.0f from %.0fx%.0f", out.size.width, out.size.height, img.size.width, img.size.height);
        return out;
    } @catch (NSException *x) {
        CLDLog(@"lift: %@", x.reason);
        return nil;
    } @finally {
        if (cg) CGImageRelease(cg);
        if (pb) CVPixelBufferRelease(pb);
    }
}
