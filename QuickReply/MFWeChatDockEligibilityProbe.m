#import "MFWeChatDockEligibilityProbe.h"

#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSString * const MFWeChatEligibilityProbeBundleIdentifier =
    @"com.tencent.xin";
static NSString * const MFWeChatEligibilityProbeVersion = @"8.0.75";
static NSString * const MFWeChatEligibilityProbeBuild = @"8.0.75.33";
static NSString * const MFWeChatEligibilityProbeContactClassName =
    @"CContact";
static NSString * const MFWeChatEligibilityProbeSelectorName =
    @"isBrandContact";
static const char * const MFWeChatEligibilityProbeExpectedTypes =
    "B16@0:8";
static unsigned int const MFWeChatEligibilityProbeExpectedArgumentCount = 2;
// Static IMP 0x100cb5284 in the exact 8.0.75.33 main executable.
static uintptr_t const MFWeChatEligibilityProbeExpectedImageOffset =
    0x00cb5284;

typedef BOOL (*MFWeChatIsBrandContactIMP)(id, SEL);

static MFWeChatDockEligibilityProbeResult
MFWeChatEligibilityProbeFailure(
    MFWeChatDockEligibilityProbeReason reason
) {
    MFWeChatDockEligibilityProbeResult result = {0};
    result.brandEvidenceState = MFQuickReplyEvidenceStateUnsupported;
    result.dockEligibilityEvidenceState =
        MFQuickReplyEvidenceStateUnsupported;
    result.dockEligibility = MFQuickReplyDockEligibilityUnknown;
    result.reason = reason;
    return result;
}

static Method MFWeChatEligibilityProbeDirectMethod(Class candidateClass,
                                                    SEL selector) {
    if (candidateClass == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(candidateClass, &methodCount);
    Method found = NULL;
    for (unsigned int index = 0; index < methodCount; index += 1) {
        if (method_getName(methods[index]) != selector) {
            continue;
        }
        if (found != NULL) {
            found = NULL;
            break;
        }
        found = methods[index];
    }
    free(methods);
    return found;
}

static const void *MFWeChatEligibilityProbeNormalizedImplementation(
    IMP implementation
) {
    if (implementation == NULL) {
        return NULL;
    }
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFWeChatEligibilityProbeImplementationContract(
    IMP implementation,
    MFWeChatDockEligibilityProbeReason *failureReason
) {
    const void *normalized =
        MFWeChatEligibilityProbeNormalizedImplementation(implementation);
    Dl_info imageInfo = {0};
    if (normalized == NULL || dladdr(normalized, &imageInfo) == 0 ||
        imageInfo.dli_fname == NULL || imageInfo.dli_fbase == NULL) {
        *failureReason =
            MFWeChatDockEligibilityProbeReasonImplementationImageMismatch;
        return NO;
    }
    NSString *path = [NSString stringWithUTF8String:imageInfo.dli_fname];
    if (![path.lastPathComponent isEqualToString:@"WeChat"]) {
        *failureReason =
            MFWeChatDockEligibilityProbeReasonImplementationImageMismatch;
        return NO;
    }
    uintptr_t address = (uintptr_t)normalized;
    uintptr_t imageBase = (uintptr_t)imageInfo.dli_fbase;
    if (address < imageBase ||
        address - imageBase !=
            MFWeChatEligibilityProbeExpectedImageOffset) {
        *failureReason =
            MFWeChatDockEligibilityProbeReasonImplementationOffsetMismatch;
        return NO;
    }
    return YES;
}

MFWeChatDockEligibilityProbeResult
MFWeChatProbeDockEligibility(id conversationObject) {
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    if (![NSBundle.mainBundle.bundleIdentifier
            isEqualToString:MFWeChatEligibilityProbeBundleIdentifier] ||
        ![info[@"CFBundleShortVersionString"]
            isEqual:MFWeChatEligibilityProbeVersion] ||
        ![info[@"CFBundleVersion"]
            isEqual:MFWeChatEligibilityProbeBuild]) {
        return MFWeChatEligibilityProbeFailure(
            MFWeChatDockEligibilityProbeReasonHostMismatch);
    }

    Class contactClass = NSClassFromString(
        MFWeChatEligibilityProbeContactClassName);
    SEL selector = NSSelectorFromString(
        MFWeChatEligibilityProbeSelectorName);
    if (contactClass == Nil || selector == NULL) {
        return MFWeChatEligibilityProbeFailure(
            MFWeChatDockEligibilityProbeReasonClassUnavailable);
    }
    if (conversationObject == nil ||
        object_getClass(conversationObject) != contactClass) {
        return MFWeChatEligibilityProbeFailure(
            MFWeChatDockEligibilityProbeReasonReceiverMismatch);
    }

    Method directMethod = MFWeChatEligibilityProbeDirectMethod(
        contactClass,
        selector
    );
    if (directMethod == NULL) {
        return MFWeChatEligibilityProbeFailure(
            MFWeChatDockEligibilityProbeReasonMethodUnavailable);
    }
    const char *types = method_getTypeEncoding(directMethod);
    if (types == NULL ||
        strcmp(types, MFWeChatEligibilityProbeExpectedTypes) != 0) {
        return MFWeChatEligibilityProbeFailure(
            MFWeChatDockEligibilityProbeReasonTypeEncodingMismatch);
    }
    if (method_getNumberOfArguments(directMethod) !=
            MFWeChatEligibilityProbeExpectedArgumentCount) {
        return MFWeChatEligibilityProbeFailure(
            MFWeChatDockEligibilityProbeReasonArgumentCountMismatch);
    }

    IMP directImplementation = method_getImplementation(directMethod);
    IMP dispatchImplementation = class_getMethodImplementation(
        contactClass,
        selector
    );
    if (directImplementation == NULL || dispatchImplementation == NULL ||
        dispatchImplementation != directImplementation) {
        return MFWeChatEligibilityProbeFailure(
            MFWeChatDockEligibilityProbeReasonImplementationMismatch);
    }
    MFWeChatDockEligibilityProbeReason implementationFailure =
        MFWeChatDockEligibilityProbeReasonNone;
    if (!MFWeChatEligibilityProbeImplementationContract(
            directImplementation,
            &implementationFailure)) {
        return MFWeChatEligibilityProbeFailure(implementationFailure);
    }

    MFWeChatDockEligibilityProbeResult result = {0};
    result.contractMatched = YES;
    result.privateInvocationPerformed = YES;
    @try {
        BOOL isBrandContact =
            ((MFWeChatIsBrandContactIMP)(void *)dispatchImplementation)(
                conversationObject,
                selector
            );
        result.brandEvidenceState = MFQuickReplyEvidenceStateVerified;
        result.brandContact = isBrandContact;
        result.dockEligibilityEvidenceState = isBrandContact ?
            MFQuickReplyEvidenceStateVerified :
            MFQuickReplyEvidenceStateUnknown;
        result.dockEligibility = isBrandContact ?
            MFQuickReplyDockEligibilityIneligible :
            MFQuickReplyDockEligibilityUnknown;
        result.reason = MFWeChatDockEligibilityProbeReasonNone;
        return result;
    } @catch (__unused NSException *exception) {
        result.brandEvidenceState = MFQuickReplyEvidenceStateUnsupported;
        result.dockEligibilityEvidenceState =
            MFQuickReplyEvidenceStateUnsupported;
        result.dockEligibility = MFQuickReplyDockEligibilityUnknown;
        result.reason =
            MFWeChatDockEligibilityProbeReasonInvocationException;
        return result;
    }
}
