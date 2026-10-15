#import "MFNotificationGesturePolicy.h"
#import "../../Runtime/MFConstants.h"
#import "QuickReply/MFNotificationUnreadQueue.h"
#import "MFNotificationSmallWindowController.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdlib.h>

#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowService.h"
#import "MFSystemLockState.h"
#import "MFWeChatNotificationIdentityProbe.h"
#import "QuickReply/MFNotificationIdentityChallenge.h"
#import "QuickReply/MFPlatformQuickReplyTransport.h"
#import "QuickReply/MFQQNotificationIdentityEnvelope.h"
#import "QuickReply/MFWeChatNotificationIdentityEnvelope.h"

static NSString *const MFNotificationWeChatBundleIdentifier = MF_NS(MF_BUNDLE_ID_WECHAT);
static NSString *const MFNotificationQQBundleIdentifier = MF_NS(MF_BUNDLE_ID_QQ);
static NSString *const MFNotificationDouyinBundleIdentifier =
    MF_NS(MF_BUNDLE_ID_DOUYIN);
// A cold WeChat launch reaches window-committed about 7 s after admission and
// its session inventory follows later; the one-time challenge must outlive that
// plus the activation wait (device, 400: expired at 11.6 s, "暂未定位到会话").
static NSTimeInterval const MFNotificationIdentityChallengeTimeToLive = 30.0;
static NSTimeInterval const MFNotificationUnreadResolutionTimeToLive = 4.0;

static NSDictionary<NSString *, id> *
MFRegisterNotificationIdentityChallenge(
    id rootObject,
    NSString *bundleIdentifier
) {
    if (rootObject == nil ||
        (![bundleIdentifier isEqualToString:
            MFNotificationQQBundleIdentifier] &&
         ![bundleIdentifier isEqualToString:
            MFNotificationWeChatBundleIdentifier])) {
        return @{};
    }
    NSMutableData *challengeKey = [NSMutableData dataWithLength:32];
    arc4random_buf(challengeKey.mutableBytes, challengeKey.length);
    NSDictionary<NSString *, id> *diagnostic = nil;
    NSArray<NSData *> *candidateTokens = nil;
    NSUInteger envelopeCount = 0;
    NSUInteger validEnvelopeCount = 0;
    BOOL envelopeAmbiguous = NO;
    if ([bundleIdentifier isEqualToString:MFNotificationQQBundleIdentifier]) {
        MFQQNotificationIdentityEnvelopeResolution *resolution =
            MFQQResolveNotificationIdentityEnvelope(rootObject);
        envelopeCount = resolution.envelopeCount;
        validEnvelopeCount = resolution.validEnvelopeCount;
        envelopeAmbiguous = resolution.ambiguous;
        NSData *token = resolution.candidate.length > 0 ?
            MFNotificationIdentityChallengeToken(
                challengeKey, resolution.candidate, bundleIdentifier) : nil;
        candidateTokens = token == nil ? @[] : @[token];
        diagnostic = @{
            @"visitedNodeCount": @(resolution.visitedNodeCount),
            @"stringCandidateCount": @0,
            @"URLComponentCandidateCount": @0,
            @"candidateShapes": @[]
        };
        NSLog(@"[MeiFlow] platform-notification-identity event=qq-envelope-resolved envelopeCount=%lu validEnvelopeCount=%lu ambiguous=%d traversalTruncated=%d tokenReady=%d qqEnvelopeRequired=1 genericQQFallback=0 candidateLogged=0 pseudonymLogged=0 keyIDLogged=0 tokenLogged=0 identityLogged=0",
              (unsigned long)resolution.envelopeCount,
              (unsigned long)resolution.validEnvelopeCount,
              resolution.ambiguous,
              resolution.traversalTruncated,
              token != nil);
    } else {
        MFWeChatNotificationIdentityEnvelopeResolution *resolution =
            MFWeChatResolveNotificationIdentityEnvelope(rootObject);
        BOOL wechatEnvelopePresent = resolution.envelopeCount > 0;
        BOOL genericFallback = !wechatEnvelopePresent;
        if (wechatEnvelopePresent) {
            NSData *token = resolution.candidate.length > 0 ?
                MFNotificationIdentityChallengeToken(
                    challengeKey, resolution.candidate,
                    bundleIdentifier) : nil;
            candidateTokens = token == nil ? @[] : @[token];
            diagnostic = @{
                @"visitedNodeCount": @(resolution.visitedNodeCount),
                @"stringCandidateCount": @0,
                @"URLComponentCandidateCount": @0,
                @"candidateShapes": @[]
            };
        } else {
            diagnostic = MFNotificationIdentityChallengeDiagnostic(
                rootObject,
                ^NSArray<NSData *> *(NSString *candidate, NSString *path) {
                    (void)path;
                    NSData *exact = MFNotificationIdentityChallengeToken(
                        challengeKey, candidate, bundleIdentifier);
                    return exact == nil ? @[] : @[exact];
                });
            candidateTokens =
                [diagnostic[@"candidateTokens"]
                    isKindOfClass:NSArray.class] ?
                    diagnostic[@"candidateTokens"] : @[];
        }
        NSLog(@"[MeiFlow] platform-notification-identity event=wechat-envelope-resolved wechatEnvelopePresent=%d envelopeCount=%lu validEnvelopeCount=%lu ambiguous=%d traversalTruncated=%d tokenReady=%d genericFallback=%d candidateLogged=0 pseudonymLogged=0 keyIDLogged=0 tokenLogged=0 identityLogged=0",
              wechatEnvelopePresent,
              (unsigned long)resolution.envelopeCount,
              (unsigned long)resolution.validEnvelopeCount,
              resolution.ambiguous,
              resolution.traversalTruncated,
              candidateTokens.count == 1,
              genericFallback);
    }
    NSString *challengeIdentifier = candidateTokens.count > 0 ?
        [MFPlatformQuickReplyTransport
            registerNotificationIdentityChallengeForBundleIdentifier:
                bundleIdentifier
            challengeKey:challengeKey
            candidateTokens:candidateTokens
            timeToLive:MFNotificationIdentityChallengeTimeToLive] : nil;
    return @{
        @"challengeIdentifier": challengeIdentifier ?: @"",
        @"visitedNodeCount": diagnostic[@"visitedNodeCount"] ?: @0,
        @"stringCandidateCount": diagnostic[@"stringCandidateCount"] ?: @0,
        @"URLComponentCandidateCount":
            diagnostic[@"URLComponentCandidateCount"] ?: @0,
        @"tokenCount": @(candidateTokens.count),
        @"candidateShapes": diagnostic[@"candidateShapes"] ?: @[],
        @"envelopeCount": @(envelopeCount),
        @"validEnvelopeCount": @(validEnvelopeCount),
        @"envelopeAmbiguous": @(envelopeAmbiguous)
    };
}

static id MFNotificationObjectByCallingSelector(id object,
                                                NSString *selectorName) {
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

static NSString *MFNotificationSectionIdentifierFromObject(id rootObject) {
    if (rootObject == nil) {
        return nil;
    }
    NSArray<NSString *> *identifierSelectors = @[
        @"sectionIdentifier", @"sectionID"
    ];
    NSArray<NSString *> *childSelectors = @[
        @"notificationRequest", @"request", @"bulletin",
        @"bulletinRequest", @"notificationContent", @"content",
        @"representedObject"
    ];
    NSMutableArray<id> *queue = [NSMutableArray arrayWithObject:rootObject];
    NSHashTable *visited = [NSHashTable hashTableWithOptions:
        NSHashTableObjectPointerPersonality];
    for (NSUInteger index = 0; index < queue.count && index < 28; index += 1) {
        id object = queue[index];
        if (object == nil || [visited containsObject:object]) {
            continue;
        }
        [visited addObject:object];
        for (NSString *selectorName in identifierSelectors) {
            id identifier = MFNotificationObjectByCallingSelector(
                object, selectorName);
            if ([identifier isKindOfClass:NSString.class] &&
                [(NSString *)identifier length] > 0) {
                return identifier;
            }
        }
        for (NSString *selectorName in childSelectors) {
            id child = MFNotificationObjectByCallingSelector(
                object, selectorName);
            if (child != nil && child != object &&
                ![child isKindOfClass:NSString.class] &&
                ![child isKindOfClass:NSNumber.class] &&
                queue.count < 28) {
                [queue addObject:child];
            }
        }
    }
    return nil;
}

static NSString *MFNotificationThreadIdentifierFromRequestPresenter(
    id requestPresenter
) {
    id request = MFNotificationObjectByCallingSelector(
        requestPresenter, @"notificationRequest");
    id threadIdentifier = MFNotificationObjectByCallingSelector(
        request ?: requestPresenter, @"threadIdentifier");
    if (![threadIdentifier isKindOfClass:NSString.class] ||
        [(NSString *)threadIdentifier length] == 0 ||
        [(NSString *)threadIdentifier length] > 512 ||
        [(NSString *)threadIdentifier lengthOfBytesUsingEncoding:
            NSUTF8StringEncoding] > 1024 ||
        [(NSString *)threadIdentifier rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        return nil;
    }
    return threadIdentifier;
}

@interface MFNotificationSmallWindowController ()

@property (nonatomic, strong, nullable) NSDate *lastAdmissionDate;
@property (nonatomic, copy) NSString *lastAdmittedBundleIdentifier;
@property (nonatomic, weak, nullable) id lastAdmittedNotificationRequest;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *latestRequestOutcome;
@property (nonatomic, assign) NSUInteger lastAdmissionGeneration;
@property (nonatomic, strong) MFNotificationUnreadQueue *unreadQueue;

@end


@implementation MFNotificationSmallWindowController

+ (instancetype)sharedController {
    static MFNotificationSmallWindowController *controller;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        controller = [self new];
    });
    return controller;
}

// The banner destination's own dismiss / revoke / withdraw selectors, names
// only, logged once so a build that cannot withdraw shows what it could use.
static NSString *MFNotificationBannerDestinationSelectorNames(id destination) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (Class cls = [destination class]; cls != Nil && cls != NSObject.class;
         cls = class_getSuperclass(cls)) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(cls, &count);
        for (unsigned int index = 0; index < count && names.count < 24; index += 1) {
            NSString *name = NSStringFromSelector(method_getName(methods[index]));
            NSString *lowered = name.lowercaseString;
            if ([lowered containsString:@"dismiss"] || [lowered containsString:@"revoke"] ||
                [lowered containsString:@"withdraw"]) {
                [names addObject:name];
            }
        }
        free(methods);
    }
    [names sortUsingSelector:@selector(compare:)];
    return [names componentsJoinedByString:@","];
}

- (void)withdrawConsumedBannerForRequestPresenter:(id)requestPresenter
                                      destination:(id)destination {
    if (!NSThread.isMainThread || requestPresenter == nil || destination == nil) {
        return;
    }
    static dispatch_once_t selectorsLogged;
    dispatch_once(&selectorsLogged, ^{
        NSLog(@"[MeiFlow] notification-small-window stage=banner-destination-selectors class=%@ names=%@",
              NSStringFromClass([destination class]),
              MFNotificationBannerDestinationSelectorNames(destination));
    });
    id notificationRequest = MFNotificationObjectByCallingSelector(
        requestPresenter, @"notificationRequest");
    SEL withdraw = NSSelectorFromString(@"withdrawNotificationRequest:");
    Method method = class_getInstanceMethod([destination class], withdraw);
    char returnType[8] = {0};
    char argumentType[8] = {0};
    if (method != NULL) {
        method_getReturnType(method, returnType, sizeof(returnType));
        method_getArgumentType(method, 2, argumentType, sizeof(argumentType));
    }
    BOOL available = notificationRequest != nil && method != NULL &&
        method_getNumberOfArguments(method) == 3 &&
        strcmp(returnType, "v") == 0 && strcmp(argumentType, "@") == 0;
    if (!available) {
        NSLog(@"[MeiFlow] notification-small-window stage=banner-withdraw-skipped requestPresent=%d withdrawAvailable=%d systemActionExecuted=0",
              notificationRequest != nil, method != NULL);
        return;
    }
    CFTimeInterval consumedAt = CACurrentMediaTime();
    // The declined transition finishes first; the banner leaves on the next turn.
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL withdrawn = YES;
        @try {
            ((void (*)(id, SEL, id))(void *)objc_msgSend)(
                destination, withdraw, notificationRequest);
        } @catch (__unused NSException *exception) {
            withdrawn = NO;
        }
        NSLog(@"[MeiFlow] notification-small-window stage=banner-withdrawn withdrawn=%d afterConsumeMs=%.0f systemActionExecuted=0",
              withdrawn, (CACurrentMediaTime() - consumedAt) * 1000.0);
    });
}

- (BOOL)openBarrageBulletin:(id)bulletin
          sectionIdentifier:(NSString *)sectionIdentifier
           conversationGoal:(BOOL)conversationGoal {
    if (![NSThread isMainThread] || sectionIdentifier.length == 0 ||
        !MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) {
        return NO;
    }
    MFSystemLockStateResolution lockState = MFResolveSystemLockState(NULL);
    if (lockState != MFSystemLockStateResolutionUnlocked) {
        NSLog(@"[MeiFlow] barrage-open stage=admission-rejected reason=%@ systemActionExecuted=0 failClosed=1",
              lockState == MFSystemLockStateResolutionUnresolved ? @"lock-state-unresolved" : @"locked");
        return NO;
    }
    BOOL liveIdentityPlatform =
        [sectionIdentifier isEqualToString:MFNotificationWeChatBundleIdentifier] ||
        [sectionIdentifier isEqualToString:MFNotificationQQBundleIdentifier];
    BOOL douyin = [sectionIdentifier isEqualToString:MFNotificationDouyinBundleIdentifier];
    // The same opaque material as the pull-down: a one-time challenge for
    // WeChat/QQ, a current opaque handle for Douyin; never a raw identity.
    NSString *conversationIdentifier = nil;
    if (conversationGoal && bulletin != nil && liveIdentityPlatform) {
        conversationIdentifier = MFRegisterNotificationIdentityChallenge(
            bulletin, sectionIdentifier)[@"challengeIdentifier"];
    } else if (conversationGoal && bulletin != nil && douyin) {
        NSString *threadIdentifier =
            MFNotificationThreadIdentifierFromRequestPresenter(bulletin);
        conversationIdentifier = threadIdentifier.length > 0 ?
            [MFPlatformQuickReplyTransport
                opaqueHandleForNotificationThreadIdentifier:threadIdentifier
                bundleIdentifier:sectionIdentifier] : nil;
    }
    MFSmallWindowRequestGoal goal = conversationGoal && (liveIdentityPlatform || douyin) ?
        MFSmallWindowRequestGoalConversationWindow : MFSmallWindowRequestGoalAppWindow;
    NSString *challenge = liveIdentityPlatform ? conversationIdentifier : nil;
    BOOL admitted = [[MFSmallWindowService sharedService]
        openBarrageBundleIdentifierIfAdmissible:sectionIdentifier
                         conversationIdentifier:conversationIdentifier
                                           goal:goal
                                 outcomeHandler:^(NSDictionary<NSString *, id> *snapshot) {
        if (challenge.length > 0 && [snapshot[@"terminal"] boolValue]) {
            [MFPlatformQuickReplyTransport discardNotificationIdentityChallenge:challenge
                bundleIdentifier:sectionIdentifier];
        }
        NSLog(@"[MeiFlow] barrage-open stage=request-outcome bundle=%@ goal=%@ outcome=%@ windowCommitted=%d terminal=%d success=%d reason=%@ exactConversationRouted=%d identityLogged=0",
              snapshot[@"bundleIdentifier"], snapshot[@"goal"], snapshot[@"stage"],
              [snapshot[@"windowCommitted"] boolValue], [snapshot[@"terminal"] boolValue],
              [snapshot[@"success"] boolValue], snapshot[@"reason"],
              [snapshot[@"stage"] isEqualToString:@"conversation-reached"]);
    }];
    if (!admitted && challenge.length > 0) {
        [MFPlatformQuickReplyTransport discardNotificationIdentityChallenge:challenge
            bundleIdentifier:sectionIdentifier];
    }
    NSLog(@"[MeiFlow] barrage-open stage=%@ section=%@ goal=%@ challengeReady=%d presentation=lightweight systemActionExecuted=0 exactConversationRouted=0 identityLogged=0",
          admitted ? @"admitted" : @"admission-rejected", sectionIdentifier,
          goal == MFSmallWindowRequestGoalConversationWindow ? @"conversation-window" : @"app-window",
          conversationIdentifier.length > 0);
    return admitted;
}

- (void)observePublishedBulletin:(id)bulletin
               sectionIdentifier:(NSString *)sectionIdentifier {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self observePublishedBulletin:bulletin
                         sectionIdentifier:sectionIdentifier];
        });
        return;
    }
    if (bulletin == nil) {
        return;
    }
    BOOL liveIdentityPlatform =
        [sectionIdentifier isEqualToString:MFNotificationQQBundleIdentifier] ||
        [sectionIdentifier isEqualToString:
            MFNotificationWeChatBundleIdentifier];
    if (liveIdentityPlatform) {
        // An App that has not connected since SpringBoard started cannot
        // answer the lookup; its own inventory reports unread when it does.
        if (![MFPlatformQuickReplyTransport
                hasLiveClientGenerationForBundleIdentifier:sectionIdentifier]) {
            NSLog(@"[MeiFlow] platform-quick-reply-unread event=background-bulletin platform=%@ skipped=no-client-generation challengeRegistered=0 systemActionExecuted=0 identityLogged=0",
                  [sectionIdentifier isEqualToString:
                    MFNotificationQQBundleIdentifier] ? @"qq" : @"wechat");
            return;
        }
        NSDictionary<NSString *, id> *challenge =
            MFRegisterNotificationIdentityChallenge(
                bulletin, sectionIdentifier);
        NSString *challengeIdentifier =
            challenge[@"challengeIdentifier"];
        if (self.unreadQueue == nil) {
            self.unreadQueue = [[MFNotificationUnreadQueue alloc] initWithSubmit:^BOOL(NSString *bundle, NSString *challengeID, dispatch_block_t done) {
                return [MFPlatformQuickReplyTransport enqueueNotificationUnreadForBundleIdentifier:bundle
                    challengeIdentifier:challengeID hasUnread:YES timeToLive:MFNotificationUnreadResolutionTimeToLive
                    completion:^(__unused NSString *requestID,__unused BOOL ack,__unused BOOL success,__unused NSString *reason){done();}] != nil;
            } usable:^BOOL(NSString *bundle,NSString *challengeID){
                return [MFPlatformQuickReplyTransport notificationIdentityChallengeCanBeEnqueued:challengeID bundleIdentifier:bundle];
            } discard:^(NSString *bundle,NSString *challengeID){
                [MFPlatformQuickReplyTransport discardNotificationIdentityChallenge:challengeID bundleIdentifier:bundle];
            }];
        }
        BOOL requestQueued = [self.unreadQueue enqueueBundle:sectionIdentifier challenge:challengeIdentifier];
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=background-bulletin platform=%@ visitedNodes=%@ stringCandidates=%@ URLComponentCandidates=%@ tokens=%@ challengeReady=%d backgroundIntentQueued=%d systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0 nicknameLogged=0 bodyLogged=0",
              [sectionIdentifier isEqualToString:
                MFNotificationQQBundleIdentifier] ? @"qq" : @"wechat",
              challenge[@"visitedNodeCount"] ?: @0,
              challenge[@"stringCandidateCount"] ?: @0,
              challenge[@"URLComponentCandidateCount"] ?: @0,
              challenge[@"tokenCount"] ?: @0,
              challengeIdentifier.length > 0,
              requestQueued);
        return;
    }
    if ([sectionIdentifier isEqualToString:
            MFNotificationDouyinBundleIdentifier]) {
        NSString *threadIdentifier =
            MFNotificationThreadIdentifierFromRequestPresenter(bulletin);
        NSString *handle = threadIdentifier.length > 0 ?
            [MFPlatformQuickReplyTransport
                opaqueHandleForNotificationThreadIdentifier:threadIdentifier
                bundleIdentifier:sectionIdentifier] : nil;
        NSDictionary<NSString *, id> *diagnostic = handle.length > 0 ? @{} :
            MFWeChatNotificationIdentityDiagnostic(
                bulletin,
                ^NSString *(NSString *candidate) {
                    return [MFPlatformQuickReplyTransport
                        opaqueHandleForNotificationIdentityCandidate:candidate
                        bundleIdentifier:sectionIdentifier];
                });
        if (handle.length == 0 &&
            [diagnostic[@"matchedOpaqueHandle"] isKindOfClass:NSString.class]) {
            handle = diagnostic[@"matchedOpaqueHandle"];
        }
        BOOL markedUnread = handle.length > 0 &&
            [MFPlatformQuickReplyTransport setSpringBoardUnreadState:YES
                forOpaqueHandle:handle bundleIdentifier:sectionIdentifier];
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=background-bulletin platform=douyin threadPresent=%d fallbackVisitedNodes=%@ fallbackUniqueMatches=%@ uniqueHandle=%d markedUnread=%d systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 nicknameLogged=0 bodyLogged=0",
              threadIdentifier.length > 0,
              diagnostic[@"visitedNodeCount"] ?: @0,
              diagnostic[@"uniqueMatchCount"] ?: @0,
              handle.length > 0,
              markedUnread);
        return;
    }
}

- (BOOL)handleBannerTransitionForRequestPresenter:(id)requestPresenter
                                            stage:(NSInteger)stage
                                          trigger:(NSInteger)trigger {
    if (!MFNotificationTriggerIsPullDown(trigger) ||
        ![NSThread isMainThread] || requestPresenter == nil ||
        !MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES) ||
        !MFSmallWindowPreferenceBool(@"NotificationDownSwipeEnabledV2", YES)) {
        return NO;
    }
    MFSystemLockStateResolution lockState = MFResolveSystemLockState(NULL);
    if (lockState != MFSystemLockStateResolutionUnlocked) {
        if (lockState == MFSystemLockStateResolutionUnresolved) {
            NSLog(@"[MeiFlow] notification-small-window stage=admission-rejected reason=lock-state-unresolved systemActionExecuted=0 failClosed=1");
        }
        return NO;
    }

    NSString *sectionIdentifier =
        MFNotificationSectionIdentifierFromObject(requestPresenter);
    if (sectionIdentifier.length == 0) {
        return NO;
    }
    // Compare the actual notification request, not its App or conversation.
    // These object getters are already used by notification identity traversal.
    // A presenter can be reused for a different request within this interval.
    id notificationRequest = MFNotificationObjectByCallingSelector(
        requestPresenter, @"notificationRequest") ?:
        MFNotificationObjectByCallingSelector(requestPresenter, @"request") ?:
        MFNotificationObjectByCallingSelector(requestPresenter, @"bulletin");
    if (notificationRequest != nil &&
        self.lastAdmittedNotificationRequest == notificationRequest &&
        [self.lastAdmittedBundleIdentifier isEqualToString:sectionIdentifier] &&
        self.lastAdmissionDate != nil &&
        -[self.lastAdmissionDate timeIntervalSinceNow] < 1.0) {
        return NO;
    }

    NSString *conversationIdentifier = nil;
    BOOL liveIdentityPlatform =
        [sectionIdentifier isEqualToString:MFNotificationWeChatBundleIdentifier] ||
        [sectionIdentifier isEqualToString:MFNotificationQQBundleIdentifier];
    if (liveIdentityPlatform) {
        NSDictionary<NSString *, id> *challenge =
            MFRegisterNotificationIdentityChallenge(
                requestPresenter, sectionIdentifier);
        conversationIdentifier = challenge[@"challengeIdentifier"];
        NSLog(@"[MeiFlow] platform-notification-identity event=challenge-registered platform=%@ visitedNodes=%@ stringCandidates=%@ URLComponentCandidates=%@ tokens=%@ candidateShapes=%@ challengeReady=%d exactConversationRouted=0 systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0 nicknameLogged=0 bodyLogged=0",
              [sectionIdentifier isEqualToString:
                MFNotificationQQBundleIdentifier] ? @"qq" : @"wechat",
              challenge[@"visitedNodeCount"] ?: @0,
              challenge[@"stringCandidateCount"] ?: @0,
              challenge[@"URLComponentCandidateCount"] ?: @0,
              challenge[@"tokenCount"] ?: @0,
              challenge[@"candidateShapes"] ?: @[],
              conversationIdentifier.length > 0);
    } else if ([sectionIdentifier isEqualToString:
                    MFNotificationDouyinBundleIdentifier]) {
        NSString *threadIdentifier =
            MFNotificationThreadIdentifierFromRequestPresenter(
                requestPresenter);
        conversationIdentifier = threadIdentifier.length > 0 ?
            [MFPlatformQuickReplyTransport
                opaqueHandleForNotificationThreadIdentifier:
                    threadIdentifier
                bundleIdentifier:sectionIdentifier] : nil;
        NSLog(@"[MeiFlow] platform-notification-identity event=resolved platform=douyin threadPresent=%d uniqueHandle=%d exactConversationRouted=0 systemActionExecuted=0 identityLogged=0 nicknameLogged=0 bodyLogged=0",
              threadIdentifier.length > 0,
              conversationIdentifier.length > 0);
    }

    // Never invoke a notification action here. Exact notification identity
    // routing is carried as a platform-isolated opaque handle; doing the system
    // action before the floating owner commits can return Workspace ownership
    // to a fullscreen App.
    BOOL conversationGoal =
        [sectionIdentifier isEqualToString:MFNotificationWeChatBundleIdentifier] ||
        [sectionIdentifier isEqualToString:MFNotificationQQBundleIdentifier] ||
        [sectionIdentifier isEqualToString:MFNotificationDouyinBundleIdentifier];
    __weak typeof(self) weakSelf = self;
    NSUInteger admissionGeneration = self.lastAdmissionGeneration + 1;
    BOOL admitted = [[MFSmallWindowService sharedService]
        openNotificationBundleIdentifierIfAdmissible:sectionIdentifier
                              conversationIdentifier:conversationIdentifier
                                                goal:conversationGoal ?
            MFSmallWindowRequestGoalConversationWindow : MFSmallWindowRequestGoalAppWindow
                                      outcomeHandler:^(NSDictionary<NSString *, id> *snapshot) {
        // Resource cleanup belongs to this result even if a newer UI admission
        // makes its presentation stale. Consumed lookup material is already gone.
        if (liveIdentityPlatform && [snapshot[@"terminal"] boolValue]) {
            [MFPlatformQuickReplyTransport discardNotificationIdentityChallenge:conversationIdentifier
                bundleIdentifier:sectionIdentifier];
        }
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.lastAdmissionGeneration != admissionGeneration) {
            return;
        }
        self.latestRequestOutcome = snapshot;
        // A failed admitted attempt must permit an immediate retry. Admission
        // alone no longer keeps the gesture deduplicated as if it succeeded.
        if ([snapshot[@"terminal"] boolValue] &&
            ![snapshot[@"success"] boolValue] &&
            [self.lastAdmittedBundleIdentifier isEqualToString:
                snapshot[@"bundleIdentifier"]]) {
            self.lastAdmissionDate = nil;
        }
        NSLog(@"[MeiFlow] notification-small-window stage=request-outcome bundle=%@ goal=%@ outcome=%@ windowCommitted=%d terminal=%d success=%d reason=%@ exactConversationRouted=%d identityLogged=0",
              snapshot[@"bundleIdentifier"], snapshot[@"goal"],
              snapshot[@"stage"], [snapshot[@"windowCommitted"] boolValue],
              [snapshot[@"terminal"] boolValue], [snapshot[@"success"] boolValue],
              snapshot[@"reason"],
              [snapshot[@"stage"] isEqualToString:@"conversation-reached"]);
    }];
    if (!admitted) {
        if (liveIdentityPlatform) {
            [MFPlatformQuickReplyTransport discardNotificationIdentityChallenge:conversationIdentifier
                bundleIdentifier:sectionIdentifier];
        }
        NSLog(@"[MeiFlow] notification-small-window stage=admission-rejected section=%@ transitionStage=%ld trigger=%ld systemActionExecuted=0",
              sectionIdentifier,
              (long)stage,
              (long)trigger);
        return NO;
    }

    self.lastAdmittedBundleIdentifier = sectionIdentifier;
    self.lastAdmittedNotificationRequest = notificationRequest;
    self.lastAdmissionGeneration = admissionGeneration;
    self.lastAdmissionDate = [NSDate date];
    NSLog(@"[MeiFlow] notification-small-window stage=admitted section=%@ transitionStage=%ld trigger=%ld presentation=lightweight exactConversationRequested=%d systemActionExecuted=0 exactConversationRouted=0",
          sectionIdentifier,
          (long)stage,
          (long)trigger,
          conversationIdentifier.length > 0);
    return YES;
}

@end
