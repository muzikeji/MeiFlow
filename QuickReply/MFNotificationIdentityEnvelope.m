#import "MFNotificationIdentityEnvelope.h"

#import "MFNotificationIdentityMaterial.h"

#import <objc/message.h>
#import <objc/runtime.h>

NSString * const MFQQNotificationIdentityNamespace =
    @"com.xcode.meiflow.qq.notificationIdentity.";
NSString * const MFQQNotificationIdentityVersionKey =
    @"com.xcode.meiflow.qq.notificationIdentity.version";
NSString * const MFQQNotificationIdentityKeyIDKey =
    @"com.xcode.meiflow.qq.notificationIdentity.keyID";
NSString * const MFQQNotificationIdentityPseudonymKey =
    @"com.xcode.meiflow.qq.notificationIdentity.pseudonym";
NSString * const MFWeChatNotificationIdentityNamespace =
    @"com.xcode.meiflow.wechat.notificationIdentity.";
NSString * const MFWeChatNotificationIdentityVersionKey =
    @"com.xcode.meiflow.wechat.notificationIdentity.version";
NSString * const MFWeChatNotificationIdentityKeyIDKey =
    @"com.xcode.meiflow.wechat.notificationIdentity.keyID";
NSString * const MFWeChatNotificationIdentityPseudonymKey =
    @"com.xcode.meiflow.wechat.notificationIdentity.pseudonym";

static NSUInteger const MFNotificationEnvelopeMaximumNodeCount = 48;
static NSUInteger const MFNotificationEnvelopeMaximumDepth = 5;
static NSUInteger const MFNotificationEnvelopeMaximumContainerChildren = 16;

static NSDictionary<NSString *, NSString *> *MFNotificationIdentityEnvelopeFormat(
    MFQuickReplyPlatform platform
) {
    switch (platform) {
        case MFQuickReplyPlatformQQ:
            return @{
                @"namespace": MFQQNotificationIdentityNamespace,
                @"version": MFQQNotificationIdentityVersionKey,
                @"keyID": MFQQNotificationIdentityKeyIDKey,
                @"pseudonym": MFQQNotificationIdentityPseudonymKey
            };
        case MFQuickReplyPlatformWeChat:
            return @{
                @"namespace": MFWeChatNotificationIdentityNamespace,
                @"version": MFWeChatNotificationIdentityVersionKey,
                @"keyID": MFWeChatNotificationIdentityKeyIDKey,
                @"pseudonym": MFWeChatNotificationIdentityPseudonymKey
            };
        case MFQuickReplyPlatformDouyin:
        case MFQuickReplyPlatformUnknown:
            return nil;
    }
    return nil;
}

static NSUInteger MFNotificationIdentityNamespaceKeyCount(
    NSDictionary<NSString *, NSString *> *format,
    NSDictionary *userInfo
) {
    NSUInteger count = 0;
    for (id key in userInfo) {
        if ([key isKindOfClass:NSString.class] &&
            [(NSString *)key hasPrefix:format[@"namespace"]]) {
            count += 1;
        }
    }
    return count;
}

NSDictionary<NSString *, id> *MFNotificationUserInfoByAddingIdentityEnvelope(
    MFQuickReplyPlatform platform,
    NSDictionary<NSString *, id> *userInfo,
    NSString *keyID,
    NSData *pseudonym
) {
    NSDictionary<NSString *, NSString *> *format = MFNotificationIdentityEnvelopeFormat(platform);
    NSDictionary<NSString *, id> *base = userInfo ?: @{};
    if (format == nil || ![base isKindOfClass:NSDictionary.class] ||
        MFNotificationIdentityNamespaceKeyCount(format, base) != 0 ||
        MFNotificationPseudonymCandidateString(platform, keyID, pseudonym).length == 0) {
        return nil;
    }
    NSMutableDictionary<NSString *, id> *updated =
        [NSMutableDictionary dictionaryWithDictionary:base];
    updated[format[@"version"]] = @1;
    updated[format[@"keyID"]] = [keyID copy];
    updated[format[@"pseudonym"]] = [pseudonym copy];
    return [updated copy];
}

NSString *MFNotificationPseudonymCandidateFromUserInfo(
    MFQuickReplyPlatform platform,
    id userInfo
) {
    NSDictionary<NSString *, NSString *> *format = MFNotificationIdentityEnvelopeFormat(platform);
    NSDictionary *dictionary = [userInfo isKindOfClass:NSDictionary.class] ?
        userInfo : nil;
    if (format == nil || dictionary == nil ||
        MFNotificationIdentityNamespaceKeyCount(format, dictionary) != 3) {
        return nil;
    }
    NSSet<NSString *> *envelopeKeys = [NSSet setWithArray:@[
        format[@"version"], format[@"keyID"], format[@"pseudonym"]
    ]];
    for (id key in dictionary) {
        if (![key isKindOfClass:NSString.class] ||
            ![(NSString *)key hasPrefix:format[@"namespace"]]) {
            continue;
        }
        if (![envelopeKeys containsObject:key]) {
            return nil;
        }
    }
    NSNumber *version = [dictionary[format[@"version"]] isKindOfClass:NSNumber.class] ?
        dictionary[format[@"version"]] : nil;
    NSString *keyID = [dictionary[format[@"keyID"]] isKindOfClass:NSString.class] ?
        dictionary[format[@"keyID"]] : nil;
    NSData *pseudonym = [dictionary[format[@"pseudonym"]] isKindOfClass:NSData.class] ?
        dictionary[format[@"pseudonym"]] : nil;
    if (version.integerValue != 1 || pseudonym.length != 32) {
        return nil;
    }
    return MFNotificationPseudonymCandidateString(platform, keyID, pseudonym);
}

static Method MFNotificationIdentityMethod(
    id object,
    SEL selector,
    const char *expectedTypes,
    unsigned int expectedArguments
) {
    if (object == nil || selector == NULL || expectedTypes == NULL) {
        return NULL;
    }
    Method method = class_getInstanceMethod([object class], selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || strcmp(types, expectedTypes) != 0 ||
        method_getNumberOfArguments(method) != expectedArguments) {
        return NULL;
    }
    return method;
}

static id MFNotificationIdentityReadObject(id object, SEL selector) {
    if (MFNotificationIdentityMethod(
            object, selector, "@16@0:8", 2) == NULL) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (id (*)(id, SEL))(void *)objc_msgSend;
    @try {
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFNotificationIdentityObjectIsTraversable(id object) {
    if (object == nil || object == NSNull.null ||
        [object isKindOfClass:NSString.class] ||
        [object isKindOfClass:NSNumber.class] ||
        [object isKindOfClass:NSData.class] ||
        [object isKindOfClass:NSDate.class] ||
        [object isKindOfClass:NSURL.class]) {
        return NO;
    }
    return YES;
}

static BOOL MFNotificationIdentityHasTraversableChild(
    id object,
    NSArray<NSString *> *childSelectors
) {
    if ([object isKindOfClass:NSDictionary.class]) {
        for (id value in [(NSDictionary *)object allValues]) {
            if (MFNotificationIdentityObjectIsTraversable(value)) {
                return YES;
            }
        }
        return NO;
    }
    if ([object isKindOfClass:NSArray.class]) {
        for (id value in (NSArray *)object) {
            if (MFNotificationIdentityObjectIsTraversable(value)) {
                return YES;
            }
        }
        return NO;
    }
    for (NSString *selectorName in childSelectors) {
        id child = MFNotificationIdentityReadObject(
            object, NSSelectorFromString(selectorName));
        if (child != object &&
            MFNotificationIdentityObjectIsTraversable(child)) {
            return YES;
        }
    }
    return NO;
}

id MFNotificationContentCopyByAddingIdentityEnvelope(
    MFQuickReplyPlatform platform,
    id content,
    NSString *keyID,
    NSData *pseudonym
) {
    if (content == nil) {
        return nil;
    }
    SEL mutableCopySelector = NSSelectorFromString(@"mutableCopy");
    SEL userInfoSelector = NSSelectorFromString(@"userInfo");
    SEL setUserInfoSelector = NSSelectorFromString(@"setUserInfo:");
    if (MFNotificationIdentityMethod(
            content, mutableCopySelector, "@16@0:8", 2) == NULL) {
        return nil;
    }
    id userInfo = MFNotificationIdentityReadObject(
        content, userInfoSelector);
    NSDictionary<NSString *, id> *updated =
        MFNotificationUserInfoByAddingIdentityEnvelope(
            platform,
            [userInfo isKindOfClass:NSDictionary.class] ? userInfo : @{},
            keyID,
            pseudonym);
    if (updated == nil) {
        return nil;
    }

    // mutableCopy is copy family and returns +1; take it over, or every
    // notification leaks its mutable content copy in the host process.
    void *(*sendNewObject)(id, SEL) = (void *(*)(id, SEL))(void *)objc_msgSend;
    id copy = nil;
    @try {
        copy = (__bridge_transfer id)sendNewObject(content, mutableCopySelector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
    if (copy == nil || copy == content ||
        MFNotificationIdentityMethod(
            copy, setUserInfoSelector, "v24@0:8@16", 3) == NULL) {
        return nil;
    }
    void (*sendVoidObject)(id, SEL, id) =
        (void (*)(id, SEL, id))(void *)objc_msgSend;
    @try {
        sendVoidObject(copy, setUserInfoSelector, updated);
    } @catch (__unused NSException *exception) {
        return nil;
    }
    NSString *candidate =
        MFNotificationPseudonymCandidateFromUserInfo(
            platform, MFNotificationIdentityReadObject(copy, userInfoSelector));
    return candidate.length > 0 ? copy : nil;
}

@interface MFNotificationIdentityEnvelopeResolution ()
@property (nonatomic, assign, readwrite) NSUInteger visitedNodeCount;
@property (nonatomic, assign, readwrite) NSUInteger envelopeCount;
@property (nonatomic, assign, readwrite) NSUInteger validEnvelopeCount;
@property (nonatomic, assign, readwrite) BOOL traversalTruncated;
@property (nonatomic, assign, readwrite) BOOL ambiguous;
@property (nonatomic, copy, readwrite, nullable) NSString *candidate;
- (instancetype)initPrivate;
@end

@implementation MFNotificationIdentityEnvelopeResolution

- (instancetype)initPrivate {
    return [super init];
}

- (NSString *)description {
    return [NSString stringWithFormat:
        @"visitedNodeCount=%lu envelopeCount=%lu validEnvelopeCount=%lu traversalTruncated=%d ambiguous=%d candidatePresent=%d candidateLogged=0",
        (unsigned long)self.visitedNodeCount,
        (unsigned long)self.envelopeCount,
        (unsigned long)self.validEnvelopeCount,
        self.traversalTruncated,
        self.ambiguous,
        self.candidate.length > 0];
}

@end

MFNotificationIdentityEnvelopeResolution *
MFResolveNotificationIdentityEnvelope(MFQuickReplyPlatform platform, id rootObject) {
    MFNotificationIdentityEnvelopeResolution *resolution =
        [[MFNotificationIdentityEnvelopeResolution alloc] initPrivate];
    NSDictionary<NSString *, NSString *> *format = MFNotificationIdentityEnvelopeFormat(platform);
    if (rootObject == nil || format == nil) {
        return resolution;
    }
    NSArray<NSString *> *childSelectors = @[
        @"notificationRequest", @"request", @"bulletin",
        @"bulletinRequest", @"notificationContent", @"content",
        @"representedObject", @"context", @"userInfo"
    ];
    NSMutableArray<NSDictionary<NSString *, id> *> *queue =
        [NSMutableArray arrayWithObject:@{
            @"object": rootObject,
            @"depth": @0
        }];
    NSHashTable *visited = [NSHashTable hashTableWithOptions:
        NSHashTableObjectPointerPersonality];
    NSMutableArray<NSString *> *candidates = [NSMutableArray array];

    for (NSUInteger index = 0;
         index < queue.count &&
             index < MFNotificationEnvelopeMaximumNodeCount;
         index += 1) {
        NSDictionary<NSString *, id> *entry = queue[index];
        id object = entry[@"object"];
        NSUInteger depth = [entry[@"depth"] unsignedIntegerValue];
        if (object == nil || [visited containsObject:object]) {
            continue;
        }
        [visited addObject:object];
        resolution.visitedNodeCount += 1;

        if ([object isKindOfClass:NSDictionary.class]) {
            NSDictionary *dictionary = object;
            NSUInteger namespaceCount =
                MFNotificationIdentityNamespaceKeyCount(format, dictionary);
            if (namespaceCount > 0) {
                resolution.envelopeCount += 1;
                NSString *candidate =
                    MFNotificationPseudonymCandidateFromUserInfo(platform, dictionary);
                if (candidate.length > 0) {
                    resolution.validEnvelopeCount += 1;
                    [candidates addObject:candidate];
                }
            }
        }
        if (depth >= MFNotificationEnvelopeMaximumDepth) {
            resolution.traversalTruncated =
                resolution.traversalTruncated ||
                MFNotificationIdentityHasTraversableChild(
                    object, childSelectors);
            continue;
        }

        void (^enqueue)(id) = ^(id child) {
            if (!MFNotificationIdentityObjectIsTraversable(child) ||
                child == object ||
                queue.count >= MFNotificationEnvelopeMaximumNodeCount) {
                if (MFNotificationIdentityObjectIsTraversable(child) &&
                    child != object) {
                    resolution.traversalTruncated = YES;
                }
                return;
            }
            [queue addObject:@{
                @"object": child,
                @"depth": @(depth + 1)
            }];
        };

        if ([object isKindOfClass:NSDictionary.class]) {
            NSUInteger childCount = 0;
            for (id value in [(NSDictionary *)object allValues]) {
                if (![value isKindOfClass:NSDictionary.class] &&
                    ![value isKindOfClass:NSArray.class]) {
                    continue;
                }
                if (childCount >=
                        MFNotificationEnvelopeMaximumContainerChildren) {
                    resolution.traversalTruncated = YES;
                    break;
                }
                enqueue(value);
                childCount += 1;
            }
            continue;
        }
        if ([object isKindOfClass:NSArray.class]) {
            NSUInteger childCount = 0;
            for (id value in (NSArray *)object) {
                if (![value isKindOfClass:NSDictionary.class] &&
                    ![value isKindOfClass:NSArray.class]) {
                    continue;
                }
                if (childCount >=
                        MFNotificationEnvelopeMaximumContainerChildren) {
                    resolution.traversalTruncated = YES;
                    break;
                }
                enqueue(value);
                childCount += 1;
            }
            continue;
        }
        for (NSString *selectorName in childSelectors) {
            id child = MFNotificationIdentityReadObject(
                object, NSSelectorFromString(selectorName));
            if (child != nil && child != object) {
                enqueue(child);
            }
        }
    }
    if (queue.count > MFNotificationEnvelopeMaximumNodeCount) {
        resolution.traversalTruncated = YES;
    }
    resolution.ambiguous = resolution.validEnvelopeCount != 1;
    if (!resolution.traversalTruncated &&
        resolution.validEnvelopeCount == 1 &&
        candidates.count == 1) {
        resolution.candidate = candidates.firstObject;
        resolution.ambiguous = NO;
    }
    return resolution;
}
