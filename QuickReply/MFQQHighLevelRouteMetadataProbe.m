#import "MFQQHighLevelRouteMetadataProbe.h"

#import <dlfcn.h>
#import <objc/runtime.h>
#include <math.h>

static NSUInteger const MFQQRouteProbeMaximumClassCount = 200000;

static NSArray<NSDictionary<NSString *, NSString *> *> *
MFQQRouteProbeCandidates(void) {
    return @[
        @{@"id": @"peer-internal", @"selector":
            @"_openPeerAIOInternalWithChatType:peerUid:"},
        @{@"id": @"open-chat-type", @"selector":
            @"openAIOWithChatType:peerUid:viewController:"},
        @{@"id": @"jump-uid-uin", @"selector":
            @"jumpToNTAIOViewControllerWithUid:uin:nick:"},
        @{@"id": @"jump-uin", @"selector":
            @"jumpToNTAIOViewControllerWithUin:nick:"},
        @{@"id": @"jump-c2c-uin", @"selector":
            @"jumpToNTC2CAIOViewControllerWithUin:nick:"},
        @{@"id": @"open-peer-uid", @"selector":
            @"openPeerAIOWithUid:peerUid:"},
        @{@"id": @"open-peer-uin", @"selector":
            @"openPeerAIO:peerUin:"},
        @{@"id": @"open-peer", @"selector": @"openPeerAIO:"},
        @{@"id": @"open-chat", @"selector": @"openChatWithUin:uid:"},
        @{@"id": @"navigate-message", @"selector":
            @"navigateToMessageWithUid:peerUid:msgSeq:msgRandom:"},
        @{@"id": @"action-jump", @"selector":
            @"actionJumpNewAIO:navigation:"},
        @{@"id": @"enter-params", @"selector":
            @"enterAIOChatVCWithParamsModel:containerVC:type:"},
    ];
}

static NSDictionary<NSString *, NSString *> *MFQQRouteCandidateIDs(void) {
    NSMutableDictionary<NSString *, NSString *> *values =
        [NSMutableDictionary dictionary];
    for (NSDictionary<NSString *, NSString *> *candidate in
            MFQQRouteProbeCandidates()) {
        values[candidate[@"selector"]] = candidate[@"id"];
    }
    return values;
}

static NSSet<NSString *> *MFQQRouteSingletonCandidateNames(void) {
    return [NSSet setWithArray:@[
        @"sharedInstance", @"sharedManager", @"sharedService",
        @"defaultManager", @"defaultService", @"manager", @"service",
        @"instance"
    ]];
}

static NSDictionary<NSString *, id> *MFQQRouteMethodMetadata(Method method) {
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    Dl_info info = {0};
    BOOL imageResolved = implementation != NULL &&
        dladdr((const void *)implementation, &info) != 0 &&
        info.dli_fname != NULL && info.dli_fbase != NULL;
    NSString *image = imageResolved ?
        [[[NSString alloc] initWithUTF8String:info.dli_fname]
            lastPathComponent] : @"";
    uintptr_t offset = imageResolved ?
        (uintptr_t)implementation - (uintptr_t)info.dli_fbase : 0;
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    return @{
        @"types": types == NULL ? @"" :
            [NSString stringWithUTF8String:types],
        @"arguments": @(method == NULL ? 0 :
            method_getNumberOfArguments(method)),
        @"image": image ?: @"",
        @"imageResolved": @(imageResolved),
        @"offset": @(offset),
    };
}

static void MFQQRouteProbeLogSingletonCandidates(Class owner,
                                                   NSMutableSet *loggedOwners) {
    NSString *ownerName = owner == Nil ? @"" : NSStringFromClass(owner);
    if (ownerName.length == 0 || [loggedOwners containsObject:ownerName]) {
        return;
    }
    [loggedOwners addObject:ownerName];
    Class metaClass = object_getClass(owner);
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(metaClass, &methodCount);
    NSSet<NSString *> *candidateNames = MFQQRouteSingletonCandidateNames();
    for (unsigned int index = 0; index < methodCount; index += 1) {
        Method method = methods[index];
        NSString *name = NSStringFromSelector(method_getName(method));
        if (![candidateNames containsObject:name] ||
            method_getNumberOfArguments(method) != 2) {
            continue;
        }
        char *returnType = method_copyReturnType(method);
        BOOL objectReturn = returnType != NULL &&
            (returnType[0] == '@' || returnType[0] == '#');
        free(returnType);
        if (!objectReturn) {
            continue;
        }
        NSDictionary<NSString *, id> *metadata =
            MFQQRouteMethodMetadata(method);
        NSLog(@"[MeiFlow] qq-high-level-route-spike event=receiver-candidate owner=%@ getter=%@ classMethod=1 types=%@ arguments=%@ image=%@ imageResolved=%d offset=%@ metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
              ownerName, name, metadata[@"types"], metadata[@"arguments"],
              metadata[@"image"], [metadata[@"imageResolved"] boolValue],
              metadata[@"offset"]);
    }
    free(methods);
}

static NSUInteger MFQQRouteProbeScanMethodList(
    Class owner,
    Class methodClass,
    BOOL classMethod,
    NSDictionary<NSString *, NSString *> *candidateIDs,
    NSMutableSet *loggedOwners
) {
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(methodClass, &methodCount);
    NSUInteger matches = 0;
    Class viewControllerClass = NSClassFromString(@"UIViewController");
    for (unsigned int index = 0; index < methodCount; index += 1) {
        Method method = methods[index];
        NSString *selectorName = NSStringFromSelector(method_getName(method));
        NSString *candidateID = candidateIDs[selectorName];
        if (candidateID.length == 0) {
            continue;
        }
        NSDictionary<NSString *, id> *metadata =
            MFQQRouteMethodMetadata(method);
        BOOL ownerIsViewController = viewControllerClass != Nil &&
            [owner isSubclassOfClass:viewControllerClass];
        NSLog(@"[MeiFlow] qq-high-level-route-spike event=method candidate=%@ owner=%@ classMethod=%d types=%@ arguments=%@ image=%@ imageResolved=%d offset=%@ ownerIsViewController=%d directOwner=1 metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
              candidateID, NSStringFromClass(owner), classMethod,
              metadata[@"types"], metadata[@"arguments"],
              metadata[@"image"], [metadata[@"imageResolved"] boolValue],
              metadata[@"offset"], ownerIsViewController);
        matches += 1;
        if (!classMethod) {
            MFQQRouteProbeLogSingletonCandidates(owner, loggedOwners);
        }
    }
    free(methods);
    return matches;
}

@interface MFQQHighLevelRouteMetadataProbe ()
@property (nonatomic, assign) BOOL started;
@end

@implementation MFQQHighLevelRouteMetadataProbe

+ (instancetype)sharedProbe {
    static MFQQHighLevelRouteMetadataProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFQQHighLevelRouteMetadataProbe new];
    });
    return probe;
}

- (void)startOneShot {
    @synchronized (self) {
        if (self.started) {
            return;
        }
        self.started = YES;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @autoreleasepool {
            NSDate *startedAt = [NSDate date];
            int reportedCount = objc_getClassList(NULL, 0);
            if (reportedCount <= 0 ||
                (NSUInteger)reportedCount > MFQQRouteProbeMaximumClassCount) {
                NSLog(@"[MeiFlow] qq-high-level-route-spike event=summary classCount=%d matches=0 bounded=0 metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
                      reportedCount);
                return;
            }
            Class __unsafe_unretained *classes =
                (Class __unsafe_unretained *)calloc(
                    (size_t)reportedCount, sizeof(Class));
            int actualCount = classes == NULL ? 0 :
                objc_getClassList(classes, reportedCount);
            NSDictionary<NSString *, NSString *> *candidateIDs =
                MFQQRouteCandidateIDs();
            NSMutableSet *loggedOwners = [NSMutableSet set];
            NSUInteger matches = 0;
            for (int index = 0; index < actualCount; index += 1) {
                @autoreleasepool {
                    Class owner = classes[index];
                    matches += MFQQRouteProbeScanMethodList(
                        owner, owner, NO, candidateIDs, loggedOwners);
                    matches += MFQQRouteProbeScanMethodList(
                        owner, object_getClass(owner), YES,
                        candidateIDs, loggedOwners);
                }
            }
            free(classes);
            NSTimeInterval duration = -[startedAt timeIntervalSinceNow];
            NSLog(@"[MeiFlow] qq-high-level-route-spike event=summary classCount=%d matches=%lu durationMs=%ld bounded=1 metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
                  actualCount, (unsigned long)matches,
                  (long)llround(duration * 1000.0));
        }
    });
}

@end
