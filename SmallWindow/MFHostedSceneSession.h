#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFHostedSceneSessionPhase) {
    MFHostedSceneSessionPhasePreparing = 0,
    MFHostedSceneSessionPhaseActivating,
    MFHostedSceneSessionPhaseWaitingForSurface,
    MFHostedSceneSessionPhaseReady,
    MFHostedSceneSessionPhaseClosing,
    MFHostedSceneSessionPhaseClosed,
    MFHostedSceneSessionPhaseFailed
};

typedef void (^MFHostedSceneSessionCloseCompletion)(NSError * _Nullable error);

@protocol MFHostedSceneSession <NSObject>

@property (nonatomic, copy, readonly) NSString *sessionIdentifier;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, assign, readonly) MFHostedSceneSessionPhase phase;
@property (nonatomic, strong, readonly) UIView *hostView;

// A property-list-safe snapshot of the private Scene lifecycle contract used
// by the concrete adapter. Functional tests persist this instead of relying on
// unified logging, which is not consistently available on RootHide devices.
@optional
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *diagnosticSnapshot;

@required

// A provider returns only after the system-owned presenter is active and its
// presentation view is ready. Closing tears down that presenter symmetrically.
- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)completion;

@end

NS_ASSUME_NONNULL_END
