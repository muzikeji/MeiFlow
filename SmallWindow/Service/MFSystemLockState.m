#import "MFSystemLockState.h"

#import <UIKit/UIKit.h>
#include <string.h>

MFSystemLockStateResolution MFResolveSystemLockState(NSString **route) {
    UIApplication *application = UIApplication.sharedApplication;
    SEL selector = NSSelectorFromString(@"isLocked");
    if (application == nil) {
        if (route != NULL) {
            *route = @"application-unavailable-reject";
        }
        return MFSystemLockStateResolutionUnresolved;
    }
    @try {
        NSMethodSignature *signature =
            [application methodSignatureForSelector:selector];
        const char *returnType = signature.methodReturnType;
        if (signature == nil || signature.numberOfArguments != 2 ||
            returnType == NULL || returnType[0] == '\0' ||
            strchr("BcC", returnType[0]) == NULL) {
            if (route != NULL) {
                *route = @"contract-unavailable-reject";
            }
            return MFSystemLockStateResolutionUnresolved;
        }
        NSInvocation *invocation = [NSInvocation
            invocationWithMethodSignature:signature];
        invocation.target = application;
        invocation.selector = selector;
        [invocation invoke];
        BOOL locked = NO;
        [invocation getReturnValue:&locked];
        if (route != NULL) {
            *route = locked ? @"locked-reject" : @"unlocked-allow";
        }
        return locked ? MFSystemLockStateResolutionLocked :
            MFSystemLockStateResolutionUnlocked;
    } @catch (__unused NSException *exception) {
        if (route != NULL) {
            *route = @"invocation-exception-reject";
        }
        return MFSystemLockStateResolutionUnresolved;
    }
}

NSString *MFSystemLockStateResolutionName(
    MFSystemLockStateResolution resolution
) {
    switch (resolution) {
        case MFSystemLockStateResolutionUnresolved: return @"unresolved";
        case MFSystemLockStateResolutionUnlocked: return @"unlocked";
        case MFSystemLockStateResolutionLocked: return @"locked";
    }
    return @"unknown";
}
