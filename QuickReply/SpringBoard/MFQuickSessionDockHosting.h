#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class MFQuickSessionDockSnapshot;

// Cross-feature UI seam owned by QuickReply. SmallWindow may host the Dock,
// but the QuickReply coordinator must not depend on a concrete shell class.
@protocol MFQuickSessionDockHosting <NSObject>

// Admission only; a rejected request must release the View's optimistic pending state.
@property (nonatomic, copy, nullable) BOOL
    (^quickSessionSelectionRequestHandler)(NSString *opaqueSessionHandle);
@property (nonatomic, copy, nullable) BOOL
    (^quickSessionPinRequestHandler)(NSString *opaqueSessionHandle);
@property (nonatomic, copy, nullable) void
    (^quickSessionBlacklistRequestHandler)(NSString *opaqueSessionHandle);

- (void)applyQuickSessionDockSnapshot:
            (nullable MFQuickSessionDockSnapshot *)snapshot
                               animated:(BOOL)animated;

@optional
// Current visibility/role authority, independent of an item's pending state.
- (BOOL)isQuickSessionDockInteractionAvailable;
// Called after a valid user selection, before enqueueing its native command.
- (void)prepareForUserConversationSelection;

@end

NS_ASSUME_NONNULL_END
