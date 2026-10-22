#import "MFPlatformConversationABIDiagnosticProbe.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../Shared/MFABICapabilityResolver.h"
#import "../Shared/MFABIContractMetadata.h"
#import "MFPlatformObservedABIContracts.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdlib.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSUInteger const MFPlatformProbeMaximumObservedPages = 24;
static NSUInteger const MFPlatformProbeMaximumListSnapshots = 8;
static NSUInteger const MFPlatformProbeMaximumNavigationDepth = 12;
static NSUInteger const MFPlatformProbeMaximumViewNodes = 128;
static NSUInteger const MFPlatformProbeMaximumViewDepth = 6;
static NSUInteger const MFPlatformProbeMaximumTopologyClasses = 4;
static NSUInteger const MFPlatformProbeMaximumMethodsPerClass = 24;
static NSUInteger const MFPlatformProbeMaximumPropertiesPerClass = 24;
static NSUInteger const MFPlatformProbeMaximumClassChainDepth = 8;

@interface MFPlatformConversationABIDiagnosticProbe ()

@property (nonatomic, assign) BOOL started;
@property (nonatomic, copy) NSString *platformIdentifier;
@property (nonatomic, assign) NSUInteger pageSequence;
@property (nonatomic, assign) NSUInteger candidateScanSequence;
@property (nonatomic, strong) NSMutableSet<NSString *> *scannedRuntimeClasses;
@property (nonatomic, strong) NSMutableSet<NSString *>
    *unavailableExactCandidateClassNames;
@property (nonatomic, strong) NSMutableSet<NSString *>
    *observedTopologyClassNames;

@end


static const void *MFPlatformProbeNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static NSDictionary<NSString *, id> *MFPlatformProbeIMPLocation(
    Method method
) {
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    const void *normalized = implementation == NULL ? NULL :
        MFPlatformProbeNormalizedIMP(implementation);
    Dl_info info = {0};
    if (normalized == NULL || dladdr(normalized, &info) == 0 ||
        info.dli_fname == NULL || info.dli_fbase == NULL ||
        (uintptr_t)normalized < (uintptr_t)info.dli_fbase) {
        return @{
            @"image": @"",
            @"offsetKnown": @NO,
            @"offset": @0
        };
    }
    NSString *path = [NSString stringWithUTF8String:info.dli_fname];
    return @{
        @"image": path.lastPathComponent ?: @"",
        @"offsetKnown": @YES,
        @"offset": @((uint64_t)((uintptr_t)normalized -
            (uintptr_t)info.dli_fbase))
    };
}

static BOOL MFPlatformProbeSelectorIsRelevant(NSString *selectorName) {
    if (selectorName.length == 0 || selectorName.length > 160) {
        return NO;
    }
    NSString *lower = selectorName.lowercaseString;
    for (NSString *token in @[
            @"conversation", @"chat", @"session", @"recent",
            @"contact", @"avatar", @"head", @"unread", @"message",
            @"list", @"current", @"context", @"parameter", @"model",
            @"open", @"enter", @"push", @"route", @"jump",
            @"select", @"profile", @"count", @"datasource"
        ]) {
        if ([lower containsString:token]) {
            return YES;
        }
    }
    return NO;
}

static BOOL MFPlatformProbeRuntimeClassIsRelevant(
    NSString *platformIdentifier,
    NSString *className
) {
    if (className.length == 0) {
        return NO;
    }
    if ([platformIdentifier isEqualToString:@"qq"]) {
        return [className containsString:@"AIO"] ||
            [className localizedCaseInsensitiveContainsString:@"Recent"] ||
            [className localizedCaseInsensitiveContainsString:@"Chat"] ||
            [className localizedCaseInsensitiveContainsString:@"Session"];
    }
    return [className hasPrefix:@"AWEIM"] &&
        ([className localizedCaseInsensitiveContainsString:@"Conversation"] ||
         [className localizedCaseInsensitiveContainsString:@"Chat"] ||
         [className localizedCaseInsensitiveContainsString:@"Message"] ||
         [className localizedCaseInsensitiveContainsString:@"Avatar"] ||
         [className localizedCaseInsensitiveContainsString:@"Unread"]);
}

static NSArray<NSString *> *MFPlatformProbeClassChain(Class candidate) {
    NSMutableArray<NSString *> *classes = [NSMutableArray array];
    for (Class current = candidate;
         current != Nil &&
            classes.count < MFPlatformProbeMaximumClassChainDepth;
         current = class_getSuperclass(current)) {
        [classes addObject:NSStringFromClass(current) ?: @""];
    }
    return [classes copy];
}

@implementation MFPlatformConversationABIDiagnosticProbe

+ (instancetype)sharedProbe {
    static MFPlatformConversationABIDiagnosticProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFPlatformConversationABIDiagnosticProbe new];
    });
    return probe;
}

- (void)emitABI189Expectations {
    MFQuickReplyPlatform platform =
        [self.platformIdentifier isEqualToString:@"qq"] ?
            MFQuickReplyPlatformQQ : MFQuickReplyPlatformDouyin;
    for (NSDictionary<NSString *, id> *row in
            MFPlatformABI189ExpectedContracts(platform)) {
        NSString *phase = row[@"phase"] ?: @"";
        NSString *gate = row[@"gate"] ?: @"";
        NSString *className = row[@"class"] ?: @"";
        if ([row[@"classOnly"] boolValue]) {
            Class runtimeClass = NSClassFromString(className);
            NSArray<NSString *> *chain =
                MFPlatformProbeClassChain(runtimeClass);
            Class current = runtimeClass;
            for (NSUInteger depth = 0;
                 current != Nil && depth < chain.count;
                 depth += 1) {
                current = class_getSuperclass(current);
            }
            MFVerboseLog(@"[MeiFlow] abi-189 event=class-chain platform=%@ phase=%@ gate=%@ class=%@ classAvailable=%d chain=%@ chainDepth=%lu chainTruncated=%d maximumClassChainDepth=%lu metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 kvcRead=0 objectValueRead=0 ivarValueRead=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nameValueRead=0 nameLogged=0 nicknameValueRead=0 nicknameLogged=0 avatarValueRead=0 avatarBytesLogged=0 URLValueRead=0 URLLogged=0 pathValueRead=0 pathLogged=0 fullPathLogged=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0 storeMutated=0 dockInteractionMutated=0 transportMutated=0 retryChanged=0",
                  self.platformIdentifier, phase, gate, className,
                  runtimeClass != Nil, chain, (unsigned long)chain.count,
                  current != Nil,
                  (unsigned long)MFPlatformProbeMaximumClassChainDepth);
            continue;
        }
        NSString *selectorName = row[@"selector"] ?: @"";
        BOOL classMethod = [row[@"classMethod"] boolValue];
        NSString *ownerName = row[@"owner"] ?: @"";
        NSString *types = row[@"types"] ?: @"";
        NSUInteger arguments = [row[@"arguments"] unsignedIntegerValue];
        NSString *imageName = row[@"image"] ?: @"";
        NSNumber *offset = row[@"offset"];
        NSDictionary<NSString *, id> *snapshot =
            MFABIContractMetadataSnapshot(
                className, selectorName, classMethod, ownerName, types,
                arguments, imageName, offset);
        MFVerboseLog(@"[MeiFlow] abi-189 event=contract platform=%@ phase=%@ gate=%@ class=%@ selector=%@ classMethod=%d expectedOwner=%@ expectedTypes=%@ expectedArguments=%lu expectedImage=%@ expectedOffsetRequired=%d expectedOffset=0x%llx classAvailable=%d methodAvailable=%d directOwner=%@ ownerMatches=%d types=%@ typesMatch=%d arguments=%lu argumentsMatch=%d image=%@ imageMatches=%d offsetKnown=%d offset=0x%llx offsetRequired=%d offsetMatches=%d contract=%d metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 kvcRead=0 objectValueRead=0 ivarValueRead=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nameValueRead=0 nameLogged=0 nicknameValueRead=0 nicknameLogged=0 avatarValueRead=0 avatarBytesLogged=0 URLValueRead=0 URLLogged=0 pathValueRead=0 pathLogged=0 fullPathLogged=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0 storeMutated=0 dockInteractionMutated=0 transportMutated=0 retryChanged=0",
              self.platformIdentifier, phase, gate, snapshot[@"class"],
              snapshot[@"selector"], classMethod, ownerName, types,
              (unsigned long)arguments, imageName, offset != nil,
              offset.unsignedLongLongValue,
              [snapshot[@"classAvailable"] boolValue],
              [snapshot[@"methodAvailable"] boolValue],
              snapshot[@"directOwner"],
              [snapshot[@"ownerMatches"] boolValue], snapshot[@"types"],
              [snapshot[@"typesMatch"] boolValue],
              (unsigned long)[snapshot[@"arguments"] unsignedIntegerValue],
              [snapshot[@"argumentsMatch"] boolValue], snapshot[@"image"],
              [snapshot[@"imageMatches"] boolValue],
              [snapshot[@"offsetKnown"] boolValue],
              [snapshot[@"offset"] unsignedLongLongValue],
              [snapshot[@"offsetRequired"] boolValue],
              [snapshot[@"offsetMatches"] boolValue],
              [snapshot[@"contract"] boolValue]);
        NSDictionary<NSString *, id> *capability =
            MFABICapabilityResolve(
                className, selectorName, classMethod, ownerName, types,
                arguments, imageName, MFABICapabilityImagePolicyExact,
                offset, NULL);
        NSLog(@"[MeiFlow] abi-capability-190 event=shadow platform=%@ phase=%@ gate=%@ class=%@ selector=%@ classMethod=%@ expectedOwner=%@ directOwner=%@ ownerNameMatches=%@ ownerIdentityMatches=%@ expectedTypes=%@ types=%@ typesMatch=%@ expectedArguments=%@ arguments=%@ argumentsMatch=%@ expectedImage=%@ image=%@ imagePolicy=%@ imageResolved=%@ imageMatches=%@ directImplementationPresent=%@ dispatchImplementationPresent=%@ directDispatchMatches=%@ diagnosticExpectedOffsetPresent=%@ diagnosticExpectedOffset=%@ offsetKnown=%@ offset=%@ offsetMatches=%@ offsetDiagnosticOnly=1 admitted=%@ reason=%@ metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 resultConsumedByProduction=0 behaviorMutated=0",
              self.platformIdentifier, phase, gate, capability[@"class"],
              capability[@"selector"], capability[@"classMethod"],
              capability[@"expectedOwner"], capability[@"directOwner"],
              capability[@"ownerNameMatches"],
              capability[@"ownerIdentityMatches"],
              capability[@"expectedTypes"], capability[@"types"],
              capability[@"typesMatch"], capability[@"expectedArguments"],
              capability[@"arguments"], capability[@"argumentsMatch"],
              capability[@"expectedImage"], capability[@"image"],
              capability[@"imagePolicy"], capability[@"imageResolved"],
              capability[@"imageMatches"],
              capability[@"directImplementationPresent"],
              capability[@"dispatchImplementationPresent"],
              capability[@"directDispatchMatches"],
              capability[@"diagnosticExpectedOffsetPresent"],
              capability[@"diagnosticExpectedOffset"],
              capability[@"offsetKnown"], capability[@"offset"],
              capability[@"offsetMatches"], capability[@"admitted"],
              capability[@"reason"]);
    }
}

- (void)emitPropertiesForLookupClass:(Class)lookupClass
                         displayClass:(NSString *)displayClass
                           classMethod:(BOOL)classMethod
                                reason:(NSString *)reason {
    if (lookupClass == Nil || displayClass.length == 0) {
        return;
    }
    unsigned int propertyCount = 0;
    objc_property_t *properties = class_copyPropertyList(lookupClass,
                                                          &propertyCount);
    NSUInteger relevantCount = 0;
    NSUInteger emittedCount = 0;
    for (unsigned int index = 0; index < propertyCount; index += 1) {
        objc_property_t property = properties[index];
        const char *name = property_getName(property);
        NSString *propertyName = name == NULL ? @"" :
            [NSString stringWithUTF8String:name];
        if (!MFPlatformProbeSelectorIsRelevant(propertyName)) {
            continue;
        }
        relevantCount += 1;
        if (emittedCount >= MFPlatformProbeMaximumPropertiesPerClass) {
            continue;
        }
        const char *attributes = property_getAttributes(property);
        MFVerboseLog(@"[MeiFlow] conversation-abi event=property platform=%@ class=%@ classMethod=%d property=%@ attributes=%@ reason=%@ metadataOnly=1 privateInvocation=0 identityRead=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
              self.platformIdentifier,
              displayClass,
              classMethod,
              propertyName,
              attributes == NULL ? @"" :
                [NSString stringWithUTF8String:attributes],
              reason ?: @"");
        emittedCount += 1;
    }
    free(properties);
    MFVerboseLog(@"[MeiFlow] conversation-abi event=property-summary platform=%@ class=%@ classMethod=%d total=%u relevant=%lu emitted=%lu truncated=%d reason=%@ metadataOnly=1 privateInvocation=0 identityRead=0 contentCaptured=0",
          self.platformIdentifier,
          displayClass,
          classMethod,
          propertyCount,
          (unsigned long)relevantCount,
          (unsigned long)emittedCount,
          relevantCount > emittedCount,
          reason ?: @"");
}

- (NSArray<NSString *> *)candidateClassNames {
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        return @[
            @"QQRecentSession", @"QQRecentContactInfo",
            @"AIOChatParameter.AIOChatContext",
            @"AIOChatParameter.AIOChatFrom",
            @"AIOBaseChatViewController", @"AIOC2CChatViewController",
            @"C2CAIOChatViewController",
            @"C2CAIOChat.C2CAIOChatViewController",
            @"AIOChatVewController",
            @"NTKernelAdapter.RecentContactService",
            @"RecentContactService", @"KernelMsgService",
            @"AIOChatServiceModule.AIOChatService",
            @"QQRecentViewController", @"NTMsgListViewController"
        ];
    }
    return @[
        @"AWEIMMessageTabViewController",
        @"AWEIMMessageTabRootViewController",
        @"AWEIMChatListViewController",
        @"AWEIMCommonChatListViewController",
        @"AWEIMChatListComponentViewController",
        @"AWEIMConversationViewController",
        @"AWEIMConversationContext", @"AWEIMConversation",
        @"AWEIMConversationInfoModel",
        @"AWEIMChatListDataControllerManager",
        @"AWEIMChatListControllerViewModel",
        @"AWEIMMessageListEnterChatInterface",
        @"AWEIMMessageTabUnreadCountService",
        @"AWEIMAvatarCacheManager", @"AWEIMAvatarUtility"
    ];
}

- (void)emitMethodsForLookupClass:(Class)lookupClass
                     displayClass:(NSString *)displayClass
                       classMethod:(BOOL)classMethod
                            reason:(NSString *)reason {
    if (lookupClass == Nil || displayClass.length == 0) {
        return;
    }
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(lookupClass, &methodCount);
    NSUInteger relevantCount = 0;
    NSUInteger emittedCount = 0;
    for (unsigned int index = 0; index < methodCount; index += 1) {
        Method method = methods[index];
        NSString *selectorName = NSStringFromSelector(
            method_getName(method)
        );
        if (!MFPlatformProbeSelectorIsRelevant(selectorName)) {
            continue;
        }
        relevantCount += 1;
        if (emittedCount >= MFPlatformProbeMaximumMethodsPerClass) {
            continue;
        }
        const char *types = method_getTypeEncoding(method);
        NSDictionary<NSString *, id> *location =
            MFPlatformProbeIMPLocation(method);
        MFVerboseLog(@"[MeiFlow] conversation-abi event=method platform=%@ class=%@ classMethod=%d selector=%@ types=%@ arguments=%u image=%@ offsetKnown=%@ offset=%@ reason=%@ metadataOnly=1 privateInvocation=0 identityRead=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
              self.platformIdentifier,
              displayClass,
              classMethod,
              selectorName ?: @"",
              types == NULL ? @"" :
                [NSString stringWithUTF8String:types],
              method_getNumberOfArguments(method),
              location[@"image"],
              location[@"offsetKnown"],
              location[@"offset"],
              reason ?: @"");
        emittedCount += 1;
    }
    free(methods);
    MFVerboseLog(@"[MeiFlow] conversation-abi event=method-summary platform=%@ class=%@ classMethod=%d total=%u relevant=%lu emitted=%lu truncated=%d reason=%@ metadataOnly=1 privateInvocation=0 identityRead=0 contentCaptured=0",
          self.platformIdentifier,
          displayClass,
          classMethod,
          methodCount,
          (unsigned long)relevantCount,
          (unsigned long)emittedCount,
          relevantCount > emittedCount,
          reason ?: @"");
}

- (void)scanRuntimeClass:(Class)candidate
                   reason:(NSString *)reason
           exactCandidate:(BOOL)exactCandidate {
    if (candidate == Nil) {
        return;
    }
    NSString *className = NSStringFromClass(candidate) ?: @"";
    if (className.length == 0 ||
        [self.scannedRuntimeClasses containsObject:className]) {
        return;
    }
    if (!exactCandidate &&
        self.observedTopologyClassNames.count >=
            MFPlatformProbeMaximumTopologyClasses) {
        return;
    }
    [self.scannedRuntimeClasses addObject:className];
    if (!exactCandidate) {
        [self.observedTopologyClassNames addObject:className];
    }
    MFVerboseLog(@"[MeiFlow] conversation-abi event=class platform=%@ class=%@ chain=%@ reason=%@ metadataOnly=1 privateInvocation=0 identityRead=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          self.platformIdentifier,
          className,
          MFPlatformProbeClassChain(candidate),
          reason ?: @"");
    [self emitMethodsForLookupClass:candidate
                       displayClass:className
                         classMethod:NO
                              reason:reason];
    [self emitPropertiesForLookupClass:candidate
                          displayClass:className
                            classMethod:NO
                                 reason:reason];
    Class metaclass = object_getClass(candidate);
    [self emitMethodsForLookupClass:metaclass
                       displayClass:className
                         classMethod:YES
                              reason:reason];
    [self emitPropertiesForLookupClass:metaclass
                          displayClass:className
                            classMethod:YES
                                 reason:reason];
}

- (void)emitCandidateClassesForReason:(NSString *)reason
                        onlyUnavailable:(BOOL)onlyUnavailable {
    if (self.candidateScanSequence >= 2) {
        return;
    }
    self.candidateScanSequence += 1;
    NSArray<NSString *> *candidateClassNames = onlyUnavailable ?
        self.unavailableExactCandidateClassNames.allObjects :
        self.candidateClassNames;
    if (onlyUnavailable) {
        [self.unavailableExactCandidateClassNames removeAllObjects];
    }
    for (NSString *className in candidateClassNames) {
        Class candidate = NSClassFromString(className);
        MFVerboseLog(@"[MeiFlow] conversation-abi event=candidate platform=%@ scan=%lu class=%@ available=%d reason=%@ metadataOnly=1 privateInvocation=0 identityRead=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
              self.platformIdentifier,
              (unsigned long)self.candidateScanSequence,
              className,
              candidate != Nil,
              reason ?: @"");
        if (candidate == Nil) {
            [self.unavailableExactCandidateClassNames addObject:className];
        } else {
            [self scanRuntimeClass:candidate
                            reason:reason
                    exactCandidate:YES];
        }
    }
}

- (NSArray<NSDictionary<NSString *, id> *> *)visibleListSnapshotsInView:
        (UIView *)rootView {
    if (rootView == nil) {
        return @[];
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *results =
        [NSMutableArray array];
    NSMutableArray<NSDictionary<NSString *, id> *> *queue =
        [NSMutableArray arrayWithObject:@{
            @"view": rootView,
            @"depth": @0
        }];
    NSHashTable<UIView *> *visited = [NSHashTable
        hashTableWithOptions:NSHashTableObjectPointerPersonality];
    for (NSUInteger index = 0;
         index < queue.count && index < MFPlatformProbeMaximumViewNodes;
         index += 1) {
        UIView *view = queue[index][@"view"];
        NSUInteger depth = [queue[index][@"depth"] unsignedIntegerValue];
        if (![view isKindOfClass:UIView.class] ||
            [visited containsObject:view]) {
            continue;
        }
        [visited addObject:view];
        NSArray<UIView *> *visibleCells = nil;
        id dataSource = nil;
        id delegate = nil;
        if ([view isKindOfClass:UITableView.class]) {
            UITableView *tableView = (UITableView *)view;
            visibleCells = tableView.visibleCells;
            dataSource = tableView.dataSource;
            delegate = tableView.delegate;
        } else if ([view isKindOfClass:UICollectionView.class]) {
            UICollectionView *collectionView = (UICollectionView *)view;
            visibleCells = collectionView.visibleCells;
            dataSource = collectionView.dataSource;
            delegate = collectionView.delegate;
        }
        if (visibleCells != nil &&
            results.count < MFPlatformProbeMaximumListSnapshots) {
            NSMutableOrderedSet<NSString *> *cellClasses =
                [NSMutableOrderedSet orderedSet];
            for (UIView *cell in visibleCells) {
                NSString *cellClass = NSStringFromClass(cell.class) ?: @"";
                if (cellClass.length > 0) {
                    [cellClasses addObject:cellClass];
                    if (MFPlatformProbeRuntimeClassIsRelevant(
                            self.platformIdentifier, cellClass)) {
                        [self scanRuntimeClass:cell.class
                                       reason:@"visible-cell"
                               exactCandidate:NO];
                    }
                }
            }
            NSString *dataSourceClass = dataSource == nil ? @"" :
                NSStringFromClass([dataSource class]);
            NSString *delegateClass = delegate == nil ? @"" :
                NSStringFromClass([delegate class]);
            [results addObject:@{
                @"viewClass": NSStringFromClass(view.class) ?: @"",
                @"visibleCellCount": @(visibleCells.count),
                @"visibleCellClasses": cellClasses.array ?: @[],
                @"dataSourceClass": dataSourceClass ?: @"",
                @"delegateClass": delegateClass ?: @""
            }];
            if (MFPlatformProbeRuntimeClassIsRelevant(
                    self.platformIdentifier, dataSourceClass)) {
                [self scanRuntimeClass:[dataSource class]
                               reason:@"visible-list-data-source"
                       exactCandidate:NO];
            }
            if (delegate != dataSource &&
                MFPlatformProbeRuntimeClassIsRelevant(
                    self.platformIdentifier, delegateClass)) {
                [self scanRuntimeClass:[delegate class]
                               reason:@"visible-list-delegate"
                       exactCandidate:NO];
            }
        }
        if (depth >= MFPlatformProbeMaximumViewDepth) {
            continue;
        }
        for (UIView *subview in view.subviews) {
            if (queue.count >= MFPlatformProbeMaximumViewNodes) {
                break;
            }
            [queue addObject:@{
                @"view": subview,
                @"depth": @(depth + 1)
            }];
        }
    }
    return [results copy];
}

- (void)emitSettledPageForController:(UIViewController *)controller
                            sequence:(NSUInteger)sequence {
    if (!NSThread.isMainThread || controller == nil ||
        controller.viewIfLoaded.window == nil) {
        return;
    }
    NSString *className = NSStringFromClass(controller.class) ?: @"";
    UINavigationController *navigation = controller.navigationController;
    UITabBarController *tab = controller.tabBarController;
    UIWindow *window = controller.viewIfLoaded.window;
    UIWindowScene *scene = window.windowScene;
    NSMutableArray<NSString *> *stack = [NSMutableArray array];
    for (UIViewController *entry in navigation.viewControllers ?: @[]) {
        if (stack.count >= MFPlatformProbeMaximumNavigationDepth) {
            break;
        }
        [stack addObject:NSStringFromClass(entry.class) ?: @""];
    }
    NSArray *lists = [self visibleListSnapshotsInView:
        controller.viewIfLoaded];
    MFVerboseLog(@"[MeiFlow] conversation-abi event=page platform=%@ sequence=%lu controller=%@ chain=%@ navigation=%@ navigationChain=%@ stack=%@ stackCount=%lu tab=%@ tabChain=%@ windowAttached=1 windowClass=%@ windowChain=%@ sceneClass=%@ sceneChain=%@ lists=%@ metadataOnly=1 privateInvocation=0 identityRead=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          self.platformIdentifier,
          (unsigned long)sequence,
          className,
          MFPlatformProbeClassChain(controller.class),
          navigation == nil ? @"" : NSStringFromClass(navigation.class),
          MFPlatformProbeClassChain(navigation.class),
          stack,
          (unsigned long)navigation.viewControllers.count,
          tab == nil ? @"" : NSStringFromClass(tab.class),
          MFPlatformProbeClassChain(tab.class),
          window == nil ? @"" : NSStringFromClass(window.class),
          MFPlatformProbeClassChain(window.class),
          scene == nil ? @"" : NSStringFromClass(scene.class),
          MFPlatformProbeClassChain(scene.class),
          lists);
    if (MFPlatformProbeRuntimeClassIsRelevant(
            self.platformIdentifier, className)) {
        [self scanRuntimeClass:controller.class
                       reason:@"visible-controller"
               exactCandidate:NO];
    }
}

- (void)observeViewControllerDidAppear:(UIViewController *)controller {
    if (!self.started || controller == nil || !NSThread.isMainThread ||
        self.pageSequence >= MFPlatformProbeMaximumObservedPages) {
        return;
    }
    self.pageSequence += 1;
    NSUInteger sequence = self.pageSequence;
    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakController = controller;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.12 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf emitSettledPageForController:weakController
                                      sequence:sequence];
    });
}

- (void)startPassiveForPlatform:(MFQuickReplyPlatform)platform {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self startPassiveForPlatform:platform];
        });
        return;
    }
    if (self.started) {
        return;
    }
    // A development-time ABI census: a class / method / property walk and
    // ~800 lines at every QQ / Douyin start. Only with verbose diagnostics (428).
    if (!MFVerboseLoggingEnabled()) {
        return;
    }
    if ((platform != MFQuickReplyPlatformQQ &&
         platform != MFQuickReplyPlatformDouyin) ||
        !MFQuickReplyCurrentProcessMatchesPlatform(platform)) {
        MFVerboseLog(@"[MeiFlow] conversation-abi event=host-rejected platform=%@ processIdentity=0 metadataOnly=1 privateInvocation=0 identityRead=0 contentCaptured=0",
              MFQuickReplyPlatformIdentifier(platform));
        return;
    }
    self.platformIdentifier = MFQuickReplyPlatformIdentifier(platform);
    self.scannedRuntimeClasses = [NSMutableSet set];
    self.unavailableExactCandidateClassNames = [NSMutableSet set];
    self.observedTopologyClassNames = [NSMutableSet set];
    self.started = YES;
    MFVerboseLog(@"[MeiFlow] conversation-abi event=started platform=%@ processIdentity=1 observerOnly=1 metadataOnly=1 privateInvocation=0 identityRead=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 contentCaptured=0 navigationMutated=0",
          self.platformIdentifier);
    [self emitABI189Expectations];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf emitCandidateClassesForReason:@"startup-600ms"
                                 onlyUnavailable:NO];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(4.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf emitCandidateClassesForReason:@"startup-4000ms"
                                 onlyUnavailable:YES];
    });
}

@end
