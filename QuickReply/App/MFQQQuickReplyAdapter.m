#import "MFQQQuickReplyAdapter.h"
#import "MFAppShortcutPerformer.h"
#import "../../Runtime/MFPrivateABI.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../Shared/MFQuickReplyVisibleSurface.h"
#import "MFPlatformQuickReplyRuntime.h"
#import "MFPlatformObservedABIConstants.h"
#import "MFPlatformNativeAccess.h"
#import "../Shared/MFPlatformQuickReplyTransport.h"
#import "MFPlatformConversationABIDiagnosticProbe.h"
#import "../Shared/MFABIContractMetadata.h"
#import "../Shared/MFABICapabilityResolver.h"
#import "MFDouyinInventoryRefreshPolicy.h"
#import "MFDouyinInventoryCache.h"
#import "../Shared/MFDouyinSessionIdentity.h"
#import "../Shared/MFQuickReplyPseudonymKeyMaterial.h"
#import "MFDouyinRuntimeCapability.h"
#import "../Shared/MFNotificationIdentityChallenge.h"
#import "MFQQNotificationIdentityActivationPolicy.h"
#import "../Shared/MFNotificationIdentityMaterial.h"
#import "MFQQDisplayCapabilityRegistry+Private.h"
#import "MFQQAvatarParameterBuilder.h"
#import "MFQQInventoryRefreshPolicy.h"
#import "MFQQRemoteNotificationRoute.h"
#import "MFQQLiveDisplayNativeKey.h"
#import "MFQQStableSessionPseudonym.h"
#import "../Shared/MFQuickReplyLiveDisplayState.h"
#import "../Shared/MFQuickReplyPlatform.h"
#import "../Shared/MFQuickReplyLimits.h"
#import "MFGlobalDockActivationCoordinator.h"
#import "MFQuickReplyRuntimeValues.h"
#import "MFPlatformQuickReplyHookCoordinator.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CommonCrypto/CommonDigest.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>
#include <limits.h>
#include <math.h>
#import <ptrauth.h>
#import <substrate.h>
#import "MFPlatformQuickReplyRuntime+Private.h"
#import "MFQQQuickReplyAdapter+Private.h"

@implementation MFQQQuickReplyAdapter

- (instancetype)initWithRuntime:(MFPlatformQuickReplyRuntime *)runtime {
    self = [super init];
    if (self != nil) {
        _runtime = runtime;
        _qqLiveClientRegistry =
            [[MFQuickReplyLiveDisplayClientRegistry alloc]
                initWithProcessGeneration:runtime.processGeneration];
        _qqAvatarDiagnosticBindSignatures = [NSMutableSet set];
        _qqAvatarDiagnosticLoadSignatures = [NSMutableSet set];
        _qqObservedAvatarProvidersByBinding = [NSMutableDictionary dictionary];
        _qqAvatarLoadTasksByIdentity = [NSMutableDictionary dictionary];
        _qqAvatarNaturalContractSignatures = [NSMutableSet set];
        _qqAvatarBuilderValidationByChatType =
            [NSMutableDictionary dictionary];
    }
    return self;
}

#include "MFQQQuickReplyAdapter+Topology.inc"
#include "MFQQQuickReplyAdapter+Observation.inc"
#include "MFQQQuickReplyAdapter+Inventory.inc"
#include "MFQQAvatarProductionLoader.inc"

@end
