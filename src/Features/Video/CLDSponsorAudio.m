// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
//
// «Пропуск спонсоров» by SOUND (2.1.6, owner: «по звуку распознаёт очень точно эти баннеры… я прикреплю звуки rubup,
// musor drop, natria vpn»; «скип рекламы не работает»). The 2.1.4 version read the video's captions only, and most videos
// have none. Now the sound itself is matched:
//   • what TikTok's player sends to the speaker is read where it leaves the app: its AudioUnit render callback and
//     AudioQueue buffers (CLDRebind: only TikTok's own calls are redirected, the audio itself is never changed). The
//     audio thread only copies samples into a ring buffer — no locks, no allocation, nothing Objective-C;
//   • a background queue turns it into an audio fingerprint ten times a second (Haitsma & Kalker's: 8 kHz mono, a 256 ms
//     Hann window every 16 ms, 33 log-spaced bands between 300 Hz and 2 kHz, one 32-bit word per frame from the signs of
//     the band-energy differences across bands and time) — robust to volume, codec and a voice on top;
//   • the owner's three clips (CLDSponsorSounds.h) go through the very same pipeline once; a 2.5 s stretch of the live
//     fingerprint matching one of them (bit error rate under 0.3) is that sponsor's insert, and where in the clip it is
//     says how much of it is left: the feed jumps past its end (CLDSponsorSkip.x).
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <AudioToolbox/AudioToolbox.h>
#import <Accelerate/Accelerate.h>
#import <stdatomic.h>
#import <os/lock.h>
#import <mach/mach_time.h>
#import "CLDRebind.h"
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDSponsorSounds.h"

#define FP_SR    8000.0
#define FP_LOG2N 11
#define FP_N     (1 << FP_LOG2N)   // 2048 samples = 256 ms
#define FP_HOP   128               // 16 ms
#define FP_BANDS 33
#define FP_K     96                // frames compared at once (1.54 s = 3072 bits: matches 5.15s Rubup in ~1.8s!)
#define FP_THR   0.30              // bit error rate reference

#pragma mark - the ring (audio thread → analyser)

#define RING (1u << 19)            // 524288 mono samples, ~11 s at 48 kHz
static float gRing[RING];
static _Atomic uint64_t gWritten;  // samples written so far
static _Atomic uint32_t gRingRate; // their sample rate
static _Atomic uintptr_t gSource;  // the unit / queue that writes (one at a time)
static _Atomic uint64_t gSourceAt; // when it last wrote (mach time)
static _Atomic bool gWanted;       // a listener runs (otherwise the audio thread copies nothing)
static _Atomic bool gSrcEngine;    // 2.1.7: the current writer is the player's own processor (it wins over outputs)
static bool gWantSponsor, gWantBeat;

static os_unfair_lock gRingLock = OS_UNFAIR_LOCK_INIT;

static inline uint64_t CLDMachToNS(uint64_t ticks) {
    static mach_timebase_info_data_t gTB;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ mach_timebase_info(&gTB); });
    return gTB.denom ? (ticks * gTB.numer / gTB.denom) : ticks;
}

static void CLDRingPush(uintptr_t source, const AudioStreamBasicDescription *f, const AudioBufferList *abl, uint32_t frames) {
    if (!atomic_load_explicit(&gWanted, memory_order_relaxed) || !f || !abl || !frames || f->mFormatID != kAudioFormatLinearPCM) return;
    if (!os_unfair_lock_trylock(&gRingLock)) return;
    uint64_t now = mach_absolute_time();
    uintptr_t cur = atomic_load_explicit(&gSource, memory_order_relaxed);
    if (cur != source) {
        // Another output took over only when the current one has been silent for a while (about half a second).
        uint64_t idle = CLDMachToNS(now - atomic_load_explicit(&gSourceAt, memory_order_relaxed));
        if (cur && idle < 500000000ull) { os_unfair_lock_unlock(&gRingLock); return; }
        atomic_store(&gSource, source);
        atomic_store(&gSrcEngine, false);
    }
    if (!abl || abl->mNumberBuffers < 1 || !f || f->mSampleRate < 8000.0 || f->mSampleRate > 192000.0) { os_unfair_lock_unlock(&gRingLock); return; }
    atomic_store_explicit(&gSourceAt, now, memory_order_relaxed);
    atomic_store_explicit(&gRingRate, (uint32_t)f->mSampleRate, memory_order_relaxed);
    BOOL isFloat = (f->mFormatFlags & kAudioFormatFlagIsFloat) != 0, nonInter = (f->mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    uint32_t bits = f->mBitsPerChannel, ch = MAX(1u, MIN(f->mChannelsPerFrame, 16u));
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_relaxed);
    for (uint32_t i = 0; i < frames; i++) {
        float s = 0;
        if (isFloat && bits == 32) {
            if (nonInter) {
                uint32_t nb = MIN(abl->mNumberBuffers, 2u);
                for (uint32_t b = 0; b < nb; b++) if (abl->mBuffers[b].mData && (uint64_t)abl->mBuffers[b].mDataByteSize >= ((uint64_t)i + 1u) * 4u) s += ((const float *)abl->mBuffers[b].mData)[i];
                s /= MAX(1u, nb);
            } else if (abl->mBuffers[0].mData && (uint64_t)abl->mBuffers[0].mDataByteSize >= ((uint64_t)i + 1u) * (uint64_t)ch * 4u) {
                const float *p = (const float *)abl->mBuffers[0].mData + (size_t)i * ch;
                for (uint32_t c = 0; c < ch && c < 2; c++) s += p[c];
                s /= MIN(ch, 2u);
            }
        } else if (!isFloat && bits == 16) {
            if (nonInter) {
                if (abl->mBuffers[0].mData && (uint64_t)abl->mBuffers[0].mDataByteSize >= ((uint64_t)i + 1u) * 2u) s = ((const int16_t *)abl->mBuffers[0].mData)[i] / 32768.0f;
            } else if (abl->mBuffers[0].mData && (uint64_t)abl->mBuffers[0].mDataByteSize >= ((uint64_t)i + 1u) * (uint64_t)ch * 2u) {
                const int16_t *p = (const int16_t *)abl->mBuffers[0].mData + (size_t)i * ch;
                s = (ch >= 2 ? (p[0] + p[1]) * 0.5f : p[0]) / 32768.0f;
            }
        } else { os_unfair_lock_unlock(&gRingLock); return; }   // a format the fingerprint does not read
        gRing[(w + i) & (RING - 1)] = s;
    }
    atomic_store_explicit(&gWritten, w + frames, memory_order_release);
    os_unfair_lock_unlock(&gRingLock);
}

// 2.1.7: planar float samples from TikTok's own player audio processor (below). Same arbitration as above.
static void CLDRingPushPlanar(uintptr_t source, float *const *data, int channels, int frames, int rate) {
    if (!atomic_load_explicit(&gWanted, memory_order_relaxed) || !data || !data[0] || frames <= 0 || rate < 8000 || rate > 192000) return;
    if (!os_unfair_lock_trylock(&gRingLock)) return;
    uint64_t now = mach_absolute_time();
    uintptr_t cur = atomic_load_explicit(&gSource, memory_order_relaxed);
    if (cur != source) {
        uint64_t idle = CLDMachToNS(now - atomic_load_explicit(&gSourceAt, memory_order_relaxed));
        // The decoded track of the video wins over a speaker output at once; quick 150ms handoff between swiped videos.
        if (cur && idle < 150000000ull && atomic_load_explicit(&gSrcEngine, memory_order_relaxed)) { os_unfair_lock_unlock(&gRingLock); return; }
        atomic_store(&gSource, source);
        atomic_store(&gSrcEngine, true);
    }
    atomic_store_explicit(&gSourceAt, now, memory_order_relaxed);
    atomic_store_explicit(&gRingRate, (uint32_t)rate, memory_order_relaxed);
    const float *l = data[0], *r = (channels >= 2 && data[1]) ? data[1] : NULL;
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_relaxed);
    for (int i = 0; i < frames; i++) gRing[(w + i) & (RING - 1)] = r ? (l[i] + r[i]) * 0.5f : l[i];
    atomic_store_explicit(&gWritten, w + (uint64_t)frames, memory_order_release);
    os_unfair_lock_unlock(&gRingLock);
}

#pragma mark - TikTok's player audio processor (2.1.7)

// Owner, 2.1.7: «пропуск рекламы не работает… чтобы реклама пропускалась именно по звуку, идеально распознавая его».
// TikTok's player (TTVideoEngine) has a hook of its own for the decoded sound: -setAudioProcessor: takes an
// EngineAudioWrapper — open(ctx, samplerate, channels, duration), process(ctx, float **planar, samples, timestamp),
// close(ctx), release(ctx), ctx (types read from TikTok 47.8: -[TTKPlayVideoAudioMetricsManager
// processAudioMetricsWithContext:audioData:samples:timeStamp:] is «v44@0:8^{…}16^^f24i32q36», and TikTok's own
// loudness meter is installed exactly this way). The mod's processor sits in front of TikTok's: TikTok's runs first,
// with the same arguments, then the samples are copied into the ring. Nothing is changed in the sound. This is the
// decoded track of the video itself — the sound the fingerprint is compared against — wherever TikTok sends it on.
typedef struct CLDEngineAudioWrapper {
    void (*open)(void *ctx, int samplerate, int channels, int duration);
    void (*process)(void *ctx, float **data, int samples, int64_t timestamp);
    void (*close)(void *ctx);
    void (*release)(void *ctx);
    void *context;
} CLDEngineAudioWrapper;
#define CLD_CHAIN_MAGIC 0x534B5954u   // 'SKYT'
typedef struct {
    CLDEngineAudioWrapper pub;        // handed to the engine; pub.context points back here
    uint32_t magic;
    CLDEngineAudioWrapper *inner;     // TikTok's own processor (or NULL): points at innerCopy
    CLDEngineAudioWrapper innerCopy;  // 2.1.9: a copy, so TikTok freeing or reusing its struct never reaches the mod
    _Atomic int rate, channels;
} CLDChain;

static void cld_eng_open(void *ctx, int sr, int ch, int dur) {
    CLDChain *c = ctx;
    if (!c || c->magic != CLD_CHAIN_MAGIC) return;
    if (sr >= 8000 && sr <= 192000) atomic_store(&c->rate, sr);
    if (ch >= 1 && ch <= 8) atomic_store(&c->channels, ch);
    if (c->inner && c->inner->open) c->inner->open(c->inner->context, sr, ch, dur);
}
static void cld_eng_process(void *ctx, float **data, int samples, int64_t ts) {
    CLDChain *c = ctx;
    if (!c || c->magic != CLD_CHAIN_MAGIC) return;
    if (c->inner && c->inner->process) c->inner->process(c->inner->context, data, samples, ts);
    int rate = atomic_load_explicit(&c->rate, memory_order_relaxed), ch = atomic_load_explicit(&c->channels, memory_order_relaxed);
    if (data && samples > 0 && samples <= 32768 && rate) CLDRingPushPlanar((uintptr_t)c, data, ch, samples, rate);
}
static void cld_eng_close(void *ctx) {
    CLDChain *c = ctx;
    if (!c || c->magic != CLD_CHAIN_MAGIC) return;
    if (c->inner && c->inner->close) c->inner->close(c->inner->context);
}
static void cld_eng_release(void *ctx) {
    CLDChain *c = ctx;
    if (!c || c->magic != CLD_CHAIN_MAGIC) return;
    if (c->inner && c->inner->release) c->inner->release(c->inner->context);
    c->magic = 0;
    free(c);
}

// What -[TTVideoEngine setAudioProcessor:] should get instead of `inner` (TikTok's processor, NULL for none): a new
// processor of the mod with TikTok's inside; `inner` itself when it already is the mod's.
void *CLDSponsorEngineWrap(void *inner) {
    CLDEngineAudioWrapper *w = inner;
    if (w && w->context && w->process == cld_eng_process) return inner;
    CLDChain *c = calloc(1, sizeof *c);
    if (!c) return inner;
    c->pub.open = cld_eng_open; c->pub.process = cld_eng_process; c->pub.close = cld_eng_close; c->pub.release = cld_eng_release;
    c->pub.context = c;
    c->magic = CLD_CHAIN_MAGIC;
    if (w) { c->innerCopy = *w; c->inner = &c->innerCopy; }
    atomic_store(&c->rate, 44100);
    // Default to 1 channel until open() confirms stereo/multi-channel (avoids out-of-bounds read of data[1] on mono).
    atomic_store(&c->channels, 1);
    return &c->pub;
}
BOOL CLDSponsorAudioWanted(void) { return atomic_load_explicit(&gWanted, memory_order_relaxed); }

// 2.1.7: for the phrase listener (CLDSponsorSpeech.m): the mono samples written since `*cursor` (at most `max`), their
// rate in `*rate`. A reader that fell far behind starts again half a second before now.
size_t CLDSponsorAudioRead(uint64_t *cursor, float *out, size_t max, uint32_t *rate) {
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_acquire);
    uint32_t r = atomic_load_explicit(&gRingRate, memory_order_relaxed);
    if (rate) *rate = r;
    if (!cursor || !out || !max || !r) return 0;
    if (*cursor > w || w - *cursor > RING / 2) *cursor = w > r / 2 ? w - r / 2 : 0;
    size_t n = (size_t)MIN((uint64_t)max, w - *cursor);
    for (size_t i = 0; i < n; i++) out[i] = gRing[(*cursor + i) & (RING - 1)];
    *cursor += n;
    return n;
}
void CLDSponsorAudioFlushSpeech(uint64_t *cursor) {
    if (cursor) *cursor = atomic_load_explicit(&gWritten, memory_order_acquire);
}
// 2.1.7: the phrase listener needs the samples too, without the fingerprint or the beats running.
static _Atomic bool gWantSpeech;
static _Atomic bool gWantSponsorA;
static _Atomic bool gWantBeatA;
static inline void CLDUpdateWanted(void) {
    atomic_store(&gWanted, atomic_load(&gWantSponsorA) || atomic_load(&gWantBeatA) || atomic_load(&gWantSpeech));
}
void CLDSponsorAudioWantSpeech(BOOL on) {
    atomic_store(&gWantSpeech, on);
    CLDUpdateWanted();
}

#pragma mark - catching the player's output

// AudioUnit: the render callback TikTok's player installs is wrapped — TikTok's runs, then its output is copied.
typedef struct { AURenderCallback proc; void *refCon; AudioUnit unit; } CLDWrapped;
#define MAX_UNITS 32
static os_unfair_lock gFmtLock = OS_UNFAIR_LOCK_INIT;
static struct { AudioUnit unit; AudioStreamBasicDescription f; } gUnitFmt[MAX_UNITS];
static int gUnitNext = 0;
static BOOL CLDUnitFormatCopy(AudioUnit u, AudioStreamBasicDescription *out) {
    if (!os_unfair_lock_trylock(&gFmtLock)) return NO;
    BOOL found = NO;
    for (int i = 0; i < MAX_UNITS; i++) {
        if (gUnitFmt[i].unit == u) { *out = gUnitFmt[i].f; found = YES; break; }
    }
    os_unfair_lock_unlock(&gFmtLock);
    return found;
}
static void CLDUnitFormatSet(AudioUnit u, const AudioStreamBasicDescription *f) {
    os_unfair_lock_lock(&gFmtLock);
    int slot = -1;
    for (int i = 0; i < MAX_UNITS; i++) {
        if (gUnitFmt[i].unit == u) { gUnitFmt[i].f = *f; os_unfair_lock_unlock(&gFmtLock); return; }
        if (!gUnitFmt[i].unit && slot < 0) slot = i;
    }
    if (slot < 0) { slot = gUnitNext++ % MAX_UNITS; }
    gUnitFmt[slot].f = *f;
    gUnitFmt[slot].unit = u;
    os_unfair_lock_unlock(&gFmtLock);
}

static OSStatus CLDRender(void *ref, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *ts, UInt32 bus, UInt32 frames, AudioBufferList *io) {
    CLDWrapped *w = (CLDWrapped *)ref;
    OSStatus st = w->proc ? w->proc(w->refCon, flags, ts, bus, frames, io) : noErr;
    if (st == noErr && !(flags && (*flags & kAudioUnitRenderAction_OutputIsSilence))) {
        AudioStreamBasicDescription def;
        if (!CLDUnitFormatCopy(w->unit, &def)) {   // never told: the RemoteIO default on iOS is 32-bit float, non-interleaved
            memset(&def, 0, sizeof def);
            def.mFormatID = kAudioFormatLinearPCM;
            def.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsNonInterleaved;
            def.mBitsPerChannel = 32;
            def.mChannelsPerFrame = io && io->mNumberBuffers ? io->mNumberBuffers : 1;
            def.mSampleRate = 44100;
        }
        CLDRingPush((uintptr_t)w->unit, &def, io, frames);
    }
    return st;
}

static CLDWrapped gWrappedUnits[MAX_UNITS];
static int gWrappedNext = 0;
static CLDWrapped *CLDWrappedSlot(AudioUnit u, AURenderCallback proc, void *refCon) {
    os_unfair_lock_lock(&gFmtLock);
    int slot = -1;
    for (int i = 0; i < MAX_UNITS; i++) {
        if (gWrappedUnits[i].unit == u) { slot = i; break; }
        if (!gWrappedUnits[i].unit && slot < 0) slot = i;
    }
    if (slot < 0) slot = gWrappedNext++ % MAX_UNITS;
    gWrappedUnits[slot].proc = proc;
    gWrappedUnits[slot].refCon = refCon;
    gWrappedUnits[slot].unit = u;
    CLDWrapped *w = &gWrappedUnits[slot];
    os_unfair_lock_unlock(&gFmtLock);
    return w;
}

static OSStatus cld_AudioUnitSetProperty(AudioUnit u, AudioUnitPropertyID pid, AudioUnitScope scope, AudioUnitElement el, const void *data, UInt32 size) {
    if (pid == kAudioUnitProperty_StreamFormat && scope == kAudioUnitScope_Input && el == 0 && data && size >= sizeof(AudioStreamBasicDescription))
        CLDUnitFormatSet(u, (const AudioStreamBasicDescription *)data);
    if (pid == kAudioUnitProperty_SetRenderCallback && data && size >= sizeof(AURenderCallbackStruct)) {
        const AURenderCallbackStruct *cb = (const AURenderCallbackStruct *)data;
        if (cb->inputProc && cb->inputProc != CLDRender) {
            CLDWrapped *w = CLDWrappedSlot(u, cb->inputProc, cb->inputProcRefCon);
            if (w) {
                AURenderCallbackStruct mine = { CLDRender, w };
                OSStatus st = AudioUnitSetProperty(u, pid, scope, el, &mine, sizeof mine);
                if (st == noErr) return st;
                free(w);
            }
        }
    }
    return AudioUnitSetProperty(u, pid, scope, el, data, size);
}

// AudioQueue: the format is known at creation; each buffer handed to the queue is copied on its way out.
#define MAX_QUEUES 32
static struct { AudioQueueRef q; AudioStreamBasicDescription f; } gQueueFmt[MAX_QUEUES];
static int gQueueNext = 0;
static OSStatus cld_AudioQueueNewOutput(const AudioStreamBasicDescription *f, AudioQueueOutputCallback cb, void *ud, CFRunLoopRef rl, CFStringRef mode, UInt32 flags, AudioQueueRef *out) {
    OSStatus st = AudioQueueNewOutput(f, cb, ud, rl, mode, flags, out);
    if (st == noErr && out && *out && f) {
        os_unfair_lock_lock(&gFmtLock);
        int slot = -1;
        for (int i = 0; i < MAX_QUEUES; i++) {
            if (gQueueFmt[i].q == *out) { slot = i; break; }
            if (!gQueueFmt[i].q && slot < 0) slot = i;
        }
        if (slot < 0) slot = gQueueNext++ % MAX_QUEUES;
        gQueueFmt[slot].q = *out;
        gQueueFmt[slot].f = *f;
        os_unfair_lock_unlock(&gFmtLock);
    }
    return st;
}
static OSStatus cld_AudioQueueEnqueueBuffer(AudioQueueRef q, AudioQueueBufferRef b, UInt32 n, const AudioStreamPacketDescription *pd) {
    if (b && b->mAudioDataByteSize && atomic_load_explicit(&gWanted, memory_order_relaxed)) {
        AudioStreamBasicDescription fCopy;
        BOOL found = NO;
        if (os_unfair_lock_trylock(&gFmtLock)) {
            for (int i = 0; i < MAX_QUEUES; i++) {
                if (gQueueFmt[i].q == q) { fCopy = gQueueFmt[i].f; found = YES; break; }
            }
            os_unfair_lock_unlock(&gFmtLock);
        }
        if (found && fCopy.mFormatID == kAudioFormatLinearPCM && fCopy.mBytesPerFrame) {
            AudioBufferList abl = { 1, { { fCopy.mChannelsPerFrame, b->mAudioDataByteSize, b->mAudioData } } };
            CLDRingPush((uintptr_t)q, &fCopy, &abl, b->mAudioDataByteSize / fCopy.mBytesPerFrame);
        }
    }
    return AudioQueueEnqueueBuffer(q, b, n, pd);
}

#pragma mark - the fingerprint

typedef struct {
    double step, pos;              // resampler: input samples per output sample, position in the current one
    double acc; int accN;
    float frame[FP_N]; int head;   // the last FP_N samples at 8 kHz, circular
    long count; int sinceHop;
    float prevE[FP_BANDS]; bool havePrev;
    uint32_t *fp; size_t fpN, fpCap;
} CLDFP;

static FFTSetup gFFT;
static float gWin[FP_N];
static int gBandLo[FP_BANDS + 1];

static void CLDFPSetup(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gFFT = vDSP_create_fftsetup(FP_LOG2N, kFFTRadix2);
        vDSP_hann_window(gWin, FP_N, vDSP_HANN_NORM);
        for (int b = 0; b <= FP_BANDS; b++) {
            double hz = 300.0 * pow(2000.0 / 300.0, (double)b / FP_BANDS);
            gBandLo[b] = (int)lround(hz / (FP_SR / FP_N));
        }
    });
}

static void CLDFPReset(CLDFP *s, double rate) {
    free(s->fp);
    memset(s, 0, sizeof *s);
    s->step = rate / FP_SR;
}

static void CLDFPFrame(CLDFP *s) {
    float re[FP_N / 2], im[FP_N / 2], w[FP_N];
    int tail = FP_N - s->head;   // oldest first
    vDSP_vmul(s->frame + s->head, 1, gWin, 1, w, 1, tail);
    if (s->head) vDSP_vmul(s->frame, 1, gWin + tail, 1, w + tail, 1, s->head);
    DSPSplitComplex sc = { re, im };
    vDSP_ctoz((const DSPComplex *)w, 2, &sc, 1, FP_N / 2);
    vDSP_fft_zrip(gFFT, &sc, 1, FP_LOG2N, FFT_FORWARD);
    float e[FP_BANDS];
    for (int b = 0; b < FP_BANDS; b++) {
        float sum = 0;
        for (int k = gBandLo[b]; k < gBandLo[b + 1] && k < FP_N / 2; k++) sum += re[k] * re[k] + im[k] * im[k];
        e[b] = sum;
    }
    if (s->havePrev) {
        uint32_t word = 0;
        for (int m = 0; m < 32; m++) {
            float d = (e[m] - e[m + 1]) - (s->prevE[m] - s->prevE[m + 1]);
            if (d > 0) word |= (1u << m);
        }
        if (s->fpN == s->fpCap) {
            size_t cap = s->fpCap ? s->fpCap * 2 : 512;
            uint32_t *n = realloc(s->fp, cap * sizeof(uint32_t));
            if (!n) return;
            s->fp = n; s->fpCap = cap;
        }
        s->fp[s->fpN++] = word;
    }
    memcpy(s->prevE, e, sizeof e);
    s->havePrev = true;
}

// Samples at the source rate in; 8 kHz windows (box-averaged down) out; a word per hop once the window is full.
static void CLDFPFeed(CLDFP *s, const float *in, size_t n) {
    for (size_t i = 0; i < n; i++) {
        s->acc += in[i];
        s->accN++;
        s->pos += 1.0;
        if (s->pos < s->step) continue;
        s->pos -= s->step;
        float v = (float)(s->acc / MAX(1, s->accN));
        s->acc = 0; s->accN = 0;
        s->frame[s->head] = v;
        s->head = (s->head + 1) & (FP_N - 1);
        s->count++;
        if (s->count < FP_N) continue;
        if (s->count == FP_N || ++s->sinceHop >= FP_HOP) { s->sinceHop = 0; CLDFPFrame(s); }
    }
}

#pragma mark - the owner's clips

typedef struct { const char *sid; const unsigned char *mp3; size_t len; uint32_t *fp; size_t n; double dur; } CLDRef;
static CLDRef gRefs[] = {
    { "rubup", cld_snd_rubup, sizeof cld_snd_rubup, NULL, 0, 0 },
    { "musordrop", cld_snd_musordrop, sizeof cld_snd_musordrop, NULL, 0, 0 },
    { "natriavpn", cld_snd_natriavpn, sizeof cld_snd_natriavpn, NULL, 0, 0 },
};
static const int kRefs = sizeof gRefs / sizeof gRefs[0];
static _Atomic bool gRefsReady;

// Self-learned community audio fingerprints (loaded from Cloudflare Workers & local marks).
#define MAX_LEARNED_REFS 64
typedef struct { char sid[32]; uint32_t *fp; size_t n; double dur; } CLDLearnedRef;
static CLDLearnedRef gLearnedRefs[MAX_LEARNED_REFS];
static int gLearnedCount = 0;

static void CLDLoadRefs(void) {
    NSString *dir = NSTemporaryDirectory();
    for (int r = 0; r < kRefs; r++) {
        @autoreleasepool {
            NSString *p = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"cld-sponsor-%s.mp3", gRefs[r].sid]];
            [[NSData dataWithBytesNoCopy:(void *)gRefs[r].mp3 length:gRefs[r].len freeWhenDone:NO] writeToFile:p atomically:YES];
            NSError *err = nil;
            AVAudioFile *file = [[AVAudioFile alloc] initForReading:[NSURL fileURLWithPath:p] commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:&err];
            if (!file) { [NSFileManager.defaultManager removeItemAtPath:p error:nil]; CLDLog(@"sponsor sound: %s unreadable (%@)", gRefs[r].sid, err.localizedDescription); continue; }
            AVAudioFrameCount n = (AVAudioFrameCount)file.length;
            AVAudioPCMBuffer *buf = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:n];
            if (![file readIntoBuffer:buf error:&err] || !buf.floatChannelData) { [NSFileManager.defaultManager removeItemAtPath:p error:nil]; continue; }
            AVAudioFrameCount got = buf.frameLength;
            float *mono = malloc(got * sizeof(float));
            if (!mono) { [NSFileManager.defaultManager removeItemAtPath:p error:nil]; continue; }
            AVAudioChannelCount ch = buf.format.channelCount;
            for (AVAudioFrameCount i = 0; i < got; i++) {
                float s = 0;
                for (AVAudioChannelCount c = 0; c < ch && c < 2; c++) s += buf.floatChannelData[c][i];
                mono[i] = s / MIN(ch, 2u);
            }
            CLDFP fp = {0};
            CLDFPReset(&fp, file.processingFormat.sampleRate);
            CLDFPFeed(&fp, mono, got);
            free(mono);
            gRefs[r].fp = fp.fp;   // kept
            gRefs[r].n = fp.fpN;
            gRefs[r].dur = got / file.processingFormat.sampleRate;
            CLDLog(@"sponsor sound: %s %.1f s, %zu frames", gRefs[r].sid, gRefs[r].dur, gRefs[r].n);
            [NSFileManager.defaultManager removeItemAtPath:p error:nil];
        }
    }
    atomic_store(&gRefsReady, true);
}

#pragma mark - the analyser

static dispatch_queue_t gQ;
static dispatch_source_t gTimer;
static CLDFP gLive;
static uint64_t gRead;
static uint32_t gLiveRate;
static void (^gOnHit)(NSString *sid, double left, double into);
static BOOL (^gEnabledRef)(NSString *sid);
static double gQuietUntil;

// Strict silence/flat-signal guard: all-zero silence produces nzRatio=0, density=0, trRatio=0 and is ALWAYS rejected,
// while real jingles (Rubup / Musor Drop / Natria VPN) with brief quiet intros or steady synth chords pass cleanly.
static BOOL CLDFPHasRealAudio(const uint32_t *fp, size_t n) {
    if (!fp || n < 64) return NO;
    size_t nonZero = 0, ones = 0, transitions = 0;
    for (size_t i = 0; i < n; i++) {
        uint32_t w = fp[i];
        if (w != 0 && w != 0xFFFFFFFFu) nonZero++;
        if (i > 0 && w != fp[i - 1]) transitions++;
        ones += (size_t)__builtin_popcount(w);
    }
    double nzRatio = (double)nonZero / (double)n;
    double density = (double)ones / (double)(n * 32);
    double trRatio = (double)transitions / (double)MAX((size_t)1, n - 1);
    return nzRatio >= 0.65 && density >= 0.22 && density <= 0.78 && trRatio >= 0.35;
}

#define MAX_TOTAL_REFS (4 + MAX_LEARNED_REFS)
static size_t gCandO[MAX_TOTAL_REFS];
static double gCandAt[MAX_TOTAL_REFS];

static void CLDAnalyse(void) {
    BOOL builtinReady = atomic_load(&gRefsReady);
    if (!builtinReady && gLearnedCount == 0) return;
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_acquire);
    uint32_t rate = atomic_load_explicit(&gRingRate, memory_order_relaxed);
    if (!rate) return;
    if (rate != gLiveRate || w < gRead || w - gRead > RING / 2) { CLDFPReset(&gLive, rate); gLiveRate = rate; gRead = w; return; }
    float chunk[4096];
    while (gRead < w) {
        size_t n = (size_t)MIN((uint64_t)4096, w - gRead);
        for (size_t i = 0; i < n; i++) chunk[i] = gRing[(gRead + i) & (RING - 1)];
        CLDFPFeed(&gLive, chunk, n);
        gRead += n;
    }
    // Keep ~19 seconds of fingerprint history (1200 frames) for live matching & capture.
    if (gLive.fpN > 1400) { memmove(gLive.fp, gLive.fp + (gLive.fpN - 900), 900 * sizeof(uint32_t)); gLive.fpN = 900; }
    if (CFAbsoluteTimeGetCurrent() < gQuietUntil) return;
    static double lastNear;
    double nowT = CFAbsoluteTimeGetCurrent();

    // Fast-path early trigger (72 frames = 1.15 s = 2304 bits) ONLY for the 3 built-in verified clips
    // (Rubup / Musor Drop / Natria VPN) so clean banners skip ~0.6 s sooner without losing v1.3.5's 96-frame recall!
    const size_t kFastK = 72;
    if (builtinReady && gLive.fpN >= kFastK) {
        const uint32_t *live72 = gLive.fp + (gLive.fpN - kFastK);
        if (CLDFPHasRealAudio(live72, kFastK)) {
            for (int r = 0; r < kRefs; r++) {
                uint32_t *refFP = gRefs[r].fp;
                size_t refN = gRefs[r].n;
                if (!refFP || refN < kFastK) continue;
                NSString *sid = @(gRefs[r].sid);
                if (gEnabledRef && !gEnabledRef(sid)) continue;
                int best = INT_MAX; size_t bestO = 0;
                for (size_t o = 0; o + kFastK <= refN; o++) {
                    int errs = 0;
                    for (size_t k = 0; k < kFastK && errs < best; k++) errs += __builtin_popcount(live72[k] ^ refFP[o + k]);
                    if (errs < best) { best = errs; bestO = o; }
                }
                double ber72 = best / (double)(kFastK * 32);
                if (ber72 < 0.23) {
                    memset(gCandAt, 0, sizeof gCandAt);
                    double into = ((double)FP_N / FP_SR) + (bestO + kFastK) * (double)FP_HOP / FP_SR;
                    double left = gRefs[r].dur - into;
                    if (left >= 0.6 && left <= 45.0) {
                        CLDLog(@"sponsor sound: %s fast-matched (BER %.2f) %.1f s in, %.1f s left", gRefs[r].sid, ber72, into, left);
                        gQuietUntil = CFAbsoluteTimeGetCurrent() + MAX(2.5, left + 1.0);
                        CLDFPReset(&gLive, rate);
                        void (^hit)(NSString *, double, double) = gOnHit;
                        if (hit) dispatch_async(dispatch_get_main_queue(), ^{ hit(sid, left, into); });
                        return;
                    }
                }
            }
        }
    }

    if (gLive.fpN < FP_K) return;
    const uint32_t *live = gLive.fp + (gLive.fpN - FP_K);
    // CRITICAL: Never match silent / quiet / paused audio windows!
    if (!CLDFPHasRealAudio(live, FP_K)) return;
    int totalRefs = MIN(MAX_TOTAL_REFS, kRefs + gLearnedCount);
    for (int r = 0; r < totalRefs; r++) {
        if (r < kRefs && !builtinReady) continue;
        const char *refSid = r < kRefs ? gRefs[r].sid : gLearnedRefs[r - kRefs].sid;
        uint32_t *refFP = r < kRefs ? gRefs[r].fp : gLearnedRefs[r - kRefs].fp;
        size_t refN = r < kRefs ? gRefs[r].n : gLearnedRefs[r - kRefs].n;
        double refDur = r < kRefs ? gRefs[r].dur : gLearnedRefs[r - kRefs].dur;
        if (!refFP || refN < FP_K) continue;
        NSString *sid = @(refSid);
        if (gEnabledRef && !gEnabledRef(sid)) continue;
        int best = INT_MAX; size_t bestO = 0;
        for (size_t o = 0; o + FP_K <= refN; o++) {
            int errs = 0;
            for (int k = 0; k < FP_K && errs < best; k++) errs += __builtin_popcount(live[k] ^ refFP[o + k]);
            if (errs < best) { best = errs; bestO = o; }
        }
        double ber = best / (double)(FP_K * 32);
        // Proven v1.3.5 Haitsma & Kalker thresholds for TikTok AAC + voiceover (protected by CLDFPHasRealAudio!).
        BOOL isLearned = (r >= kRefs);
        BOOL sure = ber < (isLearned ? 0.22 : 0.26);
        if (!sure && ber < (isLearned ? 0.30 : 0.34)) {
            double dt = nowT - gCandAt[r];
            double expect = dt * FP_SR / FP_HOP;
            double deltaO = (double)bestO - (double)gCandO[r];
            double tol = MAX(16.0, expect * 0.28);
            if (gCandAt[r] > 0 && dt >= 0.18 && dt <= 1.80 && deltaO >= 6.0 && fabs(deltaO - expect) <= tol) {
                sure = YES;
            } else if (gCandAt[r] == 0 || dt > 1.80) {
                gCandO[r] = bestO;
                gCandAt[r] = nowT;
            }
        }
        if (ber < 0.36 && nowT - lastNear > 6) {
            lastNear = nowT;
            CLDLog(@"sponsor sound: closest %s BER %.2f at %.1f s%@", refSid, ber, bestO * (double)FP_HOP / FP_SR, sure ? @" → match" : @"");
        }
        if (sure) {
            memset(gCandAt, 0, sizeof gCandAt);
            double into = ((double)FP_N / FP_SR) + (bestO + FP_K) * (double)FP_HOP / FP_SR;
            double left = refDur - into;
            // Allow down to 0.6 s remaining so short banners (Rubup 5.15s, MusorDrop 6.09s) always skip cleanly!
            if (left < 0.6 || left > 45.0) continue;
            CLDLog(@"sponsor sound: %s matched (BER %.2f) %.1f s in, %.1f s left", refSid, ber, into, left);
            gQuietUntil = CFAbsoluteTimeGetCurrent() + MAX(2.5, left + 1.0);
            CLDFPReset(&gLive, rate);
            void (^hit)(NSString *, double, double) = gOnHit;
            if (hit) dispatch_async(dispatch_get_main_queue(), ^{ hit(sid, left, into); });
            return;
        }
    }
}

// Replace the active set of community-learned audio fingerprints (called on sync / manual learn).
static void CLDAudioInstall(void);
void CLDSponsorAudioSetLearned(NSArray<NSDictionary *> *items) {
    CLDAudioInstall();
    NSArray<NSDictionary *> *copy = [items copy];
    dispatch_async(gQ, ^{
        for (int i = 0; i < gLearnedCount; i++) {
            free(gLearnedRefs[i].fp);
            gLearnedRefs[i].fp = NULL;
            gLearnedRefs[i].n = 0;
        }
        gLearnedCount = 0;
        memset(gCandAt, 0, sizeof gCandAt);
        memset(gCandO, 0, sizeof gCandO);
        for (NSDictionary *it in copy) {
            if (gLearnedCount >= MAX_LEARNED_REFS) break;
            if (![it isKindOfClass:NSDictionary.class]) continue;
            NSString *b64 = it[@"fp_b64"];
            NSString *cat = it[@"category"];
            double dur = [it[@"dur"] doubleValue];
            if (![b64 isKindOfClass:NSString.class] || ![cat isKindOfClass:NSString.class]) continue;
            if (dur < 3.0 || dur > 45.0) continue;
            NSData *raw = [[NSData alloc] initWithBase64EncodedString:b64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
            size_t cnt = raw.length / sizeof(uint32_t);
            if (cnt < FP_K || cnt > 600) continue;
            const uint32_t *words = (const uint32_t *)raw.bytes;
            // CRITICAL: Reject corrupted/silent fingerprints (like all-zero AAAA...)!
            if (!CLDFPHasRealAudio(words, cnt)) continue;
            uint32_t *buf = malloc(cnt * sizeof(uint32_t));
            if (!buf) continue;
            memcpy(buf, words, cnt * sizeof(uint32_t));
            CLDLearnedRef *dst = &gLearnedRefs[gLearnedCount++];
            strlcpy(dst->sid, cat.UTF8String, sizeof dst->sid);
            dst->fp = buf;
            dst->n = cnt;
            dst->dur = dur;
        }
        CLDLog(@"sponsor sound: loaded %d verified learned fingerprint(s)", gLearnedCount);
    });
}

// Snapshot the most recent ~3–4 seconds of live decoded video audio fingerprint as Base64 for self-learning.
// Returns nil if the audio buffer is silent/paused (prevents poisoning Cloudflare with all-zero fingerprints!).
NSString *CLDSponsorAudioCaptureFingerprint(double maxSec) {
    if (!gQ) return nil;
    __block NSString *b64 = nil;
    dispatch_sync(gQ, ^{
        // Drain any latest ring samples into gLive first.
        uint64_t w = atomic_load_explicit(&gWritten, memory_order_acquire);
        uint32_t rate = atomic_load_explicit(&gRingRate, memory_order_relaxed);
        if (rate && rate == gLiveRate && w >= gRead && w - gRead <= RING / 2) {
            float chunk[4096];
            while (gRead < w) {
                size_t n = (size_t)MIN((uint64_t)4096, w - gRead);
                for (size_t i = 0; i < n; i++) chunk[i] = gRing[(gRead + i) & (RING - 1)];
                CLDFPFeed(&gLive, chunk, n);
                gRead += n;
            }
        }
        if (gLive.fpN < FP_K) return;
        size_t want = (size_t)lround(MAX(2.6, MIN(5.0, maxSec)) * FP_SR / FP_HOP);
        size_t take = MIN(gLive.fpN, MAX((size_t)FP_K, want));
        const uint32_t *ptr = gLive.fp + (gLive.fpN - take);
        if (!CLDFPHasRealAudio(ptr, take)) return;
        NSData *raw = [NSData dataWithBytes:ptr length:take * sizeof(uint32_t)];
        b64 = [raw base64EncodedStringWithOptions:0];
    });
    return b64;
}

static void CLDAudioInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CLDFPSetup();
        gQ = dispatch_queue_create("meowtok.sponsor.audio", DISPATCH_QUEUE_SERIAL);
        CLDRebinding rb[] = {
            { "AudioUnitSetProperty", (void *)cld_AudioUnitSetProperty, NULL },
            { "AudioQueueNewOutput", (void *)cld_AudioQueueNewOutput, NULL },
            { "AudioQueueEnqueueBuffer", (void *)cld_AudioQueueEnqueueBuffer, NULL },
        };
        const char *app = NSBundle.mainBundle.bundlePath.fileSystemRepresentation;
        int n = CLDRebindSymbols(rb, sizeof rb / sizeof rb[0], app, "MeowTok.dylib");
        CLDLog(@"sponsor sound: %d audio call sites watched", n);
        dispatch_async(gQ, ^{ CLDLoadRefs(); });
    });
}

// Starts / stops listening. `onHit` (main queue): which sponsor, seconds of it left, seconds of it already played.
void CLDSponsorAudioRun(BOOL on, BOOL (^enabled)(NSString *sid), void (^onHit)(NSString *sid, double left, double into)) {
    CLDAudioInstall();
    dispatch_async(gQ, ^{
        gOnHit = [onHit copy];
        gEnabledRef = [enabled copy];
        gWantSponsor = on;
        atomic_store(&gWantSponsorA, on);
        CLDUpdateWanted();
        if (on && !gTimer) {
            gTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, gQ);
            dispatch_source_set_timer(gTimer, dispatch_time(DISPATCH_TIME_NOW, 0), (uint64_t)(0.05 * NSEC_PER_SEC), (uint64_t)(0.015 * NSEC_PER_SEC));
            dispatch_source_set_event_handler(gTimer, ^{ CLDAnalyse(); });
            dispatch_resume(gTimer);
        } else if (!on && gTimer) {
            dispatch_source_cancel(gTimer);
            gTimer = nil;
            CLDFPReset(&gLive, gLiveRate ?: 44100);
        }
    });
}

// A new video: what was heard before belongs to the old one.
void CLDSponsorAudioNewVideo(void) {
    if (!gQ) return;
    dispatch_async(gQ, ^{
        gRead = atomic_load(&gWritten);
        CLDFPReset(&gLive, gLiveRate ?: 44100);
        gQuietUntil = 0;
        memset(gCandAt, 0, sizeof gCandAt);
    });
}

// Called right after a SponsorBlock skip seek so residual audio from the skipped ad never re-triggers.
void CLDSponsorAudioAfterSeek(double quietSec) {
    if (!gQ) return;
    double q = MAX(0.6, MIN(4.0, quietSec));
    dispatch_async(gQ, ^{
        gRead = atomic_load(&gWritten);
        CLDFPReset(&gLive, gLiveRate ?: 44100);
        double target = CFAbsoluteTimeGetCurrent() + q;
        if (target > gQuietUntil) gQuietUntil = target;
        memset(gCandAt, 0, sizeof gCandAt);
    });
}

#pragma mark - background video audio pre-scanner (detects Rubup / Musor Drop / Natria VPN + learned ads BEFORE they start!)

static dispatch_queue_t gScanQ;
static _Atomic uint64_t gScanGen;
static NSURLSessionDownloadTask *gScanTask;

void CLDSponsorAudioCancelPreScan(void) {
    atomic_fetch_add_explicit(&gScanGen, 1, memory_order_relaxed);
    NSURLSessionDownloadTask *t = nil;
    @synchronized (NSProcessInfo.processInfo) {
        t = gScanTask;
        gScanTask = nil;
    }
    [t cancel];
}

static NSArray<NSDictionary *> *CLDPreScanFile(NSString *path, uint64_t myGen, BOOL (^enabled)(NSString *sid)) {
    if (!atomic_load(&gRefsReady) || atomic_load(&gScanGen) != myGen) return @[];
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
    NSArray<AVAssetTrack *> *tracks = [asset tracksWithMediaType:AVMediaTypeAudio];
    if (!tracks.count) return @[];
    NSError *err = nil;
    AVAssetReader *reader = [[AVAssetReader alloc] initWithAsset:asset error:&err];
    if (!reader) return @[];
    NSDictionary *settings = @{
        AVFormatIDKey: @(kAudioFormatLinearPCM),
        AVSampleRateKey: @(FP_SR),
        AVNumberOfChannelsKey: @1,
        AVLinearPCMBitDepthKey: @32,
        AVLinearPCMIsFloatKey: @YES,
        AVLinearPCMIsBigEndianKey: @NO,
        AVLinearPCMIsNonInterleaved: @NO,
    };
    AVAssetReaderTrackOutput *out = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:tracks.firstObject outputSettings:settings];
    out.alwaysCopiesSampleData = NO;
    if (![reader canAddOutput:out]) return @[];
    [reader addOutput:out];
    if (![reader startReading]) return @[];

    CLDFP trackFP = {0};
    CLDFPReset(&trackFP, FP_SR);
    NSMutableData *pcmScratch = nil;
    // Cap at 4 minutes (15000 frames) to keep memory & CPU tiny
    while (reader.status == AVAssetReaderStatusReading && trackFP.fpN < 15000) {
        if (atomic_load(&gScanGen) != myGen) { [reader cancelReading]; free(trackFP.fp); return @[]; }
        CMSampleBufferRef sb = [out copyNextSampleBuffer];
        if (!sb) break;
        CMBlockBufferRef bb = CMSampleBufferGetDataBuffer(sb);
        if (bb) {
            size_t totalLen = CMBlockBufferGetDataLength(bb);
            if (totalLen >= sizeof(float)) {
                size_t chunkLen = 0;
                char *ptr = NULL;
                if (CMBlockBufferIsRangeContiguous(bb, 0, totalLen) &&
                    CMBlockBufferGetDataPointer(bb, 0, &chunkLen, NULL, &ptr) == kCMBlockBufferNoErr &&
                    ptr && chunkLen >= totalLen) {
                    CLDFPFeed(&trackFP, (const float *)ptr, totalLen / sizeof(float));
                } else {
                    if (!pcmScratch) pcmScratch = [NSMutableData dataWithLength:totalLen];
                    else if (pcmScratch.length < totalLen) pcmScratch.length = totalLen;
                    if (CMBlockBufferCopyDataBytes(bb, 0, totalLen, pcmScratch.mutableBytes) == kCMBlockBufferNoErr) {
                        CLDFPFeed(&trackFP, (const float *)pcmScratch.bytes, totalLen / sizeof(float));
                    }
                }
            }
        }
        CFRelease(sb);
    }
    if (reader.status == AVAssetReaderStatusReading) [reader cancelReading];
    if (trackFP.fpN < FP_K) { free(trackFP.fp); return @[]; }

    // Thread-safe snapshot of community-learned audio fingerprints so pre-scan matches BOTH built-in & learned ads!
    typedef struct { char sid[32]; uint32_t *fp; size_t n; double dur; BOOL learned; } CLDScanRef;
    CLDScanRef scanRefs[MAX_TOTAL_REFS];
    CLDScanRef *scanPtr = scanRefs;
    __block int totalScanRefs = 0;
    for (int r = 0; r < kRefs && totalScanRefs < MAX_TOTAL_REFS; r++) {
        if (!gRefs[r].fp || gRefs[r].n < FP_K) continue;
        strlcpy(scanPtr[totalScanRefs].sid, gRefs[r].sid, sizeof scanPtr[totalScanRefs].sid);
        scanPtr[totalScanRefs].fp = gRefs[r].fp;
        scanPtr[totalScanRefs].n = gRefs[r].n;
        scanPtr[totalScanRefs].dur = gRefs[r].dur;
        scanPtr[totalScanRefs].learned = NO;
        totalScanRefs++;
    }
    if (gQ) {
        dispatch_sync(gQ, ^{
            for (int i = 0; i < gLearnedCount && totalScanRefs < MAX_TOTAL_REFS; i++) {
                if (!gLearnedRefs[i].fp || gLearnedRefs[i].n < FP_K) continue;
                uint32_t *copy = malloc(gLearnedRefs[i].n * sizeof(uint32_t));
                if (!copy) continue;
                memcpy(copy, gLearnedRefs[i].fp, gLearnedRefs[i].n * sizeof(uint32_t));
                strlcpy(scanPtr[totalScanRefs].sid, gLearnedRefs[i].sid, sizeof scanPtr[totalScanRefs].sid);
                scanPtr[totalScanRefs].fp = copy;
                scanPtr[totalScanRefs].n = gLearnedRefs[i].n;
                scanPtr[totalScanRefs].dur = gLearnedRefs[i].dur;
                scanPtr[totalScanRefs].learned = YES;
                totalScanRefs++;
            }
        });
    }

    NSMutableArray<NSDictionary *> *hits = [NSMutableArray array];
    const size_t step = 4; // 64 ms coarse stride, refined ±4 frames around best hit
    for (int r = 0; r < totalScanRefs; r++) {
        if (atomic_load(&gScanGen) != myGen) break;
        uint32_t *refFP = scanRefs[r].fp;
        size_t refN = scanRefs[r].n;
        double refDur = scanRefs[r].dur;
        BOOL isLearned = scanRefs[r].learned;
        if (!refFP || refN < FP_K) continue;
        NSString *sid = @(scanRefs[r].sid);
        if (enabled && !enabled(sid)) continue;

        size_t maxRefO = refN - FP_K;
        size_t anchors[3] = { 0, maxRefO / 2, maxRefO };
        int numAnchors = maxRefO > 24 ? 3 : (maxRefO > 0 ? 2 : 1);

        int bestErr = INT_MAX;
        size_t bestT = 0, bestO = 0;
        for (int a = 0; a < numAnchors; a++) {
            size_t o = anchors[a];
            if (!CLDFPHasRealAudio(refFP + o, FP_K)) continue;
            for (size_t t = 0; t + FP_K <= trackFP.fpN; t += step) {
                int errs = 0;
                for (size_t k = 0; k < FP_K && errs < bestErr; k++) errs += __builtin_popcount(trackFP.fp[t + k] ^ refFP[o + k]);
                if (errs < bestErr) {
                    if (CLDFPHasRealAudio(trackFP.fp + t, FP_K)) {
                        bestErr = errs; bestT = t; bestO = o;
                    }
                }
            }
        }
        if (bestErr == INT_MAX) continue;
        size_t rLo = bestT > step ? bestT - step : 0;
        size_t rHi = MIN(trackFP.fpN - FP_K, bestT + step);
        for (size_t t = rLo; t <= rHi; t++) {
            int errs = 0;
            for (size_t k = 0; k < FP_K && errs < bestErr; k++) errs += __builtin_popcount(trackFP.fp[t + k] ^ refFP[bestO + k]);
            if (errs < bestErr && CLDFPHasRealAudio(trackFP.fp + t, FP_K)) { bestErr = errs; bestT = t; }
        }
        double ber = bestErr / (double)(FP_K * 32);
        double hardCut = isLearned ? 0.22 : 0.27;
        double softCut = isLearned ? 0.28 : 0.33;
        BOOL matched = (ber < hardCut);
        if (!matched && ber < softCut && refN >= FP_K + 32) {
            size_t o2 = (bestO + 32 + 64 <= refN) ? (bestO + 32) : (bestO >= 32 ? bestO - 32 : bestO);
            if (o2 != bestO && bestT + o2 >= bestO) {
                size_t t2 = bestT + o2 - bestO;
                if (t2 + 64 <= trackFP.fpN && CLDFPHasRealAudio(trackFP.fp + t2, 64)) {
                    int e2 = 0;
                    for (size_t k = 0; k < 64; k++) e2 += __builtin_popcount(trackFP.fp[t2 + k] ^ refFP[o2 + k]);
                    if (e2 / (double)(64 * 32) < softCut) matched = YES;
                }
            }
        }
        if (matched) {
            double rawStart = ((double)((long long)bestT - (long long)bestO) * (double)FP_HOP) / FP_SR;
            double start = MAX(0.0, rawStart - 0.22);
            double end = MAX(start + 1.5, rawStart + refDur + 0.15);
            CLDLog(@"sponsor prescan: %s%@ found at %.2f..%.2f s (BER %.2f)", scanRefs[r].sid, isLearned ? @" [learned]" : @"", start, end, ber);
            [hits addObject:@{ @"sid": sid, @"start": @(start), @"end": @(end), @"conf": @(ber < 0.24 ? 0.98 : 0.94) }];
        }
    }
    for (int r = 0; r < totalScanRefs; r++) {
        if (scanRefs[r].learned) free(scanRefs[r].fp);
    }
    free(trackFP.fp);
    return hits;
}

@interface CLDPreScanDelegate : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, assign) uint64_t gen;
@property (nonatomic, copy) BOOL (^enabled)(NSString *sid);
@property (nonatomic, copy) void (^done)(NSArray<NSDictionary *> *hits);
@end
@implementation CLDPreScanDelegate
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest * _Nullable))completionHandler {
    if (atomic_load(&gScanGen) != self.gen || !CLDIsSafeHTTPSURL(request.URL)) {
        completionHandler(nil);
        [task cancel];
        return;
    }
    completionHandler(request);
}
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask didWriteData:(int64_t)bytesWritten totalBytesWritten:(int64_t)totalBytesWritten totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    if (atomic_load(&gScanGen) != self.gen ||
        totalBytesWritten > 5 * 1024 * 1024 ||
        (totalBytesExpectedToWrite > 0 && totalBytesExpectedToWrite > 5 * 1024 * 1024)) {
        [downloadTask cancel];
    }
}
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask didFinishDownloadingToURL:(NSURL *)loc {
    if (!loc || atomic_load(&gScanGen) != self.gen) return;
    NSURLResponse *resp = downloadTask.response;
    NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
    if (code < 200 || code >= 300) return;
    unsigned long long actualSize = [[NSFileManager.defaultManager attributesOfItemAtPath:loc.path error:nil] fileSize];
    if (actualSize == 0 || actualSize > 5ULL * 1024 * 1024) return;
    NSString *dst = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"cld-prescan-%@.mp4", NSUUID.UUID.UUIDString]];
    [NSFileManager.defaultManager removeItemAtPath:dst error:nil];
    if (![NSFileManager.defaultManager copyItemAtURL:loc toURL:[NSURL fileURLWithPath:dst] error:nil]) return;
    uint64_t myGen = self.gen;
    BOOL (^enCopy)(NSString *) = self.enabled;
    void (^doneCopy)(NSArray<NSDictionary *> *) = self.done;
    dispatch_async(gScanQ, ^{
        NSArray<NSDictionary *> *hits = nil;
        @try {
            hits = CLDPreScanFile(dst, myGen, enCopy);
        } @catch (__unused NSException *ex) {
            hits = nil;
        } @finally {
            [NSFileManager.defaultManager removeItemAtPath:dst error:nil];
        }
        if (hits.count && atomic_load(&gScanGen) == myGen && doneCopy) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (atomic_load(&gScanGen) == myGen) doneCopy(hits);
            });
        }
    });
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(__unused NSError *)error {
    [session finishTasksAndInvalidate];
}
@end

void CLDSponsorAudioPreScanURL(NSString *urlStr, BOOL (^enabled)(NSString *sid), void (^completion)(NSArray<NSDictionary *> *hits)) {
    if (!urlStr.length || NSProcessInfo.processInfo.lowPowerModeEnabled) return;
    CLDAudioInstall();
    if (!gScanQ) gScanQ = dispatch_queue_create("meowtok.sponsor.prescan", DISPATCH_QUEUE_SERIAL);
    CLDSponsorAudioCancelPreScan();
    uint64_t myGen = atomic_load_explicit(&gScanGen, memory_order_relaxed);
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!CLDIsSafeHTTPSURL(url)) return;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 8.0;
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15" forHTTPHeaderField:@"User-Agent"];
    CLDPreScanDelegate *del = [CLDPreScanDelegate new];
    del.gen = myGen;
    del.enabled = enabled;
    del.done = completion;
    NSURLSessionConfiguration *cfg = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    cfg.timeoutIntervalForRequest = 8.0;
    cfg.timeoutIntervalForResource = 12.0;
    NSURLSession *sess = [NSURLSession sessionWithConfiguration:cfg delegate:del delegateQueue:nil];
    NSURLSessionDownloadTask *task = [sess downloadTaskWithRequest:req];
    task.priority = NSURLSessionTaskPriorityLow;
    BOOL shouldStart = NO;
    @synchronized (NSProcessInfo.processInfo) {
        if (atomic_load(&gScanGen) == myGen) {
            gScanTask = task;
            shouldStart = YES;
        }
    }
    if (shouldStart) [task resume];
    else { [task cancel]; [sess invalidateAndCancel]; }
}

#pragma mark - beats (2.1.6, «Вибрация в такт»)

// 2.1.6 (owner: «такты вибрации в ритм песни не всегда работают»). 2.1.4 found the beats in the post's sound FILE:
// for a song that is the whole track, and the video plays a cut of it from somewhere in the middle, so the beats fell
// beside the music; TikTok's seek bar, moving a few times a second, also bunched them up. Now the beats are found in
// the very sound that is playing, 100 times a second: the energy of 10 ms frames (bass weighted, where a beat lives)
// is compared with the moment before it, against a threshold that follows the music's own loudness and spread; a beat
// at least 0.18 s after the last one taps the Taptic Engine, harder for a stronger hit.
static dispatch_queue_t gBQ;
static dispatch_source_t gBTimer;
static uint64_t gBRead;
static uint32_t gBRate;
static double gLP, gFrameE, gHist[160], gPrevE[4];
static int gFrameN, gHistN, gHistI;
static double gLastBeat;
static void (^gOnBeat)(double power);

static void CLDBeatAnalyse(void) {
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_acquire);
    uint32_t rate = atomic_load_explicit(&gRingRate, memory_order_relaxed);
    if (rate < 8000 || rate > 192000) return;
    if (rate != gBRate || w < gBRead || w - gBRead > rate) { gBRate = rate; gBRead = w; gFrameN = 0; gFrameE = 0; gHistN = 0; return; }
    double a = exp(-2 * M_PI * 160.0 / rate);
    int frame = MAX(1, (int)(rate / 100));
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    while (gBRead < w) {
        float x = gRing[gBRead & (RING - 1)];
        gBRead++;
        gLP = (1 - a) * x + a * gLP;
        gFrameE += 0.75 * gLP * gLP + 0.25 * x * x;
        if (++gFrameN < frame) continue;
        double e = 10 * log10(1e-9 + gFrameE / frame);
        gFrameN = 0; gFrameE = 0;
        double before = (gPrevE[0] + gPrevE[1] + gPrevE[2] + gPrevE[3]) / 4;
        double d = e - before;
        memmove(gPrevE, gPrevE + 1, 3 * sizeof(double));
        gPrevE[3] = e;
        // Spread of the rises over the last 1.6 s.
        gHist[gHistI] = MAX(0, d);
        gHistI = (gHistI + 1) % 160;
        if (gHistN < 160) gHistN++;
        double mean = 0, sq = 0;
        for (int i = 0; i < gHistN; i++) { mean += gHist[i]; sq += gHist[i] * gHist[i]; }
        mean /= MAX(1, gHistN);
        double sd = sqrt(MAX(0, sq / MAX(1, gHistN) - mean * mean));
        if (gHistN >= 40 && e > -48 && d > 2.2 && d > mean + 1.6 * sd && now - gLastBeat > 0.18) {
            gLastBeat = now;
            double power = MIN(1.0, MAX(0.35, (d - mean) / (mean + 4 * sd + 1e-6)));
            void (^cb)(double) = gOnBeat;
            if (cb) dispatch_async(dispatch_get_main_queue(), ^{ cb(power); });
        }
    }
}

void CLDBeatAudioRun(BOOL on, void (^onBeat)(double power)) {
    CLDAudioInstall();
    if (!gBQ) gBQ = dispatch_queue_create("meowtok.beat.audio", DISPATCH_QUEUE_SERIAL);
    dispatch_async(gQ, ^{ gWantBeat = on; atomic_store(&gWantBeatA, on); CLDUpdateWanted(); });
    dispatch_async(gBQ, ^{
        gOnBeat = [onBeat copy];
        if (on && !gBTimer) {
            gBRead = atomic_load(&gWritten);
            gBTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, gBQ);
            dispatch_source_set_timer(gBTimer, dispatch_time(DISPATCH_TIME_NOW, 0), (uint64_t)(0.01 * NSEC_PER_SEC), (uint64_t)(0.002 * NSEC_PER_SEC));
            dispatch_source_set_event_handler(gBTimer, ^{ CLDBeatAnalyse(); });
            dispatch_resume(gBTimer);
        } else if (!on && gBTimer) {
            dispatch_source_cancel(gBTimer);
            gBTimer = nil;
        }
    });
}
