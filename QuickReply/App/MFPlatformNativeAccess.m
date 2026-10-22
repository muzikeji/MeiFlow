#import "MFPlatformNativeAccess.h"
#import "MFQQDisplayCapabilityRegistry+Private.h"
#import "MFDouyinRuntimeCapability.h"
#import <dlfcn.h>
#include <string.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

const void *MFObservedNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

BOOL MFObservedIMPMatches(IMP left, IMP right) {
    return left != NULL && right != NULL &&
        MFObservedNormalizedIMP(left) == MFObservedNormalizedIMP(right);
}

BOOL MFQQDisplayDispatchMatches(id receiver,
                                       SEL selector,
                                       IMP implementation) {
    if (receiver == nil || selector == NULL || implementation == NULL) {
        return NO;
    }
    IMP dispatch = class_getMethodImplementation(
        object_getClass(receiver), selector);
    return MFObservedIMPMatches(dispatch, implementation);
}

id MFQQDisplayInvokeObjectGetter(id receiver,
                                        Class expectedClass,
                                        SEL selector,
                                        IMP implementation) {
    if (expectedClass == Nil ||
        ![receiver isKindOfClass:expectedClass] ||
        !MFQQDisplayDispatchMatches(receiver, selector, implementation)) {
        return nil;
    }
    @try {
        return ((MFQQDisplayObjectGetterIMP)(void *)implementation)(
            receiver, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

id MFQQDisplayInvokeClassObjectGetter(Class receiver,
                                             SEL selector,
                                             IMP implementation) {
    if (receiver == Nil || selector == NULL || implementation == NULL ||
        !MFQQDisplayDispatchMatches(receiver, selector, implementation)) {
        return nil;
    }
    @try {
        return ((MFQQDisplayClassObjectGetterIMP)(void *)implementation)(
            receiver, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

BOOL MFQQDisplayInvokeInt64(id receiver,
                                   Class expectedClass,
                                   SEL selector,
                                   IMP implementation,
                                   int64_t *valueOut) {
    if (valueOut == NULL || expectedClass == Nil ||
        ![receiver isKindOfClass:expectedClass] ||
        !MFQQDisplayDispatchMatches(receiver, selector, implementation)) {
        return NO;
    }
    @try {
        *valueOut = ((MFQQDisplayInt64GetterIMP)(void *)implementation)(
            receiver, selector);
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

BOOL MFQQDisplayInvokeInt32(id receiver,
                                   Class expectedClass,
                                   SEL selector,
                                   IMP implementation,
                                   int32_t *valueOut) {
    if (valueOut == NULL || expectedClass == Nil ||
        ![receiver isKindOfClass:expectedClass] ||
        !MFQQDisplayDispatchMatches(receiver, selector, implementation)) {
        return NO;
    }
    @try {
        *valueOut = ((MFQQDisplayInt32GetterIMP)(void *)implementation)(
            receiver, selector);
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

id MFQQDisplayInvokeAvatarValue(Class serviceClass,
                                       SEL selector,
                                       IMP implementation,
                                       id identity,
                                       int64_t type,
                                       int64_t size,
                                       int64_t shape) {
    if (serviceClass == Nil || identity == nil || selector == NULL ||
        implementation == NULL ||
        !MFQQDisplayDispatchMatches(serviceClass, selector, implementation)) {
        return nil;
    }
    @try {
        return ((MFQQDisplayAvatarValueIMP)(void *)implementation)(
            serviceClass, selector, identity, type, size, shape);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

Method MFObservedDirectMethod(Class cls, SEL selector) {
    if (cls == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    Method result = NULL;
    for (unsigned int index = 0; index < count; index += 1) {
        if (method_getName(methods[index]) == selector) {
            result = methods[index];
            break;
        }
    }
    free(methods);
    return result;
}

Class MFObservedMethodOwner(Class cls, SEL selector) {
    for (Class current = cls; current != Nil;
         current = class_getSuperclass(current)) {
        if (MFObservedDirectMethod(current, selector) != NULL) {
            return current;
        }
    }
    return Nil;
}

BOOL MFObservedMethodContract(Class owner,
                                     SEL selector,
                                     const char *types,
                                     NSString *imageName,
                                     uint64_t offset,
                                     IMP *implementation) {
    if ([imageName isEqualToString:@"AwemeCore"]) {
        NSString *expectedTypes = types == NULL ? @"" :
            [NSString stringWithUTF8String:types];
        return MFDouyinRuntimeCapabilityResolve(
            owner,
            selector,
            expectedTypes,
            imageName,
            @(offset),
            implementation,
            NULL);
    }
    Method method = MFObservedDirectMethod(owner, selector);
    const char *actualTypes = method == NULL ? NULL :
        method_getTypeEncoding(method);
    IMP actualImplementation = method == NULL ? NULL :
        method_getImplementation(method);
    Dl_info info = {0};
    const void *normalized = actualImplementation == NULL ? NULL :
        MFObservedNormalizedIMP(actualImplementation);
    BOOL located = normalized != NULL && dladdr(normalized, &info) != 0 &&
        info.dli_fname != NULL && info.dli_fbase != NULL &&
        (uintptr_t)normalized >= (uintptr_t)info.dli_fbase;
    NSString *actualImage = located ?
        [[NSString stringWithUTF8String:info.dli_fname]
            lastPathComponent] : @"";
    uint64_t actualOffset = located ?
        (uint64_t)((uintptr_t)normalized - (uintptr_t)info.dli_fbase) : 0;
    BOOL valid = method != NULL && actualTypes != NULL &&
        strcmp(actualTypes, types) == 0 && located &&
        [actualImage isEqualToString:imageName] && actualOffset == offset;
    if (implementation != NULL) {
        *implementation = valid ? actualImplementation : NULL;
    }
    return valid;
}

MFObservedDynamicMethodEvidence
MFObservedCollectDynamicMethodEvidence(Class owner,
                                       SEL selector,
                                       const char *expectedTypes,
                                       unsigned int expectedArgumentCount,
                                       NSString *expectedImage) {
    MFObservedDynamicMethodEvidence evidence = {0};
    if (owner == Nil || selector == NULL || expectedTypes == NULL ||
        expectedImage.length == 0) {
        return evidence;
    }
    Method method = class_getInstanceMethod(owner, selector);
    const char *actualTypes = method == NULL ? NULL :
        method_getTypeEncoding(method);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    Dl_info info = {0};
    const void *normalized = implementation == NULL ? NULL :
        MFObservedNormalizedIMP(implementation);
    BOOL located = normalized != NULL && dladdr(normalized, &info) != 0 &&
        info.dli_fname != NULL && info.dli_fbase != NULL &&
        (uintptr_t)normalized >= (uintptr_t)info.dli_fbase;
    NSString *actualImage = located ?
        [[NSString stringWithUTF8String:info.dli_fname]
            lastPathComponent] : @"";
    evidence.method = method;
    evidence.implementation = implementation;
    evidence.methodPresent = method != NULL;
    evidence.directOwnerMatches = method != NULL &&
        MFObservedMethodOwner(owner, selector) == owner;
    evidence.typeMatches = actualTypes != NULL &&
        strcmp(actualTypes, expectedTypes) == 0;
    evidence.argumentCountMatches = method != NULL &&
        method_getNumberOfArguments(method) == expectedArgumentCount;
    evidence.imageMatches = located &&
        [actualImage isEqualToString:expectedImage];
    evidence.dynamicContractReady = evidence.methodPresent &&
        evidence.directOwnerMatches && evidence.typeMatches &&
        evidence.argumentCountMatches && evidence.imageMatches &&
        implementation != NULL;
    return evidence;
}

id MFObservedInvokeObjectGetter(id receiver,
                                       Class owner,
                                       NSString *selectorName,
                                       NSString *image,
                                       uint64_t offset) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, "@16@0:8", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL))(void *)implementation)(receiver, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

id MFObservedInvokeBlockGetter(id receiver,
                                      Class owner,
                                      NSString *selectorName,
                                      NSString *image,
                                      uint64_t offset) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, "@?16@0:8", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL))(void *)implementation)(receiver,
                                                         selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

id MFObservedInvokeClassObjectGetter(Class ownerClass,
                                            NSString *selectorName,
                                            NSString *image,
                                            uint64_t offset) {
    Class metaClass = object_getClass(ownerClass);
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (ownerClass == Nil || metaClass == Nil || !MFObservedMethodContract(
            metaClass, selector, "@16@0:8", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL))(void *)implementation)(ownerClass,
                                                         selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

BOOL MFObservedInvokeSignedIntegerGetter(id receiver,
                                                Class owner,
                                                NSString *selectorName,
                                                const char *types,
                                                NSString *image,
                                                uint64_t offset,
                                                int64_t *valueOut) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || types == NULL ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, types, image, offset, &implementation)) {
        return NO;
    }
    @try {
        int64_t value = 0;
        if (strcmp(types, "i16@0:8") == 0) {
            value = ((int (*)(id, SEL))(void *)implementation)(
                receiver, selector);
        } else if (strcmp(types, "q16@0:8") == 0) {
            value = ((int64_t (*)(id, SEL))(void *)implementation)(
                receiver, selector);
        } else {
            return NO;
        }
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

BOOL MFObservedInvokeUnsignedIntegerGetter(id receiver,
                                                  Class owner,
                                                  NSString *selectorName,
                                                  NSString *image,
                                                  uint64_t offset,
                                                  uint64_t *valueOut) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || ![receiver isKindOfClass:owner] ||
        !MFObservedMethodContract(owner, selector, "Q16@0:8", image,
                                  offset, &implementation)) {
        return NO;
    }
    @try {
        uint64_t value = ((uint64_t (*)(id, SEL))(void *)implementation)(
            receiver, selector);
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

BOOL MFObservedInvokeUnsignedIntegerGetterWithTypes(
    id receiver,
    Class owner,
    NSString *selectorName,
    const char *types,
    NSString *image,
    uint64_t offset,
    uint64_t *valueOut
) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || types == NULL ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, types, image, offset, &implementation)) {
        return NO;
    }
    @try {
        uint64_t value = 0;
        if (strcmp(types, "I16@0:8") == 0) {
            value = ((unsigned int (*)(id, SEL))(void *)implementation)(
                receiver, selector);
        } else if (strcmp(types, "Q16@0:8") == 0) {
            value = ((uint64_t (*)(id, SEL))(void *)implementation)(
                receiver, selector);
        } else {
            return NO;
        }
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

BOOL MFObservedInvokeBoolGetter(id receiver,
                                       Class owner,
                                       NSString *selectorName,
                                       NSString *image,
                                       uint64_t offset,
                                       BOOL *valueOut) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || ![receiver isKindOfClass:owner] ||
        !MFObservedMethodContract(owner, selector, "B16@0:8", image,
                                  offset, &implementation)) {
        return NO;
    }
    @try {
        BOOL value = ((BOOL (*)(id, SEL))(void *)implementation)(
            receiver, selector);
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}


BOOL MFObservedClassMatchesExpectedBase(id object,
                                               Class expectedBase,
                                               NSUInteger maximumDepth,
                                               NSUInteger *depthOut) {
    if (object == nil || expectedBase == Nil ||
        ![object isKindOfClass:expectedBase]) {
        return NO;
    }
    Class current = object_getClass(object);
    for (NSUInteger depth = 0;
         current != Nil && depth <= maximumDepth;
         depth += 1, current = class_getSuperclass(current)) {
        if (current == expectedBase) {
            if (depthOut != NULL) {
                *depthOut = depth;
            }
            return YES;
        }
    }
    return NO;
}
