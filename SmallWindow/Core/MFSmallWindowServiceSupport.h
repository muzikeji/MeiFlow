#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "MFSmallWindowShellPresenter.h"
#import "MFHostedSceneSession.h"
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowState.h"
#import "MFSmallWindowSurfaceLease.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *MFSmallWindowObjectToken(id _Nullable object);
FOUNDATION_EXPORT BOOL MFSmallWindowLockRecoveryReadinessIsAuthoritativelyLost(
    NSDictionary<NSString *, id> *readiness
);
FOUNDATION_EXPORT BOOL
MFSmallWindowLockRecoveryReadinessRequiresImmediateRebind(
    NSDictionary<NSString *, id> *readiness
);
FOUNDATION_EXPORT BOOL MFSmallWindowIsMainSwitcherWindow(
    UIWindow * _Nullable window
);
FOUNDATION_EXPORT NSString *MFSmallWindowSessionProcessToken(
    id<MFHostedSceneSession> _Nullable session
);
FOUNDATION_EXPORT NSString *MFSmallWindowStateName(MFSmallWindowState state);
FOUNDATION_EXPORT NSString *MFSmallWindowPresentationName(
    MFSmallWindowSessionPresentation presentation
);
FOUNDATION_EXPORT MFSmallWindowSessionPresentation
MFSmallWindowPresentationForCoordinatorState(MFSmallWindowState state);
FOUNDATION_EXPORT NSString *MFSmallWindowShellPresentationModeName(
    MFSmallWindowShellPresentationMode mode
);
FOUNDATION_EXPORT NSString *MFSmallWindowShellInputContractName(
    MFSmallWindowShellInputContract contract
);
FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFCompactReportEventTail(NSArray<NSDictionary<NSString *, id> *> *events);
FOUNDATION_EXPORT NSString *MFSmallWindowSurfaceOwnerName(
    MFSmallWindowSurfaceOwner owner
);
FOUNDATION_EXPORT NSString *MFSmallWindowUnderlayPolicyName(
    MFSmallWindowUnderlayPolicy policy
);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFSmallWindowSurfaceLeaseSnapshot(
    const MFSmallWindowSurfaceLease * _Nullable lease,
    NSString * _Nullable bundleIdentifier
);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *MFCompactShellDiagnostics(
    NSDictionary<NSString *, id> *snapshot
);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFCompactSurfaceBindingDiagnostics(NSDictionary<NSString *, id> *snapshot);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *MFSmallWindowErrorDiagnostics(
    NSError * _Nullable error
);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFSmallWindowSessionDiagnostics(
    id<MFHostedSceneSession> _Nullable session
);

NS_ASSUME_NONNULL_END
