#import "MFNotificationSmallWindowController.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowService.h"
#import "MFSystemLockState.h"
#import "MFWeChatNotificationIdentityProbe.h"
#import "../QuickReply/MFQuickReplySpringBoardStore.h"
#import "../QuickReply/MFQuickReplyTransport.h"
#import "../QuickReply/MFPlatformQuickReplyTransport.h"

static NSString *const MFNotificationWeChatBundleIdentifier = @"com.tencent.xin";
static NSString *const MFNotificationQQBundleIdentifier = @"com.tencent.mqq";
static NSString *const MFNotificationDouyinBundleIdentifier =
    @"com.ss.iphone.ugc.Aweme";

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

- (void)observePublishedBulletin:(id)bulletin
               sectionIdentifier:(NSString *)sectionIdentifier {
    if (bulletin == nil) {
        return;
    }
    if ([sectionIdentifier isEqualToString:MFNotificationQQBundleIdentifier]) {
        MFQuickReplySpringBoardStore *store =
            [MFQuickReplySpringBoardStore
                storeForPlatformBundleIdentifier:sectionIdentifier];
        NSDictionary<NSString *, id> *diagnostic =
            MFWeChatNotificationIdentityDiagnostic(
                bulletin,
                ^NSString *(NSString *candidate) {
                    return [MFPlatformQuickReplyTransport
                        opaqueHandleForNotificationIdentityCandidate:candidate
                        bundleIdentifier:sectionIdentifier];
                });
        NSString *handle = [diagnostic[@"matchedOpaqueHandle"]
            isKindOfClass:NSString.class] ?
                diagnostic[@"matchedOpaqueHandle"] : nil;
        BOOL markedUnread = handle.length > 0 &&
            [MFPlatformQuickReplyTransport setSpringBoardUnreadState:YES
                forOpaqueHandle:handle bundleIdentifier:sectionIdentifier];
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=background-bulletin platform=qq storeRecords=%lu visitedNodes=%@ stringCandidates=%@ uniqueMatches=%@ uniqueHandle=%d markedUnread=%d systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 nicknameLogged=0 bodyLogged=0",
              (unsigned long)store.records.count,
              diagnostic[@"visitedNodeCount"],
              diagnostic[@"stringCandidateCount"],
              diagnostic[@"uniqueMatchCount"],
              handle.length > 0,
              markedUnread);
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
    if (![sectionIdentifier isEqualToString:
            MFNotificationWeChatBundleIdentifier]) {
        return;
    }
    MFQuickReplySpringBoardStore *store =
        [MFQuickReplySpringBoardStore sharedStore];
    NSDictionary<NSString *, id> *diagnostic =
        MFWeChatNotificationIdentityDiagnostic(
            bulletin,
            ^NSString *(NSString *candidate) {
                return [store recordForInternalUsername:candidate]
                    .opaqueHandle;
            });
    NSString *handle = [diagnostic[@"matchedOpaqueHandle"]
        isKindOfClass:NSString.class] ?
            diagnostic[@"matchedOpaqueHandle"] : nil;
    BOOL markedUnread = handle.length > 0 &&
        [MFQuickReplyTransport setSpringBoardUnreadState:YES
            forOpaqueSessionHandle:handle];
    NSLog(@"[MeiFlow] wechat-notification-unread event=bulletin-observed storeRecords=%lu visitedNodes=%@ stringCandidates=%@ uniqueMatches=%@ markedUnread=%d systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 nicknameLogged=0 bodyLogged=0",
          (unsigned long)store.records.count,
          diagnostic[@"visitedNodeCount"],
          diagnostic[@"stringCandidateCount"],
          diagnostic[@"uniqueMatchCount"],
          markedUnread);
}

- (BOOL)handleBannerTransitionForRequestPresenter:(id)requestPresenter
                                            stage:(NSInteger)stage
                                          trigger:(NSInteger)trigger {
    if (![NSThread isMainThread] || requestPresenter == nil ||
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
    if ([self.lastAdmittedBundleIdentifier isEqualToString:sectionIdentifier] &&
        self.lastAdmissionDate != nil &&
        -[self.lastAdmissionDate timeIntervalSinceNow] < 1.0) {
        return NO;
    }

    NSString *conversationIdentifier = nil;
    if ([sectionIdentifier isEqualToString:
            MFNotificationWeChatBundleIdentifier]) {
        MFQuickReplySpringBoardStore *store =
            [MFQuickReplySpringBoardStore sharedStore];
        NSDictionary<NSString *, id> *diagnostic =
            MFWeChatNotificationIdentityDiagnostic(
                requestPresenter,
                ^NSString *(NSString *candidate) {
                    return [store recordForInternalUsername:candidate]
                        .opaqueHandle;
                });
        NSLog(@"[MeiFlow] wechat-notification-identity event=probe storeRecords=%lu visitedNodes=%@ stringCandidates=%@ urlComponentCandidates=%@ uniqueMatches=%@ matchedPaths=%@ schema=%@ exactConversationRouted=0 systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 nicknameLogged=0 bodyLogged=0",
              (unsigned long)store.records.count,
              diagnostic[@"visitedNodeCount"],
              diagnostic[@"stringCandidateCount"],
              diagnostic[@"URLComponentCandidateCount"],
              diagnostic[@"uniqueMatchCount"],
              diagnostic[@"matchedPaths"],
              diagnostic[@"schema"]);
        conversationIdentifier = [diagnostic[@"matchedOpaqueHandle"]
            isKindOfClass:NSString.class] ?
                diagnostic[@"matchedOpaqueHandle"] : nil;
    } else if ([sectionIdentifier isEqualToString:
                    MFNotificationQQBundleIdentifier]) {
        MFQuickReplySpringBoardStore *store =
            [MFQuickReplySpringBoardStore
                storeForPlatformBundleIdentifier:sectionIdentifier];
        NSDictionary<NSString *, id> *diagnostic =
            MFWeChatNotificationIdentityDiagnostic(
                requestPresenter,
                ^NSString *(NSString *candidate) {
                    return [MFPlatformQuickReplyTransport
                        opaqueHandleForNotificationIdentityCandidate:candidate
                        bundleIdentifier:sectionIdentifier];
                });
        conversationIdentifier = [diagnostic[@"matchedOpaqueHandle"]
            isKindOfClass:NSString.class] ?
                diagnostic[@"matchedOpaqueHandle"] : nil;
        NSLog(@"[MeiFlow] platform-notification-identity event=object-graph-resolved platform=qq storeRecords=%lu visitedNodes=%@ stringCandidates=%@ urlComponentCandidates=%@ uniqueMatches=%@ matchedPaths=%@ uniqueHandle=%d exactConversationRouted=0 systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 nicknameLogged=0 bodyLogged=0",
              (unsigned long)store.records.count,
              diagnostic[@"visitedNodeCount"],
              diagnostic[@"stringCandidateCount"],
              diagnostic[@"URLComponentCandidateCount"],
              diagnostic[@"uniqueMatchCount"],
              diagnostic[@"matchedPaths"],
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
    BOOL admitted = [[MFSmallWindowService sharedService]
        openNotificationBundleIdentifierIfAdmissible:sectionIdentifier
                              conversationIdentifier:conversationIdentifier];
    if (!admitted) {
        NSLog(@"[MeiFlow] notification-small-window stage=admission-rejected section=%@ transitionStage=%ld trigger=%ld systemActionExecuted=0",
              sectionIdentifier,
              (long)stage,
              (long)trigger);
        return NO;
    }

    self.lastAdmittedBundleIdentifier = sectionIdentifier;
    self.lastAdmissionDate = [NSDate date];
    NSLog(@"[MeiFlow] notification-small-window stage=admitted section=%@ transitionStage=%ld trigger=%ld presentation=lightweight exactConversationRequested=%d systemActionExecuted=0 exactConversationRouted=0",
          sectionIdentifier,
          (long)stage,
          (long)trigger,
          conversationIdentifier.length > 0);
    return YES;
}

@end
