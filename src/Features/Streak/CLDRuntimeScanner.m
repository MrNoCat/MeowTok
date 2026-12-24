// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import "CLDRuntimeScanner.h"
#import "CLDVersion.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <dlfcn.h>

// Class names are enumerated per image of TikTok's own bundle via objc_copyClassNamesForImage,
// which does not realize unrealized classes. Never call objc_getClassList on TikTok (~110k classes),
// as realizing all classes at launch causes watchdog termination or C++ static initializer crashes.

static BOOL CLDScanWanted(const char *name) {
    if (!name) return NO;
    return strcasestr(name, "aweim") ||
           strcasestr(name, "chat") ||
           strcasestr(name, "streak") ||
           strcasestr(name, "emoticon") ||
           strcasestr(name, "sticker") ||
           strstr(name, "TIM");
}

static const struct {
    const char *cls;
    const char *sel;
    BOOL meta;
    const char *role;
} kAPI[] = {
    // Service center & Streak services
    {"HTSServiceCenter", "defaultCenter", YES, "центр сервисов HTS"},
    {"HTSServiceCenter", "getProtocolService:", NO, "получение сервиса по протоколу"},
    {"AWEStreakManager", "sharedInstance", YES, "менеджер серий (огоньков)"},
    {"AWEStreakManager", "p_conversationIDForUniqueID:", YES, "конвертация uniqueID серии → conversationID"},
    {"AWEStreakManager", "p_peerUIDForConversationID:", YES, "конвертация conversationID → peerUID"},
    {"AWEStreakManager", "syncGetStreakModelWithConversationID:", NO, "синхронное чтение модели серии"},
    {"AWEStreakManager", "asyncGetStreakModelWithConversationID:completion:", NO, "асинхронное обновление модели серии"},
    {"AWEStreakManager", "fetchStreakInfoWithConversationIDs:completion:", NO, "пакетное обновление серий с сервера"},
    {"AWEStreakManager", "streakModelsDidUpdateAfterAllFetched:", NO, "колбэк завершения загрузки всех серий"},
    {"AWEStreakManager", "didLoadAllConversations:", NO, "колбэк загрузки всех диалогов"},

    // Streak model properties & state getters
    {"AWEStreakModel", "days", NO, "длина серии (дней подряд)"},
    {"AWEStreakModel", "isEmptyModel", NO, "признак пустой модели (серии нет)"},
    {"AWEStreakModel", "status", NO, "числовой статус серии"},
    {"AWEStreakModel", "p_statusString", NO, "строковый статус модели серии"},
    {"AWEStreakModel", "endAtTime", NO, "время окончания текущего окна серии"},
    {"AWEStreakModel", "endTime", NO, "резервное поле окончания окна"},
    {"AWEStreakModel", "expireTimeForStreakContinue", NO, "время истечения продления серии"},
    {"AWEStreakModel", "remindAtTime", NO, "время напоминания о скором затухании"},
    {"AWEStreakModel", "expireTimeForStreakRemind", NO, "резервное время напоминания"},
    {"AWEStreakModel", "activeStartTime", NO, "начало текущего окна серии"},
    {"AWEStreakModel", "selfTimestamp", NO, "время моего последнего засчитанного сообщения"},
    {"AWEStreakModel", "peerTimestamp", NO, "время последнего сообщения собеседника"},
    {"AWEStreakModel", "otherTimestamp", NO, "альтернативное поле времени собеседника"},

    // Inbox, Pagination & Conversation management
    {"AWEIMInboxDataManager", "sharedInstance", YES, "менеджер входящих диалогов"},
    {"AWEIMInboxDataManager", "getAllChatModels", NO, "список загруженных моделей чатов"},
    {"AWEIMInboxDataManager", "loadMoreConversationsWithCompletion:", NO, "пагинация списка диалогов"},
    {"AWEIMInboxDataManager", "setHasFetchedChatList:", NO, "триггер готовности списка чатов"},
    {"AWEIMCoreConversationUtil", "conversationCache", YES, "системный кэш диалогов TIM"},
    {"TIMOConversationDataSource", "allConversations", NO, "источник всех диалогов TIMO"},

    // Message sending & Sticker construction
    {"AWEIMSendMessageController", "sharedInstance", YES, "контроллер отправки личных сообщений"},
    {"AWEIMSendMessageController", "sendMessage:conversation:", NO, "основной метод отправки сообщения"},
    {"AWEIMSendMessageController", "p_sendMessage:toConversation:sentMessageDict:", NO, "приватный метод отправки сообщения"},
    {"AWEIMStickerMessage", "setStickerID:", NO, "установка ID стикера в сообщении"},
    {"AWEIMStickerMessage", "setEmoticonModel:", NO, "привязка модели стикера AWEIMEmoticonModel"},
    {"AWEIMEmoticonDataManager", "sharedInstance", YES, "менеджер стикеров и эмотиконов TikTok"},
    {"AWEIMTextMessage", "setContent:", NO, "установка контента текстового сообщения"},
    {"AWEIMTextMessageContent", "initWithText:", NO, "инициализация текста сообщения"},

    // Account & User profile resolution
    {"AWEAccountManager", "sharedInstance", YES, "менеджер аккаунта TikTok"},
    {"AWEIMUserManager", "sharedInstance", YES, "менеджер профилей собеседников IM"}
};

static void CLDScanLine(FILE *f, BOOL toLog, NSString *line) {
    if (f && line) {
        fprintf(f, "%s\n", line.UTF8String);
    }
    if (toLog && line) {
        NSLog(@"[TT_SCANNER] %@", line);
    }
}

static NSUInteger CLDScanClass(Class cls, const char *name, FILE *f) {
    BOOL detail = (strcasestr(name, "streak") != NULL) ||
                  (strcasestr(name, "stickermessage") != NULL) ||
                  (strcasestr(name, "emoticon") != NULL) ||
                  (strcasestr(name, "sendmessagecontroller") != NULL);
    Class sup = class_getSuperclass(cls);
    unsigned np = 0, ni = 0, nc = 0;
    objc_property_t *props = class_copyPropertyList(cls, &np);
    Method *im = class_copyMethodList(cls, &ni);
    Method *cm = class_copyMethodList(object_getClass((id)cls), &nc);

    CLDScanLine(f, YES, [NSString stringWithFormat:@"@class %s : %@  (свойств %u, методов %u+%u)",
                         name, sup ? @(class_getName(sup)) : @"—", np, ni, nc]);
    for (unsigned i = 0; i < np; i++) {
        CLDScanLine(f, detail, [NSString stringWithFormat:@"  @property %s  %s",
                                property_getName(props[i]), property_getAttributes(props[i]) ?: ""]);
    }
    for (unsigned i = 0; i < nc; i++) {
        CLDScanLine(f, detail, [NSString stringWithFormat:@"  + %s  %s",
                                sel_getName(method_getName(cm[i])), method_getTypeEncoding(cm[i]) ?: ""]);
    }
    for (unsigned i = 0; i < ni; i++) {
        CLDScanLine(f, detail, [NSString stringWithFormat:@"  - %s  %s",
                                sel_getName(method_getName(im[i])), method_getTypeEncoding(im[i]) ?: ""]);
    }
    if (props) free(props);
    if (im) free(im);
    if (cm) free(cm);
    return np + ni + nc;
}

NSDictionary<NSString *, NSNumber *> *CLDRuntimeVerifyCapabilities(void) {
    NSMutableDictionary<NSString *, NSNumber *> *caps = [NSMutableDictionary dictionary];
    for (size_t i = 0; i < sizeof(kAPI) / sizeof(*kAPI); i++) {
        Class c = objc_getClass(kAPI[i].cls);
        SEL s = sel_registerName(kAPI[i].sel);
        Method m = !c ? NULL : (kAPI[i].meta ? class_getClassMethod(c, s) : class_getInstanceMethod(c, s));
        NSString *key = [NSString stringWithFormat:@"%c[%s %s]", kAPI[i].meta ? '+' : '-', kAPI[i].cls, kAPI[i].sel];
        caps[key] = @(m != NULL);
    }
    Protocol *p = objc_getProtocol("TTKIMContactStreakService");
    SEL listSel = sel_registerName("allStreakUniqueIDsForSingleChatWithLimitCount:");
    struct objc_method_description d = {0};
    if (p) {
        d = protocol_getMethodDescription(p, listSel, YES, YES);
        if (!d.name) d = protocol_getMethodDescription(p, listSel, NO, YES);
    }
    caps[@"<TTKIMContactStreakService> allStreakUniqueIDsForSingleChatWithLimitCount:"] = @(d.name != NULL);
    return [caps copy];
}

static NSURL *CLDScanReport(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"meowtok-im-scan.txt"];
    FILE *f = fopen(path.fileSystemRepresentation, "w");
    if (!f) return nil;

    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    CLDScanLine(f, YES, [NSString stringWithFormat:@"MeowTok %@ (сборка %d) · TikTok %@ · фильтр AWEIM/Chat/Streak/Sticker/TIM",
                         CLD_VERSION, CLD_BUILD, info[@"CFBundleShortVersionString"] ?: @"?"]);

    NSString *app = [NSString stringWithFormat:@"/%@/", NSBundle.mainBundle.bundlePath.lastPathComponent];
    Dl_info selfInfo = {0};
    const char *selfImg = dladdr((const void *)CLDScanReport, &selfInfo) ? selfInfo.dli_fname : NULL;
    NSUInteger classes = 0, members = 0;
    uint32_t imgCount = _dyld_image_count();
    for (uint32_t i = 0; i < imgCount; i++) {
        const char *img = _dyld_get_image_name(i);
        if (!img || !strstr(img, app.UTF8String) || (selfImg && strcmp(img, selfImg) == 0) || strstr(img, "MeowTok.dylib")) continue;
        unsigned cnt = 0;
        const char **names = objc_copyClassNamesForImage(img, &cnt);
        if (!names) continue;
        for (unsigned k = 0; k < cnt; k++) {
            const char *name = names[k];
            if (!CLDScanWanted(name) || !strncmp(name, "CLD", 3)) continue;
            @autoreleasepool {
                @try {
                    Class cls = objc_getClass(name);
                    if (cls) {
                        members += CLDScanClass(cls, name, f);
                        classes++;
                    }
                } @catch (__unused NSException *e) {}
            }
        }
        free(names);
    }

    CLDScanLine(f, YES, @"==== Проверка API модуля «Авто огонёк»: ✓ есть / ✗ нет, сигнатура ====");
    for (size_t i = 0; i < sizeof(kAPI) / sizeof(*kAPI); i++) {
        Class c = objc_getClass(kAPI[i].cls);
        SEL s = sel_registerName(kAPI[i].sel);
        Method m = !c ? NULL : (kAPI[i].meta ? class_getClassMethod(c, s) : class_getInstanceMethod(c, s));
        NSString *enc = m ? @(method_getTypeEncoding(m) ?: "") : (c ? @"нет метода" : @"нет класса");
        CLDScanLine(f, YES, [NSString stringWithFormat:@"%@ %c[%s %s]  %@  — %@",
                             m ? @"✓" : @"✗",
                             kAPI[i].meta ? '+' : '-',
                             kAPI[i].cls,
                             kAPI[i].sel,
                             enc,
                             @(kAPI[i].role)]);
    }

    Protocol *p = objc_getProtocol("TTKIMContactStreakService");
    SEL listSel = sel_registerName("allStreakUniqueIDsForSingleChatWithLimitCount:");
    struct objc_method_description d = {0};
    if (p) d = protocol_getMethodDescription(p, listSel, YES, YES);
    if (p && !d.name) d = protocol_getMethodDescription(p, listSel, NO, YES);
    CLDScanLine(f, YES, [NSString stringWithFormat:@"%@ <TTKIMContactStreakService> %s  %@  — список огоньков",
                         d.name ? @"✓" : @"✗",
                         sel_getName(listSel),
                         d.types ? @(d.types) : (p ? @"нет метода" : @"нет протокола")]);

    CLDScanLine(f, YES, [NSString stringWithFormat:@"Итого просканировано: классов %lu, свойств и методов %lu",
                         (unsigned long)classes, (unsigned long)members]);
    fclose(f);
    return [NSURL fileURLWithPath:path];
}

void CLDRuntimeScan(void (^done)(NSURL *file)) {
    static dispatch_queue_t scanQueue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ scanQueue = dispatch_queue_create("com.meowtok.scanner", DISPATCH_QUEUE_SERIAL); });
    dispatch_async(scanQueue, ^{
        NSURL *url = nil;
        @try {
            url = CLDScanReport();
        } @catch (__unused NSException *e) {}
        CLDLog(@"scanner: %@", url ? @"отчёт записан" : @"не удалось записать отчёт");
        if (done) {
            dispatch_async(dispatch_get_main_queue(), ^{
                done(url);
            });
        }
    });
}
