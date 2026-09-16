#import "MFSmallWindowServiceSupport.h"

NSString *MFSmallWindowObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

BOOL MFSmallWindowLockRecoveryReadinessIsAuthoritativelyLost(
    NSDictionary<NSString *, id> *readiness
) {
    if (![readiness isKindOfClass:NSDictionary.class]) {
        return NO;
    }
    for (NSString *key in @[
            @"ready", @"presenterReady", @"foregroundReadable",
            @"foreground", @"backgroundedReadable", @"backgrounded",
            @"processRunningReadable", @"processRunning",
            @"processForegroundReadable", @"processForeground",
            @"contentStateReadable", @"contentState",
            @"processVisibilityReadable", @"processVisibility",
            @"layerCount"
        ]) {
        if (![readiness[key] isKindOfClass:NSNumber.class]) {
            return NO;
        }
    }
    return ![readiness[@"ready"] boolValue] &&
        ![readiness[@"presenterReady"] boolValue] &&
        [readiness[@"foregroundReadable"] boolValue] &&
        ![readiness[@"foreground"] boolValue] &&
        [readiness[@"backgroundedReadable"] boolValue] &&
        [readiness[@"backgrounded"] boolValue] &&
        [readiness[@"processRunningReadable"] boolValue] &&
        [readiness[@"processRunning"] boolValue] &&
        [readiness[@"processForegroundReadable"] boolValue] &&
        ![readiness[@"processForeground"] boolValue] &&
        [readiness[@"contentStateReadable"] boolValue] &&
        [readiness[@"contentState"] integerValue] == 0 &&
        [readiness[@"processVisibilityReadable"] boolValue] &&
        [readiness[@"processVisibility"] integerValue] != 2 &&
        [readiness[@"layerCount"] unsignedIntegerValue] == 0;
}

BOOL MFSmallWindowLockRecoveryReadinessRequiresImmediateRebind(
    NSDictionary<NSString *, id> *readiness
) {
    if (![readiness isKindOfClass:NSDictionary.class]) {
        return NO;
    }
    for (NSString *key in @[
            @"foregroundReadable", @"foreground",
            @"backgroundedReadable", @"backgrounded",
            @"processRunningReadable", @"processRunning",
            @"processForegroundReadable", @"processForeground",
            @"contentStateReadable", @"contentState",
            @"processVisibilityReadable", @"processVisibility"
        ]) {
        if (![readiness[key] isKindOfClass:NSNumber.class]) {
            return NO;
        }
    }
    return [readiness[@"foregroundReadable"] boolValue] &&
        ![readiness[@"foreground"] boolValue] &&
        [readiness[@"backgroundedReadable"] boolValue] &&
        [readiness[@"backgrounded"] boolValue] &&
        [readiness[@"processRunningReadable"] boolValue] &&
        [readiness[@"processRunning"] boolValue] &&
        [readiness[@"processForegroundReadable"] boolValue] &&
        ![readiness[@"processForeground"] boolValue] &&
        [readiness[@"contentStateReadable"] boolValue] &&
        [readiness[@"contentState"] integerValue] == 0 &&
        [readiness[@"processVisibilityReadable"] boolValue] &&
        [readiness[@"processVisibility"] integerValue] != 2;
}

BOOL MFSmallWindowIsMainSwitcherWindow(UIWindow *window) {
    if (![window isKindOfClass:UIWindow.class]) {
        return NO;
    }
    NSString *className = NSStringFromClass(window.class) ?: @"";
    if ([className isEqualToString:@"SBMainSwitcherWindow"]) {
        return YES;
    }
    Class switcherWindowClass = NSClassFromString(@"SBMainSwitcherWindow");
    return switcherWindowClass != Nil &&
        [window isKindOfClass:switcherWindowClass];
}

NSString *MFSmallWindowSessionProcessToken(
    id<MFHostedSceneSession> session
) {
    if (session == nil ||
        ![session respondsToSelector:@selector(diagnosticSnapshot)]) {
        return @"";
    }
    NSDictionary<NSString *, id> *snapshot = session.diagnosticSnapshot;
    NSDictionary<NSString *, id> *readiness =
        [snapshot[@"presentationReadiness"] isKindOfClass:NSDictionary.class] ?
            snapshot[@"presentationReadiness"] : @{};
    id rawToken = snapshot[@"clientProcessToken"] ?:
        snapshot[@"processToken"] ?: readiness[@"clientProcessToken"];
    return [rawToken isKindOfClass:NSString.class] ? rawToken : @"";
}

NSString *MFSmallWindowStateName(MFSmallWindowState state) {
    switch (state) {
        case MFSmallWindowStateClosed: return @"closed";
        case MFSmallWindowStateOpening: return @"opening";
        case MFSmallWindowStateLightweight: return @"lightweight";
        case MFSmallWindowStateMini: return @"mini";
        case MFSmallWindowStateEdgeHidden: return @"edge-hidden";
        case MFSmallWindowStateClosing: return @"closing";
    }
    return @"unknown";
}

NSString *MFSmallWindowPresentationName(
    MFSmallWindowSessionPresentation presentation
) {
    switch (presentation) {
        case MFSmallWindowSessionPresentationNone: return @"none";
        case MFSmallWindowSessionPresentationLightweight: return @"lightweight";
        case MFSmallWindowSessionPresentationMini: return @"mini";
        case MFSmallWindowSessionPresentationEdgeHidden: return @"edge-hidden";
    }
    return @"unknown";
}

MFSmallWindowSessionPresentation MFSmallWindowPresentationForCoordinatorState(
    MFSmallWindowState state
) {
    switch (state) {
        case MFSmallWindowStateLightweight:
            return MFSmallWindowSessionPresentationLightweight;
        case MFSmallWindowStateMini:
            return MFSmallWindowSessionPresentationMini;
        case MFSmallWindowStateEdgeHidden:
            return MFSmallWindowSessionPresentationEdgeHidden;
        case MFSmallWindowStateClosed:
        case MFSmallWindowStateOpening:
        case MFSmallWindowStateClosing:
            return MFSmallWindowSessionPresentationNone;
    }
    return MFSmallWindowSessionPresentationNone;
}

NSString *MFSmallWindowShellPresentationModeName(
    MFSmallWindowShellPresentationMode mode
) {
    switch (mode) {
        case MFSmallWindowShellPresentationModeDetached: return @"detached";
        case MFSmallWindowShellPresentationModeStaged: return @"staged";
        case MFSmallWindowShellPresentationModeLightweight: return @"lightweight";
        case MFSmallWindowShellPresentationModeMini: return @"mini";
        case MFSmallWindowShellPresentationModeEdgeHidden: return @"edge-hidden";
        case MFSmallWindowShellPresentationModeTransition: return @"transition";
        case MFSmallWindowShellPresentationModeFrozenHandoff:
            return @"frozen-handoff";
    }
    return @"unknown";
}

NSString *MFSmallWindowShellInputContractName(MFSmallWindowShellInputContract contract) {
    switch (contract) {
        case MFSmallWindowShellInputContractNone: return @"none";
        case MFSmallWindowShellInputContractLightweightClientAndShell:
            return @"lightweight-client-and-shell";
        case MFSmallWindowShellInputContractMiniShield: return @"mini-shield";
        case MFSmallWindowShellInputContractEdgeCapsule: return @"edge-capsule";
        case MFSmallWindowShellInputContractTransitionShield:
            return @"transition-shield";
        case MFSmallWindowShellInputContractPassThrough: return @"pass-through";
    }
    return @"unknown";
}

NSArray<NSDictionary<NSString *, id> *> *MFCompactReportEventTail(
    NSArray<NSDictionary<NSString *, id> *> *events
) {
    if (![events isKindOfClass:NSArray.class] || events.count == 0) {
        return @[];
    }
    NSUInteger start = events.count > 16 ? events.count - 16 : 0;
    NSMutableArray<NSDictionary<NSString *, id> *> *tail =
        [NSMutableArray arrayWithCapacity:events.count - start];
    for (NSUInteger index = start; index < events.count; index += 1) {
        NSDictionary<NSString *, id> *event = events[index];
        if (![event isKindOfClass:NSDictionary.class]) {
            continue;
        }
        NSMutableDictionary<NSString *, id> *compact = [NSMutableDictionary
            dictionaryWithDictionary:@{
                @"event": [event[@"event"] isKindOfClass:NSString.class] ?
                    event[@"event"] : @"",
                @"state": [event[@"state"] isKindOfClass:NSString.class] ?
                    event[@"state"] : @""
            }];
        if ([event[@"date"] isKindOfClass:NSDate.class]) {
            compact[@"date"] = event[@"date"];
        }
        NSDictionary<NSString *, id> *details =
            [event[@"details"] isKindOfClass:NSDictionary.class] ?
                event[@"details"] : @{};
        if (details.count > 0) {
            NSArray *keys = [[details allKeys]
                sortedArrayUsingComparator:^NSComparisonResult(
                    id first,
                    id second
                ) {
                    return [[first description] compare:[second description]];
                }];
            NSUInteger keyCount = MIN((NSUInteger)16, keys.count);
            NSMutableArray<NSString *> *boundedKeys =
                [NSMutableArray arrayWithCapacity:keyCount];
            for (NSUInteger keyIndex = 0; keyIndex < keyCount; keyIndex += 1) {
                NSString *key = [keys[keyIndex] description] ?: @"";
                [boundedKeys addObject:key.length > 96 ?
                    [key substringToIndex:96] : key];
            }
            compact[@"detailKeys"] = [boundedKeys copy];
        }
        [tail addObject:[compact copy]];
    }
    return [tail copy];
}

NSString *MFSmallWindowSurfaceOwnerName(
    MFSmallWindowSurfaceOwner owner
) {
    switch (owner) {
        case MFSmallWindowSurfaceOwnerNone: return @"none";
        case MFSmallWindowSurfaceOwnerMeiFlowFloating: return @"floating";
        case MFSmallWindowSurfaceOwnerWorkspaceFull: return @"workspace-full";
    }
    return @"unknown";
}

NSString *MFSmallWindowUnderlayPolicyName(
    MFSmallWindowUnderlayPolicy policy
) {
    return policy == MFSmallWindowUnderlayPolicyHome ?
        @"home" : @"preserve-current-app";
}

static NSString *MFSmallWindowSurfaceTransferPhaseName(
    MFSmallWindowSurfaceTransferPhase phase
) {
    switch (phase) {
        case MFSmallWindowSurfaceTransferPhaseIdle: return @"idle";
        case MFSmallWindowSurfaceTransferPhasePrepared: return @"prepared";
        case MFSmallWindowSurfaceTransferPhaseTargetAcquired:
            return @"target-acquired";
        case MFSmallWindowSurfaceTransferPhaseSourceReleased:
            return @"source-released";
    }
    return @"unknown";
}

NSDictionary<NSString *, id> *MFSmallWindowSurfaceLeaseSnapshot(
    const MFSmallWindowSurfaceLease *lease,
    NSString *bundleIdentifier
) {
    if (lease == NULL) {
        return @{};
    }
    return @{
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"valid": @(MFSmallWindowSurfaceLeaseIsValid(lease)),
        @"owner": MFSmallWindowSurfaceOwnerName(lease->owner),
        @"sourceOwner": MFSmallWindowSurfaceOwnerName(lease->sourceOwner),
        @"targetOwner": MFSmallWindowSurfaceOwnerName(lease->targetOwner),
        @"underlayPolicy":
            MFSmallWindowUnderlayPolicyName(lease->underlayPolicy),
        @"targetUnderlayPolicy":
            MFSmallWindowUnderlayPolicyName(lease->targetUnderlayPolicy),
        @"transferPhase":
            MFSmallWindowSurfaceTransferPhaseName(lease->transferPhase),
        @"generation": @(lease->generation),
        @"singleLiveOwnerInvariant": @YES
    };
}

NSDictionary<NSString *, id> *MFCompactShellDiagnostics(
    NSDictionary<NSString *, id> *snapshot
) {
    if (![snapshot isKindOfClass:NSDictionary.class]) {
        return @{};
    }
    NSMutableDictionary<NSString *, id> *compact =
        [NSMutableDictionary dictionary];
    for (NSString *key in @[
            @"available", @"overlayAttached", @"overlayToken",
            @"overlayHidden", @"overlayAlpha",
            @"overlayInteractionEnabled", @"overlayLevel",
            @"systemSwitcherVisuallyOccluded",
            @"systemSwitcherOcclusionApplied",
            @"shellFrame", @"shellCenter",
            @"presentationScale", @"hostRevealed", @"clientSurfaceFrozen",
            @"hostClass", @"hostWindowAttached", @"hostHidden", @"hostAlpha",
            @"presentationMode", @"presentationModeValue",
            @"inputContract", @"inputContractValue",
            @"inputContractSatisfied", @"miniContentInteractionBlocked",
            @"miniInputWindowVisible", @"miniInputWindowLevel",
            @"miniInputWindowKey", @"miniShieldOwnsCenterHit",
            @"miniUsesSystemGlobalInputOwner",
            @"miniSystemInputOwnerArmed",
            @"miniSystemTargetIdentity",
            @"miniSystemTargetGeneration",
            @"miniSystemVisualFrame",
            @"miniSystemRegistration",
            @"miniSystemRecognizer",
            @"hostInteractionEnabled", @"lightweightMinimumScale",
            @"miniScale", @"lightweightMiniScaleGap",
            @"topInteractionFrame", @"bottomInteractionFrame",
            @"lastInteraction"
        ]) {
        id value = snapshot[key];
        if (value != nil) {
            compact[key] = value;
        }
    }
    return [compact copy];
}

NSDictionary<NSString *, id> *MFCompactSurfaceBindingDiagnostics(
    NSDictionary<NSString *, id> *snapshot
) {
    if (![snapshot isKindOfClass:NSDictionary.class]) {
        return @{};
    }
    NSMutableDictionary<NSString *, id> *compact =
        [NSMutableDictionary dictionary];
    for (NSString *key in @[
            @"available", @"sessionIdentifier", @"sessionPhaseReady",
            @"expectedPresenterClass", @"expectedPresenterToken",
            @"expectedHostToken", @"presenterPresentationViewToken",
            @"shellHostToken", @"hostWindowToken", @"hostSuperviewToken",
            @"expectedHostMatchesPresentationView",
            @"shellHostMatchesExpectedHost", @"hostAttachedToShell",
            @"hostWindowMatchesOverlay", @"hostWindowSceneMatchesOverlay",
            @"hostVisibleGeometry", @"hostLayerVisible",
            @"hostGeometryAvailable", @"restoringOffscreenGeometry",
            @"structuralBindingValid",
            @"clientSurfaceEvidenceAvailable", @"clientSurfaceLive",
            @"prioritizedPresenterEvidenceAvailable",
            @"prioritizedPresenterMatches", @"degradedEvidence",
            @"liveSurfaceBindingValid", @"failureReasons",
            @"sessionSceneToken", @"sessionHandleToken"
        ]) {
        id value = snapshot[key];
        if (value != nil) {
            compact[key] = value;
        }
    }
    NSDictionary *clientEvidence =
        [snapshot[@"clientSurfaceEvidence"] isKindOfClass:NSDictionary.class]
            ? snapshot[@"clientSurfaceEvidence"] : nil;
    if (clientEvidence != nil) {
        compact[@"clientSurfaceEvidence"] = clientEvidence;
    }
    return [compact copy];
}

NSDictionary<NSString *, id> *MFSmallWindowErrorDiagnostics(NSError *error) {
    if (error == nil) {
        return @{};
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *chain =
        [NSMutableArray array];
    NSError *cursor = error;
    NSError *providerError = nil;
    for (NSUInteger depth = 0; cursor != nil && depth < 4; depth += 1) {
        [chain addObject:@{
            @"domain": cursor.domain ?: @"",
            @"code": @(cursor.code),
            @"description": cursor.localizedDescription ?: @""
        }];
        if ([cursor.domain isEqualToString:
                @"com.xcode.meiflow.scene-session.ios17"]) {
            providerError = cursor;
        }
        id underlying = cursor.userInfo[NSUnderlyingErrorKey];
        cursor = [underlying isKindOfClass:NSError.class] ? underlying : nil;
    }
    NSMutableDictionary<NSString *, id> *details = [@{
        @"errorChain": [chain copy]
    } mutableCopy];
    id providerEvents =
        providerError.userInfo[@"MFSceneSessionProviderEvents"];
    id failureContext =
        providerError.userInfo[@"MFSceneSessionFailureContext"];
    if ([providerEvents isKindOfClass:NSArray.class]) {
        details[@"providerEvents"] = providerEvents;
    }
    if ([failureContext isKindOfClass:NSDictionary.class]) {
        details[@"providerFailureContext"] = failureContext;
    }
    return [details copy];
}

NSDictionary<NSString *, id> *MFSmallWindowSessionDiagnostics(
    id<MFHostedSceneSession> session
) {
    if (![session respondsToSelector:@selector(diagnosticSnapshot)]) {
        return @{};
    }
    NSDictionary<NSString *, id> *snapshot = session.diagnosticSnapshot;
    if (![snapshot isKindOfClass:NSDictionary.class]) {
        return @{};
    }
    NSMutableDictionary<NSString *, id> *details =
        [NSMutableDictionary dictionary];
    for (NSString *key in @[
        @"sessionIdentifier",
        @"phase",
        @"sceneIdentifier",
        @"sceneToken",
        @"handleToken",
        @"entityToken",
        @"hostClass",
        @"hostWindowAttached",
        @"hostDetails",
        @"presentationReadiness",
        @"runtimeContracts",
        @"events",
        @"targetLifecycleSnapshots"
    ]) {
        id value = snapshot[key];
        if (value != nil) {
            details[key] = value;
        }
    }
    return [details copy];
}
