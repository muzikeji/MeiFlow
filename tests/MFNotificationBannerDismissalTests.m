#import "../SmallWindow/Interaction/MFNotificationBannerDismissal.h"

#import <Foundation/Foundation.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFNotificationBannerDismissal test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

static void MFDrainMain(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

@interface BNPresentableIdentification : NSObject
@property (nonatomic, copy) NSString *requester;
@property (nonatomic, copy) NSString *request;
+ (instancetype)identificationWithRequesterIdentifier:(NSString *)requester
                                    requestIdentifier:(NSString *)request;
@end

@implementation BNPresentableIdentification
+ (instancetype)identificationWithRequesterIdentifier:(NSString *)requester
                                    requestIdentifier:(NSString *)request {
    BNPresentableIdentification *identification = [self new];
    identification.requester = requester;
    identification.request = request;
    return identification;
}
@end

@interface MFFakeBannerManager : NSObject
@property (nonatomic, assign) NSUInteger revokeCalls;
@property (nonatomic, assign) BOOL revokesSomething;
@property (nonatomic, strong) BNPresentableIdentification *lastIdentification;
@property (nonatomic, assign) BOOL lastAnimated;
@end

@implementation MFFakeBannerManager
- (NSArray *)revokePresentablesWithIdentification:(id)identification
                                            reason:(NSString *)reason
                                           options:(unsigned long long)options
                                          animated:(BOOL)animated
                                          userInfo:(NSDictionary *)userInfo
                                             error:(NSError **)error {
    (void)reason; (void)options; (void)userInfo; (void)error;
    self.revokeCalls += 1;
    self.lastIdentification = identification;
    self.lastAnimated = animated;
    return self.revokesSomething ? @[@"presentable"] : @[];
}
@end

// Same selector, different option type: must not be called.
@interface MFFakeMismatchedManager : NSObject
@property (nonatomic, assign) NSUInteger revokeCalls;
@end

@implementation MFFakeMismatchedManager
- (NSArray *)revokePresentablesWithIdentification:(id)identification
                                            reason:(NSString *)reason
                                           options:(double)options
                                          animated:(BOOL)animated
                                          userInfo:(NSDictionary *)userInfo
                                             error:(NSError **)error {
    (void)identification; (void)reason; (void)options; (void)animated; (void)userInfo; (void)error;
    self.revokeCalls += 1;
    return @[@"presentable"];
}
@end

@interface MFFakePresenter : NSObject
@property (nonatomic, copy) NSString *requesterIdentifier;
@property (nonatomic, copy) NSString *requestIdentifier;
@property (nonatomic, strong) id notificationRequest;
@end

@implementation MFFakePresenter
@end

@interface MFFakeDestination : NSObject {
@public
    id _bannerManager;
    id _unrelatedObject;
}
@property (nonatomic, assign) NSUInteger withdrawCalls;
@property (nonatomic, strong) id lastWithdrawn;
@end

@implementation MFFakeDestination
- (void)withdrawNotificationRequest:(id)request {
    self.withdrawCalls += 1;
    self.lastWithdrawn = request;
}
- (void)notificationRequestPresenter:(id)presenter
             shouldTransitionToStage:(id)stage
                          forTrigger:(long)trigger
                     completionBlock:(void (^)(BOOL))completion {
    (void)presenter; (void)stage; (void)trigger; (void)completion;
}
@end

// The iOS 17.1.1 banner destination: dismisses its presented banner, even a
// sticky one, and reports whether the banner is still being dragged.
@interface MFFakeSpringBoardDestination : NSObject
@property (nonatomic, strong) id presented;
@property (nonatomic, strong) id presentedRequest;
@property (nonatomic, assign) NSUInteger dragReadsRemaining;
@property (nonatomic, assign) NSUInteger dismissCalls;
@property (nonatomic, assign) BOOL lastAnimated;
@property (nonatomic, assign) BOOL lastForce;
@property (nonatomic, assign) NSUInteger withdrawCalls;
@end

@implementation MFFakeSpringBoardDestination
- (id)presentedBanner { return self.presented; }
- (id)_requestFromPresentable:(id)presentable {
    return presentable == self.presented ? self.presentedRequest : nil;
}
- (BOOL)_isPresentedBannerBeingDragged {
    if (self.dragReadsRemaining == 0) return NO;
    self.dragReadsRemaining -= 1;
    return YES;
}
- (BOOL)_isPresentingStickyBanner { return YES; }
- (void)_dismissPresentedBannerAnimated:(BOOL)animated reason:(NSString *)reason forceIfSticky:(BOOL)force {
    (void)reason;
    self.dismissCalls += 1;
    self.lastAnimated = animated;
    self.lastForce = force;
}
- (void)withdrawNotificationRequest:(id)request {
    (void)request;
    self.withdrawCalls += 1;
}
@end

// 1.0.2 (iOS 16, 20A380): the destination presents the notification view
// controller itself, has no presentable-to-request lookup, and the view
// controller carries the request.
@interface MFFakeNotificationViewController : NSObject
@property (nonatomic, strong) id notificationRequest;
@end
@implementation MFFakeNotificationViewController
@end
@interface MFFakeIOS16Destination : NSObject
@property (nonatomic, strong) id presented;
@property (nonatomic, assign) NSUInteger dismissCalls;
@property (nonatomic, assign) BOOL lastForce;
@property (nonatomic, assign) NSUInteger withdrawCalls;
@end
@implementation MFFakeIOS16Destination
- (id)presentedBanner { return self.presented; }
- (BOOL)_isPresentedBannerBeingDragged { return NO; }
- (BOOL)_isPresentingStickyBanner { return NO; }
- (void)_dismissPresentedBannerAnimated:(BOOL)animated reason:(NSString *)reason forceIfSticky:(BOOL)force {
    (void)animated; (void)reason;
    self.dismissCalls += 1;
    self.lastForce = force;
}
- (void)withdrawNotificationRequest:(id)request { (void)request; self.withdrawCalls += 1; }
@end

static MFFakePresenter *MFPresenter(void) {
    MFFakePresenter *presenter = [MFFakePresenter new];
    presenter.requesterIdentifier = @"com.apple.springboard.notifications";
    presenter.requestIdentifier = @"request-1";
    presenter.notificationRequest = @"notification-request";
    return presenter;
}

int main(void) {
    @autoreleasepool {
        // The exact BannerKit revoke runs, animated, for this banner's identity.
        MFFakeDestination *destination = [MFFakeDestination new];
        MFFakeBannerManager *manager = [MFFakeBannerManager new];
        manager.revokesSomething = YES;
        destination->_bannerManager = manager;
        destination->_unrelatedObject = @"not-a-manager";
        MFNotificationBannerDismissConsumed(MFPresenter(), destination);
        MFAssert(manager.revokeCalls == 0, @"the banner must leave on the next turn, not inside the hook");
        MFDrainMain();
        MFAssert(manager.revokeCalls == 1 && manager.lastAnimated &&
                     [manager.lastIdentification.request isEqualToString:@"request-1"] &&
                     [manager.lastIdentification.requester isEqualToString:@"com.apple.springboard.notifications"],
                 @"the matching revoke must run once, animated, for this banner");
        MFAssert(destination.withdrawCalls == 0, @"a successful revoke needs no withdraw");

        // Nothing revoked: fall back to the destination's withdraw.
        manager.revokesSomething = NO;
        MFNotificationBannerDismissConsumed(MFPresenter(), destination);
        MFDrainMain();
        MFAssert(manager.revokeCalls == 2 && destination.withdrawCalls == 1 &&
                     [destination.lastWithdrawn isEqual:@"notification-request"],
                 @"an empty revoke must fall back to withdraw");

        // A selector with a different signature is never called.
        MFFakeDestination *mismatched = [MFFakeDestination new];
        MFFakeMismatchedManager *wrong = [MFFakeMismatchedManager new];
        mismatched->_bannerManager = wrong;
        MFNotificationBannerDismissConsumed(MFPresenter(), mismatched);
        MFDrainMain();
        MFAssert(wrong.revokeCalls == 0 && mismatched.withdrawCalls == 1,
                 @"a mismatched revoke signature must not be called");

        // A presenter without BannerKit identity still withdraws.
        MFFakeDestination *plain = [MFFakeDestination new];
        MFFakeBannerManager *unused = [MFFakeBannerManager new];
        plain->_bannerManager = unused;
        MFFakePresenter *anonymous = MFPresenter();
        anonymous.requestIdentifier = nil;
        MFNotificationBannerDismissConsumed(anonymous, plain);
        MFDrainMain();
        MFAssert(unused.revokeCalls == 0 && plain.withdrawCalls == 1,
                 @"without a request identifier only the withdraw may run");

        // SpringBoard's own dismissal: the pulled banner leaves animated, sticky or not.
        MFFakeSpringBoardDestination *springBoard = [MFFakeSpringBoardDestination new];
        springBoard.presented = @"presentable";
        springBoard.presentedRequest = @"notification-request";
        MFNotificationBannerDismissConsumed(MFPresenter(), springBoard);
        MFDrainMain();
        MFAssert(springBoard.dismissCalls == 1 && springBoard.lastAnimated && springBoard.lastForce &&
                     springBoard.withdrawCalls == 0,
                 @"the presented pulled banner must be dismissed animated and forced past sticky");

        // Still under the finger: wait for the release, then dismiss once.
        MFFakeSpringBoardDestination *dragged = [MFFakeSpringBoardDestination new];
        dragged.presented = @"presentable";
        dragged.presentedRequest = @"notification-request";
        dragged.dragReadsRemaining = 3;
        MFNotificationBannerDismissConsumed(MFPresenter(), dragged);
        MFDrainMain();
        MFAssert(dragged.dismissCalls == 0, @"a banner still being dragged must not be dismissed yet");
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]];
        MFAssert(dragged.dismissCalls == 1 && dragged.dragReadsRemaining == 0,
                 @"the banner must be dismissed once the finger lets go");

        // Another banner is on screen now: leave it alone.
        MFFakeSpringBoardDestination *replaced = [MFFakeSpringBoardDestination new];
        replaced.presented = @"other-presentable";
        replaced.presentedRequest = @"other-notification-request";
        MFNotificationBannerDismissConsumed(MFPresenter(), replaced);
        MFDrainMain();
        MFAssert(replaced.dismissCalls == 0 && replaced.withdrawCalls == 0,
                 @"a different presented banner must not be dismissed");

        // 1.0.2 (iOS 16): the presented view controller carries the pulled request.
        MFFakeIOS16Destination *legacy = [MFFakeIOS16Destination new];
        MFFakeNotificationViewController *presentedController = [MFFakeNotificationViewController new];
        presentedController.notificationRequest = @"notification-request";
        legacy.presented = presentedController;
        MFNotificationBannerDismissConsumed(MFPresenter(), legacy);
        MFDrainMain();
        MFAssert(legacy.dismissCalls == 1 && legacy.lastForce && legacy.withdrawCalls == 0,
                 @"on iOS 16 the presented view controller's request identifies the pulled banner");
        MFFakeIOS16Destination *legacyOther = [MFFakeIOS16Destination new];
        MFFakeNotificationViewController *otherController = [MFFakeNotificationViewController new];
        otherController.notificationRequest = @"other-notification-request";
        legacyOther.presented = otherController;
        MFNotificationBannerDismissConsumed(MFPresenter(), legacyOther);
        MFDrainMain();
        MFAssert(legacyOther.dismissCalls == 0 && legacyOther.withdrawCalls == 0,
                 @"on iOS 16 a different presented view controller must not be dismissed");

        // Transition logging reads an object stage and survives an integer one.
        MFNotificationBannerLogTransition(destination, (__bridge const void *)@"BNPresentableStageLongLook", 6, YES);
        MFNotificationBannerLogTransition(@"no-such-method", (const void *)(intptr_t)3, 1, NO);
        puts("MFNotificationBannerDismissal tests passed");
    }
    return 0;
}
