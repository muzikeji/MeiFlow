#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>

#import "../QuickReply/Shared/MFABICapabilityResolver.h"

#include <assert.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSUInteger MFSyntheticCapabilitySentinelInvocationCount = 0;

typedef struct {
    BOOL validInput;
    BOOL classAvailable;
    BOOL methodAvailable;
    BOOL expectedOwnerAvailable;
    BOOL ownerIdentityMatches;
    BOOL typesMatch;
    BOOL argumentsMatch;
    IMP directImplementation;
    IMP dispatchImplementation;
    BOOL imageResolved;
    BOOL imageMatches;
} MFABICapabilityDecisionInputs;

extern NSDictionary<NSString *, id> *
MFABICapabilityResolverTestDecisionSnapshot(
    MFABICapabilityDecisionInputs inputs
);

@interface MFSyntheticCapabilityBase : NSObject

- (id)inheritedValue;
- (id)sentinelValue;
+ (id)classValue;

@end

@implementation MFSyntheticCapabilityBase

- (id)inheritedValue {
    return @"base";
}

- (id)sentinelValue {
    MFSyntheticCapabilitySentinelInvocationCount += 1;
    return @"sentinel";
}

+ (id)classValue {
    return @"class";
}

@end

@interface MFSyntheticCapabilitySubclass : MFSyntheticCapabilityBase

- (id)directValue;
+ (id)directClassValue;

@end

@implementation MFSyntheticCapabilitySubclass

- (id)directValue {
    return @"subclass";
}

+ (id)directClassValue {
    return @"subclass-class";
}

@end

static const void *MFHostNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static NSString *MFHostImageNameForMethod(Class cls, SEL selector) {
    Method method = class_getInstanceMethod(cls, selector);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    Dl_info info = {0};
    assert(implementation != NULL);
    assert(dladdr(MFHostNormalizedIMP(implementation), &info) != 0);
    assert(info.dli_fname != NULL);
    return [[NSString stringWithUTF8String:info.dli_fname]
        lastPathComponent];
}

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

static void MFAssertSnapshotSchema(NSDictionary<NSString *, id> *snapshot,
                                   NSString *className,
                                   NSString *selectorName,
                                   BOOL classMethod) {
    NSSet *expectedKeys = [NSSet setWithArray:@[
        @"class", @"classMethod", @"classAvailable", @"selector",
        @"methodAvailable", @"expectedOwner", @"directOwner",
        @"ownerNameMatches", @"ownerIdentityMatches",
        @"expectedTypes", @"types", @"typesMatch",
        @"expectedArguments", @"arguments", @"argumentsMatch",
        @"expectedImage", @"image", @"imagePolicy", @"imageResolved",
        @"imageMatches", @"directImplementationPresent",
        @"dispatchImplementationPresent", @"directDispatchMatches",
        @"diagnosticExpectedOffsetPresent", @"diagnosticExpectedOffset",
        @"offsetKnown", @"offset", @"offsetMatches",
        @"offsetDiagnosticOnly", @"admitted", @"reason",
        @"metadataOnly", @"privateInvocation", @"receiverRead",
        @"objectValueRead"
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
    MFAssertBool(snapshot, @"offsetDiagnosticOnly", YES);
}

static NSDictionary<NSString *, id> *MFResolve(
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwner,
    NSString *expectedTypes,
    NSUInteger expectedArguments,
    NSString *expectedImage,
    MFABICapabilityImagePolicy imagePolicy,
    NSNumber *diagnosticExpectedOffset) {
    return MFABICapabilityResolve(
        @"MFSyntheticCapabilitySubclass", selectorName, classMethod,
        expectedOwner, expectedTypes, expectedArguments, expectedImage,
        imagePolicy, diagnosticExpectedOffset, NULL);
}

static void MFTestDirectMethodAdmissionAndDiagnosticOffset(void) {
    NSString *hostImageName = MFHostImageNameForMethod(
        MFSyntheticCapabilitySubclass.class, @selector(directValue));
    NSDictionary *snapshot = MFResolve(
        @"directValue", NO, @"MFSyntheticCapabilitySubclass", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil);
    MFAssertSnapshotSchema(snapshot, @"MFSyntheticCapabilitySubclass",
                           @"directValue", NO);
    MFAssertBool(snapshot, @"classAvailable", YES);
    MFAssertBool(snapshot, @"methodAvailable", YES);
    MFAssertString(snapshot, @"expectedOwner", @"MFSyntheticCapabilitySubclass");
    MFAssertString(snapshot, @"directOwner", @"MFSyntheticCapabilitySubclass");
    MFAssertBool(snapshot, @"ownerNameMatches", YES);
    MFAssertBool(snapshot, @"ownerIdentityMatches", YES);
    MFAssertBool(snapshot, @"typesMatch", YES);
    MFAssertBool(snapshot, @"argumentsMatch", YES);
    MFAssertBool(snapshot, @"imageResolved", YES);
    MFAssertBool(snapshot, @"imageMatches", YES);
    MFAssertBool(snapshot, @"directImplementationPresent", YES);
    MFAssertBool(snapshot, @"dispatchImplementationPresent", YES);
    MFAssertBool(snapshot, @"directDispatchMatches", YES);
    MFAssertBool(snapshot, @"diagnosticExpectedOffsetPresent", NO);
    MFAssertBool(snapshot, @"offsetMatches", YES);
    MFAssertBool(snapshot, @"admitted", YES);
    MFAssertString(snapshot, @"reason", @"admitted");

    NSDictionary *wrongOffset = MFABICapabilityResolve(
        @"MFSyntheticCapabilitySubclass", @"directValue", NO,
        @"MFSyntheticCapabilitySubclass", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, @0, NULL);
    MFAssertSnapshotSchema(wrongOffset, @"MFSyntheticCapabilitySubclass",
                           @"directValue", NO);
    assert([wrongOffset[@"admitted"] boolValue]);
    assert(![wrongOffset[@"offsetMatches"] boolValue]);
    assert([wrongOffset[@"offsetDiagnosticOnly"] boolValue]);
}

static void MFTestInheritedAndClassMethods(void) {
    NSString *hostImageName = MFHostImageNameForMethod(
        MFSyntheticCapabilitySubclass.class, @selector(inheritedValue));
    NSDictionary *inherited = MFResolve(
        @"inheritedValue", NO, @"MFSyntheticCapabilityBase", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil);
    MFAssertSnapshotSchema(inherited, @"MFSyntheticCapabilitySubclass",
                           @"inheritedValue", NO);
    MFAssertString(inherited, @"directOwner", @"MFSyntheticCapabilityBase");
    MFAssertBool(inherited, @"ownerIdentityMatches", YES);
    MFAssertBool(inherited, @"admitted", YES);

    NSDictionary *classMethod = MFResolve(
        @"classValue", YES, @"MFSyntheticCapabilityBase", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil);
    MFAssertSnapshotSchema(classMethod, @"MFSyntheticCapabilitySubclass",
                           @"classValue", YES);
    MFAssertString(classMethod, @"directOwner", @"MFSyntheticCapabilityBase");
    MFAssertBool(classMethod, @"ownerIdentityMatches", YES);
    MFAssertBool(classMethod, @"admitted", YES);
}

static void MFTestEmbeddedNULExpectedTypesFailClosed(void) {
    NSString *hostImageName = MFHostImageNameForMethod(
        MFSyntheticCapabilitySubclass.class, @selector(directValue));
    NSDictionary *embeddedNULTypes = MFResolve(
        @"directValue", NO, @"MFSyntheticCapabilitySubclass",
        @"@16@0:8\0suffix", 2, hostImageName,
        MFABICapabilityImagePolicyExact, nil);
    MFAssertBool(embeddedNULTypes, @"admitted", NO);
    MFAssertString(embeddedNULTypes, @"reason", @"type-mismatch");
}

static void MFTestStableFailuresAndNoInvocation(void) {
    NSString *hostImageName = MFHostImageNameForMethod(
        MFSyntheticCapabilitySubclass.class, @selector(directValue));
    NSDictionary *ownerMismatch = MFResolve(
        @"directValue", NO, @"MFSyntheticCapabilityBase", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil);
    NSDictionary *typesMismatch = MFResolve(
        @"directValue", NO, @"MFSyntheticCapabilitySubclass", @"v16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil);
    NSDictionary *argsMismatch = MFResolve(
        @"directValue", NO, @"MFSyntheticCapabilitySubclass", @"@16@0:8", 3,
        hostImageName, MFABICapabilityImagePolicyExact, nil);
    NSDictionary *imageMismatch = MFResolve(
        @"directValue", NO, @"MFSyntheticCapabilitySubclass", @"@16@0:8", 2,
        @"different-image", MFABICapabilityImagePolicyExact, nil);
    NSDictionary *missing = MFResolve(
        @"missingValue", NO, @"MFSyntheticCapabilitySubclass", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil);
    NSDictionary *missingOwner = MFResolve(
        @"directValue", NO, @"MFNoSuchCapabilityOwner", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil);

    MFAssertString(ownerMismatch, @"reason", @"owner-identity-mismatch");
    MFAssertString(typesMismatch, @"reason", @"type-mismatch");
    MFAssertString(argsMismatch, @"reason", @"argument-mismatch");
    MFAssertString(imageMismatch, @"reason", @"image-mismatch");
    MFAssertString(missing, @"reason", @"selector-unavailable");
    MFAssertString(missingOwner, @"reason", @"expected-owner-unavailable");

    NSString *sentinelImage = MFHostImageNameForMethod(
        MFSyntheticCapabilitySubclass.class, @selector(sentinelValue));
    NSDictionary *sentinel = MFResolve(
        @"sentinelValue", NO, @"MFSyntheticCapabilityBase", @"@16@0:8", 2,
        sentinelImage, MFABICapabilityImagePolicyExact, nil);
    MFAssertBool(sentinel, @"admitted", YES);
    assert(MFSyntheticCapabilitySentinelInvocationCount == 0);
}

static void MFTestImageSnapshotUsesBasenameOnly(void) {
    NSString *hostImageName = MFHostImageNameForMethod(
        MFSyntheticCapabilitySubclass.class, @selector(directValue));
    NSDictionary *snapshot = MFResolve(
        @"directValue", NO, @"MFSyntheticCapabilitySubclass", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil);
    MFAssertString(snapshot, @"image", hostImageName);
    assert([snapshot[@"image"] rangeOfString:@"/"].location == NSNotFound);
    assert([snapshot[@"image"] rangeOfString:@"\\\\"].location == NSNotFound);
}

static void MFTestAdmittedImplementationOutIsExactDirectIMP(void) {
    NSString *hostImageName = MFHostImageNameForMethod(
        MFSyntheticCapabilitySubclass.class, @selector(directValue));
    IMP admitted = NULL;
    NSDictionary *snapshot = MFABICapabilityResolve(
        @"MFSyntheticCapabilitySubclass", @"directValue", NO,
        @"MFSyntheticCapabilitySubclass", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil, &admitted);
    MFAssertBool(snapshot, @"admitted", YES);
    Method directMethod = class_getInstanceMethod(
        MFSyntheticCapabilitySubclass.class, @selector(directValue));
    assert(directMethod != NULL);
    IMP directImplementation = method_getImplementation(directMethod);
    assert(directImplementation != NULL);
    assert(MFHostNormalizedIMP(admitted) ==
        MFHostNormalizedIMP(directImplementation));

    admitted = (IMP)(void *)MFTestAdmittedImplementationOutIsExactDirectIMP;
    NSDictionary *rejected = MFABICapabilityResolve(
        @"MFSyntheticCapabilitySubclass", @"directValue", NO,
        @"MFSyntheticCapabilityBase", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil, &admitted);
    MFAssertBool(rejected, @"admitted", NO);
    assert(admitted == NULL);
}

static void MFTestImagePolicies(void) {
    assert(MFABICapabilityImageNameMatchesPolicy(
        @"GMLite-90786a3f84f28c65-MiYou.dylib",
        @"GMLite-<16hex>-MiYou.dylib",
        MFABICapabilityImagePolicyWeChatMiYou));
    assert(!MFABICapabilityImageNameMatchesPolicy(
        @"GMLite-../../MiYou.dylib", @"GMLite-<16hex>-MiYou.dylib",
        MFABICapabilityImagePolicyWeChatMiYou));
    assert(!MFABICapabilityImageNameMatchesPolicy(
        @"Other-90786a3f84f28c65-MiYou.dylib",
        @"GMLite-<16hex>-MiYou.dylib",
        MFABICapabilityImagePolicyWeChatMiYou));
    assert(!MFABICapabilityImageNameMatchesPolicy(
        @"GMLite-90786a3f84f28c6-MiYou.dylib",
        @"GMLite-<16hex>-MiYou.dylib",
        MFABICapabilityImagePolicyWeChatMiYou));
    assert(MFABICapabilityImageNameMatchesPolicy(
        @"exact", @"exact", MFABICapabilityImagePolicyExact));
}

static id MFSyntheticCapabilityDistinctDispatchImplementation(id object,
                                                               SEL selector) {
    (void)object;
    (void)selector;
    return @"distinct-dispatch";
}

static MFABICapabilityDecisionInputs MFAdmittedDecisionInputs(void) {
    Method directMethod = class_getInstanceMethod(
        MFSyntheticCapabilitySubclass.class, @selector(directValue));
    assert(directMethod != NULL);
    IMP directImplementation = method_getImplementation(directMethod);
    assert(directImplementation != NULL);
    return (MFABICapabilityDecisionInputs){
        .validInput = YES,
        .classAvailable = YES,
        .methodAvailable = YES,
        .expectedOwnerAvailable = YES,
        .ownerIdentityMatches = YES,
        .typesMatch = YES,
        .argumentsMatch = YES,
        .directImplementation = directImplementation,
        .dispatchImplementation = directImplementation,
        .imageResolved = YES,
        .imageMatches = YES,
    };
}

static void MFTestFailureOrderingForUnavailableImplementationDispatchAndImage(void) {
    NSString *hostImageName = MFHostImageNameForMethod(
        MFSyntheticCapabilitySubclass.class, @selector(directValue));
    NSDictionary *invalidInput = MFABICapabilityResolve(
        @"", @"directValue", NO, @"MFSyntheticCapabilitySubclass", @"@16@0:8", 2,
        hostImageName, MFABICapabilityImagePolicyExact, nil, NULL);
    MFAssertString(invalidInput, @"reason", @"invalid-input");
    MFAssertBool(invalidInput, @"admitted", NO);

    NSDictionary *classUnavailable = MFABICapabilityResolve(
        @"MFNoSuchCapabilityClass", @"directValue", NO,
        @"MFSyntheticCapabilitySubclass", @"@16@0:8", 2, hostImageName,
        MFABICapabilityImagePolicyExact, nil, NULL);
    MFAssertString(classUnavailable, @"reason", @"class-unavailable");
    MFAssertBool(classUnavailable, @"admitted", NO);

    MFABICapabilityDecisionInputs implementationUnavailable =
        MFAdmittedDecisionInputs();
    implementationUnavailable.directImplementation = NULL;
    implementationUnavailable.imageResolved = NO;
    NSDictionary *implementationDecision =
        MFABICapabilityResolverTestDecisionSnapshot(implementationUnavailable);
    MFAssertString(implementationDecision, @"reason", @"implementation-unavailable");
    MFAssertBool(implementationDecision, @"admitted", NO);

    MFABICapabilityDecisionInputs dispatchMismatch = MFAdmittedDecisionInputs();
    dispatchMismatch.dispatchImplementation =
        (IMP)(void *)MFSyntheticCapabilityDistinctDispatchImplementation;
    dispatchMismatch.imageResolved = NO;
    NSDictionary *dispatchDecision =
        MFABICapabilityResolverTestDecisionSnapshot(dispatchMismatch);
    MFAssertString(dispatchDecision, @"reason", @"dispatch-mismatch");
    MFAssertBool(dispatchDecision, @"admitted", NO);

    MFABICapabilityDecisionInputs imageUnresolved = MFAdmittedDecisionInputs();
    imageUnresolved.imageResolved = NO;
    NSDictionary *imageDecision =
        MFABICapabilityResolverTestDecisionSnapshot(imageUnresolved);
    MFAssertString(imageDecision, @"reason", @"image-unresolved");
    MFAssertBool(imageDecision, @"admitted", NO);
}

int main(void) {
    @autoreleasepool {
        MFTestDirectMethodAdmissionAndDiagnosticOffset();
        MFTestInheritedAndClassMethods();
        MFTestEmbeddedNULExpectedTypesFailClosed();
        MFTestStableFailuresAndNoInvocation();
        MFTestImageSnapshotUsesBasenameOnly();
        MFTestAdmittedImplementationOutIsExactDirectIMP();
        MFTestImagePolicies();
        MFTestFailureOrderingForUnavailableImplementationDispatchAndImage();
    }
    return 0;
}
