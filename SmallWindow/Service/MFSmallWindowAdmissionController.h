#import <Foundation/Foundation.h>
#import "MFSmallWindowService.h"
#import "MFSmallWindowRequest.h"
#import "MFSmallWindowSessionRegistry.h"

@class MFSmallWindowRouter;
@class MFSmallWindowRequestOutcome;
@class MFSmallWindowSessionRecord;
@class MFSmallWindowSessionContext;
@class MFFullscreenShrinkGestureRecognizer;

// The small window's admission and routing (audit D14, 2026-10-22): one
// object the root Router owns. Its body is the Router slice
// (MFSmallWindowService+Router.inc), compiled here instead of into the
// service; the service forwards its public entry points and the selectors
// other slices call. `routingComponent` is the root Router; the controller
// is always the root, so the slice's root checks resolve to itself.
// The admission state keeps the Router's `nullable` marks; the slice's own
// selectors carry none (they pass nil to their convenience overloads), and a
// header may not mix the two, so the completeness check stays off here.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface MFSmallWindowAdmissionController : NSObject
- (instancetype)initWithService:(MFSmallWindowService *)service router:(MFSmallWindowRouter *)router;
@property (nonatomic, weak, readonly) MFSmallWindowService *service;
@property (nonatomic, strong, readonly) MFSmallWindowRouter *routingComponent;

// The admission state (audit D14, second step, 2026-10-26): what the Router
// held for the Router slice. Other slices reach it as
// `self.admissionController.<name>`.
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *pendingRoleRequest;
@property (nonatomic, assign) BOOL pendingFloatingIntentDrainScheduled;
@property (nonatomic, strong, readonly)
    NSMutableArray<NSDictionary<NSString *, id> *> *pendingOpenRequests;
@property (nonatomic, strong, readonly)
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *pendingCloseRequests;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *pendingLauncherIntent;
@property (nonatomic, assign) NSUInteger pendingLauncherIntentGeneration;
@property (nonatomic, assign) BOOL pendingLauncherIntentDrainScheduled;
@property (nonatomic, copy, nullable)
    NSString *pendingInteractiveReplacementBundleIdentifier;
@property (nonatomic, copy, nullable) NSString *pendingInitialMiniBundleIdentifier;
@property (nonatomic, assign) NSInteger pendingInitialMiniAnchorSide;
@property (nonatomic, copy, nullable) NSString *pendingOpeningDemotedBundleIdentifier;
@property (nonatomic, assign) BOOL transitionInFlight;
@property (nonatomic, assign) NSUInteger transitionGeneration;
@property (nonatomic, copy, nullable) NSString *transitionBundleIdentifier;
@property (nonatomic, assign) BOOL transitionRequiresGeneration;
@property (nonatomic, strong, nullable) MFSmallWindowRequestOutcome *activeNotificationOutcome;
@property (nonatomic, copy, nullable) NSString *transitionNotificationRequestIdentifier;

// The Router command interface, second step (2026-10-27): the root state the
// Router still held for this slice's families -- the keep-alive close flags
// (close requests), the launcher interaction queue (launcher intents), the
// fullscreen transition target (transition*) and the notification outcome
// handler (notification activation). Other slices reach it as
// `self.admissionController.<name>` too.
@property (nonatomic, assign) BOOL keepAliveCloseInFlight;
@property (nonatomic, assign) BOOL keepAliveCloseSupersededByLauncher;
// Launcher interaction events are emitted by the global launcher and are
// consumed by the next admitted bundle: root queue state, never a per-bundle
// Worker queue.
@property (nonatomic, strong, readonly)
    NSMutableArray<NSDictionary<NSString *, id> *> *pendingLauncherInteractionEvents;
@property (nonatomic, copy, nullable) NSString *fullscreenTargetBundleIdentifier;
@property (nonatomic, copy, nullable) void (^notificationOutcomeHandler)(NSDictionary<NSString *, id> *snapshot);

// The slice's selectors as the slice defines them, with no nullability marks:
// the slice passes nil to its own convenience overloads, as it did in the service.
- (void)openBundleIdentifier:(NSString *)bundleIdentifier
                  fromSource:(MFSmallWindowRequestSource)source;
- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier;
- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                             conversationIdentifier:
        (NSString *)conversationIdentifier;
- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                             conversationIdentifier:
        (NSString *)conversationIdentifier
                                               goal:(MFSmallWindowRequestGoal)goal
                                     outcomeHandler:
        (void (^)(NSDictionary<NSString *, id> *snapshot))outcomeHandler;
- (BOOL)openBarrageBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                    conversationIdentifier:
        (NSString *)conversationIdentifier
                                      goal:(MFSmallWindowRequestGoal)goal
                            outcomeHandler:
        (void (^)(NSDictionary<NSString *, id> *snapshot))outcomeHandler;
- (BOOL)admitApplicationBundleIdentifier:(NSString *)bundleIdentifier
                  conversationIdentifier:(NSString *)conversationIdentifier
                                    goal:(MFSmallWindowRequestGoal)goal
                                  source:(MFSmallWindowRequestSource)source
                          outcomeHandler:(void (^)(NSDictionary *snapshot))outcomeHandler;
- (void)supersedePendingOpenContinuationsWithReason:(NSString *)reason;
- (NSString *)launcherIntentDeferralReason;
- (void)capturePendingLauncherIntentForBundleIdentifier:
            (NSString *)bundleIdentifier
                                              fromSource:
            (MFSmallWindowRequestSource)source
                                          miniAnchorSide:
            (MFSmallWindowMiniAnchorSide)side
                                         anchorSideValid:
            (BOOL)anchorSideValid
                                                  reason:
            (NSString *)reason;
- (void)drainPendingLauncherIntentForReason:(NSString *)reason;
- (void)schedulePendingLauncherIntentDrainForReason:(NSString *)reason;
- (void)routeLauncherSelectionBundleIdentifier:(NSString *)bundleIdentifier
                                      fromSource:(MFSmallWindowRequestSource)source
                                  miniAnchorSide:(MFSmallWindowMiniAnchorSide)side
                                 anchorSideValid:(BOOL)anchorSideValid
                                         attempt:(NSUInteger)attempt;
- (void)shrinkFullscreenBundleIdentifier:(NSString *)bundleIdentifier
                         toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side;
- (NSDictionary<NSString *, id> *)fullscreenShrinkPendingRequestForBundleIdentifier:
        (NSString *)bundleIdentifier anchorSide:(MFSmallWindowMiniAnchorSide)side;
- (void)routeFullscreenShrinkBundleIdentifier:(NSString *)bundleIdentifier
                                   anchorSide:(MFSmallWindowMiniAnchorSide)side;
- (BOOL)demoteRecordToMini:(MFSmallWindowSessionRecord *)record
                      error:(NSError **)error;
- (BOOL)exchangeInteractiveRecord:(MFSmallWindowSessionRecord *)interactiveRecord
                withMountedRecord:(MFSmallWindowSessionRecord *)mountedRecord
 preserveInteractivePendingAnchor:(BOOL)preserveInteractivePendingAnchor
                         error:(NSError **)error;
- (void)stageNotificationConversationIdentifier:
        (NSString *)conversationIdentifier
                                         forWorker:
        (MFSmallWindowService *)worker;
- (void)attemptNotificationConversationActivationForWorker:
        (MFSmallWindowService *)worker
                                               opaqueHandle:
        (NSString *)opaqueHandle
                                                  generation:
        (NSUInteger)generation
                                                     attempt:
        (NSUInteger)attempt;
- (void)scheduleNotificationConversationRetryForWorker:(MFSmallWindowService *)worker
                                           opaqueHandle:(NSString *)opaqueHandle
                                             generation:(NSUInteger)generation
                                                attempt:(NSUInteger)attempt;
- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source;
- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier;
- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier
     notificationRequestIdentifier:(NSString *)requestIdentifier;
- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier
     notificationRequestIdentifier:(NSString *)requestIdentifier
        operationRequestIdentifier:(NSString *)operationIdentifier;
- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                           reason:(NSString *)reason;
- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                expectedGeneration:(NSUInteger)expectedGeneration
                                            reason:(NSString *)reason;
- (void)rollbackPendingOpeningDemotionWithReason:(NSString *)reason;
- (void)drainPendingRouterRequest;
- (BOOL)enqueueLatestPendingOpenRequest:
        (NSDictionary<NSString *, id> *)request;
- (void)enqueueCloseForRecord:(MFSmallWindowSessionRecord *)record reason:(NSString *)reason;
- (BOOL)beginNextPendingRouterClose;
- (void)requestCloseWorker:(MFSmallWindowService *)worker
                     reason:(NSString *)reason;
@end

#pragma clang diagnostic pop
