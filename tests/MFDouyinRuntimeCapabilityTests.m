#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>

#import "../QuickReply/App/MFDouyinRuntimeCapability.h"

#include <assert.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSUInteger MFDouyinFixtureInvocationCount = 0;

@interface MFDouyinCapabilityFixture : NSObject
- (id)value;
+ (id)sharedFixture;
@end

@implementation MFDouyinCapabilityFixture
- (id)value {
    MFDouyinFixtureInvocationCount += 1;
    return @"value";
}
+ (id)sharedFixture {
    MFDouyinFixtureInvocationCount += 1;
    return self;
}
@end

@interface MFDouyinCapabilityFixtureSubclass : MFDouyinCapabilityFixture
@end

@implementation MFDouyinCapabilityFixtureSubclass
@end

static const void *MFDouyinTestNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static NSString *MFDouyinTestImageName(Class owner, SEL selector) {
    Method method = class_getInstanceMethod(owner, selector);
    assert(method != NULL);
    IMP implementation = method_getImplementation(method);
    assert(implementation != NULL);
    Dl_info info = {0};
    assert(dladdr(MFDouyinTestNormalizedIMP(implementation), &info) != 0);
    assert(info.dli_fname != NULL);
    return [[NSString stringWithUTF8String:info.dli_fname]
        lastPathComponent];
}

static void MFDouyinTestWrongOffsetIsDiagnosticOnly(void) {
    NSString *image = MFDouyinTestImageName(
        MFDouyinCapabilityFixture.class, @selector(value));
    IMP admitted = NULL;
    NSDictionary<NSString *, id> *decision = nil;
    BOOL resolved = MFDouyinRuntimeCapabilityResolve(
        MFDouyinCapabilityFixture.class,
        @selector(value),
        @"@16@0:8",
        image,
        @(NSUIntegerMax),
        &admitted,
        &decision);
    assert(resolved);
    assert(admitted != NULL);
    assert([decision[@"admitted"] boolValue]);
    assert([decision[@"offsetDiagnosticOnly"] boolValue]);
    assert(![decision[@"offsetMatches"] boolValue]);
    assert(MFDouyinFixtureInvocationCount == 0);
}

static void MFDouyinTestABIMismatchFailsClosed(void) {
    NSString *image = MFDouyinTestImageName(
        MFDouyinCapabilityFixture.class, @selector(value));
    IMP admitted = (IMP)(void *)MFDouyinTestABIMismatchFailsClosed;
    NSDictionary<NSString *, id> *decision = nil;
    BOOL resolved = MFDouyinRuntimeCapabilityResolve(
        MFDouyinCapabilityFixture.class,
        @selector(value),
        @"v16@0:8",
        image,
        @0,
        &admitted,
        &decision);
    assert(!resolved);
    assert(admitted == NULL);
    assert([decision[@"reason"] isEqualToString:@"type-mismatch"]);
    assert(MFDouyinFixtureInvocationCount == 0);
}

static void MFDouyinTestDirectOwnerMismatchFailsClosed(void) {
    NSString *image = MFDouyinTestImageName(
        MFDouyinCapabilityFixture.class, @selector(value));
    IMP admitted = NULL;
    NSDictionary<NSString *, id> *decision = nil;
    BOOL resolved = MFDouyinRuntimeCapabilityResolve(
        MFDouyinCapabilityFixtureSubclass.class,
        @selector(value),
        @"@16@0:8",
        image,
        @0,
        &admitted,
        &decision);
    assert(!resolved);
    assert(admitted == NULL);
    assert([decision[@"reason"]
        isEqualToString:@"owner-identity-mismatch"]);
    assert(MFDouyinFixtureInvocationCount == 0);
}

static void MFDouyinTestImageMismatchFailsClosed(void) {
    IMP admitted = NULL;
    NSDictionary<NSString *, id> *decision = nil;
    BOOL resolved = MFDouyinRuntimeCapabilityResolve(
        MFDouyinCapabilityFixture.class,
        @selector(value),
        @"@16@0:8",
        @"not-the-runtime-image",
        @0,
        &admitted,
        &decision);
    assert(!resolved);
    assert(admitted == NULL);
    assert([decision[@"reason"] isEqualToString:@"image-mismatch"]);
    assert(MFDouyinFixtureInvocationCount == 0);
}

static void MFDouyinTestClassMethodUsesExactMetaOwner(void) {
    Class metaClass = object_getClass(MFDouyinCapabilityFixture.class);
    NSString *image = MFDouyinTestImageName(
        metaClass, @selector(sharedFixture));
    IMP admitted = NULL;
    NSDictionary<NSString *, id> *decision = nil;
    BOOL resolved = MFDouyinRuntimeCapabilityResolve(
        metaClass,
        @selector(sharedFixture),
        @"@16@0:8",
        image,
        @(NSUIntegerMax),
        &admitted,
        &decision);
    assert(resolved);
    assert(admitted != NULL);
    assert([decision[@"classMethod"] boolValue]);
    assert(![decision[@"offsetMatches"] boolValue]);
    assert(MFDouyinFixtureInvocationCount == 0);
}

int main(void) {
    @autoreleasepool {
        MFDouyinTestWrongOffsetIsDiagnosticOnly();
        MFDouyinTestABIMismatchFailsClosed();
        MFDouyinTestDirectOwnerMismatchFailsClosed();
        MFDouyinTestImageMismatchFailsClosed();
        MFDouyinTestClassMethodUsesExactMetaOwner();
    }
    return 0;
}
