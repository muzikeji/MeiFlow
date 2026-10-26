#import <Foundation/Foundation.h>
#import "MFSmallWindowService.h"
#import "MFSmallWindowSessionRegistry.h"
#import "../Scene/MFHostedSceneSession.h"

@class MFSmallWindowRouter;
@class MFSmallWindowWorker;
@class MFSmallWindowSessionContext;
@class MFSmallWindowCoordinator;

// The lock-state recovery as an object the root Router owns (audit D19 / D14
// follow-up, 2026-10-26): the LockRecovery slice
// (MFSmallWindowLockRecoveryController.inc) compiles here instead of into the
// service, and the 22 Router fields it worked on are its own properties,
// without the `lockStateRecovery` prefix. The service forwards the lock-state
// notification; the RoleContracts slice calls the two selectors it needs
// through the Router's `lockRecovery`.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface MFSmallWindowLockRecoveryController : NSObject
- (instancetype)initWithService:(MFSmallWindowService *)service router:(MFSmallWindowRouter *)router;
@property (nonatomic, weak, readonly) MFSmallWindowService *service;
@property (nonatomic, strong, readonly) MFSmallWindowRouter *routingComponent;

// The witness state (was the Router's lockStateRecovery* fields).
@property (nonatomic, assign) NSUInteger diagnosticSequence;
@property (nonatomic, assign) NSUInteger debounceGeneration;
@property (nonatomic, assign) BOOL witnessArmed;
@property (nonatomic, assign) BOOL inFlight;
@property (nonatomic, assign) NSUInteger operationGeneration;
@property (nonatomic, assign) BOOL visualFreezeActive;
@property (nonatomic, assign) NSUInteger visualFreezeSequence;
@property (nonatomic, assign) NSUInteger witnessSequence;
@property (nonatomic, strong, readonly) NSMutableArray *pendingWitnesses;
@property (nonatomic, weak, nullable) MFSmallWindowSessionRecord *witnessRecord;
@property (nonatomic, weak, nullable)
    MFSmallWindowWorker *witnessWorker;
@property (nonatomic, weak, nullable) MFSmallWindowSessionContext *witnessContext;
@property (nonatomic, weak, nullable) MFSmallWindowCoordinator *witnessCoordinator;
@property (nonatomic, strong, nullable) id<MFHostedSceneSession> witnessSession;
@property (nonatomic, assign) NSUInteger witnessRecordGeneration;
@property (nonatomic, assign) NSUInteger witnessCallbackGeneration;
@property (nonatomic, copy) NSString *witnessRecordIdentifier;
@property (nonatomic, copy) NSString *witnessSessionIdentifier;
@property (nonatomic, copy) NSString *witnessSceneToken;
@property (nonatomic, copy) NSString *witnessHandleToken;
@property (nonatomic, copy) NSString *witnessProcessToken;
@property (nonatomic, copy) NSString *witnessRole;

// The slice's selectors as the slice defines them.
- (void)handleSystemLockStateDidChangeNotification:(NSNotification *)notification;
- (void)handleLockStateDiagnosticNotification;
- (void)captureLockStateDiagnosticSequence:(NSUInteger)sequence
                                sampleIndex:(NSUInteger)sampleIndex;
- (void)armLockStateRecoveryWitnessForSequence:(NSUInteger)sequence
                                         record:(MFSmallWindowSessionRecord *)record
                                         worker:(MFSmallWindowService *)worker
                                        context:(MFSmallWindowSessionContext *)context
                                    coordinator:(MFSmallWindowCoordinator *)coordinator
                                        session:(id<MFHostedSceneSession>)session
                                sessionSnapshot:(NSDictionary<NSString *, id> *)sessionSnapshot;
- (void)capturePendingLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence
                                                     record:
            (MFSmallWindowSessionRecord *)record
                                                       role:(NSString *)role;
- (BOOL)promoteNextLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence;
- (BOOL)advanceToNextLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence;
- (void)attemptLockStateRecoveryForSequence:(NSUInteger)sequence
                         debounceGeneration:(NSUInteger)debounceGeneration
                               finalAttempt:(BOOL)finalAttempt;
- (BOOL)thawLockStateRecoveryVisualForWorker:
            (MFSmallWindowService *)worker
                                         reason:(NSString *)reason;
- (void)finishLockStateRecoveryForSequence:(NSUInteger)sequence
                                rebindError:(NSError *)rebindError
                                    attempt:(NSUInteger)attempt;
- (void)clearLockStateRecoveryWitness;
@end
#pragma clang diagnostic pop
