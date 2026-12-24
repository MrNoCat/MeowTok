// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// 2.1.7 (owner: «во входящих сверху нажимаешь на чью-то историю, а открывается первая в списке, а не та, которую ты
// выбрал»). The story row of the inbox is TikTok's skylight: a tap on a cell (TTKInboxSkylightStoryCell, -didTapNode:
// context:) reaches -[TTKInboxSkylightStoryComponent didSelectItemWithModel:atIndex:bizIndex:], and the story viewer
// opens at that index. Here the tapped cell is remembered, and when the model or the indexes that reach the component
// do not belong to that cell, the component is called with the cell's own model and the indexes TikTok itself finds
// for it (-p_viewIndexForSkylightModel:, -p_bizIndexForSkylightModel:). Every tap is written to the log either way,
// so a log shows what TikTok was given.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDLogger.h"

static __weak UIView *gTappedCell;
static CFAbsoluteTime gTappedAt;

static id CLDSkyKV(id o, NSString *k) {
    return o ? CLDSafeKV(o, k) : nil;
}

// TikTok's own lookup of a model's index; -1 when it has none or its signature is not the expected one.
static NSInteger CLDSkyIndex(id component, NSString *selName, id model) {
    SEL s = NSSelectorFromString(selName);
    if (!model || ![component respondsToSelector:s]) return -1;
    NSMethodSignature *sig = [component methodSignatureForSelector:s];
    if (!sig || sig.numberOfArguments != 3) return -1;
    const char *argT = [sig getArgumentTypeAtIndex:2];
    const char *retT = sig.methodReturnType;
    if (!argT || argT[0] != '@' || !retT || retT[0] == '\0') return -1;
    char r = retT[0];
    long long v = -1;
    @try {
        if (r == 'q' || r == 'Q' || r == 'l' || r == 'L') {
            v = ((long long (*)(id, SEL, id))objc_msgSend)(component, s, model);
        } else if (r == 'i') {
            v = ((int (*)(id, SEL, id))objc_msgSend)(component, s, model);
        } else if (r == 'I') {
            v = ((unsigned int (*)(id, SEL, id))objc_msgSend)(component, s, model);
        } else {
            return -1;
        }
    } @catch (__unused NSException *e) { return -1; }
    return v >= 0 && v < 100000 ? (NSInteger)v : -1;
}

static NSString *CLDSkyWho(id model) {
    id user = CLDSkyKV(model, @"user") ?: CLDSkyKV(model, @"author");
    NSString *n = CLDSkyKV(user, @"uniqueID") ?: CLDSkyKV(user, @"nickname");
    return [n isKindOfClass:NSString.class] ? n : (model ? NSStringFromClass([model class]) : @"nil");
}

%hook TTKInboxSkylightStoryCell
- (void)didTapNode:(id)node context:(id)context {
    gTappedCell = (UIView *)self;
    gTappedAt = CFAbsoluteTimeGetCurrent();
    %orig;
}
%end

%hook TTKInboxSkylightStoryComponent
- (void)didSelectItemWithModel:(id)model atIndex:(NSInteger)index bizIndex:(NSInteger)bizIndex {
    UIView *cell = gTappedCell;
    BOOL fresh = cell && CFAbsoluteTimeGetCurrent() - gTappedAt < 1.0;
    gTappedCell = nil;
    id cellModel = fresh ? CLDSkyKV(cell, @"inboxModel") : nil;
    NSNumber *cellIndex = fresh ? CLDSkyKV(cell, @"cellIndex") : nil;
    id use = cellModel ?: model;
    NSInteger vi = CLDSkyIndex(self, @"p_viewIndexForSkylightModel:", use);
    NSInteger bi = CLDSkyIndex(self, @"p_bizIndexForSkylightModel:", use);
    BOOL swapModel = cellModel && cellModel != model;
    BOOL fixIndex = (vi >= 0 && vi != index) || (bi >= 0 && bi != bizIndex);
    static int logged;
    if (logged++ < 30)
        CLDLog(@"skylight tap: given %@ #%ld/%ld · cell %@ #%@ · TikTok finds #%ld/%ld%@",
               CLDSkyWho(model), (long)index, (long)bizIndex, cellModel ? CLDSkyWho(cellModel) : @"-", cellIndex ?: @"-",
               (long)vi, (long)bi, swapModel || fixIndex ? @" → corrected" : @"");
    if (swapModel || fixIndex) {
        %orig(use, vi >= 0 ? vi : index, bi >= 0 ? bi : bizIndex);
        return;
    }
    %orig;
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    Class cell = objc_getClass("TTKInboxSkylightStoryCell"), comp = objc_getClass("TTKInboxSkylightStoryComponent");
    if (!cell || !comp) return;
    Method sel = class_getInstanceMethod(comp, NSSelectorFromString(@"didSelectItemWithModel:atIndex:bizIndex:"));
    if (!class_getInstanceMethod(cell, NSSelectorFromString(@"didTapNode:context:")) || !sel ||
        method_getNumberOfArguments(sel) != 5) return;
    // Only when both indexes really are 64-bit integers matching NSInteger on arm64 (guarding against t[0] == '\0' and 32-bit int).
    for (unsigned i = 3; i <= 4; i++) {
        char t[16] = {0};
        method_getArgumentType(sel, i, t, sizeof t);
        if (t[0] == '\0' || !strchr("qQlL", t[0])) { CLDLog(@"skylight tap: index type %s, fix off", t); return; }
    }
    %init;
}
