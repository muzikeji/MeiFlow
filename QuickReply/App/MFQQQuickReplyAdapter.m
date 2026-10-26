#import "MFQQQuickReplyAdapter.h"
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
// The runtime's private header brings the shared imports; this unit adds only its own extension.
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
