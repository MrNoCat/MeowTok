// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// Safe property read for TikTok's objects (0.55, owner's crash log 14:46: tapping a quoted
// reply in a chat jumped into heap memory). Plain -valueForKey: falls back to reading an
// instance variable when there is no getter; on Swift classes such a variable may be a
// closure, a struct or a weak box — KVC hands its raw bytes back as an «object», and the next
// message sent to it jumps anywhere. Here only real getters are called (object or number
// result, no arguments) and only object-typed instance variables are read.
#pragma once
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <malloc/malloc.h>
#include <stdlib.h>
#include <string.h>

static inline id CLDSafeKV(id o, NSString *k) {
    if (!o || !k.length) return nil;
    @try {
        if ([o isKindOfClass:NSDictionary.class]) return [(NSDictionary *)o objectForKey:k];
        SEL sel = NSSelectorFromString(k);
        Class cls = object_getClass(o);
        Method m = class_isMetaClass(cls) ? class_getClassMethod((Class)o, sel) : class_getInstanceMethod(cls, sel);
        if (m) {
            if (method_getNumberOfArguments(m) != 2) return nil;
            char t[32] = {0};
            method_getReturnType(m, t, sizeof t);
            const char *p = t;
            while (*p == 'r' || *p == 'n' || *p == 'N' || *p == 'o' || *p == 'O' || *p == 'R' || *p == 'V') p++;
            if (*p == '@' || *p == '#') return ((id (*)(id, SEL))objc_msgSend)(o, sel);
            switch (*p) {   // numbers: KVC boxes them through the getter itself
                case 'c': case 'C': case 's': case 'S': case 'i': case 'I': case 'l': case 'L':
                case 'q': case 'Q': case 'f': case 'd': case 'B':
                    return [o respondsToSelector:@selector(valueForKey:)] ? [o valueForKey:k] : nil;
                default:
                    return nil;   // structs, pointers, unknown Swift types
            }
        }
        if (class_isMetaClass(cls)) return nil;
        // Walk full superclass chain: skip Swift classes and non-strong/copy properties before object_getIvar.
        for (Class sc = cls; sc; sc = class_getSuperclass(sc)) {
            const char *cname = class_getName(sc);
            if (!cname || strstr(cname, "_Tt") || strchr(cname, '.')) return nil;
        }
        objc_property_t prop = class_getProperty(cls, k.UTF8String);
        if (!prop) return nil;
        char *weakAttr = property_copyAttributeValue(prop, "W");
        if (weakAttr) { free(weakAttr); return nil; }
        char *strongAttr = property_copyAttributeValue(prop, "&");
        char *copyAttr = property_copyAttributeValue(prop, "C");
        BOOL owned = (strongAttr != NULL || copyAttr != NULL);
        if (strongAttr) free(strongAttr);
        if (copyAttr) free(copyAttr);
        if (!owned) return nil;
        NSString *low = k.lowercaseString;
        if ([low containsString:@"delegate"] || [low containsString:@"weak"] || [low isEqualToString:@"parent"] || [low isEqualToString:@"owner"]) return nil;
        // No getter: only an explicitly strong/copy object-typed Obj-C ivar, «_key» or «key».
        for (NSString *name in @[[@"_" stringByAppendingString:k], k]) {
            Ivar iv = class_getInstanceVariable(cls, name.UTF8String);
            if (!iv) continue;
            const char *enc = ivar_getTypeEncoding(iv);
            if (enc && enc[0] == '@') return object_getIvar(o, iv);
            return nil;
        }
    } @catch (__unused NSException *e) {}
    return nil;
}

#include <malloc/malloc.h>
// 2.1.38 (owner's crash log 27.11 10:56, 2.1.36: objc_retain of 0x3a6e0062190 on the main thread, from the avatar hooks'
// image-URL check): some image views answer -bd_imageURL with something that is not a live object. The value is taken
// without retaining it, and kept only when the getter really returns an object and the pointer is a live heap block
// (or a tagged pointer) — anything else is treated as «no URL».
static inline NSURL *CLDImageURLOf(id iv) {
    SEL sel = sel_registerName("bd_imageURL");
    if (!iv || ![iv respondsToSelector:sel]) return nil;
    Method m = class_getInstanceMethod(object_getClass(iv), sel);
    if (!m || method_getNumberOfArguments(m) != 2) return nil;
    char t[16] = {0};
    method_getReturnType(m, t, sizeof t);
    if (t[0] != '@') return nil;
    void *raw = ((void *(*)(id, SEL))objc_msgSend)(iv, sel);
    // NSURL is never a tagged pointer on Darwin; reject negative/high-bit/unaligned/non-heap pointers before ARC retain.
    if ((intptr_t)raw <= 0 || ((uintptr_t)raw & 7) != 0) return nil;
    if (malloc_zone_from_ptr(raw) == NULL || malloc_size(raw) < sizeof(Class)) return nil;
    __unsafe_unretained id uo = (__bridge id)raw;
    return [uo isKindOfClass:NSURL.class] ? (NSURL *)uo : nil;
}
