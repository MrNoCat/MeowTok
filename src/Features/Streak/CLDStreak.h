// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDStreak — «Авто огонёк» для MeowTok (iOS)
// Полная реализация обнаружения серий, проверки их состояния по актуальным данным TikTok,
// ежедневного расписания, защиты от дублей, отправки реального стикера/текста и экрана настроек.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CLDStreakDialogStatus) {
    CLDStreakDialogStatusNeedsMyMessage = 0,   // Требуется моё сообщение за текущий день серии
    CLDStreakDialogStatusSentToday,            // Отправлено (авто-огонёк отправил, ждём ответа собеседника)
    CLDStreakDialogStatusConfirmedExtended,    // Отправлено · Огонёк уже активен (серия подтверждённо продлена)
    CLDStreakDialogStatusAlreadyWroteToday,    // Сегодня уже писал (я написал вручную)
    CLDStreakDialogStatusWaitingForReply,      // Ожидается ответ (я уже написал, собеседник ещё не ответил, огонёк серый)
    CLDStreakDialogStatusActiveToday,          // Огонёк уже активен (обе стороны написали в текущем окне)
    CLDStreakDialogStatusExcluded,             // Исключён (пользователь в списке исключений)
    CLDStreakDialogStatusNotSelected,          // Не выбран (в режиме ручного выбора получателей)
    CLDStreakDialogStatusExpired,              // Серия завершилась (автоматически не восстанавливается)
    CLDStreakDialogStatusInFlight,             // В процессе отправки
    CLDStreakDialogStatusUncertainTimeout,     // Ошибка (тайм-аут: результат не подтверждён, повтор заблокирован)
    CLDStreakDialogStatusUnknownState,         // Ошибка проверки (неизвестное или устаревшее состояние)
    CLDStreakDialogStatusError                 // Ошибка отправки или недоступен выбранный стикер
};

typedef NS_ENUM(NSInteger, CLDStreakRecipientMode) {
    CLDStreakRecipientModeAllExceptExcluded = 0, // По умолчанию: все с существующей серией, кроме исключений
    CLDStreakRecipientModeSelectedOnly = 1       // Только выбранные пользователи (исключения имеют приоритет)
};

typedef NS_ENUM(NSInteger, CLDStreakContentType) {
    CLDStreakContentTypeSticker = 0,             // По умолчанию: настоящий стикер TikTok «Огонь»
    CLDStreakContentTypeText = 1                 // Свой текст
};

typedef NS_ENUM(NSInteger, CLDStreakExecutionMode) {
    CLDStreakExecutionModeInAppAndCatchUp = 0,   // Во время работы приложения + досыл пропущенного за сегодня
    CLDStreakExecutionModeIOSBGAppRefresh = 1,   // Фоновое обновление iOS BGAppRefresh (если разрешено в Info.plist)
    CLDStreakExecutionModeServerCoordinator = 2  // С синхронизацией серверного координатора
};

typedef NS_ENUM(NSInteger, CLDStreakServerSyncState) {
    CLDStreakServerSyncStateDisabled = 0,        // Автономная серверная отправка недоступна / выключена
    CLDStreakServerSyncStateSynced = 1,          // Настройки, расписание и исключения синхронизированы
    CLDStreakServerSyncStatePendingOffline = 2,  // Изменено без интернета — ещё не применено сервером
    CLDStreakServerSyncStateAuthExpired = 3,     // Истекла серверная авторизация
    CLDStreakServerSyncStateError = 4            // Ошибка синхронизации с сервером
};

@interface CLDStreakContactEntry : NSObject
@property (nonatomic, copy) NSString *uid;
@property (nonatomic, copy, nullable) NSString *secUID;
@property (nonatomic, copy) NSString *conversationID;
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, copy, nullable) NSString *username;
@property (nonatomic, copy, nullable) NSString *avatarURL;
@property (nonatomic, assign) NSInteger days;
@property (nonatomic, assign) BOOL isActiveToday;
@property (nonatomic, assign) BOOL isGrey;
@property (nonatomic, assign) NSTimeInterval activeStartTime;
@property (nonatomic, assign) NSTimeInterval endAtTime;
@property (nonatomic, assign) NSTimeInterval remindAtTime;
@property (nonatomic, assign) NSTimeInterval selfTimestamp;
@property (nonatomic, assign) NSTimeInterval peerTimestamp;
@property (nonatomic, assign) NSTimeInterval lastRefreshTime;
@property (nonatomic, copy) NSString *streakWindowKey;
@property (nonatomic, assign) BOOL selfWroteInCurrentWindow;
@property (nonatomic, assign) BOOL peerWroteInCurrentWindow;
@property (nonatomic, assign) BOOL isExcluded;
@property (nonatomic, assign) BOOL isExplicitlySelected;
@property (nonatomic, assign) CLDStreakDialogStatus status;
@property (nonatomic, copy) NSString *statusTitle;
@property (nonatomic, copy) NSString *statusDetail;
@end

@interface CLDStreakStickerCandidate : NSObject
@property (nonatomic, copy) NSString *stickerID;
@property (nonatomic, copy, nullable) NSString *packageID;
@property (nonatomic, copy, nullable) NSString *resourceID;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, copy, nullable) NSString *animateURL;
@property (nonatomic, copy, nullable) NSString *staticURL;
@property (nonatomic, assign) NSInteger stickerType;
@property (nonatomic, assign) CGFloat width;
@property (nonatomic, assign) CGFloat height;
@property (nonatomic, assign) BOOL isFireDefault;
@property (nonatomic, strong, nullable) id rawEmoticonModel;
@property (nonatomic, assign) BOOL isOwn;   // 0.106: a sticker the user sent themselves (their own / favourites)
@end

@interface CLDStreak : NSObject

+ (instancetype)shared;

// --- Настройки и состояние функции ---
@property (nonatomic, assign, getter=isEnabled) BOOL enabled;
@property (nonatomic, assign) NSInteger scheduledHour;     // 0..23 (по умолчанию 12)
@property (nonatomic, assign) NSInteger scheduledMinute;   // 0..59 (по умолчанию 0)
@property (nonatomic, assign) CLDStreakRecipientMode recipientMode;
@property (nonatomic, assign) CLDStreakContentType contentType;
@property (nonatomic, copy) NSString *customText;
@property (nonatomic, copy, nullable) NSString *selectedStickerID;
@property (nonatomic, assign) BOOL dryRunTestMode;         // Тестовый режим без реальной рассылки всем контактам
@property (nonatomic, copy, nullable) NSString *testTargetUID; // Опциональный UID одного тестового диалога
@property (nonatomic, assign, readonly) BOOL isNetworkReachable;
@property (nonatomic, assign, readonly) CLDStreakExecutionMode activeExecutionMode;
@property (nonatomic, assign, readonly) CLDStreakServerSyncState serverSyncState;
@property (nonatomic, copy, readonly) NSString *serverTechnicalStatusExplanation;

// --- Аккаунт и расписание ---
- (NSString *)currentAccountUID;
- (NSDate * _Nullable)nextScheduledFireDate;
- (NSString *)formattedNextScheduledRun;
- (NSString *)formattedTimeZoneInfo;
- (void)setScheduledHour:(NSInteger)hour minute:(NSInteger)minute;

// --- Обнаружение, пагинация и фильтрация серий ---
- (void)reloadAllStreaksWithPagination:(BOOL)paginate completion:(void (^ _Nullable)(NSArray<CLDStreakContactEntry *> *entries, BOOL success))completion;
- (NSArray<CLDStreakContactEntry *> *)currentEntries;

// --- Управление получателями и исключениями (с приоритетом исключений) ---
- (BOOL)isExcludedUID:(NSString *)uid;
- (void)setExcluded:(BOOL)excluded forUID:(NSString *)uid;
- (BOOL)isExplicitlySelectedUID:(NSString *)uid;
- (void)setExplicitlySelected:(BOOL)selected forUID:(NSString *)uid;
- (BOOL)shouldSendToUID:(NSString *)uid;

// --- Стикеры TikTok ---
- (NSArray<CLDStreakStickerCandidate *> *)availableStickers;
- (CLDStreakStickerCandidate * _Nullable)resolvedActiveStickerCandidate;
- (BOOL)isSelectedStickerAvailable;
- (void)captureStickerCandidateFromObject:(id _Nullable)obj;
- (void)captureOwnStickerFromObject:(id _Nullable)obj;   // 0.106: a sticker the user just sent in a chat
- (NSArray<CLDStreakStickerCandidate *> *)ownStickers;
// 2.1.6: the account's favourite stickers (TikTok's sticker panel items), kept on the device — no need to send one first.
- (void)captureFavoriteItems:(NSArray * _Nullable)items;
// Asks TikTok's own favourites list to load (when the panel was never opened since launch); `done` on the main queue.
- (void)loadFavoritesWithCompletion:(void (^ _Nullable)(void))done;

// --- Запуск и хуки ---
- (void)startAutoRenew;
- (void)runAutoRenewNow;
- (void)runScheduledPassIsManual:(BOOL)manual dryRun:(BOOL)dryRun completion:(void (^ _Nullable)(NSDictionary *summary))completion;
- (void)settingsChanged;
- (void)handleInboxDidFetchChatList;
- (void)handleAccountSwitchIfNeeded;
- (void)noteConversationID:(NSString *)cid model:(id _Nullable)model;   // 0.92: chat ids TikTok loads (AWEIMChatModel.sessionId)
- (void)noticeSeenForPeer:(id _Nullable)peer info:(id _Nullable)info source:(NSString *)source;
- (void)probe:(NSString *)note;

// --- Серверная синхронизация и проверка сценариев ---
- (void)configureServerEndpoint:(NSString * _Nullable)urlString authToken:(NSString * _Nullable)token;
- (void)syncSettingsWithServerIfPossible;
- (NSArray<NSDictionary<NSString *, NSString *> *> *)runSelfTestVerificationScenarios;

// --- Экран настроек MeowTok ---
- (UIViewController *)settingsViewController;
- (void)presentSettingsFromViewController:(UIViewController *)presenter;
+ (void)presentSettings;

// --- Совместимость со старым API MeowTok ---
- (NSArray<NSString *> *)knownUIDs;
- (NSString *)nameForUID:(NSString *)uid;
- (BOOL)isConsented:(NSString *)uid;
- (void)setConsented:(BOOL)on forUID:(NSString *)uid;
@property (nonatomic) BOOL anyTime;   // 2.1.1: «Любое время» — send as soon as a streak waits
- (NSUInteger)consentCount;
- (NSArray<NSString *> *)liveUIDs;   // 0.100: people with a live streak (days > 0, not ended)
- (BOOL)senderAPIPresent;
- (NSArray<NSString *> *)journalLines;
- (void)clearJournal;
- (NSString *)diagnosticReport;   // 0.91: «Собрать логи огонька»
// 0.98 (owner: «кнопка „отправить тест-сообщение“ — всем, с кем огонёк, небольшое тестовое сообщение, для проверки»):
// asks first (who, what), then sends one short text to every existing streak (exclusions skipped), one by one.
- (void)sendTestMessageFrom:(UIViewController *)presenter;

@end

@interface CLDStreakSettingsViewController : UIViewController
@end

extern bool OBJC_autoStreakEnabled;
void runAutoStreakProcess(void);

NS_ASSUME_NONNULL_END
