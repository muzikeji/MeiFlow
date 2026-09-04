#import "MFQQNotificationIdentityEnvelope.h"

#import "MFQQNotificationIdentityMaterial.h"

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

static NSUInteger const MFQQNotificationEnvelopeMaximumNodeCount = 48;
static NSUInteger const MFQQNotificationEnvelopeMaximumDepth = 5;
static NSUInteger const MFQQNotificationEnvelopeMaximumContainerChildren = 16;

static NSSet<NSString *> *MFQQNotificationIdentityEnvelopeKeys(void) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = [NSSet setWithArray:@[
            MFQQNotificationIdentityVersionKey,
            MFQQNotificationIdentityKeyIDKey,
            MFQQNotificationIdentityPseudonymKey
        ]];
    });
    return keys;
}

static NSUInteger MFQQNotificationIdentityNamespaceKeyCount(
    NSDictionary *userInfo
) {
    NSUInteger count = 0;
    for (id key in userInfo) {
        if ([key isKindOfClass:NSString.class] &&
            [(NSString *)key hasPrefix:MFQQNotificationIdentityNamespace]) {
            count += 1;
        }
    }
    return count;
}

NSDictionary<NSString *, id> *
MFQQNotificationUserInfoByAddingIdentityEnvelope(
    NSDictionary<NSString *, id> *userInfo,
    NSString *keyID,
    NSData *pseudonym
) {
    NSDictionary<NSString *, id> *base = userInfo ?: @{};
    if (![base isKindOfClass:NSDictionary.class] ||
        MFQQNotificationIdentityNamespaceKeyCount(base) != 0 ||
        MFQQNotificationPseudonymCandidateString(
            keyID, pseudonym).length == 0) {
        return nil;
    }
    NSMutableDictionary<NSString *, id> *updated =
        [NSMutableDictionary dictionaryWithDictionary:base];
    updated[MFQQNotificationIdentityVersionKey] = @1;
    updated[MFQQNotificationIdentityKeyIDKey] = [keyID copy];
    updated[MFQQNotificationIdentityPseudonymKey] = [pseudonym copy];
    return [updated copy];
}

NSString *MFQQNotificationPseudonymCandidateFromUserInfo(id userInfo) {
    NSDictionary *dictionary = [userInfo isKindOfClass:NSDictionary.class] ?
        userInfo : nil;
    if (dictionary == nil ||
        MFQQNotificationIdentityNamespaceKeyCount(dictionary) != 3) {
        return nil;
    }
    for (id key in dictionary) {
        if (![key isKindOfClass:NSString.class] ||
            ![(NSString *)key hasPrefix:MFQQNotificationIdentityNamespace]) {
            continue;
        }
        if (![MFQQNotificationIdentityEnvelopeKeys() containsObject:key]) {
            return nil;
        }
    }
    NSNumber *version =
        [dictionary[MFQQNotificationIdentityVersionKey]
            isKindOfClass:NSNumber.class] ?
            dictionary[MFQQNotificationIdentityVersionKey] : nil;
    NSString *keyID =
        [dictionary[MFQQNotificationIdentityKeyIDKey]
            isKindOfClass:NSString.class] ?
            dictionary[MFQQNotificationIdentityKeyIDKey] : nil;
    NSData *pseudonym =
        [dictionary[MFQQNotificationIdentityPseudonymKey]
            isKindOfClass:NSData.class] ?
            dictionary[MFQQNotificationIdentityPseudonymKey] : nil;
    if (version.integerValue != 1 || pseudonym.length != 32) {
        return nil;
    }
    return MFQQNotificationPseudonymCandidateString(keyID, pseudonym);
}

static Method MFQQNotificationIdentityMethod(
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

static id MFQQNotificationIdentityReadObject(id object, SEL selector) {
    if (MFQQNotificationIdentityMethod(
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

static BOOL MFQQNotificationIdentityObjectIsTraversable(id object) {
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

static BOOL MFQQNotificationIdentityHasTraversableChild(
    id object,
    NSArray<NSString *> *childSelectors
) {
    if ([object isKindOfClass:NSDictionary.class]) {
        for (id value in [(NSDictionary *)object allValues]) {
            if (MFQQNotificationIdentityObjectIsTraversable(value)) {
                return YES;
            }
        }
        return NO;
    }
    if ([object isKindOfClass:NSArray.class]) {
        for (id value in (NSArray *)object) {
            if (MFQQNotificationIdentityObjectIsTraversable(value)) {
                return YES;
            }
        }
        return NO;
    }
    for (NSString *selectorName in childSelectors) {
        id child = MFQQNotificationIdentityReadObject(
            object, NSSelectorFromString(selectorName));
        if (child != object &&
            MFQQNotificationIdentityObjectIsTraversable(child)) {
            return YES;
        }
    }
    return NO;
}

id MFQQNotificationContentCopyByAddingIdentityEnvelope(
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
    if (MFQQNotificationIdentityMethod(
            content, mutableCopySelector, "@16@0:8", 2) == NULL) {
        return nil;
    }
    id userInfo = MFQQNotificationIdentityReadObject(
        content, userInfoSelector);
    NSDictionary<NSString *, id> *updated =
        MFQQNotificationUserInfoByAddingIdentityEnvelope(
            [userInfo isKindOfClass:NSDictionary.class] ? userInfo : @{},
            keyID,
            pseudonym);
    if (updated == nil) {
        return nil;
    }

    id (*sendObject)(id, SEL) = (id (*)(id, SEL))(void *)objc_msgSend;
    id copy = nil;
    @try {
        copy = sendObject(content, mutableCopySelector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
    if (copy == nil || copy == content ||
        MFQQNotificationIdentityMethod(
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
        MFQQNotificationPseudonymCandidateFromUserInfo(
            MFQQNotificationIdentityReadObject(copy, userInfoSelector));
    return candidate.length > 0 ? copy : nil;
}

@interface MFQQNotificationIdentityEnvelopeResolution ()
@property (nonatomic, assign, readwrite) NSUInteger visitedNodeCount;
@property (nonatomic, assign, readwrite) NSUInteger envelopeCount;
@property (nonatomic, assign, readwrite) NSUInteger validEnvelopeCount;
@property (nonatomic, assign, readwrite) BOOL traversalTruncated;
@property (nonatomic, assign, readwrite) BOOL ambiguous;
@property (nonatomic, copy, readwrite, nullable) NSString *candidate;
- (instancetype)initPrivate;
@end

@implementation MFQQNotificationIdentityEnvelopeResolution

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

MFQQNotificationIdentityEnvelopeResolution *
MFQQResolveNotificationIdentityEnvelope(id rootObject) {
    MFQQNotificationIdentityEnvelopeResolution *resolution =
        [[MFQQNotificationIdentityEnvelopeResolution alloc] initPrivate];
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
             index < MFQQNotificationEnvelopeMaximumNodeCount;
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
                MFQQNotificationIdentityNamespaceKeyCount(dictionary);
            if (namespaceCount > 0) {
                resolution.envelopeCount += 1;
                NSString *candidate =
                    MFQQNotificationPseudonymCandidateFromUserInfo(dictionary);
                if (candidate.length > 0) {
                    resolution.validEnvelopeCount += 1;
                    [candidates addObject:candidate];
                }
            }
        }
        if (depth >= MFQQNotificationEnvelopeMaximumDepth) {
            resolution.traversalTruncated =
                resolution.traversalTruncated ||
                MFQQNotificationIdentityHasTraversableChild(
                    object, childSelectors);
            continue;
        }

        void (^enqueue)(id) = ^(id child) {
            if (!MFQQNotificationIdentityObjectIsTraversable(child) ||
                child == object ||
                queue.count >= MFQQNotificationEnvelopeMaximumNodeCount) {
                if (MFQQNotificationIdentityObjectIsTraversable(child) &&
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
                        MFQQNotificationEnvelopeMaximumContainerChildren) {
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
                        MFQQNotificationEnvelopeMaximumContainerChildren) {
                    resolution.traversalTruncated = YES;
                    break;
                }
                enqueue(value);
                childCount += 1;
            }
            continue;
        }
        for (NSString *selectorName in childSelectors) {
            id child = MFQQNotificationIdentityReadObject(
                object, NSSelectorFromString(selectorName));
            if (child != nil && child != object) {
                enqueue(child);
            }
        }
    }
    if (queue.count > MFQQNotificationEnvelopeMaximumNodeCount) {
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
