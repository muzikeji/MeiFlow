#import "MFWeChatNotificationIdentityProbe.h"

#import <objc/message.h>
#import <objc/runtime.h>

static const NSUInteger MFWeChatNotificationMaximumNodeCount = 64;
static const NSUInteger MFWeChatNotificationMaximumDepth = 6;
static const NSUInteger MFWeChatNotificationMaximumContainerChildren = 16;
static const NSUInteger MFWeChatNotificationMaximumSchemaEntries = 48;
static const NSUInteger MFWeChatNotificationMaximumMatchPaths = 8;
static const NSUInteger MFNotificationMaximumFingerprintEntries = 24;

static id MFWeChatNotificationObjectByCallingSelector(
    id object,
    NSString *selectorName
) {
    if (object == nil || selectorName.length == 0) {
        return nil;
    }
    SEL selector = NSSelectorFromString(selectorName);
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

static NSString *MFWeChatNotificationSafeDictionaryKey(
    id key,
    NSUInteger index
) {
    static NSSet<NSString *> *allowedKeys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        allowedKeys = [NSSet setWithArray:@[
            @"aps", @"context", @"userInfo", @"payload", @"notification",
            @"request", @"action", @"defaultAction", @"url", @"launchURL",
            @"username", @"userName", @"fromUser", @"fromUserName",
            @"session", @"sessionID", @"sessionId", @"conversation",
            @"conversationID", @"conversationId", @"chat", @"chatID",
            @"chatId", @"identifier", @"recordID", @"publisherBulletinID",
            @"categoryID", @"categoryIdentifier", @"threadIdentifier",
            @"threadID", @"targetContentIdentifier"
        ]];
    });
    if ([key isKindOfClass:NSString.class] &&
        [allowedKeys containsObject:key]) {
        return key;
    }
    NSUInteger length = [key isKindOfClass:NSString.class] ?
        [(NSString *)key length] : 0;
    return [NSString stringWithFormat:@"key%lu(type=%@,length=%lu)",
            (unsigned long)index,
            NSStringFromClass([key class]) ?: @"nil",
            (unsigned long)length];
}

static BOOL MFNotificationPathMayIdentifyConversation(NSString *path) {
    NSString *lower = path.lowercaseString;
    for (NSString *token in @[
            @"threadidentifier", @"targetcontentidentifier",
            @"conversationid", @"sessionid", @"chatid", @"username",
            @"fromuser", @"recordid", @"bulletinid", @"categoryid",
            @"identifier", @"launchurl", @"defaultaction"
        ]) {
        if ([lower containsString:token]) {
            return YES;
        }
    }
    return NO;
}

static void MFWeChatNotificationAppendSchema(
    NSMutableArray<NSString *> *schema,
    NSString *path,
    id value
) {
    if (schema.count >= MFWeChatNotificationMaximumSchemaEntries) {
        return;
    }
    NSString *type = NSStringFromClass([value class]) ?: @"nil";
    if ([value isKindOfClass:NSString.class]) {
        [schema addObject:[NSString stringWithFormat:@"%@=%@(length=%lu)",
            path, type, (unsigned long)[(NSString *)value length]]];
    } else if ([value isKindOfClass:NSData.class]) {
        [schema addObject:[NSString stringWithFormat:@"%@=%@(bytes=%lu)",
            path, type, (unsigned long)[(NSData *)value length]]];
    } else if ([value isKindOfClass:NSDictionary.class] ||
               [value isKindOfClass:NSArray.class] ||
               [value isKindOfClass:NSSet.class]) {
        [schema addObject:[NSString stringWithFormat:@"%@=%@(count=%lu)",
            path, type, (unsigned long)[value count]]];
    } else if ([value isKindOfClass:NSURL.class]) {
        NSURL *URL = value;
        NSURLComponents *components = [NSURLComponents
            componentsWithURL:URL resolvingAgainstBaseURL:NO];
        [schema addObject:[NSString stringWithFormat:
            @"%@=%@(scheme=%d host=%d pathParts=%lu queryItems=%lu fragment=%d)",
            path,
            type,
            components.scheme.length > 0,
            components.host.length > 0,
            (unsigned long)URL.pathComponents.count,
            (unsigned long)components.queryItems.count,
            components.fragment.length > 0]];
    } else {
        [schema addObject:[NSString stringWithFormat:@"%@=%@", path, type]];
    }
}

NSDictionary<NSString *, id> *MFWeChatNotificationIdentityDiagnostic(
    id rootObject,
    MFWeChatNotificationIdentityMatcher _Nullable matcher
) {
    return MFWeChatNotificationIdentityDiagnosticWithFingerprintProvider(
        rootObject, matcher, nil
    );
}

NSDictionary<NSString *, id> *
MFWeChatNotificationIdentityDiagnosticWithFingerprintProvider(
    id rootObject,
    MFWeChatNotificationIdentityMatcher _Nullable matcher,
    MFNotificationIdentityFingerprintProvider _Nullable fingerprintProvider
) {
    if (rootObject == nil) {
        return @{
            @"visitedNodeCount": @0,
            @"stringCandidateCount": @0,
            @"URLComponentCandidateCount": @0,
            @"uniqueMatchCount": @0,
            @"matchedPaths": @[],
            @"schema": @[],
            @"candidateFingerprints": @[]
        };
    }

    NSArray<NSString *> *objectSelectors = @[
        @"notificationRequest", @"request", @"bulletin", @"bulletinRequest",
        @"notificationContent", @"content", @"representedObject",
        @"notification", @"context", @"defaultAction", @"userInfo"
    ];
    NSArray<NSString *> *valueSelectors = @[
        @"publisherBulletinID", @"recordID", @"bulletinID", @"categoryID",
        @"categoryIdentifier", @"threadIdentifier", @"threadID",
        @"targetContentIdentifier", @"identifier", @"launchURL",
        @"launchBundleID"
    ];
    NSMutableArray<NSDictionary<NSString *, id> *> *queue =
        [NSMutableArray arrayWithObject:@{
            @"object": rootObject,
            @"path": @"root",
            @"depth": @0
        }];
    NSHashTable *visited = [NSHashTable hashTableWithOptions:
        NSHashTableObjectPointerPersonality];
    NSMutableArray<NSString *> *schema = [NSMutableArray array];
    NSMutableArray<NSString *> *matchedPaths = [NSMutableArray array];
    NSMutableSet<NSString *> *matchedHandles = [NSMutableSet set];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidateFingerprints =
        [NSMutableArray array];
    __block NSUInteger stringCandidateCount = 0;
    __block NSUInteger URLComponentCandidateCount = 0;

    void (^inspectCandidate)(NSString *, NSString *, BOOL) = ^(
        NSString *candidate,
        NSString *path,
        BOOL URLComponent
    ) {
        if (![candidate isKindOfClass:NSString.class] ||
            candidate.length == 0 || candidate.length > 2048) {
            return;
        }
        if (URLComponent) {
            URLComponentCandidateCount += 1;
        } else {
            stringCandidateCount += 1;
        }
        if (fingerprintProvider != nil &&
            candidateFingerprints.count <
                MFNotificationMaximumFingerprintEntries &&
            MFNotificationPathMayIdentifyConversation(path)) {
            NSString *fingerprint = fingerprintProvider(candidate);
            if ([fingerprint isKindOfClass:NSString.class] &&
                fingerprint.length > 0 && fingerprint.length <= 64) {
                [candidateFingerprints addObject:@{
                    @"path": path ?: @"",
                    @"fingerprint": fingerprint,
                    @"length": @(candidate.length),
                    @"URLComponent": @(URLComponent)
                }];
            }
        }
        if (matcher == nil) {
            return;
        }
        NSString *handle = matcher(candidate);
        if (handle.length == 0) {
            NSString *decoded = [candidate stringByRemovingPercentEncoding];
            if (decoded.length > 0 && ![decoded isEqualToString:candidate]) {
                handle = matcher(decoded);
            }
        }
        if (handle.length == 0) {
            return;
        }
        [matchedHandles addObject:handle];
        if (matchedPaths.count < MFWeChatNotificationMaximumMatchPaths &&
            ![matchedPaths containsObject:path]) {
            [matchedPaths addObject:path];
        }
    };

    void (^inspectURL)(NSURL *, NSString *) = ^(NSURL *URL, NSString *path) {
        if (![URL isKindOfClass:NSURL.class]) {
            return;
        }
        NSURLComponents *components = [NSURLComponents
            componentsWithURL:URL resolvingAgainstBaseURL:NO];
        inspectCandidate(components.host, [path stringByAppendingString:@".host"], YES);
        inspectCandidate(components.fragment,
                         [path stringByAppendingString:@".fragment"], YES);
        NSUInteger pathIndex = 0;
        for (NSString *component in URL.pathComponents) {
            if (pathIndex >= MFWeChatNotificationMaximumContainerChildren) {
                break;
            }
            inspectCandidate(component,
                [path stringByAppendingFormat:@".path[%lu]",
                    (unsigned long)pathIndex], YES);
            pathIndex += 1;
        }
        NSUInteger queryIndex = 0;
        for (NSURLQueryItem *item in components.queryItems) {
            if (queryIndex >= MFWeChatNotificationMaximumContainerChildren) {
                break;
            }
            NSString *queryPath = [path stringByAppendingFormat:
                @".query[%lu](nameLength=%lu)",
                (unsigned long)queryIndex,
                (unsigned long)item.name.length];
            inspectCandidate(item.value, queryPath, YES);
            queryIndex += 1;
        }
    };

    for (NSUInteger queueIndex = 0;
         queueIndex < queue.count &&
             queueIndex < MFWeChatNotificationMaximumNodeCount;
         queueIndex += 1) {
        NSDictionary<NSString *, id> *entry = queue[queueIndex];
        id object = entry[@"object"];
        NSString *path = entry[@"path"];
        NSUInteger depth = [entry[@"depth"] unsignedIntegerValue];
        if (object == nil || [visited containsObject:object]) {
            continue;
        }
        [visited addObject:object];
        MFWeChatNotificationAppendSchema(schema, path, object);

        if ([object isKindOfClass:NSString.class]) {
            inspectCandidate(object, path, NO);
            continue;
        }
        if ([object isKindOfClass:NSURL.class]) {
            inspectURL(object, path);
            continue;
        }
        if (depth >= MFWeChatNotificationMaximumDepth) {
            continue;
        }

        void (^enqueue)(id, NSString *) = ^(id child, NSString *childPath) {
            if (child == nil || child == object ||
                queue.count >= MFWeChatNotificationMaximumNodeCount) {
                return;
            }
            [queue addObject:@{
                @"object": child,
                @"path": childPath,
                @"depth": @(depth + 1)
            }];
        };

        if ([object isKindOfClass:NSDictionary.class]) {
            NSUInteger childIndex = 0;
            for (id key in [(NSDictionary *)object allKeys]) {
                if (childIndex >= MFWeChatNotificationMaximumContainerChildren) {
                    break;
                }
                id value = [(NSDictionary *)object objectForKey:key];
                NSString *keyName = MFWeChatNotificationSafeDictionaryKey(
                    key, childIndex);
                enqueue(value, [path stringByAppendingFormat:@".%@", keyName]);
                childIndex += 1;
            }
            continue;
        }
        if ([object isKindOfClass:NSArray.class] ||
            [object isKindOfClass:NSSet.class]) {
            NSArray *values = [object isKindOfClass:NSArray.class] ? object :
                [(NSSet *)object allObjects];
            NSUInteger childCount = MIN(values.count,
                MFWeChatNotificationMaximumContainerChildren);
            for (NSUInteger childIndex = 0; childIndex < childCount;
                 childIndex += 1) {
                enqueue(values[childIndex], [path stringByAppendingFormat:
                    @"[%lu]", (unsigned long)childIndex]);
            }
            continue;
        }

        for (NSString *selectorName in objectSelectors) {
            id child = MFWeChatNotificationObjectByCallingSelector(
                object, selectorName);
            if (child != nil) {
                enqueue(child, [path stringByAppendingFormat:@".%@",
                    selectorName]);
            }
        }
        for (NSString *selectorName in valueSelectors) {
            id value = MFWeChatNotificationObjectByCallingSelector(
                object, selectorName);
            if (value == nil) {
                continue;
            }
            NSString *valuePath = [path stringByAppendingFormat:@".%@",
                selectorName];
            enqueue(value, valuePath);
        }
    }

    NSArray<NSString *> *sortedHandles = [matchedHandles.allObjects
        sortedArrayUsingSelector:@selector(compare:)];
    NSMutableDictionary<NSString *, id> *result = [@{
        @"visitedNodeCount": @(visited.count),
        @"stringCandidateCount": @(stringCandidateCount),
        @"URLComponentCandidateCount": @(URLComponentCandidateCount),
        @"uniqueMatchCount": @(sortedHandles.count),
        @"matchedPaths": [matchedPaths copy],
        @"schema": [schema copy],
        @"candidateFingerprints": [candidateFingerprints copy]
    } mutableCopy];
    if (sortedHandles.count == 1) {
        result[@"matchedOpaqueHandle"] = sortedHandles.firstObject;
    }
    return [result copy];
}
