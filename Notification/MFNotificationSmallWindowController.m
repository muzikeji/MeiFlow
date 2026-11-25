#import "MFNotificationGesturePolicy.h"
#import "../Runtime/MFPrivateABI.h"
#import "../Runtime/MFConstants.h"
#import "QuickReply/SpringBoard/MFNotificationUnreadQueue.h"
#import "QuickReply/Shared/MFNotificationObjectGraph.h"
#import "MFNotificationSmallWindowController.h"
#import "MFNotificationBannerDismissal.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdlib.h>

#import "MFNotificationConversationLookup.h"
#import "MFNotificationWindowOpening.h"
#import "../Runtime/MFPreferences.h"
#import "../Runtime/MFSystemLockState.h"
#import "QuickReply/Shared/MFPlatformQuickReplyTransport.h"
#import "QuickReply/Shared/MFQuickReplyPlatform.h"

static NSTimeInterval const MFNotificationUnreadResolutionTimeToLive = 4.0;

static id MFNotificationObjectByCallingSelector(id object,
                                                NSString *selectorName) {
    return MFPrivateABIObjectGetter(object, selectorName);
}

static NSString *MFNotificationSectionIdentifierFromObject(id rootObject) {
    if (rootObject == nil) {
        return nil;
    }
    NSArray<NSString *> *identifierSelectors = @[
        @"sectionIdentifier", @"sectionID"
    ];
    NSArray<NSString *> *childSelectors =
        MFNotificationObjectGraphChildSelectors();
    __block NSString *sectionIdentifier = nil;
    MFNotificationObjectGraphWalk(rootObject, 28, NSUIntegerMax,
        ^BOOL(id object, __unused NSString *path, __unused NSUInteger depth,
              __unused BOOL childrenAllowed, MFNotificationObjectGraphEnqueue enqueue) {
        for (NSString *selectorName in identifierSelectors) {
            id identifier = MFNotificationObjectByCallingSelector(
                object, selectorName);
            if ([identifier isKindOfClass:NSString.class] &&
                [(NSString *)identifier length] > 0) {
                sectionIdentifier = identifier;
                return NO;
            }
        }
        for (NSString *selectorName in childSelectors) {
            id child = MFNotificationObjectByCallingSelector(
                object, selectorName);
            if (![child isKindOfClass:NSString.class] &&
                ![child isKindOfClass:NSNumber.class]) {
                enqueue(child, nil);
            }
        }
        return YES;
    });
    return sectionIdentifier;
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


static id<MFNotificationWindowOpening> MFNotificationInstalledWindowOpener;

@implementation MFNotificationSmallWindowController

+ (void)setWindowOpener:(id<MFNotificationWindowOpening>)opener {
    MFNotificationInstalledWindowOpener = opener;
}

+ (id<MFNotificationWindowOpening>)windowOpener {
    return MFNotificationInstalledWindowOpener;
}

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
    if (![NSThread isMainThread] || sectionIdentifier.length == 0) {
        return NO;
    }
    if (!MFPreferencesBool(@"SmallWindowEnabled", YES)) {
        NSLog(@"[MeiFlow] barrage-open stage=admission-rejected reason=small-window-disabled systemActionExecuted=0 failClosed=1");
        return NO;
    }
    MFSystemLockStateResolution lockState = MFResolveSystemLockState(NULL);
    if (lockState != MFSystemLockStateResolutionUnlocked) {
        NSLog(@"[MeiFlow] barrage-open stage=admission-rejected reason=%@ systemActionExecuted=0 failClosed=1",
              lockState == MFSystemLockStateResolutionUnresolved ? @"lock-state-unresolved" : @"locked");
        return NO;
    }
    id<MFNotificationWindowOpening> opener = [MFNotificationSmallWindowController windowOpener];
    if (opener == nil) {
        NSLog(@"[MeiFlow] barrage-open stage=admission-rejected reason=window-opener-missing systemActionExecuted=0 failClosed=1");
        return NO;
    }
    // The same opaque material as the pull-down: a one-time challenge for
    // WeChat / QQ / Douyin; never a raw identity.
    BOOL conversationPlatform =
        MFNotificationConversationReferenceKindForBundleIdentifier(sectionIdentifier) !=
            MFNotificationConversationReferenceKindNone;
    MFNotificationConversationReference *reference = conversationGoal && bulletin != nil ?
        MFNotificationConversationReferenceResolve(bulletin, sectionIdentifier) : nil;
    NSString *conversationIdentifier = reference.identifier;
    MFNotificationOpenGoal goal = conversationGoal && conversationPlatform ?
        MFNotificationOpenGoalConversationWindow : MFNotificationOpenGoalAppWindow;
    BOOL admitted = [opener
        openBarrageBundleIdentifierIfAdmissible:sectionIdentifier
                         conversationIdentifier:conversationIdentifier
                               notificationGoal:goal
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
          goal == MFNotificationOpenGoalConversationWindow ? @"conversation-window" : @"app-window",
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
        NSString *platform = MFQuickReplyPlatformIdentifier(
            MFQuickReplyPlatformFromBundleIdentifier(sectionIdentifier));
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
}

- (BOOL)handleBannerTransitionForRequestPresenter:(id)requestPresenter
                                            stage:(NSInteger)stage
                                          trigger:(NSInteger)trigger {
    if (!MFNotificationTriggerIsPullDown(trigger) ||
        ![NSThread isMainThread] || requestPresenter == nil ||
        !MFPreferencesBool(@"SmallWindowEnabled", YES) ||
        !MFPreferencesBool(@"NotificationDownSwipeEnabledV2", YES)) {
        return NO;
    }
    MFSystemLockStateResolution lockState = MFResolveSystemLockState(NULL);
    if (lockState != MFSystemLockStateResolutionUnlocked) {
        if (lockState == MFSystemLockStateResolutionUnresolved) {
            NSLog(@"[MeiFlow] notification-small-window stage=admission-rejected reason=lock-state-unresolved systemActionExecuted=0 failClosed=1");
        }
        return NO;
    }

    id<MFNotificationWindowOpening> opener = [MFNotificationSmallWindowController windowOpener];
    if (opener == nil) {
        NSLog(@"[MeiFlow] notification-small-window stage=admission-rejected reason=window-opener-missing systemActionExecuted=0 failClosed=1");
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
    }

    // Never invoke a notification action here. Exact notification identity
    // routing is carried as a platform-isolated opaque handle; doing the system
    // action before the floating owner commits can return Workspace ownership
    // to a fullscreen App.
    BOOL conversationGoal =
        reference.kind != MFNotificationConversationReferenceKindNone;
    __weak typeof(self) weakSelf = self;
    NSUInteger admissionGeneration = self.lastAdmissionGeneration + 1;
    BOOL admitted = [opener
        openNotificationBundleIdentifierIfAdmissible:sectionIdentifier
                              conversationIdentifier:conversationIdentifier
                                    notificationGoal:conversationGoal ?
            MFNotificationOpenGoalConversationWindow : MFNotificationOpenGoalAppWindow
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
