#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSmallWindowMorePanelTab) {
    MFSmallWindowMorePanelTabApplications = 0,
    MFSmallWindowMorePanelTabFunctions
};

typedef void (^MFSmallWindowMorePanelSelectionHandler)(
    NSString *quickItemIdentifier
);
typedef void (^MFSmallWindowMorePanelEventHandler)(
    NSString *event,
    NSDictionary<NSString *, id> *details
);
typedef void (^MFSmallWindowMorePanelVisibilityHandler)(BOOL visible);

/// Flyme-style More surface. It owns only transient UI and ordered-catalog
/// edits; App routing and Function execution remain typed launcher boundaries.
@interface MFSmallWindowMorePanelController : NSObject

@property (nonatomic, copy, nullable)
    MFSmallWindowMorePanelSelectionHandler selectionHandler;
@property (nonatomic, copy, nullable)
    MFSmallWindowMorePanelEventHandler eventHandler;
@property (nonatomic, copy, nullable)
    MFSmallWindowMorePanelVisibilityHandler visibilityHandler;
@property (nonatomic, assign, readonly, getter=isVisible) BOOL visible;
@property (nonatomic, assign, readonly, getter=isAcceptingInput) BOOL acceptingInput;
@property (nonatomic, assign, readonly, getter=isManaging) BOOL managing;
@property (nonatomic, assign, readonly) MFSmallWindowMorePanelTab activeTab;
@property (nonatomic, strong, readonly) UIControl *backdropView;
@property (nonatomic, strong, readonly) UIView *panelView;
@property (nonatomic, assign, readonly) NSUInteger visibilityGeneration;

- (instancetype)initWithHostView:(UIView *)hostView;

- (void)layoutInBounds:(CGRect)bounds
             safeInsets:(UIEdgeInsets)safeInsets
              landscape:(BOOL)landscape
       preferredLeftSide:(BOOL)preferredLeftSide;
- (void)showAnimated:(BOOL)animated;
- (void)dismissAnimated:(BOOL)animated;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
