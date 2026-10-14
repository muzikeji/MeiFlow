#import "MFSmallWindowShellInputContractPolicy.h"

@interface MFSmallWindowShellInputFacts ()
@property (nonatomic, assign, readwrite) MFSmallWindowShellInputContract contract;
@property (nonatomic, assign, readwrite) BOOL hostRevealed;
@property (nonatomic, assign, readwrite) BOOL hostInteractionEnabled;
@property (nonatomic, assign, readwrite) BOOL shellInteractionEnabled;
@property (nonatomic, assign, readwrite) BOOL miniTargetEmpty;
@property (nonatomic, assign, readwrite) BOOL miniSystemOwnerArmed;
@property (nonatomic, assign, readwrite) BOOL edgeCapsuleReady;
@property (nonatomic, assign, readwrite) BOOL edgeCapsuleOwnsCenterHit;
@property (nonatomic, assign, readwrite) BOOL bottomDoubleTapArmed;
@property (nonatomic, assign, readwrite) BOOL bottomDoubleTapOutsideContent;
@property (nonatomic, assign, readwrite) BOOL outsideTouchPassesThrough;
@property (nonatomic, assign, readwrite) BOOL windowsNeverMadeKey;
@property (nonatomic, assign, readwrite) BOOL switcherVisuallyOccluded;
@property (nonatomic, assign, readwrite) BOOL windowVisualContractSatisfied;
@property (nonatomic, assign, readwrite) BOOL clientInputSettling;
@end

@implementation MFSmallWindowShellInputFacts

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
          windowVisualContractSatisfied:(BOOL)windowVisualContractSatisfied {
    return [self initWithContract:contract hostRevealed:hostRevealed
           hostInteractionEnabled:hostInteractionEnabled shellInteractionEnabled:shellInteractionEnabled
                  miniTargetEmpty:miniTargetEmpty miniSystemOwnerArmed:miniSystemOwnerArmed
                 edgeCapsuleReady:edgeCapsuleReady edgeCapsuleOwnsCenterHit:edgeCapsuleOwnsCenterHit
             bottomDoubleTapArmed:bottomDoubleTapArmed bottomDoubleTapOutsideContent:bottomDoubleTapOutsideContent
        outsideTouchPassesThrough:outsideTouchPassesThrough windowsNeverMadeKey:windowsNeverMadeKey
         switcherVisuallyOccluded:switcherVisuallyOccluded windowVisualContractSatisfied:windowVisualContractSatisfied
              clientInputSettling:NO];
}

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
             clientInputSettling:(BOOL)clientInputSettling {
    self = [super init];
    if (self != nil) {
        _clientInputSettling = clientInputSettling;
        _contract = contract;
        _hostRevealed = hostRevealed;
        _hostInteractionEnabled = hostInteractionEnabled;
        _shellInteractionEnabled = shellInteractionEnabled;
        _miniTargetEmpty = miniTargetEmpty;
        _miniSystemOwnerArmed = miniSystemOwnerArmed;
        _edgeCapsuleReady = edgeCapsuleReady;
        _edgeCapsuleOwnsCenterHit = edgeCapsuleOwnsCenterHit;
        _bottomDoubleTapArmed = bottomDoubleTapArmed;
        _bottomDoubleTapOutsideContent = bottomDoubleTapOutsideContent;
        _outsideTouchPassesThrough = outsideTouchPassesThrough;
        _windowsNeverMadeKey = windowsNeverMadeKey;
        _switcherVisuallyOccluded = switcherVisuallyOccluded;
        _windowVisualContractSatisfied = windowVisualContractSatisfied;
    }
    return self;
}

@end

@interface MFSmallWindowShellInputContractEvaluation ()
@property (nonatomic, assign, readwrite) MFSmallWindowShellInputContract contract;
@property (nonatomic, assign, readwrite) BOOL satisfied;
@property (nonatomic, assign, readwrite) MFSmallWindowShellInputFailureMask
    failureMask;
@property (nonatomic, copy, readwrite)
    NSDictionary<NSString *, id> *diagnostics;
- (instancetype)initWithContract:(MFSmallWindowShellInputContract)contract
                        satisfied:(BOOL)satisfied
                      failureMask:(MFSmallWindowShellInputFailureMask)failureMask
                       diagnostics:(NSDictionary<NSString *, id> *)diagnostics;
@end

@implementation MFSmallWindowShellInputContractEvaluation

- (instancetype)initWithContract:(MFSmallWindowShellInputContract)contract
                        satisfied:(BOOL)satisfied
                      failureMask:(MFSmallWindowShellInputFailureMask)failureMask
                       diagnostics:(NSDictionary<NSString *, id> *)diagnostics {
    self = [super init];
    if (self != nil) {
        _contract = contract;
        _satisfied = satisfied;
        _failureMask = failureMask;
        _diagnostics = [diagnostics copy];
    }
    return self;
}

@end

static void MFRequire(BOOL condition,
                      MFSmallWindowShellInputFailureMask failure,
                      MFSmallWindowShellInputFailureMask *mask) {
    if (!condition && mask != NULL) {
        *mask |= failure;
    }
}

static NSString *MFContractName(MFSmallWindowShellInputContract contract) {
    switch (contract) {
        case MFSmallWindowShellInputContractLightweightClientAndShell:
            return @"lightweight-client-and-shell";
        case MFSmallWindowShellInputContractMiniShield:
            return @"mini-system-global-owner";
        case MFSmallWindowShellInputContractEdgeCapsule:
            return @"edge-capsule";
        case MFSmallWindowShellInputContractTransitionShield:
            return @"transition-shield";
        case MFSmallWindowShellInputContractPassThrough:
            return @"pass-through";
        case MFSmallWindowShellInputContractNone:
            return @"none";
    }
    return @"none";
}

@implementation MFSmallWindowShellInputContractPolicy

+ (MFSmallWindowShellInputContract)inputContractForPresentationMode:
    (MFSmallWindowShellPresentationMode)mode
             nativeStartupVisible:(BOOL)nativeStartupVisible
                 liveDismissalStarted:(BOOL)liveDismissalStarted {
    if (nativeStartupVisible || liveDismissalStarted) {
        return MFSmallWindowShellInputContractNone;
    }
    switch (mode) {
        case MFSmallWindowShellPresentationModeLightweight:
            return MFSmallWindowShellInputContractLightweightClientAndShell;
        case MFSmallWindowShellPresentationModeMini:
            return MFSmallWindowShellInputContractMiniShield;
        case MFSmallWindowShellPresentationModeEdgeHidden:
            return MFSmallWindowShellInputContractEdgeCapsule;
        case MFSmallWindowShellPresentationModeTransition:
            return MFSmallWindowShellInputContractTransitionShield;
        case MFSmallWindowShellPresentationModeFrozenHandoff:
            return MFSmallWindowShellInputContractPassThrough;
        case MFSmallWindowShellPresentationModeDetached:
        case MFSmallWindowShellPresentationModeStaged:
            return MFSmallWindowShellInputContractNone;
    }
    return MFSmallWindowShellInputContractNone;
}

+ (MFSmallWindowShellInputContractEvaluation *)evaluateFacts:
    (MFSmallWindowShellInputFacts *)facts {
    if (facts == nil) {
        MFSmallWindowShellInputFailureMask failures =
            MFSmallWindowShellInputFailureHostInteraction |
            MFSmallWindowShellInputFailureMiniTarget |
            MFSmallWindowShellInputFailureWindowDelivery;
        NSDictionary<NSString *, id> *diagnostics = @{
            @"contract": @"none",
            @"contractValue":
                @(MFSmallWindowShellInputContractNone),
            @"failureMask": @(failures),
            @"satisfied": @NO
        };
        return [[MFSmallWindowShellInputContractEvaluation alloc]
            initWithContract:MFSmallWindowShellInputContractNone
            satisfied:NO
            failureMask:failures
            diagnostics:diagnostics];
    }
    MFSmallWindowShellInputFailureMask failures =
        MFSmallWindowShellInputFailureNone;
    switch (facts.contract) {
        case MFSmallWindowShellInputContractNone:
            MFRequire(!facts.hostInteractionEnabled,
                      MFSmallWindowShellInputFailureHostInteraction, &failures);
            MFRequire(facts.miniTargetEmpty,
                      MFSmallWindowShellInputFailureMiniTarget, &failures);
            break;
        case MFSmallWindowShellInputContractLightweightClientAndShell:
            MFRequire(facts.hostRevealed,
                      MFSmallWindowShellInputFailureHostReveal, &failures);
            // The client is interactive exactly when the card is not still
            // growing out of Mini.
            MFRequire(facts.hostInteractionEnabled == !facts.clientInputSettling,
                      MFSmallWindowShellInputFailureHostInteraction, &failures);
            MFRequire(facts.shellInteractionEnabled,
                      MFSmallWindowShellInputFailureShellInteraction, &failures);
            MFRequire(facts.miniTargetEmpty,
                      MFSmallWindowShellInputFailureMiniTarget, &failures);
            MFRequire(facts.bottomDoubleTapArmed &&
                          facts.bottomDoubleTapOutsideContent,
                      MFSmallWindowShellInputFailureBottomDoubleTap, &failures);
            break;
        case MFSmallWindowShellInputContractMiniShield:
            MFRequire(facts.hostRevealed,
                      MFSmallWindowShellInputFailureHostReveal, &failures);
            MFRequire(!facts.hostInteractionEnabled,
                      MFSmallWindowShellInputFailureHostInteraction, &failures);
            MFRequire(!facts.shellInteractionEnabled,
                      MFSmallWindowShellInputFailureShellInteraction, &failures);
            MFRequire(facts.miniSystemOwnerArmed,
                      MFSmallWindowShellInputFailureMiniOwner, &failures);
            break;
        case MFSmallWindowShellInputContractEdgeCapsule:
            MFRequire(facts.hostRevealed,
                      MFSmallWindowShellInputFailureHostReveal, &failures);
            MFRequire(!facts.hostInteractionEnabled,
                      MFSmallWindowShellInputFailureHostInteraction, &failures);
            MFRequire(!facts.shellInteractionEnabled,
                      MFSmallWindowShellInputFailureShellInteraction, &failures);
            MFRequire(facts.miniTargetEmpty,
                      MFSmallWindowShellInputFailureMiniTarget, &failures);
            MFRequire(facts.edgeCapsuleReady &&
                          (facts.edgeCapsuleOwnsCenterHit ||
                           facts.switcherVisuallyOccluded),
                      MFSmallWindowShellInputFailureEdgeCapsule, &failures);
            break;
        case MFSmallWindowShellInputContractTransitionShield:
            failures |= MFSmallWindowShellInputFailureTransitionShield;
            break;
        case MFSmallWindowShellInputContractPassThrough:
            MFRequire(!facts.hostInteractionEnabled,
                      MFSmallWindowShellInputFailureHostInteraction, &failures);
            MFRequire(!facts.shellInteractionEnabled,
                      MFSmallWindowShellInputFailureShellInteraction, &failures);
            MFRequire(facts.miniTargetEmpty,
                      MFSmallWindowShellInputFailureMiniTarget, &failures);
            MFRequire(facts.outsideTouchPassesThrough,
                      MFSmallWindowShellInputFailureOutsidePassThrough, &failures);
            break;
    }
    MFRequire(facts.windowsNeverMadeKey,
              MFSmallWindowShellInputFailureWindowMadeKey, &failures);
    MFRequire(facts.windowVisualContractSatisfied,
              MFSmallWindowShellInputFailureWindowDelivery, &failures);
    BOOL satisfied = failures == MFSmallWindowShellInputFailureNone;
    NSDictionary<NSString *, id> *diagnostics = @{
        @"contract": MFContractName(facts.contract),
        @"contractValue": @(facts.contract),
        @"hostRevealed": @(facts.hostRevealed),
        @"hostInteractionEnabled": @(facts.hostInteractionEnabled),
        @"shellInteractionEnabled": @(facts.shellInteractionEnabled),
        @"miniTargetEmpty": @(facts.miniTargetEmpty),
        @"miniSystemOwnerArmed": @(facts.miniSystemOwnerArmed),
        @"edgeCapsuleReady": @(facts.edgeCapsuleReady),
        @"edgeCapsuleOwnsCenterHit": @(facts.edgeCapsuleOwnsCenterHit),
        @"bottomDoubleTapArmed": @(facts.bottomDoubleTapArmed),
        @"bottomDoubleTapOutsideContent":
            @(facts.bottomDoubleTapOutsideContent),
        @"outsideTouchPassesThrough": @(facts.outsideTouchPassesThrough),
        @"windowsNeverMadeKey": @(facts.windowsNeverMadeKey),
        @"switcherOccluded": @(facts.switcherVisuallyOccluded),
        @"windowVisualContractSatisfied":
            @(facts.windowVisualContractSatisfied),
        @"clientInputSettling": @(facts.clientInputSettling),
        @"failureMask": @(failures),
        @"satisfied": @(satisfied)
    };
    return [[MFSmallWindowShellInputContractEvaluation alloc]
        initWithContract:facts.contract
        satisfied:satisfied
        failureMask:failures
        diagnostics:diagnostics];
}

@end
