#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class MFQuickSessionDockSnapshot;

// Cross-feature UI seam owned by QuickReply. SmallWindow may host the Dock,
// but the QuickReply coordinator must not depend on a concrete shell class.
@protocol MFQuickSessionDockHosting <NSObject>

@property (nonatomic, copy, nullable) void
    (^quickSessionSelectionRequestHandler)(NSString *opaqueSessionHandle);
@property (nonatomic, copy, nullable) BOOL
    (^quickSessionPinRequestHandler)(NSString *opaqueSessionHandle);
@property (nonatomic, copy, nullable) void
    (^quickSessionBlacklistRequestHandler)(NSString *opaqueSessionHandle);

- (void)applyQuickSessionDockSnapshot:
            (nullable MFQuickSessionDockSnapshot *)snapshot
                               animated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
