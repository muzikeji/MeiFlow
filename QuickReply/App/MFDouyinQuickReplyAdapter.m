#import "MFDouyinQuickReplyAdapter.h"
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
#import "MFDouyinQuickReplyAdapter+Private.h"

@implementation MFDouyinQuickReplyAdapter

- (instancetype)initWithRuntime:(MFPlatformQuickReplyRuntime *)runtime {
    self = [super init];
    if (self != nil) {
        _runtime = runtime;
        _douyinInventoryRefreshState =
            MFDouyinInventoryRefreshStateInitial();
    }
    return self;
}

#include "MFDouyinQuickReplyAdapter.inc"
#include "MFDouyinQuickReplyAdapter+Selection.inc"
#include "MFDouyinQuickReplyAdapter+Live.inc"

@end
