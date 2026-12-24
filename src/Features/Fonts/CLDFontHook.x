// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Global font — scales text fonts and optionally restyles them (rounded / serif /
// mono via UIFontDescriptorSystemDesign, or a font the user imported).
//
// Gated by feature.globalFont, OFF by default: a global font change is
// invasive and can shift TikTok's own layout, so the user opts in.
// Settings are cached in statics and refreshed on CLDSettingsDidChange,
// so the hot path (every font creation) never touches NSUserDefaults.
//
// TikTok builds most text through its TUX category (UIFont+DanceUI), which ends in
// fontWithName:size: / fontWithDescriptor:size: on the bundled TikTok Sans/Display/Text
// faces — so those are hooked next to the system-font constructors. Every hook takes
// the font UIKit would have returned and adjusts it in one place (CLDAdjust).
// Only text faces are touched; icon fonts (icomoon, iconfont, emoji…) keep their size.
//
// Scaled sizes carry a +0.003 pt marker: a font whose size ends in it is already ours,
// so re-creating it from its own size (the common "bold variant of this font" pattern)
// doesn't scale it twice.
//
// Settings are read ONCE at launch. Flipping fonts mid-session made TikTok hang:
// its cached text layouts and the fonts its views re-apply in layoutSubviews
// disagreed, so views kept invalidating each other. A change asks for a restart
// (Settings → «Перезагрузить»).
//
// Text that never passes a font constructor (comments: pre-measured YYTextLayouts,
// attributed strings built off-thread) is re-fonted where it is consumed:
// YYTextLayout creation and UILabel / UITextView / UITextField setters.
#import <UIKit/UIKit.h>
#import <CoreText/CoreText.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDFiles.h"
#import "CLDRebind.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDFontHook.h"

static BOOL    gEnabled = NO;
static CGFloat gScale   = 1.0;
static int     gFamily  = 0;          // 0 system, 1 rounded, 2 serif, 3 mono, 4 imported
static __thread BOOL gReentrant = NO; // our own font calls below must not be adjusted again
// Imported font's PostScript name. Read from any thread, so the string is owned by
// gRegistered (which never drops entries) and this pointer never dangles.
static __unsafe_unretained NSString *gCustomName;
static __unsafe_unretained NSString *gCustomFamily;               // its family (owned by gFamilies)
static NSMutableDictionary<NSString *, NSString *> *gRegistered; // file → PostScript name
static NSMutableDictionary<NSString *, NSString *> *gFamilies;   // file → family name

static BOOL CLDIsScaled(CGFloat size) { return lround(size * 1000.0) % 10 == 3; }

NSString *CLDEmojiFontNameIfLoaded(void);

static BOOL CLDIsTextFont(UIFont *f) {
    // Denylist, not allowlist: adjust every face EXCEPT glyph/icon fonts, so text the
    // app renders with a differently-named font (e.g. comments) is covered too.
    // Scaling an icon font would resize the app's own icons, so those are skipped.
    static NSArray<NSString *> *iconMarks;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 0.74 (owner's log: «emoji font: blobmoji → EuclidCircularA-Medium … made EuclidCircularA-Medium
        // instead of Blobmoji — not used»): «Blobmoji» has no «emoji» in it, so the global font took it
        // for text and swapped it for the imported face. «moji» covers Blob/Tw/Open/Noto…moji.
        iconMarks = @[@"icon", @"icomoon", @"iconfont", @"emoji", @"moji", @"glyph",
                      @"material", @"awesome", @"symbol", @"webfont"];
    });
    NSString *name = f.fontName.lowercaseString;
    if (!name.length) return NO;
    NSString *emoji = CLDEmojiFontNameIfLoaded();
    if (emoji && [f.fontName isEqualToString:emoji]) return NO;   // the chosen emoji font, whatever its name
    for (NSString *m in iconMarks) if ([name containsString:m]) return NO;
    return YES;
}

// 2.1.10 (owner: «тонкий шрифт ника в комментариях»): TikTok's comment faces are variable fonts («TikTok…VF-SemiBold»);
// their weight trait reads as the default instance (regular), so the nickname came out in the regular, thin face of
// the chosen font. The weight is the strongest of: the trait, the font's «wght» axis, the face's name.
static CGFloat CLDWeightOf(UIFont *f) {
    NSDictionary *traits = CFBridgingRelease(CTFontCopyTraits((__bridge CTFontRef)f));
    NSNumber *w = traits[(__bridge NSString *)kCTFontWeightTrait];
    CGFloat weight = w ? w.doubleValue : UIFontWeightRegular;
    NSDictionary *var = CFBridgingRelease(CTFontCopyVariation((__bridge CTFontRef)f));
    for (id k in var) {
        if (![k respondsToSelector:@selector(unsignedIntValue)] || [k unsignedIntValue] != 0x77676874) continue;   // 'wght'
        double v = [var[k] doubleValue];
        CGFloat m = v >= 850 ? UIFontWeightBlack : v >= 750 ? UIFontWeightHeavy : v >= 650 ? UIFontWeightBold
                  : v >= 550 ? UIFontWeightSemibold : v >= 450 ? UIFontWeightMedium : v >= 350 ? UIFontWeightRegular : UIFontWeightLight;
        weight = MAX(weight, m);
    }
    NSString *n = f.fontName.lowercaseString;
    if ([n containsString:@"black"] || [n containsString:@"heavy"]) weight = MAX(weight, UIFontWeightHeavy);
    else if ([n containsString:@"semibold"] || [n containsString:@"demibold"]) weight = MAX(weight, UIFontWeightSemibold);
    else if ([n containsString:@"bold"]) weight = MAX(weight, UIFontWeightBold);
    else if ([n containsString:@"medium"]) weight = MAX(weight, UIFontWeightMedium);
    return weight;
}

static UIFont *CLDRestyle(UIFont *f, CGFloat size) {
    if (gFamily == 0) return f;
    CGFloat weight = CLDWeightOf(f);
    if (gFamily == 4) {
        UIFont *c = gCustomName ? [UIFont fontWithName:gCustomName size:size] : nil;
        if (c && weight >= UIFontWeightSemibold) {
            UIFontDescriptor *bd = [c.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold];
            UIFont *b = bd ? [UIFont fontWithDescriptor:bd size:size] : nil;
            if ([b.familyName isEqualToString:c.familyName]) c = b;   // a single-face file stays regular
        }
        return c ?: f;
    }
    UIFontDescriptorSystemDesign design = gFamily == 1 ? UIFontDescriptorSystemDesignRounded
                                        : gFamily == 2 ? UIFontDescriptorSystemDesignSerif
                                                       : UIFontDescriptorSystemDesignMonospaced;
    UIFontDescriptor *d = [[UIFont systemFontOfSize:size weight:weight].fontDescriptor fontDescriptorWithDesign:design];
    UIFont *out = d ? [UIFont fontWithDescriptor:d size:size] : nil;
    return out ?: f;
}

// Already in the chosen family (so only the size may still need scaling).
static BOOL CLDIsOurFace(UIFont *f) {
    if (gFamily == 0) return YES;
    if (gFamily == 4) return gCustomFamily && [f.familyName isEqualToString:gCustomFamily];
    return [f.fontName hasPrefix:@"."];   // rounded / serif / mono: system faces
}

static UIFont *CLDAdjust(UIFont *f) {
    if (!gEnabled || gReentrant || ![f isKindOfClass:UIFont.class]) return f;
    CGFloat size = f.pointSize;
    // A scaled size is ours — but TikTok builds its comment face (TikTok…VF-SemiBold) AT the
    // size of a font we already scaled, so that face still gets the family (not the scale).
    // When gScale == 1.0, our custom face (e.g. Nunito with emoji cascade list) has no +0.003 scale marker —
    // return f untouched so emoji cascade descriptors are never stripped!
    BOOL scaled = CLDIsScaled(size);
    if (size <= 0 || ((scaled || gScale == 1.0) && CLDIsOurFace(f))) return f;
    // Every font creation and every text set lands here: the result per (face, size) is
    // cached (settings are fixed for the session, so an entry never goes stale).
    static NSCache<NSString *, UIFont *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 512; });
    NSString *key = [NSString stringWithFormat:@"%@|%.3f", f.fontName, size];
    // A variable face has one name for all its weights: the weight is part of the key, or a regular comment font cached
    // first gave every nickname of that face its thin result.
    if ([f.fontName rangeOfString:@"VF"].location != NSNotFound || [f.fontName.lowercaseString containsString:@"variable"])
        key = [key stringByAppendingFormat:@"|%.2f", CLDWeightOf(f)];
    UIFont *hit = [cache objectForKey:key];
    if (hit) return hit;
    if (!CLDIsTextFont(f)) return f;
    gReentrant = YES;
    UIFont *out = nil;
    @try {
        if (gScale != 1.0 && !scaled) {
            size = round(size * gScale * 100.0) / 100.0 + 0.003;
            f = [f fontWithSize:size] ?: f;
        }
        out = CLDRestyle(f, size);
    } @finally {
        gReentrant = NO;
    }
    if (out) [cache setObject:out forKey:key];
    return out ?: f;
}

// 0.84: the global font for any face (the typing animation copies letters before a label hook ran).
UIFont *CLDFontAdjusted(UIFont *f) { return CLDAdjust(f); }

UIFont *CLDModFont(CGFloat size, UIFontWeight weight) {
    if (!gEnabled) return nil;
    BOOL was = gReentrant;
    gReentrant = YES;   // build from the plain system font, then adjust exactly once
    UIFont *base = [UIFont systemFontOfSize:size weight:weight];
    gReentrant = was;
    return CLDAdjust(base);
}

// Registers Documents/meowtok/fonts/<file> for this process; returns its PostScript name.
static NSString *CLDRegisterCustomFont(NSString *file) {
    if (![file isKindOfClass:NSString.class] || !file.length) return nil;
    if (!gRegistered) gRegistered = [NSMutableDictionary dictionary];
    NSString *name = gRegistered[file];
    if (name) return name;
    NSString *path = [CLDFilesDir(@"fonts").path stringByAppendingPathComponent:file.lastPathComponent];
    NSURL *url = [NSURL fileURLWithPath:path];
    NSArray *descs = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url));
    if (descs.count)
        name = CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)descs.firstObject, kCTFontNameAttribute));
    if (!name) { CLDLog(@"Font: can't read %@", file); return nil; }
    // A face without Cyrillic only changes Latin text: iOS draws Russian text with the
    // system fallback font — which looks exactly like "the font doesn't apply" (comments).
    NSCharacterSet *cs = CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)descs.firstObject,
                                                                         kCTFontCharacterSetAttribute));
    BOOL cyr = [cs isKindOfClass:NSCharacterSet.class] && [cs characterIsMember:0x0430] && [cs characterIsMember:0x044F];
    CLDLog(@"Font: %@ has Cyrillic: %@", name, cyr ? @"yes" : @"NO — Russian text falls back to the system font");
    if ([CLDSettings.shared boolForKey:@"font.customCyrillic"] != cyr) [CLDSettings.shared setBool:cyr forKey:@"font.customCyrillic"];
    CFErrorRef err = NULL;
    if (!CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, &err)) {
        NSError *e = CFBridgingRelease(err);
        if (e.code != kCTFontManagerErrorAlreadyRegistered) {
            CLDLog(@"Font: register %@ failed: %@", file, e);
            return nil;
        }
    }
    gRegistered[file] = name;
    NSString *fam = CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)descs.firstObject, kCTFontFamilyNameAttribute));
    if (!gFamilies) gFamilies = [NSMutableDictionary dictionary];
    if ([fam isKindOfClass:NSString.class]) gFamilies[file] = fam;
    CLDLog(@"Font: imported %@ (%@)", name, file);
    return name;
}

// 2.1.16 (owner: «сделай по умолчанию в приложении во всём шрифт Nunito»): Nunito (SIL OFL 1.1, its licence lies next to
// it in the app) ships with the mod. Once per install it becomes the app-wide font, as an imported font would; any
// other font can be chosen afterwards as before.
static void CLDNunitoByDefault(CLDSettings *s) {
    if ([s boolForKey:@"font.nunitoDefault"]) return;
    NSString *src = [NSBundle.mainBundle pathForResource:@"cld_nunito" ofType:@"ttf"];
    if (!src) return;
    [s setBool:YES forKey:@"font.nunitoDefault"];   // first: the setters below call back into this refresh
    NSString *dst = [CLDFilesDir(@"fonts").path stringByAppendingPathComponent:@"Nunito.ttf"];
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm fileExistsAtPath:dst]) {
        [fm createDirectoryAtPath:dst.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        if (![fm copyItemAtPath:src toPath:dst error:nil]) return;
    }
    [s setObject:@"Nunito.ttf" forKey:@"font.custom"];
    [s setInteger:4 forKey:@"font.family"];
    [s setBool:YES forKey:@"feature.globalFont"];
    CLDLog(@"Font: Nunito set as the app-wide font");
}

void CLDFontHookRefresh(void) {
    CLDSettings *s = CLDSettings.shared;
    CLDNunitoByDefault(s);
    NSInteger pct = [s integerForKey:@"font.scalePct"];
    if (pct < 50 || pct > 200) pct = 100;   // clamp to a sane range
    int family = (int)[s integerForKey:@"font.family"];
    if (family < 0 || family > 4) family = 0;
    if (family == 4) {
        gCustomName = CLDRegisterCustomFont([s objectForKey:@"font.custom"]);
        gCustomFamily = gCustomName ? gFamilies[[s objectForKey:@"font.custom"]] : nil;
        if (!gCustomName) family = 0;
    }
    gScale   = pct / 100.0;
    gFamily  = family;
    gEnabled = [s boolForKey:@"feature.globalFont"];
}

// MARK: - TikTok's own UIFont factories (+tux_…, +_tux_…, +tuxui_…, +Ugen_…)
//
// Comments and other TUX text get their fonts from these class methods, some of
// which build variable-font copies through CoreText and never pass the hooked UIKit
// constructors. Every such method that returns an object is wrapped and its result
// goes through CLDAdjust (non-fonts pass through untouched).
//
// One wrapper serves all signatures: on arm64 integer/pointer args travel in x2…x7
// and floating args in d0…d7 independently of their order, so taking 6 integer and
// 8 floating slots and handing them back unchanged forwards any method whose args
// fit in registers. Methods with struct / stack args are not wrapped (checked from
// the type encoding). shortcut: arm64-only register forwarding; on another ABI skip.
// SEL → original IMP. Filled once at load, then only read (from any thread).
#define CLD_TUX_MAX 96
static SEL gTuxSel[CLD_TUX_MAX];
static IMP gTuxImp[CLD_TUX_MAX];
static unsigned gTuxCount = 0;
typedef id (*CLDRegFn)(id, SEL, long, long, long, long, long, long,
                       double, double, double, double, double, double, double, double);

static id CLDTuxWrap(id self, SEL _cmd, long a, long b, long c, long d, long e, long f,
                     double d0, double d1, double d2, double d3, double d4, double d5, double d6, double d7) {
    CLDRegFn orig = NULL;
    for (unsigned i = 0; i < gTuxCount; i++) if (gTuxSel[i] == _cmd) { orig = (CLDRegFn)gTuxImp[i]; break; }
    if (!orig) return nil;
    id r = orig(self, _cmd, a, b, c, d, e, f, d0, d1, d2, d3, d4, d5, d6, d7);
    return CLDAdjust(r);
}

// YES when every argument fits the register forwarding above.
static BOOL CLDRegisterForwardable(Method m) {
    char ret[64] = {0};
    method_getReturnType(m, ret, sizeof ret);
    if (ret[0] != '@') return NO;
    unsigned n = method_getNumberOfArguments(m), ints = 0, fps = 0;
    for (unsigned i = 2; i < n; i++) {
        char t[64] = {0};
        method_getArgumentType(m, i, t, sizeof t);
        const char *p = t;
        while (*p == 'r' || *p == 'n' || *p == 'N' || *p == 'o' || *p == 'O' || *p == 'R' || *p == 'V') p++;   // qualifiers
        switch (*p) {
            case 'd': case 'f': fps++; break;
            case '@': case '#': case ':': case '*': case '^':
            case 'q': case 'Q': case 'l': case 'L': case 'i': case 'I':
            case 's': case 'S': case 'c': case 'C': case 'B': ints++; break;
            default: return NO;   // struct, union, array, block-by-value…
        }
    }
    return ints <= 6 && fps <= 8;
}

static void CLDInstallTuxHooks(void) {
#if defined(__arm64__)
    Class meta = object_getClass(UIFont.class);
    unsigned count = 0;
    Method *list = class_copyMethodList(meta, &count);
    unsigned wrapped = 0;
    for (unsigned i = 0; i < count; i++) {
        NSString *name = NSStringFromSelector(method_getName(list[i]));
        if (!([name hasPrefix:@"tux_"] || [name hasPrefix:@"_tux_"] || [name hasPrefix:@"tuxui_"] || [name hasPrefix:@"Ugen_"])) continue;
        if ([name containsString:@"Attributes"] || [name containsString:@"configurationFrom"]) continue;   // dicts / configs
        if (!CLDRegisterForwardable(list[i]) || gTuxCount >= CLD_TUX_MAX) continue;
        // Record the original BEFORE swapping, so a call racing the install finds it.
        gTuxSel[gTuxCount] = method_getName(list[i]);
        gTuxImp[gTuxCount] = method_getImplementation(list[i]);
        gTuxCount++;
        method_setImplementation(list[i], (IMP)CLDTuxWrap);
        wrapped++;
    }
    free(list);
    CLDLog(@"Font: wrapped %u TikTok font factories", wrapped);
#endif
}

// MARK: - CoreText fonts created by TikTok's own code
//
// Comment text (YYLabel + Swift text measuring) builds CTFonts directly, which no UIFont
// hook sees. The CTFontCreate* calls made FROM TikTok's binaries are re-pointed at the
// wrappers below (CLDRebind: their import slots only, nothing in the shared cache),
// and each result goes through CLDAdjust — UIFont and CTFont are toll-free bridged.
// Installed only when the global font is on at launch (a change applies after a
// relaunch anyway), so the default configuration never touches these pointers.
static CTFontRef (*gCTWithName)(CFStringRef, CGFloat, const CGAffineTransform *);
static CTFontRef (*gCTWithNameOpt)(CFStringRef, CGFloat, const CGAffineTransform *, CTFontOptions);
static CTFontRef (*gCTWithDesc)(CTFontDescriptorRef, CGFloat, const CGAffineTransform *);
static CTFontRef (*gCTWithDescOpt)(CTFontDescriptorRef, CGFloat, const CGAffineTransform *, CTFontOptions);
static CTFontRef (*gCTCopyAttrs)(CTFontRef, CGFloat, const CGAffineTransform *, CTFontDescriptorRef);

UIFont *CLDEmojiApply(UIFont *f);
BOOL CLDEmojiActive(void);

// Takes ownership of `f` (+1) and returns a +1 font. The global font (when on) and the emoji
// font (0.61: when chosen — every CoreText font TikTok makes gets it too).
static CTFontRef CLDAdjustCT(CTFontRef f) {
    if (!f || gReentrant) return f;
    UIFont *in = (__bridge UIFont *)f;
    UIFont *out = gEnabled ? CLDAdjust(in) : in;
    out = CLDEmojiApply(out);
    if (!out || out == in) return f;
    CTFontRef r = (CTFontRef)CFBridgingRetain(out);
    CFRelease(f);
    return r;
}

static CTFontRef cld_CTFontCreateWithName(CFStringRef n, CGFloat s, const CGAffineTransform *m) {
    return CLDAdjustCT(gCTWithName(n, s, m));
}
static CTFontRef cld_CTFontCreateWithNameAndOptions(CFStringRef n, CGFloat s, const CGAffineTransform *m, CTFontOptions o) {
    return CLDAdjustCT(gCTWithNameOpt(n, s, m, o));
}
static CTFontRef cld_CTFontCreateWithFontDescriptor(CTFontDescriptorRef d, CGFloat s, const CGAffineTransform *m) {
    return CLDAdjustCT(gCTWithDesc(d, s, m));
}
static CTFontRef cld_CTFontCreateWithFontDescriptorAndOptions(CTFontDescriptorRef d, CGFloat s, const CGAffineTransform *m, CTFontOptions o) {
    return CLDAdjustCT(gCTWithDescOpt(d, s, m, o));
}
static CTFontRef cld_CTFontCreateCopyWithAttributes(CTFontRef f, CGFloat s, const CGAffineTransform *m, CTFontDescriptorRef a) {
    return CLDAdjustCT(gCTCopyAttrs(f, s, m, a));
}

static void CLDInstallCoreTextRebinds(void) {
    if (!gEnabled && !CLDEmojiActive()) return;
    // Originals come straight from CoreText, so a slot we fail to rewrite still works.
    gCTWithName    = CTFontCreateWithName;
    gCTWithNameOpt = CTFontCreateWithNameAndOptions;
    gCTWithDesc    = CTFontCreateWithFontDescriptor;
    gCTWithDescOpt = CTFontCreateWithFontDescriptorAndOptions;
    gCTCopyAttrs   = CTFontCreateCopyWithAttributes;
    CLDRebinding rb[] = {
        { "CTFontCreateWithName",                    (void *)cld_CTFontCreateWithName,                    NULL },
        { "CTFontCreateWithNameAndOptions",          (void *)cld_CTFontCreateWithNameAndOptions,          NULL },
        { "CTFontCreateWithFontDescriptor",          (void *)cld_CTFontCreateWithFontDescriptor,          NULL },
        { "CTFontCreateWithFontDescriptorAndOptions",(void *)cld_CTFontCreateWithFontDescriptorAndOptions,NULL },
        { "CTFontCreateCopyWithAttributes",          (void *)cld_CTFontCreateCopyWithAttributes,          NULL },
    };
    const char *app = NSBundle.mainBundle.bundlePath.fileSystemRepresentation;
    int n = CLDRebindSymbols(rb, sizeof rb / sizeof rb[0], app, "MeowTok.dylib");
    CLDLog(@"Font: CoreText rebinds in TikTok images: %d", n);
}

void CLDFontHookInit(void) {
    CLDFontHookRefresh();
    CLDInstallTuxHooks();
    CLDInstallCoreTextRebinds();
}

// Same string with every text font run passed through CLDAdjust; the input itself
// when nothing changes (emoji / icon runs keep their font).
static NSAttributedString *CLDRefont(NSAttributedString *s) {
    if (!gEnabled || gReentrant || ![s isKindOfClass:NSAttributedString.class] || !s.length) return s;
    __block NSMutableAttributedString *m = nil;
    [s enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, s.length) options:0
               usingBlock:^(id value, NSRange range, __unused BOOL *stop) {
        if (![value isKindOfClass:UIFont.class]) return;
        UIFont *f = CLDAdjust(value);
        if (f == value || ([f.fontName isEqualToString:((UIFont *)value).fontName] && fabs(f.pointSize - ((UIFont *)value).pointSize) < 0.01)) return;
        if (!m) m = [s mutableCopy];
        [m addAttribute:NSFontAttributeName value:f range:range];
    }];
    return m ?: s;
}

%hook UIFont

+ (UIFont *)systemFontOfSize:(CGFloat)fontSize {
    return CLDAdjust(%orig(fontSize));
}

+ (UIFont *)systemFontOfSize:(CGFloat)fontSize weight:(UIFontWeight)weight {
    return CLDAdjust(%orig(fontSize, weight));
}

+ (UIFont *)boldSystemFontOfSize:(CGFloat)fontSize {
    return CLDAdjust(%orig(fontSize));
}

+ (UIFont *)fontWithName:(NSString *)fontName size:(CGFloat)fontSize {
    return CLDAdjust(%orig(fontName, fontSize));
}

+ (UIFont *)fontWithDescriptor:(UIFontDescriptor *)descriptor size:(CGFloat)pointSize {
    return CLDAdjust(%orig(descriptor, pointSize));
}

%end

%hook UILabel
- (void)setFont:(UIFont *)font {
    %orig(CLDAdjust(font));
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(CLDRefont(text));
}
%end

%hook UITextView
- (void)setFont:(UIFont *)font {
    %orig(CLDAdjust(font));
}
%end

%hook UITextField
- (void)setFont:(UIFont *)font {
    %orig(CLDAdjust(font));
}
%end

// Comments and other rich text: layouts are built (often off the main thread) from an
// attributed string and handed to YYLabel ready-made, so the string is re-fonted here,
// BEFORE measuring — heights stay consistent with what gets drawn.
%hook YYTextLayout
+ (id)layoutWithContainer:(id)container text:(NSAttributedString *)text range:(NSRange)range {
    return %orig(container, CLDRefont(text), range);
}
+ (id)layoutWithContainer:(id)container text:(NSAttributedString *)text {
    return %orig(container, CLDRefont(text));
}
%end

// Comment text: the cells (AWECommentPanelCell on 47.5 / iOS 27, the Swift
// TTKCommentContentView elsewhere) hand their YYLabel a layout TikTok measured ahead —
// built where the factory hook above evidently does not catch it (no comment ever came
// out re-fonted). So any ready-made layout a YYLabel is given is checked here: if its
// text still carries a font we would change, the layout is rebuilt from the same
// container with the re-fonted text. Cost: one scan of the string's font runs.
static id CLDRefontLayout(id layout) {
    if (!gEnabled || !layout) return layout;
    NSAttributedString *text = nil;
    id container = nil;
    @try { text = [layout valueForKey:@"text"]; container = [layout valueForKey:@"container"]; } @catch (__unused NSException *e) { return layout; }
    if (![text isKindOfClass:NSAttributedString.class] || !container) return layout;
    NSAttributedString *re = CLDRefont(text);
    static int seen = 0;   // what comment text really carries (diagnostics, first few)
    if (seen++ < 3 && text.length)
        CLDLog(@"Font: YYLabel text font=%@ %@", [[text attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] fontName],
               re == text ? @"(already ours or untouched)" : @"(re-fonting)");
    if (re == text) return layout;
    SEL make = NSSelectorFromString(@"layoutWithContainer:text:");
    Class yy = [layout class];
    if (![yy respondsToSelector:make]) return layout;
    id fresh = ((id (*)(id, SEL, id, id))objc_msgSend)(yy, make, container, re);
    static int logged = 0;
    if (fresh && logged++ < 3)
        CLDLog(@"Font: YYLabel layout re-fonted (%@)", [[text attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] fontName]);
    return fresh ?: layout;
}

%hook YYLabel
- (void)setTextLayout:(id)layout {
    id use = layout;
    @try { use = CLDRefontLayout(layout); } @catch (__unused NSException *e) {}
    %orig(use);
}
- (void)setFont:(UIFont *)font {
    %orig(CLDAdjust(font));
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(CLDRefont(text));
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
