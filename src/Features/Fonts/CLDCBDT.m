// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Android emoji fonts on iOS (0.65, owner: «пусть мод сам рисует и Blobmoji — все эмодзи, даже те, что
// только для Android»). Noto Color Emoji / Blobmoji ship as CBDT/CBLC — PNG bitmaps in Google's
// tables, which iOS never draws. Their PNGs are moved, untouched, into Apple's own sbix table (what
// Apple Color Emoji uses), right on the device after the download / import:
//   • the biggest CBLC strike is read (index formats 1–5, image formats 17 / 18 / 19);
//   • one sbix strike holds every PNG; its ppem is set so a typical emoji is 0.92 em tall, sitting
//     0.10 em below the baseline — the same clip-safe size for every font;
//   • hmtx gets advances that match the pictures; hhea / OS/2 take Apple Color Emoji's ascender /
//     descender; empty glyf / loca and a version 1.0 maxp make it a regular TrueType font;
//   • CBDT / CBLC are dropped, everything else (cmap, GSUB ligatures for ZWJ / skin tones, name…) stays.
// No pixels are touched, so it costs a few KB of code and a second of work once per font.
#import <Foundation/Foundation.h>
#import "CLDLogger.h"

typedef struct { uint32_t tag, off, len; } CLDTable;

static inline uint16_t U16(const uint8_t *p) { return (uint16_t)(p[0] << 8 | p[1]); }
static inline uint32_t U32(const uint8_t *p) { return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3]; }
static inline void W16(NSMutableData *d, uint16_t v) { uint8_t b[2] = {v >> 8, v & 0xFF}; [d appendBytes:b length:2]; }
static inline void W32(NSMutableData *d, uint32_t v) { uint8_t b[4] = {v >> 24, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF}; [d appendBytes:b length:4]; }
static inline void P16(uint8_t *p, uint16_t v) { p[0] = v >> 8; p[1] = v & 0xFF; }
static inline uint32_t TAG(const char *s) { return (uint32_t)s[0] << 24 | (uint32_t)s[1] << 16 | (uint32_t)s[2] << 8 | (uint32_t)s[3]; }

static const CLDTable *CLDFind(const CLDTable *t, int n, const char *tag) {
    uint32_t want = TAG(tag);
    for (int i = 0; i < n; i++) if (t[i].tag == want) return &t[i];
    return NULL;
}

BOOL CLDFontIsCBDT(NSData *font) {
    const uint8_t *b = font.bytes;
    if (font.length < 12) return NO;
    int n = U16(b + 4);
    BOOL cbdt = NO, sbix = NO;
    for (int i = 0; i < n && 12ULL + (uint64_t)i * 16ULL + 16ULL <= (uint64_t)font.length; i++) {
        uint32_t tag = U32(b + 12 + i * 16);
        if (tag == TAG("CBDT")) cbdt = YES;
        if (tag == TAG("sbix")) sbix = YES;
    }
    return cbdt && !sbix;
}

// A font made by the 0.65–0.66 converter (sbix, empty glyph boxes — iOS drew nothing): re-made.
BOOL CLDFontIsOldConversion(NSData *font) {
    const uint8_t *b = font.bytes;
    if (font.length < 12) return NO;
    int n = U16(b + 4);
    BOOL sbix = NO, cbdt = NO;
    uint32_t glyfLen = UINT32_MAX;
    for (int i = 0; i < n && 12ULL + (uint64_t)i * 16ULL + 16ULL <= (uint64_t)font.length; i++) {
        uint32_t tag = U32(b + 12 + i * 16);
        if (tag == TAG("sbix")) sbix = YES;
        if (tag == TAG("CBDT")) cbdt = YES;
        if (tag == TAG("glyf")) glyfLen = U32(b + 12 + i * 16 + 12);
    }
    return sbix && !cbdt && glyfLen <= 4;
}

// A TrueType font from its tables (tag → data): sorted directory, table checksums, and
// head.checkSumAdjustment = 0xB1B0AFBA − sum of the whole font (as every font tool writes it).
static NSData *CLDAssembleFont(NSDictionary<NSNumber *, NSData *> *outData, uint32_t sfnt) {
    static const uint64_t kMaxFontBytes = 160ULL * 1024 * 1024;
    if (outData.count == 0 || outData.count > 128) return nil;
    uint64_t estTotal = 12ULL + 16ULL * (uint64_t)outData.count;
    for (NSData *d in outData.allValues) {
        uint64_t padded = ((uint64_t)d.length + 3ULL) & ~3ULL;
        if (padded > kMaxFontBytes || estTotal + padded > kMaxFontBytes) return nil;
        estTotal += padded;
    }
    NSMutableArray *outTags = [NSMutableArray array];
    [outTags addObjectsFromArray:[outData.allKeys sortedArrayUsingSelector:@selector(compare:)]];
    uint16_t n = (uint16_t)outTags.count, sr = 1, es = 0;
    while (sr * 2 <= n) { sr *= 2; es++; }
    NSMutableData *out = [NSMutableData data];
    W32(out, sfnt); W16(out, n); W16(out, sr * 16); W16(out, es); W16(out, n * 16 - sr * 16);
    uint64_t off = 12ULL + 16ULL * n, headAt = 0;
    NSMutableData *body = [NSMutableData data];
    for (NSNumber *t in outTags) {
        NSData *d = outData[t];
        NSMutableData *pad = [d mutableCopy];
        while (pad.length % 4) [pad appendBytes:"\0" length:1];
        const uint8_t *q = pad.bytes;
        uint32_t sum = 0;
        for (NSUInteger k = 0; k < pad.length; k += 4) sum += U32(q + k);
        uint64_t tblOff = off + (uint64_t)body.length;
        if (tblOff > UINT32_MAX || d.length > UINT32_MAX) return nil;
        if (t.unsignedIntValue == TAG("head") && d.length >= 12) headAt = tblOff;
        W32(out, t.unsignedIntValue); W32(out, sum); W32(out, (uint32_t)tblOff); W32(out, (uint32_t)d.length);
        [body appendData:pad];
    }
    [out appendData:body];
    // head.checkSumAdjustment = 0xB1B0AFBA − sum of the whole font (as every font tool writes it).
    if (headAt && headAt + 12ULL <= (uint64_t)out.length) {
        const uint8_t *q = out.bytes;
        uint32_t all = 0;
        for (NSUInteger k = 0; k + 4 <= out.length; k += 4) all += U32(q + k);
        uint32_t adj = 0xB1B0AFBAu - all;
        uint8_t ab[4] = {adj >> 24, (adj >> 16) & 0xFF, (adj >> 8) & 0xFF, adj & 0xFF};
        [out replaceBytesInRange:NSMakeRange((NSUInteger)headAt + 8, 4) withBytes:ab];
    }
    return out;
}

// nil when the font has no CBDT bitmaps (or is damaged): nothing to do.
NSData *CLDConvertCBDTToSbix(NSData *font) {
    const uint8_t *b = font.bytes;
    NSUInteger L = font.length;
    if (L < 12 || !CLDFontIsCBDT(font)) return nil;
    int nt = U16(b + 4);
    if (nt <= 0 || nt > 64 || 12ULL + (uint64_t)nt * 16ULL > (uint64_t)L) return nil;
    CLDTable *tabs = calloc((size_t)nt, sizeof(CLDTable));
    if (!tabs) return nil;
    for (int i = 0; i < nt; i++) {
        const uint8_t *r = b + 12 + i * 16;
        tabs[i] = (CLDTable){U32(r), U32(r + 8), U32(r + 12)};
        if ((uint64_t)tabs[i].off + tabs[i].len > L) { free(tabs); return nil; }
    }
    const CLDTable *cblc = CLDFind(tabs, nt, "CBLC"), *cbdt = CLDFind(tabs, nt, "CBDT"), *head = CLDFind(tabs, nt, "head"),
                   *hhea = CLDFind(tabs, nt, "hhea"), *hmtx = CLDFind(tabs, nt, "hmtx"), *maxp = CLDFind(tabs, nt, "maxp"),
                   *os2 = CLDFind(tabs, nt, "OS/2");
    if (!cblc || !cbdt || !head || !hhea || !hmtx || !maxp || cblc->len < 8 || cbdt->len < 4 || head->len < 54 || hhea->len < 36 || maxp->len < 6) { free(tabs); return nil; }
    const uint8_t *C = b + cblc->off, *D = b + cbdt->off;
    uint16_t N = U16(b + maxp->off + 4), upem = U16(b + head->off + 18);
    uint32_t nSizes = U32(C + 4);
    if (!N || !upem || !nSizes || 8 + (uint64_t)nSizes * 48 > cblc->len) { free(tabs); return nil; }
    const uint8_t *cEnd = C + cblc->len;
    // the biggest strike
    uint32_t best = 0;
    for (uint32_t i = 1; i < nSizes; i++) if (C[8 + i * 48 + 45] > C[8 + best * 48 + 45]) best = i;
    const uint8_t *bs = C + 8 + best * 48;
    uint32_t arrOff = U32(bs), nSub = U32(bs + 8);
    if (arrOff > cblc->len || nSub > 1024) { free(tabs); return nil; }
    // per glyph: PNG range in the font + picture size
    uint32_t *pngOff = calloc(N, 4), *pngLen = calloc(N, 4);
    uint8_t *gw = calloc(N, 1), *gh = calloc(N, 1);
    if (!pngOff || !pngLen || !gw || !gh) { free(tabs); free(pngOff); free(pngLen); free(gw); free(gh); return nil; }
    uint64_t subWork = 0;
    for (uint32_t s = 0; s < nSub; s++) {
        if ((uint64_t)arrOff + (uint64_t)s * 8 + 8 > cblc->len) break;
        const uint8_t *e = C + arrOff + s * 8;
        uint16_t first = U16(e), last = U16(e + 2);
        uint32_t subRel = U32(e + 4);
        if ((uint64_t)arrOff + subRel + 8 > cblc->len || last < first) continue;
        const uint8_t *sub = C + arrOff + subRel;
        uint16_t ixFmt = U16(sub), imgFmt = U16(sub + 2);
        uint32_t dataOff = U32(sub + 4);
        uint8_t bigH = 0, bigW = 0;
        for (uint32_t g = first; g <= last && g < N; g++) {
            if (++subWork > 262144ULL) { free(tabs); free(pngOff); free(pngLen); free(gw); free(gh); return nil; }
            uint64_t at64 = 0, len64 = 0;
            BOOL have = NO;
            if (ixFmt == 1) {
                if (sub + 16 + (uint64_t)(g - first) * 4 > cEnd) break;
                uint32_t o0 = U32(sub + 8 + (g - first) * 4), o1 = U32(sub + 12 + (g - first) * 4);
                at64 = (uint64_t)dataOff + o0; len64 = o1 > o0 ? (uint64_t)(o1 - o0) : 0; have = o1 > o0;
            } else if (ixFmt == 3) {
                if (sub + 12 + (uint64_t)(g - first) * 2 > cEnd) break;
                uint32_t o0 = U16(sub + 8 + (g - first) * 2), o1 = U16(sub + 10 + (g - first) * 2);
                at64 = (uint64_t)dataOff + o0; len64 = o1 > o0 ? (uint64_t)(o1 - o0) : 0; have = o1 > o0;
            } else if (ixFmt == 2) {
                if (sub + 14 > cEnd) break;
                uint32_t sz = U32(sub + 8); bigH = sub[12]; bigW = sub[13];
                at64 = (uint64_t)dataOff + (uint64_t)sz * (uint64_t)(g - first); len64 = sz; have = sz > 0;
            } else break;   // 4 / 5 handled below
            if (have && at64 + len64 >= at64 && at64 + len64 <= cbdt->len) {
                const uint8_t *im = D + at64;
                uint32_t mlen = imgFmt == 17 ? 5 : imgFmt == 18 ? 8 : 0;
                if ((imgFmt == 17 || imgFmt == 18 || imgFmt == 19) && (uint64_t)mlen + 4 <= len64) {
                    uint8_t h = mlen ? im[0] : bigH, w = mlen ? im[1] : bigW;
                    uint32_t plen = U32(im + mlen);
                    uint64_t absOff = (uint64_t)cbdt->off + at64 + mlen + 4;
                    if ((uint64_t)mlen + 4 + plen <= len64 && absOff + plen <= L && absOff <= UINT32_MAX) {
                        pngOff[g] = (uint32_t)absOff; pngLen[g] = plen; gw[g] = w; gh[g] = h;
                    }
                }
            }
        }
        if (ixFmt == 4 || ixFmt == 5) {
            if (sub + (ixFmt == 4 ? 12 : 24) > cEnd) continue;
            if (!(imgFmt == 17 || imgFmt == 18 || imgFmt == 19)) continue;
            uint32_t cnt = U32(sub + (ixFmt == 4 ? 8 : 20)), sz = ixFmt == 5 ? U32(sub + 8) : 0;
            if (ixFmt == 5) { bigH = sub[12]; bigW = sub[13]; }
            for (uint32_t k = 0; k < cnt; k++) {
                if (++subWork > 262144ULL) { free(tabs); free(pngOff); free(pngLen); free(gw); free(gh); return nil; }
                uint32_t g = 0;
                uint64_t at64 = 0, len64 = 0;
                if (ixFmt == 4) {
                    if (sub + 12 + (uint64_t)k * 4 + 8 > cEnd) break;
                    const uint8_t *pr = sub + 12 + k * 4;
                    g = U16(pr); uint16_t o0 = U16(pr + 2), o1 = U16(pr + 6);
                    at64 = (uint64_t)dataOff + o0; len64 = o1 > o0 ? (uint64_t)(o1 - o0) : 0;
                } else {
                    if (sub + 24 + (uint64_t)k * 2 + 2 > cEnd) break;
                    g = U16(sub + 24 + k * 2); at64 = (uint64_t)dataOff + (uint64_t)sz * k; len64 = sz;
                }
                if (g >= N || !len64 || at64 + len64 < at64 || at64 + len64 > cbdt->len) continue;
                const uint8_t *im = D + at64;
                uint32_t mlen = imgFmt == 17 ? 5 : imgFmt == 18 ? 8 : 0;
                if ((uint64_t)mlen + 4 > len64) continue;
                uint32_t plen = U32(im + mlen);
                uint64_t absOff = (uint64_t)cbdt->off + at64 + mlen + 4;
                if ((uint64_t)mlen + 4 + plen > len64 || absOff + plen > L || absOff > UINT32_MAX) continue;
                pngOff[g] = (uint32_t)absOff; pngLen[g] = plen;
                gw[g] = mlen ? im[1] : bigW; gh[g] = mlen ? im[0] : bigH;
            }
        }
    }
    // Guard against glyph-aliasing amplification bombs (cap total sbix strike size at 128 MB).
    uint64_t totalSbixBytes = 4ULL + 4ULL * ((uint64_t)N + 1ULL);
    for (uint32_t g = 0; g < N; g++) {
        if (!pngLen[g]) continue;
        totalSbixBytes += 8ULL + (uint64_t)pngLen[g];
        if (totalSbixBytes > (128ULL * 1024 * 1024) || totalSbixBytes > UINT32_MAX) {
            free(tabs); free(pngOff); free(pngLen); free(gw); free(gh);
            return nil;
        }
    }
    // typical height → strike size (compute median strictly over positive heights to avoid typ == 0 -> ppem == 1 overflow)
    uint32_t hist[256] = {0}, count = 0;
    for (uint32_t g = 0; g < N; g++) if (pngLen[g] && gh[g] > 0) { hist[gh[g]]++; count++; }
    if (!count) { free(tabs); free(pngOff); free(pngLen); free(gw); free(gh); return nil; }
    uint32_t acc = 0, typ = 0;
    for (int h = 1; h < 256; h++) { acc += hist[h]; if (acc * 2 >= count) { typ = (uint32_t)h; break; } }
    if (typ == 0) { free(tabs); free(pngOff); free(pngLen); free(gw); free(gh); return nil; }
    uint16_t ppem = (uint16_t)MAX(1L, MIN(65535L, lround(typ / 0.92)));
    int16_t originY = (int16_t)MAX(-32768L, MIN(32767L, -lround(0.10 * ppem)));
    // sbix
    NSMutableData *sbix = [NSMutableData data];
    W16(sbix, 1); W16(sbix, 1); W32(sbix, 1); W32(sbix, 12);
    NSMutableData *strike = [NSMutableData data];
    W16(strike, ppem); W16(strike, 72);
    uint32_t pos = 4 + 4 * ((uint32_t)N + 1);
    for (uint32_t g = 0; g <= N; g++) {
        W32(strike, pos);
        if (g < N && pngLen[g]) pos += 8 + pngLen[g];
    }
    for (uint32_t g = 0; g < N; g++) {
        if (!pngLen[g]) continue;
        W16(strike, 0); W16(strike, (uint16_t)originY); W32(strike, TAG("png "));
        [strike appendBytes:b + pngOff[g] length:pngLen[g]];
    }
    [sbix appendData:strike];
    // hmtx: advances that match the pictures
    uint16_t nH = U16(b + hhea->off + 34);
    NSMutableData *hm = [NSMutableData data];
    uint16_t maxAdv = 0;
    for (uint32_t g = 0; g < N; g++) {
        uint32_t i = g < nH ? g : (uint32_t)nH - 1;
        uint16_t adv = (uint16_t)(nH && 4 * i + 2 <= hmtx->len ? U16(b + hmtx->off + 4 * i) : upem);
        if (pngLen[g]) {
            long rawAdv = lround((double)upem * gw[g] / ppem);
            adv = (uint16_t)MAX(0L, MIN(65535L, rawAdv));
        }
        maxAdv = MAX(maxAdv, adv);
        W16(hm, adv); W16(hm, 0);
    }
    int16_t asc = (int16_t)lround(0.95 * upem), desc = (int16_t)-lround(0.27 * upem);
    NSMutableData *hh = [NSMutableData dataWithBytes:b + hhea->off length:hhea->len];
    uint8_t *hp = hh.mutableBytes;
    P16(hp + 4, (uint16_t)asc); P16(hp + 6, (uint16_t)desc); P16(hp + 8, 0); P16(hp + 10, maxAdv); P16(hp + 34, N);
    // glyf (0.67, owner: «вообще не отображаются»): every picture gets a zero-area outline — a 2-point
    // line, nothing to fill — whose box IS the picture's box. CoreText places / clips colour glyphs by
    // the glyph's box; 0.65 left every box empty, so nothing was drawn.
    NSMutableData *glyf = [NSMutableData data];
    uint32_t *starts = calloc((size_t)N + 1, 4);
    if (!starts) { free(tabs); free(pngOff); free(pngLen); free(gw); free(gh); return nil; }
    long yLowRaw = lround((double)originY * upem / ppem);
    int16_t yLow = (int16_t)MAX(-32768L, MIN(32767L, yLowRaw)), bxMax = 0, byMin = 0, byMax = 0;
    for (uint32_t g = 0; g < N; g++) {
        starts[g] = (uint32_t)glyf.length;
        if (!pngLen[g]) continue;
        long x1Raw = lround((double)upem * gw[g] / ppem);
        long y1Raw = (long)yLow + lround((double)upem * gh[g] / ppem);
        int16_t x1 = (int16_t)MAX(0L, MIN(32767L, x1Raw));
        int16_t y0 = yLow;
        int16_t y1 = (int16_t)MAX((long)y0, MIN(32767L, y1Raw));
        long dyRaw = (long)y1 - (long)y0;
        if (dyRaw > 32767L) { y1 = (int16_t)(y0 + 32767); dyRaw = 32767L; }
        W16(glyf, 1); W16(glyf, 0); W16(glyf, (uint16_t)y0); W16(glyf, (uint16_t)x1); W16(glyf, (uint16_t)y1);   // 1 contour + box
        W16(glyf, 1); W16(glyf, 0);                                                                              // endPts {1}, no instructions
        uint8_t fl[2] = {1, 1};                                                                                  // 2 on-curve points, 16-bit deltas
        [glyf appendBytes:fl length:2];
        W16(glyf, 0); W16(glyf, (uint16_t)x1);                                                                    // x: 0 → x1
        W16(glyf, (uint16_t)y0); W16(glyf, (uint16_t)(int16_t)dyRaw);                                             // y: y0 → y1
        bxMax = MAX(bxMax, x1); byMin = MIN(byMin, y0); byMax = MAX(byMax, y1);
    }
    starts[N] = (uint32_t)glyf.length;
    BOOL longLoca = glyf.length > 0x1FFFC;
    NSMutableData *loca = [NSMutableData data];
    for (uint32_t g = 0; g <= N; g++) { if (longLoca) W32(loca, starts[g]); else W16(loca, (uint16_t)(starts[g] / 2)); }
    free(starts);
    NSMutableData *hd = [NSMutableData dataWithBytes:b + head->off length:head->len];
    uint8_t *hdp = hd.mutableBytes;
    memset(hdp + 8, 0, 4);                                  // checkSumAdjustment: set below, over the whole font
    P16(hdp + 50, longLoca ? 1 : 0);                        // indexToLocFormat
    P16(hdp + 36, 0); P16(hdp + 38, (uint16_t)byMin); P16(hdp + 40, (uint16_t)bxMax); P16(hdp + 42, (uint16_t)byMax);
    NSMutableData *os = os2 ? [NSMutableData dataWithBytes:b + os2->off length:os2->len] : nil;
    if (os.length >= 78) {
        uint8_t *op = os.mutableBytes;
        P16(op + 68, (uint16_t)asc); P16(op + 70, (uint16_t)desc); P16(op + 72, 0);
        P16(op + 74, (uint16_t)asc); P16(op + 76, (uint16_t)-desc);
    }
    NSMutableData *mx = [NSMutableData data];
    W32(mx, 0x00010000); W16(mx, N);
    uint16_t mf[13] = {2, 1, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0};   // maxPoints 2, maxContours 1 (the box outlines)
    for (int i = 0; i < 13; i++) W16(mx, mf[i]);
    // assemble: kept tables + the new ones, sorted by tag
    NSMutableDictionary<NSNumber *, NSData *> *outData = [NSMutableDictionary dictionary];
    NSSet *drop = [NSSet setWithArray:@[@(TAG("CBDT")), @(TAG("CBLC")), @(TAG("head")), @(TAG("hhea")), @(TAG("hmtx")), @(TAG("maxp")),
                                        @(TAG("OS/2")), @(TAG("glyf")), @(TAG("loca")), @(TAG("sbix")), @(TAG("DSIG"))]];
    uint64_t keptBytes = sbix.length + hm.length + hh.length + hd.length + mx.length + loca.length + glyf.length + os.length;
    for (int i = 0; i < nt; i++) {
        if ([drop containsObject:@(tabs[i].tag)]) continue;
        if (keptBytes + tabs[i].len > (160ULL * 1024 * 1024)) { free(tabs); free(pngOff); free(pngLen); free(gw); free(gh); return nil; }
        keptBytes += tabs[i].len;
        outData[@(tabs[i].tag)] = [NSData dataWithBytes:b + tabs[i].off length:tabs[i].len];
    }
    outData[@(TAG("sbix"))] = sbix; outData[@(TAG("hmtx"))] = hm; outData[@(TAG("hhea"))] = hh; outData[@(TAG("head"))] = hd;
    outData[@(TAG("maxp"))] = mx; outData[@(TAG("loca"))] = loca; outData[@(TAG("glyf"))] = glyf;
    if (os) outData[@(TAG("OS/2"))] = os;
    NSData *out = CLDAssembleFont(outData, 0x00010000);
    free(tabs); free(pngOff); free(pngLen); free(gw); free(gh);
    CLDLog(@"emoji font: CBDT → sbix, %u pictures, ppem %u", count, ppem);
    return out;
}

#pragma mark - spacing (0.69)

// 0.69 (owner's photo: «между эмодзи расстояние, хотя там нет пробелов»): invisible characters had
// a full emoji's width. Twemoji gives the joiner (U+200D) and the emoji selector (U+FE0F, after
// almost every ❤️ / ☺️) 0.92 em each, Noto / Blobmoji give the space 1.25 em. Their advances are set
// right: joiners, selectors and tag characters → 0, spaces → 0.3 em. hmtx gets one entry per glyph
// (Twemoji shares one advance between almost all of them), the font is written again.
static uint32_t CLDCmapGlyph(const uint8_t *b, size_t len, const CLDTable *cmap, uint32_t cp) {
    if (!cmap || cmap->len < 4 || (uint64_t)cmap->off + 4 > len) return 0;
    const uint8_t *c = b + cmap->off;
    int n = U16(c + 2);
    uint32_t best12 = 0, best4 = 0;
    for (int i = 0; i < n && 4ULL + (uint64_t)i * 8ULL + 8ULL <= (uint64_t)cmap->len; i++) {
        uint16_t pid = U16(c + 4 + i * 8), eid = U16(c + 6 + i * 8);
        uint32_t off = U32(c + 8 + i * 8);
        if ((uint64_t)cmap->off + off + 16 > len) continue;
        uint16_t fmt = U16(c + off);
        if (fmt == 12 && ((pid == 3 && eid == 10) || pid == 0) && !best12) best12 = off;
        if (fmt == 4 && ((pid == 3 && eid == 1) || pid == 0) && !best4) best4 = off;
    }
    if (best12) {
        const uint8_t *s = c + best12;
        uint32_t groups = U32(s + 12);
        if ((uint64_t)cmap->off + best12 + 16 + (uint64_t)groups * 12 > len) return 0;
        for (uint32_t g = 0; g < groups; g++) {
            const uint8_t *e = s + 16 + g * 12;
            uint32_t a = U32(e), z = U32(e + 4);
            if (cp >= a && cp <= z) return U32(e + 8) + (cp - a);
        }
        return 0;
    }
    if (!best4 || cp > 0xFFFF) return 0;
    const uint8_t *s = c + best4;
    uint32_t sub = U16(s + 2), segX2 = U16(s + 6);
    if ((uint64_t)cmap->off + best4 + sub > len || 16 + segX2 * 4 > sub) return 0;
    for (uint32_t i = 0; i < segX2 / 2; i++) {
        uint16_t end = U16(s + 14 + i * 2), start = U16(s + 16 + segX2 + i * 2);
        if (cp > end) continue;
        if (cp < start) return 0;
        int16_t delta = (int16_t)U16(s + 16 + segX2 * 2 + i * 2);
        uint16_t ro = U16(s + 16 + segX2 * 3 + i * 2);
        if (!ro) return (uint16_t)(cp + delta);
        uint32_t at = 16 + segX2 * 3 + i * 2 + ro + (cp - start) * 2;
        if (at + 2 > sub) return 0;
        uint16_t gl = U16(s + at);
        return gl ? (uint16_t)(gl + delta) : 0;
    }
    return 0;
}

// The font with those advances fixed, or nil when nothing needed it (or it can't be read).
NSData *CLDEmojiFixSpacing(NSData *font) {
    const uint8_t *b = font.bytes;
    size_t len = font.length;
    if (len < 12) return nil;
    uint32_t ver = U32(b);
    if (ver != 0x00010000 && ver != TAG("true") && ver != TAG("OTTO")) return nil;   // not a single font (a collection)
    int n = U16(b + 4);
    if (n <= 0 || n > 64 || 12ULL + (uint64_t)n * 16ULL > (uint64_t)len) return nil;
    CLDTable t[64];
    for (int i = 0; i < n; i++) {
        const uint8_t *r = b + 12 + i * 16;
        t[i] = (CLDTable){ U32(r), U32(r + 8), U32(r + 12) };
        if ((uint64_t)t[i].off + t[i].len > len) return nil;
    }
    const CLDTable *cmap = CLDFind(t, n, "cmap"), *hmtx = CLDFind(t, n, "hmtx"), *hhea = CLDFind(t, n, "hhea"),
                   *head = CLDFind(t, n, "head"), *maxp = CLDFind(t, n, "maxp");
    if (!cmap || !hmtx || !hhea || !head || !maxp || hhea->len < 36 || head->len < 54 || maxp->len < 6) return nil;
    uint32_t upem = U16(b + head->off + 18), nH = U16(b + hhea->off + 34), N = U16(b + maxp->off + 4);
    if (!upem || !nH || nH > N || (uint64_t)nH * 4 + (uint64_t)(N - nH) * 2 > hmtx->len) return nil;
    uint16_t *adv = calloc(N, sizeof(uint16_t)), *lsb = calloc(N, sizeof(uint16_t));
    if (!adv || !lsb) { free(adv); free(lsb); return nil; }
    const uint8_t *h = b + hmtx->off;
    for (uint32_t g = 0; g < N; g++) {
        adv[g] = U16(h + 4 * MIN(g, nH - 1));
        lsb[g] = g < nH ? U16(h + 4 * g + 2) : U16(h + 4 * nH + 2 * (g - nH));
    }
    BOOL changed = NO;
    uint32_t zero[] = {0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF};
    for (size_t k = 0; k < sizeof zero / sizeof zero[0] + 16 + 96; k++) {
        uint32_t cp = k < 5 ? zero[k] : k < 21 ? 0xFE00 + (uint32_t)(k - 5) : 0xE0020 + (uint32_t)(k - 21);
        uint32_t g = CLDCmapGlyph(b, len, cmap, cp);
        if (g && g < N && adv[g]) { adv[g] = 0; changed = YES; }
    }
    for (int k = 0; k < 2; k++) {
        uint32_t g = CLDCmapGlyph(b, len, cmap, k ? 0xA0 : 0x20);
        if (g && g < N && adv[g] > upem / 2) { adv[g] = (uint16_t)lround(upem * 0.3); changed = YES; }
    }
    if (!changed) { free(adv); free(lsb); return nil; }
    NSMutableData *hm = [NSMutableData dataWithCapacity:N * 4];
    for (uint32_t g = 0; g < N; g++) { W16(hm, adv[g]); W16(hm, lsb[g]); }
    free(adv); free(lsb);
    NSMutableData *hh = [NSMutableData dataWithBytes:b + hhea->off length:hhea->len];
    P16((uint8_t *)hh.mutableBytes + 34, (uint16_t)N);
    NSMutableData *hd = [NSMutableData dataWithBytes:b + head->off length:head->len];
    memset((uint8_t *)hd.mutableBytes + 8, 0, 4);
    NSMutableDictionary<NSNumber *, NSData *> *out = [NSMutableDictionary dictionary];
    uint64_t totalOutBytes = hm.length + hh.length + hd.length;
    for (int i = 0; i < n; i++) {
        if (t[i].tag == TAG("DSIG") || t[i].tag == TAG("hmtx") || t[i].tag == TAG("hhea") || t[i].tag == TAG("head")) continue;   // a signature no longer matches
        if (totalOutBytes + t[i].len > (160ULL * 1024 * 1024)) return nil;
        totalOutBytes += t[i].len;
        out[@(t[i].tag)] = [NSData dataWithBytes:b + t[i].off length:t[i].len];
    }
    out[@(TAG("hmtx"))] = hm; out[@(TAG("hhea"))] = hh; out[@(TAG("head"))] = hd;
    return CLDAssembleFont(out, ver);
}
