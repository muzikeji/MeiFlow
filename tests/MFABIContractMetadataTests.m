#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>

#import "../QuickReply/Shared/MFABIContractMetadata.h"

#include <assert.h>
#include <stdint.h>
#include <stdio.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSUInteger MFSyntheticABISentinelInvocationCount = 0;

@interface MFSyntheticABIBase : NSObject

- (id)inheritedValue;
- (id)sentinelValue;
+ (id)classValue;

@end

@implementation MFSyntheticABIBase

- (id)inheritedValue {
    return @"base";
}

- (id)sentinelValue {
    MFSyntheticABISentinelInvocationCount += 1;
    return @"sentinel";
}

+ (id)classValue {
    return @"class";
}

@end

@interface MFSyntheticABISubclass : MFSyntheticABIBase

- (id)directValue;
+ (id)directClassValue;

@end

@implementation MFSyntheticABISubclass

- (id)directValue {
    return @"subclass";
}

+ (id)directClassValue {
    return @"subclass-class";
}

@end

static void MFAssertBool(NSDictionary<NSString *, id> *snapshot,
                         NSString *key,
                         BOOL expected) {
    assert([snapshot[key] boolValue] == expected);
}

static void MFAssertString(NSDictionary<NSString *, id> *snapshot,
                           NSString *key,
                           NSString *expected) {
    assert([snapshot[key] isEqualToString:expected]);
}

static void MFAssertFixedContractFields(NSDictionary<NSString *, id> *snapshot,
                                        NSString *className,
                                        NSString *selectorName,
                                        BOOL classMethod) {
    NSSet<NSString *> *expectedKeys = [NSSet setWithArray:@[
        @"class", @"classMethod", @"classAvailable", @"selector",
        @"methodAvailable", @"directOwner", @"ownerMatches", @"types",
        @"typesMatch", @"arguments", @"argumentsMatch", @"image",
        @"imageMatches", @"offsetKnown", @"offset", @"offsetRequired",
        @"offsetMatches", @"contract", @"metadataOnly",
        @"privateInvocation", @"receiverRead", @"objectValueRead"
    ]];
    assert([snapshot.allKeys count] == [expectedKeys count]);
    assert([[NSSet setWithArray:snapshot.allKeys]
        isEqualToSet:expectedKeys]);
    MFAssertString(snapshot, @"class", className);
    MFAssertString(snapshot, @"selector", selectorName);
    MFAssertBool(snapshot, @"classMethod", classMethod);
    MFAssertBool(snapshot, @"metadataOnly", YES);
    MFAssertBool(snapshot, @"privateInvocation", NO);
    MFAssertBool(snapshot, @"receiverRead", NO);
    MFAssertBool(snapshot, @"objectValueRead", NO);
}

static const void *MFSyntheticNormalizedImplementation(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static void MFTestDirectMethodContract(void) {
    NSDictionary<NSString *, id> *snapshot = MFABIContractMetadataSnapshot(
        @"MFSyntheticABISubclass",
        @"directValue",
        NO,
        @"MFSyntheticABISubclass",
        @"@16@0:8",
        2,
        @"",
        nil
    );

    MFAssertFixedContractFields(snapshot,
                                @"MFSyntheticABISubclass",
                                @"directValue",
                                NO);
    MFAssertBool(snapshot, @"classAvailable", YES);
    MFAssertBool(snapshot, @"methodAvailable", YES);
    MFAssertString(snapshot, @"directOwner", @"MFSyntheticABISubclass");
    MFAssertBool(snapshot, @"ownerMatches", YES);
    MFAssertString(snapshot, @"types", @"@16@0:8");
    MFAssertBool(snapshot, @"typesMatch", YES);
    assert([snapshot[@"arguments"] unsignedIntegerValue] == 2);
    MFAssertBool(snapshot, @"argumentsMatch", YES);
    MFAssertBool(snapshot, @"imageMatches", YES);
    MFAssertBool(snapshot, @"offsetRequired", NO);
    MFAssertBool(snapshot, @"offsetMatches", YES);
    MFAssertBool(snapshot, @"contract", YES);
}

static void MFTestInheritedMethodContract(void) {
    NSDictionary<NSString *, id> *snapshot = MFABIContractMetadataSnapshot(
        @"MFSyntheticABISubclass",
        @"inheritedValue",
        NO,
        @"MFSyntheticABIBase",
        @"@16@0:8",
        2,
        @"",
        nil
    );

    MFAssertFixedContractFields(snapshot,
                                @"MFSyntheticABISubclass",
                                @"inheritedValue",
                                NO);
    MFAssertBool(snapshot, @"methodAvailable", YES);
    MFAssertString(snapshot, @"directOwner", @"MFSyntheticABIBase");
    MFAssertBool(snapshot, @"ownerMatches", YES);
    MFAssertBool(snapshot, @"typesMatch", YES);
    MFAssertBool(snapshot, @"argumentsMatch", YES);
    MFAssertBool(snapshot, @"contract", YES);
}

static void MFTestClassMethodContract(void) {
    NSDictionary<NSString *, id> *snapshot = MFABIContractMetadataSnapshot(
        @"MFSyntheticABISubclass",
        @"classValue",
        YES,
        @"MFSyntheticABIBase",
        @"@16@0:8",
        2,
        @"",
        nil
    );

    MFAssertFixedContractFields(snapshot,
                                @"MFSyntheticABISubclass",
                                @"classValue",
                                YES);
    MFAssertBool(snapshot, @"methodAvailable", YES);
    MFAssertString(snapshot, @"directOwner", @"MFSyntheticABIBase");
    MFAssertBool(snapshot, @"ownerMatches", YES);
    MFAssertBool(snapshot, @"typesMatch", YES);
    MFAssertBool(snapshot, @"argumentsMatch", YES);
    MFAssertBool(snapshot, @"contract", YES);
}

static void MFTestDirectClassMethodContract(void) {
    NSDictionary<NSString *, id> *snapshot = MFABIContractMetadataSnapshot(
        @"MFSyntheticABISubclass",
        @"directClassValue",
        YES,
        @"MFSyntheticABISubclass",
        @"@16@0:8",
        2,
        @"",
        nil
    );

    MFAssertFixedContractFields(snapshot,
                                @"MFSyntheticABISubclass",
                                @"directClassValue",
                                YES);
    MFAssertBool(snapshot, @"classAvailable", YES);
    MFAssertBool(snapshot, @"methodAvailable", YES);
    MFAssertString(snapshot, @"directOwner", @"MFSyntheticABISubclass");
    MFAssertBool(snapshot, @"ownerMatches", YES);
    MFAssertBool(snapshot, @"typesMatch", YES);
    MFAssertBool(snapshot, @"argumentsMatch", YES);
    MFAssertBool(snapshot, @"contract", YES);
}

static void MFTestMissingMethodFailsClosed(void) {
    NSDictionary<NSString *, id> *snapshot = MFABIContractMetadataSnapshot(
        @"MFSyntheticABISubclass",
        @"missingValue",
        NO,
        @"MFSyntheticABISubclass",
        @"@16@0:8",
        2,
        @"",
        nil
    );

    MFAssertFixedContractFields(snapshot,
                                @"MFSyntheticABISubclass",
                                @"missingValue",
                                NO);
    MFAssertBool(snapshot, @"classAvailable", YES);
    MFAssertBool(snapshot, @"methodAvailable", NO);
    MFAssertString(snapshot, @"directOwner", @"");
    MFAssertBool(snapshot, @"ownerMatches", NO);
    MFAssertString(snapshot, @"types", @"");
    MFAssertBool(snapshot, @"typesMatch", NO);
    assert([snapshot[@"arguments"] unsignedIntegerValue] == 0);
    MFAssertBool(snapshot, @"argumentsMatch", NO);
    MFAssertString(snapshot, @"image", @"");
    MFAssertBool(snapshot, @"imageMatches", YES);
    MFAssertBool(snapshot, @"offsetKnown", NO);
    assert([snapshot[@"offset"] unsignedLongLongValue] == 0);
    MFAssertBool(snapshot, @"offsetRequired", NO);
    MFAssertBool(snapshot, @"offsetMatches", YES);
    MFAssertBool(snapshot, @"contract", NO);
}

static void MFTestMissingClassFailsClosed(void) {
    NSDictionary<NSString *, id> *snapshot = MFABIContractMetadataSnapshot(
        @"MFNoSuchSyntheticABIClass",
        @"missingValue",
        NO,
        @"MFNoSuchSyntheticABIClass",
        @"@16@0:8",
        2,
        @"",
        nil
    );

    MFAssertFixedContractFields(snapshot,
                                @"MFNoSuchSyntheticABIClass",
                                @"missingValue",
                                NO);
    MFAssertBool(snapshot, @"classAvailable", NO);
    MFAssertBool(snapshot, @"methodAvailable", NO);
    MFAssertString(snapshot, @"directOwner", @"");
    MFAssertBool(snapshot, @"ownerMatches", NO);
    MFAssertString(snapshot, @"types", @"");
    MFAssertBool(snapshot, @"typesMatch", NO);
    assert([snapshot[@"arguments"] unsignedIntegerValue] == 0);
    MFAssertBool(snapshot, @"argumentsMatch", NO);
    MFAssertString(snapshot, @"image", @"");
    MFAssertBool(snapshot, @"imageMatches", YES);
    MFAssertBool(snapshot, @"offsetKnown", NO);
    assert([snapshot[@"offset"] unsignedLongLongValue] == 0);
    MFAssertBool(snapshot, @"offsetRequired", NO);
    MFAssertBool(snapshot, @"offsetMatches", YES);
    MFAssertBool(snapshot, @"contract", NO);
}

static void MFTestRequiredExpectationMismatchesFailClosed(void) {
    NSDictionary<NSString *, id> *ownerMismatch =
        MFABIContractMetadataSnapshot(
            @"MFSyntheticABISubclass",
            @"directValue",
            NO,
            @"MFSyntheticABIBase",
            @"@16@0:8",
            2,
            @"",
            nil
        );
    MFAssertBool(ownerMismatch, @"ownerMatches", NO);
    MFAssertBool(ownerMismatch, @"contract", NO);

    NSDictionary<NSString *, id> *typesMismatch =
        MFABIContractMetadataSnapshot(
            @"MFSyntheticABISubclass",
            @"directValue",
            NO,
            @"MFSyntheticABISubclass",
            @"B16@0:8",
            2,
            @"",
            nil
        );
    MFAssertBool(typesMismatch, @"typesMatch", NO);
    MFAssertBool(typesMismatch, @"contract", NO);

    NSDictionary<NSString *, id> *argumentsMismatch =
        MFABIContractMetadataSnapshot(
            @"MFSyntheticABISubclass",
            @"directValue",
            NO,
            @"MFSyntheticABISubclass",
            @"@16@0:8",
            3,
            @"",
            nil
        );
    MFAssertBool(argumentsMismatch, @"argumentsMatch", NO);
    MFAssertBool(argumentsMismatch, @"contract", NO);

    NSDictionary<NSString *, id> *imageMismatch =
        MFABIContractMetadataSnapshot(
            @"MFSyntheticABISubclass",
            @"directValue",
            NO,
            @"MFSyntheticABISubclass",
            @"@16@0:8",
            2,
            @"not-the-host-image",
            nil
        );
    MFAssertBool(imageMismatch, @"imageMatches", NO);
    MFAssertBool(imageMismatch, @"contract", NO);

    NSDictionary<NSString *, id> *baseline = MFABIContractMetadataSnapshot(
        @"MFSyntheticABISubclass",
        @"directValue",
        NO,
        @"MFSyntheticABISubclass",
        @"@16@0:8",
        2,
        @"",
        nil
    );
    NSNumber *wrongOffset = @(
        [baseline[@"offset"] unsignedLongLongValue] + 1
    );
    NSDictionary<NSString *, id> *offsetMismatch =
        MFABIContractMetadataSnapshot(
            @"MFSyntheticABISubclass",
            @"directValue",
            NO,
            @"MFSyntheticABISubclass",
            @"@16@0:8",
            2,
            @"",
            wrongOffset
        );
    MFAssertBool(offsetMismatch, @"offsetRequired", YES);
    MFAssertBool(offsetMismatch, @"offsetMatches", NO);
    MFAssertBool(offsetMismatch, @"contract", NO);
}

static void MFTestOptionalOffsetAndImageMetadata(void) {
    NSDictionary<NSString *, id> *diagnosticSnapshot =
        MFABIContractMetadataSnapshot(
            @"MFSyntheticABISubclass",
            @"directValue",
            NO,
            @"MFSyntheticABISubclass",
            @"@16@0:8",
            2,
            @"",
            nil
        );

    MFAssertBool(diagnosticSnapshot, @"offsetKnown", YES);
    MFAssertBool(diagnosticSnapshot, @"offsetRequired", NO);
    MFAssertBool(diagnosticSnapshot, @"offsetMatches", YES);
    assert([diagnosticSnapshot[@"image"] length] > 0);
    assert([diagnosticSnapshot[@"offset"] unsignedLongLongValue] > 0);

    Method directMethod = class_getInstanceMethod(
        [MFSyntheticABISubclass class],
        @selector(directValue)
    );
    assert(directMethod != NULL);
    const void *implementation = MFSyntheticNormalizedImplementation(
        method_getImplementation(directMethod)
    );
    Dl_info imageInfo = {0};
    assert(implementation != NULL);
    assert(dladdr(implementation, &imageInfo) != 0);
    assert(imageInfo.dli_fname != NULL);
    assert(imageInfo.dli_fbase != NULL);
    uintptr_t implementationAddress = (uintptr_t)implementation;
    uintptr_t imageBaseAddress = (uintptr_t)imageInfo.dli_fbase;
    assert(implementationAddress >= imageBaseAddress);
    NSNumber *relativeOffset = @(
        implementationAddress - imageBaseAddress
    );
    NSString *imageName = [[NSString stringWithUTF8String:imageInfo.dli_fname]
        lastPathComponent];
    assert([diagnosticSnapshot[@"image"] isEqualToString:imageName]);
    assert([diagnosticSnapshot[@"offset"] unsignedLongLongValue] ==
           relativeOffset.unsignedLongLongValue);
    NSDictionary<NSString *, id> *requiredSnapshot =
        MFABIContractMetadataSnapshot(
            @"MFSyntheticABISubclass",
            @"directValue",
            NO,
            @"MFSyntheticABISubclass",
            @"@16@0:8",
            2,
            imageName,
            relativeOffset
        );

    MFAssertBool(requiredSnapshot, @"imageMatches", YES);
    MFAssertBool(requiredSnapshot, @"offsetKnown", YES);
    MFAssertBool(requiredSnapshot, @"offsetRequired", YES);
    MFAssertBool(requiredSnapshot, @"offsetMatches", YES);
    MFAssertBool(requiredSnapshot, @"contract", YES);
}

static void MFTestSentinelGetterIsNeverInvoked(void) {
    MFSyntheticABISentinelInvocationCount = 0;
    NSDictionary<NSString *, id> *snapshot = MFABIContractMetadataSnapshot(
        @"MFSyntheticABISubclass",
        @"sentinelValue",
        NO,
        @"MFSyntheticABIBase",
        @"@16@0:8",
        2,
        @"",
        nil
    );

    MFAssertBool(snapshot, @"contract", YES);
    assert(MFSyntheticABISentinelInvocationCount == 0);
}

int main(void) {
    @autoreleasepool {
        MFTestDirectMethodContract();
        MFTestInheritedMethodContract();
        MFTestClassMethodContract();
        MFTestDirectClassMethodContract();
        MFTestMissingMethodFailsClosed();
        MFTestMissingClassFailsClosed();
        MFTestRequiredExpectationMismatchesFailClosed();
        MFTestOptionalOffsetAndImageMetadata();
        MFTestSentinelGetterIsNeverInvoked();
    }
    puts("MFABIContractMetadataTests passed");
    return 0;
}
