#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSUInteger const MFQuickSessionDockVisibleSlotCount;
FOUNDATION_EXPORT CGFloat const MFQuickSessionDockAvatarDiameterRatio;
FOUNDATION_EXPORT CGFloat const MFQuickSessionDockSelectedRingWidth;
FOUNDATION_EXPORT NSTimeInterval const
    MFQuickSessionDockPinMinimumPressDuration;

FOUNDATION_EXPORT CGFloat MFQuickSessionDockSlotPitch(CGFloat dockWidth);
FOUNDATION_EXPORT CGFloat MFQuickSessionDockAvatarDiameter(CGFloat dockWidth);
FOUNDATION_EXPORT CGFloat MFQuickSessionDockBelowShellExtent(
    CGFloat dockWidth
);
FOUNDATION_EXPORT CGFloat MFQuickSessionDockLeadingInset(
    CGFloat dockWidth,
    NSUInteger renderableItemCount
);
FOUNDATION_EXPORT CGFloat MFQuickSessionDockSnappedContentOffsetX(
    CGFloat proposedOffsetX,
    CGFloat dockWidth,
    NSUInteger renderableItemCount
);

typedef NS_ENUM(NSUInteger, MFQuickSessionDockLayoutAxis) {
    MFQuickSessionDockLayoutAxisHorizontal = 0,
    MFQuickSessionDockLayoutAxisVertical
};

// UI-only immutable value. The handle is opaque to the Dock and must never be
// rendered or exposed through accessibility. A nil avatar is retained in the
// input snapshot but is deliberately omitted from the rendered projection.
@interface MFQuickSessionDockItem : NSObject <NSCopying>

@property (nonatomic, copy, readonly) NSString *opaqueSessionHandle;
@property (nonatomic, strong, readonly, nullable) UIImage *avatarImage;
@property (nonatomic, assign, readonly, getter=isSelected) BOOL selected;
@property (nonatomic, assign, readonly, getter=isPinned) BOOL pinned;
@property (nonatomic, assign, readonly) BOOL hasUnread;
@property (nonatomic, assign, readonly) BOOL activationAvailable;
@property (nonatomic, assign, readonly) BOOL preferenceActionsAvailable;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithOpaqueSessionHandle:
    (NSString *)opaqueSessionHandle
                                         avatarImage:
    (nullable UIImage *)avatarImage
                                            selected:
    (BOOL)selected
                                              pinned:
    (BOOL)pinned
                                           hasUnread:
    (BOOL)hasUnread;

- (nullable instancetype)initWithOpaqueSessionHandle:
    (NSString *)opaqueSessionHandle
                                         avatarImage:
    (nullable UIImage *)avatarImage
                                            selected:
    (BOOL)selected
                                              pinned:
    (BOOL)pinned
                                           hasUnread:
    (BOOL)hasUnread
                                 activationAvailable:
    (BOOL)activationAvailable
                          preferenceActionsAvailable:
    (BOOL)preferenceActionsAvailable NS_DESIGNATED_INITIALIZER;

@end

@interface MFQuickSessionDockSnapshot : NSObject <NSCopying>

@property (nonatomic, assign, readonly) uint64_t revision;
@property (nonatomic, copy, readonly) NSArray<MFQuickSessionDockItem *> *items;
@property (nonatomic, copy, readonly, nullable) NSString
    *pendingOpaqueSessionHandle;
// False while the WeChat client is rebinding native anchors for a new
// process generation. Existing avatar layers remain visible, but taps and
// pin gestures are rejected until a fresh authoritative snapshot arrives.
@property (nonatomic, assign, readonly) BOOL interactionEnabled;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithRevision:(uint64_t)revision
                            items:(NSArray<MFQuickSessionDockItem *> *)items
       pendingOpaqueSessionHandle:
            (nullable NSString *)pendingOpaqueSessionHandle
                 interactionEnabled:(BOOL)interactionEnabled
    NS_DESIGNATED_INITIALIZER;

// Compatibility initializer for callers that do not need the generation
// rebind gate. It defaults to interactive.
- (instancetype)initWithRevision:(uint64_t)revision
                            items:(NSArray<MFQuickSessionDockItem *> *)items
       pendingOpaqueSessionHandle:
            (nullable NSString *)pendingOpaqueSessionHandle;

@end

// YES means admitted; native navigation completion arrives in a later snapshot.
typedef BOOL (^MFQuickSessionDockSelectionRequestHandler)(
    NSString *opaqueSessionHandle
);
typedef BOOL (^MFQuickSessionDockPinRequestHandler)(
    NSString *opaqueSessionHandle
);
typedef void (^MFQuickSessionDockBlacklistRequestHandler)(
    NSString *opaqueSessionHandle
);

// Pure avatar accessory. Ranking, transport, platform activation and avatar
// acquisition remain Coordinator/Adapter responsibilities.
@interface MFQuickSessionDockView : UIView

@property (nonatomic, copy, nullable) MFQuickSessionDockSelectionRequestHandler
    selectionRequestHandler;
@property (nonatomic, copy, nullable) MFQuickSessionDockPinRequestHandler
    pinRequestHandler;
@property (nonatomic, copy, nullable) MFQuickSessionDockBlacklistRequestHandler
    blacklistRequestHandler;
@property (nonatomic, assign, readonly) NSUInteger renderableItemCount;
@property (nonatomic, assign, readonly) BOOL hasRenderableItems;
@property (nonatomic, assign, readonly) BOOL selectionRequestPending;
@property (nonatomic, assign) MFQuickSessionDockLayoutAxis layoutAxis;
// Supplied from the same portrait Dock geometry and saved user scale.
@property (nonatomic, assign) CGFloat verticalAvatarDiameter;

- (void)applySnapshot:(nullable MFQuickSessionDockSnapshot *)snapshot
             animated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
