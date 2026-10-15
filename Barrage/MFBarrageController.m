#import "MFBarrageController.h"

#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#include <math.h>

#import "MFBarrageGeometry.h"
#import "MFNotificationEvent.h"
#import "../Runtime/MFSceneHostSelection.h"

static const NSUInteger MFMaximumQueuedEvents = 40;
enum { MFMaximumLaneCount = 3 };
// Three lanes hold about eight items each between the far edge and the
// admitted offscreen wait; more than that is a backlog, not a display.
static const NSUInteger MFMaximumActiveEvents = MFMaximumLaneCount * 8;
// Notifications lose their value when scheduled far beyond their arrival.
static const NSTimeInterval MFMaximumAdditionalDisplayWait = 3.0;
static const NSTimeInterval MFNoHostRetentionSeconds = 3.0;
static const NSUInteger MFMaximumRecentEventIdentifiers = 128;
static const NSUInteger MFDefaultLaneCount = 1;
static const NSUInteger MFDefaultMaximumCharacters = 80;
static const CGFloat MFDefaultMaximumWidthRatio = 0.68;
static const CGFloat MFDefaultHeightPercent = 16.0;
static const CGFloat MFBarrageFollowingSpacing = 28.0;
static const CGFloat MFBarrageLaneSpacing = 8.0;

@class MFActiveBarrageItem;

// Lane positions and animation endpoints belong to one host geometry. UIKit
// layout invalidates that geometry even when no new notification arrives.
@interface MFBarrageOverlayView : UIView
@property (nonatomic, assign) CGRect renderBounds;
@property (nonatomic, copy) void (^geometryInvalidationHandler)(UIView *overlay);
// The scrolling label under a point, read from the presentation layer.
@property (nonatomic, copy) MFActiveBarrageItem *(^itemAtPoint)(CGPoint point);
@end

@implementation MFBarrageOverlayView
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(self.bounds, self.renderBounds) &&
        self.geometryInvalidationHandler != nil) {
        self.geometryInvalidationHandler(self);
    }
}
// Only a scrolling label is tappable; everywhere else the touch reaches the App.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    (void)event;
    if (!self.userInteractionEnabled || self.itemAtPoint == nil) return nil;
    return self.itemAtPoint(point) != nil ? self : nil;
}
@end

@interface MFActiveBarrageItem : NSObject

@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) MFNotificationEvent *event;
@property (nonatomic, assign) NSUInteger laneIndex;
@property (nonatomic, assign) CGFloat startX;
@property (nonatomic, assign) CGFloat endX;
@property (nonatomic, assign) CGFloat labelWidth;
@property (nonatomic, assign) CGFloat pointsPerSecond;
@property (nonatomic, assign) CFTimeInterval startTime;

@end

@implementation MFActiveBarrageItem
@end

@interface MFBarrageController ()

@property (nonatomic, strong) NSMutableArray<MFNotificationEvent *> *queuedEvents;
@property (nonatomic, strong) NSMutableOrderedSet<NSString *> *recentEventIdentifiers;
@property (nonatomic, strong) NSMutableArray<MFActiveBarrageItem *> *activeBarrageItems;
@property (nonatomic, weak, nullable) UIWindow *foregroundHostWindow;
@property (nonatomic, strong, nullable) UIView *foregroundOverlayView;
@property (nonatomic, copy) NSDictionary<NSString *, id> *configuration;
@property (nonatomic, assign) NSUInteger animationGeneration;
@property (nonatomic, assign) BOOL noHostRetryScheduled;

@end


@implementation MFBarrageController

+ (instancetype)sharedController {
    static MFBarrageController *controller;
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
        _configuration = @{};
        // A recording or mirroring that starts mid-flight must not carry the
        // content already on screen.
        [NSNotificationCenter.defaultCenter addObserverForName:UIScreenCapturedDidChangeNotification
                                                        object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *note) {
            if (UIScreen.mainScreen.isCaptured && [self hidesContentWhenCaptured]) {
                [self cancelVisualsKeepingQueuedEvents];
            }
        }];
    }
    return self;
}

- (BOOL)hidesContentWhenCaptured {
    id value = [self preferenceValueForKey:@"BarrageHideWhenCaptured"];
    return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : YES;
}

- (instancetype)init {
    return [MFBarrageController sharedController];
}

- (id)preferenceValueForKey:(NSString *)key {
    return self.configuration[key];
}

- (NSUInteger)configuredLaneCount {
    NSInteger configured = [[self preferenceValueForKey:@"BarrageLaneCount"] integerValue];
    if (configured <= 0) {
        return MFDefaultLaneCount;
    }
    return MIN((NSUInteger)configured, MFMaximumLaneCount);
}

- (NSUInteger)configuredMaximumCharacters {
    NSInteger configured = [[self preferenceValueForKey:@"BarrageMaximumCharacters"] integerValue];
    if (configured <= 0) {
        return MFDefaultMaximumCharacters;
    }
    return MIN(MAX((NSUInteger)configured, 20), 160);
}

- (CGFloat)configuredMaximumWidthRatio {
    double configured = [[self preferenceValueForKey:@"BarrageMaximumWidthRatio"] doubleValue];
    if (configured <= 0.0) {
        return MFDefaultMaximumWidthRatio;
    }
    return MIN(MAX((CGFloat)configured, 0.35), 0.80);
}

- (CGFloat)configuredPointsPerSecond {
    NSString *mode = [self preferenceValueForKey:@"BarrageSpeedMode"];
    if ([mode isEqualToString:@"very-slow"]) {
        return 70.0;
    }
    if ([mode isEqualToString:@"slow"]) {
        return 95.0;
    }
    if ([mode isEqualToString:@"fast"]) {
        return 155.0;
    }
    if ([mode isEqualToString:@"very-fast"]) {
        return 195.0;
    }
    return 120.0;
}

- (CGFloat)configuredHeightRatio {
    CGFloat percentage = [[self preferenceValueForKey:@"BarrageHeightPercent"] doubleValue];
    if (percentage <= 0.0) {
        percentage = MFDefaultHeightPercent;
    }
    return MIN(MAX(percentage, 5.0), 70.0) / 100.0;
}

- (NSString *)configuredColorMode {
    NSString *mode = [self preferenceValueForKey:@"BarrageColorMode"];
    return [mode isEqualToString:@"rainbow"] ? @"rainbow" : @"white";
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

- (NSString *)displayTextForEvent:(MFNotificationEvent *)event {
    // SpringBoard composed the line; a captured screen gets the App-name-only one.
    if (event.displayLine.length > 0) {
        BOOL captured = UIScreen.mainScreen.isCaptured && [self hidesContentWhenCaptured];
        NSString *line = captured && event.privateLine.length > 0 ? event.privateLine : event.displayLine;
        return [self truncatedText:line maximumCharacters:[self configuredMaximumCharacters]];
    }
    NSString *sender = event.title.length > 0 ? event.title : event.appDisplayName;
    NSString *format = [self preferenceValueForKey:@"BarrageDisplayFormat"];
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

- (NSAttributedString *)rainbowText:(NSString *)text font:(UIFont *)font {
    NSMutableAttributedString *attributedText = [[NSMutableAttributedString alloc]
        initWithString:text
            attributes:@{NSFontAttributeName: font}];
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                             options:NSStringEnumerationByComposedCharacterSequences
                          usingBlock:^(__unused NSString *substring,
                                       NSRange substringRange,
                                       __unused NSRange enclosingRange,
                                       __unused BOOL *stop) {
        [ranges addObject:[NSValue valueWithRange:substringRange]];
    }];
    CGFloat hueOffset = arc4random_uniform(10000) / 10000.0;
    NSUInteger colorCount = MAX((NSUInteger)1, ranges.count);
    [ranges enumerateObjectsUsingBlock:^(NSValue *rangeValue,
                                         NSUInteger index,
                                         __unused BOOL *stop) {
        CGFloat hue = fmod(hueOffset + (CGFloat)index / colorCount, 1.0);
        UIColor *color = [UIColor colorWithHue:hue
                                    saturation:0.90
                                    brightness:1.00
                                         alpha:1.0];
        [attributedText addAttribute:NSForegroundColorAttributeName
                               value:color
                               range:rangeValue.rangeValue];
    }];
    return attributedText;
}

- (void)enqueueNotificationEvent:(MFNotificationEvent *)event
                    configuration:(NSDictionary<NSString *, id> *)configuration {
    if (event == nil) {
        return;
    }
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self enqueueNotificationEvent:event configuration:configuration];
        });
        return;
    }
    self.configuration = [configuration isKindOfClass:NSDictionary.class]
        ? [configuration copy]
        : @{};
    if ([self.recentEventIdentifiers containsObject:event.eventIdentifier]) {
        return;
    }

    if (self.queuedEvents.count >= MFMaximumQueuedEvents) {
        [self.queuedEvents removeObjectAtIndex:0];
    }
    [self.queuedEvents addObject:event];
    NSLog(@"[MeiFlow] barrage event=enqueue id=%@ section=%@ queue=%lu",
          event.eventIdentifier,
          event.sectionIdentifier,
          (unsigned long)self.queuedEvents.count);
    [self displayNextEventIfPossible];
}

- (void)cancelAndClear {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self cancelAndClear];
        });
        return;
    }
    self.animationGeneration += 1;
    [self.queuedEvents removeAllObjects];
    for (MFActiveBarrageItem *item in self.activeBarrageItems.copy) {
        [item.label.layer removeAllAnimations];
        [item.label removeFromSuperview];
    }
    [self.activeBarrageItems removeAllObjects];
    [self.foregroundOverlayView.layer removeAllAnimations];
    [self.foregroundOverlayView removeFromSuperview];
    self.foregroundOverlayView = nil;
    self.foregroundHostWindow = nil;
    NSLog(@"[MeiFlow] barrage event=cancel-clear generation=%lu",
          (unsigned long)self.animationGeneration);
}

- (void)cancelVisualsKeepingQueuedEvents {
    NSAssert([NSThread isMainThread], @"Barrage UI must be updated on the main thread");
    self.animationGeneration += 1;
    for (MFActiveBarrageItem *item in self.activeBarrageItems.copy) {
        [item.label.layer removeAllAnimations];
        [item.label removeFromSuperview];
    }
    [self.activeBarrageItems removeAllObjects];
    [self.foregroundOverlayView.layer removeAllAnimations];
    [self.foregroundOverlayView removeFromSuperview];
    self.foregroundOverlayView = nil;
    self.foregroundHostWindow = nil;
    NSLog(@"[MeiFlow] barrage event=cancel-visuals-keep-queue generation=%lu queue=%lu",
          (unsigned long)self.animationGeneration,
          (unsigned long)self.queuedEvents.count);
}

- (UIWindow *)foregroundHostWindowCandidate {
    MFSceneHostSelectionResult selection = MFSceneHostSelection();
    return selection.ambiguous ? nil : selection.window;
}

- (UIView *)prepareForegroundOverlayView {
    NSAssert([NSThread isMainThread], @"Barrage UI must be updated on the main thread");

    if (self.renderEligibilityHandler == nil || !self.renderEligibilityHandler()) {
        [self cancelAndClear];
        return nil;
    }
    UIWindow *hostWindow = [self foregroundHostWindowCandidate];
    if (hostWindow == nil) {
        [self cancelVisualsKeepingQueuedEvents];
        NSLog(@"[MeiFlow] barrage event=skip reason=no-host-window process=%@",
              NSProcessInfo.processInfo.processName);
        return nil;
    }
    if (CGRectGetWidth(hostWindow.bounds) <= CGRectGetHeight(hostWindow.bounds)) {
        [self cancelAndClear];
        NSLog(@"[MeiFlow] barrage event=skip reason=host-not-landscape process=%@ hostBounds=%@",
              NSProcessInfo.processInfo.processName,
              NSStringFromCGRect(hostWindow.bounds));
        return nil;
    }

    if (self.foregroundOverlayView != nil &&
        !CGSizeEqualToSize(self.foregroundOverlayView.bounds.size, hostWindow.bounds.size)) {
        [self cancelAndClear];
    }
    if (self.foregroundHostWindow == hostWindow &&
        self.foregroundOverlayView.superview == hostWindow) {
        self.foregroundOverlayView.frame = hostWindow.bounds;
        [hostWindow bringSubviewToFront:self.foregroundOverlayView];
        return self.foregroundOverlayView;
    }

    if (self.foregroundOverlayView != nil || self.activeBarrageItems.count > 0) {
        [self cancelAndClear];
    }
    MFBarrageOverlayView *overlayView =
        [[MFBarrageOverlayView alloc] initWithFrame:hostWindow.bounds];
    overlayView.renderBounds = overlayView.bounds;
    __weak typeof(self) weakSelf = self;
    overlayView.geometryInvalidationHandler = ^(UIView *invalidatedOverlay) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf.foregroundOverlayView == invalidatedOverlay) {
            [strongSelf cancelAndClear];
        }
    };
    overlayView.backgroundColor = UIColor.clearColor;
    overlayView.opaque = NO;
    overlayView.clipsToBounds = YES;
    overlayView.userInteractionEnabled = YES;
    overlayView.itemAtPoint = ^MFActiveBarrageItem *(CGPoint point) {
        typeof(self) strongSelf = weakSelf;
        return [strongSelf activeItemAtPoint:point];
    };
    [self installTapHandlingOnOverlay:overlayView];
    overlayView.autoresizingMask = UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleHeight;
    [hostWindow addSubview:overlayView];

    self.foregroundHostWindow = hostWindow;
    self.foregroundOverlayView = overlayView;
    NSLog(@"[MeiFlow] barrage event=host-ready process=%@ hostClass=%@ hostBounds=%@",
          NSProcessInfo.processInfo.processName,
          NSStringFromClass(hostWindow.class),
          NSStringFromCGRect(hostWindow.bounds));
    return overlayView;
}

// The label animates on its presentation layer; the model frame already sits
// at the end of the run. A small margin makes a thin label easy to hit.
- (MFActiveBarrageItem *)activeItemAtPoint:(CGPoint)point {
    for (MFActiveBarrageItem *item in self.activeBarrageItems.reverseObjectEnumerator) {
        CALayer *layer = item.label.layer.presentationLayer ?: item.label.layer;
        if (CGRectContainsPoint(CGRectInset(layer.frame, -6.0, -8.0), point)) return item;
    }
    return nil;
}

- (void)installTapHandlingOnOverlay:(UIView *)overlay {
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleOverlayTap:)];
    tap.cancelsTouchesInView = NO;
    [overlay addGestureRecognizer:tap];
}

- (void)handleOverlayTap:(UITapGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateEnded) return;
    MFActiveBarrageItem *item = [self activeItemAtPoint:[recognizer locationInView:recognizer.view]];
    MFNotificationEvent *event = item.event;
    if (item == nil || event == nil) return;
    // A brief dip acknowledges the tap; SpringBoard decides what opens.
    UILabel *label = item.label;
    label.alpha = 0.45;
    [UIView animateWithDuration:0.25 delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionAllowUserInteraction
                     animations:^{ label.alpha = 1.0; }
                     completion:nil];
    NSLog(@"[MeiFlow] barrage event=tap id=%@ section=%@ handler=%d",
          event.eventIdentifier, event.sectionIdentifier, self.tapHandler != nil);
    if (self.tapHandler != nil) self.tapHandler(event);
}

- (MFActiveBarrageItem *)lastActiveItemInLane:(NSUInteger)laneIndex
                                      rootView:(UIView *)rootView {
    for (MFActiveBarrageItem *item in self.activeBarrageItems.reverseObjectEnumerator) {
        if (item.laneIndex == laneIndex && item.label.superview == rootView) {
            return item;
        }
    }
    return nil;
}

- (NSUInteger)availableLaneCountForRootView:(UIView *)rootView
                                 labelHeight:(CGFloat)labelHeight
                                   firstLaneY:(CGFloat *)firstLaneYOut {
    CGFloat top = rootView.safeAreaInsets.top + labelHeight * 0.5 + 8.0;
    CGFloat bottom = CGRectGetHeight(rootView.bounds) -
        rootView.safeAreaInsets.bottom - labelHeight * 0.5 - 8.0;
    CGFloat pitch = labelHeight + MFBarrageLaneSpacing;
    NSUInteger capacity = bottom >= top
        ? (NSUInteger)floor((bottom - top) / pitch) + 1
        : 1;
    NSUInteger laneCount = MIN([self configuredLaneCount],
                               MAX((NSUInteger)1, capacity));
    CGFloat desiredFirstLaneY = CGRectGetMinY(rootView.bounds) +
        CGRectGetHeight(rootView.bounds) * [self configuredHeightRatio];
    CGFloat maximumFirstLaneY = bottom - (laneCount - 1) * pitch;
    CGFloat firstLaneY = MIN(MAX(desiredFirstLaneY, top), maximumFirstLaneY);
    if (firstLaneYOut != NULL) {
        *firstLaneYOut = firstLaneY;
    }
    return laneCount;
}

- (void)displayNextEventIfPossible {
    NSAssert([NSThread isMainThread], @"Barrage UI must be updated on the main thread");
    if (self.queuedEvents.count == 0) {
        return;
    }

    MFNotificationEvent *event = self.queuedEvents.firstObject;
    if ([self.recentEventIdentifiers containsObject:event.eventIdentifier]) {
        [self.queuedEvents removeObjectAtIndex:0];
        [self displayNextEventIfPossible];
        return;
    }
    UIView *rootView = [self prepareForegroundOverlayView];
    UIWindow *hostWindow = self.foregroundHostWindow;
    if (self.queuedEvents.firstObject != event) {
        // Preparing can invalidate queue ownership when eligibility, host, or
        // geometry changes. Never dequeue the event captured before it.
        if (self.queuedEvents.count > 0) {
            [self displayNextEventIfPossible];
        }
        return;
    }

    NSTimeInterval age = event.date == nil ? 0.0 :
        -[event.date timeIntervalSinceNow];
    if (age > MFNoHostRetentionSeconds) {
        [self.queuedEvents removeObjectAtIndex:0];
        NSLog(@"[MeiFlow] barrage event=drop id=%@ reason=display-expired ageMilliseconds=%.0f",
              event.eventIdentifier, age * 1000.0);
        [self displayNextEventIfPossible];
        return;
    }
    if (rootView == nil || hostWindow == nil) {
        NSLog(@"[MeiFlow] barrage event=defer id=%@ reason=no-landscape-host ageMilliseconds=%.0f queue=%lu",
              event.eventIdentifier, age * 1000.0,
              (unsigned long)self.queuedEvents.count);
        if (!self.noHostRetryScheduled) {
            self.noHostRetryScheduled = YES;
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                (int64_t)(0.10 * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{
                typeof(self) strongSelf = weakSelf;
                if (strongSelf == nil) return;
                strongSelf.noHostRetryScheduled = NO;
                [strongSelf displayNextEventIfPossible];
            });
        }
        return;
    }
    [self.queuedEvents removeObjectAtIndex:0];
    [self.recentEventIdentifiers addObject:event.eventIdentifier];
    if (self.recentEventIdentifiers.count > MFMaximumRecentEventIdentifiers) {
        [self.recentEventIdentifiers removeObjectAtIndex:0];
    }

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    NSString *displayText = [self displayTextForEvent:event];
    label.textColor = UIColor.whiteColor;
    label.font = [self currentDeviceBarrageFont];
    NSString *colorMode = [self configuredColorMode];
    if ([colorMode isEqualToString:@"rainbow"]) {
        label.attributedText = [self rainbowText:displayText font:label.font];
    } else {
        label.text = displayText;
    }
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
    double candidateStartXs[MFMaximumLaneCount] = {0.0};
    CFTimeInterval now = CACurrentMediaTime();
    CGFloat pointsPerSecond = [self configuredPointsPerSecond];

    for (NSUInteger laneIndex = 0; laneIndex < laneCount; laneIndex++) {
        MFActiveBarrageItem *previousItem = [self lastActiveItemInLane:laneIndex
                                                              rootView:rootView];
        CGFloat candidateStartX = baseStartX;
        if (previousItem != nil) {
            candidateStartX = (CGFloat)MFBarrageFollowingStartX(
                baseStartX,
                previousItem.startX,
                previousItem.endX,
                previousItem.labelWidth,
                labelWidth,
                MAX(0.0, now - previousItem.startTime),
                previousItem.pointsPerSecond,
                pointsPerSecond,
                MFBarrageFollowingSpacing
            );
        }
        candidateStartXs[laneIndex] = candidateStartX;
    }

    NSUInteger selectedLane = MFBarrageLaneWithEarliestStart(candidateStartXs,
                                                              laneCount);
    CGFloat selectedStartX = (CGFloat)candidateStartXs[selectedLane];

    if (!MFBarrageScheduleCanAdmit(self.activeBarrageItems.count,
                                   MFMaximumActiveEvents,
                                   baseStartX, selectedStartX,
                                   pointsPerSecond,
                                   MFMaximumAdditionalDisplayWait)) {
        NSLog(@"[MeiFlow] barrage event=discard reason=display-backlog active=%lu",
              (unsigned long)self.activeBarrageItems.count);
        [self displayNextEventIfPossible];
        return;
    }

    CGFloat laneY = firstLaneY + selectedLane * (labelHeight + MFBarrageLaneSpacing);
    label.bounds = CGRectMake(0.0, 0.0, labelWidth, labelHeight);
    label.center = CGPointMake(selectedStartX, laneY);
    [rootView addSubview:label];

    MFActiveBarrageItem *activeItem = [[MFActiveBarrageItem alloc] init];
    activeItem.label = label;
    activeItem.event = event;
    activeItem.laneIndex = selectedLane;
    activeItem.startX = selectedStartX;
    activeItem.endX = endX;
    activeItem.labelWidth = labelWidth;
    activeItem.pointsPerSecond = pointsPerSecond;
    activeItem.startTime = CACurrentMediaTime();
    [self.activeBarrageItems addObject:activeItem];
    NSUInteger animationGeneration = self.animationGeneration;

    NSTimeInterval duration = MAX(0.1,
        fabs(selectedStartX - endX) / pointsPerSecond);
    NSLog(@"[MeiFlow] barrage event=animation-start id=%@ lane=%lu lanes=%lu active=%lu hostBounds=%@ startX=%.1f endX=%.1f width=%.1f speed=%.1f height=%.0f%% color=%@ duration=%.2f font=%@",
          event.eventIdentifier,
          (unsigned long)selectedLane,
          (unsigned long)laneCount,
          (unsigned long)self.activeBarrageItems.count,
          NSStringFromCGRect(rootView.bounds),
          selectedStartX,
          endX,
          labelWidth,
          pointsPerSecond,
          [self configuredHeightRatio] * 100.0,
          colorMode,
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
                         if (self.animationGeneration != animationGeneration) {
                             [label removeFromSuperview];
                             [self.activeBarrageItems removeObject:activeItem];
                             return;
                         }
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
