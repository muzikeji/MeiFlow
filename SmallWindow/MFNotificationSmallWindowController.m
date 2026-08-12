#import "MFNotificationSmallWindowController.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <math.h>

#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowService.h"
#import "../MFVersion.h"

static const void *MFNotificationPanAssociationKey =
    &MFNotificationPanAssociationKey;
static const void *MFNotificationSectionAssociationKey =
    &MFNotificationSectionAssociationKey;
static const void *MFNotificationPriorityCountAssociationKey =
    &MFNotificationPriorityCountAssociationKey;
static CFStringRef const MFNotificationPreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFNotificationGestureReportKey =
    CFSTR("NotificationSmallWindowGestureReport");
static CFStringRef const MFNotificationGestureReportHistoryKey =
    CFSTR("NotificationSmallWindowGestureReportHistory");
// The product contract is retained, but schema 68 deliberately installs no
// notification gesture recognizer until the native quick-reply competition is
// independently proven. A preference must not silently re-enable old hooks.
static BOOL const MFNotificationDownSwipeRuntimeEnabled = NO;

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
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return sendObject(object, selector);
}

static NSString *MFNotificationSectionIdentifierFromObject(id rootObject) {
    if (rootObject == nil) {
        return nil;
    }
    NSArray<NSString *> *identifierSelectors = @[
        @"sectionIdentifier",
        @"sectionID"
    ];
    NSArray<NSString *> *childSelectors = @[
        @"notificationRequest",
        @"request",
        @"bulletin",
        @"bulletinRequest",
        @"notificationContent",
        @"content",
        @"representedObject"
    ];
    NSMutableArray<id> *queue = [NSMutableArray arrayWithObject:rootObject];
    NSHashTable *visited = [NSHashTable hashTableWithOptions:
        NSHashTableObjectPointerPersonality];
    NSUInteger index = 0;
    while (index < queue.count && index < 28) {
        id object = queue[index++];
        if (object == nil || [visited containsObject:object]) {
            continue;
        }
        [visited addObject:object];
        for (NSString *selectorName in identifierSelectors) {
            id identifier = MFNotificationObjectByCallingSelector(object,
                                                                  selectorName);
            if ([identifier isKindOfClass:NSString.class] &&
                [identifier isEqualToString:@"com.tencent.xin"]) {
                return identifier;
            }
        }
        for (NSString *selectorName in childSelectors) {
            id child = MFNotificationObjectByCallingSelector(object, selectorName);
            if (child != nil && child != object &&
                ![child isKindOfClass:NSString.class] &&
                ![child isKindOfClass:NSNumber.class]) {
                [queue addObject:child];
            }
        }
    }
    return nil;
}

@interface MFNotificationSmallWindowController () <UIGestureRecognizerDelegate>

@property (nonatomic, strong, nullable) NSDate *lastTriggerDate;
@property (nonatomic, assign) BOOL didLogAttachment;
@property (nonatomic, copy) NSDictionary<NSString *, id> *attachmentDetails;

@end


@implementation MFNotificationSmallWindowController

- (void)persistDiagnosticStage:(NSString *)stage
             sectionIdentifier:(NSString *)sectionIdentifier
                      velocity:(CGPoint)velocity
                   translation:(CGPoint)translation
                     viewClass:(Class)viewClass {
    NSMutableDictionary<NSString *, id> *report = [@{
        @"schemaVersion": MFMeiFlowReportSchema,
        @"packageVersion": MFMeiFlowVersion,
        @"stage": stage ?: @"",
        @"sectionIdentifier": sectionIdentifier ?: @"",
        @"velocity": NSStringFromCGPoint(velocity),
        @"translation": NSStringFromCGPoint(translation),
        @"viewClass": viewClass == Nil ? @"" : NSStringFromClass(viewClass),
        @"capturedAt": [NSDate date],
        @"containsNotificationContent": @NO
    } mutableCopy];
    if (self.attachmentDetails.count > 0) {
        report[@"attachment"] = self.attachmentDetails;
    }
    CFPreferencesSetAppValue(
        MFNotificationGestureReportKey,
        (__bridge CFPropertyListRef)report,
        MFNotificationPreferencesDomain
    );
    CFPreferencesAppSynchronize(MFNotificationPreferencesDomain);
    CFPropertyListRef historyValue = CFPreferencesCopyAppValue(
        MFNotificationGestureReportHistoryKey,
        MFNotificationPreferencesDomain
    );
    id bridgedHistory = historyValue == NULL ? nil :
        CFBridgingRelease(historyValue);
    NSMutableArray<NSDictionary<NSString *, id> *> *history =
        [NSMutableArray array];
    if ([bridgedHistory isKindOfClass:NSArray.class]) {
        for (id entry in (NSArray *)bridgedHistory) {
            if ([entry isKindOfClass:NSDictionary.class]) {
                [history addObject:entry];
            }
        }
    }
    [history addObject:[report copy]];
    while (history.count > 24) {
        [history removeObjectAtIndex:0];
    }
    CFPreferencesSetAppValue(
        MFNotificationGestureReportHistoryKey,
        (__bridge CFPropertyListRef)[history copy],
        MFNotificationPreferencesDomain
    );
    CFPreferencesAppSynchronize(MFNotificationPreferencesDomain);
}

+ (instancetype)sharedController {
    static MFNotificationSmallWindowController *controller;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        controller = [self new];
    });
    return controller;
}

- (NSArray<UIView *> *)gestureCandidateViewsForNotificationView:(UIView *)view
                                                        lookView:(UIView *)lookView {
    NSMutableOrderedSet<UIView *> *views = [NSMutableOrderedSet orderedSet];
    UIView *cursor = lookView ?: view;
    for (NSUInteger depth = 0; cursor != nil && depth < 7; depth += 1) {
        [views addObject:cursor];
        cursor = cursor.superview;
    }
    cursor = view;
    for (NSUInteger depth = 0; cursor != nil && depth < 5; depth += 1) {
        [views addObject:cursor];
        cursor = cursor.superview;
    }
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:view];
    for (NSUInteger index = 0; index < queue.count && index < 32; index += 1) {
        UIView *candidate = queue[index];
        [views addObject:candidate];
        if (index < 12) {
            for (UIView *subview in candidate.subviews) {
                [queue addObject:subview];
            }
        }
    }
    return views.array;
}

- (NSUInteger)prioritizePan:(UIPanGestureRecognizer *)pan
       notificationView:(UIView *)view
                lookView:(UIView *)lookView
          candidateClasses:(NSArray<NSString *> * __autoreleasing *)classesOut {
    NSMutableArray<NSString *> *classes = [NSMutableArray array];
    NSUInteger prioritizedCount = 0;
    for (UIView *candidateView in
            [self gestureCandidateViewsForNotificationView:view
                                                   lookView:lookView]) {
        NSUInteger panCount = 0;
        for (UIGestureRecognizer *recognizer in candidateView.gestureRecognizers) {
            if (recognizer == pan ||
                ![recognizer isKindOfClass:UIPanGestureRecognizer.class]) {
                continue;
            }
            [(UIPanGestureRecognizer *)recognizer
                requireGestureRecognizerToFail:pan];
            prioritizedCount += 1;
            panCount += 1;
        }
        if (panCount > 0 && classes.count < 16) {
            [classes addObject:[NSString stringWithFormat:@"%@:%lu",
                NSStringFromClass(candidateView.class),
                (unsigned long)panCount]];
        }
    }
    if (classesOut != NULL) {
        *classesOut = [classes copy];
    }
    return prioritizedCount;
}

- (void)attachToNotificationView:(UIView *)view
                        lookView:(UIView *)lookView
               sectionIdentifier:(NSString *)sectionIdentifier {
    if (view == nil) {
        return;
    }
    if (!MFNotificationDownSwipeRuntimeEnabled) {
        UIPanGestureRecognizer *obsoletePan = objc_getAssociatedObject(
            view, MFNotificationPanAssociationKey);
        if (obsoletePan != nil) {
            [view removeGestureRecognizer:obsoletePan];
            objc_setAssociatedObject(view,
                                     MFNotificationPanAssociationKey,
                                     nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    objc_setAssociatedObject(view,
                             MFNotificationSectionAssociationKey,
                             sectionIdentifier.length > 0
                                 ? [sectionIdentifier copy]
                                 : nil,
                             OBJC_ASSOCIATION_COPY_NONATOMIC);
    UIPanGestureRecognizer *pan = objc_getAssociatedObject(
        view, MFNotificationPanAssociationKey
    );
    BOOL newlyAttached = pan == nil;
    if (newlyAttached) {
        pan = [[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(handleNotificationPan:)];
        pan.delegate = self;
        pan.maximumNumberOfTouches = 1;
        pan.cancelsTouchesInView = YES;
        pan.delaysTouchesBegan = NO;
        pan.delaysTouchesEnded = NO;
        [view addGestureRecognizer:pan];
        objc_setAssociatedObject(view,
                                 MFNotificationPanAssociationKey,
                                 pan,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSArray<NSString *> *panClasses = nil;
    NSUInteger prioritizedCount = [self prioritizePan:pan
                                     notificationView:view
                                              lookView:lookView
                                      candidateClasses:&panClasses];
    NSNumber *previousCount = objc_getAssociatedObject(
        view, MFNotificationPriorityCountAssociationKey
    );
    objc_setAssociatedObject(view,
                             MFNotificationPriorityCountAssociationKey,
                             @(prioritizedCount),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    self.attachmentDetails = @{
        @"hostViewClass": NSStringFromClass(view.class),
        @"lookViewClass": lookView == nil ? @"" :
            NSStringFromClass(lookView.class),
        @"prioritizedSystemPanCount": @(prioritizedCount),
        @"systemPanViewClasses": panClasses ?: @[],
        @"priorityDirection": @"system-pan-requires-meiflow-pan-to-fail"
    };
    if (!self.didLogAttachment) {
        self.didLogAttachment = YES;
        NSLog(@"[MeiFlow] notification-small-window stage=attached class=%@ priority=before-system-pan section=%@",
              NSStringFromClass(view.class),
              sectionIdentifier ?: @"");
    }
    if (newlyAttached || previousCount == nil ||
        previousCount.unsignedIntegerValue != prioritizedCount) {
        [self persistDiagnosticStage:@"attached-prioritized"
                  sectionIdentifier:sectionIdentifier
                           velocity:CGPointZero
                        translation:CGPointZero
                          viewClass:view.class];
    }
}

- (NSString *)sectionIdentifierForGesture:(UIGestureRecognizer *)gesture {
    UIView *view = gesture.view;
    NSString *associatedIdentifier = objc_getAssociatedObject(
        view,
        MFNotificationSectionAssociationKey
    );
    if (associatedIdentifier.length > 0) {
        return associatedIdentifier;
    }
    NSString *identifier = MFNotificationSectionIdentifierFromObject(view);
    UIResponder *responder = view.nextResponder;
    NSUInteger depth = 0;
    while (identifier.length == 0 && responder != nil && depth < 8) {
        identifier = MFNotificationSectionIdentifierFromObject(responder);
        responder = responder.nextResponder;
        depth += 1;
    }
    return identifier;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    NSString *sectionIdentifier = [self sectionIdentifierForGesture:gestureRecognizer];
    if (!MFNotificationDownSwipeRuntimeEnabled ||
        !MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES) ||
        !MFSmallWindowPreferenceBool(@"NotificationDownSwipeEnabled", NO) ||
        ![sectionIdentifier isEqualToString:@"com.tencent.xin"]) {
        return NO;
    }
    UIPanGestureRecognizer *pan = (UIPanGestureRecognizer *)gestureRecognizer;
    CGPoint velocity = [pan velocityInView:gestureRecognizer.view];
    BOOL shouldBegin = velocity.y > 70.0 &&
        velocity.y > fabs(velocity.x) * 1.05;
    [self persistDiagnosticStage:(shouldBegin ? @"should-begin" :
                                  @"should-begin-rejected-direction")
              sectionIdentifier:sectionIdentifier
                       velocity:velocity
                    translation:CGPointZero
                      viewClass:gestureRecognizer.view.class];
    return shouldBegin;
}

- (BOOL)gestureRecognizer:(__unused UIGestureRecognizer *)gestureRecognizer
        shouldRecognizeSimultaneouslyWithGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    return NO;
}

- (void)handleNotificationPan:(UIPanGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded) {
        return;
    }
    CGPoint translation = [gesture translationInView:gesture.view];
    CGPoint velocity = [gesture velocityInView:gesture.view];
    if (translation.y < 72.0 ||
        translation.y < fabs(translation.x) * 1.20 ||
        velocity.y < 80.0 ||
        ![[self sectionIdentifierForGesture:gesture]
            isEqualToString:@"com.tencent.xin"]) {
        [self persistDiagnosticStage:@"ended-rejected-threshold"
                  sectionIdentifier:[self sectionIdentifierForGesture:gesture]
                           velocity:velocity
                        translation:translation
                          viewClass:gesture.view.class];
        return;
    }
    if (self.lastTriggerDate != nil &&
        -[self.lastTriggerDate timeIntervalSinceNow] < 1.0) {
        return;
    }
    self.lastTriggerDate = [NSDate date];
    [self persistDiagnosticStage:@"triggered"
              sectionIdentifier:@"com.tencent.xin"
                       velocity:velocity
                    translation:translation
                      viewClass:gesture.view.class];
    NSLog(@"[MeiFlow] notification-small-window action=down-swipe section=com.tencent.xin translation=%@ velocity=%@",
          NSStringFromCGPoint(translation),
          NSStringFromCGPoint(velocity));
    [[MFSmallWindowService sharedService]
        openBundleIdentifier:@"com.tencent.xin"
                  fromSource:MFSmallWindowRequestSourceNotificationAction];
}

@end
