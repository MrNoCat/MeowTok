// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDRegistry — meowtok cosmetic identity: which TikTok account has which badges.
//
// Keyed by the TikTok account uid (AWEUserModel.userID) — a username can change, the
// uid cannot. Sources, merged (local wins): the panel's map on a granting device, and
// the shared list every meowtok install downloads from CLDBadgesFeedURL (badges.json in
// a Cloudflare Worker, server/badges-worker). With a server token saved in the panel, every change is
// published to that file automatically; the token lives only on that device.
//
// Every badge carries its own nickname gradient. A user may show the gradient of any
// badge they have (default: the badge granted most recently) or none at all.
//
// Roles. owner (@m3owmeres) may grant everything and create custom badges; a holder of
// the `developer` badge may grant every ordinary badge but not owner / developer /
// custom ones. The rule is enforced when ANY device reads the list, not only in the
// panel: a privileged grant (owner, developer, custom) counts only when its recorded
// granter is the owner uid published in the file ("_owner"); anything else is dropped.
// shortcut: the granter field is as trustworthy as the server write token — anyone who
// holds that token can forge it; upgrade to owner-signed grants (P-256, key in the
// owner's keychain, public key baked into the build) if tokens are handed to others.
//
// File format (per uid):
//   {"badges":[ids], "name":"handle", "nick":"display name",
//    "grants":{bid:{"by":uid,"byName":"handle","at":unix}},
//    "custom":{cid:{"title":…, "desc":…}}}
// plus top-level "_owner": uid. Old files (beta/early ids, "nicks" colours) migrate on read.
#import <UIKit/UIKit.h>

// 0.98: posted (coalesced) when the name index learned someone or the badge list changed.
extern NSString * const CLDRegistryNamesChangedNotification;

@interface CLDBadgeDef : NSObject
@property (nonatomic, copy) NSString *bid;      // "owner" / "developer" / "c1730…" (custom)
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *desc;
@property (nonatomic, copy) NSString *symbol;   // SF Symbol name
@property (nonatomic) uint32_t c1, c2;          // chip + nickname gradient
@property (nonatomic) BOOL custom;
@property (nonatomic, copy) NSString *grantedBy;   // @handle of the granter, when known
@property (nonatomic, strong) NSDate *grantedAt;   // nil for legacy grants
@property (nonatomic, copy) NSString *imageURL;    // custom badge picture (https), nil → the symbol
@property (nonatomic) BOOL hasTint;                // 0.98: the picture is painted with tintHex (the reference «colour»)
@property (nonatomic) uint32_t tintHex;
@property (nonatomic) BOOL external;               // 0.98: another mod's badge (the reference) — never colours the nick
@end

// 0.98: badges another TikTok mod (the reference, margy.narez.xyz) gives an account — read from its public list at
// runtime, shown beside MeowTok's (CLDPeerBadges.m). Nothing of the reference is bundled.
NSArray<CLDBadgeDef *> *CLDPeerDefs(NSString *uid);
BOOL CLDPeerHas(NSString *uid);
NSArray<NSNumber *> *CLDPeerGradient(NSString *uid);   // 2.1.7: the reference's nick colours (RRGGBB numbers), nil if none

@interface CLDUserStyle : NSObject
@property (nonatomic, copy) NSArray<CLDBadgeDef *> *badges;   // the ones to draw, catalog order
@property (nonatomic, copy) NSArray<NSString *> *badgeIDs;
@property (nonatomic) BOOL hasNickColor;
@property (nonatomic) uint32_t nickHex;
@property (nonatomic) uint32_t nickHex2;      // second gradient stop
@property (nonatomic) BOOL nickGradient;      // YES → horizontal nickHex→nickHex2 gradient
@property (nonatomic, copy) NSArray<NSNumber *> *nickStops;   // 2.1.7: 3+ stops (the reference), nickHex/nickHex2 = first/last
@property (nonatomic, copy) NSString *uid;
@end

extern NSString * const CLDOwnerUsername;       // "m3owmeres" (владелец @m3owmeres m3owmeres)
extern NSString * const CLDBadgesFeedURL;       // default badges server URL; empty → local only

@interface CLDRegistry : NSObject
+ (instancetype)shared;

- (CLDBadgeDef *)badgeForID:(NSString *)bid;    // catalog badges only
- (NSArray<NSString *> *)catalogIDs;            // display order
- (BOOL)isPrivileged:(NSString *)bid;           // owner / developer / custom
- (CLDUserStyle *)styleForUser:(id)userModel;   // nil when the user has no meowtok style
- (CLDUserStyle *)styleForUID:(NSString *)uid;  // same, when only the uid is known

- (NSString *)usernameFromUser:(id)user;        // lowercased @handle without "@"; nil if unknown
- (NSString *)uidFromUser:(id)user;             // AWEUserModel.userID as a string; nil if unknown
- (id)currentUserModel;                         // logged-in AWEUserModel, nil if logged out
- (NSString *)currentUsername;                  // logged-in account's @handle
- (NSString *)currentUID;
- (BOOL)isOwnerCurrent;
- (BOOL)isDeveloperCurrent;                     // logged-in account holds a valid developer badge
- (BOOL)canGrant:(NSString *)bid;               // for the logged-in account
- (BOOL)canCreateCustom;                        // owner only

// Granted to a uid (validated, migrated), catalog order then custom ones.
- (NSArray<CLDBadgeDef *> *)badgeDefsForUID:(NSString *)uid;
- (NSArray<NSString *> *)badgesForUID:(NSString *)uid;
// 2.1.4 + 1.3.26 + 1.3.46: built-in, admin-granted (multiple per user), and user-created personal avatar frames.
- (NSString *)frameIDForUID:(NSString *)uid;
- (NSDictionary *)frameInfoForUID:(NSString *)uid;   // {frame, title, style, c1, c2, spin, at?, by?, own?}
- (NSArray<NSString *> *)grantedFrameIDsForUID:(NSString *)uid;   // all admin-granted frame IDs (+ implicit rays for supporter)
- (NSArray<NSDictionary *> *)availableFramesForUID:(NSString *)uid; // all frames user can equip (granted + personal "_own" if created)
- (BOOL)anyFrames;
- (BOOL)setFrame:(NSString *)frameID forUID:(NSString *)uid name:(NSString *)name;   // nil = clear all; non-nil = grant & set primary
- (BOOL)setFrame:(NSString *)frameID granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name; // grant/revoke individual frame
- (BOOL)canCreateOwnFrameForUID:(NSString *)uid;     // admin-granted personal frame builder access (always YES for owner)
- (BOOL)setCanCreateOwnFrame:(BOOL)on forUID:(NSString *)uid name:(NSString *)name;
- (NSDictionary *)ownFrameForUID:(NSString *)uid;    // user's personal custom frame {id:"_own", title, style, c1, c2, spin, own:@YES}
- (void)setLocalFramePick:(NSString *)fid;           // current user picks active frame (fid / "_own" / "_none")
- (void)setLocalOwnFrame:(NSDictionary *)def;        // current user saves personal custom frame (nil = delete)
- (NSArray<NSDictionary *> *)allFrames;              // built-in "rays" + custom frames
- (NSDictionary *)frameDefForID:(NSString *)fid;     // {id, title, style, c1, c2, spin, builtin}
- (NSString *)createCustomFrameTitled:(NSString *)title style:(NSString *)style c1:(NSString *)c1 c2:(NSString *)c2 spin:(BOOL)spin;
- (BOOL)updateCustomFrame:(NSString *)fid title:(NSString *)title style:(NSString *)style c1:(NSString *)c1 c2:(NSString *)c2 spin:(BOOL)spin;
- (BOOL)deleteCustomFrame:(NSString *)fid;
- (NSString *)nameForUID:(NSString *)uid;       // last known @handle, for display
- (NSString *)nickForUID:(NSString *)uid;
- (NSString *)uidForUsername:(NSString *)handle;
- (BOOL)setCustomBadge:(NSString *)cid title:(NSString *)title desc:(NSString *)desc forUID:(NSString *)uid;   // 0.84   // 0.84: from fresh server names / the list / people seen
- (BOOL)setBadge:(NSString *)bid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name nick:(NSString *)nick note:(NSString *)note;       // last known display name (admin panel search)
- (NSDate *)lastGrantForUID:(NSString *)uid;    // the newest grant, nil if unknown
- (NSString *)granterSummaryForUID:(NSString *)uid;   // "выдал @x" (most recent grant), nil if unknown

// Panel (owner / developer)
- (NSArray<NSString *> *)allUIDs;               // every uid with an entry (local ∪ shared)
- (BOOL)setBadge:(NSString *)bid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name nick:(NSString *)nick;
- (NSString *)createCustomBadgeTitled:(NSString *)title desc:(NSString *)desc forUID:(NSString *)uid
                                 name:(NSString *)name nick:(NSString *)nick;   // nil if not allowed
- (void)removeUID:(NSString *)uid;              // owner only
- (NSString *)exportJSON;                       // the shared-list file
- (void)refreshShared;                          // re-download CLDBadgesFeedURL
- (void)noteViewedUser:(id)user;                // remembers the last opened profile (for granting)
@property (nonatomic, readonly) NSDictionary *lastViewed;   // {"uid","name","nick"} or nil

// Display-name → uid for styled users, so any label showing a styled user's name
// (likes list, followers, reposts…) can be decorated. Learned as users are seen.
- (NSString *)uidForDisplayName:(NSString *)text;
- (void)learnUser:(id)user;
- (void)indexHandlesFrom:(NSDictionary *)map;   // 0.98: me.json names/handles → uid (styled set untouched)
// Any thread, cheap: is this uid in the downloaded badge list (worth learning its name)?
- (BOOL)mayBeStyledUID:(NSString *)uid;

// Auto-publish (granting device only)
- (BOOL)hasPublishToken;
- (NSString *)publishToken;
- (void)setPublishToken:(NSString *)token;      // empty → forget
- (NSString *)publishStatus;                    // last result, for the panel
- (void)publishNow;
- (void)publishNowWithCompletion:(void (^)(BOOL ok, NSString *status))done;
// Owner: give custom badge `cid` of `uid` a picture (square-cropped to 96 px PNG, uploaded to
// the badges server next to badges.json). done(ok, message) on the main queue.
- (void)setImage:(UIImage *)image forCustomBadge:(NSString *)cid uid:(NSString *)uid done:(void (^)(BOOL ok, NSString *msg))done;
- (NSArray<CLDBadgeDef *> *)customDefsForUID:(NSString *)uid;
- (NSString *)serverURL;                         // override (badges.serverURL) or CLDBadgesFeedURL
- (void)setServerURL:(NSString *)url;           // https only; empty → default

// The logged-in user's own display choice.
- (BOOL)isBadgeHidden:(NSString *)bid;
- (void)setBadge:(NSString *)bid hidden:(BOOL)hidden;
- (NSString *)pickedGradient;                   // bid whose gradient the nick uses; nil → default
- (void)setPickedGradient:(NSString *)bid;
- (BOOL)nickGradientOn;
- (void)setNickGradientOn:(BOOL)on;

+ (NSString *)normalizeUsername:(NSString *)raw;  // trims, strips "@", lowercases; nil if empty
+ (NSString *)normalizeUID:(NSString *)raw;       // digits only; nil if none
@end
