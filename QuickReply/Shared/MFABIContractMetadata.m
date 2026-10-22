#import "MFABIContractMetadata.h"

#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdint.h>
#import <stdlib.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static Method MFABIContractMetadataDirectMethod(Class candidateClass,
                                                SEL selector) {
    if (candidateClass == Nil || selector == NULL) {
        return NULL;
    }

    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(candidateClass, &methodCount);
    Method directMethod = NULL;
    for (unsigned int index = 0; index < methodCount; index += 1) {
        if (method_getName(methods[index]) == selector) {
            directMethod = methods[index];
            break;
        }
    }
    free(methods);
    return directMethod;
}

static Method MFABIContractMetadataFirstDirectMethodInHierarchy(
    Class candidateClass,
    SEL selector,
    Class *resultOwner
) {
    if (resultOwner != NULL) {
        *resultOwner = Nil;
    }

    for (Class current = candidateClass;
         current != Nil;
         current = class_getSuperclass(current)) {
        Method directMethod = MFABIContractMetadataDirectMethod(current,
                                                                 selector);
        if (directMethod == NULL) {
            continue;
        }
        if (resultOwner != NULL) {
            *resultOwner = current;
        }
        return directMethod;
    }
    return NULL;
}

static const void *MFABIContractMetadataNormalizedImplementation(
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

NSDictionary<NSString *, id> *MFABIContractMetadataSnapshot(
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwnerName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSString *expectedImageName,
    NSNumber *expectedOffset
) {
    Class runtimeClass = NSClassFromString(className);
    SEL selector = NSSelectorFromString(selectorName);
    Method resolvedMethod = runtimeClass == Nil || selector == NULL ? NULL :
        (classMethod ? class_getClassMethod(runtimeClass, selector) :
                       class_getInstanceMethod(runtimeClass, selector));
    Class lookupClass = classMethod && runtimeClass != Nil ?
        object_getClass(runtimeClass) : runtimeClass;
    Class directOwner = Nil;
    Method directMethod = resolvedMethod == NULL ? NULL :
        MFABIContractMetadataFirstDirectMethodInHierarchy(lookupClass,
                                                           selector,
                                                           &directOwner);

    NSString *ownerName = directOwner == Nil ? @"" :
        [NSString stringWithUTF8String:class_getName(directOwner)];
    const char *typeEncoding = directMethod == NULL ? NULL :
        method_getTypeEncoding(directMethod);
    NSString *types = typeEncoding == NULL ? @"" :
        [NSString stringWithUTF8String:typeEncoding];
    NSUInteger argumentCount = directMethod == NULL ? 0 :
        method_getNumberOfArguments(directMethod);

    NSString *imageName = @"";
    BOOL offsetKnown = NO;
    uint64_t offset = 0;
    IMP implementation = directMethod == NULL ? NULL :
        method_getImplementation(directMethod);
    const void *normalizedImplementation =
        MFABIContractMetadataNormalizedImplementation(implementation);
    Dl_info imageInfo = {0};
    if (normalizedImplementation != NULL &&
        dladdr(normalizedImplementation, &imageInfo) != 0 &&
        imageInfo.dli_fname != NULL && imageInfo.dli_fbase != NULL) {
        imageName = [[NSString stringWithUTF8String:imageInfo.dli_fname]
            lastPathComponent];
        uintptr_t implementationAddress = (uintptr_t)normalizedImplementation;
        uintptr_t imageBaseAddress = (uintptr_t)imageInfo.dli_fbase;
        if (implementationAddress >= imageBaseAddress) {
            offset = implementationAddress - imageBaseAddress;
            offsetKnown = YES;
        }
    }

    BOOL ownerMatches = directMethod != NULL && expectedOwnerName.length > 0 &&
        [ownerName isEqualToString:expectedOwnerName];
    BOOL typesMatch = directMethod != NULL && expectedTypes.length > 0 &&
        [types isEqualToString:expectedTypes];
    BOOL argumentsMatch = directMethod != NULL &&
        argumentCount == expectedArgumentCount;
    BOOL imageRequired = expectedImageName.length > 0;
    BOOL imageMatches = !imageRequired ||
        (imageName.length > 0 && [imageName isEqualToString:expectedImageName]);
    BOOL offsetRequired = expectedOffset != nil;
    BOOL offsetMatches = !offsetRequired ||
        (offsetKnown && offset == expectedOffset.unsignedLongLongValue);
    BOOL contract = runtimeClass != Nil && resolvedMethod != NULL &&
        directMethod != NULL && ownerMatches && typesMatch && argumentsMatch &&
        imageMatches && offsetMatches;

    return @{
        @"class": className ?: @"",
        @"classMethod": @(classMethod),
        @"classAvailable": @(runtimeClass != Nil),
        @"selector": selectorName ?: @"",
        @"methodAvailable": @(resolvedMethod != NULL),
        @"directOwner": ownerName,
        @"ownerMatches": @(ownerMatches),
        @"types": types,
        @"typesMatch": @(typesMatch),
        @"arguments": @(argumentCount),
        @"argumentsMatch": @(argumentsMatch),
        @"image": imageName,
        @"imageMatches": @(imageMatches),
        @"offsetKnown": @(offsetKnown),
        @"offset": @(offset),
        @"offsetRequired": @(offsetRequired),
        @"offsetMatches": @(offsetMatches),
        @"contract": @(contract),
        @"metadataOnly": @YES,
        @"privateInvocation": @NO,
        @"receiverRead": @NO,
        @"objectValueRead": @NO
    };
}
