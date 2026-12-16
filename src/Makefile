TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = TikTok

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MeowTok

MeowTok_FILES = Tweak.x \
                  UI/Components/CLDStickerPicker.m UI/Components/CLDScrollAnimPicker.m \
                  Core/CLDLogger.m \
                  Features/Debug/CLDCrashCatch.m \
                  Core/CLDFiles.m \
                  UI/CLDAdminViewController.m \
                  UI/Components/CLDTileGrid.m \
                  Features/Video/CLDExactDates.x \
                  Features/Video/CLDAdaptiveUI.x \
                  Core/CLDLoc.m \
                  Core/CLDSettings.m \
                  Core/CLDUpdate.m \
                  Core/CLDRebind.c \
                  Features/Guard/CLDBrandLock.m \
                  Features/Guard/CLDMachHash.c \
                  Features/Guard/CLDIntegrity.m \
                  Features/Guard/CLDVersionGate.m \
                  Theme/CLDTheme.m \
                  Features/Badges/CLDLiftSubject.m \
                  Theme/CLDShapes.m \
                  UI/Components/CLDSparkChip.m \
                  UI/Components/CLDSectionArt.m \
                  UI/Components/CLDSurfaceView.m \
                  UI/Components/CLDRowView.m \
                  UI/Components/CLDBentoUI.m \
                  UI/Components/CLDPreviewArt.m \
                  UI/Components/CLDSheet.m \
                  UI/Components/CLDPickerHost.m \
                  UI/CLDSettingsViewController.m \
                  Features/Download/CLDDownloader.m \
                  Features/Typing/CLDTypingAnim.m \
                  Features/Typing/CLDCaret.m \
                  Features/Typing/CLDDust.m \
                  Features/Ghost/CLDGhostHook.x \
                  Features/Download/CLDDownloadHUD.m \
                  Features/OLED/CLDBurnInGuard.m \
                  Features/Fonts/CLDFontHook.x \
                  Features/Avatar/CLDAvatarHook.x \
                  Features/Video/CLDFillHook.x \
                  Features/Video/CLDSeekWave.x \
                  Features/Theme/CLDAccentTint.x \
                  Features/Theme/CLDNewYearTheme.x \
                  Features/Comments/CLDCommentTools.x \
                  Features/Like/CLDLikeMorph.x \
                  Features/M3/CLDM3Hook.x \
                  Features/Loader/CLDMorphLoader.m \
                  Features/Loader/CLDLoaderHook.x \
                  Features/Badges/CLDRegistry.m \
                  Features/Badges/CLDBadgeView.m Features/Badges/CLDNickFX.m \
                  Features/Badges/CLDBadgeHook.x \
                  Features/Brand/CLDBrandHook.x \
                  Features/Region/CLDRegionHook.x \
                  Features/Privacy/CLDPrivacy.x \
                  Features/Video/CLDRememberSpeed.m \
                  Features/Like/CLDStoryLikeCount.x \
                  Features/Comments/CLDCommentBackground.x \
                  Features/Video/CLDBeatHaptics.x \
                  Features/Video/CLDSponsorSkip.x \
                  Features/Video/CLDSponsorDB.m \
                  Features/Video/CLDSponsorAudio.m \
                  Features/Video/CLDSponsorSpeech.m \
                  Features/Video/CLDMusicSave.x \
                  UI/CLDFlagsEditor.m \
                  Features/Inbox/CLDChatLook.x Features/Inbox/CLDChatFolders.x \
                  Features/Video/CLDAmbient.x \
                  Features/Video/CLDAntiHDR.x \
                  Features/Video/CLDEngineAudioTap.x \
                  Features/Video/CLDStickerBubbleFix.x \
                  Features/Video/CLDScrollAnim.x \
                  Features/Streak/CLDStreak.m \
                  Features/Streak/CLDRuntimeScanner.m \
                  Features/Streak/CLDStreakHook.x \
                  Features/Streak/CLDStreakWake.x \
                  Features/Auth/CLDAuthFix.x \
                  Features/Auth/CLDKeychainFix.x \
                  Features/Auth/CLDBundleIdentity.x \
                  Features/Auth/CLDBundleCheck.m \
                  Hooks/CLDSettingsEntryHook.x \
                  Hooks/CLDDownloadHook.x \
                  Hooks/CLDAdHook.x \
                  Features/Fun/CLDZeroG.x \
                  Features/Fun/CLDProMotion.x \
                  Features/Theme/CLDGlassSurfaces.x \
                  Features/Theme/CLDTikTokGlass.x \
                  Features/Fun/CLDMotionCues.x \
                  Features/Video/CLDFeedButtons.x \
                  Features/Fun/CLDKonata.x \
                  Features/Fun/CLDMotionBlur.x Features/Fun/CLDPranks.x \
                  Features/Inbox/CLDMessageTime.x \
                  UI/Components/CLDInfoCard.m \
                  UI/Components/CLDColorPicker.m \
                  UI/Components/CLDPanel.m \
                  Features/Video/CLDVideoMeta.x \
                  Features/Video/CLDRoundCovers.x \
                  Features/Inbox/CLDReadAll.x \
                  Features/Comments/CLDStickerSaver.m \
                  Features/Inbox/CLDChatGlow.x \
                  Features/Inbox/CLDSkylightTap.x \
                  Features/Links/CLDSafariLinks.x \
                  Features/Video/CLDDescInfo.x \
                  Features/M3/CLDProfileTabs.x Features/M3/CLDProfileLook.x \
                  Features/Fun/CLDExtras.x \
                  Features/Fun/CLDOwnRepost.x \
                  Features/Fonts/CLDEmojiFont.x \
                  Features/Fonts/CLDCBDT.m \
                  Features/Badges/CLDSocial.m Features/Badges/CLDVerify.x Features/Badges/CLDPeerBadges.m Features/Badges/CLDGrantNotice.m Features/Links/CLDPatcherAccount.m                    Features/M3/CLDFeedTopTabs.x                   Features/Badges/CLDNoticeNames.x                   Features/Fun/CLDLinkOpen.x \
                  Features/Badges/CLDRecPlaque.x \
                  Features/Debug/CLDSheetWatch.x \
                  Features/Debug/CLDFlex.x \
                  Features/Video/CLDProfileBannerPlay.x \
                  Features/M3/CLDHideUI.x \
                  Features/Fun/CLDMotionFX.x

MeowTok_CFLAGS = -fobjc-arc -I. -ICore -ITheme -IUI -IUI/Components -IFeatures/Download -IFeatures/OLED -IFeatures/Fonts -IFeatures/Avatar -IFeatures/Badges -IFeatures/Region -IFeatures/Streak -IFeatures/Auth -IFeatures/Loader -IFeatures/Fun -IFeatures/Guard -IFeatures/Video -IFeatures/Theme -Wno-deprecated-declarations -fvisibility=hidden -Os
MeowTok_LDFLAGS = -Wl,-dead_strip
MeowTok_LIBRARIES = sqlite3
MeowTok_FRAMEWORKS = UIKit Foundation UserNotifications QuartzCore Photos CoreTelephony Security AVFoundation CoreText UniformTypeIdentifiers PhotosUI CoreMotion ImageIO CoreVideo CoreMedia AVKit Vision CoreImage AudioToolbox Accelerate Speech WebKit

include $(THEOS_MAKE_PATH)/tweak.mk
