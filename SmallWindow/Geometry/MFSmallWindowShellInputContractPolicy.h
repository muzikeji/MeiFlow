#ifndef MF_SMALL_WINDOW_SHELL_INPUT_CONTRACT_POLICY_H
#define MF_SMALL_WINDOW_SHELL_INPUT_CONTRACT_POLICY_H

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class MFSmallWindowShellGeometryPlan;

typedef NS_ENUM(NSUInteger, MFSmallWindowShellPresentationMode) {
    MFSmallWindowShellPresentationModeDetached = 0,
    MFSmallWindowShellPresentationModeStaged,
    MFSmallWindowShellPresentationModeLightweight,
    MFSmallWindowShellPresentationModeMini,
    MFSmallWindowShellPresentationModeEdgeHidden,
    MFSmallWindowShellPresentationModeTransition,
    MFSmallWindowShellPresentationModeFrozenHandoff
};

typedef NS_ENUM(NSUInteger, MFSmallWindowShellInputContract) {
    MFSmallWindowShellInputContractNone = 0,
    MFSmallWindowShellInputContractLightweightClientAndShell,
    // Kept at the existing enum value for the Service/reporting ABI. The
    // executable Mini contract is the single system-global recognizer.
    MFSmallWindowShellInputContractMiniShield,
    MFSmallWindowShellInputContractEdgeCapsule,
    MFSmallWindowShellInputContractTransitionShield,
    MFSmallWindowShellInputContractPassThrough
};

typedef NS_OPTIONS(NSUInteger, MFSmallWindowShellInputFailureMask) {
    MFSmallWindowShellInputFailureNone = 0,
    MFSmallWindowShellInputFailureHostInteraction = 1UL << 0,
    MFSmallWindowShellInputFailureShellInteraction = 1UL << 1,
    MFSmallWindowShellInputFailureMiniTarget = 1UL << 2,
    MFSmallWindowShellInputFailureMiniOwner = 1UL << 3,
    MFSmallWindowShellInputFailureEdgeCapsule = 1UL << 4,
    MFSmallWindowShellInputFailureBottomDoubleTap = 1UL << 5,
    MFSmallWindowShellInputFailureOutsidePassThrough = 1UL << 6,
    MFSmallWindowShellInputFailureHostReveal = 1UL << 7,
    MFSmallWindowShellInputFailureWindowDelivery = 1UL << 8,
    MFSmallWindowShellInputFailureWindowMadeKey = 1UL << 9,
    MFSmallWindowShellInputFailureTransitionShield = 1UL << 10
};

// A copied observation snapshot. UIKit sampling belongs to the Presenter;
// this value object deliberately contains no UIKit references or callbacks.
@interface MFSmallWindowShellInputFacts : NSObject

@property (nonatomic, assign, readonly) MFSmallWindowShellInputContract contract;
@property (nonatomic, assign, readonly) BOOL hostRevealed;
@property (nonatomic, assign, readonly) BOOL hostInteractionEnabled;
@property (nonatomic, assign, readonly) BOOL shellInteractionEnabled;
@property (nonatomic, assign, readonly) BOOL miniTargetEmpty;
@property (nonatomic, assign, readonly) BOOL miniSystemOwnerArmed;
@property (nonatomic, assign, readonly) BOOL edgeCapsuleReady;
@property (nonatomic, assign, readonly) BOOL edgeCapsuleOwnsCenterHit;
@property (nonatomic, assign, readonly) BOOL bottomDoubleTapArmed;
@property (nonatomic, assign, readonly) BOOL bottomDoubleTapOutsideContent;
@property (nonatomic, assign, readonly) BOOL outsideTouchPassesThrough;
@property (nonatomic, assign, readonly) BOOL windowsNeverMadeKey;
@property (nonatomic, assign, readonly) BOOL switcherVisuallyOccluded;
@property (nonatomic, assign, readonly) BOOL windowVisualContractSatisfied;
// Lightweight only: the card is still growing out of Mini, so the hosted
// client is deliberately not interactive yet (the shell already is).
@property (nonatomic, assign, readonly) BOOL clientInputSettling;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithContract:(MFSmallWindowShellInputContract)contract
                     hostRevealed:(BOOL)hostRevealed
          hostInteractionEnabled:(BOOL)hostInteractionEnabled
         shellInteractionEnabled:(BOOL)shellInteractionEnabled
                 miniTargetEmpty:(BOOL)miniTargetEmpty
           miniSystemOwnerArmed:(BOOL)miniSystemOwnerArmed
                edgeCapsuleReady:(BOOL)edgeCapsuleReady
          edgeCapsuleOwnsCenterHit:(BOOL)edgeCapsuleOwnsCenterHit
             bottomDoubleTapArmed:(BOOL)bottomDoubleTapArmed
      bottomDoubleTapOutsideContent:(BOOL)bottomDoubleTapOutsideContent
                  outsideTouchPassesThrough:(BOOL)outsideTouchPassesThrough
                  windowsNeverMadeKey:(BOOL)windowsNeverMadeKey
                  switcherVisuallyOccluded:(BOOL)switcherVisuallyOccluded
          windowVisualContractSatisfied:(BOOL)windowVisualContractSatisfied
             clientInputSettling:(BOOL)clientInputSettling
    NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithContract:(MFSmallWindowShellInputContract)contract
                     hostRevealed:(BOOL)hostRevealed
          hostInteractionEnabled:(BOOL)hostInteractionEnabled
         shellInteractionEnabled:(BOOL)shellInteractionEnabled
                 miniTargetEmpty:(BOOL)miniTargetEmpty
           miniSystemOwnerArmed:(BOOL)miniSystemOwnerArmed
                edgeCapsuleReady:(BOOL)edgeCapsuleReady
          edgeCapsuleOwnsCenterHit:(BOOL)edgeCapsuleOwnsCenterHit
             bottomDoubleTapArmed:(BOOL)bottomDoubleTapArmed
      bottomDoubleTapOutsideContent:(BOOL)bottomDoubleTapOutsideContent
                  outsideTouchPassesThrough:(BOOL)outsideTouchPassesThrough
                  windowsNeverMadeKey:(BOOL)windowsNeverMadeKey
                  switcherVisuallyOccluded:(BOOL)switcherVisuallyOccluded
          windowVisualContractSatisfied:(BOOL)windowVisualContractSatisfied;

@end

@interface MFSmallWindowShellInputContractEvaluation : NSObject

@property (nonatomic, assign, readonly) MFSmallWindowShellInputContract contract;
@property (nonatomic, assign, readonly) BOOL satisfied;
@property (nonatomic, assign, readonly) MFSmallWindowShellInputFailureMask
    failureMask;
@property (nonatomic, copy, readonly)
    NSDictionary<NSString *, id> *diagnostics;

- (instancetype)init NS_UNAVAILABLE;

@end

@interface MFSmallWindowShellInputContractPolicy : NSObject

- (instancetype)init NS_UNAVAILABLE;
+ (MFSmallWindowShellInputContract)inputContractForPresentationMode:
    (MFSmallWindowShellPresentationMode)mode
             nativeStartupVisible:(BOOL)nativeStartupVisible
                 liveDismissalStarted:(BOOL)liveDismissalStarted;
+ (MFSmallWindowShellInputContractEvaluation *)evaluateFacts:
    (MFSmallWindowShellInputFacts * _Nullable)facts;

@end

NS_ASSUME_NONNULL_END

#endif
