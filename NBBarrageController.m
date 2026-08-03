#import "NBBarrageController.h"

#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#include <math.h>

#import "NBBarrageGeometry.h"
#import "NBNotificationEvent.h"

static const NSUInteger NBMaximumQueuedEvents = 40;
static const NSUInteger NBMaximumRecentEventIdentifiers = 128;
static const NSUInteger NBDefaultLaneCount = 3;
enum { NBMaximumLaneCount = 3 };
static const NSUInteger NBDefaultMaximumCharacters = 80;
static const CGFloat NBDefaultMaximumWidthRatio = 0.68;
static const CGFloat NBBarragePointsPerSecond = 120.0;
static const CGFloat NBBarrageFollowingSpacing = 28.0;
static const CGFloat NBBarrageLaneSpacing = 8.0;
static NSString *const NBPreferenceSuiteName = @"com.xcode.notificationbridge";

@interface NBActiveBarrageItem : NSObject

@property (nonatomic, strong) UILabel *label;
@property (nonatomic, assign) NSUInteger laneIndex;
@property (nonatomic, assign) CGFloat startX;
@property (nonatomic, assign) CGFloat endX;
@property (nonatomic, assign) CGFloat labelWidth;
@property (nonatomic, assign) CFTimeInterval startTime;

@end

@implementation NBActiveBarrageItem
@end

@interface NBBarrageController ()

@property (nonatomic, strong) NSMutableArray<NBNotificationEvent *> *queuedEvents;
@property (nonatomic, strong) NSMutableOrderedSet<NSString *> *recentEventIdentifiers;
@property (nonatomic, strong) NSMutableArray<NBActiveBarrageItem *> *activeBarrageItems;
@property (nonatomic, weak, nullable) UIWindow *foregroundHostWindow;
@property (nonatomic, strong, nullable) UIView *foregroundOverlayView;

@end


@implementation NBBarrageController

+ (instancetype)sharedController {
    static NBBarrageController *controller;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        controller = [[self alloc] initPrivate];
    });
    return controller;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _queuedEvents = [NSMutableArray array];
        _recentEventIdentifiers = [NSMutableOrderedSet orderedSet];
        _activeBarrageItems = [NSMutableArray array];
    }
    return self;
}

- (instancetype)init {
    return [NBBarrageController sharedController];
}

- (NSUserDefaults *)preferences {
    static NSUserDefaults *preferences;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        preferences = [[NSUserDefaults alloc] initWithSuiteName:NBPreferenceSuiteName];
    });
    return preferences;
}

- (NSUInteger)configuredLaneCount {
    NSInteger configured = [[self preferences] integerForKey:@"BarrageLaneCount"];
    if (configured <= 0) {
        return NBDefaultLaneCount;
    }
    return MIN((NSUInteger)configured, NBMaximumLaneCount);
}

- (NSUInteger)configuredMaximumCharacters {
    NSInteger configured = [[self preferences] integerForKey:@"BarrageMaximumCharacters"];
    if (configured <= 0) {
        return NBDefaultMaximumCharacters;
    }
    return MIN(MAX((NSUInteger)configured, 20), 160);
}

- (CGFloat)configuredMaximumWidthRatio {
    double configured = [[self preferences] doubleForKey:@"BarrageMaximumWidthRatio"];
    if (configured <= 0.0) {
        return NBDefaultMaximumWidthRatio;
    }
    return MIN(MAX((CGFloat)configured, 0.35), 0.80);
}

- (UIFont *)currentDeviceBarrageFont {
    UIFont *preferredFont = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    UIFontDescriptor *weightedDescriptor = [preferredFont.fontDescriptor
        fontDescriptorByAddingAttributes:@{
            UIFontDescriptorTraitsAttribute: @{
                UIFontWeightTrait: @(UIFontWeightSemibold)
            }
        }];
    return [UIFont fontWithDescriptor:weightedDescriptor size:0.0] ?: preferredFont;
}

- (NSString *)truncatedText:(NSString *)text maximumCharacters:(NSUInteger)maximumCharacters {
    if (text.length <= maximumCharacters) {
        return text;
    }
    NSRange range = [text rangeOfComposedCharacterSequencesForRange:
        NSMakeRange(0, maximumCharacters)];
    return [[text substringWithRange:range] stringByAppendingString:@"…"];
}

- (NSString *)displayTextForEvent:(NBNotificationEvent *)event {
    NSString *sender = event.title.length > 0 ? event.title : event.appDisplayName;
    NSString *format = [[self preferences] stringForKey:@"BarrageDisplayFormat"];
    NSString *text = nil;

    if ([format isEqualToString:@"message-only"]) {
        text = event.message.length > 0 ? event.message : sender;
    } else if ([format isEqualToString:@"sender-message"]) {
        text = event.message.length > 0
            ? [NSString stringWithFormat:@"%@：%@", sender, event.message]
            : sender;
    } else {
        text = event.message.length > 0
            ? [NSString stringWithFormat:@"%@ · %@：%@",
                                         event.appDisplayName,
                                         sender,
                                         event.message]
            : [NSString stringWithFormat:@"%@ · %@", event.appDisplayName, sender];
    }
    return [self truncatedText:text maximumCharacters:[self configuredMaximumCharacters]];
}

- (void)enqueueNotificationEvent:(NBNotificationEvent *)event {
    if (event == nil) {
        return;
    }
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self enqueueNotificationEvent:event];
        });
        return;
    }
    if ([self.recentEventIdentifiers containsObject:event.eventIdentifier]) {
        return;
    }

    [self.recentEventIdentifiers addObject:event.eventIdentifier];
    if (self.recentEventIdentifiers.count > NBMaximumRecentEventIdentifiers) {
        [self.recentEventIdentifiers removeObjectAtIndex:0];
    }
    if (self.queuedEvents.count >= NBMaximumQueuedEvents) {
        [self.queuedEvents removeObjectAtIndex:0];
    }
    [self.queuedEvents addObject:event];
    NSLog(@"[NotificationBridge] barrage event=enqueue id=%@ section=%@ queue=%lu",
          event.eventIdentifier,
          event.sectionIdentifier,
          (unsigned long)self.queuedEvents.count);
    [self displayNextEventIfPossible];
}

- (UIWindow *)foregroundHostWindowCandidate {
    UIWindow *fallbackWindow = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
            if (candidate.hidden || candidate.alpha <= 0.0 ||
                candidate.rootViewController == nil) {
                continue;
            }
            if (candidate.keyWindow) {
                return candidate;
            }
            if (fallbackWindow == nil &&
                fabs(candidate.windowLevel - UIWindowLevelNormal) < 0.5) {
                fallbackWindow = candidate;
            }
        }
    }
    return fallbackWindow;
}

- (UIView *)prepareForegroundOverlayView {
    NSAssert([NSThread isMainThread], @"Barrage UI must be updated on the main thread");

    UIWindow *hostWindow = [self foregroundHostWindowCandidate];
    if (hostWindow == nil) {
        NSLog(@"[NotificationBridge] barrage event=skip reason=no-host-window process=%@",
              NSProcessInfo.processInfo.processName);
        return nil;
    }
    if (CGRectGetWidth(hostWindow.bounds) <= CGRectGetHeight(hostWindow.bounds)) {
        NSLog(@"[NotificationBridge] barrage event=skip reason=host-not-landscape process=%@ hostBounds=%@",
              NSProcessInfo.processInfo.processName,
              NSStringFromCGRect(hostWindow.bounds));
        return nil;
    }

    if (self.foregroundHostWindow == hostWindow &&
        self.foregroundOverlayView.superview == hostWindow) {
        self.foregroundOverlayView.frame = hostWindow.bounds;
        [hostWindow bringSubviewToFront:self.foregroundOverlayView];
        return self.foregroundOverlayView;
    }

    [self.foregroundOverlayView removeFromSuperview];
    UIView *overlayView = [[UIView alloc] initWithFrame:hostWindow.bounds];
    overlayView.backgroundColor = UIColor.clearColor;
    overlayView.opaque = NO;
    overlayView.clipsToBounds = YES;
    overlayView.userInteractionEnabled = NO;
    overlayView.autoresizingMask = UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleHeight;
    [hostWindow addSubview:overlayView];

    self.foregroundHostWindow = hostWindow;
    self.foregroundOverlayView = overlayView;
    NSLog(@"[NotificationBridge] barrage event=host-ready process=%@ hostClass=%@ hostBounds=%@",
          NSProcessInfo.processInfo.processName,
          NSStringFromClass(hostWindow.class),
          NSStringFromCGRect(hostWindow.bounds));
    return overlayView;
}

- (NBActiveBarrageItem *)lastActiveItemInLane:(NSUInteger)laneIndex
                                      rootView:(UIView *)rootView {
    for (NBActiveBarrageItem *item in self.activeBarrageItems.reverseObjectEnumerator) {
        if (item.laneIndex == laneIndex && item.label.superview == rootView) {
            return item;
        }
    }
    return nil;
}

- (NSUInteger)availableLaneCountForRootView:(UIView *)rootView
                                 labelHeight:(CGFloat)labelHeight
                                   firstLaneY:(CGFloat *)firstLaneYOut {
    CGFloat top = MAX(rootView.safeAreaInsets.top + labelHeight * 0.5 + 8.0,
                      CGRectGetHeight(rootView.bounds) * 0.12);
    CGFloat bottom = CGRectGetHeight(rootView.bounds) -
        rootView.safeAreaInsets.bottom - labelHeight * 0.5 - 8.0;
    CGFloat pitch = labelHeight + NBBarrageLaneSpacing;
    NSUInteger capacity = bottom >= top
        ? (NSUInteger)floor((bottom - top) / pitch) + 1
        : 1;
    if (firstLaneYOut != NULL) {
        *firstLaneYOut = top;
    }
    return MIN([self configuredLaneCount], MAX((NSUInteger)1, capacity));
}

- (void)displayNextEventIfPossible {
    NSAssert([NSThread isMainThread], @"Barrage UI must be updated on the main thread");
    if (self.queuedEvents.count == 0) {
        return;
    }

    NBNotificationEvent *event = self.queuedEvents.firstObject;
    [self.queuedEvents removeObjectAtIndex:0];
    UIView *rootView = [self prepareForegroundOverlayView];
    UIWindow *hostWindow = self.foregroundHostWindow;
    if (rootView == nil || hostWindow == nil) {
        NSLog(@"[NotificationBridge] barrage event=drop id=%@ reason=no-landscape-host",
              event.eventIdentifier);
        [self displayNextEventIfPossible];
        return;
    }

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = [self displayTextForEvent:event];
    label.textColor = UIColor.whiteColor;
    label.font = [self currentDeviceBarrageFont];
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 1;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.layer.shadowColor = UIColor.blackColor.CGColor;
    label.layer.shadowOpacity = 0.85;
    label.layer.shadowRadius = 2.0;
    label.layer.shadowOffset = CGSizeMake(0.0, 1.0);

    CGFloat maximumTextWidth = CGRectGetWidth(rootView.bounds) *
        [self configuredMaximumWidthRatio];
    CGFloat labelHeight = MAX(30.0, ceil(label.font.lineHeight + 8.0));
    CGSize textSize = [label sizeThatFits:CGSizeMake(CGFLOAT_MAX, labelHeight)];
    CGFloat labelWidth = MIN(MAX(ceil(textSize.width), 120.0), maximumTextWidth);
    CGFloat baseStartX = CGRectGetMaxX(rootView.bounds) + 24.0 + labelWidth * 0.5;
    CGFloat endX = CGRectGetMinX(rootView.bounds) - 24.0 - labelWidth * 0.5;

    CGFloat firstLaneY = 0.0;
    NSUInteger laneCount = [self availableLaneCountForRootView:rootView
                                                   labelHeight:labelHeight
                                                     firstLaneY:&firstLaneY];
    double candidateStartXs[NBMaximumLaneCount] = {0.0};
    CFTimeInterval now = CACurrentMediaTime();

    for (NSUInteger laneIndex = 0; laneIndex < laneCount; laneIndex++) {
        NBActiveBarrageItem *previousItem = [self lastActiveItemInLane:laneIndex
                                                              rootView:rootView];
        CGFloat candidateStartX = baseStartX;
        if (previousItem != nil) {
            candidateStartX = (CGFloat)NBBarrageFollowingStartX(
                baseStartX,
                previousItem.startX,
                previousItem.endX,
                previousItem.labelWidth,
                labelWidth,
                MAX(0.0, now - previousItem.startTime),
                NBBarragePointsPerSecond,
                NBBarrageFollowingSpacing
            );
        }
        candidateStartXs[laneIndex] = candidateStartX;
    }

    NSUInteger selectedLane = NBBarrageLaneWithEarliestStart(candidateStartXs,
                                                              laneCount);
    CGFloat selectedStartX = (CGFloat)candidateStartXs[selectedLane];

    CGFloat laneY = firstLaneY + selectedLane * (labelHeight + NBBarrageLaneSpacing);
    label.bounds = CGRectMake(0.0, 0.0, labelWidth, labelHeight);
    label.center = CGPointMake(selectedStartX, laneY);
    [rootView addSubview:label];

    NBActiveBarrageItem *activeItem = [[NBActiveBarrageItem alloc] init];
    activeItem.label = label;
    activeItem.laneIndex = selectedLane;
    activeItem.startX = selectedStartX;
    activeItem.endX = endX;
    activeItem.labelWidth = labelWidth;
    activeItem.startTime = CACurrentMediaTime();
    [self.activeBarrageItems addObject:activeItem];

    NSTimeInterval duration = MAX(0.1,
        fabs(selectedStartX - endX) / NBBarragePointsPerSecond);
    NSLog(@"[NotificationBridge] barrage event=animation-start id=%@ lane=%lu lanes=%lu active=%lu hostBounds=%@ startX=%.1f endX=%.1f width=%.1f duration=%.2f font=%@",
          event.eventIdentifier,
          (unsigned long)selectedLane,
          (unsigned long)laneCount,
          (unsigned long)self.activeBarrageItems.count,
          NSStringFromCGRect(rootView.bounds),
          selectedStartX,
          endX,
          labelWidth,
          duration,
          label.font.fontName);

    [UIView animateWithDuration:duration
                          delay:0.0
                        options:UIViewAnimationOptionCurveLinear |
                                UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionAllowUserInteraction
                     animations:^{
                         label.center = CGPointMake(endX, laneY);
                     }
                     completion:^(__unused BOOL finished) {
                         [label removeFromSuperview];
                         [self.activeBarrageItems removeObject:activeItem];
                         if (self.activeBarrageItems.count == 0 &&
                             self.queuedEvents.count == 0) {
                             [self.foregroundOverlayView removeFromSuperview];
                             self.foregroundOverlayView = nil;
                             self.foregroundHostWindow = nil;
                         }
                         [self displayNextEventIfPossible];
                     }];
    [self displayNextEventIfPossible];
}

@end
