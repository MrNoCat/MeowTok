// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#import <UIKit/UIKit.h>

// 2.1.27 (owner: «папки… интерфейс ты должен полностью у эталона взять»): the reference's window for anything more than a
// sentence — a sheet rising from the bottom with a grip, corners of 28, a title, words, lists of choices (a ring each,
// the chosen one filled with a check), rows with an icon, a red row for what removes, an outlined field, and buttons
// stacked under it: the main one filled with the accent, the rest quiet. A button closes it unless kept open.
@interface CLDPanel : NSObject
+ (instancetype)withTitle:(NSString *)title;
- (instancetype)subtitle:(NSString *)text;
- (instancetype)text:(NSString *)text;
- (instancetype)option:(NSString *)title chosen:(BOOL)chosen stay:(BOOL)stay tap:(void (^)(void))tap;
- (instancetype)item:(NSString *)symbol title:(NSString *)title detail:(NSString *)detail tap:(void (^)(void))tap;
- (instancetype)danger:(NSString *)symbol title:(NSString *)title detail:(NSString *)detail tap:(void (^)(void))tap;
- (UITextField *)field:(NSString *)placeholder text:(NSString *)text;
- (instancetype)primary:(NSString *)title keepOpen:(BOOL)keep tap:(void (^)(void))tap;
- (instancetype)quiet:(NSString *)title tap:(void (^)(void))tap;
- (void)setError:(NSString *)error;   // under the field
- (void)show;
- (void)close;
@end
