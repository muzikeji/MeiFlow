#import "MFNotificationGesturePolicy.h"
#import "../../Runtime/MFConstants.h"
#import "QuickReply/MFNotificationUnreadQueue.h"
#import "MFNotificationSmallWindowController.h"
#import "MFNotificationBannerDismissal.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdlib.h>

#import "MFNotificationConversationLookup.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowService.h"
#import "MFSystemLockState.h"
#import "QuickReply/MFPlatformQuickReplyTransport.h"

static NSString *const MFNotificationQQBundleIdentifier = MF_NS(MF_BUNDLE_ID_QQ);
static NSTimeInterval const MFNotificationUnreadResolutionTimeToLive = 4.0;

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

- (void)dismissConsumedBannerForRequestPresenter:(id)requestPresenter
                                     destination:(id)destination {
    MFNotificationBannerDismissConsumed(requestPresenter, destination);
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
    // The same opaque material as the pull-down: a one-time challenge for
    // WeChat/QQ, a current opaque handle for Douyin; never a raw identity.
    BOOL conversationPlatform =
        MFNotificationConversationReferenceKindForBundleIdentifier(sectionIdentifier) !=
            MFNotificationConversationReferenceKindNone;
    MFNotificationConversationReference *reference = conversationGoal && bulletin != nil ?
        MFNotificationConversationReferenceResolve(bulletin, sectionIdentifier) : nil;
    NSString *conversationIdentifier = reference.identifier;
    if (reference.kind == MFNotificationConversationReferenceKindOpaqueHandle) {
        NSLog(@"[MeiFlow] barrage-open stage=douyin-identity threadPresent=%d fallbackVisitedNodes=%@ fallbackUniqueMatches=%@ uniqueHandle=%d identityLogged=0",
              [reference.details[@"threadPresent"] boolValue],
              reference.details[@"fallbackVisitedNodes"] ?: @0,
              reference.details[@"fallbackUniqueMatches"] ?: @0,
              conversationIdentifier.length > 0);
    }
    MFSmallWindowRequestGoal goal = conversationGoal && conversationPlatform ?
        MFSmallWindowRequestGoalConversationWindow : MFSmallWindowRequestGoalAppWindow;
    BOOL admitted = [[MFSmallWindowService sharedService]
        openBarrageBundleIdentifierIfAdmissible:sectionIdentifier
                         conversationIdentifier:conversationIdentifier
                                           goal:goal
                                 outcomeHandler:^(NSDictionary<NSString *, id> *snapshot) {
        if ([snapshot[@"terminal"] boolValue]) {
            MFNotificationConversationReferenceDiscard(reference, sectionIdentifier);
        }
        NSLog(@"[MeiFlow] barrage-open stage=request-outcome bundle=%@ goal=%@ outcome=%@ windowCommitted=%d terminal=%d success=%d reason=%@ exactConversationRouted=%d identityLogged=0",
              snapshot[@"bundleIdentifier"], snapshot[@"goal"], snapshot[@"stage"],
              [snapshot[@"windowCommitted"] boolValue], [snapshot[@"terminal"] boolValue],
              [snapshot[@"success"] boolValue], snapshot[@"reason"],
              [snapshot[@"stage"] isEqualToString:@"conversation-reached"]);
    }];
    if (!admitted) {
        MFNotificationConversationReferenceDiscard(reference, sectionIdentifier);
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
    MFNotificationConversationReferenceKind kind =
        MFNotificationConversationReferenceKindForBundleIdentifier(sectionIdentifier);
    if (kind == MFNotificationConversationReferenceKindChallenge) {
        NSString *platform = [sectionIdentifier isEqualToString:
            MFNotificationQQBundleIdentifier] ? @"qq" : @"wechat";
        // An App that has not connected since SpringBoard started cannot
        // answer the lookup; its own inventory reports unread when it does.
        if (![MFPlatformQuickReplyTransport
                hasLiveClientGenerationForBundleIdentifier:sectionIdentifier]) {
            NSLog(@"[MeiFlow] platform-quick-reply-unread event=background-bulletin platform=%@ skipped=no-client-generation challengeRegistered=0 systemActionExecuted=0 identityLogged=0",
                  platform);
            return;
        }
        MFNotificationConversationReference *reference =
            MFNotificationConversationReferenceResolve(bulletin, sectionIdentifier);
        NSString *challengeIdentifier = reference.identifier;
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
              platform,
              reference.details[@"visitedNodeCount"] ?: @0,
              reference.details[@"stringCandidateCount"] ?: @0,
              reference.details[@"URLComponentCandidateCount"] ?: @0,
              reference.details[@"tokenCount"] ?: @0,
              challengeIdentifier.length > 0,
              requestQueued);
        return;
    }
    if (kind == MFNotificationConversationReferenceKindOpaqueHandle) {
        MFNotificationConversationReference *reference =
            MFNotificationConversationReferenceResolve(bulletin, sectionIdentifier);
        NSString *handle = reference.identifier;
        BOOL markedUnread = handle.length > 0 &&
            [MFPlatformQuickReplyTransport setSpringBoardUnreadState:YES
                forOpaqueHandle:handle bundleIdentifier:sectionIdentifier];
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=background-bulletin platform=douyin threadPresent=%d fallbackVisitedNodes=%@ fallbackUniqueMatches=%@ uniqueHandle=%d markedUnread=%d systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 nicknameLogged=0 bodyLogged=0",
              [reference.details[@"threadPresent"] boolValue],
              reference.details[@"fallbackVisitedNodes"] ?: @0,
              reference.details[@"fallbackUniqueMatches"] ?: @0,
              handle.length > 0,
              markedUnread);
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

    MFNotificationConversationReference *reference =
        MFNotificationConversationReferenceResolve(requestPresenter, sectionIdentifier);
    NSString *conversationIdentifier = reference.identifier;
    if (reference.kind == MFNotificationConversationReferenceKindChallenge) {
        NSLog(@"[MeiFlow] platform-notification-identity event=challenge-registered platform=%@ visitedNodes=%@ stringCandidates=%@ URLComponentCandidates=%@ tokens=%@ candidateShapes=%@ challengeReady=%d exactConversationRouted=0 systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0 nicknameLogged=0 bodyLogged=0",
              reference.platform,
              reference.details[@"visitedNodeCount"] ?: @0,
              reference.details[@"stringCandidateCount"] ?: @0,
              reference.details[@"URLComponentCandidateCount"] ?: @0,
              reference.details[@"tokenCount"] ?: @0,
              reference.details[@"candidateShapes"] ?: @[],
              conversationIdentifier.length > 0);
    } else if (reference.kind == MFNotificationConversationReferenceKindOpaqueHandle) {
        NSLog(@"[MeiFlow] platform-notification-identity event=resolved platform=douyin threadPresent=%d fallbackUniqueMatches=%@ uniqueHandle=%d exactConversationRouted=0 systemActionExecuted=0 identityLogged=0 nicknameLogged=0 bodyLogged=0",
              [reference.details[@"threadPresent"] boolValue],
              reference.details[@"fallbackUniqueMatches"] ?: @0,
              conversationIdentifier.length > 0);
    }

    // Never invoke a notification action here. Exact notification identity
    // routing is carried as a platform-isolated opaque handle; doing the system
    // action before the floating owner commits can return Workspace ownership
    // to a fullscreen App.
    BOOL conversationGoal =
        reference.kind != MFNotificationConversationReferenceKindNone;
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
        if ([snapshot[@"terminal"] boolValue]) {
            MFNotificationConversationReferenceDiscard(reference, sectionIdentifier);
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
        MFNotificationConversationReferenceDiscard(reference, sectionIdentifier);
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
