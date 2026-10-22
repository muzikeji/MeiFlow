#import "MFWeChatNicknameProvider.h"
#import "../Shared/MFQuickReplyPlatform.h"

#import <dlfcn.h>
#import <objc/runtime.h>
#include <stdlib.h>
#include <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSString * const MFWeChatNicknameContactClassName = @"CContact";
static NSString * const MFWeChatNicknameSelectorName = @"m_nsNickName";
static const char * const MFWeChatNicknameExpectedTypes = "@16@0:8";
static unsigned int const MFWeChatNicknameExpectedArgumentCount = 2;
static NSUInteger const MFWeChatNicknameMaximumCharacters = 256;
static NSUInteger const MFWeChatNicknameMaximumUTF8Bytes = 1024;

typedef id _Nullable (*MFWeChatNicknameGetterIMP)(id, SEL);

@interface MFWeChatNicknameProviderResult ()
@property (nonatomic, assign, readwrite) BOOL contractMatched;
@property (nonatomic, assign, readwrite) BOOL privateInvocationPerformed;
@property (nonatomic, assign, readwrite) BOOL nicknameAccepted;
@property (nonatomic, copy, readwrite) NSString *nickname;
@property (nonatomic, assign, readwrite) MFWeChatNicknameProviderReason reason;
@end

@implementation MFWeChatNicknameProviderResult
- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _nickname = @"";
    }
    return self;
}
@end

static MFWeChatNicknameProviderResult *MFWeChatNicknameFailure(
    MFWeChatNicknameProviderReason reason
) {
    MFWeChatNicknameProviderResult *result =
        [MFWeChatNicknameProviderResult new];
    result.reason = reason;
    return result;
}

static Method MFWeChatNicknameUniqueDirectMethod(Class candidateClass,
                                                  SEL selector) {
    if (candidateClass == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int count = 0;
    Method *methods = class_copyMethodList(candidateClass, &count);
    Method found = NULL;
    for (unsigned int index = 0; index < count; index += 1) {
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

static const void *MFWeChatNicknameNormalizedImplementation(
    IMP implementation
) {
#if __has_feature(ptrauth_calls)
    return implementation == NULL ? NULL :
        ptrauth_strip((const void *)implementation,
                     ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}


MFWeChatNicknameProviderResult *
MFWeChatCopyConversationNicknameUsingImplementation(
    id conversationObject,
    IMP admittedImplementation
) {
    if (!NSThread.isMainThread) {
        return MFWeChatNicknameFailure(
            MFWeChatNicknameProviderReasonWrongExecutionContext);
    }
    if (!MFQuickReplyCurrentProcessMatchesPlatform(
            MFQuickReplyPlatformWeChat)) {
        return MFWeChatNicknameFailure(
            MFWeChatNicknameProviderReasonHostMismatch);
    }
    Class contactClass = NSClassFromString(MFWeChatNicknameContactClassName);
    SEL selector = NSSelectorFromString(MFWeChatNicknameSelectorName);
    Method method = contactClass == Nil ? NULL :
        MFWeChatNicknameUniqueDirectMethod(contactClass, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    IMP directImplementation = method == NULL ? NULL :
        method_getImplementation(method);
    IMP dispatchImplementation = contactClass == Nil ? NULL :
        class_getMethodImplementation(contactClass, selector);
    if (contactClass == Nil || admittedImplementation == NULL ||
        conversationObject == nil ||
        object_getClass(conversationObject) != contactClass ||
        method == NULL || types == NULL ||
        strcmp(types, MFWeChatNicknameExpectedTypes) != 0 ||
        method_getNumberOfArguments(method) !=
            MFWeChatNicknameExpectedArgumentCount ||
        MFWeChatNicknameNormalizedImplementation(directImplementation) !=
            MFWeChatNicknameNormalizedImplementation(admittedImplementation) ||
        MFWeChatNicknameNormalizedImplementation(dispatchImplementation) !=
            MFWeChatNicknameNormalizedImplementation(admittedImplementation)) {
        return MFWeChatNicknameFailure(
            MFWeChatNicknameProviderReasonImplementationMismatch);
    }
    MFWeChatNicknameProviderResult *result =
        [MFWeChatNicknameProviderResult new];
    result.contractMatched = YES;
    result.privateInvocationPerformed = YES;
    @try {
        id value = ((MFWeChatNicknameGetterIMP)(void *)
            admittedImplementation)(conversationObject, selector);
        if (![value isKindOfClass:NSString.class]) {
            result.reason = MFWeChatNicknameProviderReasonResultMismatch;
            return result;
        }
        NSString *nickname = value;
        if (nickname.length > MFWeChatNicknameMaximumCharacters ||
            [nickname lengthOfBytesUsingEncoding:NSUTF8StringEncoding] >
                MFWeChatNicknameMaximumUTF8Bytes ||
            [nickname rangeOfCharacterFromSet:
                NSCharacterSet.controlCharacterSet].location != NSNotFound) {
            result.reason = MFWeChatNicknameProviderReasonValueTooLarge;
            return result;
        }
        result.nickname = [nickname copy];
        result.nicknameAccepted = YES;
        result.reason = MFWeChatNicknameProviderReasonNone;
        return result;
    } @catch (__unused NSException *exception) {
        result.reason = MFWeChatNicknameProviderReasonInvocationException;
        return result;
    }
}
