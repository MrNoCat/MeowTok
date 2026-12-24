// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.7 (owner: «если в видео есть отметка кого-либо и ты нажимаешь на неё, то она мгновенно закрывается»). A tap on a
// mention sticker (TTKMentionStickerDisplayHandler -handleTapAtPoint:) builds a TTKStickerDisplayToolTipConfig (auto
// dismiss + stay time, decided by TikTok's experiment fixMentionTooltipAutoDismiss) and shows it through
// TTKStickerDisplayBubbleManager. The tooltip went away at once. Two guards:
//   • an auto-dismissing tooltip stays at least 6 s;
//   • a dismiss that comes within half a second of the tooltip showing (the very tap that opened it reaching the
//     «tap outside» and play-state paths) is not done; a new video (-reset) or a later tap closes it as usual.
// The first few blocked dismisses are logged with their callers, so a log shows where they came from.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDLogger.h"

static __weak id gShownBy;
static CFTimeInterval gShownAt;

static BOOL CLDBubbleTooEarly(id mgr, NSString *what) {
    if (mgr != gShownBy || CACurrentMediaTime() - gShownAt > 0.5) return NO;
    static int n;
    if (n++ < 4) {
        NSArray *st = [NSThread callStackSymbols];
        NSRange r = NSMakeRange(2, MIN((NSUInteger)6, st.count > 2 ? st.count - 2 : 0));
        CLDLog(@"sticker bubble: %@ %.2f s after showing — kept open (%@)", what, CACurrentMediaTime() - gShownAt,
               [[st subarrayWithRange:r] componentsJoinedByString:@" | "]);
    }
    return YES;
}

%hook TTKStickerDisplayBubbleManager
- (void)showToolTipWithConfig:(id)config {
    @try {
        Class tip = objc_getClass("TTKStickerDisplayToolTipConfig");
        if (tip && [config isKindOfClass:tip]) {
            BOOL autoDismiss = [[config valueForKey:@"autoDismiss"] boolValue];
            double stay = [[config valueForKey:@"stayTime"] doubleValue];
            static int n; if (n++ < 3) CLDLog(@"sticker bubble: autoDismiss=%d stay=%.1f s", autoDismiss, stay);
            if (autoDismiss && stay < 6) [config setValue:@6.0 forKey:@"stayTime"];
        }
    } @catch (__unused NSException *e) {}
    // Clear previous guard before %orig so switching mention stickers can dismiss the prior bubble cleanly.
    if (gShownBy == self) gShownBy = nil;
    %orig;
    gShownBy = self;
    gShownAt = CACurrentMediaTime();
}
- (void)dismissBubble {
    if (CLDBubbleTooEarly(self, @"dismiss")) return;
    %orig;
}
- (void)dismissBubbleWithResumePlay:(BOOL)resume {
    if (CLDBubbleTooEarly(self, @"dismiss+play")) return;
    %orig;
}
- (void)reset {
    if (gShownBy == self) gShownBy = nil;
    %orig;
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    Class c = objc_getClass("TTKStickerDisplayBubbleManager");
    if (!c) return;
    for (NSString *s in @[@"showToolTipWithConfig:", @"dismissBubble", @"dismissBubbleWithResumePlay:", @"reset"])
        if (!class_getInstanceMethod(c, NSSelectorFromString(s))) return;
    %init;
}
