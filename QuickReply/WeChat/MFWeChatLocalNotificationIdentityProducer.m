#import "MFWeChatLocalNotificationIdentityProducer.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../../Runtime/MFPrivateABI.h"

#import "../Shared/MFQuickReplyPlatform.h"
#import "../Shared/MFNotificationIdentityEnvelope.h"
#import "../Shared/MFNotificationIdentityMaterial.h"
#import "../Shared/MFWeChatNotificationServiceIdentity.h"

#import <objc/message.h>
#import <objc/runtime.h>


typedef void (*MFWeChatLocalNotificationAddIMP)(id, SEL, id, id);
static MFWeChatLocalNotificationAddIMP MFWeChatLocalNotificationAddOriginal;

static void MFWeChatLocalNotificationSetReason(NSString **reasonCode,
                                               NSString *reason) {
    if (reasonCode != NULL) {
        *reasonCode = reason;
    }
}

static id MFWeChatLocalNotificationRead(id object, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (object == nil || ![object respondsToSelector:selector]) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL))(void *)objc_msgSend)(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSDictionary *MFWeChatLocalNotificationUserInfo(id request) {
    id userInfo = MFWeChatLocalNotificationRead(
        MFWeChatLocalNotificationRead(request, @"content"), @"userInfo");
    return [userInfo isKindOfClass:NSDictionary.class] ? userInfo : nil;
}

id MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(
    id request,
    NSURL *materialDirectoryURL,
    NSString **reasonCode
) {
    MFWeChatLocalNotificationSetReason(reasonCode, @"no-content");
    id content = MFWeChatLocalNotificationRead(request, @"content");
    if (content == nil) {
        return request;
    }
    NSDictionary *userInfo = MFWeChatLocalNotificationUserInfo(request);
    if (MFNotificationPseudonymCandidateFromUserInfo(MFQuickReplyPlatformWeChat, userInfo).length > 0) {
        MFWeChatLocalNotificationSetReason(reasonCode, @"already-attached");
        return request;
    }
    NSString *username = [userInfo[@"u"] isKindOfClass:NSString.class] ?
        userInfo[@"u"] : nil;
    if (username.length == 0) {
        MFWeChatLocalNotificationSetReason(reasonCode, @"no-username");
        return request;
    }
    if (materialDirectoryURL == nil) {
        MFWeChatLocalNotificationSetReason(reasonCode, @"material-unavailable");
        return request;
    }
    NSString *producerReason = nil;
    id produced = MFWeChatNotificationServiceContentByAttachingIdentityEnvelope(
        content, username, materialDirectoryURL, &producerReason);
    if (produced == nil) {
        MFWeChatLocalNotificationSetReason(reasonCode,
            producerReason ?: @"content-copy-failed");
        return request;
    }
    SEL factory = NSSelectorFromString(@"requestWithIdentifier:content:trigger:");
    Class requestClass = [request class];
    id identifier = MFWeChatLocalNotificationRead(request, @"identifier");
    if (![requestClass respondsToSelector:factory] ||
        ![identifier isKindOfClass:NSString.class]) {
        MFWeChatLocalNotificationSetReason(reasonCode, @"request-copy-unavailable");
        return request;
    }
    id trigger = MFWeChatLocalNotificationRead(request, @"trigger");
    id copy = nil;
    @try {
        copy = ((id (*)(id, SEL, id, id, id))(void *)objc_msgSend)(
            requestClass, factory, identifier, produced, trigger);
    } @catch (__unused NSException *exception) {
        copy = nil;
    }
    if (copy == nil) {
        MFWeChatLocalNotificationSetReason(reasonCode, @"request-copy-failed");
        return request;
    }
    MFWeChatLocalNotificationSetReason(reasonCode, @"attached");
    return copy;
}

NSArray<NSString *> *MFWeChatLocalNotificationUserInfoKeyNames(id userInfo) {
    if (![userInfo isKindOfClass:NSDictionary.class]) {
        return @[];
    }
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-"];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (id key in (NSDictionary *)userInfo) {
        NSString *name = [key isKindOfClass:NSString.class] ? key : nil;
        BOOL safe = name.length > 0 && name.length <= 32 &&
            [name rangeOfCharacterFromSet:allowed.invertedSet].location == NSNotFound;
        [names addObject:safe ? name : @"?"];
    }
    [names sortUsingSelector:@selector(compare:)];
    return names.count > 16 ? [names subarrayWithRange:NSMakeRange(0, 16)] : [names copy];
}

static void MFWeChatLocalNotificationAddRequest(id center, SEL selector,
                                                id request, id completion) {
    NSString *reason = nil;
    id admitted = request;
    @try {
        admitted = MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(
            request, MFNotificationIdentityAppGroupDirectoryURL(MFQuickReplyPlatformWeChat), &reason);
    } @catch (__unused NSException *exception) {
        admitted = request;
        reason = @"exception";
    }
    NSDictionary *userInfo = MFWeChatLocalNotificationUserInfo(request);
    NSString *username = [userInfo[@"u"] isKindOfClass:NSString.class] ?
        userInfo[@"u"] : nil;
    MFVerboseLog(@"[MeiFlow] wechat-local-notification-identity event=add-request envelopeAttached=%d reason=%@ usernameField=%d usernameLength=%lu userInfoKeys=%lu keyNames=%@ triggerPresent=%d identityLogged=0 keyLogged=0 pseudonymLogged=0 contentLogged=0",
          admitted != request, reason ?: @"", username != nil,
          (unsigned long)username.length, (unsigned long)userInfo.count,
          [MFWeChatLocalNotificationUserInfoKeyNames(userInfo)
              componentsJoinedByString:@","],
          MFWeChatLocalNotificationRead(request, @"trigger") != nil);
    MFWeChatLocalNotificationAddOriginal(center, selector, admitted ?: request,
                                         completion);
}

@implementation MFWeChatLocalNotificationIdentityProducer

+ (void)installIfPossible {
    if (!MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformWeChat)) {
        return;
    }
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class centerClass = NSClassFromString(@"UNUserNotificationCenter");
        SEL selector = NSSelectorFromString(
            @"addNotificationRequest:withCompletionHandler:");
        Method method = centerClass == Nil ? NULL :
            class_getInstanceMethod(centerClass, selector);
        const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
        char returnType[8] = {0};
        char requestType[8] = {0};
        char completionType[8] = {0};
        if (method != NULL) {
            method_getReturnType(method, returnType, sizeof(returnType));
            method_getArgumentType(method, 2, requestType, sizeof(requestType));
            method_getArgumentType(method, 3, completionType, sizeof(completionType));
        }
        BOOL contract = method != NULL &&
            method_getNumberOfArguments(method) == 4 &&
            strcmp(returnType, "v") == 0 && strcmp(requestType, "@") == 0 &&
            strncmp(completionType, "@?", 2) == 0;
        if (contract) {
            MFWeChatLocalNotificationAddOriginal =
                (MFWeChatLocalNotificationAddIMP)(void *)method_getImplementation(method);
            IMP captured = NULL;
            MFPrivateABIInstallHook(@"wechat-local-notification-identity-producer", centerClass, selector,
                            (IMP)MFWeChatLocalNotificationAddRequest, &captured);
            if (captured != NULL) {
                MFWeChatLocalNotificationAddOriginal =
                    (MFWeChatLocalNotificationAddIMP)(void *)captured;
            }
        }
        NSLog(@"[MeiFlow] wechat-local-notification-identity event=installed installed=%d contract=%d types=%s mainWeChatOnly=1",
              contract && MFWeChatLocalNotificationAddOriginal != NULL, contract,
              types ?: "");
    });
}

@end
