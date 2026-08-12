#import "MFWeChatConversationKindProbe.h"

#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdlib.h>
#import <string.h>

static NSString * const MFWeChatKindProbeBundleIdentifier =
    @"com.tencent.xin";
static NSString * const MFWeChatKindProbeVersion = @"8.0.75";
static NSString * const MFWeChatKindProbeBuild = @"8.0.75.33";
static NSString * const MFWeChatKindProbeContactClassName = @"CContact";
static NSString * const MFWeChatKindProbeBaseClassName = @"CBaseContact";
static NSString * const MFWeChatKindProbeSelectorName = @"isChatroom";
static NSString * const MFWeChatKindProbeOpenIMSelectorName =
    @"isOpenIMChatroom";
static NSString * const MFWeChatKindProbeKernelClassName = @"MMKernelUtil";
static NSString * const MFWeChatKindProbeKernelSelectorName =
    @"IsOpenIMChatRoom:";
static const char * const MFWeChatKindProbeExpectedTypes = "B16@0:8";
static unsigned int const MFWeChatKindProbeExpectedArgumentCount = 2;
static const char * const MFWeChatKindProbeKernelExpectedTypes =
    "B24@0:8@16";
static unsigned int const MFWeChatKindProbeKernelExpectedArgumentCount = 3;

typedef BOOL (*MFWeChatIsChatroomIMP)(id, SEL);

static MFWeChatConversationKindProbeResult MFWeChatKindProbeFailure(
    MFWeChatConversationKindProbeReason reason
) {
    MFWeChatConversationKindProbeResult result = {0};
    result.evidenceState = MFQuickReplyEvidenceStateUnsupported;
    result.conversationKind = MFQuickReplyConversationKindUnknown;
    result.reason = reason;
    return result;
}

static Method MFWeChatKindProbeDirectMethod(Class candidateClass,
                                             SEL selector) {
    if (candidateClass == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(candidateClass, &methodCount);
    Method found = NULL;
    for (unsigned int index = 0; index < methodCount; index += 1) {
        if (method_getName(methods[index]) == selector) {
            found = methods[index];
            break;
        }
    }
    free(methods);
    return found;
}

static BOOL MFWeChatKindProbeClassInheritsFromClass(Class candidateClass,
                                                     Class baseClass) {
    for (Class current = candidateClass;
         current != Nil;
         current = class_getSuperclass(current)) {
        if (current == baseClass) {
            return YES;
        }
    }
    return NO;
}

static NSString *MFWeChatKindProbeImageForImplementation(IMP implementation) {
    if (implementation == NULL) {
        return @"";
    }
    Dl_info imageInfo = {0};
    if (dladdr((const void *)implementation, &imageInfo) == 0 ||
        imageInfo.dli_fname == NULL) {
        return @"";
    }
    NSString *path = [NSString stringWithUTF8String:imageInfo.dli_fname];
    return path.lastPathComponent ?: @"";
}

MFWeChatConversationKindProbeResult
MFWeChatProbeConversationKind(id conversationObject) {
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    if (![NSBundle.mainBundle.bundleIdentifier
            isEqualToString:MFWeChatKindProbeBundleIdentifier] ||
        ![info[@"CFBundleShortVersionString"]
            isEqual:MFWeChatKindProbeVersion] ||
        ![info[@"CFBundleVersion"] isEqual:MFWeChatKindProbeBuild]) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonHostMismatch);
    }

    Class contactClass = NSClassFromString(
        MFWeChatKindProbeContactClassName);
    Class baseClass = NSClassFromString(MFWeChatKindProbeBaseClassName);
    Class kernelClass = NSClassFromString(MFWeChatKindProbeKernelClassName);
    SEL selector = NSSelectorFromString(MFWeChatKindProbeSelectorName);
    SEL openIMSelector = NSSelectorFromString(
        MFWeChatKindProbeOpenIMSelectorName);
    SEL kernelSelector = NSSelectorFromString(
        MFWeChatKindProbeKernelSelectorName);
    if (contactClass == Nil || baseClass == Nil || selector == NULL ||
        openIMSelector == NULL) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonClassUnavailable);
    }
    if (kernelClass == Nil || kernelSelector == NULL ||
        object_getClass(kernelClass) == Nil) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonKernelClassUnavailable);
    }
    if (conversationObject == nil ||
        object_getClass(conversationObject) != contactClass) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonReceiverMismatch);
    }
    if (!MFWeChatKindProbeClassInheritsFromClass(contactClass, baseClass)) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonInheritanceMismatch);
    }

    Method baseMethod = MFWeChatKindProbeDirectMethod(baseClass, selector);
    if (baseMethod == NULL) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonBaseMethodUnavailable);
    }
    if (MFWeChatKindProbeDirectMethod(contactClass, selector) != NULL) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonContactOverridePresent);
    }

    const char *types = method_getTypeEncoding(baseMethod);
    if (types == NULL ||
        strcmp(types, MFWeChatKindProbeExpectedTypes) != 0) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonTypeEncodingMismatch);
    }
    if (method_getNumberOfArguments(baseMethod) !=
            MFWeChatKindProbeExpectedArgumentCount) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonArgumentCountMismatch);
    }

    IMP baseImplementation = method_getImplementation(baseMethod);
    IMP dispatchImplementation = class_getMethodImplementation(
        contactClass,
        selector
    );
    if (baseImplementation == NULL || dispatchImplementation == NULL ||
        dispatchImplementation != baseImplementation) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonImplementationMismatch);
    }
    NSString *baseImage = MFWeChatKindProbeImageForImplementation(
        baseImplementation);
    NSString *dispatchImage = MFWeChatKindProbeImageForImplementation(
        dispatchImplementation);
    if (![baseImage isEqualToString:@"WeChat"] ||
        ![dispatchImage isEqualToString:@"WeChat"]) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonImplementationImageMismatch);
    }

    // The verified 8.0.75.33 isChatroom implementation delegates its
    // non-@chatroom branch to isOpenIMChatroom. Gate that exact downstream
    // dispatch too; otherwise a category or tweak could alter the result even
    // though the entry getter itself still points at WeChat.
    Method openIMMethod = MFWeChatKindProbeDirectMethod(
        baseClass,
        openIMSelector
    );
    if (openIMMethod == NULL) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonOpenIMMethodUnavailable);
    }
    if (MFWeChatKindProbeDirectMethod(contactClass, openIMSelector) != NULL) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonOpenIMOverridePresent);
    }
    const char *openIMTypes = method_getTypeEncoding(openIMMethod);
    if (openIMTypes == NULL ||
        strcmp(openIMTypes, MFWeChatKindProbeExpectedTypes) != 0) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonOpenIMTypeEncodingMismatch);
    }
    if (method_getNumberOfArguments(openIMMethod) !=
            MFWeChatKindProbeExpectedArgumentCount) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonOpenIMArgumentCountMismatch);
    }
    IMP openIMBaseImplementation = method_getImplementation(openIMMethod);
    IMP openIMDispatchImplementation = class_getMethodImplementation(
        contactClass,
        openIMSelector
    );
    if (openIMBaseImplementation == NULL ||
        openIMDispatchImplementation == NULL ||
        openIMDispatchImplementation != openIMBaseImplementation) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonOpenIMImplementationMismatch);
    }
    NSString *openIMBaseImage = MFWeChatKindProbeImageForImplementation(
        openIMBaseImplementation);
    NSString *openIMDispatchImage = MFWeChatKindProbeImageForImplementation(
        openIMDispatchImplementation);
    if (![openIMBaseImage isEqualToString:@"WeChat"] ||
        ![openIMDispatchImage isEqualToString:@"WeChat"]) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonOpenIMImplementationImageMismatch);
    }

    // isOpenIMChatroom delegates to this class helper. It is the final private
    // helper in the verified build's kind path, so its class-method dispatch
    // must also remain owned by the unmodified WeChat image.
    Class kernelMetaClass = object_getClass(kernelClass);
    Method kernelMethod = MFWeChatKindProbeDirectMethod(
        kernelMetaClass,
        kernelSelector
    );
    if (kernelMethod == NULL) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonKernelMethodUnavailable);
    }
    const char *kernelTypes = method_getTypeEncoding(kernelMethod);
    if (kernelTypes == NULL ||
        strcmp(kernelTypes, MFWeChatKindProbeKernelExpectedTypes) != 0) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonKernelTypeEncodingMismatch);
    }
    if (method_getNumberOfArguments(kernelMethod) !=
            MFWeChatKindProbeKernelExpectedArgumentCount) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonKernelArgumentCountMismatch);
    }
    IMP kernelMethodImplementation = method_getImplementation(kernelMethod);
    IMP kernelDispatchImplementation = class_getMethodImplementation(
        kernelMetaClass,
        kernelSelector
    );
    if (kernelMethodImplementation == NULL ||
        kernelDispatchImplementation == NULL ||
        kernelDispatchImplementation != kernelMethodImplementation) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonKernelImplementationMismatch);
    }
    NSString *kernelMethodImage = MFWeChatKindProbeImageForImplementation(
        kernelMethodImplementation);
    NSString *kernelDispatchImage = MFWeChatKindProbeImageForImplementation(
        kernelDispatchImplementation);
    if (![kernelMethodImage isEqualToString:@"WeChat"] ||
        ![kernelDispatchImage isEqualToString:@"WeChat"]) {
        return MFWeChatKindProbeFailure(
            MFWeChatConversationKindProbeReasonKernelImplementationImageMismatch);
    }

    MFWeChatConversationKindProbeResult result = {0};
    result.contractMatched = YES;
    result.privateInvocationPerformed = YES;
    @try {
        BOOL isGroup = ((MFWeChatIsChatroomIMP)(void *)dispatchImplementation)(
            conversationObject,
            selector
        );
        result.evidenceState = MFQuickReplyEvidenceStateVerified;
        result.conversationKind = isGroup ?
            MFQuickReplyConversationKindGroup :
            MFQuickReplyConversationKindNonGroup;
        result.reason = MFWeChatConversationKindProbeReasonNone;
        return result;
    } @catch (__unused NSException *exception) {
        result.evidenceState = MFQuickReplyEvidenceStateUnsupported;
        result.conversationKind = MFQuickReplyConversationKindUnknown;
        result.reason =
            MFWeChatConversationKindProbeReasonInvocationException;
        return result;
    }
}
