#import "MFQQNotificationServiceIdentityProbe.h"

#import "MFABIContractMetadata.h"
#import "MFNotificationIdentityEnvelope.h"
#import "MFNotificationIdentityMaterial.h"
#import "MFQQNotificationServiceProtobufProbe.h"

#import <objc/message.h>
#import <objc/runtime.h>

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class targetClass, SEL selector,
                            IMP hook, IMP *original);
#endif

static NSString * const MFQQNotificationServiceBundleIdentifier =
    @"com.tencent.mqq.notificationService";
static NSString * const MFQQNotificationServiceProcessName =
    @"QQNotificationService";
static NSString * const MFQQNotificationServiceBundlePathExtension =
    @"appex";
static NSUInteger const MFQQNotificationServiceMaximumNodeCount = 64;
static NSUInteger const MFQQNotificationServiceMaximumDepth = 4;
static NSUInteger const MFQQNotificationServiceMaximumContainerChildren = 16;

typedef void (*MFQQNotificationServiceIMP)(
    id receiver,
    SEL selector,
    id request,
    MFQQNotificationServiceContentHandler _Nullable handler
);

static MFQQNotificationServiceIMP MFQQNotificationServiceOriginal;

BOOL MFQQNotificationServiceProcessIdentityMatches(
    NSString *bundleIdentifier,
    NSString *processName,
    NSString *bundlePathExtension
) {
    return [bundleIdentifier isEqualToString:
                MFQQNotificationServiceBundleIdentifier] &&
        [processName isEqualToString:MFQQNotificationServiceProcessName] &&
        [bundlePathExtension isEqualToString:
            MFQQNotificationServiceBundlePathExtension];
}

static NSArray<NSString *> *MFQQNotificationServiceKnownFieldNames(void) {
    static NSArray<NSString *> *names;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        names = @[
            @"acme", @"fromUin", @"fromUIN", @"isGroup", @"groupCode",
            @"msgType", @"messageType", @"chatType"
        ];
    });
    return names;
}

static BOOL MFQQNotificationServiceStringIsDecimal(NSString *value) {
    if (![value isKindOfClass:NSString.class] || value.length == 0) {
        return NO;
    }
    static NSCharacterSet *nonDecimalCharacters;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        nonDecimalCharacters = NSCharacterSet.decimalDigitCharacterSet.invertedSet;
    });
    return [value rangeOfCharacterFromSet:nonDecimalCharacters].location ==
        NSNotFound;
}

static NSDictionary<NSString *, id> *
MFQQNotificationServiceValueShape(id value, NSUInteger depth) {
    NSString *kind = @"other";
    NSUInteger length = 0;
    BOOL digitOnly = NO;
    NSString *category = @"other";

    if ([value isKindOfClass:NSString.class]) {
        NSString *string = value;
        kind = @"string";
        length = string.length;
        digitOnly = MFQQNotificationServiceStringIsDecimal(string);
        category = string.length == 0 ? @"empty" :
            (digitOnly ? @"decimal" : @"other");
    } else if ([value isKindOfClass:NSData.class]) {
        kind = @"data";
        length = [(NSData *)value length];
        category = length == 0 ? @"empty" : @"nonempty";
    } else if ([value isKindOfClass:NSNumber.class]) {
        kind = @"number";
        category = [(NSNumber *)value doubleValue] == 0.0 ?
            @"zero" : @"nonzero";
    } else if ([value isKindOfClass:NSDictionary.class]) {
        kind = @"dictionary";
        length = [(NSDictionary *)value count];
        category = length == 0 ? @"empty" : @"nonempty";
    } else if ([value isKindOfClass:NSArray.class]) {
        kind = @"array";
        length = [(NSArray *)value count];
        category = length == 0 ? @"empty" : @"nonempty";
    } else if (value == NSNull.null || value == nil) {
        kind = @"null";
        category = @"null";
    }

    return @{
        @"class": value == nil ? @"" :
            (NSStringFromClass([value class]) ?: @""),
        @"kind": kind,
        @"length": @(length),
        @"digitOnly": @(digitOnly),
        @"category": category,
        @"minimumDepth": @(depth)
    };
}

static NSMutableDictionary<NSString *, id> *
MFQQNotificationServiceEmptyFieldShape(void) {
    return [NSMutableDictionary dictionaryWithDictionary:@{
        @"present": @NO,
        @"occurrenceCount": @0,
        @"class": @"",
        @"kind": @"absent",
        @"length": @0,
        @"digitOnly": @NO,
        @"category": @"absent",
        @"minimumDepth": @0,
        @"consistent": @YES
    }];
}

static void MFQQNotificationServiceRecordField(
    NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, id> *> *fields,
    NSString *name,
    id value,
    NSUInteger depth
) {
    NSMutableDictionary<NSString *, id> *field = fields[name];
    if (field == nil) {
        return;
    }
    NSDictionary<NSString *, id> *candidate =
        MFQQNotificationServiceValueShape(value, depth);
    NSUInteger occurrenceCount = [field[@"occurrenceCount"] unsignedIntegerValue];
    if (occurrenceCount == 0) {
        field[@"present"] = @YES;
        field[@"class"] = candidate[@"class"];
        field[@"kind"] = candidate[@"kind"];
        field[@"length"] = candidate[@"length"];
        field[@"digitOnly"] = candidate[@"digitOnly"];
        field[@"category"] = candidate[@"category"];
        field[@"minimumDepth"] = candidate[@"minimumDepth"];
    } else {
        for (NSString *key in @[
                @"class", @"kind", @"length", @"digitOnly", @"category"
            ]) {
            if (![field[key] isEqual:candidate[key]]) {
                field[@"consistent"] = @NO;
                break;
            }
        }
        NSUInteger minimumDepth = [field[@"minimumDepth"] unsignedIntegerValue];
        if (depth < minimumDepth) {
            field[@"minimumDepth"] = @(depth);
        }
    }
    field[@"occurrenceCount"] = @(occurrenceCount + 1);
}

NSDictionary<NSString *, id> *MFQQNotificationServiceUserInfoShape(
    id userInfo
) {
    NSArray<NSString *> *knownFieldNames =
        MFQQNotificationServiceKnownFieldNames();
    NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, id> *> *fields =
        [NSMutableDictionary dictionary];
    for (NSString *name in knownFieldNames) {
        fields[name] = MFQQNotificationServiceEmptyFieldShape();
    }

    BOOL rootIsDictionary = [userInfo isKindOfClass:NSDictionary.class];
    NSUInteger topLevelCount = rootIsDictionary ?
        [(NSDictionary *)userInfo count] : 0;
    NSMutableArray<NSDictionary<NSString *, id> *> *queue =
        [NSMutableArray array];
    if ([userInfo isKindOfClass:NSDictionary.class] ||
        [userInfo isKindOfClass:NSArray.class]) {
        [queue addObject:@{@"object": userInfo, @"depth": @0}];
    }
    NSHashTable *visited = [NSHashTable hashTableWithOptions:
        NSHashTableObjectPointerPersonality];
    BOOL traversalTruncated = NO;
    NSUInteger visitedNodeCount = 0;

    for (NSUInteger queueIndex = 0;
         queueIndex < queue.count &&
             queueIndex < MFQQNotificationServiceMaximumNodeCount;
         queueIndex += 1) {
        NSDictionary<NSString *, id> *entry = queue[queueIndex];
        id object = entry[@"object"];
        NSUInteger depth = [entry[@"depth"] unsignedIntegerValue];
        if (object == nil || [visited containsObject:object]) {
            continue;
        }
        [visited addObject:object];
        visitedNodeCount += 1;

        if ([object isKindOfClass:NSDictionary.class]) {
            NSDictionary *dictionary = object;
            for (NSString *name in knownFieldNames) {
                id value = dictionary[name];
                if (value != nil) {
                    MFQQNotificationServiceRecordField(
                        fields, name, value, depth);
                }
            }
            if (depth >= MFQQNotificationServiceMaximumDepth) {
                traversalTruncated = traversalTruncated || dictionary.count > 0;
                continue;
            }
            NSUInteger childCount = 0;
            for (id value in dictionary.allValues) {
                if (![value isKindOfClass:NSDictionary.class] &&
                    ![value isKindOfClass:NSArray.class]) {
                    continue;
                }
                if (childCount >=
                        MFQQNotificationServiceMaximumContainerChildren ||
                    queue.count >= MFQQNotificationServiceMaximumNodeCount) {
                    traversalTruncated = YES;
                    break;
                }
                [queue addObject:@{
                    @"object": value,
                    @"depth": @(depth + 1)
                }];
                childCount += 1;
            }
            continue;
        }

        NSArray *array = object;
        if (depth >= MFQQNotificationServiceMaximumDepth) {
            traversalTruncated = traversalTruncated || array.count > 0;
            continue;
        }
        NSUInteger childCount = 0;
        for (id value in array) {
            if (![value isKindOfClass:NSDictionary.class] &&
                ![value isKindOfClass:NSArray.class]) {
                continue;
            }
            if (childCount >= MFQQNotificationServiceMaximumContainerChildren ||
                queue.count >= MFQQNotificationServiceMaximumNodeCount) {
                traversalTruncated = YES;
                break;
            }
            [queue addObject:@{
                @"object": value,
                @"depth": @(depth + 1)
            }];
            childCount += 1;
        }
    }
    if (queue.count > MFQQNotificationServiceMaximumNodeCount) {
        traversalTruncated = YES;
    }

    return @{
        @"userInfoIsDictionary": @(rootIsDictionary),
        @"topLevelCount": @(topLevelCount),
        @"visitedNodeCount": @(visitedNodeCount),
        @"traversalTruncated": @(traversalTruncated),
        @"fields": [NSDictionary dictionaryWithDictionary:fields]
    };
}

NSArray<NSString *> *MFQQNotificationServiceShapeLogRows(
    NSDictionary<NSString *, id> *shape
) {
    if (![shape isKindOfClass:NSDictionary.class]) {
        return @[
            @"scope=overall userInfoDictionary=0 topLevelCount=0 visitedNodeCount=0 traversalTruncated=0"
        ];
    }
    NSMutableArray<NSString *> *rows = [NSMutableArray arrayWithObject:
        [NSString stringWithFormat:
            @"scope=overall userInfoDictionary=%d topLevelCount=%lu visitedNodeCount=%lu traversalTruncated=%d",
            [shape[@"userInfoIsDictionary"] boolValue],
            (unsigned long)[shape[@"topLevelCount"] unsignedIntegerValue],
            (unsigned long)[shape[@"visitedNodeCount"] unsignedIntegerValue],
            [shape[@"traversalTruncated"] boolValue]]];
    NSDictionary<NSString *, id> *fields =
        [shape[@"fields"] isKindOfClass:NSDictionary.class] ?
            shape[@"fields"] : @{};
    for (NSString *name in MFQQNotificationServiceKnownFieldNames()) {
        NSDictionary<NSString *, id> *field =
            [fields[name] isKindOfClass:NSDictionary.class] ?
                fields[name] : nil;
        if (![field[@"present"] boolValue]) {
            continue;
        }
        [rows addObject:[NSString stringWithFormat:
            @"scope=field field=%@ occurrences=%lu class=%@ kind=%@ length=%lu digitOnly=%d category=%@ minimumDepth=%lu consistent=%d",
            name,
            (unsigned long)[field[@"occurrenceCount"] unsignedIntegerValue],
            field[@"class"] ?: @"",
            field[@"kind"] ?: @"other",
            (unsigned long)[field[@"length"] unsignedIntegerValue],
            [field[@"digitOnly"] boolValue],
            field[@"category"] ?: @"other",
            (unsigned long)[field[@"minimumDepth"] unsignedIntegerValue],
            [field[@"consistent"] boolValue]]];
    }
    return [rows copy];
}

@interface MFQQNotificationServiceForwardingGate : NSObject
@property (nonatomic, assign) BOOL claimed;
@end

@implementation MFQQNotificationServiceForwardingGate
@end

MFQQNotificationServiceContentHandler
MFQQNotificationServiceWrapContentHandler(
    MFQQNotificationServiceContentHandler handler,
    MFQQNotificationServiceContentObserver observer
) {
    return MFQQNotificationServiceWrapContentHandlerWithTransformer(
        handler, observer, nil);
}

MFQQNotificationServiceContentHandler
MFQQNotificationServiceWrapContentHandlerWithTransformer(
    MFQQNotificationServiceContentHandler handler,
    MFQQNotificationServiceContentObserver observer,
    MFQQNotificationServiceContentTransformer transformer
) {
    if (handler == nil) {
        return nil;
    }
    MFQQNotificationServiceForwardingGate *gate =
        [MFQQNotificationServiceForwardingGate new];
    return [^(id content) {
        BOOL willForward = NO;
        @synchronized (gate) {
            if (!gate.claimed) {
                gate.claimed = YES;
                willForward = YES;
            }
        }
        if (observer != nil) {
            observer(content, willForward);
        }
        if (willForward) {
            id transformed = transformer == nil ? nil :
                transformer(content);
            handler(transformed ?: content);
        }
    } copy];
}

static id MFQQNotificationServiceReadObjectProperty(id object, SEL selector) {
    if (object == nil || selector == NULL ||
        ![object respondsToSelector:selector]) {
        return nil;
    }
    Method method = class_getInstanceMethod([object class], selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || types[0] != '@' ||
        method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (id (*)(id, SEL))(void *)objc_msgSend;
    @try {
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFQQNotificationServiceUserInfoForRequest(id request) {
    id content = MFQQNotificationServiceReadObjectProperty(
        request, NSSelectorFromString(@"content"));
    return MFQQNotificationServiceReadObjectProperty(
        content, NSSelectorFromString(@"userInfo"));
}

static id MFQQNotificationServiceUserInfoForContent(id content) {
    return MFQQNotificationServiceReadObjectProperty(
        content, NSSelectorFromString(@"userInfo"));
}

static void MFQQNotificationServiceSetProducerReason(
    NSString **reasonCode,
    NSString *reason
) {
    if (reasonCode != NULL) {
        *reasonCode = reason;
    }
}

id MFQQNotificationServiceContentByAttachingIdentityEnvelope(
    id content,
    NSURL *materialDirectoryURL,
    uint64_t referenceUnixTime,
    NSString **reasonCode
) {
    MFQQNotificationServiceSetProducerReason(
        reasonCode, @"format-invalid");
    id userInfo = MFQQNotificationServiceUserInfoForContent(content);
    id acme = [userInfo isKindOfClass:NSDictionary.class] ?
        [(NSDictionary *)userInfo objectForKey:@"acme"] : nil;
    MFQQNotificationServiceAcmeProbeResult *result =
        MFQQNotificationServiceInspectAcme(acme);
    NSString *admissionReason = nil;
    uint64_t peerUIN =
        MFQQNotificationServiceValidatedThreePartPeerUIN(
            result, referenceUnixTime, &admissionReason);
    if (peerUIN == 0) {
        MFQQNotificationServiceSetProducerReason(
            reasonCode, admissionReason ?: @"format-invalid");
        return nil;
    }

    NSError *keyError = nil;
    MFNotificationIdentityKeyMaterial *material =
        MFLoadNotificationIdentityMaterialReadOnly(
            MFQuickReplyPlatformQQ,
            materialDirectoryURL, &keyError);
    if (material == nil) {
        MFQQNotificationServiceSetProducerReason(
            reasonCode, @"key-unavailable");
        return nil;
    }
    NSData *pseudonym = MFQQNotificationPeerUINPseudonym(
        material.key, peerUIN);
    id copiedContent =
        MFNotificationContentCopyByAddingIdentityEnvelope(
            MFQuickReplyPlatformQQ,
            content, material.keyID, pseudonym);
    if (copiedContent == nil) {
        MFQQNotificationServiceSetProducerReason(
            reasonCode, @"envelope-failed");
        return nil;
    }
    MFQQNotificationServiceSetProducerReason(reasonCode, @"attached");
    return copiedContent;
}

static NSDictionary<NSString *, id> *
MFQQNotificationServiceShapeForRequest(id request) {
    return MFQQNotificationServiceUserInfoShape(
        MFQQNotificationServiceUserInfoForRequest(request));
}

static NSDictionary<NSString *, id> *
MFQQNotificationServiceShapeForContent(id content) {
    return MFQQNotificationServiceUserInfoShape(
        MFQQNotificationServiceUserInfoForContent(content));
}

static void MFQQNotificationServiceLogProtobufShape(
    NSString *phase,
    uint64_t sequence,
    id userInfo
) {
    id acme = [userInfo isKindOfClass:NSDictionary.class] ?
        [(NSDictionary *)userInfo objectForKey:@"acme"] : nil;
    MFQQNotificationServiceAcmeProbeResult *result =
        MFQQNotificationServiceInspectAcme(acme);
    for (NSString *row in
            MFQQNotificationServiceProtobufLogRows(result)) {
        NSLog(@"[MeiFlow] qq-notification-service-identity-probe event=protobuf-shape phase=%@ sequence=%llu %@ observerOnly=1 rawValueLogged=0 contentLogged=0 notificationMutated=0 sharedStateWritten=0",
              phase,
              (unsigned long long)sequence,
              row);
    }
}

@interface MFQQNotificationServiceIdentityProbe ()
@property (nonatomic, assign) BOOL installAttempted;
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, assign) uint64_t sequence;
- (uint64_t)nextSequence;
@end

static void MFQQNotificationServiceHook(
    id receiver,
    SEL selector,
    id request,
    MFQQNotificationServiceContentHandler handler
) {
    MFQQNotificationServiceIdentityProbe *probe =
        [MFQQNotificationServiceIdentityProbe sharedProbe];
    uint64_t sequence = [probe nextSequence];
    NSDictionary<NSString *, id> *inputShape =
        MFQQNotificationServiceShapeForRequest(request);
    for (NSString *row in
            MFQQNotificationServiceShapeLogRows(inputShape)) {
        NSLog(@"[MeiFlow] qq-notification-service-identity-probe event=payload-shape phase=input sequence=%llu %@ handlerPresent=%d observerOnly=1 rawValueLogged=0 contentLogged=0 notificationMutated=0 sharedStateWritten=0",
              (unsigned long long)sequence,
              row,
              handler != nil);
    }
    MFQQNotificationServiceLogProtobufShape(
        @"input",
        sequence,
        MFQQNotificationServiceUserInfoForRequest(request));

    MFQQNotificationServiceContentHandler wrappedHandler =
        MFQQNotificationServiceWrapContentHandlerWithTransformer(
            handler,
            ^(id content, BOOL willForward) {
                NSDictionary<NSString *, id> *outputShape =
                    MFQQNotificationServiceShapeForContent(content);
                for (NSString *row in
                        MFQQNotificationServiceShapeLogRows(outputShape)) {
                    NSLog(@"[MeiFlow] qq-notification-service-identity-probe event=payload-shape phase=output sequence=%llu %@ handlerWillForward=%d duplicateSuppressed=%d observerOnly=1 rawValueLogged=0 contentLogged=0 notificationMutated=0 sharedStateWritten=0",
                          (unsigned long long)sequence,
                          row,
                          willForward,
                          !willForward);
                }
                MFQQNotificationServiceLogProtobufShape(
                    @"output",
                    sequence,
                    MFQQNotificationServiceUserInfoForContent(content));
            },
            ^id(id content) {
                NSURL *directoryURL =
                    MFNotificationIdentityAppGroupDirectoryURL(MFQuickReplyPlatformQQ);
                NSString *reason = nil;
                uint64_t now = (uint64_t)floor(
                    NSDate.date.timeIntervalSince1970);
                id produced = directoryURL == nil ? nil :
                    MFQQNotificationServiceContentByAttachingIdentityEnvelope(
                        content, directoryURL, now, &reason);
                if (directoryURL == nil) {
                    reason = @"group-container-unavailable";
                }
                NSLog(@"[MeiFlow] qq-notification-service-identity-probe event=identity-producer envelopeAttached=%d reason=%@ originalContentForwarded=%d notificationMutated=%d extensionKeyReadOnly=1 sharedStateWritten=0 peerUINLogged=0 keyLogged=0 keyIDLogged=0 pseudonymLogged=0 contentLogged=0",
                      produced != nil,
                      reason ?: @"producer-failed",
                      produced == nil,
                      produced != nil);
                return produced;
            });
    MFQQNotificationServiceOriginal(
        receiver, selector, request, wrappedHandler);
}

@implementation MFQQNotificationServiceIdentityProbe

+ (instancetype)sharedProbe {
    static MFQQNotificationServiceIdentityProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFQQNotificationServiceIdentityProbe new];
    });
    return probe;
}

- (uint64_t)nextSequence {
    @synchronized (self) {
        self.sequence += 1;
        return self.sequence;
    }
}

- (void)installIfPossible {
    @synchronized (self) {
        if (self.installAttempted) {
            return;
        }
        self.installAttempted = YES;
    }

    NSDictionary<NSString *, id> *contract =
        MFABIContractMetadataSnapshot(
            @"NotificationService",
            @"didReceiveNotificationRequest:withContentHandler:",
            NO,
            @"NotificationService",
            @"v32@0:8@16@?24",
            4,
            @"QQNotificationService",
            nil);
    if (![contract[@"contract"] boolValue]) {
        NSLog(@"[MeiFlow] qq-notification-service-identity-probe event=install-rejected contract=%@ observerOnly=1 rawValueLogged=0 contentLogged=0 notificationMutated=0 sharedStateWritten=0",
              contract);
        return;
    }

    Class serviceClass = NSClassFromString(@"NotificationService");
    SEL selector = NSSelectorFromString(
        @"didReceiveNotificationRequest:withContentHandler:");
    Method method = class_getInstanceMethod(serviceClass, selector);
    IMP admittedImplementation = method == NULL ? NULL :
        method_getImplementation(method);
    if (serviceClass == Nil || method == NULL ||
        admittedImplementation == NULL) {
        return;
    }

    MFQQNotificationServiceOriginal =
        (MFQQNotificationServiceIMP)(void *)admittedImplementation;
    IMP capturedOriginal = NULL;
    MSHookMessageEx(serviceClass, selector,
                    (IMP)MFQQNotificationServiceHook,
                    &capturedOriginal);
    if (capturedOriginal != NULL) {
        MFQQNotificationServiceOriginal =
            (MFQQNotificationServiceIMP)(void *)capturedOriginal;
    }
    self.installed = MFQQNotificationServiceOriginal != NULL;
    NSLog(@"[MeiFlow] qq-notification-service-identity-probe event=installed installed=%d exactBundle=1 exactProcess=1 extensionProcess=1 observerOnly=1 rawValueLogged=0 contentLogged=0 notificationMutated=0 sharedStateWritten=0",
          self.installed);
}

@end
