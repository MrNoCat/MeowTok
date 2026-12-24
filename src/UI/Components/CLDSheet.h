// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDSheet — small bottom sheet that springs up over the mod menu.
// One presenter for every picker in the mod: single choice (optionally with
// colour swatches), slider, per-item switch list, text field, action list.
// Drag down / tap outside to close.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CLDSheet : UIViewController

@property (nonatomic, readonly, getter=isClosing) BOOL closing;   // 0.84: on its way out

// Single choice. onPick fires right away (live apply), then the sheet closes.
+ (void)showOptionsFrom:(UIViewController *)host
                  title:(NSString *)title
                options:(NSArray<NSString *> *)options
               swatches:(nullable NSArray<UIColor *> *)swatches
               selected:(NSInteger)selected
                 onPick:(void (^)(NSInteger index))onPick;

// Same, but each row leads with a preview image (e.g. an avatar-shape preview).
+ (void)showOptionsFrom:(UIViewController *)host
                  title:(NSString *)title
                options:(NSArray<NSString *> *)options
                 images:(nullable NSArray<UIImage *> *)images
               selected:(NSInteger)selected
                 onPick:(void (^)(NSInteger index))onPick;

// Value snapped to `step`. onChange fires when the finger lifts.
+ (void)showSliderFrom:(UIViewController *)host
                 title:(NSString *)title
                   min:(float)min
                   max:(float)max
                  step:(float)step
                 value:(float)value
                format:(NSString *(^)(float v))format
              onChange:(void (^)(float v))onChange;

// Same, each row led by a small view (0.73: the badge chip in «Мои значки»).
+ (void)showSwitchListFrom:(UIViewController *)host
                     title:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
                     items:(NSArray<NSString *> *)items
                     leads:(nullable NSArray<UIView *> *)leads
                    states:(NSArray<NSNumber *> *)states
                 emptyText:(nullable NSString *)emptyText
                  onToggle:(void (^)(NSInteger index, BOOL on))onToggle;

// Per-item on/off list. Empty `items` shows `emptyText`.
+ (void)showSwitchListFrom:(UIViewController *)host
                     title:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
                     items:(NSArray<NSString *> *)items
                    states:(NSArray<NSNumber *> *)states
                 emptyText:(nullable NSString *)emptyText
                  onToggle:(void (^)(NSInteger index, BOOL on))onToggle;

// Pick several: rows with switches and a `doneTitle` button; onDone gets every row's
// state, after the sheet is gone. Closing it any other way picks nothing.
+ (void)showSwitchListFrom:(UIViewController *)host
                     title:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
                     items:(NSArray<NSString *> *)items
                    states:(NSArray<NSNumber *> *)states
                 doneTitle:(NSString *)doneTitle
                    onDone:(void (^)(NSArray<NSNumber *> *states))onDone;

// One-line input. onDone fires after the sheet is gone.
+ (void)showTextFieldFrom:(UIViewController *)host
                    title:(NSString *)title
              placeholder:(nullable NSString *)placeholder
                     text:(nullable NSString *)text
                   onDone:(void (^)(NSString *text))onDone;

// Photo grid: a thumbnail per item (loaded from `thumbURLs`), tap to pick; nothing is picked
// at first. onDone gets the picked indexes, after the sheet is gone; closing it any other way
// picks nothing.
+ (void)showPhotoPickerFrom:(UIViewController *)host
                      title:(NSString *)title
                   subtitle:(nullable NSString *)subtitle
                  thumbURLs:(NSArray<NSString *> *)thumbURLs
                  doneTitle:(NSString *)doneTitle
                     onDone:(void (^)(NSIndexSet *picked))onDone;

// Yes / no card: accent `confirmTitle`, grey `cancelTitle`. onConfirm fires after the sheet is gone.
+ (void)showConfirmFrom:(UIViewController *)host
                  title:(NSString *)title
                message:(nullable NSString *)message
           confirmTitle:(NSString *)confirmTitle
            cancelTitle:(NSString *)cancelTitle
              onConfirm:(void (^)(void))onConfirm;

// Action list; `destructive` is painted red (-1 = none).
// onPick fires after the sheet is gone, so it may present something else.
+ (void)showActionsFrom:(UIViewController *)host
                  title:(NSString *)title
               subtitle:(nullable NSString *)subtitle
                actions:(NSArray<NSString *> *)actions
                symbols:(nullable NSArray<NSString *> *)symbols
            destructive:(NSInteger)destructive
                 onPick:(void (^)(NSInteger index))onPick;

// Same as above, plus `onCancel` fired when dismissed without choosing an action (tap outside / drag / close).
+ (void)showActionsFrom:(UIViewController *)host
                  title:(NSString *)title
               subtitle:(nullable NSString *)subtitle
                actions:(NSArray<NSString *> *)actions
                symbols:(nullable NSArray<NSString *> *)symbols
            destructive:(NSInteger)destructive
                 onPick:(void (^)(NSInteger index))onPick
               onCancel:(nullable void (^)(void))onCancel;

@end

NS_ASSUME_NONNULL_END
