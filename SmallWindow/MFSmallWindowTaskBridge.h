#import <Foundation/Foundation.h>

#if defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
@protocol MFHostedSceneSession;
#else
#import "MFHostedSceneSession.h"
#endif

NS_ASSUME_NONNULL_BEGIN

// Task persistence and switcher ordering are separate contracts.  A normal
// floating-window lifecycle should use SnapshotOnly; merely retaining an App
// task must never be treated as permission to reorder SpringBoard's switcher.
typedef NS_ENUM(NSUInteger, MFSmallWindowTaskPersistencePolicy) {
    MFSmallWindowTaskPersistencePolicySnapshotOnly = 0,
    MFSmallWindowTaskPersistencePolicyEnsureSwitcherTaskExists,
    MFSmallWindowTaskPersistencePolicyExplicitSwitcherOrder
};

NS_INLINE BOOL MFSmallWindowTaskPolicyAllowsTaskExistenceMutation(
    MFSmallWindowTaskPersistencePolicy policy
) {
    return policy ==
            MFSmallWindowTaskPersistencePolicyEnsureSwitcherTaskExists ||
        policy ==
            MFSmallWindowTaskPersistencePolicyExplicitSwitcherOrder;
}

NS_INLINE BOOL MFSmallWindowTaskPolicyAllowsSwitcherOrderMutation(
    MFSmallWindowTaskPersistencePolicy policy
) {
    return policy ==
        MFSmallWindowTaskPersistencePolicyExplicitSwitcherOrder;
}

typedef void (^MFSmallWindowFrontDisplayDidChangeObserver)(
    id _Nullable frontDisplay
);
typedef void (^MFSmallWindowSceneDidDestroyObserver)(
    id sceneHandle,
    id _Nullable scene
);

// Bridges a floating Scene into SpringBoard's task lifecycle. Presentation is
// deliberately kept separate: this object never creates an App Scene or a
// _UIScenePresenter.
@interface MFSmallWindowTaskBridge : NSObject

@property (nonatomic, copy, nullable)
    MFSmallWindowFrontDisplayDidChangeObserver frontDisplayDidChangeObserver;
@property (nonatomic, copy, nullable)
    MFSmallWindowSceneDidDestroyObserver sceneDidDestroyObserver;

+ (instancetype)sharedBridge;
- (void)installLifecycleHooks;
- (void)ensureSwitcherDescriptionHookForTrigger:(NSString *)trigger;
- (void)beginProtectingSession:(id<MFHostedSceneSession>)session;
- (void)stopProtectingSession:(id<MFHostedSceneSession>)session;
// A bounded owner-handoff experiment may protect an already verified exact
// Scene before a full MFHostedSceneSession exists. The returned opaque token
// owns only that registration; ending it never removes another temporary lease
// or a production session's protection for the same Scene.
- (nullable NSString *)beginProtectingSceneObject:(id)scene
                                  sceneIdentifier:(NSString *)sceneIdentifier
                                           reason:(NSString *)reason;
- (BOOL)stopProtectingSceneLeaseToken:(NSString *)token
                                reason:(NSString *)reason;
// Refreshes only the system task snapshot for sessions already protected by
// this bridge. It never creates a Scene, admits a task, or changes switcher
// ordering. Calls are main-thread serialized and close duplicate triggers are
// coalesced.
- (NSDictionary<NSString *, id> *)refreshProtectedSessionSnapshotsForTrigger:
    (NSString *)trigger;
// Legacy compatibility: this preserves the original behavior, including an
// explicit switcher-order mutation. New callers must select a policy below.
- (NSDictionary<NSString *, id> *)persistSwitcherTaskForSession:
        (id<MFHostedSceneSession>)session
                                                 reason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)persistSwitcherTaskForSession:
        (id<MFHostedSceneSession>)session
                                                 reason:(NSString *)reason
                                                 policy:
        (MFSmallWindowTaskPersistencePolicy)policy;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
