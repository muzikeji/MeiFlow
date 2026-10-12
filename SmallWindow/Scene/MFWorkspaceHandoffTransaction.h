#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFWorkspaceHandoffDirection) {
    MFWorkspaceHandoffDirectionFullscreenToSmallWindow = 0,
    MFWorkspaceHandoffDirectionSmallWindowToFullscreen
};

typedef NS_ENUM(NSUInteger, MFWorkspaceHandoffPhase) {
    MFWorkspaceHandoffPhasePrepared = 0,
    MFWorkspaceHandoffPhaseRequestIssued,
    MFWorkspaceHandoffPhaseRequestMethodReturned,
    MFWorkspaceHandoffPhaseOwnerAdopted,
    MFWorkspaceHandoffPhaseShellDetached,
    MFWorkspaceHandoffPhaseCompleted,
    MFWorkspaceHandoffPhaseRolledBack
};

// One handoff generation owns all identity evidence for a single Workspace
// transfer.  A method return is diagnostic only; only repeated authoritative
// main-display ownership observations may advance to OwnerAdopted.
@interface MFWorkspaceHandoffTransaction : NSObject

@property (nonatomic, copy, readonly) NSString *handoffIdentifier;
@property (nonatomic, assign, readonly) NSUInteger generation;
@property (nonatomic, assign, readonly) MFWorkspaceHandoffDirection direction;
@property (nonatomic, assign, readonly) MFWorkspaceHandoffPhase phase;
@property (nonatomic, copy, readonly) NSString *sourceBundleIdentifier;
@property (nonatomic, copy, readonly) NSString *targetBundleIdentifier;
@property (nonatomic, copy, readonly) NSString *expectedSceneIdentifier;
@property (nonatomic, copy, readonly) NSString *expectedSceneToken;
@property (nonatomic, copy, readonly) NSString *expectedHandleToken;
@property (nonatomic, copy, readonly) NSString *expectedClientProcessToken;
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id>
    *lastOwnershipObservation;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithGeneration:(NSUInteger)generation
                         direction:(MFWorkspaceHandoffDirection)direction
             sourceBundleIdentifier:(NSString *)sourceBundleIdentifier
             targetBundleIdentifier:(NSString *)targetBundleIdentifier
             expectedSceneIdentifier:(NSString *)expectedSceneIdentifier
                       expectedScene:(id)expectedScene
                      expectedHandle:(id)expectedHandle
    NS_DESIGNATED_INITIALIZER;

- (void)markRequestIssued;
- (void)markRequestMethodReturned;
// Only the exact, live SmallWindow->Fullscreen request may disable its second
// native launch animation. No Scene/background/activation-result mutation.
- (NSDictionary<NSString *, id> *)prepareNativeFullscreenRequest:(id)request
                                                       metadata:(NSDictionary *)metadata;
- (BOOL)observeWorkspaceRoute:(NSDictionary<NSString *, id> *)route;
- (BOOL)observeFrontmostBundleIdentifier:(NSString *)bundleIdentifier;
- (BOOL)consumeCurrentOwnershipObservation;
- (void)deferOwnerAdoptionUntilSurfaceReady;
- (void)markShellDetached;
- (void)markCompleted;
- (void)markRolledBackWithReason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
