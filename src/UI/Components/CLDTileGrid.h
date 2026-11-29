// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDTileGrid — the mod menu's section tiles laid out like iOS home-screen widgets (0.70, owner:
// «зажимаешь в меню в любом свободном месте и двигаешь разделы, как на iOS; так же уменьшаешь размер
// разделов, как виджет»).
//
// Three sizes: 0 small (three in a row: picture + name), 1 medium (two in a row, the old tile),
// 2 wide (the whole row: picture, name and what is inside). A long press anywhere on the menu's free
// space starts editing (-setEditing:): the tiles jiggle, each gets a size button in its corner;
// a long press on a tile picks it up right away — drag it where it should go, the others make room.
// Order and sizes are saved in menu.order / menu.sizes by the tiles' keys (the sections' Russian
// names, so a language switch keeps them). Tapping a tile while editing does nothing.
#import <UIKit/UIKit.h>

@interface CLDTileGrid : UIView
// Builds the tile for a key at a size; called again when a tile changes size.
@property (nonatomic, copy) UIView *(^makeTile)(NSString *key, NSInteger size);
// Editing started / ended (the menu shows its «Готово»).
@property (nonatomic, copy) void (^onEditing)(BOOL editing);
@property (nonatomic, readonly) BOOL editing;
- (instancetype)initWithKeys:(NSArray<NSString *> *)keys;
- (void)setEditing:(BOOL)editing animated:(BOOL)animated;
- (NSInteger)sizeOfKey:(NSString *)key;
+ (NSArray<NSString *> *)orderedKeys:(NSArray<NSString *> *)keys;   // saved order applied
+ (BOOL)editingNow;   // survives a menu rebuild
+ (void)resetEditing;   // 2.1.19: a fresh menu starts out of the editing mode
@end
