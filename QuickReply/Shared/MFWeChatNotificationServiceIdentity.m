#import "MFWeChatNotificationServiceIdentity.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../../Runtime/MFPrivateABI.h"

#import "MFABIContractMetadata.h"
#import "MFNotificationIdentityEnvelope.h"
#import "MFNotificationIdentityMaterial.h"

#import <objc/runtime.h>

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
#endif

static NSString * const MFWeChatNotificationServiceBundleIdentifier =
    @"com.tencent.xin.WeChatNotificationServiceExtension";
static NSString * const MFWeChatNotificationServiceProcessName =
    @"WeChatNotificationServiceExtension";
static NSString * const MFWeChatNotificationServiceBundlePathExtension =
    @"appex";
static NSUInteger const MFWeChatNotificationServiceMaximumTopLevelCount =
    256;

static MFWeChatNotificationServiceInnerIMP
    MFWeChatNotificationServiceOriginal;

BOOL MFWeChatNotificationServiceProcessIdentityMatches(
    NSString *bundleIdentifier,
    NSString *processName,
    NSString *bundlePathExtension
) {
    return [bundleIdentifier isEqualToString:
                MFWeChatNotificationServiceBundleIdentifier] &&
        [processName isEqualToString:
            MFWeChatNotificationServiceProcessName] &&
        [bundlePathExtension isEqualToString:
            MFWeChatNotificationServiceBundlePathExtension];
}

static NSArray<NSString *> *MFWeChatNotificationServiceKnownFieldNames(void) {
    static NSArray<NSString *> *names;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        names = @[@"u", @"url", @"id", @"t", @"nst"];
    });
    return names;
}

static NSDictionary<NSString *, id> *
MFWeChatNotificationServiceValueShape(id value) {
    NSString *kind = @"other";
    NSUInteger length = 0;
    BOOL empty = NO;
    BOOL hasControlCharacters = NO;
    if ([value isKindOfClass:NSString.class]) {
        NSString *string = value;
        kind = @"string";
        length = string.length;
        empty = string.length == 0;
        hasControlCharacters = [string rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound;
    } else if ([value isKindOfClass:NSData.class]) {
        kind = @"data";
        length = [(NSData *)value length];
        empty = length == 0;
    } else if ([value isKindOfClass:NSNumber.class]) {
        kind = @"number";
    } else if ([value isKindOfClass:NSDictionary.class]) {
        kind = @"dictionary";
        length = [(NSDictionary *)value count];
        empty = length == 0;
    } else if ([value isKindOfClass:NSArray.class]) {
        kind = @"array";
        length = [(NSArray *)value count];
        empty = length == 0;
    } else if (value == nil || value == NSNull.null) {
        kind = @"null";
        empty = YES;
    }
    return @{
        @"present": @(value != nil),
        @"class": value == nil ? @"" :
            (NSStringFromClass([value class]) ?: @""),
        @"kind": kind,
        @"length": @(length),
        @"empty": @(empty),
        @"hasControlCharacters": @(hasControlCharacters)
    };
}

NSDictionary<NSString *, id> *
MFWeChatNotificationServiceUserInfoShape(id userInfo) {
    NSDictionary *dictionary =
        [userInfo isKindOfClass:NSDictionary.class] ? userInfo : nil;
    NSUInteger topLevelCount = dictionary.count;
    NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *> *fields =
        [NSMutableDictionary dictionary];
    NSUInteger presentKnownFieldCount = 0;
    for (NSString *name in
            MFWeChatNotificationServiceKnownFieldNames()) {
        id value = dictionary[name];
        fields[name] = MFWeChatNotificationServiceValueShape(value);
        presentKnownFieldCount += value != nil;
    }
    return @{
        @"userInfoIsDictionary": @(dictionary != nil),
        @"topLevelCount": @(topLevelCount),
        @"topLevelOverLimit": @(
            topLevelCount >
                MFWeChatNotificationServiceMaximumTopLevelCount),
        @"knownFieldCount": @(presentKnownFieldCount),
        @"fields": [fields copy]
    };
}

NSArray<NSString *> *MFWeChatNotificationServiceShapeLogRows(
    NSDictionary<NSString *, id> *shape
) {
    if (![shape isKindOfClass:NSDictionary.class]) {
        return @[];
    }
    NSMutableArray<NSString *> *rows = [NSMutableArray arrayWithObject:
        [NSString stringWithFormat:
            @"scope=overall userInfoDictionary=%d topLevelCount=%lu topLevelOverLimit=%d knownFieldCount=%lu directKnownFieldsOnly=1",
            [shape[@"userInfoIsDictionary"] boolValue],
            (unsigned long)[shape[@"topLevelCount"] unsignedIntegerValue],
            [shape[@"topLevelOverLimit"] boolValue],
            (unsigned long)[shape[@"knownFieldCount"] unsignedIntegerValue]]];
    NSDictionary *fields = [shape[@"fields"] isKindOfClass:
        NSDictionary.class] ? shape[@"fields"] : @{};
    for (NSString *name in
            MFWeChatNotificationServiceKnownFieldNames()) {
        NSDictionary *field = [fields[name] isKindOfClass:
            NSDictionary.class] ? fields[name] : @{};
        if (![field[@"present"] boolValue]) {
            continue;
        }
        [rows addObject:[NSString stringWithFormat:
            @"scope=field field=%@ present=1 class=%@ kind=%@ length=%lu empty=%d hasControlCharacters=%d",
            name,
            field[@"class"] ?: @"",
            field[@"kind"] ?: @"",
            (unsigned long)[field[@"length"] unsignedIntegerValue],
            [field[@"empty"] boolValue],
            [field[@"hasControlCharacters"] boolValue]]];
    }
    return [rows copy];
}

void MFWeChatNotificationServiceObserveAndForwardInnerInvocation(
    id receiver,
    SEL selector,
    id content,
    id userInfo,
    MFWeChatNotificationServiceContentHandler handler,
    MFWeChatNotificationServiceInnerIMP original,
    MFWeChatNotificationServiceShapeObserver observer
) {
    NSDictionary<NSString *, id> *shape =
        MFWeChatNotificationServiceUserInfoShape(userInfo);
    if (observer != nil) {
        observer(shape);
    }
    if (original != NULL) {
        original(receiver, selector, content, userInfo, handler);
    }
}

@interface MFWeChatNotificationServiceForwardingGate : NSObject
@property (nonatomic, assign) BOOL forwarded;
@end

@implementation MFWeChatNotificationServiceForwardingGate
@end

MFWeChatNotificationServiceContentHandler
MFWeChatNotificationServiceWrapContentHandlerWithTransformer(
    MFWeChatNotificationServiceContentHandler handler,
    MFWeChatNotificationServiceContentTransformer transformer
) {
    if (handler == nil) {
        return nil;
    }
    MFWeChatNotificationServiceForwardingGate *gate =
        [MFWeChatNotificationServiceForwardingGate new];
    return ^(id content) {
        @synchronized (gate) {
            if (gate.forwarded) {
                return;
            }
            gate.forwarded = YES;
        }
        id transformed = transformer == nil ? nil : transformer(content);
        handler(transformed ?: content);
    };
}

static void MFWeChatNotificationServiceSetProducerReason(
    NSString **reasonCode,
    NSString *reason
) {
    if (reasonCode != NULL) {
        *reasonCode = reason;
    }
}

id MFWeChatNotificationServiceContentByAttachingIdentityEnvelope(
    id content,
    NSString *internalUsername,
    NSURL *materialDirectoryURL,
    NSString **reasonCode
) {
    MFWeChatNotificationServiceSetProducerReason(
        reasonCode, @"invalid-username");
    NSData *usernameData = [internalUsername
        dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
    if (![internalUsername isKindOfClass:NSString.class] ||
        internalUsername.length == 0 || internalUsername.length > 256 ||
        usernameData.length == 0 || usernameData.length > 512 ||
        [internalUsername rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        return nil;
    }
    MFWeChatNotificationServiceSetProducerReason(
        reasonCode, @"material-unavailable");
    MFNotificationIdentityKeyMaterial *material =
        MFLoadNotificationIdentityMaterialReadOnly(
            MFQuickReplyPlatformWeChat,
            materialDirectoryURL, nil);
    if (material == nil) {
        return nil;
    }
    NSData *pseudonym = MFWeChatNotificationUsernamePseudonym(
        material.key, internalUsername);
    if (pseudonym.length != 32) {
        MFWeChatNotificationServiceSetProducerReason(
            reasonCode, @"pseudonym-unavailable");
        return nil;
    }
    id produced =
        MFNotificationContentCopyByAddingIdentityEnvelope(
            MFQuickReplyPlatformWeChat,
            content, material.keyID, pseudonym);
    if (produced == nil) {
        MFWeChatNotificationServiceSetProducerReason(
            reasonCode, @"content-copy-failed");
        return nil;
    }
    MFWeChatNotificationServiceSetProducerReason(reasonCode, @"attached");
    return produced;
}

@interface MFWeChatNotificationServiceIdentity ()
@property (nonatomic, assign) BOOL installAttempted;
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, assign) uint64_t sequence;
@end

static void MFWeChatNotificationServiceHook(
    id receiver,
    SEL selector,
    id content,
    id userInfo,
    MFWeChatNotificationServiceContentHandler handler
) {
    MFWeChatNotificationServiceIdentity *probe =
        [MFWeChatNotificationServiceIdentity sharedProbe];
    uint64_t sequence = 0;
    @synchronized (probe) {
        probe.sequence += 1;
        sequence = probe.sequence;
    }
    NSDictionary *dictionary =
        [userInfo isKindOfClass:NSDictionary.class] ? userInfo : nil;
    NSString *username = [dictionary[@"u"]
        isKindOfClass:NSString.class] ? dictionary[@"u"] : nil;
    NSURL *materialDirectoryURL =
        MFNotificationIdentityAppGroupDirectoryURL(MFQuickReplyPlatformWeChat);
    MFWeChatNotificationServiceContentHandler wrappedHandler =
        MFWeChatNotificationServiceWrapContentHandlerWithTransformer(
            handler, ^id(id finalContent) {
                NSString *reason = nil;
                id produced =
                    MFWeChatNotificationServiceContentByAttachingIdentityEnvelope(
                        finalContent, username, materialDirectoryURL,
                        &reason);
                MFVerboseLog(@"[MeiFlow] wechat-notification-service-identity-probe event=identity-producer sequence=%llu identityProducer=1 notificationCopyOnly=1 envelopeAttached=%d reason=%@ originalContentUnchanged=1 originalNotificationMutated=0 notificationCopyMutated=%d extensionKeyReadOnly=1 sharedStateWritten=0 usernameLogged=0 keyLogged=0 keyIDLogged=0 pseudonymLogged=0 contentLogged=0",
                      (unsigned long long)sequence,
                      produced != nil,
                      reason ?: @"not-ready",
                      produced != nil);
                return produced ?: finalContent;
            });
    MFWeChatNotificationServiceObserveAndForwardInnerInvocation(
        receiver, selector, content, userInfo,
        wrappedHandler ?: handler,
        MFWeChatNotificationServiceOriginal,
        ^(NSDictionary<NSString *, id> *shape) {
            for (NSString *row in
                    MFWeChatNotificationServiceShapeLogRows(shape)) {
                MFVerboseLog(@"[MeiFlow] wechat-notification-service-identity-probe event=payload-shape phase=inner sequence=%llu %@ identityProducer=1 notificationCopyOnly=1 rawValueLogged=0 contentLogged=0 originalNotificationMutated=0 sharedStateWritten=0",
                      (unsigned long long)sequence, row);
            }
        });
    MFVerboseLog(@"[MeiFlow] wechat-notification-service-identity-probe event=inner-forwarded sequence=%llu originalForwarded=1 contentUnchanged=1 userInfoUnchanged=1 handlerWrapped=%d identityProducer=1 notificationCopyOnly=1 rawValueLogged=0 contentLogged=0 originalNotificationMutated=0 sharedStateWritten=0",
          (unsigned long long)sequence, wrappedHandler != nil);
}

@implementation MFWeChatNotificationServiceIdentity

+ (instancetype)sharedProbe {
    static MFWeChatNotificationServiceIdentity *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFWeChatNotificationServiceIdentity new];
    });
    return probe;
}

- (void)installIfPossible {
    @synchronized (self) {
        if (self.installAttempted) {
            return;
        }
        self.installAttempted = YES;
    }
    NSDictionary<NSString *, id> *outerContract =
        MFABIContractMetadataSnapshot(
            @"NotificationService",
            @"didReceiveNotificationRequest:withContentHandler:",
            NO,
            @"NotificationService",
            @"v32@0:8@16@?24",
            4,
            @"WeChatNotificationServiceExtension",
            nil);
    NSDictionary<NSString *, id> *innerContract =
        MFABIContractMetadataSnapshot(
            @"ChatMessageIntentHandler",
            @"handleNotificationContent:userInfo:contentHandler:",
            YES,
            @"ChatMessageIntentHandler",
            @"v40@0:8@16@24@?32",
            5,
            @"WeChatNotificationServiceExtension",
            nil);
    if (![outerContract[@"contract"] boolValue] ||
        ![innerContract[@"contract"] boolValue]) {
        NSLog(@"[MeiFlow] wechat-notification-service-identity-probe event=install-rejected outer=%@ inner=%@ identityProducer=0 notificationCopyOnly=1 rawValueLogged=0 contentLogged=0 originalNotificationMutated=0 sharedStateWritten=0",
              outerContract, innerContract);
        return;
    }

    Class handlerClass = NSClassFromString(@"ChatMessageIntentHandler");
    Class handlerMetaClass = object_getClass(handlerClass);
    SEL selector = NSSelectorFromString(
        @"handleNotificationContent:userInfo:contentHandler:");
    Method method = handlerMetaClass == Nil ? NULL :
        class_getInstanceMethod(handlerMetaClass, selector);
    IMP admittedImplementation = method == NULL ? NULL :
        method_getImplementation(method);
    if (handlerClass == Nil || handlerMetaClass == Nil || method == NULL ||
        admittedImplementation == NULL) {
        return;
    }

    MFWeChatNotificationServiceOriginal =
        (MFWeChatNotificationServiceInnerIMP)(void *)admittedImplementation;
    IMP capturedOriginal = NULL;
    MFPrivateABIInstallHook(@"wechat-notification-service-identity", handlerMetaClass, selector,
                    (IMP)MFWeChatNotificationServiceHook,
                    &capturedOriginal);
    if (capturedOriginal != NULL) {
        MFWeChatNotificationServiceOriginal =
            (MFWeChatNotificationServiceInnerIMP)(void *)capturedOriginal;
    }
    self.installed = MFWeChatNotificationServiceOriginal != NULL;
    NSLog(@"[MeiFlow] wechat-notification-service-identity-probe event=installed installed=%d exactBundle=1 exactProcess=1 extensionProcess=1 outerContract=1 innerContract=1 identityProducer=%d notificationCopyOnly=1 rawValueLogged=0 contentLogged=0 originalNotificationMutated=0 sharedStateWritten=0",
          self.installed, self.installed);
}

@end
