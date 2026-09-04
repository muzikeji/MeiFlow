#import "MFQQAIOFactoryPassiveProbe.h"

#import "MFABICapabilityResolver.h"
#import "MFQQCallerStreamingRange.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <math.h>
#import <stdatomic.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old);
#endif

typedef id (*MFQQAIOFactoryOneObjectIMP)(id, SEL, id);
typedef id (*MFQQAIOFactoryTwoObjectIMP)(id, SEL, id, id);
typedef id (*MFQQAIOFactoryThreeObjectIMP)(id, SEL, id, id, id);
typedef id (*MFQQAIOFactoryFourObjectIMP)(id, SEL, id, id, id, id);
typedef void (*MFQQAIOFactoryAsyncIMP)(id, SEL, id, id, id, id);
typedef void (*MFQQAIOOpenTwoObjectIMP)(Class, SEL, id, id);

static MFQQAIOFactoryOneObjectIMP MFQQAIOFactoryOriginalOne;
static MFQQAIOFactoryTwoObjectIMP MFQQAIOFactoryOriginalTwo;
static MFQQAIOFactoryThreeObjectIMP MFQQAIOFactoryOriginalThree;
static MFQQAIOFactoryFourObjectIMP MFQQAIOFactoryOriginalFour;
static MFQQAIOFactoryAsyncIMP MFQQAIOFactoryOriginalAsync;
static MFQQAIOOpenTwoObjectIMP MFQQAIOOpenOriginalQOpen;
static MFQQAIOOpenTwoObjectIMP MFQQAIOOpenOriginalEnter;
static NSUInteger const MFQQAIOFactoryMaximumCallerFrameCount = 12;
static NSUInteger const MFQQAIOCallerOwnershipMaximumClassCount = 200000;
static NSUInteger const MFQQAIOCallerOwnershipMaximumCandidateLogCount = 8;
static _Atomic(BOOL) MFQQAIOFactoryCallerStackCaptured = NO;
static _Atomic(BOOL) MFQQAIOFactoryAsyncCallerCaptured = NO;

#define MFQQAIOFactoryImmediateCallerReturnAddress() \
    __builtin_extract_return_addr(__builtin_return_address(0))

static const void *MFQQAIOFactoryNormalizedReturnAddress(
    uintptr_t returnAddress
) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)returnAddress,
                         ptrauth_key_return_address);
#else
    return (const void *)returnAddress;
#endif
}

static void MFQQAIOFactoryLogCallerStackOnce(NSString *candidate) {
    if (atomic_exchange_explicit(&MFQQAIOFactoryCallerStackCaptured,
                                 YES,
                                 memory_order_relaxed)) {
        return;
    }
    NSArray<NSNumber *> *returnAddresses =
        NSThread.callStackReturnAddresses;
    NSUInteger frameCount = MIN(returnAddresses.count,
        MFQQAIOFactoryMaximumCallerFrameCount);
    for (NSUInteger index = 0; index < frameCount; index += 1) {
        const void *address = MFQQAIOFactoryNormalizedReturnAddress(
            returnAddresses[index].unsignedLongLongValue);
        Dl_info info = {0};
        BOOL resolved = address != NULL &&
            dladdr(address, &info) != 0 &&
            info.dli_fname != NULL &&
            info.dli_fbase != NULL &&
            (uintptr_t)address >= (uintptr_t)info.dli_fbase;
        NSString *imageName = @"";
        NSString *symbolName = @"";
        uintptr_t imageOffset = 0;
        uintptr_t symbolOffset = 0;
        if (resolved) {
            NSString *imagePath = [NSString stringWithUTF8String:
                info.dli_fname];
            imageName = imagePath.lastPathComponent ?: @"";
            imageOffset = (uintptr_t)address -
                (uintptr_t)info.dli_fbase;
            if (info.dli_sname != NULL) {
                symbolName = [NSString stringWithUTF8String:
                    info.dli_sname] ?: @"";
            }
            if (info.dli_saddr != NULL &&
                (uintptr_t)address >= (uintptr_t)info.dli_saddr) {
                symbolOffset = (uintptr_t)address -
                    (uintptr_t)info.dli_saddr;
            }
        }
        NSLog(@"[MeiFlow] qq-aio-factory-passive event=caller-stack-frame candidate=%@ index=%lu capturedFrames=%lu availableFrames=%lu resolved=%d image=%@ imageOffset=0x%llx symbol=%@ symbolOffset=0x%llx callerStackCaptured=1 bounded=1 maxFrames=12 absoluteAddressLogged=0 argumentsLogged=0 identityLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
              candidate,
              (unsigned long)index,
              (unsigned long)frameCount,
              (unsigned long)returnAddresses.count,
              resolved,
              imageName,
              (unsigned long long)imageOffset,
              symbolName,
              (unsigned long long)symbolOffset);
    }
    NSLog(@"[MeiFlow] qq-aio-factory-passive event=caller-stack-complete candidate=%@ capturedFrames=%lu availableFrames=%lu callerStackCaptured=1 bounded=1 maxFrames=12 absoluteAddressLogged=0 argumentsLogged=0 identityLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          candidate,
          (unsigned long)frameCount,
          (unsigned long)returnAddresses.count);
}

static void MFQQAIOFactoryLogAsyncCallerOnce(void *callerReturnAddress) {
    if (atomic_exchange_explicit(&MFQQAIOFactoryAsyncCallerCaptured,
                                 YES,
                                 memory_order_relaxed)) {
        return;
    }
    const void *address = MFQQAIOFactoryNormalizedReturnAddress(
        (uintptr_t)callerReturnAddress);
    Dl_info info = {0};
    BOOL resolved = address != NULL &&
        dladdr(address, &info) != 0 &&
        info.dli_fname != NULL &&
        info.dli_fbase != NULL &&
        (uintptr_t)address >= (uintptr_t)info.dli_fbase;
    NSString *imageName = @"";
    uint64_t callerReturnOffset = 0;
    if (resolved) {
        NSString *imagePath = [NSString stringWithUTF8String:info.dli_fname];
        imageName = imagePath.lastPathComponent ?: @"";
        callerReturnOffset = (uint64_t)((uintptr_t)address -
            (uintptr_t)info.dli_fbase);
    }
    BOOL callerCandidateOffsetValid = callerReturnOffset >= 4;
    uint64_t callerCandidateCallOffset = callerCandidateOffsetValid ?
        callerReturnOffset - 4 : 0;
    NSLog(@"[MeiFlow] qq-aio-factory-passive event=async-caller candidate=factory-async resolved=%d callerImage=%@ callerReturnOffset=0x%llx callerCandidateCallOffset=0x%llx callerCandidateOffsetValid=%d asyncCallerCaptured=1 immediateOnly=1 bounded=1 absoluteAddressLogged=0 argumentsLogged=0 identityLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          resolved,
          imageName,
          (unsigned long long)callerReturnOffset,
          (unsigned long long)callerCandidateCallOffset,
          callerCandidateOffsetValid);
}

static const void *MFQQAIOFactoryNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFQQAIOFactoryIMPEqual(IMP left, IMP right) {
    return left != NULL && right != NULL &&
        MFQQAIOFactoryNormalizedIMP(left) ==
            MFQQAIOFactoryNormalizedIMP(right);
}

typedef struct {
    uintptr_t methodStart;
    uintptr_t ownerToken;
    uintptr_t selectorNameToken;
    uint8_t classMethod;
} MFQQAIOCallerMethodCandidate;

@interface MFQQAIOCallerTarget : NSObject
@property (nonatomic, copy) NSString *candidate;
@property (nonatomic, copy) NSString *imagePath;
@property (nonatomic, assign) uintptr_t imageBase;
@property (nonatomic, assign) uintptr_t callerReturnAddress;
@property (nonatomic, assign) uintptr_t callerCallAddress;
@property (nonatomic, assign) BOOL positiveControlExpected;
@property (nonatomic, assign) BOOL positiveControlMatched;
@property (nonatomic, assign) MFQQCallerStreamingRange range;
@property (nonatomic, strong) NSMutableData *nearestCandidates;
@end

@implementation MFQQAIOCallerTarget
@end

typedef NS_ENUM(NSUInteger, MFQQAIOCallerStreamFailure) {
    MFQQAIOCallerStreamFailureNone = 0,
    MFQQAIOCallerStreamFailureTargetMismatch,
    MFQQAIOCallerStreamFailureClassListUnavailable,
    MFQQAIOCallerStreamFailureClassCountZero,
    MFQQAIOCallerStreamFailureClassLimit,
    MFQQAIOCallerStreamFailureNoImageMethods,
    MFQQAIOCallerStreamFailureTargetUnbounded,
    MFQQAIOCallerStreamFailurePositiveControlMismatch,
};

static NSString *MFQQAIOCallerStreamFailureName(
    MFQQAIOCallerStreamFailure failure
) {
    switch (failure) {
        case MFQQAIOCallerStreamFailureNone:
            return @"none";
        case MFQQAIOCallerStreamFailureTargetMismatch:
            return @"target-mismatch";
        case MFQQAIOCallerStreamFailureClassListUnavailable:
            return @"class-list-unavailable";
        case MFQQAIOCallerStreamFailureClassCountZero:
            return @"class-count-zero";
        case MFQQAIOCallerStreamFailureClassLimit:
            return @"class-limit";
        case MFQQAIOCallerStreamFailureNoImageMethods:
            return @"no-image-methods";
        case MFQQAIOCallerStreamFailureTargetUnbounded:
            return @"target-unbounded";
        case MFQQAIOCallerStreamFailurePositiveControlMismatch:
            return @"positive-control-mismatch";
    }
    return @"unknown";
}

static BOOL MFQQAIOCallerMethodIsPositiveControl(
    Class owner,
    SEL selector,
    BOOL classMethod
) {
    return !classMethod &&
        [NSStringFromClass(owner) isEqualToString:
            @"QQNTAIOGenerateService"] &&
        selector == NSSelectorFromString(
            @"createChatViewController:title:param:");
}

static void MFQQAIOConsiderCallerMethod(
    MFQQAIOCallerTarget *target,
    Class owner,
    SEL selector,
    BOOL classMethod,
    uintptr_t methodStart
) {
    MFQQCallerStreamingRange range = target.range;
    MFQQCallerStreamingRangeUpdate update =
        MFQQCallerStreamingRangeConsider(&range, methodStart);
    target.range = range;
    if (update == MFQQCallerStreamingRangeUpdateNearestChanged) {
        [target.nearestCandidates setLength:0];
        target.positiveControlMatched =
            target.positiveControlExpected &&
            MFQQAIOCallerMethodIsPositiveControl(
                owner, selector, classMethod);
    } else if (update == MFQQCallerStreamingRangeUpdateNearestAlias &&
               target.positiveControlExpected &&
               MFQQAIOCallerMethodIsPositiveControl(
                   owner, selector, classMethod)) {
        target.positiveControlMatched = YES;
    }
    if (update != MFQQCallerStreamingRangeUpdateNearestChanged &&
        update != MFQQCallerStreamingRangeUpdateNearestAlias) {
        return;
    }
    NSUInteger retainedCount = target.nearestCandidates.length /
        sizeof(MFQQAIOCallerMethodCandidate);
    if (retainedCount >=
        MFQQAIOCallerOwnershipMaximumCandidateLogCount) {
        return;
    }
    MFQQAIOCallerMethodCandidate entry = {
        .methodStart = methodStart,
        .ownerToken = (uintptr_t)(__bridge const void *)owner,
        .selectorNameToken = (uintptr_t)(const void *)sel_getName(selector),
        .classMethod = classMethod,
    };
    [target.nearestCandidates appendBytes:&entry length:sizeof(entry)];
}

static void MFQQAIOStreamCallerMethodList(
    Class owner,
    Class methodClass,
    BOOL classMethod,
    const char *imagePath,
    NSArray<MFQQAIOCallerTarget *> *targets,
    NSUInteger *methodCount,
    NSUInteger *imageMethodCount
) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(methodClass, &count);
    for (unsigned int index = 0; index < count; index += 1) {
        *methodCount += 1;
        Method method = methods[index];
        IMP implementation = method_getImplementation(method);
        const void *normalized = MFQQAIOFactoryNormalizedIMP(
            implementation);
        Dl_info info = {0};
        BOOL sameImage = normalized != NULL &&
            dladdr(normalized, &info) != 0 &&
            info.dli_fname != NULL && imagePath != NULL &&
            strcmp(info.dli_fname, imagePath) == 0;
        if (!sameImage) {
            continue;
        }
        *imageMethodCount += 1;
        SEL selector = method_getName(method);
        for (MFQQAIOCallerTarget *target in targets) {
            MFQQAIOConsiderCallerMethod(
                target, owner, selector, classMethod,
                (uintptr_t)normalized);
        }
    }
    free(methods);
}

static NSUInteger MFQQAIOConsiderKnownOriginalFactoryMethods(
    NSArray<MFQQAIOCallerTarget *> *targets,
    const char *imagePath
) {
    Class owner = NSClassFromString(@"QQNTAIOGenerateService");
    struct {
        __unsafe_unretained NSString *selectorName;
        IMP implementation;
    } descriptors[] = {
        {@"createChatViewController:", (IMP)MFQQAIOFactoryOriginalOne},
        {@"createChatViewController:title:",
         (IMP)MFQQAIOFactoryOriginalTwo},
        {@"createChatViewController:title:param:",
         (IMP)MFQQAIOFactoryOriginalThree},
        {@"createChatViewController:ntContact:title:param:",
         (IMP)MFQQAIOFactoryOriginalFour},
        {@"createChatViewControllerAsyncWithContact:title:param:completion:",
         (IMP)MFQQAIOFactoryOriginalAsync},
    };
    NSUInteger admitted = 0;
    for (NSUInteger index = 0;
         index < sizeof(descriptors) / sizeof(descriptors[0]);
         index += 1) {
        const void *normalized = MFQQAIOFactoryNormalizedIMP(
            descriptors[index].implementation);
        Dl_info info = {0};
        BOOL sameImage = owner != Nil && normalized != NULL &&
            dladdr(normalized, &info) != 0 &&
            info.dli_fname != NULL && imagePath != NULL &&
            strcmp(info.dli_fname, imagePath) == 0;
        if (!sameImage) {
            continue;
        }
        admitted += 1;
        SEL selector = NSSelectorFromString(descriptors[index].selectorName);
        for (MFQQAIOCallerTarget *target in targets) {
            MFQQAIOConsiderCallerMethod(
                target, owner, selector, NO, (uintptr_t)normalized);
        }
    }
    return admitted;
}

static IMP MFQQAIOFactoryResolve(NSString *owner,
                                 NSString *selector,
                                 BOOL classMethod,
                                 NSString *types,
                                 NSUInteger arguments,
                                 NSUInteger diagnosticOffset) {
    IMP implementation = NULL;
    (void)MFABICapabilityResolve(
        owner, selector, classMethod, owner, types, arguments, @"QQ",
        MFABICapabilityImagePolicyExact, @(diagnosticOffset),
        &implementation);
    return implementation;
}

@interface MFQQAIOFactoryPassiveProbe ()
@property (nonatomic, assign) BOOL installAttempted;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFQQAIOCallerTarget *>
        *callerOwnershipTargets;
@property (nonatomic, assign) BOOL callerOwnershipResolutionScheduled;
@property (nonatomic, assign) uint64_t sequence;
@property (nonatomic, copy, nullable) NSString *pendingCandidate;
@property (nonatomic, assign) uint64_t pendingSequence;
@property (nonatomic, strong, nullable) NSDate *pendingExpiration;
- (uint64_t)noteInvocation:(NSString *)candidate arguments:(NSArray *)arguments;
- (void)noteResult:(NSString *)candidate
           sequence:(uint64_t)sequence
             result:(nullable id)result
              async:(BOOL)async;
- (void)noteImmediateCallerOwnershipForCandidate:(NSString *)candidate
                                    returnAddress:(void *)returnAddress;
- (void)scheduleCallerOwnershipResolutionIfReady;
@end

static NSArray<NSString *> *MFQQAIOArgumentClasses(NSArray *arguments) {
    NSMutableArray<NSString *> *classes = [NSMutableArray array];
    for (id argument in arguments) {
        [classes addObject:argument == NSNull.null ? @"" :
            NSStringFromClass([argument class])];
    }
    return classes;
}

static id MFQQAIOFactoryHookOne(id receiver, SEL selector, id first) {
    MFQQAIOFactoryPassiveProbe *probe =
        [MFQQAIOFactoryPassiveProbe sharedProbe];
    uint64_t sequence = [probe noteInvocation:@"factory-one"
                                    arguments:@[first ?: NSNull.null]];
    id result = MFQQAIOFactoryOriginalOne == NULL ? nil :
        MFQQAIOFactoryOriginalOne(receiver, selector, first);
    [probe noteResult:@"factory-one" sequence:sequence result:result async:NO];
    return result;
}

static id MFQQAIOFactoryHookTwo(id receiver, SEL selector,
                                id first, id second) {
    MFQQAIOFactoryPassiveProbe *probe =
        [MFQQAIOFactoryPassiveProbe sharedProbe];
    uint64_t sequence = [probe noteInvocation:@"factory-title"
        arguments:@[first ?: NSNull.null, second ?: NSNull.null]];
    id result = MFQQAIOFactoryOriginalTwo == NULL ? nil :
        MFQQAIOFactoryOriginalTwo(receiver, selector, first, second);
    [probe noteResult:@"factory-title" sequence:sequence result:result async:NO];
    return result;
}

static id MFQQAIOFactoryHookThree(id receiver, SEL selector,
                                  id first, id second, id third) {
    MFQQAIOFactoryPassiveProbe *probe =
        [MFQQAIOFactoryPassiveProbe sharedProbe];
    void *callerReturnAddress =
        MFQQAIOFactoryImmediateCallerReturnAddress();
    BOOL ntaioContactPresent = first != nil;
    BOOL titlePresent = second != nil;
    BOOL titleNonempty = [second isKindOfClass:NSString.class] &&
        [(NSString *)second length] > 0;
    BOOL extParameterPresent = third != nil;
    NSLog(@"[MeiFlow] qq-aio-factory-passive event=native-input candidate=factory-title-param ntaioContactPresent=%d ntaioContactClass=%@ ocContactPresent=0 titlePresent=%d titleClass=%@ titleNonempty=%d extParameterPresent=%d extParameterClass=%@ valueLogged=0 identityLogged=0 argumentsLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          ntaioContactPresent,
          first == nil ? @"" : NSStringFromClass([first class]),
          titlePresent,
          second == nil ? @"" : NSStringFromClass([second class]),
          titleNonempty, extParameterPresent,
          third == nil ? @"" : NSStringFromClass([third class]));
    [probe noteImmediateCallerOwnershipForCandidate:@"factory-title-param"
                                      returnAddress:callerReturnAddress];
    uint64_t sequence = [probe noteInvocation:@"factory-title-param"
        arguments:@[first ?: NSNull.null, second ?: NSNull.null,
                    third ?: NSNull.null]];
    @try {
        MFQQAIOFactoryLogCallerStackOnce(@"factory-title-param");
    } @catch (__unused NSException *exception) {
        NSLog(@"[MeiFlow] qq-aio-factory-passive event=caller-stack-failed candidate=factory-title-param callerStackCaptured=0 bounded=1 maxFrames=12 absoluteAddressLogged=0 argumentsLogged=0 identityLogged=0 selectorInvokedByProbe=0 navigationMutated=0");
    }
    id result = MFQQAIOFactoryOriginalThree == NULL ? nil :
        MFQQAIOFactoryOriginalThree(
            receiver, selector, first, second, third);
    [probe noteResult:@"factory-title-param" sequence:sequence
               result:result async:NO];
    return result;
}

static id MFQQAIOFactoryHookFour(id receiver, SEL selector,
                                 id first, id ntContact, id title, id param) {
    MFQQAIOFactoryPassiveProbe *probe =
        [MFQQAIOFactoryPassiveProbe sharedProbe];
    void *callerReturnAddress =
        MFQQAIOFactoryImmediateCallerReturnAddress();
    BOOL ntaioContactPresent = first != nil;
    BOOL ocContactPresent = ntContact != nil;
    BOOL titlePresent = title != nil;
    BOOL titleNonempty = [title isKindOfClass:NSString.class] &&
        [(NSString *)title length] > 0;
    BOOL extParameterPresent = param != nil;
    NSLog(@"[MeiFlow] qq-aio-factory-passive event=native-input candidate=factory-contact-title-param ntaioContactPresent=%d ntaioContactClass=%@ ocContactPresent=%d ocContactClass=%@ titlePresent=%d titleClass=%@ titleNonempty=%d extParameterPresent=%d extParameterClass=%@ valueLogged=0 identityLogged=0 argumentsLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          ntaioContactPresent,
          first == nil ? @"" : NSStringFromClass([first class]),
          ocContactPresent,
          ntContact == nil ? @"" : NSStringFromClass([ntContact class]),
          titlePresent,
          title == nil ? @"" : NSStringFromClass([title class]),
          titleNonempty, extParameterPresent,
          param == nil ? @"" : NSStringFromClass([param class]));
    [probe
        noteImmediateCallerOwnershipForCandidate:
            @"factory-contact-title-param"
        returnAddress:callerReturnAddress];
    uint64_t sequence = [probe noteInvocation:@"factory-contact-title-param"
        arguments:@[first ?: NSNull.null, ntContact ?: NSNull.null,
                    title ?: NSNull.null, param ?: NSNull.null]];
    id result = MFQQAIOFactoryOriginalFour == NULL ? nil :
        MFQQAIOFactoryOriginalFour(
            receiver, selector, first, ntContact, title, param);
    [probe noteResult:@"factory-contact-title-param" sequence:sequence
               result:result async:NO];
    return result;
}

static __attribute__((noinline)) void MFQQAIOFactoryHookAsync(
    id receiver,
    SEL selector,
    id contact,
    id title,
    id param,
    id completion
) {
    void *callerReturnAddress =
        MFQQAIOFactoryImmediateCallerReturnAddress();
    @try {
        MFQQAIOFactoryLogAsyncCallerOnce(callerReturnAddress);
    } @catch (__unused NSException *exception) {
        NSLog(@"[MeiFlow] qq-aio-factory-passive event=async-caller-failed candidate=factory-async asyncCallerCaptured=0 immediateOnly=1 bounded=1 absoluteAddressLogged=0 argumentsLogged=0 identityLogged=0 selectorInvokedByProbe=0 navigationMutated=0");
    }
    MFQQAIOFactoryPassiveProbe *probe =
        [MFQQAIOFactoryPassiveProbe sharedProbe];
    uint64_t sequence = [probe noteInvocation:@"factory-async"
        arguments:@[contact ?: NSNull.null, title ?: NSNull.null,
                    param ?: NSNull.null, completion ?: NSNull.null]];
    if (MFQQAIOFactoryOriginalAsync != NULL) {
        MFQQAIOFactoryOriginalAsync(
            receiver, selector, contact, title, param, completion);
    }
    [probe noteResult:@"factory-async" sequence:sequence result:nil async:YES];
}

static void MFQQAIOOpenHook(Class receiver, SEL selector,
                            id serviceID, id extendInfo) {
    NSString *candidate = selector == NSSelectorFromString(
        @"enterAIOWithServiceId:extendInfo:") ? @"open-enter" : @"open-qopen";
    MFQQAIOFactoryPassiveProbe *probe =
        [MFQQAIOFactoryPassiveProbe sharedProbe];
    uint64_t sequence = [probe noteInvocation:candidate
        arguments:@[serviceID ?: NSNull.null, extendInfo ?: NSNull.null]];
    MFQQAIOOpenTwoObjectIMP original = [candidate isEqualToString:@"open-enter"]
        ? MFQQAIOOpenOriginalEnter : MFQQAIOOpenOriginalQOpen;
    if (original != NULL) {
        original(receiver, selector, serviceID, extendInfo);
    }
    [probe noteResult:candidate sequence:sequence result:nil async:YES];
}

@implementation MFQQAIOFactoryPassiveProbe

+ (instancetype)sharedProbe {
    static MFQQAIOFactoryPassiveProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFQQAIOFactoryPassiveProbe new];
    });
    return probe;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _callerOwnershipTargets = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)noteImmediateCallerOwnershipForCandidate:(NSString *)candidate
                                    returnAddress:(void *)returnAddress {
    if (candidate.length == 0 ||
        self.callerOwnershipTargets[candidate] != nil) {
        return;
    }
    const void *normalized = MFQQAIOFactoryNormalizedReturnAddress(
        (uintptr_t)returnAddress);
    Dl_info info = {0};
    BOOL callerResolved = normalized != NULL &&
        dladdr(normalized, &info) != 0 &&
        info.dli_fname != NULL && info.dli_fbase != NULL;
    uintptr_t callerAddress = (uintptr_t)normalized;
    BOOL callerCallAddressReady = callerResolved && callerAddress >= 4;
    uintptr_t callerCallAddress = callerCallAddressReady ?
        callerAddress - 4 : 0;
    NSString *callerImageName = @"";
    NSString *callerImagePath = @"";
    if (callerResolved) {
        callerImagePath = [NSString stringWithUTF8String:
            info.dli_fname];
        callerImageName = callerImagePath.lastPathComponent ?: @"";
    }
    MFQQAIOCallerTarget *target = [MFQQAIOCallerTarget new];
    target.candidate = candidate;
    target.imagePath = callerImagePath;
    target.imageBase = callerResolved ? (uintptr_t)info.dli_fbase : 0;
    target.callerReturnAddress = callerAddress;
    target.callerCallAddress = callerCallAddress;
    target.positiveControlExpected = [candidate isEqualToString:
        @"factory-contact-title-param"];
    target.nearestCandidates = [NSMutableData data];
    MFQQCallerStreamingRange range;
    MFQQCallerStreamingRangeInit(&range, callerCallAddress);
    target.range = range;
    self.callerOwnershipTargets[candidate] = target;
    NSLog(@"[MeiFlow] qq-aio-factory-passive event=caller-target-captured candidate=%@ callerResolved=%d callerImage=%@ callerReturnOffset=0x%llx callerCallOffset=0x%llx callerCallAddressReady=%d targetCount=%lu positiveControlExpected=%d streaming=1 fullTableStored=0 versionRead=0 offsetGated=0 absoluteAddressLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          candidate, callerResolved, callerImageName,
          (unsigned long long)(callerResolved ?
              callerAddress - (uintptr_t)info.dli_fbase : 0),
          (unsigned long long)(callerCallAddressReady ?
              callerCallAddress - (uintptr_t)info.dli_fbase : 0),
          callerCallAddressReady,
          (unsigned long)self.callerOwnershipTargets.count,
          target.positiveControlExpected);
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf scheduleCallerOwnershipResolutionIfReady];
    });
}

- (void)scheduleCallerOwnershipResolutionIfReady {
    if (self.callerOwnershipResolutionScheduled ||
        self.callerOwnershipTargets.count != 2) {
        return;
    }
    MFQQAIOCallerTarget *outer =
        self.callerOwnershipTargets[@"factory-title-param"];
    MFQQAIOCallerTarget *inner =
        self.callerOwnershipTargets[@"factory-contact-title-param"];
    self.callerOwnershipResolutionScheduled = YES;
    BOOL targetsReady = outer != nil && inner != nil &&
        outer.callerCallAddress > 0 && inner.callerCallAddress > 0 &&
        outer.imagePath.length > 0 &&
        [outer.imagePath isEqualToString:inner.imagePath] &&
        outer.imageBase == inner.imageBase;
    NSArray<MFQQAIOCallerTarget *> *targets =
        outer != nil && inner != nil ? @[outer, inner] : @[];
    NSString *imagePath = outer.imagePath ?: @"";
    uintptr_t imageBase = outer.imageBase;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @autoreleasepool {
            NSDate *startedAt = [NSDate date];
            MFQQAIOCallerStreamFailure failure = targetsReady ?
                MFQQAIOCallerStreamFailureNone :
                MFQQAIOCallerStreamFailureTargetMismatch;
            unsigned int classCount = 0;
            NSUInteger methodCount = 0;
            NSUInteger imageMethodCount = 0;
            NSUInteger knownOriginalMethodCount = 0;
            const char *path = imagePath.fileSystemRepresentation;
            const char **classNames = failure ==
                    MFQQAIOCallerStreamFailureNone && path != NULL ?
                objc_copyClassNamesForImage(path, &classCount) : NULL;
            if (failure == MFQQAIOCallerStreamFailureNone &&
                classNames == NULL) {
                failure = MFQQAIOCallerStreamFailureClassListUnavailable;
            } else if (failure == MFQQAIOCallerStreamFailureNone &&
                       classCount == 0) {
                failure = MFQQAIOCallerStreamFailureClassCountZero;
            } else if (failure == MFQQAIOCallerStreamFailureNone &&
                       classCount >
                           MFQQAIOCallerOwnershipMaximumClassCount) {
                failure = MFQQAIOCallerStreamFailureClassLimit;
            }
            if (failure == MFQQAIOCallerStreamFailureNone) {
                for (unsigned int index = 0; index < classCount; index += 1) {
                    @autoreleasepool {
                        Class owner = objc_lookUpClass(classNames[index]);
                        if (owner == Nil) {
                            continue;
                        }
                        MFQQAIOStreamCallerMethodList(
                            owner, owner, NO, path, targets,
                            &methodCount, &imageMethodCount);
                        MFQQAIOStreamCallerMethodList(
                            owner, object_getClass(owner), YES, path, targets,
                            &methodCount, &imageMethodCount);
                    }
                }
                knownOriginalMethodCount =
                    MFQQAIOConsiderKnownOriginalFactoryMethods(
                        targets, path);
                if (imageMethodCount == 0) {
                    failure = MFQQAIOCallerStreamFailureNoImageMethods;
                }
            }
            free(classNames);
            if (failure == MFQQAIOCallerStreamFailureNone) {
                for (MFQQAIOCallerTarget *target in targets) {
                    if (!target.range.candidateFound ||
                        !target.range.rangeBounded) {
                        failure =
                            MFQQAIOCallerStreamFailureTargetUnbounded;
                        break;
                    }
                }
            }
            BOOL positiveControlMatched = inner.positiveControlMatched;
            if (failure == MFQQAIOCallerStreamFailureNone &&
                !positiveControlMatched) {
                failure =
                    MFQQAIOCallerStreamFailurePositiveControlMismatch;
            }
            NSUInteger retainedEntryCount = 0;
            for (MFQQAIOCallerTarget *target in targets) {
                retainedEntryCount += target.nearestCandidates.length /
                    sizeof(MFQQAIOCallerMethodCandidate);
            }
            BOOL ready = failure == MFQQAIOCallerStreamFailureNone;
            NSTimeInterval duration = -[startedAt timeIntervalSinceNow];
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) strongSelf = weakSelf;
                if (strongSelf == nil) {
                    return;
                }
                NSLog(@"[MeiFlow] qq-aio-factory-passive event=caller-stream-summary ready=%d failureReason=%@ classCount=%lu methodCount=%lu imageMethodCount=%lu knownOriginalMethodCount=%lu retainedEntryCount=%lu targetCount=2 streaming=1 fullTableStored=0 positiveControlExpected=1 positiveControlMatched=%d originalFactoryMethodRestoredToOwnershipScan=%d image=%@ durationMs=%ld resolverThreadMain=0 versionRead=0 offsetGated=0 absoluteAddressLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
                      ready, MFQQAIOCallerStreamFailureName(failure),
                      (unsigned long)classCount,
                      (unsigned long)methodCount,
                      (unsigned long)imageMethodCount,
                      (unsigned long)knownOriginalMethodCount,
                      (unsigned long)retainedEntryCount,
                      positiveControlMatched,
                      knownOriginalMethodCount == 5,
                      imagePath.lastPathComponent ?: @"",
                      (long)llround(duration * 1000.0));
                for (MFQQAIOCallerTarget *target in targets) {
                    MFQQCallerStreamingRange range = target.range;
                    const MFQQAIOCallerMethodCandidate *entries =
                        target.nearestCandidates.bytes;
                    NSUInteger logCount = target.nearestCandidates.length /
                        sizeof(MFQQAIOCallerMethodCandidate);
                    for (NSUInteger index = 0; index < logCount; index += 1) {
                        MFQQAIOCallerMethodCandidate entry = entries[index];
                        Class owner = (__bridge Class)(void *)entry.ownerToken;
                        SEL selector = sel_registerName(
                            (const char *)(const void *)
                                entry.selectorNameToken);
                        Method method = entry.classMethod ?
                            class_getClassMethod(owner, selector) :
                            class_getInstanceMethod(owner, selector);
                        const char *types = method == NULL ? NULL :
                            method_getTypeEncoding(method);
                        NSLog(@"[MeiFlow] qq-aio-factory-passive event=caller-owner-candidate candidate=%@ resolverReady=%d streaming=1 fullTableStored=0 callerImage=%@ callerReturnOffset=0x%llx callerCallOffset=0x%llx candidateFound=%d candidateCount=%lu rangeBounded=%d owner=%@ selector=%@ types=%@ classMethod=%d methodStartOffset=0x%llx nextMethodStartOffset=0x%llx distanceFromMethodStart=%llu candidateIndex=%lu candidateLogCount=%lu candidateLogTruncated=%d methodMetadataRead=%d positiveControlExpected=%d positiveControlMatched=%d versionRead=0 offsetGated=0 absoluteAddressLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
                              target.candidate, ready,
                              target.imagePath.lastPathComponent,
                              (unsigned long long)(
                                  target.callerReturnAddress - imageBase),
                              (unsigned long long)(
                                  target.callerCallAddress - imageBase),
                              range.candidateFound,
                              (unsigned long)range.nearestAliasCount,
                              range.rangeBounded,
                              owner == Nil ? @"" : NSStringFromClass(owner),
                              selector == NULL ? @"" :
                                  NSStringFromSelector(selector),
                              types == NULL ? @"" :
                                  [NSString stringWithUTF8String:types],
                              entry.classMethod,
                              (unsigned long long)(
                                  range.nearestMethodStart - imageBase),
                              (unsigned long long)(
                                  range.nextMethodStart - imageBase),
                              (unsigned long long)
                                  range.distanceFromMethodStart,
                              (unsigned long)index,
                              (unsigned long)logCount,
                              logCount < range.nearestAliasCount,
                              method != NULL,
                              target.positiveControlExpected,
                              target.positiveControlMatched);
                    }
                }
            });
        }
    });
}

- (void)installIfPossible {
    NSAssert(NSThread.isMainThread,
             @"QQ AIO factory passive hooks install on main.");
    if (self.installAttempted) {
        return;
    }
    self.installAttempted = YES;
    Class factoryClass = NSClassFromString(@"QQNTAIOGenerateService");
    struct {
        __unsafe_unretained NSString *selectorName;
        __unsafe_unretained NSString *types;
        NSUInteger arguments;
        NSUInteger offset;
        IMP hook;
        IMP *original;
    } factoryDescriptors[] = {
        {@"createChatViewController:", @"@24@0:8@16", 3, 152968300,
         (IMP)MFQQAIOFactoryHookOne, (IMP *)&MFQQAIOFactoryOriginalOne},
        {@"createChatViewController:title:", @"@32@0:8@16@24", 4,
         152968308, (IMP)MFQQAIOFactoryHookTwo,
         (IMP *)&MFQQAIOFactoryOriginalTwo},
        {@"createChatViewController:title:param:", @"@40@0:8@16@24@32",
         5, 152968316, (IMP)MFQQAIOFactoryHookThree,
         (IMP *)&MFQQAIOFactoryOriginalThree},
        {@"createChatViewController:ntContact:title:param:",
         @"@48@0:8@16@24@32@40", 6, 152968464,
         (IMP)MFQQAIOFactoryHookFour, (IMP *)&MFQQAIOFactoryOriginalFour},
        {@"createChatViewControllerAsyncWithContact:title:param:completion:",
         @"v48@0:8@16@24@32@?40", 6, 152969880,
         (IMP)MFQQAIOFactoryHookAsync, (IMP *)&MFQQAIOFactoryOriginalAsync},
    };
    NSUInteger factoryInstalled = 0;
    for (NSUInteger index = 0;
         index < sizeof(factoryDescriptors) / sizeof(factoryDescriptors[0]);
         index += 1) {
        SEL selector = NSSelectorFromString(
            factoryDescriptors[index].selectorName);
        IMP admitted = MFQQAIOFactoryResolve(
            @"QQNTAIOGenerateService",
            factoryDescriptors[index].selectorName, NO,
            factoryDescriptors[index].types,
            factoryDescriptors[index].arguments,
            factoryDescriptors[index].offset);
        if (factoryClass == Nil || admitted == NULL) {
            continue;
        }
        MSHookMessageEx(factoryClass, selector, factoryDescriptors[index].hook,
                        factoryDescriptors[index].original);
        factoryInstalled += MFQQAIOFactoryIMPEqual(
            *factoryDescriptors[index].original, admitted);
    }

    Class openClass = NSClassFromString(@"QQAIOOpenService");
    Class openMetaClass = object_getClass(openClass);
    struct {
        __unsafe_unretained NSString *selectorName;
        NSUInteger offset;
        IMP *original;
    } openDescriptors[] = {
        {@"qopenConnectExtendServiceId:extendInfo:", 168927224,
         (IMP *)&MFQQAIOOpenOriginalQOpen},
        {@"enterAIOWithServiceId:extendInfo:", 168927364,
         (IMP *)&MFQQAIOOpenOriginalEnter},
    };
    NSUInteger openInstalled = 0;
    for (NSUInteger index = 0;
         index < sizeof(openDescriptors) / sizeof(openDescriptors[0]);
         index += 1) {
        SEL selector = NSSelectorFromString(openDescriptors[index].selectorName);
        IMP admitted = MFQQAIOFactoryResolve(
            @"QQAIOOpenService", openDescriptors[index].selectorName, YES,
            @"v32@0:8@16@24", 4, openDescriptors[index].offset);
        if (openMetaClass == Nil || admitted == NULL) {
            continue;
        }
        MSHookMessageEx(openMetaClass, selector, (IMP)MFQQAIOOpenHook,
                        openDescriptors[index].original);
        openInstalled += MFQQAIOFactoryIMPEqual(
            *openDescriptors[index].original, admitted);
    }
    IMP instanceGetter = MFQQAIOFactoryResolve(
        @"QQNTAIOGenerateService", @"getInstance", YES,
        @"@16@0:8", 2, 152967536);
    NSLog(@"[MeiFlow] qq-aio-factory-passive event=installed factory=%lu open=%lu instanceGetterAdmitted=%d manualAppRoute=1 argumentsLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          (unsigned long)factoryInstalled, (unsigned long)openInstalled,
          instanceGetter != NULL);
}

- (uint64_t)noteInvocation:(NSString *)candidate arguments:(NSArray *)arguments {
    @synchronized (self) {
        self.sequence += 1;
        self.pendingCandidate = candidate;
        self.pendingSequence = self.sequence;
        self.pendingExpiration = [NSDate dateWithTimeIntervalSinceNow:3.0];
    }
    NSLog(@"[MeiFlow] qq-aio-factory-passive event=invoked candidate=%@ sequence=%llu argumentCount=%lu argumentClasses=%@ main=%d manualAppRoute=1 argumentsLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          candidate, (unsigned long long)self.pendingSequence,
          (unsigned long)arguments.count, MFQQAIOArgumentClasses(arguments),
          NSThread.isMainThread);
    return self.pendingSequence;
}

- (void)noteResult:(NSString *)candidate
           sequence:(uint64_t)sequence
             result:(id)result
              async:(BOOL)async {
    NSLog(@"[MeiFlow] qq-aio-factory-passive event=returned candidate=%@ sequence=%llu resultClass=%@ resultPresent=%d async=%d manualAppRoute=1 argumentsLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          candidate, (unsigned long long)sequence,
          result == nil ? @"" : NSStringFromClass([result class]),
          result != nil, async);
}

- (void)observeViewControllerDidAppear:(UIViewController *)controller {
    NSString *candidate = nil;
    uint64_t sequence = 0;
    @synchronized (self) {
        if (self.pendingCandidate.length == 0 ||
            [self.pendingExpiration timeIntervalSinceNow] <= 0.0) {
            self.pendingCandidate = nil;
            self.pendingExpiration = nil;
            return;
        }
        candidate = self.pendingCandidate;
        sequence = self.pendingSequence;
    }
    UIViewController *top = controller.navigationController.topViewController;
    NSLog(@"[MeiFlow] qq-aio-factory-passive event=appeared candidate=%@ sequence=%llu controllerClass=%@ topClass=%@ navigationDepth=%lu viewInWindow=%d manualAppRoute=1 argumentsLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          candidate, (unsigned long long)sequence,
          NSStringFromClass(controller.class),
          top == nil ? @"" : NSStringFromClass(top.class),
          (unsigned long)controller.navigationController.viewControllers.count,
          controller.viewIfLoaded.window != nil);
}

@end
