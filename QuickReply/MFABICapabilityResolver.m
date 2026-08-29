#import "MFABICapabilityResolver.h"

#import <dlfcn.h>
#import <stdint.h>
#import <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static Method MFFirstDirectMethodInHierarchy(Class lookupClass,
                                              SEL selector,
                                              Class *ownerOut) {
    if (ownerOut != NULL) {
        *ownerOut = Nil;
    }
    for (Class currentClass = lookupClass;
         currentClass != Nil;
         currentClass = class_getSuperclass(currentClass)) {
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(currentClass, &methodCount);
        Method matchingMethod = NULL;
        for (unsigned int index = 0; index < methodCount; index += 1) {
            if (method_getName(methods[index]) == selector) {
                matchingMethod = methods[index];
                break;
            }
        }
        free(methods);
        if (matchingMethod != NULL) {
            if (ownerOut != NULL) {
                *ownerOut = currentClass;
            }
            return matchingMethod;
        }
    }
    return NULL;
}

static const void *MFNormalizedCapabilityIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFIsHexadecimalCharacter(unichar character) {
    return (character >= '0' && character <= '9') ||
        (character >= 'a' && character <= 'f') ||
        (character >= 'A' && character <= 'F');
}

BOOL MFABICapabilityImageNameMatchesPolicy(
    NSString *actualImageName,
    NSString *expectedImageName,
    MFABICapabilityImagePolicy policy) {
    if (actualImageName == nil || expectedImageName == nil) {
        return NO;
    }
    if (policy == MFABICapabilityImagePolicyExact) {
        return [actualImageName isEqualToString:expectedImageName];
    }
    if (policy != MFABICapabilityImagePolicyWeChatMiYou ||
        ![expectedImageName isEqualToString:@"GMLite-<16hex>-MiYou.dylib"]) {
        return NO;
    }

    static NSString *const prefix = @"GMLite-";
    static NSString *const suffix = @"-MiYou.dylib";
    const NSUInteger hexadecimalLength = 16;
    if (![actualImageName hasPrefix:prefix] ||
        ![actualImageName hasSuffix:suffix] ||
        actualImageName.length != prefix.length + hexadecimalLength +
            suffix.length) {
        return NO;
    }
    for (NSUInteger index = prefix.length;
         index < prefix.length + hexadecimalLength;
         index += 1) {
        if (!MFIsHexadecimalCharacter([actualImageName characterAtIndex:index])) {
            return NO;
        }
    }
    return YES;
}

static NSString *MFImageNameForImplementation(IMP implementation,
                                                BOOL *resolvedOut,
                                                NSUInteger *offsetOut) {
    if (resolvedOut != NULL) {
        *resolvedOut = NO;
    }
    if (offsetOut != NULL) {
        *offsetOut = 0;
    }
    if (implementation == NULL) {
        return @"";
    }

    Dl_info info = {0};
    if (dladdr(MFNormalizedCapabilityIMP(implementation), &info) == 0 ||
        info.dli_fname == NULL || info.dli_fbase == NULL) {
        return @"";
    }
    if (resolvedOut != NULL) {
        *resolvedOut = YES;
    }
    if (offsetOut != NULL) {
        uintptr_t implementationAddress =
            (uintptr_t)MFNormalizedCapabilityIMP(implementation);
        uintptr_t imageBaseAddress = (uintptr_t)info.dli_fbase;
        *offsetOut = implementationAddress >= imageBaseAddress ?
            (NSUInteger)(implementationAddress - imageBaseAddress) : 0;
    }
    return [[NSString stringWithUTF8String:info.dli_fname] lastPathComponent];
}

NSDictionary<NSString *, id> *MFABICapabilityResolve(
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwnerClassName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSString *expectedImageName,
    MFABICapabilityImagePolicy imagePolicy,
    NSNumber *diagnosticExpectedOffset,
    IMP *admittedImplementationOut) {
    if (admittedImplementationOut != NULL) {
        *admittedImplementationOut = NULL;
    }

    NSString *safeClassName = className ?: @"";
    NSString *safeSelectorName = selectorName ?: @"";
    NSString *safeExpectedOwner = expectedOwnerClassName ?: @"";
    NSString *safeExpectedTypes = expectedTypes ?: @"";
    NSString *safeExpectedImage = expectedImageName ?: @"";
    BOOL validInput = safeClassName.length > 0 && safeSelectorName.length > 0 &&
        safeExpectedOwner.length > 0 && safeExpectedTypes.length > 0 &&
        safeExpectedImage.length > 0 &&
        (imagePolicy == MFABICapabilityImagePolicyExact ||
         imagePolicy == MFABICapabilityImagePolicyWeChatMiYou);

    Class runtimeClass = validInput ? NSClassFromString(safeClassName) : Nil;
    SEL selector = validInput ? NSSelectorFromString(safeSelectorName) : NULL;
    Class lookupClass = classMethod ? object_getClass(runtimeClass) : runtimeClass;
    Class expectedOwnerClass = validInput ?
        NSClassFromString(safeExpectedOwner) : Nil;
    Class expectedLookupOwner = classMethod ?
        object_getClass(expectedOwnerClass) : expectedOwnerClass;
    Class directOwner = Nil;
    Method directMethod = lookupClass == Nil || selector == NULL ? NULL :
        MFFirstDirectMethodInHierarchy(lookupClass, selector, &directOwner);
    IMP directImplementation = directMethod == NULL ? NULL :
        method_getImplementation(directMethod);
    IMP dispatchImplementation = lookupClass == Nil || selector == NULL ? NULL :
        class_getMethodImplementation(lookupClass, selector);
    const char *methodTypes = directMethod == NULL ? NULL :
        method_getTypeEncoding(directMethod);
    NSString *types = methodTypes == NULL ? @"" :
        [NSString stringWithUTF8String:methodTypes];
    NSUInteger arguments = directMethod == NULL ? 0 :
        method_getNumberOfArguments(directMethod);
    BOOL imageResolved = NO;
    NSUInteger offset = 0;
    NSString *image = MFImageNameForImplementation(directImplementation,
                                                    &imageResolved, &offset);
    BOOL ownerNameMatches = directOwner != Nil &&
        [NSStringFromClass(directOwner) isEqualToString:safeExpectedOwner];
    BOOL ownerIdentityMatches = directOwner != Nil &&
        expectedLookupOwner != Nil && directOwner == expectedLookupOwner;
    BOOL typesMatch = methodTypes != NULL &&
        strcmp(methodTypes, safeExpectedTypes.UTF8String) == 0;
    BOOL argumentsMatch = directMethod != NULL &&
        arguments == expectedArgumentCount;
    BOOL directImplementationPresent = directImplementation != NULL;
    BOOL dispatchImplementationPresent = dispatchImplementation != NULL;
    BOOL directDispatchMatches = directImplementation != NULL &&
        dispatchImplementation == directImplementation;
    BOOL imageMatches = imageResolved && MFABICapabilityImageNameMatchesPolicy(
        image, safeExpectedImage, imagePolicy);
    BOOL diagnosticExpectedOffsetPresent = diagnosticExpectedOffset != nil;
    NSUInteger expectedOffset = diagnosticExpectedOffset == nil ? 0 :
        diagnosticExpectedOffset.unsignedIntegerValue;
    BOOL offsetKnown = imageResolved;
    BOOL offsetMatches = !diagnosticExpectedOffsetPresent ||
        (offsetKnown && offset == expectedOffset);

    NSString *reason = @"admitted";
    if (!validInput) {
        reason = @"invalid-input";
    } else if (runtimeClass == Nil) {
        reason = @"class-unavailable";
    } else if (directMethod == NULL) {
        reason = @"selector-unavailable";
    } else if (expectedLookupOwner == Nil) {
        reason = @"expected-owner-unavailable";
    } else if (!ownerIdentityMatches) {
        reason = @"owner-identity-mismatch";
    } else if (!typesMatch) {
        reason = @"type-mismatch";
    } else if (!argumentsMatch) {
        reason = @"argument-mismatch";
    } else if (!directImplementationPresent || !dispatchImplementationPresent) {
        reason = @"implementation-unavailable";
    } else if (!directDispatchMatches) {
        reason = @"dispatch-mismatch";
    } else if (!imageResolved) {
        reason = @"image-unresolved";
    } else if (!imageMatches) {
        reason = @"image-mismatch";
    }

    BOOL admitted = runtimeClass != Nil && directMethod != NULL &&
        ownerIdentityMatches && typesMatch && argumentsMatch &&
        directDispatchMatches && imageMatches;
    if (admitted && admittedImplementationOut != NULL) {
        *admittedImplementationOut = directImplementation;
    }

    return @{
        @"class": safeClassName,
        @"classMethod": @(classMethod),
        @"classAvailable": @(runtimeClass != Nil),
        @"selector": safeSelectorName,
        @"methodAvailable": @(directMethod != NULL),
        @"expectedOwner": safeExpectedOwner,
        @"directOwner": directOwner == Nil ? @"" : NSStringFromClass(directOwner),
        @"ownerNameMatches": @(ownerNameMatches),
        @"ownerIdentityMatches": @(ownerIdentityMatches),
        @"expectedTypes": safeExpectedTypes,
        @"types": types ?: @"",
        @"typesMatch": @(typesMatch),
        @"expectedArguments": @(expectedArgumentCount),
        @"arguments": @(arguments),
        @"argumentsMatch": @(argumentsMatch),
        @"expectedImage": safeExpectedImage,
        @"image": image ?: @"",
        @"imagePolicy": @(imagePolicy),
        @"imageResolved": @(imageResolved),
        @"imageMatches": @(imageMatches),
        @"directImplementationPresent": @(directImplementationPresent),
        @"dispatchImplementationPresent": @(dispatchImplementationPresent),
        @"directDispatchMatches": @(directDispatchMatches),
        @"diagnosticExpectedOffsetPresent": @(diagnosticExpectedOffsetPresent),
        @"diagnosticExpectedOffset": @(expectedOffset),
        @"offsetKnown": @(offsetKnown),
        @"offset": @(offset),
        @"offsetMatches": @(offsetMatches),
        @"offsetDiagnosticOnly": @YES,
        @"admitted": @(admitted),
        @"reason": reason,
        @"metadataOnly": @YES,
        @"privateInvocation": @NO,
        @"receiverRead": @NO,
        @"objectValueRead": @NO
    };
}
