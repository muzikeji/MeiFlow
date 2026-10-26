// Shared by MFSmallWindowService.m and MFSmallWindowAdmissionController.m
// (audit D14, 2026-10-22): the constants and helpers the Router slice used
// from the service file. Internal to SmallWindow/Service.
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "QuickReply/Shared/MFPlatformQuickReplyTransport.h"
#import "QuickReply/Shared/MFQuickReplyPlatform.h"
#import "QuickReply/Shared/MFQuickReplyLimits.h"

static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationRetryInterval = 0.25;
static NSUInteger const
    MFSmallWindowNotificationConversationActivationMaximumAttempts = 48;
// Covers the App's ready wait (<= 1.5 s) plus its settle deadline (3 s);
// the contract is spelled out in QuickReply/MFQuickReplyLimits.h (B36).
static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationTimeToLive =
        MFQuickReplyNotificationActivationTimeToLive;
static NSTimeInterval const MFLauncherIntentMaximumAgeSeconds = 10.0;
static NSTimeInterval const MFLauncherIntentRecheckInterval = 0.10;

static inline BOOL MFSmallWindowBundleSupportsConversation(
    NSString *bundleIdentifier
) {
    return MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier) !=
        MFQuickReplyPlatformUnknown;
}

static inline BOOL MFSmallWindowConversationHandleExists(
    NSString *bundleIdentifier,
    NSString *opaqueHandle
) {
    // Every conversation platform names a notification's conversation by a
    // one-time challenge (Douyin too since 425).
    return opaqueHandle.length > 0 &&
        MFSmallWindowBundleSupportsConversation(bundleIdentifier) &&
        [MFPlatformQuickReplyTransport
            notificationIdentityChallengeExists:opaqueHandle
            bundleIdentifier:bundleIdentifier];
}

static inline NSDictionary<NSString *, id> *MFSmallWindowConversationSnapshot(
    NSString *bundleIdentifier
) {
    return [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:bundleIdentifier];
}

static inline id MFSmallWindowInstalledApplicationForBundleIdentifier(
    NSString *bundleIdentifier
) {
    Class controllerClass = NSClassFromString(@"SBApplicationController");
    Method sharedMethod = class_getClassMethod(
        controllerClass, NSSelectorFromString(@"sharedInstance"));
    Method lookupMethod = class_getInstanceMethod(
        controllerClass,
        NSSelectorFromString(@"applicationWithBundleIdentifier:"));
    const char *sharedTypes = sharedMethod == NULL ? NULL :
        method_getTypeEncoding(sharedMethod);
    const char *lookupTypes = lookupMethod == NULL ? NULL :
        method_getTypeEncoding(lookupMethod);
    if (sharedTypes == NULL || lookupTypes == NULL ||
        sharedTypes[0] != '@' || lookupTypes[0] != '@' ||
        method_getNumberOfArguments(sharedMethod) != 2 ||
        method_getNumberOfArguments(lookupMethod) != 3) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id controller = sendObject(
            controllerClass, NSSelectorFromString(@"sharedInstance"));
        id (*sendObjectArgument)(id, SEL, id) = (void *)objc_msgSend;
        return sendObjectArgument(
            controller,
            NSSelectorFromString(@"applicationWithBundleIdentifier:"),
            bundleIdentifier
        );
    } @catch (__unused NSException *exception) {
        return nil;
    }
}
