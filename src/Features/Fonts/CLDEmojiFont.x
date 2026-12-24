// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// «Шрифт эмодзи» (emoji.font: "" — TikTok's / Apple's, "twemoji", "noto", "blobmoji", "custom";
// owner 0.42). The chosen font file lives in Documents/meowtok/fonts/emoji-<name>.(ttf|otf|ttc).
// The presets come from MeowTok's own server (0.61: re-made for iOS — Noto and Blobmoji were
// Android-only CBDT bitmaps, converted to Apple's sbix; all three normalised to the same clip-safe
// size: ~0.92 em, Apple Color Emoji's ascender / descender), «Свой» is any font file you pick.
//
// 0.61 (owner: «должны заменять абсолютно все эмодзи во всём интерфейсе»): one filter for every
// font the app makes — CLDEmojiApply — used by the UIFont factories here (system, named, text
// styles, AND descriptors: TikTok's own TUX fonts all come through fontWithDescriptor:size:), by
// -fontWithSize:, and by the CoreText rebinds in CLDFontHook (fonts TikTok builds in CoreText for
// comments / YYLabel). It puts our font FIRST in the font's cascade list (emoji fall to it before
// Apple Color Emoji), and a font asked for BY NAME as Apple Color Emoji becomes ours outright.
// Fonts UIKit picks deep inside system frameworks (no TikTok code involved) can't be reached.
#import <UIKit/UIKit.h>
#import <CoreText/CoreText.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import "CLDFiles.h"
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"

static UIFontDescriptor *gEmojiDesc;
static NSString *gEmojiPS;   // its PostScript name (0.74)
static __thread BOOL gInEmoji = NO;

NSURL *CLDEmojiDir(void) {
    return CLDFilesDir(@"fonts");
}

NSURL *CLDEmojiFileFor(NSString *name) {
    for (NSString *ext in @[@"ttf", @"otf", @"ttc", @"otc"]) {
        NSURL *u = [CLDEmojiDir() URLByAppendingPathComponent:[NSString stringWithFormat:@"emoji-%@.%@", name, ext]];
        if ([NSFileManager.defaultManager fileExistsAtPath:u.path]) return u;
    }
    return nil;
}

BOOL CLDFontIsOldConversion(NSData *font);
NSData *CLDEmojiFixSpacing(NSData *font);

// 😀 drawn by this font file into a picture (nil when CoreText can't read it or has no glyph).
// 0.67: the real test — iOS must actually PAINT it, not just know the glyph (owner: «вообще не
// отображаются»). Also the menu's preview.
static UIImage *CLDDrawSmiley(CTFontRef f, CGFloat side, NSUInteger *inkOut) {
    UniChar ch[2] = {0xD83D, 0xDE00};
    CGGlyph g[2] = {0, 0};
    if (!f || !CTFontGetGlyphsForCharacters(f, ch, g, 2) || !g[0]) return nil;
    size_t W = (size_t)side;
    if (!W || W > 2048) return nil;
    uint8_t *px = calloc(W * W * 4, 1);
    if (!px) return nil;
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, W, W, 8, W * 4, sp, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(sp);
    UIImage *img = nil;
    NSUInteger ink = 0;
    if (ctx) {
        CGPoint at = CGPointMake(side * 0.08, side * 0.22);
        CTFontDrawGlyphs(f, g, &at, 1, ctx);
        for (size_t k = 0; k < W * W; k++) if (px[k * 4 + 3] > 24) ink++;
        CGImageRef cg = CGBitmapContextCreateImage(ctx);
        if (cg) { img = [UIImage imageWithCGImage:cg scale:1 orientation:UIImageOrientationUp]; CGImageRelease(cg); }
        CGContextRelease(ctx);
    }
    free(px);
    if (inkOut) *inkOut = ink;
    return img;
}

static UIImage *CLDEmojiRender(NSURL *url, CGFloat side, NSUInteger *inkOut) {
    CFArrayRef descs = CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url);
    if (!descs) return nil;
    UIImage *img = nil;
    for (CFIndex i = 0; i < CFArrayGetCount(descs) && !img; i++) {
        CTFontRef f = CTFontCreateWithFontDescriptor((CTFontDescriptorRef)CFArrayGetValueAtIndex(descs, i), side * 0.78, NULL);
        img = CLDDrawSmiley(f, side, inkOut);
        if (f) CFRelease(f);
    }
    CFRelease(descs);
    return img;
}

// iOS's own 😀 (Apple Color Emoji straight from CoreText — past our own font hooks).
UIImage *CLDEmojiSystemPreview(void) {
    CTFontRef f = CTFontCreateWithName(CFSTR("AppleColorEmoji"), 90 * 0.78, NULL);
    UIImage *img = CLDDrawSmiley(f, 90, NULL);
    if (f) CFRelease(f);
    return img;
}

UIImage *CLDEmojiPreview(NSURL *url) {
    NSUInteger ink = 0;
    UIImage *img = url ? CLDEmojiRender(url, 90, &ink) : nil;
    return ink > 40 ? img : nil;
}

// Usable = CoreText reads it, has 😀 AND paints it (a few hundred pixels of ink at 64 px).
BOOL CLDEmojiFileUsable(NSURL *url) {
    NSData *d = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:nil];
    if (!d || CLDFontIsOldConversion(d)) return NO;
    NSUInteger ink = 0;
    CLDEmojiRender(url, 64, &ink);
    CLDLog(@"emoji font: %@ paints %lu px of 😀", url.lastPathComponent, (unsigned long)ink);
    return ink > 40;
}

static void CLDEmojiLoad(void) {
    NSString *name = [CLDSettings.shared objectForKey:@"emoji.font"];
    if (![name isKindOfClass:NSString.class] || !name.length) return;
    NSURL *url = CLDEmojiFileFor(name);
    if (!url) return;
    // A file the old converter made (0.65–0.66, iOS drew nothing): dropped — choosing the font in
    // the menu again downloads and re-makes it.
    NSData *d = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:nil];
    if (d && CLDFontIsOldConversion(d)) {
        [NSFileManager.defaultManager removeItemAtURL:url error:nil];
        CLDLog(@"emoji font: %@ was made by the old converter — removed, pick it again", url.lastPathComponent);
        return;
    }
    // 0.69: a font installed before the spacing fix gets it once, in place (gaps after ❤️ etc.).
    NSData *spaced = d ? CLDEmojiFixSpacing(d) : nil;
    if (spaced && [spaced writeToURL:url atomically:YES]) CLDLog(@"emoji font: %@ — joiner / space widths fixed", url.lastPathComponent);
    CFErrorRef err = NULL;
    BOOL reg = CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, &err);
    NSString *regErr = err ? [(__bridge NSError *)err localizedDescription] : nil;
    if (err) CFRelease(err);
    CFArrayRef descs = CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url);
    if (descs && CFArrayGetCount(descs)) {
        // 0.71 (owner: «Blobmoji всё так же не отображаются»): the descriptor straight from the FILE
        // (it carries the file's URL; CTFontDescriptor and UIFontDescriptor are the same object), so
        // fonts are made from it even if the by-name lookup of a registered font fails.
        CTFontDescriptorRef d = (CTFontDescriptorRef)CFArrayGetValueAtIndex(descs, 0);
        gEmojiDesc = (__bridge UIFontDescriptor *)d;   // retained by the strong global
        gEmojiPS = [gEmojiDesc.postscriptName copy];
    }
    if (descs) CFRelease(descs);
    UIFont *probe = gEmojiDesc ? [UIFont fontWithDescriptor:gEmojiDesc size:17] : nil;
    CLDLog(@"emoji font: %@ → %@ (file %@, %llu B, registered %d%@)", name, probe.fontName ?: @"NOT LOADED", url.lastPathComponent,
           (unsigned long long)d.length, reg, regErr ? [@" — " stringByAppendingString:regErr] : @"");
    if (gEmojiDesc && (!probe || ![probe.fontName isEqualToString:gEmojiDesc.postscriptName ?: probe.fontName])) {
        CLDLog(@"emoji font: made %@ instead of %@ — not used", probe.fontName ?: @"nil", gEmojiDesc.postscriptName);
        gEmojiDesc = nil;
        gEmojiPS = nil;
    }
}

static void CLDEmojiEnsure(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ CLDEmojiLoad(); });
}

// 0.74: the emoji font's PostScript name, without loading anything (the global font leaves it alone).
NSString *CLDEmojiFontNameIfLoaded(void) { return gEmojiPS; }

BOOL CLDEmojiActive(void) {
    CLDEmojiEnsure();
    return gEmojiDesc != nil;
}

// For the menu (0.71): the font chosen, but it did not load this launch.
BOOL CLDEmojiChosenButNotLoaded(void) {
    NSString *name = [CLDSettings.shared objectForKey:@"emoji.font"];
    return [name isKindOfClass:NSString.class] && name.length && !CLDEmojiActive();
}

static NSCache<NSString *, UIFont *> *CLDEmojiCache(void) {
    static NSCache<NSString *, UIFont *> *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [NSCache new]; });
    return c;
}

// Every font the app makes passes here (see the top). Returns the input when nothing changes.
// 2.1.39: the answer is kept on the font itself (an associated object; the fonts made here answer for themselves), so the
// hot path is one lookup instead of a formatted key and a cache search on every font TikTok makes.
static const void *kEmojiAppliedKey = &kEmojiAppliedKey;
UIFont *CLDEmojiApply(UIFont *f) {
    if (!gEmojiDesc || gInEmoji || ![f isKindOfClass:UIFont.class]) return f;
    UIFont *known = objc_getAssociatedObject(f, kEmojiAppliedKey);
    if (known) return known;
    NSString *name = f.fontName;
    if ([name isEqualToString:gEmojiDesc.postscriptName]) return f;
    // Variable fonts share one PostScript name across all weights: bypass shared name|size cache so bold/semibold
    // faces are never flattened to regular (per-instance kEmojiAppliedKey still caches on the UIFont itself).
    BOOL isVarFont = ([name rangeOfString:@"VF"].location != NSNotFound || [name.lowercaseString containsString:@"variable"]);
    NSString *key = isVarFont ? nil : [NSString stringWithFormat:@"%@|%.3f", name, f.pointSize];
    NSCache<NSString *, UIFont *> *cache = key ? CLDEmojiCache() : nil;
    UIFont *hit = key ? [cache objectForKey:key] : nil;
    if (hit) {
        objc_setAssociatedObject(f, kEmojiAppliedKey, hit, hit != f ? OBJC_ASSOCIATION_RETAIN : OBJC_ASSOCIATION_ASSIGN);
        return hit;
    }
    NSArray *cascade = f.fontDescriptor.fontAttributes[UIFontDescriptorCascadeListAttribute] ?: @[];
    UIFontDescriptor *first = cascade.firstObject;
    if ([first isKindOfClass:UIFontDescriptor.class] && [first.postscriptName isEqualToString:gEmojiDesc.postscriptName]) return f;
    gInEmoji = YES;
    UIFont *out = nil;
    @try {
        if ([name hasPrefix:@".AppleColorEmoji"] || [name hasPrefix:@"AppleColorEmoji"])
            out = [UIFont fontWithDescriptor:gEmojiDesc size:f.pointSize];   // asked for Apple's emoji by name: ours
        else
            out = [UIFont fontWithDescriptor:[f.fontDescriptor fontDescriptorByAddingAttributes:@{
                       UIFontDescriptorCascadeListAttribute: [@[gEmojiDesc] arrayByAddingObjectsFromArray:cascade] }]
                                        size:f.pointSize];
    } @catch (__unused NSException *e) { out = nil; }
    gInEmoji = NO;
    out = out ?: f;
    if (out != f) {
        // Mark `out` before publishing to cache so concurrent threads reading `cache[key]` never self-retain `out`.
        objc_setAssociatedObject(out, kEmojiAppliedKey, out, OBJC_ASSOCIATION_ASSIGN);
        objc_setAssociatedObject(f, kEmojiAppliedKey, out, OBJC_ASSOCIATION_RETAIN);
        if (key) [cache setObject:out forKey:key];
    } else {
        objc_setAssociatedObject(f, kEmojiAppliedKey, f, OBJC_ASSOCIATION_ASSIGN);
    }
    return out;
}

// Text that carries emoji (0.62, owner's photo: the quick-emoji row above the comment field kept
// Apple's emoji). Whatever font a label / button / field / YYLabel was given — even one made deep in
// UIKit, past every factory above — its fonts go through CLDEmojiApply when the text has emoji.
// 0.65 optimisation: one pass over the UTF-16 units (no substrings, no blocks) — this runs on every
// label text. Emoji = astral-plane pictographs (surrogates D83C–D83E), the 2600–27BF symbols, or a
// variation selector 16.
static BOOL CLDHasEmoji(NSString *s) {
    if (![s isKindOfClass:NSString.class]) return NO;
    CFIndex n = MIN((CFIndex)s.length, (CFIndex)400);
    if (!n) return NO;
    UniChar buf[400];
    CFStringGetCharacters((__bridge CFStringRef)s, CFRangeMake(0, n), buf);
    for (CFIndex i = 0; i < n; i++) {
        UniChar c = buf[i];
        if (c < 0x2600) continue;
        if ((c >= 0xD83C && c <= 0xD83E) || (c >= 0x2600 && c <= 0x27BF) || c == 0xFE0F) return YES;
    }
    return NO;
}

// 0.70 (owner: «Blobmoji всё так же не отображаются»): the cascade list alone was not enough — iOS
// sends emoji to Apple Color Emoji before a font's cascade list is asked. Every emoji in a text now
// gets OUR font set on it explicitly (its own run, the size of the text around it).
static UIFont *CLDEmojiFontAt(CGFloat size) {
    static NSCache<NSNumber *, UIFont *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    if (!gEmojiDesc || size <= 0) return nil;
    NSNumber *k = @(round(size * 4) / 4);
    UIFont *f = [cache objectForKey:k];
    if (!f) {
        gInEmoji = YES;
        f = [UIFont fontWithDescriptor:gEmojiDesc size:k.doubleValue];
        gInEmoji = NO;
        if (f) [cache setObject:f forKey:k];
    }
    return f;
}

// One grapheme (an emoji with its skin tone / ZWJ family / flag is one): drawn as an emoji?
static BOOL CLDSeqIsEmoji(NSString *s) {
    if (!s.length) return NO;
    unichar c = [s characterAtIndex:0];
    if (c >= 0xD83C && c <= 0xD83E) return YES;                      // pictographs, flags, skin tones
    for (NSUInteger i = 1; i < s.length; i++) if ([s characterAtIndex:i] == 0xFE0F) return YES;   // ❤️ ☺️ 1️⃣
    // BMP symbols shown as emoji without a selector (Emoji_Presentation=Yes).
    static const unichar pres[] = { 0x231A, 0x231B, 0x23E9, 0x23EA, 0x23EB, 0x23EC, 0x23F0, 0x23F3, 0x25FD, 0x25FE, 0x2614, 0x2615,
        0x2648, 0x2649, 0x264A, 0x264B, 0x264C, 0x264D, 0x264E, 0x264F, 0x2650, 0x2651, 0x2652, 0x2653, 0x267F, 0x2693, 0x26A1,
        0x26AA, 0x26AB, 0x26BD, 0x26BE, 0x26C4, 0x26C5, 0x26CE, 0x26D4, 0x26EA, 0x26F2, 0x26F3, 0x26F5, 0x26FA, 0x26FD, 0x2705,
        0x270A, 0x270B, 0x2728, 0x274C, 0x274E, 0x2753, 0x2754, 0x2755, 0x2757, 0x2795, 0x2796, 0x2797, 0x27B0, 0x27BF, 0x2B1B,
        0x2B1C, 0x2B50, 0x2B55 };
    for (size_t i = 0; i < sizeof pres / sizeof pres[0]; i++) if (c == pres[i]) return YES;
    return NO;
}

static NSAttributedString *CLDEmojiRefont(NSAttributedString *t) {
    if (![t isKindOfClass:NSAttributedString.class] || !CLDHasEmoji(t.string)) return t;
    __block NSMutableAttributedString *m = nil;
    [t enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, t.length) options:0 usingBlock:^(id f, NSRange r, __unused BOOL *stop) {
        UIFont *g = [f isKindOfClass:UIFont.class] ? CLDEmojiApply(f) : nil;
        if (!g || g == f) return;
        if (!m) m = [t mutableCopy];
        [m addAttribute:NSFontAttributeName value:g range:r];
    }];
    NSAttributedString *src = m ?: t;
    NSString *s = src.string;
    [s enumerateSubstringsInRange:NSMakeRange(0, s.length) options:NSStringEnumerationByComposedCharacterSequences
                       usingBlock:^(NSString *seq, NSRange r, __unused NSRange er, __unused BOOL *stop) {
        if (!CLDSeqIsEmoji(seq)) return;
        UIFont *cur = [src attribute:NSFontAttributeName atIndex:r.location effectiveRange:NULL];
        CGFloat size = [cur isKindOfClass:UIFont.class] ? cur.pointSize : 17;
        if ([cur isKindOfClass:UIFont.class] && [cur.fontName isEqualToString:gEmojiDesc.postscriptName]) return;
        UIFont *ef = CLDEmojiFontAt(size);
        if (!ef) return;
        // 0.90 (owner: «в ЛС смайлики обрезаются, если это Twemoji»): DM bubbles are sized for the text's own
        // line; an emoji font with a taller line (Twemoji) got its top / bottom cut. The emoji run is never
        // taller than the line it sits in.
        if ([cur isKindOfClass:UIFont.class] && ef.lineHeight > cur.lineHeight * 1.01 && ef.lineHeight > 0) {
            UIFont *fit = CLDEmojiFontAt(size * cur.lineHeight / ef.lineHeight);
            if (fit) ef = fit;
        }
        if (!m) m = [t mutableCopy];
        [m addAttribute:NSFontAttributeName value:ef range:r];
    }];
    return m ?: t;
}

// A label's plain text with emoji → the same text as attributed, emoji in our font.
static NSAttributedString *CLDEmojiAttributed(NSString *text, UIFont *font, UIColor *color, NSTextAlignment align, NSLineBreakMode lb) {
    if (!text.length || !font) return nil;
    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.alignment = align;
    p.lineBreakMode = lb;
    NSMutableDictionary *a = [NSMutableDictionary dictionaryWithObjectsAndKeys:font, NSFontAttributeName, p, NSParagraphStyleAttributeName, nil];
    if (color) a[NSForegroundColorAttributeName] = color;
    return CLDEmojiRefont([[NSAttributedString alloc] initWithString:text attributes:a]);
}

// 0.71 (owner: «при нажатии «…ещё» в комментарии ничего не происходит»): turning a label's plain
// text into attributed text reset labels that keep their own state in -setText: / -setAttributedText:
// (TTTAttributedLabel and TikTok's comment / description labels: links, the «…ещё» token). Only
// labels that use UILabel's own setters get it; the others keep just the font's cascade list.
// 0.76 (owner: «чтобы шрифты эмодзи заменяли тиктоковские смайлики реакций на сообщения, в
// комментариях, везде»): where TikTok shows a PICTURE for an emoji (reaction chips, the comment
// emoji row, comment emoji images), the picture is drawn from the emoji text with our font.
static UIImage *CLDEmojiPicture(NSString *s, CGSize size) {
    if (!gEmojiDesc || !CLDSeqIsEmoji(s) || s.length > 16 || size.width < 4 || size.height < 4) return nil;
    static NSCache<NSString *, UIImage *> *pics;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ pics = [NSCache new]; pics.countLimit = 300; });
    NSString *key = [NSString stringWithFormat:@"%@|%.0fx%.0f", s, size.width, size.height];
    UIImage *hit = [pics objectForKey:key];
    if (hit) return hit;
    UIFont *f = CLDEmojiFontAt(MIN(size.width, size.height) * 0.84);
    if (!f) return nil;
    NSAttributedString *a = [[NSAttributedString alloc] initWithString:s attributes:@{ NSFontAttributeName: f }];
    CGRect br = [a boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin context:nil];
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:size format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        [a drawAtPoint:CGPointMake((size.width - br.size.width) / 2, (size.height - br.size.height) / 2)];
    }];
    if (img) [pics setObject:img forKey:key];
    return img;
}

// Reaction chips under messages carry only the official picture's URL; the emoji behind a URL is
// learned wherever TikTok hands both (the reaction bar's cells) and kept across launches.
static NSMutableDictionary<NSString *, NSString *> *CLDEmojiURLMap(void) {
    static NSMutableDictionary *m;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *saved = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"cld.emoji.urlMap"];
        m = saved ? [saved mutableCopy] : [NSMutableDictionary dictionary];
    });
    return m;
}
static NSString *CLDEmojiURLKey(NSURL *u) {
    if (![u isKindOfClass:NSURL.class]) return nil;
    NSString *p = u.path.lastPathComponent;   // the file part: the same picture from any CDN host
    return p.length ? p : u.absoluteString;
}
// 0.90 (owner: «шрифты эмодзи не заменяют реакции»): a reaction chip whose emoji was never seen in the
// reaction bar stayed TikTok's picture. Official emoji pictures are named after their code points
// (…1f602…, …emoji_u2764_fe0f…) — read straight from the file name. Unknown names are logged (a few).
static NSString *CLDEmojiFromURLName(NSURL *u) {
    NSString *name = [u.path.lastPathComponent stringByRemovingPercentEncoding] ?: u.path.lastPathComponent;
    if (!name.length) return nil;
    if (CLDSeqIsEmoji(name.stringByDeletingPathExtension)) return name.stringByDeletingPathExtension;
    static NSRegularExpression *re;
    static dispatch_once_t reOnce;
    dispatch_once(&reOnce, ^{
        re = [NSRegularExpression regularExpressionWithPattern:@"(?<![0-9a-fA-F])(1f[0-9a-fA-F]{3}|2[0-9a-fA-F]{3}|fe0f|200d)(?![0-9a-fA-F])"
                                                       options:NSRegularExpressionCaseInsensitive
                                                         error:nil];
    });
    NSMutableString *out = [NSMutableString string];
    BOOL pictograph = NO;
    for (NSTextCheckingResult *mm in [re matchesInString:name options:0 range:NSMakeRange(0, name.length)]) {
        unsigned cp = 0;
        [[NSScanner scannerWithString:[name substringWithRange:mm.range]] scanHexInt:&cp];
        if (cp >= 0x1F000 || (cp >= 0x2190 && cp <= 0x2BFF)) pictograph = YES;
        if (cp >= 0x10000) { cp -= 0x10000; unichar pr[2] = { (unichar)(0xD800 + (cp >> 10)), (unichar)(0xDC00 + (cp & 0x3FF)) }; [out appendString:[NSString stringWithCharacters:pr length:2]]; }
        else { unichar c = (unichar)cp; [out appendString:[NSString stringWithCharacters:&c length:1]]; }
    }
    if (pictograph && CLDSeqIsEmoji(out)) return out;
    static int logged;
    if (logged++ < 6) CLDLog(@"emoji font: reaction picture not mapped: %@", name);
    return nil;
}

static void CLDLearnEmojiURL(NSURL *u, NSString *emoji) {
    NSString *k = CLDEmojiURLKey(u);
    if (!k || !CLDSeqIsEmoji(emoji)) return;
    NSDictionary *snap = nil;
    @synchronized(CLDSettings.class) {
        NSMutableDictionary *m = CLDEmojiURLMap();
        if ([m[k] isEqualToString:emoji]) return;
        m[k] = emoji;
        if (m.count > 600) [m removeAllObjects];
        snap = [m copy];
    }
    if (snap) [NSUserDefaults.standardUserDefaults setObject:snap forKey:@"cld.emoji.urlMap"];
}

static NSString *CLDLookupEmojiURL(NSURL *u) {
    NSString *k = CLDEmojiURLKey(u);
    if (!k) return nil;
    @synchronized(CLDSettings.class) {
        return [CLDEmojiURLMap()[k] copy];
    }
}

static BOOL CLDPlainLabel(UILabel *l) {
    static CFMutableDictionaryRef cache;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    static dispatch_once_t once;
    static IMP baseText, baseAttr;
    dispatch_once(&once, ^{
        cache = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
        baseText = class_getMethodImplementation(UILabel.class, @selector(setText:));
        baseAttr = class_getMethodImplementation(UILabel.class, @selector(setAttributedText:));
    });
    Class c = object_getClass(l);
    os_unfair_lock_lock(&lock);
    const void *v = CFDictionaryGetValue(cache, (__bridge const void *)c);
    os_unfair_lock_unlock(&lock);
    if (v) return v == (const void *)2;
    BOOL plain = class_getMethodImplementation(c, @selector(setText:)) == baseText &&
                 class_getMethodImplementation(c, @selector(setAttributedText:)) == baseAttr;
    os_unfair_lock_lock(&lock);
    CFDictionarySetValue(cache, (__bridge const void *)c, plain ? (const void *)2 : (const void *)1);
    os_unfair_lock_unlock(&lock);
    return plain;
}

// 0.84: one quick-emoji view of the comment row in our font / our picture.
static const void *kSingleDoneKey = &kSingleDoneKey;
static void CLDRefreshSingleEmoji(UIView *v) {
    @try {
        id eRaw = CLDSafeKV(v, @"emoji");
        NSString *e = [eRaw isKindOfClass:NSString.class] ? eRaw : nil;
        if (!CLDSeqIsEmoji(e)) return;
        id ivRaw = CLDSafeKV(v, @"imageView");
        UIImageView *iv = [ivRaw isKindOfClass:UIImageView.class] ? ivRaw : nil;
        NSString *sig = [NSString stringWithFormat:@"%@|%.0f", e, iv ? iv.bounds.size.width : 0.0];
        if ([objc_getAssociatedObject(v, kSingleDoneKey) isEqualToString:sig] && (!iv || iv.image == objc_getAssociatedObject(iv, kSingleDoneKey))) return;
        objc_setAssociatedObject(v, kSingleDoneKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
        id lRaw = CLDSafeKV(v, @"emojiLabel");
        UILabel *l = [lRaw isKindOfClass:UILabel.class] ? lRaw : nil;
        if (l) { UIFont *ef = CLDEmojiFontAt(l.font.pointSize > 4 ? l.font.pointSize : 28); if (ef && l.font != ef) l.font = ef; }
        if (iv) {
            CGSize sz = iv.bounds.size.width > 4 ? iv.bounds.size : CGSizeMake(64, 64);
            UIImage *mine = CLDEmojiPicture(e, sz);
            if (mine) { iv.image = mine; objc_setAssociatedObject(iv, kSingleDoneKey, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        }
    } @catch (__unused NSException *x) {}
}

static Class CLDIMEmojiClass(void) {
    return objc_getClass("_TtC15TikTokIMSticker14AWEIMEmojiView") ?: objc_getClass("_TtC15TikTokIMSticker22AWEIMOfficialEmojiView")
        ?: objc_getClass("UIView");   // never nil for the hook table (UIView has none of these methods: a no-op)
}

// 2.1.30 (owner's report 27.11, comments: «у некоторых шрифт ника меняется на тонкий», the nick «neprisan.» drawn in
// TwemojiMozilla): UIKit takes a label's font from the first letter of the attributed text it is given. A nick that
// starts with an emoji left the label's font as the emoji font, and the next nick in that reused cell, with no emoji,
// came out in it: its letters from the thin fallback face. The font the text had before ours is kept and put back.
static const void *kBaseFontKey = &kBaseFontKey;
static void CLDUndoEmojiFont(UILabel *l) {
    UIFont *f = l.font;
    if (!gEmojiDesc || ![f.fontName isEqualToString:gEmojiDesc.postscriptName]) return;
    UIFont *base = objc_getAssociatedObject(l, kBaseFontKey);
    l.font = base ?: [UIFont systemFontOfSize:f.pointSize weight:UIFontWeightSemibold];
}

// 2.1.39 (owner: «не пофикшены шрифты ников в комментах»): the comment nick is a TUXLabel, which keeps a font of its
// own (originalFont) and picks it from the text it is given (+findPrimaryFontForText:defaultFont: reads the first
// letter). A nick starting with an emoji made our emoji font the label's own, and every later nick in that reused cell
// was built in it. The emoji font is never a TUXLabel's own font: only its emoji runs carry it.
static BOOL CLDIsEmojiFont(UIFont *f) {
    return gEmojiDesc && [f isKindOfClass:UIFont.class] && [f.fontName isEqualToString:gEmojiDesc.postscriptName];
}
static UIFont *CLDLabelBase(id label, UIFont *f) {
    if (!CLDIsEmojiFont(f)) {
        if ([f isKindOfClass:UIFont.class]) objc_setAssociatedObject(label, kBaseFontKey, f, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return f;
    }
    UIFont *base = objc_getAssociatedObject(label, kBaseFontKey);
    return base ?: [UIFont systemFontOfSize:f.pointSize weight:UIFontWeightSemibold];
}

%group EmojiFont
%hook TUXLabel
+ (id)findPrimaryFontForText:(id)text defaultFont:(UIFont *)def {
    id f = %orig;
    return CLDIsEmojiFont(f) && def && !CLDIsEmojiFont(def) ? def : f;
}
+ (id)perfFindPrimaryFontForText:(id)text defaultFont:(UIFont *)def {
    id f = %orig;
    return CLDIsEmojiFont(f) && def && !CLDIsEmojiFont(def) ? def : f;
}
- (void)setFont:(UIFont *)f {
    %orig(CLDLabelBase(self, f));
}
- (void)setOriginalFont:(UIFont *)f {
    %orig(CLDLabelBase(self, f));
}
%end
%hook UILabel
- (void)setText:(NSString *)t {
    if (!CLDHasEmoji(t)) {
        @try { CLDUndoEmojiFont((UILabel *)self); } @catch (__unused NSException *e) {}
        %orig;
        return;
    }
    UILabel *l = (UILabel *)self;
    if (!CLDPlainLabel(l)) {   // a label with its own text handling: the cascade only (0.71)
        %orig;
        UIFont *f = l.font, *g = CLDEmojiApply(f);
        if (g && g != f) l.font = g;
        return;
    }
    NSAttributedString *a = CLDEmojiAttributed(t, CLDEmojiApply(l.font), l.textColor, l.textAlignment, l.lineBreakMode);
    if (a) l.attributedText = a;   // emoji runs in our font (0.70)
    else %orig;
}
// 0.69 (owner: «каждый шрифт эмодзи — во всём интерфейсе»): a font set AFTER the text (TikTok's cells
// often do) replaced ours and the emoji went back to Apple's. 0.70: and it wipes the emoji runs —
// they are put back.
- (void)setFont:(UIFont *)f {
    UILabel *l = (UILabel *)self;
    BOOL emoji = f && CLDHasEmoji(l.text);
    if (emoji) f = CLDEmojiApply(f);
    %orig(f);
    if (emoji && l.attributedText.length && CLDPlainLabel(l)) l.attributedText = CLDEmojiRefont(l.attributedText);
}
- (void)setAttributedText:(NSAttributedString *)t {
    NSAttributedString *u = CLDEmojiRefont(t);
    if (u != t && t.length) {
        UIFont *f0 = [t attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
        if ([f0 isKindOfClass:UIFont.class] && ![f0.fontName isEqualToString:gEmojiDesc.postscriptName])
            objc_setAssociatedObject(self, kBaseFontKey, f0, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    %orig(u);
    if (u == t && t.length && !CLDHasEmoji(t.string)) { @try { CLDUndoEmojiFont((UILabel *)self); } @catch (__unused NSException *e) {} }
}
%end
%hook UITextView
- (void)setFont:(UIFont *)f {
    if (f && CLDHasEmoji(((UITextView *)self).text)) f = CLDEmojiApply(f);
    %orig(f);
}
- (void)setText:(NSString *)t {
    %orig;
    if (!CLDHasEmoji(t)) return;
    UIFont *f = ((UITextView *)self).font, *g = CLDEmojiApply(f);
    if (g && g != f) ((UITextView *)self).font = g;
}
- (void)setAttributedText:(NSAttributedString *)t {
    NSAttributedString *u = CLDEmojiRefont(t);
    %orig(u);
}
%end
%hook UIButton
- (void)setTitle:(NSString *)t forState:(UIControlState)state {
    %orig;
    if (!CLDHasEmoji(t)) return;
    UILabel *l = ((UIButton *)self).titleLabel;
    UIFont *f = l.font, *g = CLDEmojiApply(f);
    if (g && g != f) l.font = g;
}
- (void)setAttributedTitle:(NSAttributedString *)t forState:(UIControlState)state {
    NSAttributedString *u = CLDEmojiRefont(t);
    %orig(u, state);
}
%end
%hook UITextField
- (void)setFont:(UIFont *)f {
    UIFont *g = CLDEmojiApply(f);
    %orig(g);
}
%end
%hook YYLabel
- (void)setAttributedText:(NSAttributedString *)t {
    NSAttributedString *u = CLDEmojiRefont(t);
    %orig(u);
}
- (void)setText:(NSString *)t {
    %orig;
    if (!CLDHasEmoji(t)) return;
    id me = (id)self;
    NSAttributedString *a = [me respondsToSelector:@selector(attributedText)] ? [me attributedText] : nil;
    NSAttributedString *u = CLDEmojiRefont(a);
    if (u && u != a) [me setAttributedText:u];
}
- (void)setFont:(UIFont *)f {
    UIFont *g = CLDEmojiApply(f);
    %orig(g);
}
%end
// 0.69 (owner: «чтобы шрифты смайлов заменяли даже тиктоковские смайлики, реакции на сообщения и т. д.»):
// TikTok swaps ordinary emoji for its own «official» emoji PICTURES (message reactions, the quick
// reaction row, replies, notices, in-app pushes, big emoji in chats) — no font could reach those.
// With an emoji font chosen they stay text, so they are drawn with it. Display only.
%hook ABTestCodeGen
- (NSDictionary *)imNewPlatformEmojiSystemEmojiToOfficialEmojiIDMap {
    return @{};
}
%end
%hook TTKABTest
+ (NSDictionary *)imNewPlatformEmojiSystemEmojiToOfficialEmojiIDMap {
    return @{};
}
%end
%hook TTKInAppPushOfficialEmojiSupport
+ (BOOL)isEnabled {
    return NO;
}
%end
%hook TTKNoticeOfficialEmojiSupport
+ (BOOL)isEnabled {
    return NO;
}
%end
%hook AWEIMMessageReactionBarContainerView
- (BOOL)shouldTryRenderSystemAsOfficialEmojis {
    return NO;
}
- (void)setShouldTryRenderSystemAsOfficialEmojis:(BOOL)on {
    %orig(NO);
}
%end
%hook AWEIMQuickEmojiReactionView
- (id)initWithEmojiViewDimension:(double)d horizontalSpacing:(double)h inset:(double)i officialEmojiEnabled:(BOOL)on {
    return %orig(d, h, i, NO);
}
- (BOOL)officialEmojiEnabled {
    return NO;
}
%end
%hook AWEIMDirectTranspondEmojiView
- (BOOL)p_officialEmojiEnabled {
    return NO;
}
%end
%hook AWEIMHalfPageReplyPresenter
- (BOOL)p_officialEmojiEnabled {
    return NO;
}
%end
%hook AWEIMHalfPageReplyViewControllerConfig
- (BOOL)enableOfficialEmoji {
    return NO;
}
%end
%hook TTKQuickDirectMessageBox
- (BOOL)officialEmojiEnabled {
    return NO;
}
%end
%hook AWEIMTextMessageCellViewModel
- (BOOL)shouldAnimateBigOfficialEmojis {
    return NO;
}
%end
// 0.90: TikTok 47.7 renamed the view (AWEIMOfficialEmojiView → AWEIMEmojiView, same methods); the class is
// picked at %init (CLDIMEmojiClass), so one build works on 47.6 and 47.7.
%hook CLDIMEmojiView
// 0.76: a reaction chip set from the official picture's URL — drawn as text with our font when the
// emoji behind that URL is known.
- (void)configureWithStaticURL:(NSURL *)url {
    NSString *e = CLDLookupEmojiURL(url);
    if (!e.length) e = CLDEmojiFromURLName(url);
    SEL cfg = @selector(configureWithSystemEmoji:font:officialEmojiEnabled:);
    if (e.length && [self respondsToSelector:cfg]) {
        CGFloat h = ((UIView *)self).bounds.size.height;
        ((void (*)(id, SEL, id, id, BOOL))objc_msgSend)(self, cfg, e,
                                                       [UIFont systemFontOfSize:h > 4 ? h * 0.8 : 17], NO);
        return;
    }
    %orig;
}
- (void)configureWithAnimatedURL:(NSURL *)url onAnimationStart:(id)start {
    NSString *e = CLDLookupEmojiURL(url);
    if (!e.length) e = CLDEmojiFromURLName(url);
    SEL cfg = @selector(configureWithSystemEmoji:font:officialEmojiEnabled:);
    if (e.length && [self respondsToSelector:cfg]) {
        CGFloat h = ((UIView *)self).bounds.size.height;
        ((void (*)(id, SEL, id, id, BOOL))objc_msgSend)(self, cfg, e,
                                                       [UIFont systemFontOfSize:h > 4 ? h * 0.8 : 17], NO);
        return;
    }
    %orig;
}
- (void)configureWithSystemEmoji:(id)emoji font:(UIFont *)font officialEmojiEnabled:(BOOL)on {
    // 0.84 (owner: «когда реакции ставишь, шрифт эмодзи не применяется»): a cascade alone loses to
    // Apple Color Emoji — a pure emoji gets OUR font as its primary font.
    UIFont *ef = [emoji isKindOfClass:NSString.class] && CLDSeqIsEmoji(emoji) ? CLDEmojiFontAt(font.pointSize > 4 ? font.pointSize : 20) : nil;
    %orig(emoji, ef ?: CLDEmojiApply(font), NO);
}
- (void)configureWithQuickEmoji:(id)emoji font:(UIFont *)font officialEmojiEnabled:(BOOL)on {
    %orig(emoji, CLDEmojiApply(font), NO);
}
- (void)configureWithSystemEmoji:(id)emoji font:(UIFont *)font {
    %orig(emoji, CLDEmojiApply(font));
}
%end
// The reaction bar (long press on a message): each cell knows its emoji AND its picture's URL.
%hook AWEIMMessageReactionBarEmojiCellModel
- (id)initWithEmoji:(NSString *)emoji officialEmojiStaticURL:(NSURL *)url isSelected:(BOOL)sel {
    CLDLearnEmojiURL(url, emoji);
    return %orig;
}
%end
%hook AWEIMMessageReactionBarEmojiCell
- (void)configWithCellModel:(id)model {
    %orig;
    @try {
        id eRaw = CLDSafeKV(model, @"emoji");
        NSString *e = [eRaw isKindOfClass:NSString.class] ? eRaw : nil;
        id v = CLDSafeKV(self, @"emojiView");
        if (CLDSeqIsEmoji(e) && [v isKindOfClass:UIView.class] && [v respondsToSelector:@selector(configureWithSystemEmoji:font:officialEmojiEnabled:)]) {
            CGFloat h = ((UIView *)v).bounds.size.height;
            ((void (*)(id, SEL, id, id, BOOL))objc_msgSend)(v, @selector(configureWithSystemEmoji:font:officialEmojiEnabled:), e,
                                                           [UIFont systemFontOfSize:h > 4 ? h * 0.8 : 24], NO);
        }
    } @catch (__unused NSException *x) {}
}
%end
// 0.90 (owner: «в комментариях шрифты эмодзи сверху поля ввода работают, но при нажатии на них всё равно
// тиктоковские смайлы»): a tap on that row inserted TikTok's OFFICIAL emoji (a picture attachment) into the
// field. With an emoji font chosen, the tap now types the emoji itself into the focused field, and the
// field's emoji are put in our font. Without a focused field TikTok's own tap runs (it opens the field),
// and the field is refonted right after.
static UIResponder<UITextInput> *CLDFocusedTextInput(void) {
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (!w.isKeyWindow) continue;
            NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
            for (int n = 0; q.count && n < 3000; n++) {
                UIView *v = q.firstObject; [q removeObjectAtIndex:0];
                if (v.isFirstResponder && [v conformsToProtocol:@protocol(UITextInput)]) return (UIResponder<UITextInput> *)v;
                [q addObjectsFromArray:v.subviews];
            }
        }
    }
    return nil;
}
static void CLDRefontField(id fr) {
    if (![fr respondsToSelector:@selector(attributedText)] || ![fr respondsToSelector:@selector(setAttributedText:)]) return;
    NSAttributedString *a = [fr attributedText];
    NSAttributedString *u = CLDEmojiRefont(a);
    if (!u || u == a) return;
    NSRange sel = [fr respondsToSelector:@selector(selectedRange)] ? ((NSRange (*)(id, SEL))objc_msgSend)(fr, @selector(selectedRange)) : NSMakeRange(NSNotFound, 0);
    [fr setAttributedText:u];
    if (sel.location != NSNotFound && [fr respondsToSelector:@selector(setSelectedRange:)])
        ((void (*)(id, SEL, NSRange))objc_msgSend)(fr, @selector(setSelectedRange:), sel);
}

// Comments: the quick emoji row over the comment field and emoji turned into pictures.
%hook TTKCommentSingleEmojiView
- (id)initWithEmojiText:(NSString *)text emojiImage:(UIImage *)image position:(NSInteger)pos needTapAnimation:(BOOL)anim tapBlock:(id)tap {
    UIImage *mine = CLDEmojiPicture(text, image.size.width > 4 ? image.size : CGSizeMake(64, 64));
    id useTap = tap;
    if (gEmojiDesc && tap && CLDSeqIsEmoji(text)) {
        // Use uintptr_t parameters so ARC never calls objc_retain on missing or primitive (NSInteger) arguments.
        void (^orig)(uintptr_t, uintptr_t, uintptr_t) = [tap copy];
        NSString *t = [text copy];
        useTap = [^(uintptr_t a1, uintptr_t a2, uintptr_t a3) {
            UIResponder<UITextInput> *fr = nil;
            @try { fr = CLDFocusedTextInput(); } @catch (__unused NSException *e) {}
            if (fr) {
                [fr insertText:t];
                @try { CLDRefontField(fr); } @catch (__unused NSException *e) {}
                return;
            }
            orig(a1, a2, a3);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                @try { id f2 = CLDFocusedTextInput(); if (f2) CLDRefontField(f2); } @catch (__unused NSException *e) {}
            });
        } copy];
    }
    return %orig(text, mine ?: image, pos, anim, useTap);
}
    // 0.84 (owner's photo: the quick emoji row over the comment field still Apple / TikTok pictures): the
// row's other inits (text only, image view) and pictures loaded later by TTKCommentEmojiRenderer. After
// TikTok sets the view up, its image is our drawing of the emoji and its label is in our font.
- (void)setupUI {
    %orig;
    CLDRefreshSingleEmoji((UIView *)self);
}
- (void)layoutSubviews {
    %orig;
    CLDRefreshSingleEmoji((UIView *)self);
    // 0.106 (owner: «и чуток больше их сделай»): the row's emoji a quarter bigger (the view's own picture/label grows
    // about its centre; the row keeps its spacing).
    @try {
        UIView *ev = CLDSafeKV(self, @"emojiView");
        if ([ev isKindOfClass:UIView.class] && CGAffineTransformIsIdentity(ev.transform)) ev.transform = CGAffineTransformMakeScale(1.25, 1.25);
    } @catch (__unused NSException *e) {}
}
// 0.106 (owner's photo: «при нажатии на смайлики над полем комментария вводятся смайлики TikTok, а не те, что на
// шрифте»): only the init with a picture had its tap replaced (0.84); the row is built through the other inits too,
// and their taps put TikTok's official emoji PICTURE into the field. Any tap now types the emoji itself into the field
// (as the keyboard does), so it is drawn in the emoji font; the little bounce stays.
- (void)emojiViewTapped:(id)g {
    id tRaw = CLDSafeKV(self, @"emoji");
    NSString *t = [tRaw isKindOfClass:NSString.class] ? tRaw : nil;
    if (gEmojiDesc && CLDSeqIsEmoji(t)) {
        UIResponder<UITextInput> *fr = nil;
        @try { fr = CLDFocusedTextInput(); } @catch (__unused NSException *e) {}
        if (fr) {
            [fr insertText:t];
            @try { CLDRefontField(fr); } @catch (__unused NSException *e) {}
            UIView *v = (UIView *)self;
            [UIView animateWithDuration:0.1 animations:^{ v.transform = CGAffineTransformMakeScale(0.85, 0.85); } completion:^(__unused BOOL f) {
                [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction
                                 animations:^{ v.transform = CGAffineTransformIdentity; } completion:nil];
            }];
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
            return;
        }
    }
    %orig;
}
%end
%hook TTKCommentEmojiRenderer
+ (BOOL)canRenderOfficialEmojiForEmojiId:(id)emojiId systemEmoji:(NSString *)e {
    if (CLDSeqIsEmoji(e)) return NO;   // shown as text — in our font
    return %orig;
}
+ (void)loadRecommendImageIntoImageView:(UIImageView *)iv forEmojiId:(id)emojiId systemEmoji:(NSString *)e placeholder:(UIImage *)ph completion:(id)done {
    if ([iv isKindOfClass:UIImageView.class] && CLDSeqIsEmoji(e)) {
        CGSize sz = iv.bounds.size.width > 4 ? iv.bounds.size : CGSizeMake(64, 64);
        UIImage *mine = CLDEmojiPicture(e, sz);
        if (mine) { iv.image = mine; return; }
    }
    %orig;
}
%end
// 2.1.23 (owner: «в комментах таббар эмодзи вставляет эмодзи тиктоковские, а не эмодзи шрифта»): the emoji bar over the
// comment field (TTKCommentEmoticonsBar) hands its delegate TikTok's official emoji, a picture. With an emoji font
// chosen, a tap on an emoji types the emoji itself into the field (drawn in the font), and the bar's buttons show the
// font's drawing.
static NSString *CLDBarElementText(id el) {
    if ([el isKindOfClass:NSString.class]) return el;
    for (NSString *k in @[@"emoji", @"text", @"emojiText", @"content", @"systemEmoji"]) {
        id v = CLDSafeKV(el, k);
        if ([v isKindOfClass:NSString.class] && [v length]) return v;
    }
    return nil;
}
static NSString *CLDBarEmojiAt(id bar, NSUInteger i) {
    id els = CLDSafeKV(bar, @"elements");
    if (![els isKindOfClass:NSArray.class] || i >= [(NSArray *)els count]) return nil;
    NSString *t = CLDBarElementText(((NSArray *)els)[i]);
    return t && CLDSeqIsEmoji(t) ? t : nil;
}
static NSUInteger CLDBarIndexOf(id bar, UIView *v) {
    id buttons = CLDSafeKV(bar, @"buttons");
    if (![buttons isKindOfClass:NSArray.class]) return NSNotFound;
    for (UIView *x = v; x && x != bar; x = x.superview) {
        NSUInteger i = [(NSArray *)buttons indexOfObjectIdenticalTo:x];
        if (i != NSNotFound) return i;
    }
    return NSNotFound;
}
static void CLDBarRepaint(id bar) {
    id buttonsRaw = CLDSafeKV(bar, @"buttons");
    NSArray *buttons = [buttonsRaw isKindOfClass:NSArray.class] ? buttonsRaw : nil;
    if (!buttons) return;
    for (NSUInteger i = 0; i < buttons.count; i++) {
        NSString *t = CLDBarEmojiAt(bar, i);
        UIView *b = buttons[i];
        if (!t || ![b isKindOfClass:UIView.class]) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:b];
        for (int n = 0; q.count && n < 12; n++) {
            UIView *x = q.firstObject; [q removeObjectAtIndex:0];
            if ([x isKindOfClass:UIImageView.class] && x.bounds.size.width > 4) {
                UIImageView *iv = (UIImageView *)x;
                if (objc_getAssociatedObject(iv, kSingleDoneKey) == iv.image && iv.image) break;   // ours already
                UIImage *mine = CLDEmojiPicture(t, iv.bounds.size);
                if (mine) { iv.image = mine; objc_setAssociatedObject(iv, kSingleDoneKey, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
                break;
            }
            [q addObjectsFromArray:x.subviews];
        }
    }
}
%hook TTKCommentEmoticonsBar
- (void)onTapAction:(id)sender {
    UIView *v = [sender isKindOfClass:UIGestureRecognizer.class] ? ((UIGestureRecognizer *)sender).view : ([sender isKindOfClass:UIView.class] ? sender : nil);
    NSUInteger i = v ? CLDBarIndexOf(self, v) : NSNotFound;
    NSString *t = i != NSNotFound ? CLDBarEmojiAt(self, i) : nil;
    UIResponder<UITextInput> *fr = nil;
    if (t) { @try { fr = CLDFocusedTextInput(); } @catch (__unused NSException *e) {} }
    if (!fr) { %orig; return; }
    [fr insertText:t];
    @try { CLDRefontField(fr); } @catch (__unused NSException *e) {}
    id raw = CLDSafeKV(self, @"buttons");
    NSArray *buttons = [raw isKindOfClass:NSArray.class] ? raw : nil;
    UIView *b = (i < buttons.count && [buttons[i] isKindOfClass:UIView.class]) ? buttons[i] : v;
    [UIView animateWithDuration:0.1 animations:^{ b.transform = CGAffineTransformMakeScale(0.85, 0.85); } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ b.transform = CGAffineTransformIdentity; } completion:nil];
    }];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}
- (void)layoutSubviews {
    %orig;
    @try { CLDBarRepaint(self); } @catch (__unused NSException *e) {}
}
%end
// DMs: the quick reaction row's emoji views — the primary font is ours, not only its cascade.
%hook AWEIMQuickEmojiReactionView
- (UIView *)p_emojiViewWithText:(NSString *)text index:(NSInteger)i {
    UIView *v = %orig;
    if (!v) return nil;
    @try {
        NSMutableArray *q = [NSMutableArray arrayWithObject:v];
        for (int n = 0; q.count && n < 40; n++) {
            UIView *x = q.firstObject; [q removeObjectAtIndex:0];
            if ([x isKindOfClass:UILabel.class] && CLDHasEmoji(((UILabel *)x).text)) {
                UIFont *ef = CLDEmojiFontAt(((UILabel *)x).font.pointSize ?: 24);
                if (ef) ((UILabel *)x).font = ef;
            }
            [q addObjectsFromArray:x.subviews];
        }
    } @catch (__unused NSException *e) {}
    return v;
}
%end
%hook AWEPlayInteractionCommentEmojiSubstituteGenerator
- (UIImage *)imageWithEmoji:(NSString *)emoji inRect:(CGRect)rect {
    UIImage *mine = CLDEmojiPicture(emoji, rect.size);
    return mine ?: %orig;
}
%end

// Comments are laid out ahead of time into a YYTextLayout and handed to the label as is
// (-setTextLayout:), past every label hook: the text is refonted when the layout is made.
%hook YYTextLayout
+ (id)layoutWithContainer:(id)container text:(NSAttributedString *)text range:(NSRange)range {
    return %orig(container, CLDEmojiRefont(text), range);
}
+ (id)layoutWithContainers:(NSArray *)containers text:(NSAttributedString *)text range:(NSRange)range {
    return %orig(containers, CLDEmojiRefont(text), range);
}
%end

%hook UIFont
+ (UIFont *)systemFontOfSize:(CGFloat)size {
    UIFont *f = %orig;
    return CLDEmojiApply(f);
}
+ (UIFont *)boldSystemFontOfSize:(CGFloat)size {
    UIFont *f = %orig;
    return CLDEmojiApply(f);
}
+ (UIFont *)systemFontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    UIFont *f = %orig;
    return CLDEmojiApply(f);
}
+ (UIFont *)fontWithName:(NSString *)name size:(CGFloat)size {
    UIFont *f = %orig;
    return CLDEmojiApply(f);
}
+ (UIFont *)preferredFontForTextStyle:(UIFontTextStyle)style {
    UIFont *f = %orig;
    return CLDEmojiApply(f);
}
+ (UIFont *)fontWithDescriptor:(UIFontDescriptor *)descriptor size:(CGFloat)size {
    UIFont *f = %orig;
    return CLDEmojiApply(f);
}
- (UIFont *)fontWithSize:(CGFloat)size {
    UIFont *f = %orig;
    return CLDEmojiApply(f);
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    @autoreleasepool {
        CLDEmojiEnsure();
        if (gEmojiDesc) %init(EmojiFont, CLDIMEmojiView = CLDIMEmojiClass());
    }
}
