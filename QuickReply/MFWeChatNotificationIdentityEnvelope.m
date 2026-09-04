#import "MFWeChatNotificationIdentityEnvelope.h"

#import "MFWeChatNotificationIdentityMaterial.h"

#import <objc/message.h>
#import <objc/runtime.h>

NSString * const MFWeChatNotificationIdentityNamespace =
    @"com.xcode.meiflow.wechat.notificationIdentity.";
NSString * const MFWeChatNotificationIdentityVersionKey =
    @"com.xcode.meiflow.wechat.notificationIdentity.version";
NSString * const MFWeChatNotificationIdentityKeyIDKey =
    @"com.xcode.meiflow.wechat.notificationIdentity.keyID";
NSString * const MFWeChatNotificationIdentityPseudonymKey =
    @"com.xcode.meiflow.wechat.notificationIdentity.pseudonym";

static NSUInteger const MFWeChatNotificationEnvelopeMaximumNodeCount = 48;
static NSUInteger const MFWeChatNotificationEnvelopeMaximumDepth = 5;
static NSUInteger const MFWeChatNotificationEnvelopeMaximumContainerChildren =
    16;

static NSSet<NSString *> *MFWeChatNotificationIdentityEnvelopeKeys(void) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = [NSSet setWithArray:@[
            MFWeChatNotificationIdentityVersionKey,
            MFWeChatNotificationIdentityKeyIDKey,
            MFWeChatNotificationIdentityPseudonymKey
        ]];
    });
    return keys;
}

static NSUInteger MFWeChatNotificationIdentityNamespaceKeyCount(
    NSDictionary *userInfo
) {
    NSUInteger count = 0;
    for (id key in userInfo) {
        if ([key isKindOfClass:NSString.class] &&
            [(NSString *)key hasPrefix:
                MFWeChatNotificationIdentityNamespace]) {
            count += 1;
        }
    }
    return count;
}

NSDictionary<NSString *, id> *
MFWeChatNotificationUserInfoByAddingIdentityEnvelope(
    NSDictionary<NSString *, id> *userInfo,
    NSString *keyID,
    NSData *pseudonym
) {
    NSDictionary<NSString *, id> *base = userInfo ?: @{};
    if (![base isKindOfClass:NSDictionary.class] ||
        MFWeChatNotificationIdentityNamespaceKeyCount(base) != 0 ||
        MFWeChatNotificationPseudonymCandidateString(
            keyID, pseudonym).length == 0) {
        return nil;
    }
    NSMutableDictionary<NSString *, id> *updated =
        [NSMutableDictionary dictionaryWithDictionary:base];
    updated[MFWeChatNotificationIdentityVersionKey] = @1;
    updated[MFWeChatNotificationIdentityKeyIDKey] = [keyID copy];
    updated[MFWeChatNotificationIdentityPseudonymKey] = [pseudonym copy];
    return [updated copy];
}

NSString *MFWeChatNotificationPseudonymCandidateFromUserInfo(id userInfo) {
    NSDictionary *dictionary =
        [userInfo isKindOfClass:NSDictionary.class] ? userInfo : nil;
    if (dictionary == nil ||
        MFWeChatNotificationIdentityNamespaceKeyCount(dictionary) != 3) {
        return nil;
    }
    for (id key in dictionary) {
        if (![key isKindOfClass:NSString.class] ||
            ![(NSString *)key hasPrefix:
                MFWeChatNotificationIdentityNamespace]) {
            continue;
        }
        if (![MFWeChatNotificationIdentityEnvelopeKeys()
                containsObject:key]) {
            return nil;
        }
    }
    NSNumber *version =
        [dictionary[MFWeChatNotificationIdentityVersionKey]
            isKindOfClass:NSNumber.class] ?
            dictionary[MFWeChatNotificationIdentityVersionKey] : nil;
    NSString *keyID =
        [dictionary[MFWeChatNotificationIdentityKeyIDKey]
            isKindOfClass:NSString.class] ?
            dictionary[MFWeChatNotificationIdentityKeyIDKey] : nil;
    NSData *pseudonym =
        [dictionary[MFWeChatNotificationIdentityPseudonymKey]
            isKindOfClass:NSData.class] ?
            dictionary[MFWeChatNotificationIdentityPseudonymKey] : nil;
    if (version.integerValue != 1 || pseudonym.length != 32) {
        return nil;
    }
    return MFWeChatNotificationPseudonymCandidateString(
        keyID, pseudonym);
}

static Method MFWeChatNotificationIdentityMethod(
    id object,
    SEL selector,
    const char *expectedTypes,
    unsigned int expectedArguments
) {
    if (object == nil || selector == NULL || expectedTypes == NULL) {
        return NULL;
    }
    Method method = class_getInstanceMethod([object class], selector);
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    return types != NULL && strcmp(types, expectedTypes) == 0 &&
        method_getNumberOfArguments(method) == expectedArguments ?
        method : NULL;
}

static id MFWeChatNotificationIdentityReadObject(id object, SEL selector) {
    if (MFWeChatNotificationIdentityMethod(
            object, selector, "@16@0:8", 2) == NULL) {
        return nil;
    }
    id (*sendObject)(id, SEL) =
        (id (*)(id, SEL))(void *)objc_msgSend;
    @try {
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

id MFWeChatNotificationContentCopyByAddingIdentityEnvelope(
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
    if (MFWeChatNotificationIdentityMethod(
            content, mutableCopySelector, "@16@0:8", 2) == NULL) {
        return nil;
    }
    id userInfo = MFWeChatNotificationIdentityReadObject(
        content, userInfoSelector);
    NSDictionary<NSString *, id> *updated =
        MFWeChatNotificationUserInfoByAddingIdentityEnvelope(
            [userInfo isKindOfClass:NSDictionary.class] ? userInfo : @{},
            keyID, pseudonym);
    if (updated == nil) {
        return nil;
    }
    id (*sendObject)(id, SEL) =
        (id (*)(id, SEL))(void *)objc_msgSend;
    id copy = nil;
    @try {
        copy = sendObject(content, mutableCopySelector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
    if (copy == nil || copy == content ||
        MFWeChatNotificationIdentityMethod(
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
        MFWeChatNotificationPseudonymCandidateFromUserInfo(
            MFWeChatNotificationIdentityReadObject(
                copy, userInfoSelector));
    return candidate.length > 0 ? copy : nil;
}

static BOOL MFWeChatNotificationIdentityObjectIsTraversable(id object) {
    return object != nil && object != NSNull.null &&
        ![object isKindOfClass:NSString.class] &&
        ![object isKindOfClass:NSNumber.class] &&
        ![object isKindOfClass:NSData.class] &&
        ![object isKindOfClass:NSDate.class] &&
        ![object isKindOfClass:NSURL.class];
}

static BOOL MFWeChatNotificationIdentityHasTraversableChild(
    id object,
    NSArray<NSString *> *childSelectors
) {
    if ([object isKindOfClass:NSDictionary.class]) {
        for (id value in [(NSDictionary *)object allValues]) {
            if (MFWeChatNotificationIdentityObjectIsTraversable(value)) {
                return YES;
            }
        }
        return NO;
    }
    if ([object isKindOfClass:NSArray.class]) {
        for (id value in (NSArray *)object) {
            if (MFWeChatNotificationIdentityObjectIsTraversable(value)) {
                return YES;
            }
        }
        return NO;
    }
    for (NSString *selectorName in childSelectors) {
        id child = MFWeChatNotificationIdentityReadObject(
            object, NSSelectorFromString(selectorName));
        if (child != object &&
            MFWeChatNotificationIdentityObjectIsTraversable(child)) {
            return YES;
        }
    }
    return NO;
}

@interface MFWeChatNotificationIdentityEnvelopeResolution ()
@property (nonatomic, assign, readwrite) NSUInteger visitedNodeCount;
@property (nonatomic, assign, readwrite) NSUInteger envelopeCount;
@property (nonatomic, assign, readwrite) NSUInteger validEnvelopeCount;
@property (nonatomic, assign, readwrite) BOOL traversalTruncated;
@property (nonatomic, assign, readwrite) BOOL ambiguous;
@property (nonatomic, copy, readwrite, nullable) NSString *candidate;
- (instancetype)initPrivate;
@end

@implementation MFWeChatNotificationIdentityEnvelopeResolution

- (instancetype)initPrivate {
    return [super init];
}

- (NSString *)description {
    return [NSString stringWithFormat:
        @"visitedNodeCount=%lu envelopeCount=%lu validEnvelopeCount=%lu traversalTruncated=%d ambiguous=%d candidatePresent=%d candidateLogged=0",
        (unsigned long)self.visitedNodeCount,
        (unsigned long)self.envelopeCount,
        (unsigned long)self.validEnvelopeCount,
        self.traversalTruncated, self.ambiguous,
        self.candidate.length > 0];
}

@end

MFWeChatNotificationIdentityEnvelopeResolution *
MFWeChatResolveNotificationIdentityEnvelope(id rootObject) {
    MFWeChatNotificationIdentityEnvelopeResolution *resolution =
        [[MFWeChatNotificationIdentityEnvelopeResolution alloc]
            initPrivate];
    if (rootObject == nil) {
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
             index < MFWeChatNotificationEnvelopeMaximumNodeCount;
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
                MFWeChatNotificationIdentityNamespaceKeyCount(dictionary);
            if (namespaceCount > 0) {
                resolution.envelopeCount += 1;
                NSString *candidate =
                    MFWeChatNotificationPseudonymCandidateFromUserInfo(
                        dictionary);
                if (candidate.length > 0) {
                    resolution.validEnvelopeCount += 1;
                    [candidates addObject:candidate];
                }
            }
        }
        if (depth >= MFWeChatNotificationEnvelopeMaximumDepth) {
            resolution.traversalTruncated =
                resolution.traversalTruncated ||
                MFWeChatNotificationIdentityHasTraversableChild(
                    object, childSelectors);
            continue;
        }
        void (^enqueue)(id) = ^(id child) {
            if (!MFWeChatNotificationIdentityObjectIsTraversable(child) ||
                child == object ||
                queue.count >=
                    MFWeChatNotificationEnvelopeMaximumNodeCount) {
                if (MFWeChatNotificationIdentityObjectIsTraversable(child) &&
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
                        MFWeChatNotificationEnvelopeMaximumContainerChildren) {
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
                        MFWeChatNotificationEnvelopeMaximumContainerChildren) {
                    resolution.traversalTruncated = YES;
                    break;
                }
                enqueue(value);
                childCount += 1;
            }
            continue;
        }
        for (NSString *selectorName in childSelectors) {
            id child = MFWeChatNotificationIdentityReadObject(
                object, NSSelectorFromString(selectorName));
            if (child != nil && child != object) {
                enqueue(child);
            }
        }
    }
    if (queue.count > MFWeChatNotificationEnvelopeMaximumNodeCount) {
        resolution.traversalTruncated = YES;
    }
    resolution.ambiguous = resolution.validEnvelopeCount != 1;
    if (!resolution.traversalTruncated &&
        resolution.validEnvelopeCount == 1 && candidates.count == 1) {
        resolution.candidate = candidates.firstObject;
        resolution.ambiguous = NO;
    }
    return resolution;
}
