// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// meowtok entry point.
#import "CLDFiles.h"
#import "CLDVersion.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDBurnInGuard.h"
#import "CLDFontHook.h"
#import "CLDAvatarHook.h"
#import "CLDRegionHook.h"
#import "CLDAuthFix.h"
#import "CLDStreak.h"
#import "CLDUpdate.h"
#import "CLDKonata.h"

void CLDKeychainFixInit(void);
void CLDBundleIdentityInit(void);
BOOL CLDModDisabled(void);

%ctor {
    @autoreleasepool {
        CLDBundleIdentityInit();
        // 2.1.1 version gate: a revoked version keeps only what TikTok itself needs on a re-signed install
        // (keychain / app-group fallbacks) and installs no feature at all; CLDVersionGate shows the card.
        if (CLDModDisabled()) {
            CLDLog(@"meowtok %@: version revoked on the server — mod off, TikTok runs plain", CLDVersionString());
            CLDAuthFixInit();
            CLDKeychainFixInit();
            return;
        }
        // Feature defaults (on before the user ever opens settings).
        [CLDSettings.shared registerDefaults:@{
            @"feature.downloads"  : @YES,
            @"update.notify"      : @YES,
            @"feature.hideAds"    : @YES,
            @"feature.hideLive"   : @NO,
            @"feature.hideAI"     : @NO,
            @"feature.ghost"      : @NO,
            @"fun.zeroG"          : @NO,
            @"video.ambient"       : @YES,   // 2.1.5: Ambient on by default (as in YouTube)
            @"feature.keepDeleted" : @YES,   // 2.1.1 (owner): unsent messages stay in the chat by default
            @"typing.style"       : @1,
            @"typing.speed"       : @1.0,
            @"typing.caret"       : @YES,   // 2.1.9 (owner, video 3): the thick caret
            @"topTabs.new"        : @YES,   // 2.1.9: the feed's top tabs on the capsule (a switch again)
            @"nick.shimmer"       : @YES,   // 2.1.10: a slow sheen over gradient nicknames
            @"nick.particles"     : @YES,   // 2.1.10: badge glyphs float up from the badge row
            @"profile.avatarSide" : @1,     // 2.1.13: avatar on the left, as in the model look (0 as in TikTok, 2 right)
            @"typing.delete"      : @1,     // 2.1.9: deleted text turns to dust
            @"feature.profileBanner" : @YES,
            @"feature.fillVideo"  : @YES,
            @"feature.loader"     : @YES,
            @"feature.accentTint" : @YES,
            @"feature.seekWave"   : @YES,   // 0.84: the custom seek bar can be switched off
            @"design.style"       : @0,   // 0.85: 0 Material 3, 1 Liquid Glass, 2 Nothing UI, 3 New Year
            @"theme.newYear"      : @NO,
            @"newYear.palette"    : @0,   // 0 Pine & Gold, 1 Frost & Aurora, 2 Velvet Crimson
            @"newYear.snow"       : @YES,
            @"newYear.snowDensity": @1,   // 0 Light, 1 Medium, 2 Blizzard
            @"newYear.garland"    : @YES,
            @"newYear.frost"      : @YES,
            @"newYear.fx"         : @YES,
            @"feature.mood"       : @NO,
            @"feature.adaptiveUI" : @NO,
            @"mood.vibe"          : @0,
            @"fun.proMotion"      : @NO,
            @"fun.motionCues"     : @NO,
            @"feature.autoScroll" : @NO,
            @"autoScroll.mode"    : @0,
            @"autoScroll.seconds" : @15,
            @"autoScroll.photos"  : @YES,
            @"autoScroll.photoSeconds" : @3,
            @"like.anim"          : @0,
            @"feature.chatFolders" : @NO,
            @"feature.undoSend"   : @NO,
            @"accent.saturation"  : @1.0,
            @"feature.accentSurfaces" : @YES,
            @"feature.accentText" : @YES,
            @"fun.motionBlur"     : @NO,
            @"feature.videoMeta"  : @YES,
            @"feature.roundCovers" : @YES,
            @"covers.radius"      : @12,
            @"feature.readAll"    : @YES,
            @"chat.exactTime"     : @YES,
            @"badges.peer"      : @YES,   // 0.98: the reference's badges shown too
            @"mood.feed"          : @YES,   // 0.98: the vibe also picks the feed's videos by hashtag
            @"fx.press"           : @YES,   // 0.93 «Анимации»: on by default (owner: «больше динамичности»)
            @"fx.follow"          : @YES,
            @"fx.lists"           : @YES,
            @"fx.strength"        : @1,
            @"feature.konata"     : @NO,
            @"konata.volume"      : @0.8,
            @"konata.count"       : @3,
            @"konata.offset"      : @0,
            @"konata.size"        : @1.0,
            @"app.language"       : @"auto",   // 2.1.19: as in TikTok
            @"like.accent"        : @YES,
            @"pip.keep"           : @YES,
            @"emoji.font"         : @"",
            @"feature.feedTopTabs" : @NO,
            @"comments.repost"    : @NO,
            @"links.clipboard"    : @YES,
            @"offline.count"      : @0,
            @"comments.expandAll" : @NO,
            @"feature.hashtagFilter" : @NO,
            @"feed.hashtags"      : @[],
            @"avatar.spin"        : @NO,
            @"stickers.round"     : @NO,
            @"feature.descInfo"   : @NO,
            @"avatar.spinSpeed"   : @8,
            @"konata.touch"       : @0,
            @"konata.sound"       : @"",
            @"konata.image"       : @"",
            @"comments.copyNoAt"  : @YES,
            @"ui.notchLogo"       : @YES,
            @"ui.notchLogoMode"   : @0,
            @"feature.m3TabBar"   : @YES,
            @"feature.exactDates" : @YES,
            @"feature.m3Profile"  : @YES,
            @"feature.oledShift"  : @NO,
            @"oled.intensity"     : @2,
            @"feature.globalFont" : @NO,
            @"font.scalePct"      : @100,
            @"font.family"        : @0,
            @"font.custom"        : @"",
            @"feature.avatarShape" : @NO,
            @"avatar.shape"        : @0,
            @"avatar.border"       : @NO,    // 2.1.4: the outline is removed
            @"avatar.borderColor"  : @"000000",
            @"avatar.banners"      : @NO,
            @"feature.badges"      : @YES,
            // 2.1.1 (owner, ТЗ 6.14): region change on for everyone by default, Kazakhstan by default
            // (kCountries index 25). Whoever switched it off or picked a country keeps their choice.
            @"feature.regionSpoof" : @YES,
            @"region.index"        : @25,
            @"feature.streak"      : @NO,
            @"streak.stickerID"    : @"",
            @"streak.stickerURL"   : @"",
            @"streak.text"         : @"\U0001F525",
            @"streak.thresholdHours" : @8,
        }];
        // Always on since 0.3: no longer switchable in the menu (older installs may have them off).
        for (NSString *k in @[@"feature.fillVideo", @"feature.loader"])
            if (![CLDSettings.shared boolForKey:k]) [CLDSettings.shared setBool:YES forKey:k];
        // 0.69 (owner): no longer switches in the menu, always on — profile banner, PiP without a break,
        // comment repost. Read by their hooks as before.
        for (NSString *k in @[@"feature.profileBanner", @"pip.keep"])
            if (![CLDSettings.shared boolForKey:k]) [CLDSettings.shared setBool:YES forKey:k];
        // 0.98: «Репост комментариев» is a switch again (on by default) — the experiment answer can be turned off.
        if (![CLDSettings.shared objectForKey:@"comments.repost"]) [CLDSettings.shared setBool:YES forKey:@"comments.repost"];
        // 0.72: «Скрывать «мысли»» comes on for everyone who already wears a frame (once; it can be switched off).
        if (![CLDSettings.shared objectForKey:@"avatar.hideThoughts"] && [CLDSettings.shared integerForKey:@"avatar.frame"] > 0)
            [CLDSettings.shared setBool:YES forKey:@"avatar.hideThoughts"];
        // 0.80 (owner: «удали функцию с кастомными темами и стекло, позже будем реализовывать»): design
        // systems, .mtui themes and Liquid Glass are gone. Whoever ran one is back on Material 3 with the
        // accent picked before it (or «Облако»); an imported theme's colours are dropped.
        {
            CLDSettings *st = CLDSettings.shared;
            id prev = [st objectForKey:@"design.prevAccent"];
            BOOL had = [st objectForKey:@"design.system"] != nil;
            if (st.accent == CLDAccentTheme) {
                NSInteger p = [prev respondsToSelector:@selector(integerValue)] ? [prev integerValue] : CLDAccentCloud;
                st.accent = p >= CLDAccentGreen && p <= CLDAccentCustom ? (CLDAccent)p : CLDAccentCloud;
            }
            for (NSString *k in @[@"design.system", @"design.theme", @"design.lastGood", @"design.prevAccent", @"theme.custom"])
                if ([st objectForKey:k]) [st setObject:nil forKey:k];
            if (had) CLDLog(@"design systems removed (0.80): back to Material 3, accent %ld", (long)st.accent);
        }

        // 2.1.1 (owner): «Режим настроения», «Адаптивный интерфейс» and the «Анимации» section are removed — whoever
        // had them on is switched off once (only «Желейные кнопки», fx.press, is left).
        for (NSString *k in @[@"feature.mood", @"feature.adaptiveUI", @"fx.follow", @"fx.lists"])
            if ([CLDSettings.shared boolForKey:k]) [CLDSettings.shared setBool:NO forKey:k];
        // 2.1.4 (owner): the old avatar frames and the outline are removed — a frame is given on the server now.
        if ([CLDSettings.shared integerForKey:@"avatar.frame"] != 0) [CLDSettings.shared setInteger:0 forKey:@"avatar.frame"];
        if ([CLDSettings.shared boolForKey:@"avatar.border"]) [CLDSettings.shared setBool:NO forKey:@"avatar.border"];
        // 2.1.1 (owner, ТЗ §13): always on, no switches any more — TikTok's colours / surfaces / text in the accent,
        // our seek bar, the feed tabs on a capsule, «мысли» hidden.
        // 2.1.19 (owner: «интерфейсы мода должны совпадать с языком в настройках тик ток»): once, every install follows
        // TikTok's language; another one can be picked in the menu again.
        if (![CLDSettings.shared boolForKey:@"app.languageFollows"]) {
            [CLDSettings.shared setObject:@"auto" forKey:@"app.language"];
            [CLDSettings.shared setBool:YES forKey:@"app.languageFollows"];
        }
        // 2.1.19: «Цвет акцента на все фоны» (feature.accentSurfaces) and «Волнистая линия» (feature.seekWave) have
        // explicit switches in the menu, so they are no longer forced back on at every launch.
        for (NSString *k in @[@"feature.accentTint", @"feature.accentText",
                              @"feature.feedTopTabs", @"avatar.hideThoughts"])
            if (![CLDSettings.shared boolForKey:k]) [CLDSettings.shared setBool:YES forKey:k];
        CLDLog(@"meowtok %@ (сборка %d) loaded (mode=%ld accent=%ld custom=%@)", CLDVersionString(), CLD_BUILD,
               (long)CLDSettings.shared.mode, (long)CLDSettings.shared.accent, [CLDSettings.shared objectForKey:@"accent.custom"] ?: @"-");

        CLDFilesDir(nil);      // tidy Documents/meowtok once (before fonts / konata read their files)

        // Install the global-font hooks and prime their settings cache.
        CLDFontHookInit();
        CLDAvatarInit();
        CLDRegionInit();
        CLDAuthFixInit();
        CLDKeychainFixInit();   // login on re-signed builds: keychain access-group fallback
        CLDBundleCheckStart();

        // Start client-side guards once the UI is up.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [CLDBurnInGuard.shared refresh];
            [CLDStreak.shared startAutoRenew];   // no-op unless feature.streak is on
            CLDUpdateStart();                    // new version on the Meow Patcher feed?
            CLDKonataInit();                     // follows feature.konata from here on
        });
        // Follow the streak switch later this session (on = start, off = drop the queue).
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification
                                                        object:nil queue:nil
                                                    usingBlock:^(__unused NSNotification *n) {
            [CLDStreak.shared settingsChanged];
        }];
    }
}
