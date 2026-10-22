#import "MFSystemLockState.h"
#import "MFConstants.h"

#import <UIKit/UIKit.h>
#include <notify.h>
#include <string.h>

NSNotificationName const MFSystemLockStateDidChangeNotification =
    @"com.xcode.meiflow.system-lock-state.changed";
NSString * const MFSystemLockStateRawStateKey = @"rawState";
NSString * const MFSystemLockStateLockedKey = @"locked";

static int MFSystemLockStateToken = -1;
static uint32_t MFSystemLockStateStatus = UINT32_MAX;

uint32_t MFSystemLockStateStartObserving(void) {
    NSCAssert(NSThread.isMainThread, @"Lock-state observation starts on the main thread.");
    if (MFSystemLockStateToken >= 0) {
        return MFSystemLockStateStatus;
    }
    int token = -1;
    MFSystemLockStateStatus = notify_register_dispatch(
        MF_NOTIFY_SPRINGBOARD_LOCKSTATE, &token, dispatch_get_main_queue(), ^(int deliveredToken) {
            uint64_t rawState = UINT64_MAX;
            uint32_t status = notify_get_state(deliveredToken, &rawState);
            BOOL locked = status != NOTIFY_STATUS_OK || rawState != 0;
            [NSNotificationCenter.defaultCenter
                postNotificationName:MFSystemLockStateDidChangeNotification
                              object:nil
                            userInfo:@{MFSystemLockStateRawStateKey: @(rawState),
                                       MFSystemLockStateLockedKey: @(locked)}];
        });
    MFSystemLockStateToken = MFSystemLockStateStatus == NOTIFY_STATUS_OK ? token : -1;
    return MFSystemLockStateStatus;
}

uint32_t MFSystemLockStateRegistrationStatus(void) {
    return MFSystemLockStateStatus;
}

BOOL MFSystemLockStateTokenAvailable(void) {
    return MFSystemLockStateToken >= 0;
}

uint32_t MFSystemLockStateReadRawState(uint64_t *rawState) {
    uint64_t value = UINT64_MAX;
    uint32_t status = MFSystemLockStateToken < 0 ? UINT32_MAX :
        notify_get_state(MFSystemLockStateToken, &value);
    if (rawState != NULL) {
        *rawState = value;
    }
    return status;
}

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
