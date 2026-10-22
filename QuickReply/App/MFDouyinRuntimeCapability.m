#import "MFDouyinRuntimeCapability.h"

#import "../Shared/MFABICapabilityResolver.h"

@interface MFDouyinRuntimeCapabilityCache : NSObject
@end

@implementation MFDouyinRuntimeCapabilityCache
@end

static NSMutableDictionary<NSString *, NSValue *> *
MFDouyinAdmittedImplementations(void) {
    static NSMutableDictionary<NSString *, NSValue *> *values;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        values = [NSMutableDictionary dictionary];
    });
    return values;
}

static NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *> *
MFDouyinAdmittedDecisions(void) {
    static NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *>
        *values;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        values = [NSMutableDictionary dictionary];
    });
    return values;
}

static NSMutableDictionary<NSString *, NSString *> *
MFDouyinLoggedCapabilityStates(void) {
    static NSMutableDictionary<NSString *, NSString *> *values;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        values = [NSMutableDictionary dictionary];
    });
    return values;
}

static NSUInteger MFDouyinExpectedArgumentCount(NSString *types) {
    if (types.length == 0) {
        return 0;
    }
    @try {
        NSMethodSignature *signature =
            [NSMethodSignature signatureWithObjCTypes:types.UTF8String];
        return signature.numberOfArguments;
    } @catch (__unused NSException *exception) {
        return 0;
    }
}

static NSString *MFDouyinCapabilityKey(
    NSString *className,
    BOOL classMethod,
    NSString *selectorName,
    NSString *types,
    NSString *imageName
) {
    return [NSString stringWithFormat:@"%@|%d|%@|%@|%@",
        className, classMethod, selectorName, types, imageName];
}

BOOL MFDouyinRuntimeCapabilityResolve(
    Class owner,
    SEL selector,
    NSString *expectedTypes,
    NSString *expectedImageName,
    NSNumber *diagnosticExpectedOffset,
    IMP *admittedImplementationOut,
    NSDictionary<NSString *, id> **decisionOut
) {
    if (admittedImplementationOut != NULL) {
        *admittedImplementationOut = NULL;
    }
    if (decisionOut != NULL) {
        *decisionOut = nil;
    }

    BOOL classMethod = owner != Nil && class_isMetaClass(owner);
    NSString *className = owner == Nil ? @"" :
        [NSString stringWithUTF8String:class_getName(owner)];
    NSString *selectorName = selector == NULL ? @"" :
        NSStringFromSelector(selector);
    NSString *types = expectedTypes ?: @"";
    NSString *imageName = expectedImageName ?: @"";
    NSUInteger argumentCount = MFDouyinExpectedArgumentCount(types);
    NSString *key = MFDouyinCapabilityKey(
        className, classMethod, selectorName, types, imageName);

    @synchronized (MFDouyinRuntimeCapabilityCache.class) {
        IMP cached = (IMP)MFDouyinAdmittedImplementations()[key].pointerValue;
        NSDictionary<NSString *, id> *cachedDecision =
            MFDouyinAdmittedDecisions()[key];
        if (cached != NULL && cachedDecision != nil) {
            if (admittedImplementationOut != NULL) {
                *admittedImplementationOut = cached;
            }
            if (decisionOut != NULL) {
                *decisionOut = cachedDecision;
            }
            return YES;
        }
    }

    IMP implementation = NULL;
    NSDictionary<NSString *, id> *decision = MFABICapabilityResolve(
        className,
        selectorName,
        classMethod,
        className,
        types,
        argumentCount,
        imageName,
        MFABICapabilityImagePolicyExact,
        diagnosticExpectedOffset,
        &implementation);
    BOOL admitted = [decision[@"admitted"] boolValue] &&
        implementation != NULL;

    BOOL shouldLog = NO;
    @synchronized (MFDouyinRuntimeCapabilityCache.class) {
        if (admitted) {
            MFDouyinAdmittedImplementations()[key] =
                [NSValue valueWithPointer:(const void *)implementation];
            MFDouyinAdmittedDecisions()[key] = [decision copy];
        }
        NSString *state = [NSString stringWithFormat:@"%d:%@",
            admitted, decision[@"reason"] ?: @"unknown"];
        if (![MFDouyinLoggedCapabilityStates()[key]
                isEqualToString:state]) {
            MFDouyinLoggedCapabilityStates()[key] = state;
            shouldLog = YES;
        }
    }
    if (shouldLog) {
        NSLog(@"[MeiFlow] douyin-runtime-capability event=resolved class=%@ selector=%@ classMethod=%d admitted=%d reason=%@ ownerMatched=%d typesMatched=%d argumentsMatched=%d imageMatched=%d offsetKnown=%d offsetMatches=%d offsetDiagnosticOnly=1 versionRead=0",
              className,
              selectorName,
              classMethod,
              admitted,
              decision[@"reason"] ?: @"unknown",
              [decision[@"ownerIdentityMatches"] boolValue],
              [decision[@"typesMatch"] boolValue],
              [decision[@"argumentsMatch"] boolValue],
              [decision[@"imageMatches"] boolValue],
              [decision[@"offsetKnown"] boolValue],
              [decision[@"offsetMatches"] boolValue]);
    }
    if (admittedImplementationOut != NULL) {
        *admittedImplementationOut = admitted ? implementation : NULL;
    }
    if (decisionOut != NULL) {
        *decisionOut = decision;
    }
    return admitted;
}
