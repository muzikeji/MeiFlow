#import "MFSceneSystemBackgroundTransition.h"

#import "MFSmallWindowEnvironment.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdlib.h>

static NSErrorDomain const MFSceneSystemBackgroundTransitionErrorDomain =
    @"com.xcode.meiflow.scene-system-background-transition";

static Method MFBackgroundMethod(id target, NSString *selectorName) {
    return target == nil ? NULL : class_getInstanceMethod(
        [target class], NSSelectorFromString(selectorName));
}

static char MFBackgroundUnqualifiedType(const char *type) {
    if (type == NULL) {
        return '\0';
    }
    while (*type == 'r' || *type == 'n' || *type == 'N' ||
           *type == 'o' || *type == 'O' || *type == 'R' ||
           *type == 'V') {
        type += 1;
    }
    return *type;
}

static id MFBackgroundObjectGetter(id target, NSString *selectorName) {
    Method method = MFBackgroundMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    char *returnType = method_copyReturnType(method);
    BOOL returnsObject = MFBackgroundUnqualifiedType(returnType) == '@' ||
        MFBackgroundUnqualifiedType(returnType) == '#';
    free(returnType);
    if (!returnsObject) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(target, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFBackgroundBoolGetter(id target,
                                   NSString *selectorName,
                                   BOOL *value) {
    Method method = MFBackgroundMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2 ||
        value == NULL) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = MFBackgroundUnqualifiedType(returnType) == 'B';
    free(returnType);
    if (!safe) {
        return NO;
    }
    @try {
        BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
        *value = sendBool(target, NSSelectorFromString(selectorName));
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFBackgroundSetInteger(id target,
                                   NSString *selectorName,
                                   NSInteger value) {
    Method method = MFBackgroundMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *argumentType = method_copyArgumentType(method, 2);
    BOOL returnsVoid = MFBackgroundUnqualifiedType(returnType) == 'v';
    char type = MFBackgroundUnqualifiedType(argumentType);
    free(returnType);
    free(argumentType);
    if (!returnsVoid) {
        return NO;
    }
    SEL selector = NSSelectorFromString(selectorName);
    @try {
        switch (type) {
            case 'c': {
                void (*send)(id, SEL, char) = (void *)objc_msgSend;
                send(target, selector, (char)value);
                return YES;
            }
            case 'C':
            case 'B': {
                void (*send)(id, SEL, unsigned char) =
                    (void *)objc_msgSend;
                send(target, selector, (unsigned char)value);
                return YES;
            }
            case 's': {
                void (*send)(id, SEL, short) = (void *)objc_msgSend;
                send(target, selector, (short)value);
                return YES;
            }
            case 'S': {
                void (*send)(id, SEL, unsigned short) =
                    (void *)objc_msgSend;
                send(target, selector, (unsigned short)value);
                return YES;
            }
            case 'i': {
                void (*send)(id, SEL, int) = (void *)objc_msgSend;
                send(target, selector, (int)value);
                return YES;
            }
            case 'I': {
                void (*send)(id, SEL, unsigned int) =
                    (void *)objc_msgSend;
                send(target, selector, (unsigned int)value);
                return YES;
            }
            case 'l': {
                void (*send)(id, SEL, long) = (void *)objc_msgSend;
                send(target, selector, (long)value);
                return YES;
            }
            case 'L': {
                void (*send)(id, SEL, unsigned long) =
                    (void *)objc_msgSend;
                send(target, selector, (unsigned long)value);
                return YES;
            }
            case 'q': {
                void (*send)(id, SEL, long long) =
                    (void *)objc_msgSend;
                send(target, selector, (long long)value);
                return YES;
            }
            case 'Q': {
                void (*send)(id, SEL, unsigned long long) =
                    (void *)objc_msgSend;
                send(target, selector, (unsigned long long)value);
                return YES;
            }
            default:
                return NO;
        }
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFBackgroundObjectArgumentsVoidMethod(id target,
                                                   NSString *selectorName,
                                                   unsigned int count) {
    Method method = MFBackgroundMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != count + 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = MFBackgroundUnqualifiedType(returnType) == 'v';
    free(returnType);
    for (unsigned int index = 0; safe && index < count; index += 1) {
        char *argumentType = method_copyArgumentType(method, index + 2);
        safe = MFBackgroundUnqualifiedType(argumentType) == '@';
        free(argumentType);
    }
    return safe;
}

static NSString *MFBackgroundObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:
        @"%p", (__bridge void *)object];
}

static NSDictionary<NSString *, id> *MFBackgroundIdentityReadback(
        id scene,
        id sceneHandle,
        id expectedClientProcess) {
    id handleScene = MFBackgroundObjectGetter(sceneHandle, @"sceneIfExists");
    id observedClientProcess = MFBackgroundObjectGetter(
        scene, @"clientProcess");
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(scene) ?: @{};
    BOOL exactIdentity = scene != nil && sceneHandle != nil &&
        expectedClientProcess != nil && handleScene == scene &&
        observedClientProcess == expectedClientProcess;
    BOOL settingsBackgrounded =
        [lifecycle[@"foregroundReadable"] boolValue] &&
        ![lifecycle[@"foreground"] boolValue] &&
        [lifecycle[@"backgroundedReadable"] boolValue] &&
        [lifecycle[@"backgrounded"] boolValue];
    BOOL lifecycleBackgrounded =
        [lifecycle[@"workspaceFullReleased"] boolValue];
    return @{
        @"exactIdentityPreserved": @(exactIdentity),
        @"settingsBackgrounded": @(settingsBackgrounded),
        @"systemLifecycleReadback": @(lifecycleBackgrounded),
        @"committed": @(
            exactIdentity && settingsBackgrounded && lifecycleBackgrounded),
        @"sceneToken": MFBackgroundObjectToken(scene),
        @"handleToken": MFBackgroundObjectToken(sceneHandle),
        @"handleSceneToken": MFBackgroundObjectToken(handleScene),
        @"expectedClientProcessToken":
            MFBackgroundObjectToken(expectedClientProcess),
        @"observedClientProcessToken":
            MFBackgroundObjectToken(observedClientProcess),
        @"lifecycle": lifecycle,
        @"readOnly": @YES
    };
}

static NSError *MFBackgroundError(NSInteger code,
                                  NSString *description,
                                  NSDictionary<NSString *, id> *details) {
    return [NSError errorWithDomain:
        MFSceneSystemBackgroundTransitionErrorDomain
                               code:code
                           userInfo:@{
        NSLocalizedDescriptionKey: description,
        @"MFSceneSystemBackgroundTransitionDetails": details ?: @{}
    }];
}

static void MFBackgroundVerify(id scene,
                               id sceneHandle,
                               id expectedClientProcess,
                               NSDictionary<NSString *, id> *initialDetails,
                               NSDate *startedAt,
                               NSTimeInterval timeout,
                               NSUInteger attempt,
                               MFSceneSystemBackgroundTransitionCompletion
                                   completion) {
    NSDictionary<NSString *, id> *verification =
        MFBackgroundIdentityReadback(
            scene, sceneHandle, expectedClientProcess);
    NSTimeInterval elapsed = MAX(0.0, -startedAt.timeIntervalSinceNow);
    NSMutableDictionary<NSString *, id> *details =
        [initialDetails mutableCopy] ?: [NSMutableDictionary dictionary];
    details[@"verification"] = verification;
    details[@"verificationAttempt"] = @(attempt);
    details[@"verificationElapsedSeconds"] = @(elapsed);
    details[@"systemLifecycleReadback"] =
        verification[@"systemLifecycleReadback"] ?: @NO;
    details[@"systemBackgroundReadback"] =
        verification[@"settingsBackgrounded"] ?: @NO;
    details[@"exactIdentityPreserved"] =
        verification[@"exactIdentityPreserved"] ?: @NO;
    details[@"boundedCompletionVerificationUsed"] = @YES;
    details[@"recurringOwnerPollUsed"] = @NO;
    if ([verification[@"committed"] boolValue]) {
        completion([details copy], nil);
        return;
    }
    if (elapsed < timeout &&
        [verification[@"exactIdentityPreserved"] boolValue]) {
        NSTimeInterval delay = elapsed < 0.30 ? 0.02 : 0.05;
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)
        ), dispatch_get_main_queue(), ^{
            MFBackgroundVerify(scene,
                               sceneHandle,
                               expectedClientProcess,
                               initialDetails,
                               startedAt,
                               timeout,
                               attempt + 1,
                               completion);
        });
        return;
    }
    completion([details copy], MFBackgroundError(
        3,
        @"The exact App Scene did not complete the system background lifecycle.",
        details));
}

void MFSceneSystemBackgroundTransitionPerform(
        id scene,
        id sceneHandle,
        id expectedClientProcess,
        NSTimeInterval timeout,
        MFSceneSystemBackgroundTransitionCompletion completion) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MFSceneSystemBackgroundTransitionPerform(
                scene,
                sceneHandle,
                expectedClientProcess,
                timeout,
                completion);
        });
        return;
    }
    MFSceneSystemBackgroundTransitionCompletion safeCompletion =
        completion ?: ^(NSDictionary<NSString *, id> *details,
                         NSError *error) {
            (void)details;
            (void)error;
        };
    NSDictionary<NSString *, id> *before =
        MFApplicationSceneLifecycleSnapshot(scene) ?: @{};
    NSDictionary<NSString *, id> *identityBefore =
        MFBackgroundIdentityReadback(
            scene, sceneHandle, expectedClientProcess);
    if (![identityBefore[@"exactIdentityPreserved"] boolValue]) {
        NSDictionary<NSString *, id> *details = @{
            @"route": @"precondition-rejected-v167",
            @"before": before,
            @"identityBefore": identityBefore,
            @"systemBackgroundReadback": @NO,
            @"systemLifecycleReadback": @NO,
            @"exactIdentityPreserved": @NO,
            @"boundedCompletionVerificationUsed": @NO,
            @"settingsRouteAccepted": @NO,
            @"recurringOwnerPollUsed": @NO
        };
        safeCompletion(details, MFBackgroundError(
            1,
            @"The Scene background transaction identity was incomplete.",
            details));
        return;
    }

    id mutableSettings = MFBackgroundObjectGetter(scene, @"mutableSettings");
    id displayConfiguration = MFBackgroundObjectGetter(
        UIScreen.mainScreen, @"displayConfiguration");
    __block NSUInteger settingsInvocationCount = 0;
    __block BOOL displayConfigurationSetterSucceeded = NO;
    __block BOOL displayConfigurationPreserved = NO;
    __block BOOL foregroundSetterSucceeded = NO;
    __block BOOL backgroundedSetterSucceeded = NO;
    __block BOOL mutableForegroundReadable = NO;
    __block BOOL mutableForeground = YES;
    __block BOOL mutableBackgroundedReadable = NO;
    __block BOOL mutableBackgrounded = NO;
    NSString *route = @"unavailable";
    NSString *exceptionName = @"";
    NSString *exceptionReason = @"";

    void (^applyBackgroundSettings)(id) = ^(id settings) {
        settingsInvocationCount += 1;
        if (settingsInvocationCount != 1 || settings == nil) {
            return;
        }
        if (displayConfiguration != nil &&
            MFBackgroundObjectArgumentsVoidMethod(
                settings, @"setDisplayConfiguration:", 1)) {
            void (*setObject)(id, SEL, id) = (void *)objc_msgSend;
            setObject(settings,
                      NSSelectorFromString(@"setDisplayConfiguration:"),
                      displayConfiguration);
            displayConfigurationSetterSucceeded = YES;
            displayConfigurationPreserved = MFBackgroundObjectGetter(
                settings, @"displayConfiguration") == displayConfiguration;
        }
        foregroundSetterSucceeded = MFBackgroundSetInteger(
            settings, @"setForeground:", 0);
        backgroundedSetterSucceeded = MFBackgroundSetInteger(
            settings, @"setBackgrounded:", 1);
        mutableForegroundReadable = MFBackgroundBoolGetter(
            settings, @"isForeground", &mutableForeground);
        mutableBackgroundedReadable = MFBackgroundBoolGetter(
            settings, @"isBackgrounded", &mutableBackgrounded);
    };

    @try {
        if (mutableSettings != nil &&
            MFBackgroundObjectArgumentsVoidMethod(
                scene, @"updateSettings:withTransitionContext:", 2)) {
            applyBackgroundSettings(mutableSettings);
            if (settingsInvocationCount == 1 &&
                displayConfigurationSetterSucceeded &&
                displayConfigurationPreserved &&
                foregroundSetterSucceeded && backgroundedSetterSucceeded &&
                mutableForegroundReadable && !mutableForeground &&
                mutableBackgroundedReadable && mutableBackgrounded) {
                void (*updateSettings)(id, SEL, id, id) =
                    (void *)objc_msgSend;
                updateSettings(
                    scene,
                    NSSelectorFromString(
                        @"updateSettings:withTransitionContext:"),
                    mutableSettings,
                    nil);
                route = @"scene-update-settings-transition-v167";
            }
        }
        if ([route isEqualToString:@"unavailable"] &&
            MFBackgroundObjectArgumentsVoidMethod(
                scene, @"updateSettingsWithBlock:", 1)) {
            settingsInvocationCount = 0;
            displayConfigurationSetterSucceeded = NO;
            displayConfigurationPreserved = NO;
            foregroundSetterSucceeded = NO;
            backgroundedSetterSucceeded = NO;
            mutableForegroundReadable = NO;
            mutableForeground = YES;
            mutableBackgroundedReadable = NO;
            mutableBackgrounded = NO;
            void (*updateWithBlock)(id, SEL, id) =
                (void *)objc_msgSend;
            updateWithBlock(
                scene,
                NSSelectorFromString(@"updateSettingsWithBlock:"),
                applyBackgroundSettings);
            if (settingsInvocationCount == 1 &&
                displayConfigurationSetterSucceeded &&
                displayConfigurationPreserved &&
                foregroundSetterSucceeded && backgroundedSetterSucceeded &&
                mutableForegroundReadable && !mutableForeground &&
                mutableBackgroundedReadable && mutableBackgrounded) {
                route = @"scene-update-settings-block-v167";
            }
        }
    } @catch (NSException *exception) {
        exceptionName = exception.name ?: @"";
        exceptionReason = exception.reason ?: @"";
    }

    NSDictionary<NSString *, id> *after =
        MFApplicationSceneLifecycleSnapshot(scene) ?: @{};
    NSDictionary<NSString *, id> *identityAfter =
        MFBackgroundIdentityReadback(
            scene, sceneHandle, expectedClientProcess);
    BOOL systemBackgroundReadback =
        [after[@"foregroundReadable"] boolValue] &&
        ![after[@"foreground"] boolValue] &&
        [after[@"backgroundedReadable"] boolValue] &&
        [after[@"backgrounded"] boolValue];
    BOOL settingsRouteAccepted = ![route isEqualToString:@"unavailable"];
    // Presenter release or another system lifecycle step may already have
    // backgrounded this exact Scene. Our settings route is not authority over
    // that observed result. Require bounded identity/lifecycle verification
    // even when no local settings route was accepted; never turn a mere
    // attempted setter or a thrown exception into a successful close.
    BOOL backgroundReadyForVerification = exceptionName.length == 0 &&
        [identityAfter[@"exactIdentityPreserved"] boolValue] &&
        systemBackgroundReadback;
    NSDictionary<NSString *, id> *initialDetails = @{
        @"route": route,
        @"settingsRouteAccepted": @(settingsRouteAccepted),
        @"before": before,
        @"afterRequest": after,
        @"identityBefore": identityBefore,
        @"identityAfterRequest": identityAfter,
        @"settingsInvocationCount": @(settingsInvocationCount),
        @"displayConfigurationClass": displayConfiguration == nil ? @"" :
            NSStringFromClass([displayConfiguration class]),
        @"displayConfigurationSetterSucceeded":
            @(displayConfigurationSetterSucceeded),
        @"displayConfigurationPreserved":
            @(displayConfigurationPreserved),
        @"foregroundSetterSucceeded": @(foregroundSetterSucceeded),
        @"backgroundedSetterSucceeded": @(backgroundedSetterSucceeded),
        @"mutableForegroundReadable": @(mutableForegroundReadable),
        @"mutableForeground": @(mutableForeground),
        @"mutableBackgroundedReadable": @(mutableBackgroundedReadable),
        @"mutableBackgrounded": @(mutableBackgrounded),
        @"systemBackgroundReadback": @(systemBackgroundReadback),
        @"systemLifecycleReadback":
            identityAfter[@"systemLifecycleReadback"] ?: @NO,
        @"exactIdentityPreserved":
            identityAfter[@"exactIdentityPreserved"] ?: @NO,
        @"exceptionName": exceptionName,
        @"exceptionReason": exceptionReason,
        @"boundedCompletionVerificationUsed": @NO,
        @"recurringOwnerPollUsed": @NO
    };
    if (!backgroundReadyForVerification) {
        safeCompletion(initialDetails, MFBackgroundError(
            2,
            @"The exact App Scene rejected the system background transaction.",
            initialDetails));
        return;
    }
    NSTimeInterval boundedTimeout = MIN(MAX(timeout, 0.10), 2.0);
    MFBackgroundVerify(scene,
                       sceneHandle,
                       expectedClientProcess,
                       initialDetails,
                       [NSDate date],
                       boundedTimeout,
                       0,
                       safeCompletion);
}
