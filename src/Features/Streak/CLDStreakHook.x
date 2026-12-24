// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDStreakHook.x — Logos hooks for TikTok streak metadata discovery,
// inbox chat list readiness, real TikTok sticker capture, and account switch safety.
// Hooks NEVER send messages directly on UI render; all sending is governed strictly
// by CLDStreak's daily scheduler and pre-send verification pipeline.

#import <UIKit/UIKit.h>
#import "CLDStreak.h"
#import "CLDSafeKV.h"

// 1. 1:1 Streak Notice View (AWEIMStreaksNoticeView)
// Captures peerUser (TTKIMContactUser) and streakViewInfo (<AWEStreakViewInfoProtocol>)
// to enrich local profile metadata (avatar, nickname, conversationID) without triggering
// unscheduled sends. Group streak notices (-initWithGroupAvatar:...) are intentionally ignored.
%hook AWEIMStreaksNoticeView
- (id)initWithCurrentUser:(id)currentUser peerUser:(id)peerUser streakViewInfo:(id)info {
    id r = %orig;
    @try {
        [CLDStreak.shared noticeSeenForPeer:peerUser info:info source:@"notice"];
    } @catch (__unused NSException *e) {}
    return r;
}
%end

// 2. Inbox Chat List Loaded Trigger (AWEIMInboxDataManager)
// Notifies CLDStreak when TikTok's IM inbox finishes fetching the conversation list,
// allowing full pagination and catch-up checks if today's scheduled time has already passed.
%hook AWEIMInboxDataManager
- (void)setHasFetchedChatList:(BOOL)fetched {
    %orig;
    if (fetched) {
        @try {
            [CLDStreak.shared handleInboxDidFetchChatList];
        } @catch (__unused NSException *e) {}
    }
}
%end

// 3. TikTok sticker models seen in the app (the emoticon engine) are captured for the sticker picker.
// 0.90: TikTok 47.x names the id setter -setIdentifier: (there is no AWEIMStickerMessage class).
%hook AWEIMEmoticonModel
- (void)setIdentifier:(id)identifier {
    %orig;
    @try {
        [CLDStreak.shared captureStickerCandidateFromObject:self];
    } @catch (__unused NSException *e) {}
}
%end

// 3b. 0.106 (owner: «свои стикеры для продления»): whenever TikTok builds a sticker message (the user sends a sticker
// from their own / favourite stickers in any chat), that sticker is remembered as «свой» for the streak.
static void CLDOwnSticker(id model) {
    if (!model) return;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { [CLDStreak.shared captureOwnStickerFromObject:model]; } @catch (__unused NSException *e) {} });
}
%hook AWEIMShareMessageCreater
+ (id)createSendStickerMessageModel:(id)model scene:(id)scene awemeModel:(id)aweme attachmentType:(int)type referenceVideoAuthorId:(id)author {
    CLDOwnSticker(model); return %orig;
}
+ (id)createSendStickerMessageModel:(id)model scene:(id)scene referenceVideo:(id)video attachmentType:(int)type {
    CLDOwnSticker(model); return %orig;
}
+ (id)sendMessageTemplateWithStickerModel:(id)model { CLDOwnSticker(model); return %orig; }
+ (id)sendMessageTemplateWithStickerModel:(id)model sourceSetID:(long long)set { CLDOwnSticker(model); return %orig; }
+ (id)sendMessageTemplateWithStickerItem:(id)item { CLDOwnSticker(item); return %orig; }
+ (id)sendMessageTemplateWithStickerItem:(id)item awemeModel:(id)aweme attachmentType:(int)type { CLDOwnSticker(item); return %orig; }
+ (id)sendMessageTemplateWithStickerItem:(id)item awemeModel:(id)aweme attachmentType:(int)type referenceVideoAuthorId:(id)author {
    CLDOwnSticker(item); return %orig;
}
%end

// 3c. 2.1.6: the favourites TikTok's sticker panel loads are kept for the streak's picker (nothing to send first).
extern __weak id gCLDFavPresenter;
%hook AWEIMEmoticonFavoriteListPresenter
- (void)setFavoriteStickerItems:(NSMutableArray *)items {
    %orig;
    gCLDFavPresenter = self;
    @try {
        if ([items isKindOfClass:NSArray.class]) [CLDStreak.shared captureFavoriteItems:[items copy]];
    } @catch (__unused NSException *e) {}
}
- (void)p_endRefreshingWithStickerItems:(id)items error:(id)error {
    %orig;
    gCLDFavPresenter = self;
    @try {
        id all = CLDSafeKV(self, @"favoriteStickerItems");
        NSArray *snap = [all isKindOfClass:NSArray.class] ? [all copy] : ([items isKindOfClass:NSArray.class] ? [items copy] : nil);
        if (snap) [CLDStreak.shared captureFavoriteItems:snap];
    } @catch (__unused NSException *e) {}
}
%end

// 4. Account Switch Protection (AWEAccountManager)
// Cancels any pending send queue from the previous account and reloads per-account state.
// 0.90: the account object is AWEUserService in TikTok 47.x (AWEAccountManager does not exist).
void CLDKeychainTraceRearm(void);   // CLDKeychainFix.x
%hook AWEUserService
- (void)updateCurrentUser:(id)user {
    %orig;
    CLDKeychainTraceRearm();
    @try {
        [CLDStreak.shared handleAccountSwitchIfNeeded];
    } @catch (__unused NSException *e) {}
}
%end

// 5. In-App Streak Reminder Observer (Diagnostic breadcrumb only)
%hook AWEIMInAppPushStreakRemindObserver
- (void)inAppPushViewWillShow:(id)task view:(id)view {
    %orig;
    @try {
        [CLDStreak.shared probe:[NSString stringWithFormat:@"remind push: %@ / %@",
                                 NSStringFromClass([task class]), NSStringFromClass([view class])]];
    } @catch (__unused NSException *e) {}
}
%end

// 0.92 (owner's streak log: the inbox data manager returned 1 chat with no id): every chat model TikTok 47.7
// builds carries its conversation id in `sessionId` — collected as TikTok loads the inbox / chat list.
%hook AWEIMChatModel
- (void)setSessionId:(id)sessionId {
    %orig;
    @try { if ([sessionId isKindOfClass:NSString.class]) [CLDStreak.shared noteConversationID:sessionId model:self]; } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
